const {accountRows}=require('./shop_account');
const test=require('node:test');
const assert=require('node:assert/strict');
const sales=[{id:'s',order:'o',lineKey:'a',cycle:0,price:300000,fee:30000,quantity:2,product:'هونر'},
{id:'next',order:'o',lineKey:'b',cycle:1,price:200000,fee:10000,quantity:1}];
const orders=new Map([['o',{items:[{offerId:'a'},{offerId:'b'}],adminPreparedLines:{
 a:true,b:true,directReservation:{path:'p',lines:{0:{lineKey:'a',keys:['u0','u1']},1:{lineKey:'b',keys:['u2']}}}}}]]);
const trip={decisions:{u0:{state:'delivered'},u1:{state:'refused'},u2:{state:'delivered'}},returned:{u1:1}};
function view(rec=[],amount=285000,t=trip){return accountRows(sales,orders,new Map([['p',t]]),new Map(rec),[{cycle:0,id:'0',amount}]);}
test('sale after fee, no return commission',()=>{
 const r=view();assert.deepEqual(r.sales.map(l=>l.net),[285000,190000]);assert.equal(r.returns.length,1);
 assert.equal(r.returns[0].warehouse,true);assert.equal(r.returns[0].manifest,'');
});
test('exact paid cycle only, mismatched payment blocked',()=>{
 const b=view().batches[0];assert.ok(!b.blocked);
 assert.equal(view([],570000).batches[0].blocked,true);
 const r=view([['pay_0',{token:b.token}]]);assert.equal(r.done.length,1);assert.equal(r.sales[0].net,190000);assert.equal(r.sales.length,1);assert.equal(r.returns.length,1);
});
test('warehouse and return acknowledgement are distinct',()=>{
 assert.equal(view([],0,{...trip,returned:{}}).returns[0].warehouse,false);
 const id=view().returns[0].id;
 const r=view([[id,{manifest:'1042',receivedAt:{toMillis:()=>125}}]]);
 assert.equal(r.history.length,1);assert.equal(r.returns.length,0);assert.equal(r.sales.length,2);
});
test('no dues until decision',()=>{const r=view([],0,{});assert.equal(r.sales.length+r.returns.length,0);});

test('legacy prepared total never authorizes payment of rejected or undecided items',()=>{
 const items=[[14415000,'delivered'],[2490000,'refused'],[2490000,'refused'],[495000,'refused'],[495000,'refused'],[495000,null]];
 const decisions={},lines={},marks={dispatch:{path:'p',lines}};
 const records=items.map(([price,state],i)=>{
   const key='k'+i;
   marks[key]=true; lines[i]={lineKey:key,keys:[key]};
   if(state)decisions[key]={state};
   return {id:key,order:'o',lineKey:key,quantity:1,price,fee:0,cycle:0};
 });
 const result=accountRows(records,new Map([['o',{adminPreparedLines:marks}]]),new Map([['p',{decisions}]]),new Map(),[{id:'0',cycle:0,amount:20880000}]);
 assert.equal(result.batches[0].blocked,true);
 assert.deepEqual(result.batches[0].review,{sold:14415000,refused:5970000,undecided:495000,unexplained:0});
 assert.equal(result.sales.reduce((sum,r)=>sum+r.net,0),14415000);
 assert.equal(result.returns.length,4);
});

test('test cancellation only closes the matched cycle, preserving other sales and returns',()=>{
 const {eligibleTestReceipt}=require('./shop_account');
 const p={id:'0',cycle:0,amount:20880000,receiptNumber:'0001'};
 assert.ok(eligibleTestReceipt(p,1,false));
 assert.ok(!eligibleTestReceipt(p,0,false));
 assert.ok(!eligibleTestReceipt(p,1,true));
 for(const change of [{receiptNumber:'0002'},{agent:'a'},{transfer:'t'},{amount:1},{testVoid:true},{recalled:true}])
   assert.ok(!eligibleTestReceipt({...p,...change},1,false));
 const r=accountRows(sales,orders,new Map([['p',trip]]),new Map(),[{...p,testVoid:true}]);
 assert.deepEqual(r.sales.map(l=>l.net),[190000]);
 assert.equal(r.returns.length,1);
 assert.equal(r.batches.length+r.done.length,0);
});
test('receipt history links accepted and returned units separately',()=>{
 const r=view(), ts={toMillis:()=>123};
 const done=view([['pay_0',{token:r.batches[0].token,receivedAt:ts}],[r.returns[0].id,{receivedAt:ts}]]);
 assert.deepEqual(done.done[0].lines[0].tracking,{order:'o',path:'p',line:'a',unit:'u0'});
 assert.deepEqual(done.history[0].tracking,{order:'o',path:'p',line:'a',unit:'u1'});
 assert.equal(done.sales[0].tracking.unit,'u2');
});
