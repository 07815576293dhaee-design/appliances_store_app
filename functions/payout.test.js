const test=require('node:test');
const assert=require('node:assert/strict');
const {normalize,verify,profile,manage,acknowledge}=require('./payout');
const active={active:true,version:1,balance:500};
const ledger={gross:500,fee:25,revision:3,cycle:2};
const req={amount:475,revision:3,cycle:2,version:1};
const rows={sales:[{net:475,cycle:2}]};
test('canonical phone locks',()=>{
 assert.equal(normalize('+964 7700000001'),normalize('٠٧٧٠٠٠٠٠٠٠١'));
 assert.throws(()=>normalize('123'));
 assert.throws(()=>profile({phone:'07700000001',name:'سالم'}));
});
test('only registered active unchanged agent can take same exact due',()=>{
 assert.equal(verify(active,ledger,req,rows),475);
 for(const a of [null,{}, {...active,deleted:true},{...active,active:false},{...active,version:2}])assert.throws(()=>verify(a,ledger,req,rows));
 assert.throws(()=>verify(active,ledger,{...req,revision:4},rows));
 assert.throws(()=>verify(active,ledger,req,{sales:[]}));
});
const ref={collection:()=>ref,doc:()=>ref};
test('positive balance prevents deletion',async()=>{
 const db={doc:()=>ref,runTransaction:f=>f({get:async()=>({data:()=>active})})};
 await assert.rejects(manage(db,{id:'A'.repeat(20),op:'agentDelete',version:1},'uid'),/بعهدته/);
});
test('receipt decrements exactly once even when suspended',async()=>{
 const p={agent:'a',transfer:'b',amount:475,cycle:2};
 const db={doc:()=>ref};
 const writes=[];
 async function run(receivedAt){
 const records=[{shop:'store',cycle:2,amount:475,receivedAt},{...active,active:false}];
 await acknowledge(db,{get:async()=>({data:()=>records.shift()}),update:(_,x)=>writes.push(x)},p,'store','u');
 }
 await run(null);
 assert.equal(writes.length,2);
 await assert.rejects(run(1));
 assert.equal(writes.length,2);
});
