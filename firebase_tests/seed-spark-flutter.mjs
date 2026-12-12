// Synthetic accounts and one room, exclusively in the isolated test emulators.
import {createRequire} from 'node:module';
const require=createRequire(new URL('../functions/package.json',import.meta.url));
if(process.env.FIRESTORE_EMULATOR_HOST!=='127.0.0.1:18086' || process.env.FIREBASE_AUTH_EMULATOR_HOST!=='127.0.0.1:19199') throw Error('Dedicated test emulators required');
const {initializeApp,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const app=initializeApp({projectId:'demo-papikost'}), db=getFirestore(app);
try{
  const batch=db.batch();
  const live = process.env.SPARK_LIVE_DEMO_UPLOAD === '1';
  for(const uid of ['spark-main','spark-friend','spark-owner',...(live?['spark-admin']:[])]){
    const email=uid+'@example.test';
    await getAuth(app).createUser({uid,email,password:'fixture-only-12345',emailVerified:true});
    batch.set(db.doc('users/'+uid),{uid,name:uid,role:uid==='spark-owner'?'OWNER':uid==='spark-admin'?'ADMIN':'RENTER',phone:'08',email,isActive:true,verificationStatus:live && uid==='spark-main'?'BELUM_UPLOAD':'TERVERIFIKASI'});
  }
  const createdAt=new Date();
  const kost={ownerId:'spark-owner',name:'Kost Uji',address:'Jalan Uji',pricePerMonth:900000,verificationStatus:'ACC',isSplitBillAvailable:true,kapasitas:2,availableRooms:2,totalRooms:2,imageUrls:[],createdAt};
  batch.set(db.doc('kost/spark-room'),kost);
  if(live) batch.set(db.doc('kost/spark-solo'),kost);
  batch.set(db.doc('rooms/spark-room'),{ownerId:'spark-owner',isAvailable:true});
  await batch.commit();
}finally{await deleteApp(app);}
