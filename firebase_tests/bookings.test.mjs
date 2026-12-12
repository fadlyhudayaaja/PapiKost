if (process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:18086') throw Error('Use the dedicated Firestore test emulator on port 18086');
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {randomUUID} from 'node:crypto';
import {createRequire} from 'node:module';
import {after,before,beforeEach,test} from 'node:test';
import {readFileSync} from 'node:fs';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,collection,getDoc,getDocs,query,where,orderBy,updateDoc,setDoc,setLogLevel,writeBatch,runTransaction,serverTimestamp,Timestamp} from 'firebase/firestore';
import {lookupRoommate,submitBooking,answerInvite,decideBooking,reviewBooking,reviewPhoto,releaseExpiredBookings,bookingHandler,reportTicket,advanceTicket,roomPhotoAccess} from '../functions/bookings.mjs';

const require=createRequire(new URL('../functions/package.json',import.meta.url));
const {initializeApp,deleteApp}=require('firebase-admin/app');
const {getFirestore}=require('firebase-admin/firestore');
let env,app,db;
before(async()=>{
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw Error('Local emulator required');
  const projectId='demo-papikost';
  setLogLevel('silent');
  env=await initializeTestEnvironment({projectId,firestore:{rules:readFileSync(new URL('../firestore.rules',import.meta.url),'utf8')}});
  app=initializeApp({projectId},'booking-tests');
  db=getFirestore(app);
});
after(async()=>{await env?.cleanup(); if(app)await deleteApp(app);});
const client=id=>env.authenticatedContext(id).firestore();
const person=uid=>({uid,email:uid+'@example.test'});
const input=(uids=['p','q'])=>({requestId:randomUUID(),kamarId:'room',tipeSewa:uids.length?'PATUNGAN':'SOLO',
  durasiBulan:3,hargaDasar:900000,checkIn:new Date(Date.now()+86400000*7).toISOString().slice(0,10),
  roommates:uids.map(person),notes:'Pindah sore'});
beforeEach(async()=>{
  await env.clearFirestore();
  const batch=db.batch();
  for(const uid of ['r','p','q','x','o']){
    batch.set(db.doc('users/'+uid),{nama:uid,email:person(uid).email,isActive:true,verificationStatus:'TERVERIFIKASI',
      role:uid==='o'?'OWNER':'RENTER',dokumen:{ktpUrl:'private'}});
  }
  batch.set(db.doc('kost/room'),{ownerId:'o',name:'Kost A',availableRooms:2,verificationStatus:'ACC',
    isSplitBillAvailable:true,kapasitas:3,pricePerMonth:900000,imageUrls:['https://test.invalid/kost.jpg']});
  await batch.commit();
});
test('lookup normalizes email, minimizes disclosure, checks caller, candidate and quota',async()=>{
  const lookup=email=>lookupRoommate(db,'r',email);
  assert.deepEqual(await lookup(' P@example.TEST '),{...person('p'),nama:'p'});
  await db.doc('users/p').update({email:'P@Example.Test'});
  assert.deepEqual(await lookupRoommate(db,'r','p@example.test',async()=> 'p'),{...person('p'),nama:'p'});
  for (const email of [person('r').email,person('o').email,'none@example.test']) await assert.rejects(lookup(email));
  await db.doc('users/q').update({verificationStatus:'DITOLAK'});
  await assert.rejects(lookup(person('q').email));
  await db.doc('users/q').update({verificationStatus:'TERVERIFIKASI',isActive:false});
  await assert.rejects(lookup(person('q').email));
  await assert.rejects(lookupRoommate(db,'o',person('p').email));
  await db.doc('bookingLookupLimits/r').set({until:Date.now()+60000,count:15});
  await assert.rejects(lookup(person('x').email),e=>e.status===429);
  await assertFails(getDoc(doc(client('r'),'users','p')));
  await assertFails(getDoc(doc(client('r'),'bookingLookupLimits','r')));
});
test('submission rechecks group, ownership, price, capacity and eligibility with no partial writes',async()=>{
  for(const arg of [input(['p','p']),input(['r']),input(['o']),input(['p','q','x']),
    {...input(),hargaDasar:1},{...input(),durasiBulan:0},{...input(),roommates:[{uid:'p',email:person('x').email}]}]){
    await assert.rejects(submitBooking(db,'r',arg));
  }
  await db.doc('users/q').update({isActive:false});
  await assert.rejects(submitBooking(db,'r',input()));
  await db.doc('kost/room').update({availableRooms:0});
  await assert.rejects(submitBooking(db,'r',input([])));
  assert.equal((await db.collection('bookings').get()).size,0);
  assert.equal((await db.collection('notifications').get()).size,0);
});
test('split submission is atomic, retry-safe and private until final concurrent acceptance',async()=>{
  const arg=input();
  const [b,retry]=await Promise.all([submitBooking(db,'r',arg),submitBooking(db,'r',arg)]);
  assert.deepEqual(retry,b);
  const ref=db.doc('bookings/'+b.id);
  assert.equal(b.bookingStatus,'MENUNGGU_TEMAN');
  assert.equal((await ref.get()).get('hargaPerOrang'),300000);
  assert.equal((await ref.get()).get('durasiBulan'),3);
  assert.equal((await db.collection('notifications').get()).size,2);
  await assert.rejects(submitBooking(db,'r',input()));
  await assert.rejects(submitBooking(db,'r',{...arg,durasiBulan:4}));
  await assertFails(getDoc(doc(client('o'),'bookings',b.id)));
  await assertFails(getDoc(doc(client('x'),'bookings',b.id)));
  await assertSucceeds(getDoc(doc(client('r'),'bookings',b.id)));
  const owner=client('o'), bookings=collection(owner,'bookings');
  const queue=query(bookings,where('ownerId','==','o'),where('bookingStatus','==','MENUNGGU_OWNER'),orderBy('createdAt','desc'));
  assert.equal((await assertSucceeds(getDocs(queue))).size,0);
  await assertFails(getDocs(query(bookings,where('ownerId','==','o'))));
  await assertFails(updateDoc(doc(client('r'),'bookings',b.id),{bookingStatus:'MENUNGGU_OWNER'}));
  await assertFails(updateDoc(doc(client('p'),'notifications',b.id+'-p'),{inviteStatus:'ACC'}));
  const reply=uid=>answerInvite(db,uid,{bookingId:b.id,answer:'ACC'});
  await assert.rejects(reply('x'));
  await Promise.all([reply('p'),reply('q')]);
  assert.equal((await reply('p')).bookingStatus,'MENUNGGU_OWNER');
  assert.equal((await getDocs(queue)).size,1);
  assert.equal((await db.doc('kost/room').get()).get('availableRooms'),2);
});
test('rejection wins against a different pending invite and cancels once; stale reply cannot reopen',async()=>{
  const {id}=await submitBooking(db,'r',input());
  const reply=(uid,answer)=>answerInvite(db,uid,{bookingId:id,answer});
  const result=await Promise.allSettled([reply('p','TOLAK'),reply('q','ACC')]);
  assert.equal(result[0].status,'fulfilled');
  await reply('p','TOLAK');
  await assert.rejects(reply('p','ACC'));
  assert.equal((await db.doc('bookings/'+id).get()).get('bookingStatus'),'DITOLAK');
  assert.equal((await db.collection('notifications').where('recipientUid','==','r').get()).size,1);
  assert.notEqual((await db.doc('notifications/'+id+'-q').get()).get('inviteStatus'),'PENDING');
  const solo=await submitBooking(db,'r',input([]));
  assert.equal(solo.bookingStatus,'MENUNGGU_OWNER');
  assert.equal((await db.doc('bookings/'+solo.id).get()).get('hargaPerOrang'),900000);
  await assertFails(setDoc(doc(client('x'),'bookings','other'),{mainRenterId:'x'}));
});
test('an active legacy reservation blocks new submissions across the two collections',async()=>{
  await db.doc('users/r/reservationLocks/room').set({reservationId:'older'});
  await db.doc('reservations/older').set({status:'PENDING'});
  await assert.rejects(submitBooking(db,'r',input([])));
  await db.doc('reservations/older').update({status:'REJECTED'});
  await submitBooking(db,'r',input([]));
});

test('final acceptance rechecks all participants and a refusal releases the request',async()=>{
  const {id}=await submitBooking(db,'r',input());
  await answerInvite(db,'p',{bookingId:id,answer:'ACC'});
  await db.doc('users/p').update({isActive:false});
  await assert.rejects(answerInvite(db,'q',{bookingId:id,answer:'ACC'}));
  assert.equal((await db.doc('bookings/'+id).get()).get('bookingStatus'),'MENUNGGU_TEMAN');
  await answerInvite(db,'q',{bookingId:id,answer:'TOLAK'});
  assert.equal((await db.doc('notifications/'+id+'-p').get()).get('inviteStatus'),'DITUTUP');
});

const base = 'https://example.test/service';
async function prepareReview() {
  const batch=db.batch();
  batch.update(db.doc('kost/room'), {totalRooms:1,availableRooms:1,address:'Jl. Melati',city:'Medan'});
  batch.set(db.doc('rooms/room'), {ownerId:'o',isAvailable:true});
  for (const id of ['r','p','q']) {
    const path=base+'/v1/media/identity/'+id+'/';
    batch.update(db.doc('users/'+id), {noHp:'081',pekerjaan:'Guru',kotaAsal:'Medan',dokumen:{
      ktpUrl:path+'12345678-1234-4321-8765-123456789abc.jpg',
      kkUrl:path+'22345678-1234-4321-8765-123456789abc.jpg'}});
  }
  await batch.commit();
}
test('only the related owner reviews participants and fetches scoped private bytes while pending', async()=>{
  await prepareReview();
  const {id}=await submitBooking(db,'r',input(['p']));
  const review=uid=>reviewBooking(db,uid,{bookingId:id});
  await assert.rejects(review('o'));
  await answerInvite(db,'p',{bookingId:id,answer:'ACC'});
  await assert.rejects(review('x'));
  const details=await review('o');
  assert.deepEqual(details.participants.map(p=>p.uid),['r','p']);
  assert.equal(details.participants[1].noHp,'081');
  assert.ok(!JSON.stringify(details).includes('/media/'));
  const request={bookingId:id,participantUid:'p',kind:'kk'};
  const bytes=Buffer.from([255,216,255,225]);
  const fetchPhoto=(overrides={},down=async()=>bytes,uid='o')=>reviewPhoto(db,uid,{...request,...overrides},base,down);
  for(const change of [{participantUid:'x'},{kind:'sertifikat'}]) await assert.rejects(fetchPhoto(change));
  await assert.rejects(fetchPhoto({},undefined,'x'));
  assert.deepEqual(await fetchPhoto({},async(id,fmt)=>{
    assert.equal(id,'papikost/identity/p/22345678-1234-4321-8765-123456789abc');
    assert.equal(fmt,'jpg'); return bytes;
  }),bytes);
  const publicId = 'papikost/publicIdentity/p/22345678-1234-4321-8765-123456789abc';
  await db.doc('users/p').update({'dokumen.kkUrl':'https://res.cloudinary.com/u4uspioj/image/upload/v1/' + publicId + '.jpg'});
  await assert.rejects(fetchPhoto());
  await db.doc('users/p').update({isActive:false});
  await assert.rejects(fetchPhoto());
  await db.doc('users/p').update({isActive:true,'dokumen.kkUrl':base+'/v1/media/identity/q/12345678-1234-4321-8765-123456789abc.jpg'});
  await assert.rejects(fetchPhoto());
  await assert.rejects(fetchPhoto({kind:'ktp'},async()=>{
    await decideBooking(db,'o',{bookingId:id,decision:'TOLAK'}); return bytes;
  }));
  await assert.rejects(review('o'));
  await assert.rejects(fetchPhoto({kind:'ktp'}));
  await decideBooking(db,'o',{bookingId:id,decision:'TOLAK'});
  assert.equal((await db.doc('kost/room').get()).get('availableRooms'),1);
  assert.equal((await db.collection('notifications').where('type','==','STATUS_BOOKING').get()).size,2);
  assert.ok(!(await db.doc('users/r/bookingLocks/room').get()).exists);
  await assertSucceeds(getDoc(doc(client('r'),'bookings',id)));
  await assertFails(getDoc(doc(client('p'),'bookings',id)));
});

test('last unit is consumed once across concurrent bookings, and approval is idempotent',async()=>{
  await prepareReview();
  const a=await submitBooking(db,'r',input([])), b=await submitBooking(db,'x',input([]));
  const decide=(id,uid='o')=>decideBooking(db,uid,{bookingId:id,decision:'ACC'});
  await assert.rejects(decide(a.id,'p'));
  await db.doc('users/o').update({isActive:false});
  await assert.rejects(decide(a.id));
  await db.doc('users/o').update({isActive:true});
  const results=await Promise.allSettled([decide(a.id),decide(b.id)]);
  assert.equal(results.filter(r=>r.status==='fulfilled').length,1);
  const winner=results[0].status==='fulfilled'?a:b, loser=winner===a?b:a;
  await decide(winner.id);
  assert.equal((await db.doc('kost/room').get()).get('availableRooms'),0);
  assert.equal((await db.doc('rooms/room').get()).get('isAvailable'),false);
  assert.equal((await db.collection('notifications').get()).size,1);
  assert.equal((await db.doc('bookings/'+loser.id).get()).get('bookingStatus'),'MENUNGGU_OWNER');
  await assert.rejects(reviewBooking(db,'o',{bookingId:winner.id}));
  await assert.rejects(decideBooking(db,'o',{bookingId:winner.id,decision:'TOLAK'}));
});

test('approved split rooms are visible to members and expiry releases the unit and lock only once',async()=>{
  await prepareReview();
  const {id}=await submitBooking(db,'r',input());
  const members=uid=>getDocs(query(collection(client(uid),'bookings'),where('bookingStatus','==','DISETUJUI'),
    where('roommateUids','array-contains',uid)));
  assert.equal((await members('p')).size,0);
  for(const uid of ['q','p'])await answerInvite(db,uid,{bookingId:id,answer:'ACC'});
  await db.doc('users/q').update({verificationStatus:'DITOLAK'});
  await assert.rejects(decideBooking(db,'o',{bookingId:id,decision:'ACC'}));
  await db.doc('users/q').update({verificationStatus:'TERVERIFIKASI'});
  await decideBooking(db,'o',{bookingId:id,decision:'ACC'});
  for(const uid of ['p','q'])assert.equal((await members(uid)).size,1);
  await assertFails(getDoc(doc(client('x'),'bookings',id)));
  await assertFails(getDocs(query(collection(client('x'),'bookings'),where('roommateUids','array-contains','p'))));
  assert.equal((await getDocs(query(collection(client('r'),'bookings'),where('mainRenterId','==','r'),where('bookingStatus','==','DISETUJUI')))).size,1);
  const notices=await db.collection('notifications').where('type','==','STATUS_BOOKING').get();
  assert.deepEqual(notices.docs.map(n=>n.get('recipientUid')).sort(),['p','q','r']);
  const snap=await db.doc('bookings/'+id).get();
  assert.equal(snap.get('roomDetails').alamat,'Jl. Melati');
  const end=snap.get('checkOutDate').toMillis();
  assert.equal((await releaseExpiredBookings(db,new Date(end-7*3600000-1))).released,0);
  const results=await Promise.all([releaseExpiredBookings(db,new Date(end)),releaseExpiredBookings(db,new Date(end))]);
  assert.equal(results.reduce((n,r)=>n+r.released,0),1);
  assert.equal((await db.doc('kost/room').get()).get('availableRooms'),1);
  assert.equal((await db.doc('rooms/room').get()).get('isAvailable'),true);
  assert.equal((await db.doc('bookings/'+id).get()).get('inventoryHeld'),false);
  assert.equal((await db.doc('users/r/bookingLocks/room').get()).exists,false);
});

test('owner HTTP review serves only private image bytes and revokes access after the decision',async t=>{
  await prepareReview();
  const {id}=await submitBooking(db,'r',input([]));
  const photo=Buffer.from([255,216,255,224]);
  const handler=bookingHandler({baseUrl:base, db:()=>db, verify:async token=>({uid:token}),download:async()=>photo});
  const server=createServer((req,res)=>handler(req,res,()=>{res.writeHead(404);res.end();}));
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>{server.close(resolve);server.closeAllConnections();}));
  const request=(action,data,uid='o')=>fetch('http://127.0.0.1:'+server.address().port+'/service/v1/bookings/'+action,{
    method:'POST',headers:{Authorization:'Bearer '+uid,'Content-Type':'application/json'},body:JSON.stringify({bookingId:id,...data})});
  const metadata=await request('review',{});
  assert.equal(metadata.status,200);
  assert.equal((await metadata.json()).participants[0].nama,'r');
  const args={participantUid:'r',kind:'ktp'};
  assert.equal((await request('document',args,'q')).status,403);
  const image=await request('document',args);
  assert.equal(image.headers.get('Content-Type'),'image/jpeg');
  assert.match(image.headers.get('Cache-Control'),/no-store/);
  assert.deepEqual(Buffer.from(await image.arrayBuffer()),photo);
  assert.equal((await request('decide',{decision:'ACC'})).status,200);
  assert.equal((await request('document',args)).status,409);
  assert.equal((await request('review',{})).status,409);
});

test('approving a legacy listing with no rooms projection uses only the existing stock',async()=>{
  const k=db.doc('kost/room');
  await k.set({ownerId:'o',name:'Kamar lama',availableRooms:2,totalRooms:2,verificationStatus:'ACC',pricePerMonth:900000});
  const {id}=await submitBooking(db,'x',input([]));
  await decideBooking(db,'o',{bookingId:id,decision:'ACC'});
  assert.equal((await k.get()).get('availableRooms'),1);
  assert.equal((await db.doc('rooms/room').get()).exists,false);
});

test('roommates report during their lease, owner processes once, archive and private evidence respect membership', async () => {
  const room = db.doc('bookings/lease'), base = 'https://example.test';
  const start = new Date(Date.now()-2*86400000), end = new Date(Date.now()+2*86400000);
  await room.set({bookingStatus:'DISETUJUI', checkInDate:start, checkOutDate:end, mainRenterId:'r',
    roommates:[{uid:'p',statusInvite:'ACC'}], roommateUids:['p'], kamarId:'room', namaKost:'Melati',ownerId:'o'});
  const fotoUrl = base+'/v1/media/roomTicket/p/lease_'+randomUUID()+'.png';
  const form = {requestId:randomUUID(),bookingId:'lease',judul:'Kran bocor',deskripsi:'Air mengalir di bawah wastafel.',kategori:'AIR',fotoUrl};
  const submit = (uid,fields={}) => reportTicket(db,uid,{...form,...fields},base);
  await assert.rejects(submit('x',{fotoUrl:null}), e=>e.status===403);
  await assert.rejects(submit('r'), e=>e.status===400);
  assert.equal(await roomPhotoAccess(db,'o','lease','p',fotoUrl), false);
  const [one,two] = await Promise.all([submit('p'), submit('p')]);
  assert.equal(one.id,two.id);
  assert.equal(await roomPhotoAccess(db,'o','lease','p',fotoUrl),true);
  assert.equal(await roomPhotoAccess(db,'r','lease','p',fotoUrl),true);
  assert.equal(await roomPhotoAccess(db,'x','lease','p',fotoUrl),false);
  const list = id=>getDocs(query(collection(client(id),'tickets'),where('bookingId','==','lease')));
  await assertSucceeds(list('r'));
  await assertSucceeds(list('p'));
  await assertFails(list('x'));
  const ref = doc(client('p'),'tickets',one.id);
  await assertFails(updateDoc(ref,{status:'SELESAI'}));
  const step = (uid,status)=>advanceTicket(db,uid,{ticketId:one.id,status});
  await assert.rejects(step('o','SELESAI'));
  await assert.rejects(step('x','DIPROSES'));
  await Promise.all([step('o','DIPROSES'),step('o','DIPROSES')]);
  await step('o','SELESAI');
  await assert.rejects(step('o','DIPROSES'));
  const notices = await db.collection('notifications').where('referenceId','==',one.id).get();
  assert.deepEqual(notices.docs.map(d=>d.get('recipientUid')).sort(),['o','p','p']);
  for (const change of [{checkOutDate:start},{checkOutDate:end,checkInDate:end},{checkInDate:start,bookingStatus:'DITOLAK'}]) {
    await room.update(change);
    await assert.rejects(submit('p'),e=>e.status===403);
    await assertFails(list('p'));
    assert.equal(await roomPhotoAccess(db,'p','lease','p',fotoUrl),false);
  }
});

test('solo report without attachment stays private and the owner can finish repairs after checkout', async () => {
  const room = db.doc('bookings/solo');
  const yesterday = new Date(Date.now()-2*86400000);
  await room.set({bookingStatus:'DISETUJUI', checkInDate:yesterday, checkOutDate:new Date(Date.now()+2*86400000),
    mainRenterId:'r',roommates:[],roommateUids:[],kamarId:'room',namaKost:'Melati',ownerId:'o'});
  const input = {bookingId:'solo',requestId:randomUUID(),judul:'Atap bocor',deskripsi:'Air hujan masuk lewat atap.',kategori:'STRUKTUR'};
  const send = ()=>reportTicket(db,'r',input,'https://example.test');
  await db.doc('users/r').update({isActive:false});
  await assert.rejects(send(), e=>e.status===403);
  await db.doc('users/r').update({isActive:true});
  const {id} = await send();
  assert.equal((await db.doc('tickets/'+id).get()).get('fotoUrl'),null);
  await assert.rejects(reportTicket(db,'r',{...input,judul:'Atap retak'},'https://example.test'),e=>e.status===409);
  await assertFails(setDoc(doc(client('r'),'tickets','invented'),{...input,status:'MENUNGGU'}));
  await room.update({checkOutDate:yesterday});
  await assertSucceeds(getDoc(doc(client('r'),'tickets',id)));
  await assertFails(getDoc(doc(client('x'),'tickets',id)));
  await assertSucceeds(getDocs(query(collection(client('o'),'tickets'),where('ownerId','==','o'))));
  await advanceTicket(db,'o',{ticketId:id,status:'DIPROSES'});
  await advanceTicket(db,'o',{ticketId:id,status:'SELESAI',ownerNote:'Sudah ditambal'});
  assert.equal((await db.doc('tickets/'+id).get()).get('ownerNote'),'Sudah ditambal');
});

test('Spark clients submit, answer, race approvals and report without server privileges', async()=>{
  const id='r_'+randomUUID(), tId='p_'+randomUUID(), room='room';
  const renter=client('r'),friend=client('p'),owner=client('o');
  const booking=c=>doc(c,'bookings',id), ticket=c=>doc(c,'tickets',tId);
  const instant=new Date();instant.setUTCHours(0,0,0,0);
  const end=new Date(instant);end.setUTCMonth(end.getUTCMonth()+1,1);
  end.setUTCDate(Math.min(instant.getUTCDate(),new Date(Date.UTC(end.getUTCFullYear(),end.getUTCMonth()+1,0)).getUTCDate()));
  const k={totalRooms:1,ownerId:'o',ownerName:'O',name:'Kost A',city:'Medan',address:'Jl. A',pricePerMonth:900000,availableRooms:1,kapasitas:3,
    facilities:['WiFi'], imageUrls:[],isSplitBillAvailable:true,verificationStatus:'ACC', createdAt:new Date()};
  await db.doc('kost/room').set(k);
  await db.doc('rooms/room').set({id:room,ownerId:'o',ownerName:'O',namaKost:k.name,daerah:k.city,alamat:k.address,hargaDasar:k.pricePerMonth,
    kapasitas:k.kapasitas,fasilitas:k.facilities,fotoUrls:[],bisaPatungan:true,isAvailable:true,createdAt:k.createdAt});
  for(const uid of ['r','p','o']) await db.doc('users/'+uid).update({name:uid,phone:'08'});
  const directory=env.authenticatedContext('p',{email:'p@example.test'}).firestore();
  await assertSucceeds(setDoc(doc(directory,'roommateDirectory','p@example.test'),{uid:'p',nama:'p'}));
  await assertSucceeds(getDoc(doc(renter,'roommateDirectory','p@example.test')));
  await assertFails(getDocs(collection(renter,'roommateDirectory')));
  const group={schema:2,mainRenterId:'r',mainRenterName:'r',ownerId:'o',kamarId:room,namaKost:k.name,fotoKamar:'',durasiBulan:1,
    checkInDate:Timestamp.fromDate(instant),checkOutDate:Timestamp.fromDate(end),hargaDasar:900000,hargaPerOrang:450000,notes:'',accepted:[],
    roommates:[{uid:'p',nama:'p'}],roommateUids:['p'],bookingStatus:'MENUNGGU_TEMAN',createdAt:serverTimestamp()};
  function invitation(price){
    const batch=writeBatch(renter);
    batch.set(booking(renter),{...group,hargaDasar:price});
    batch.set(doc(renter,'bookings',id,'reviewCards','r'),{uid:'r',available:true,nama:'r',email:'r@example.test',noHp:'08',pekerjaan:'',kotaAsal:''});
    batch.set(doc(renter,'users/r/bookingLocks/room'),{bookingId:id});
    const notice=id+'-p-MENUNGGU_TEMAN';
    batch.set(doc(renter,'notifications',notice),{id:notice,recipientUid:'p',referenceId:id,type:'INVITE_PATUNGAN',title:'Undangan sewa patungan',
      message:'MENUNGGU_TEMAN',isRead:false,createdAt:serverTimestamp(),inviteStatus:'PENDING',hargaPerOrang:450000});
    return batch.commit();
  }
  await assertFails(invitation(1)); await assertSucceeds(invitation(900000));
  await assertFails(getDoc(booking(client('x'))));
  await assertFails(updateDoc(booking(renter),{accepted:['p'],bookingStatus:'MENUNGGU_OWNER'}));
  const reply=writeBatch(friend);
  await assertFails(updateDoc(booking(friend),{accepted:['p'],lockedMembers:['p'],bookingStatus:'MENUNGGU_OWNER'}));
  reply.update(booking(friend),{accepted:['p'],lockedMembers:['p'],bookingStatus:'MENUNGGU_OWNER'});
  reply.set(doc(friend,'users/p/bookingLocks/room'),{bookingId:id});
  reply.update(doc(friend,'notifications',id+'-p-MENUNGGU_TEMAN'),{isRead:true,inviteStatus:'ACC'});
  reply.set(doc(friend,'bookings',id,'reviewCards','p'),{uid:'p',available:true,nama:'p',email:'p@example.test',noHp:'08',pekerjaan:'',kotaAsal:''});
  await assertSucceeds(reply.commit());
  const card=c=>doc(c,'bookings',id,'reviewCards','p');
  await assertSucceeds(getDoc(card(owner))); await assertFails(getDoc(card(renter)));
  await assertFails(updateDoc(booking(owner),{bookingStatus:'DISETUJUI'}));
  const approve=()=>runTransaction(owner,async tx=>{
    if((await tx.get(booking(owner))).data().bookingStatus==='DISETUJUI')return;
    const ref=doc(owner,'kost/room');
    const before=(await tx.get(ref)).data();
    tx.update(ref,{availableRooms:before.availableRooms-1,lastSplitBookingId:id,updatedAt:serverTimestamp()});
    tx.update(doc(owner,'rooms/room'),{isAvailable:false});
    tx.update(booking(owner),{bookingStatus:'DISETUJUI',inventoryHeld:true});
  });
  const decisions=await Promise.allSettled([approve(),approve()]);
  assert(decisions.some(result=>result.status==='fulfilled'));
  for(const result of decisions) if(result.status==='rejected'){
    assert(['permission-denied','aborted'].includes(result.reason.code));
    assert.equal((await getDoc(booking(owner))).data().bookingStatus,'DISETUJUI');
  }
  assert.equal((await db.doc('kost/room').get()).get('availableRooms'),0);
  await assertFails(getDoc(card(owner)));
  const report={id:tId,bookingId:id,judul:'Lampu mati',deskripsi:'Lampu kamar sudah padam.',kategori:'LISTRIK',fotoUrl:null,ownerId:'o',
    renterId:'p',renterName:'p',kamarId:room,namaKost:k.name,status:'MENUNGGU',createdAt:serverTimestamp()};
  await assertFails(setDoc(ticket(client('x')),report));
  await assertSucceeds(setDoc(ticket(friend),report));
  await assertFails(updateDoc(ticket(owner),{status:'SELESAI',updatedAt:serverTimestamp(),ownerNote:''}));
  for(const status of ['DIPROSES','SELESAI'])await assertSucceeds(updateDoc(ticket(owner),{status,updatedAt:serverTimestamp(),ownerNote:''}));
  await db.doc('bookings/'+id).update({checkOutDate:new Date(Date.now()-86400000)});
  await assertSucceeds(getDoc(ticket(friend)));
  await assertFails(getDoc(ticket(renter)));
  await db.doc('users/p').update({isActive:false});
  await assertFails(getDoc(ticket(friend)));
  await assertFails(getDoc(booking(friend)));
});
test('Spark invite replies commit booking, inbox and sender receipt atomically', async () => {
  const id = 'r_' + randomUUID();
  const inviteId = id + '-p'; // Existing schema-2 notice with a noncanonical ID.
  const booking = db.doc('bookings/' + id);
  const invite = db.doc('notifications/' + inviteId);
  const friend = client('p');
  const sender = client('r');
  const receipt = id + '-p-ACC';
  const receiptData = {id:receipt, referenceId:id, recipientUid:'r', type:'JAWABAN_PATUNGAN',
    title:'Undangan patungan diterima', message:'Teman menerima undangan sewa Kost A.', isRead:false, createdAt:serverTimestamp()};
  await booking.set({schema:2, roommateUids:['p'], accepted:[], mainRenterId:'r', ownerId:'o',
    kamarId:'room', namaKost:'Kost A', bookingStatus:'MENUNGGU_TEMAN'});
  await invite.set({recipientUid:'p', referenceId:id, type:'INVITE_PATUNGAN', inviteStatus:'PENDING', isRead:false});
  await db.doc('users/p').update({name:'p',phone:'08'});
  await db.doc('users/r/bookingLocks/room').set({bookingId:id});
  const reply = (actor, decision, recipient='r') => runTransaction(actor, async tx => {
    const notice = doc(actor,'notifications',inviteId);
    if ((await tx.get(notice)).data().inviteStatus === decision) return;
    const ref = doc(actor,'bookings',id);
    await tx.get(ref);
    tx.update(notice,{inviteStatus:decision,isRead:true});
    if (decision === 'ACC') {
      tx.update(ref,{accepted:['p'],lockedMembers:['p'],bookingStatus:'MENUNGGU_OWNER'});
      tx.set(doc(actor,'users/p/bookingLocks/room'),{bookingId:id});
      tx.set(doc(actor,'bookings',id,'reviewCards','p'),{uid:'p',available:true,nama:'p',email:'p@example.test',noHp:'08',pekerjaan:'',kotaAsal:''});
      tx.set(doc(actor,'notifications',receipt),{...receiptData,recipientUid:recipient});
    } else {
      tx.update(ref,{accepted:[],bookingStatus:'DITOLAK'});
      tx.delete(doc(actor,'users/r/bookingLocks/room'));
    }
    const target = decision === 'ACC' ? 'o' : 'r';
    const message = decision === 'ACC' ? 'MENUNGGU_OWNER' : 'DITOLAK';
    const eventId = id + '-' + target + '-' + message;
    tx.set(doc(actor,'notifications',eventId),{id:eventId, referenceId:id, recipientUid:target,
      type:'BOOKING',title:'Pengajuan sewa',message,isRead:false,createdAt:serverTimestamp()});
  });
  await assertFails(setDoc(doc(friend,'notifications',receipt),receiptData));
  await assertFails(reply(client('x'),'TOLAK'));
  await assertFails(reply(friend,'ACC','x'));
  assert.equal((await invite.get()).get('inviteStatus'),'PENDING');
  // A renter can receive an invitation while their own application holds this room.
  const otherId = 'p_' + randomUUID();
  const other = doc(friend,'bookings',otherId);
  const lock = doc(friend,'users/p/bookingLocks/room');
  await db.doc('bookings/'+otherId).set({schema:2, mainRenterId:'p', kamarId:'room',
    ownerId:'o',roommateUids:['r'],accepted:[],bookingStatus:'MENUNGGU_TEMAN'});
  await db.doc('users/p/bookingLocks/room').set({bookingId:otherId});
  const oldNotice = otherId+'-r-MENUNGGU_TEMAN';
  await db.doc('notifications/'+oldNotice).set({referenceId:otherId,recipientUid:'r',
    type:'INVITE_PATUNGAN',inviteStatus:'PENDING'});
  await assertFails(reply(friend,'ACC'));
  assert.equal((await invite.get()).get('inviteStatus'),'PENDING');
  const own = await assertSucceeds(getDocs(query(collection(friend,'bookings'),
    where('mainRenterId','==','p'),where('kamarId','==','room'))));
  assert(own.docs.some(d=>d.id===otherId));
  const cancel = writeBatch(friend);
  cancel.update(other,{accepted:[],bookingStatus:'DITOLAK',cancelledBy:'p'});
  cancel.delete(lock);
  cancel.update(doc(friend,'notifications',oldNotice),{inviteStatus:'DITUTUP'});
  const closedId = otherId+'-r-DITOLAK';
  cancel.set(doc(friend,'notifications',closedId),{id:closedId,referenceId:otherId,
    recipientUid:'r',type:'BOOKING',title:'Pengajuan sewa',message:'DITOLAK',isRead:false,createdAt:serverTimestamp()});
  await assertSucceeds(cancel.commit());
  await assertSucceeds(reply(friend,'ACC'));
  await assertSucceeds(reply(friend,'ACC'));
  assert.equal((await getDoc(doc(sender,'notifications',receipt))).data().recipientUid,'r');
  assert.equal((await invite.get()).get('inviteStatus'),'ACC');
  await assertFails(reply(friend,'TOLAK'));
  await booking.update({accepted:[],lockedMembers:[],bookingStatus:'MENUNGGU_TEMAN'});
  await invite.update({inviteStatus:'PENDING'});
  await assertSucceeds(reply(friend,'TOLAK'));
  await assertSucceeds(reply(friend,'TOLAK'));
  assert.equal((await booking.get()).get('bookingStatus'),'DITOLAK');
  assert.equal((await invite.get()).get('inviteStatus'),'TOLAK');
  assert.equal((await getDoc(doc(sender,'notifications',id+'-r-DITOLAK'))).data().message,'DITOLAK');
});

test('Spark invite replies keep archived booking profiles private', async () => {
  const id = 'a'.repeat(64);
  await db.doc('bookings/' + id).set({
    mainRenterId:'r', ownerId:'o', roommateUids:['p'], bookingStatus:'MENUNGGU_TEMAN',
    roommates:[{uid:'p', email:'p@example.test', statusInvite:'PENDING'}],
  });
  await db.doc('notifications/' + id + '-p').set({
    type:'INVITE_PATUNGAN', recipientUid:'p', referenceId:id, inviteStatus:'PENDING',
  });
  const p = client('p');
  await assertSucceeds(getDoc(doc(p,'notifications',id+'-p')));
  await assertFails(getDoc(doc(p,'bookings',id)));
});
