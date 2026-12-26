'use strict';
// Optional one-time repair. Uses Application Default Credentials, never CLI token files.
// Preview: node functions/backfill_shop_tracking.js
// Apply:   node functions/backfill_shop_tracking.js --apply
const {initializeApp}=require('firebase-admin/app');
const {getFirestore}=require('firebase-admin/firestore');
const {sync}=require('./shop_tracking');
initializeApp({projectId:'phone-maintenance-c1db4'});
async function main(){
  const apply=process.argv.includes('--apply');
  const orders=getFirestore().collection('market_orders');
  const paths=new Set();
  for(const field of ['directReservation','dispatch']){
    const key='adminPreparedLines.'+field+'.path';
    const query=orders.where(key,'>=','representatives/').select(key);
    for await (const doc of query.stream()){
      const path=doc.get(key);
      if(/^representatives\/[^/]+\/deliveries\/[^/]+$/.test(path)) paths.add(path);
    }
  }
  console.log('Linked deliveries:',paths.size);
  if(!apply) return console.log('Preview only. No writes.');
  let count=0;
  for (const path of paths){
    const [,rep,,id]=path.split('/');
    await sync(rep,id);
    count++;
  }
  console.log('Checked deliveries:',count);
}
main().catch(err=>{console.error(err.message);process.exitCode=1;});
