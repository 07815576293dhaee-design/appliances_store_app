'use strict';
const functions=require('firebase-functions/v1');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {createHash}=require('node:crypto');
const stamp=()=>FieldValue.serverTimestamp();
const fail=message=>{throw new functions.https.HttpsError('failed-precondition',message);};
const phone=v=>String(v||'').replace(/^\+?964/,'0');
const valid=v=>typeof v==='string'&&v.length>0&&!v.includes('/')&&v.length<=160;
const digest=x=>createHash('sha256').update(JSON.stringify(x)).digest('hex');
const ms=t=>t?.toMillis?.()??0;
const adminUser=a=>a.token.admin===true||a.uid==='ZI9HdlXHN2PmsoC5VAAF6ynUkGo2';

function accountRows(sales,orders,trips,receipts,payments){
  const settledSales=new Set(),settledLines=new Set();
  const review=new Map();
  const sold=[],returns=[],history=[],batches=[];
  const reversed=new Set(sales.map(s=>s.reverses).filter(Boolean));
  for(const s of sales){
    if(s.quantity<=0||s.source==='removal'||reversed.has(s.id)) continue;
    const order=orders.get(s.order),marks=order?.adminPreparedLines;
    const link=marks?.directReservation??marks?.dispatch;
    const entry=Object.entries(link?.lines??{}).find(([,l])=>l.lineKey===s.lineKey);
    if(!entry||!marks[s.lineKey]||marks['decision:'+s.lineKey]?.removed)continue;
    const [index,line]=entry,trip=trips.get(link.path);
    if(!trip||line.keys.length!==s.quantity||!!line.replacement!==(s.source==='replacement'))continue;
    // A sale belongs to one trip. Keep mixed sold/returned quantities together.
    const states=line.keys.map(k=>trip.decisions?.[k]?.state);
    const settled=states.every(v=>v==='delivered'||v==='refused') &&
      (!states.includes('delivered') || (trip.status==='completed' && ms(trip.settledAt)>0));
    if(settled)settledSales.add(s.id);
    for(const key of line.keys){
      const d=trip.decisions?.[key];
      if(d?.state!=='delivered' && Number.isSafeInteger(s.fee) && s.fee%s.quantity===0){
        const parts=review.get(s.cycle)||{refused:0,undecided:0};
        parts[d?.state==='refused'?'refused':'undecided']+=s.price-s.fee/s.quantity;
        review.set(s.cycle,parts);
      }
      if(!['delivered','refused'].includes(d?.state))continue;
      const id=digest([s.id,link.path,key]);
      const row={id,tracking:{order:s.order,line:s.lineKey,path:link.path,unit:key},name:s.product||'قطعة',photo:s.photo||'',at:ms(d.at),
        code:String(order.fulfillmentBatchId||order.cartSubmissionId||s.order).slice(-8).toUpperCase()};
      if(d.state==='delivered'){
        if(!Number.isSafeInteger(s.fee)||s.fee<0||s.fee%s.quantity||!Number.isSafeInteger(s.price)||s.price<s.fee/s.quantity)fail('راجع عمولة البيع مع الإدارة');
        if(settled)settledLines.add(id);
        sold.push({...row,cycle:s.cycle,price:s.price,net:s.price-s.fee/s.quantity});
      }else{
        const r=receipts.get(id);
        const item=order.items?.[index]??order;
        const result={...row,cycle:s.cycle,warehouse:!!trip.returned?.[key],manifest:r?.manifest??'',
          courier:r?.courier??'',mobile:r?.mobile??'',received:ms(r?.receivedAt),
          offer:line.replacement?null:item.offerId??item.partId??item.toolId??null};
        if(result.received)history.push(result);else returns.push(result);
      }
    }
  }
  const paid=new Set(),done=[];
  for(const p of payments){ if(p.recalled)continue;
    if(p.testVoid===true){paid.add(p.cycle);continue;}
    const lines=sold.filter(l=>l.cycle===p.cycle);
    const amount=lines.reduce((a,l)=>a+l.net,0);
    const receipt=receipts.get('pay_'+p.id);
    const batch={cycle:p.cycle,agent:p.agent||"",agentName:p.agentName||"",agentPhone:p.agentPhone||"",receiptNumber:p.receiptNumber||null,id:p.id,amount:p.amount,at:ms(p.at),received:ms(receipt?.receivedAt),
      token:digest([p.id,p.amount,ms(p.at),lines.map(l=>l.id).sort()])};
    if(receipt?.token===batch.token){
      paid.add(p.cycle);done.push({...batch,lines});
    }else if(amount>0&&amount===p.amount)batches.push(batch);
    else if(p.amount>0){
      const {refused,undecided}=review.get(p.cycle)||{refused:0,undecided:0};
      batches.push({...batch,blocked:true,review:{sold:amount,refused,undecided,unexplained:p.amount-amount-refused-undecided}});
    }
  }
  return {settledSales,settledLines,sales:sold.filter(l=>!paid.has(l.cycle)),returns,history,batches,done};
}

async function stock(tx,db,row,owner){
  if(!valid(row.offer))fail('يلزم ربط القطعة بعرض المخزون لدى الإدارة');
  const offers=db.collection('market_offers');
  const offer=await tx.get(offers.doc(row.offer)),data=offer.data();
  if(!data||phone(data.phoneNumber)!==owner)fail('راجع ربط القطعة بالمحل');
  const docs=data.syncGroupId?(await tx.get(offers.where('phoneNumber','==',data.phoneNumber)
    .where('syncGroupId','==',data.syncGroupId))).docs:[offer];
  const changes=[];
  for(const doc of docs){
    const q=doc.get('quantity');
    if(!Number.isSafeInteger(q)||q<0)fail('راجع كمية المخزن');
    changes.push(doc.ref);
    for(const table of ['tools_inventory','spare_parts_new']){
      const other=await tx.get(db.collection(table).doc(doc.id));
      if(other.exists)changes.push(other.ref);
    }
  }
  for(const ref of changes)tx.update(ref,{quantity:FieldValue.increment(1)});
}

async function resolveRows(db,tx,sales,receipts,payments){
      const load=async paths=>{
        const refs=[...new Set(paths)].map(path=>db.doc(path));
        const result=new Map();
        for(let i=0;i<refs.length;i+=100)for(const snap of await tx.getAll(...refs.slice(i,i+100)))result.set(snap.ref.path,snap.data());
        return result;
      };
      const raw=await load(sales.filter(s=>valid(s.order)).map(s=>'market_orders/'+s.order));
      const orders=new Map([...raw].map(([p,d])=>[p.split('/')[1],d]));
      const trips=await load([...orders.values()].map(d=>d?.adminPreparedLines?.directReservation?.path??d?.adminPreparedLines?.dispatch?.path)
        .filter(p=>/^representatives\/[^/]+\/deliveries\/[^/]+$/.test(p)));
      return accountRows(sales,orders,trips,receipts,payments);
}
// Legacy test receipt. Only a closed cycle without a transfer or merchant acknowledgement is eligible.
function eligibleTestReceipt(p,cycle,ack){
 return p.receiptNumber==='0001' && p.amount===20880000 &&
   Number.isSafeInteger(p.cycle)&&p.cycle>=0&&Number.isSafeInteger(cycle)&&p.cycle<cycle &&
   !p.agent&&!p.transfer&&!p.recalled&&!p.receivedAt&&!p.testVoid&&!ack;
}
async function retireTestReceipt(db,uid){
 const account=db.collection('retail_shop_accounts').doc('07815566991');
 const audit=account.collection('voidedPayments').doc('legacy-0001');
 if((await audit.get()).exists)return;
 await db.runTransaction(async tx=>{
  if((await tx.get(audit)).exists)return;
  const matches=await tx.get(account.collection('payments').where('receiptNumber','==','0001'));
  if(matches.size!==1)return;
  const doc=matches.docs[0],p=doc.data();
  const current=(await tx.get(account)).data();
  const receipt=await tx.get(account.collection('merchant_receipts').doc('pay_'+doc.id));
  if(!eligibleTestReceipt(p,current?.cycle,receipt.exists))return;
  const same=await tx.get(account.collection('payments').where('cycle','==',p.cycle));
  if(same.size!==1)return;
  const sales=await tx.get(account.collection('sales').where('cycle','==',p.cycle));
  if(sales.size!==20||sales.docs.reduce((sum,d)=>sum+d.get('price')*d.get('quantity')-d.get('fee'),0)!==p.amount)return;
  tx.create(audit,{original:p,paymentId:doc.id,reason:'test data',by:uid,at:stamp()});
  tx.update(doc.ref,{testVoid:true,voidedAt:stamp(),voidedBy:uid});
  tx.set(db.doc('retail_shop_accounts/_payout'),{receiptRevision:FieldValue.increment(1)},{merge:true});
 });
}
const payout=require('./payout');
const endpoint=functions.https.onCall(async(input,ctx)=>{
  const auth=ctx.auth;
  if(!auth)fail('سجّل الدخول أولاً');
  const db=getFirestore(),op=input?.op??'read',admin=adminUser(auth)&&input.admin===true;
  const accounts=db.collection('retail_shop_accounts');
  if(admin&&(op==='payoutBoard'||op==='payout'))await payout.prepareReceipts(db);
  if(admin&&op==='payoutBoard'&&input.tab===0&&!input.shop)await retireTestReceipt(db,auth.uid);
  if(admin&&op==='payoutBoard')return payout.board(db,resolveRows,input);
  if(admin&&op==='recallCash')return payout.recall(db,input,auth.uid);
  if(admin&&typeof op==='string'&&op.startsWith('agent'))return payout.manage(db,input,auth.uid);
  if(admin&&op==='shops')return {shops:(await accounts.select('name').get()).docs.map(d=>({id:d.id,name:d.get('name')||d.id}))};
  return db.runTransaction(async tx=>{
    const access=(await tx.get(db.collection('retail_shop_access').doc(auth.uid))).data();
    const owner=phone(input.phone);
    const approved=access?.status==='approved'&&valid(access.shopId)&&phone(access.phone)===owner;
    if(!admin&&(!/^07\d{9}$/.test(owner)||(!approved&&phone(auth.token.phone_number)!==owner)))fail('لا تملك صلاحية هذا المحل');
    const ids=admin?[input.phone]:[owner,'+964'+owner.slice(1),auth.uid,...(approved?[access.shopId]:[])];
    if(!ids.every(valid))fail('بيانات المحل غير مكتملة');
    const output={sales:[],returns:[],history:[],batches:[],done:[]};
    for(const shop of new Set(ids)){
      const account=accounts.doc(shop);
      if(!admin&&shop!==owner&&!(await tx.get(account)).exists)continue;
      const records=account.collection('merchant_receipts');
      const read=async ref=>(await tx.get(ref)).docs.map(doc=>({...doc.data(),id:doc.id}));
      const sales=await read(account.collection('sales'));
      if(!sales.length)continue;
      const receipts=new Map((await read(records)).map(r=>[r.id,r]));
      const payments=await read(account.collection('payments'));
      if(op==='read'){
        for(const p of payments){
          if(p.receiptNumber||p.recalled||!valid(p.agent)||!valid(p.transfer))continue;
          const t=(await tx.get(db.doc('retail_shop_accounts/_payout/agents/'+p.agent+'/transfers/'+p.transfer))).data();
          if(t&&t.shop===shop&&t.cycle===p.cycle&&t.amount===p.amount)p.receiptNumber=t.receiptNumber||null;
        }
      }
      const rows=await resolveRows(db,tx,sales,receipts,payments);
      if(admin&&op==='payout')return payout.assign(db,tx,account,input,rows,auth.uid,sales);
      if(op==='pay'&&!admin&&input.shop===shop){
        const b=rows.batches.find(b=>b.token===input.token&&!b.blocked);
        if(!b||!/^\d+$/.test(b.id))fail('تغيّرت الدفعة أو سبق تأكيدها');
        await payout.acknowledge(db,tx,payments.find(p=>p.id===b.id),shop,auth.uid);
        // Publish only a change counter, atomically with the merchant receipt.
        tx.set(accounts.doc('_payout'),{receiptRevision:FieldValue.increment(1)},{merge:true});
        tx.create(records.doc('pay_'+b.id),{token:b.token,amount:b.amount,receivedAt:stamp(),by:auth.uid});
        return {ok:true};
      }
      if((op==='dispatch'&&admin||op==='receive'&&!admin)&&input.shop===shop){
        const row=rows.returns.find(r=>r.id===input.id);
        if(!row?.warehouse)fail('القطعة غير متوفرة في المخزن');
        const ref=records.doc(row.id);
        if(admin){
          const mobile=phone(input.mobile),courier=String(input.courier??'').trim();
          if(row.manifest||!/^07\d{9}$/.test(mobile)||!courier||courier.length>80||!/^\d{1,16}$/.test(input.manifest))fail('تحقق من بيانات الكشف والمندوب');
          tx.create(ref,{mobile,courier,manifest:String(input.manifest),sentAt:stamp(),sentBy:auth.uid});
        }else{
          if(!row.manifest||row.manifest!==input.manifest)fail('لم يسلّم المخزن القطعة للمندوب');
          if(input.restock===true)await stock(tx,db,row,owner);
          tx.update(ref,{receivedAt:stamp(),by:auth.uid,restocked:input.restock===true});
        }
        return {ok:true};
      }
      for(const k in output)for(const entry of rows[k])output[k].push({...entry,shop});
    }
    if(op!=='read')fail('تعذّر التحقق من العملية');
    for(const list of Object.values(output))list.sort((a,b)=>(b.received||b.at)-(a.received||a.at));
    const agentPhotos={};
    const agents=new Set([...output.batches,...output.done].map(b=>b.agent).filter(id=>/^[a-zA-Z0-9]{20}$/.test(id)));
    for(const id of agents){
      const agent=await tx.get(db.doc('retail_shop_accounts/_payout/agents/'+id));
      agentPhotos[id]=agent.data()?.photo||'';
    }
    return {...output,agentPhotos,trackingVersion:1};
  });
});
module.exports={endpoint,accountRows,eligibleTestReceipt,retireTestReceipt};
