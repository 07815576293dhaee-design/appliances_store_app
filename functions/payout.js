'use strict';
const {FieldValue}=require('firebase-admin/firestore');
const regions=require('./payout_regions.json');
const {HttpsError}=require('firebase-functions/v1').https;
const stamp=()=>FieldValue.serverTimestamp();
function check(ok,msg='تحقق من بيانات المندوب'){
 if(!ok)throw new HttpsError('failed-precondition',msg);
}
const root=db=>db.doc('retail_shop_accounts/_payout');
const people=db=>root(db).collection('agents');
const counter=db=>root(db).collection('counters').doc('receipts');
function nextNumber(last){
 check(Number.isSafeInteger(last)&&last>=0&&last<Number.MAX_SAFE_INTEGER,'راجع عداد الوصولات');
 return String(last+1).padStart(4,'0');
}
// Resume a partial migration safely. Concurrent callers serialize through the counter.
async function prepareReceipts(db){
 const ref=counter(db);
 if((await ref.get()).data()?.ready)return;
 const old=[];
 for(const agent of (await people(db).select().get()).docs){
  const transfers=await agent.ref.collection('transfers').select('at','receiptNumber').get();
  old.push(...transfers.docs);
 }
 for(const shop of (await db.collection('retail_shop_accounts').select().get()).docs){
  const payments=await shop.ref.collection('payments').select('at','transfer','receiptNumber').get();
  old.push(...payments.docs.filter(p=>!p.data().transfer));
 }
 old.sort((a,b)=>(a.data().at?.toMillis()||0)-(b.data().at?.toMillis()||0)||a.ref.path.localeCompare(b.ref.path));
 for(let i=0;i<old.length||i===0;i+=100){
  const batch=old.slice(i,i+100);
  await db.runTransaction(async tx=>{
   const state=(await tx.get(ref)).data();
   if(state?.ready)return;
   let last=state?.last??0;
   const docs=batch.length?await tx.getAll(...batch.map(d=>d.ref)):[];
   for(const doc of docs){
    if(!doc.exists||doc.data().receiptNumber)continue;
    tx.update(doc.ref,{receiptNumber:nextNumber(last++)});
   }
   tx.set(ref,{last,ready:i+100>=old.length});
  });
 }
}
function normalize(value){
 const digits=String(value??'').replace(/[٠-٩۰-۹]/g,d=>String(d.charCodeAt(0)&15))
 .replace(/[\s-]/g,'').replace(/^(?:\+|00)?964/,'0');
 check(/^07\d{9}$/.test(digits),'رقم الهاتف غير صحيح');
 return digits;
}
function profile(input){
 const p={phone:normalize(input.phone)};
 for(const k of ['name','province','district','area','plate','vehicle','color']){
   const s=input[k];
   check(typeof s==='string'&&s.trim()&&s.length<=100);
   p[k]=s.trim();
 }
 check(p.name.split(/\s+/).length>=3,'أدخل الاسم الثلاثي');
 check(regions[p.province]?.[p.district]?.includes(p.area),'تحقق من العنوان');
 check(typeof input.photo==='string'&&input.photo.length<=120000);
 const img=Buffer.from(input.photo,'base64');
 check(img.length>64&&(img.toString('hex',0,3)==='ffd8ff'||img.toString('hex',0,4)==='89504e47'),'اختر صورة واضحة بصيغة JPG أو PNG');
 return {...p,photo:input.photo};
}
function publicRow(doc){
 const {updatedAt,createdAt,by,...data}=doc.data();
 return {...data,id:doc.id};
}
async function manage(db,input,uid){
 const col=people(db);
 if(input.op==='agentList'){
   const snap=await col.get();
   return {agents:snap.docs.map(publicRow).filter(a=>!a.deleted)};
 }
 const creating=input.op==='agentSave'&&!input.id;
 check(creating||/^[A-Za-z0-9]{20}$/.test(input.id));
 const ref=creating?col.doc():col.doc(input.id);
 if(input.op==='agentHistory'){
  const snap=await ref.collection('transfers').orderBy('at','desc').get();
  return {rows:snap.docs.map(d=>{const r=d.data();return {shop:r.name,amount:r.amount,at:r.at.toMillis(),returned:r.returnedAt?.toMillis()??0,received:r.receivedAt?.toMillis()??0};})};
 }
 return db.runTransaction(async tx=>{
  const old=(await tx.get(ref)).data();
  check(creating||old&&!old.deleted&&old.version===input.version,'تغيرت بيانات المندوب، حدّث القائمة');
  const meta={version:(old?.version??0)+1,updatedAt:stamp(),by:uid};
  const lock=n=>root(db).collection('phones').doc(n);
  if(input.op==='agentSave'){
   const p=profile(input);
   const holder=(await tx.get(lock(p.phone))).data();
   check(!holder||holder.agent===ref.id,'رقم الهاتف مسجّل لمندوب آخر');
   if(old&&old.phone!==p.phone)tx.delete(lock(old.phone));
   tx.set(lock(p.phone),{agent:ref.id});
   tx.set(ref,{...p,...meta,...(creating?{active:true,balance:0,createdAt:stamp()}: {})},{merge:true});
  }else if(input.op==='agentToggle'){
   tx.update(ref,{...meta,active:!old.active});
  }else if(input.op==='agentDelete'){
   check(old.balance===0,'لا يمكن حذف مندوب بعهدته أموال');
   tx.delete(lock(old.phone));
   tx.update(ref,{...meta,active:false,deleted:true});
  }else check(false);
  return {ok:true};
 });
}
function verify(agent,current,input,rows){
 check(agent?.active===true&&!agent.deleted&&agent.version===input.version,'اختر مندوب تسديد مسجلاً وفعّالاً');
 const due=current?.gross-current?.fee;
 check(Number.isSafeInteger(due)&&due>0&&due===input.amount&&current.revision===input.revision&&current.cycle===input.cycle,'تغيّر الرصيد، راجع الحساب');
 const sold=rows.sales.filter(l=>l.cycle===current.cycle).reduce((a,l)=>a+l.net,0);
 check(sold===due,'الرصيد لا يطابق صافي المبيعات المستلمة، راجع الحساب قبل التسليم');
 return due;
}
async function acknowledge(db,tx,payment,shop,uid){
 if(!payment.agent)return;
 const ref=people(db).doc(payment.agent);
 const transfer=ref.collection('transfers').doc(payment.transfer);
 const r=(await tx.get(transfer)).data(),agent=(await tx.get(ref)).data();
 check(r&&!r.returnedAt&&!r.receivedAt&&r.shop===shop&&r.cycle===payment.cycle&&r.amount===payment.amount&&agent?.balance>=r.amount,'راجع عهدة المندوب');
 tx.update(transfer,{receivedAt:stamp(),receivedBy:uid});
 tx.update(ref,{balance:FieldValue.increment(-r.amount)});
}
module.exports={prepareReceipts,board,recall,assign,manage,acknowledge,verify,normalize,profile};


function dueFor(rows,sales,cycle){
 const lines=rows.sales.filter(l=>l.cycle===cycle);
 const expected=sales.filter(s=>s.cycle===cycle).reduce((a,s)=>a+s.quantity,0);
 const rejected=[...rows.returns,...rows.history].filter(l=>l.cycle===cycle).length;
 const gross=lines.reduce((a,l)=>a+l.price,0);
 const amount=lines.reduce((a,l)=>a+l.net,0);
 return {cycle,lines,gross,fee:gross-amount,amount,waiting:expected!==lines.length+rejected};
}
// Only close settled sales. A recalled payment must keep its original cycle intact.
function payable(rows,sales,cycle,retry){
 const reversed=new Set(sales.map(s=>s.reverses).filter(Boolean));
 const pending=sales.filter(s=>s.cycle===cycle && s.quantity>0 &&
   !reversed.has(s.id) && !rows.settledSales.has(s.id));
 const eligible=rows.sales.filter(l=>rows.settledLines.has(l.id));
 const selected=sales.filter(s=>s.cycle===cycle && rows.settledSales.has(s.id));
 const due=dueFor({...rows,sales:eligible},selected,cycle);
 if(due.waiting || (retry && pending.length))return null;
 return {...due,pending};
}
async function assign(db,tx,account,input,rows,uid,sales){
 check(/^[a-zA-Z0-9]{20}$/.test(input.agent));
 const ref=people(db).doc(input.agent);
 const agent=(await tx.get(ref)).data(),current=(await tx.get(account)).data();
 check(current&&Number.isSafeInteger(input.cycle)&&input.cycle>=0&&input.cycle<=current.cycle);
 const payment=account.collection('payments').doc(String(input.cycle));
 const old=(await tx.get(payment)).data();
 const retry=input.cycle<current.cycle;
 check(retry?old?.recalled&&input.previous===old.transfer:!old,'سبق تسليم الدفعة أو تغيّر الحساب');
 const d=payable(rows,sales,input.cycle,retry);
 check(d&&d.amount>0,'لم تتم تصفية أموال المندوب');
 check(!d.waiting,'انتظر حسم القطع المتبقية قبل تسليم الدفعة');
 const bill={name:current.name,cycle:d.cycle,gross:d.gross,fee:d.fee,revision:current.revision};
 const amount=verify(agent,bill,input,{sales:d.lines});
 const sequence=counter(db);
 const state=(await tx.get(sequence)).data();
 check(state?.ready,'انتظر اكتمال ترقيم الوصولات');
 const receiptNumber=nextNumber(state.last);
 tx.update(sequence,{last:state.last+1});
 const transfer=ref.collection('transfers').doc();
 const at=stamp();
 tx.create(transfer,{receiptNumber,shop:account.id,name:current.name,amount,at,by:uid,cycle:d.cycle,agentName:agent.name,agentPhone:agent.phone});
 tx.update(ref,{balance:FieldValue.increment(amount)});
 tx.set(payment,{...bill,receiptNumber,amount,at,by:uid,agent:ref.id,agentName:agent.name,agentPhone:agent.phone,transfer:transfer.id});
 if(!retry){
  const cycle=current.cycle+1;
  let gross=0,fee=0;
  for(const sale of d.pending){
   gross+=sale.price*sale.quantity;
   fee+=sale.fee;
   tx.update(account.collection('sales').doc(sale.id),{cycle});
  }
  check(Number.isSafeInteger(gross)&&Number.isSafeInteger(fee)&&gross>=fee&&fee>=0,'راجع رصيد المحل');
  tx.update(account,{gross,fee,cycle,revision:current.revision+1});
 }
 return {ok:true,receiptNumber,receipt:transfer.id};
}
async function recall(db,input,uid){
 check([input.agent,input.receipt].every(id=>/^[a-zA-Z0-9]{20}$/.test(id)));
 const ref=people(db).doc(input.agent),transfer=ref.collection('transfers').doc(input.receipt);
 return db.runTransaction(async tx=>{
  const r=(await tx.get(transfer)).data(),agent=(await tx.get(ref)).data();
  check(r&&!r.receivedAt&&!r.returnedAt&&r.amount===input.amount&&agent.balance>=r.amount,'سبق استلام أو استرجاع هذه الدفعة');
  const account=db.collection('retail_shop_accounts').doc(r.shop);
  const payment=account.collection('payments').doc(String(r.cycle));
  const p=(await tx.get(payment)).data();
  const ack=await tx.get(account.collection('merchant_receipts').doc('pay_'+r.cycle));
  check(p&&p.transfer===transfer.id&&p.agent===ref.id&&p.amount===r.amount&&!p.recalled&&!ack.exists,'تغيرت حالة الدفعة');
  tx.update(transfer,{returnedAt:stamp(),returnedBy:uid});
  tx.update(ref,{balance:FieldValue.increment(-r.amount)});
  tx.update(payment,{recalled:true});
  return {ok:true};
 });
}
async function board(db,resolveRows,input){
 const accounts=db.collection('retail_shop_accounts');
 const read=async q=>(await q.get()).docs.map(d=>({...d.data(),id:d.id}));
 if(input.tab===1 && input.receipt){
  check([input.agent,input.receipt].every(v=>typeof v==='string'&&/^[a-zA-Z0-9]{20}$/.test(v)));
  const t=(await people(db).doc(input.agent).collection('transfers').doc(input.receipt).get()).data();
  check(t&&!t.receivedAt&&!t.returnedAt,'تغيرت حالة الوصل، حدّث العهدة');
  const sales=await read(accounts.doc(t.shop).collection('sales').where('cycle','==',t.cycle));
  const due=dueFor(await resolveRows(db,db,sales,new Map(),[]),sales,t.cycle);
  check(due.amount===t.amount&&!due.waiting,'راجع تفاصيل الدفعة');
  return {receiptNumber:t.receiptNumber,amount:t.amount,lines:due.lines.map(({name,net})=>({name,net}))};
 }
 if(input.tab===0){
  const results=[];
  const shops=input.shop&&typeof input.shop==='string'&&!input.shop.includes('/')?
    await accounts.doc(input.shop).get().then(d=>d.exists?[{...d.data(),id:d.id}]:[]):await read(accounts);
  for(const s of shops){
   const ref=accounts.doc(s.id);
   const cycles=await read(ref.collection('payments').where('recalled','==',true));
   if(s.gross>0){
    const existing=await ref.collection('payments').doc(String(s.cycle)).get();
    if(!existing.exists)cycles.push({cycle:s.cycle});
   }
   if(!cycles.length)continue;
   const v=(await db.collection('shops').where('phone','==',s.id).limit(1).select('shopImageUrl','phone').get()).docs[0]?.data();
   for(const c of cycles){ if(input.shop&&input.cycle!==c.cycle)continue;
    const sales=await read(ref.collection('sales').where('cycle','==',c.cycle));
    const rows=await resolveRows(db,db,sales,new Map(),[]);
    const d=payable(rows,sales,c.cycle,c.cycle<s.cycle);
    if(!d?.amount)continue;
    if(input.shop===s.id&&input.cycle===c.cycle)return {lines:d.lines};
    results.push({shop:s.id,name:s.name,phone:v?.phone||s.id,photo:v?.shopImageUrl||'',amount:d.amount,
     cycle:c.cycle,revision:s.revision,previous:c.transfer||'',gross:d.gross,fee:d.fee,waiting:d.waiting});
   }
  }
  return {rows:results.sort((a,b)=>b.amount-a.amount)};
 }
 const agents=[],rows=[],photos=new Map();
 for(const a of await read(people(db))){
  const transfers=await read(people(db).doc(a.id).collection('transfers'));
  const entries=transfers.sort((x,y)=>y.at.toMillis()-x.at.toMillis()).map(t=>({receipt:t.id,receiptNumber:t.receiptNumber,agent:a.id,agentName:t.agentName||a.name,agentPhone:t.agentPhone||a.phone,
    name:t.name,shop:t.shop,amount:t.amount,cycle:t.cycle,at:t.at.toMillis(),returned:t.returnedAt?.toMillis()||0,received:t.receivedAt?.toMillis()||0}));
  if(input.tab===1){
   const held=entries.filter(t=>!t.received&&!t.returned);
   for(const t of held){
    if(!photos.has(t.shop))photos.set(t.shop,db.collection('shops').where('phone','==',t.shop).limit(1).select('shopImageUrl').get());
    const shop=await photos.get(t.shop);
    t.photo=shop.docs[0]?.data()?.shopImageUrl||'';
   }
   if(held.length)agents.push({id:a.id,name:a.name,phone:a.phone,photo:a.photo,balance:a.balance,held});
  }else rows.push(...entries.filter(t=>t.received&&!t.returned));
 }
 if(input.tab===2){
  for(const s of await read(accounts)){
   const ref=accounts.doc(s.id);
   for(const p of await read(ref.collection('payments'))){
    if(p.transfer||p.recalled)continue;
    const ack=(await ref.collection('merchant_receipts').doc('pay_'+p.id).get()).data();
    if(!ack?.receivedAt)continue;
    rows.push({receipt:p.id,receiptNumber:p.receiptNumber,agentName:'تسديد سابق',name:s.name,shop:s.id,amount:p.amount,cycle:p.cycle,at:p.at?.toMillis()||0,received:ack?.receivedAt?.toMillis()||0,returned:0,legacy:true});
   }
  }
 }
 return {rows:input.tab===1?agents:rows.sort((a,b)=>b.received-a.received||b.at-a.at)};
}
