if (process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:18086') throw Error('Use the dedicated Firestore test emulator on port 18086');
import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { collection, doc, setDoc, updateDoc, getDoc, getDocs, query, where, runTransaction, serverTimestamp, setLogLevel } from 'firebase/firestore';
import { removeAccount } from '../functions/account-removal.mjs';

const require = createRequire(new URL('../functions/package.json', import.meta.url));
const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const projectId='demo-papikost';
let env, app, server;
before(async () => {
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Local emulator required');
  setLogLevel('silent');
  env=await initializeTestEnvironment({projectId, firestore:{rules:readFileSync(new URL('../firestore.rules',import.meta.url),'utf8')}});
  app=initializeApp({projectId}, 'local-removal');
  server=getFirestore(app);
});
after(async()=>{await env?.cleanup(); if(app) await deleteApp(app);});
beforeEach(async()=>{
  await env.clearFirestore();
  for(const [id,role] of [['a','ADMIN'],['b','ADMIN'],['r','RENTER'],['o','OWNER']])
    await server.doc('users/'+id).set({name:id,role,isActive:true,verificationStatus:'MENUNGGU_VERIFIKASI'});
});
const db=uid=>env.authenticatedContext(uid,{email:uid+'@test.invalid'}).firestore();
function review(actor,{status='TERVERIFIKASI',reason=null,send=true}={}){
  const store=db(actor), user=doc(store,'users','r'), notice=doc(collection(store,'notifications'));
  return runTransaction(store,async tx=>{
    await tx.get(user);
    tx.update(user,{verificationStatus:status,rejectionReason:reason,reviewNoticeId:notice.id});
    if(send)tx.set(notice,{id:notice.id,type:'VERIFIKASI_BERKAS',recipientUid:'r',referenceId:'r',
      isRead:false,createdAt:serverTimestamp(),title:reason===null?'Berkas disetujui':'Berkas perlu diperbaiki',
      message:reason??'Verifikasi dokumen Anda selesai.'});
  });
}
test('review is atomic; competing decisions create one notice',async()=>{
  await assertFails(review('o'));
  await assertFails(review('a',{send:false}));
  await assertFails(review('a',{status:'DITOLAK',reason:'   '}));
  const results=await Promise.allSettled([review('a'),review('b',{status:'DITOLAK',reason:'KK kabur'})]);
  assert.equal(results.filter(r=>r.status==='fulfilled').length,1);
  assert.equal((await server.collection('notifications').get()).size,1);
});
test('recipient alone reads and marks an event; arbitrary events are denied',async()=>{
  await assertSucceeds(review('a',{status:'DITOLAK',reason:'KK kabur'}));
  const rows=await getDocs(query(collection(db('r'),'notifications'),where('recipientUid','==','r')));
  assert.equal(rows.docs[0].get('message'),'KK kabur');
  const id=rows.docs[0].id;
  await assertFails(getDoc(doc(db('o'),'notifications',id)));
  await assertFails(updateDoc(doc(db('o'),'notifications',id),{isRead:true}));
  await assertFails(setDoc(doc(db('a'),'notifications','extra'),{...rows.docs[0].data(),id:'extra',createdAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(db('r'),'notifications',id),{message:'x'}));
  await assertSucceeds(updateDoc(doc(db('r'),'notifications',id),{isRead:true}));
});
test('suspend and reactivate require another active admin',async()=>{
  await assertFails(updateDoc(doc(db('r'),'users','o'),{isActive:false}));
  await assertFails(updateDoc(doc(db('a'),'users','a'),{isActive:false}));
  await assertSucceeds(updateDoc(doc(db('a'),'users','b'),{isActive:false}));
  await assertFails(review('b'));
  await assertSucceeds(updateDoc(doc(db('a'),'users','b'),{isActive:true}));
});
test('removal checks authority, pending review, active relations and reserves the UID',async()=>{
  await assert.rejects(removeAccount(server,'a','a'));
  await assert.rejects(removeAccount(server,'a','r'));
  await server.doc('users/r').update({isActive:false});
  await assert.rejects(removeAccount(server,'a','r'));
  await server.doc('users/r').update({verificationStatus:'DITOLAK'});
  await assert.rejects(removeAccount(server,'o','r'));
  await server.doc('bookings/active').set({roommateUids:['r'],bookingStatus:'DISETUJUI'});
  await assert.rejects(removeAccount(server,'a','r'));
  await server.doc('bookings/active').update({bookingStatus:'DITOLAK'});
  await assert.rejects(removeAccount(server,'a','r', async () => { throw Error('Auth temporarily unavailable'); }));
  assert.equal((await server.doc('users/r').get()).get('isActive'),false);
  await assertFails(updateDoc(doc(db('a'),'users','r'),{isActive:true}));
  let deletes = 0;
  const removeAuth = async uid => {assert.equal(uid,'r'); deletes++;};
  await removeAccount(server,'a','r',removeAuth);
  await removeAccount(server,'a','r',removeAuth);
  assert.equal(deletes,1);
  assert.equal((await server.doc('users/r').get()).exists,false);
  assert.equal((await server.doc('bookings/active').get()).exists,true);
  await assertFails(setDoc(doc(db('r'),'users','r'),{name:'r',role:'RENTER',email:'r@test.invalid',phone:'081',isVerified:false,createdAt:serverTimestamp()}));
});
