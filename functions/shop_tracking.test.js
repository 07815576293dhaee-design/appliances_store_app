const test = require('node:test');
const assert = require('node:assert/strict');
const {project} = require('./shop_tracking');
const order={adminPreparedLines:{'offer:a':true,directReservation:{path:'p',lines:{
  '0':{lineKey:'offer:a',keys:['u0','u1','u2']},'1':{replacement:true,lineKey:'offer:a',keys:['u3']}
}}}};
const offer={status:'staging',warehouseHandoffs:{u0:{at:1}}};
test('handoff only advances the unit actually marked',()=>{
  assert.deepEqual(project(order,'p',offer,{pickupV:1}).lines,{'0':{courier:1,warehouse:2}});
});
test('rejecting the whole wave resets custody, no customer refusal',()=>{
  assert.deepEqual(project(order,'p',{...offer,status:'rejected'},{}).lines,{'0':{warehouse:3}});
});
test('mixed decisions scoped to shop, no old or unrelated trip',()=>{
  assert.equal(project(order,'other',offer),undefined);
  const trip={decisions:{u1:{state:'refused'},u2:{state:'delivered'},u4:{state:'delivered'}}};
  assert.deepEqual(project(order,'p',offer,trip),{path:'p',lines:{0:{courier:1,refused:1,delivered:1}}});
});
