'use strict';
const {isDeepStrictEqual: equal} = require('node:util');
const {onDocumentWritten} = require('firebase-functions/v2/firestore');
const {getFirestore} = require('firebase-admin/firestore');

function project(order, path, offer, trip) {
  const marks = order.adminPreparedLines;
  const reservation = marks?.directReservation ?? marks?.dispatch;
  if (!reservation || reservation.path !== path || order.orderType === 'installment') return;
  const active = trip?.status !== 'released' && !['cancelled','rejected'].includes(offer?.status);
  const lines = {};
  for (const [index, line] of Object.entries(reservation.lines ?? {})) {
    if (line.replacement || !Array.isArray(line.keys) || !marks[line.lineKey]) continue;
    const counts = {};
    for (const key of line.keys) {
      const decision = trip?.decisions?.[key]?.state;
      const state = ['delivered','refused'].includes(decision) ? decision :
        active && (offer?.warehouseHandoffs?.[key] || offer?.status === 'dispatched' ||
        (trip && !trip.pickupV && !offer?.delivery)) ? 'courier' : 'warehouse';
      counts[state] = (counts[state] || 0) + 1;
    }
    lines[index] = counts;
  }
  return {path, lines};
}

// Read current records together: delayed or retried events cannot undo a later decision.
async function sync(rep, id) {
  if (!rep || rep.includes('/')) return;
  const db = getFirestore();
  const path = 'representatives/'+rep+'/deliveries/'+id;
  const orders = db.collection('market_orders');
  const snapshots = await Promise.all(['directReservation','dispatch'].map(field =>
    orders.where('adminPreparedLines.'+field+'.path','==',path).get()));
  const refs = new Map(snapshots.flatMap(s=>s.docs.map(d=>[d.id,d.ref])));
  if (!refs.size) return;
  await db.runTransaction(async tx=>{
    const [offer,trip,...docs] = await tx.getAll(
      db.doc('representatives/_courier/offers/'+id),db.doc(path),...refs.values());
    const updates = [];
    for (const doc of docs) {
      if (!doc.exists) continue;
      const order = doc.data();
      const current = project(order,path,offer.data(),trip.data());
      if (!current) continue;
      // For pre-schedule orders only use the fee actually booked at admin preparation.
      const reservation=order.adminPreparedLines.directReservation ?? order.adminPreparedLines.dispatch;
      const shop=order.shopId;
      const missing=Object.entries(current.lines).filter(([index,row])=>
        row.delivered && order.items?.[index]?.commission?.unitFee == null);
      if (missing.length && typeof shop==='string' && shop && !shop.includes('/')) {
        const sales=await tx.get(db.collection('retail_shop_accounts').doc(shop)
          .collection('sales').where('order','==',doc.id));
        for (const [index,row] of missing) {
          const key=reservation.lines[index].lineKey;
          const matches=sales.docs.map(d=>d.data()).filter(s=>s.lineKey===key);
          const sale=matches[0];
          if (matches.length===1 && sale.source!=='removal' && sale.quantity>0 &&
              sale.price===Number(order.items?.[index]?.price) &&
              Number.isSafeInteger(sale.fee) && sale.fee>=0 && sale.fee%sale.quantity===0) {
            row.unitFee=sale.fee/sale.quantity;
          }
        }
      }
      if (!equal(order.shopTracking,current)) updates.push([doc.ref,current]);
    }
    for (const [ref,current] of updates) tx.update(ref,{shopTracking:current});
  });
}

const trigger = (document,handler) => onDocumentWritten({
  document,region:'us-central1',retry:true
},handler);
const handoff = trigger('representatives/_courier/offers/{id}',event=>{
  const after=event.data.after.data(),before=event.data.before.data();
  if (after?.status === before?.status && equal(after?.warehouseHandoffs,before?.warehouseHandoffs)) return;
  return sync(after?.representativeId ?? before?.representativeId,event.params.id);
});
const decision = trigger('representatives/{rep}/deliveries/{id}',event=>{
  if (equal(event.data.after.data()?.decisions,event.data.before.data()?.decisions)) return;
  return sync(event.params.rep,event.params.id);
});
module.exports={handoff,decision,project,sync};
