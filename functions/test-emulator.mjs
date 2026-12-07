import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { test } from 'node:test';
import { Writable } from 'node:stream';
import { v2 as cloudinary } from 'cloudinary';
import { reviewPhoto } from './bookings.mjs';

const projectId = 'demo-papikost';
if (process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:18086' ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST !== '127.0.0.1:19199') {
  throw Error('Dedicated test emulators required');
}
const fixturesApp = initializeApp({ projectId }, 'stage8-fixtures');
const db = getFirestore(fixturesApp);
const base = 'http://127.0.0.1:15001/demo-papikost/asia-southeast2/api';
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=', 'base64');

async function account(role, status) {
  const email = randomUUID()+'@example.test', password = randomUUID();
  const response = await fetch('http://127.0.0.1:19199/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo', {
    method:'POST', headers:{'Content-Type':'application/json'},
    body: JSON.stringify({email, password,returnSecureToken:true}),
  });
  assert.equal(response.status,200);
  const {localId:uid,idToken:token} = await response.json();
  await db.doc('users/'+uid).set({role,email,isActive:true,name:'Fixture',verificationStatus:status});
  return {uid, token, email, password};
}

test('Functions Emulator accepts HTTP v1 routes and requires a valid session', async () => {
  const health = await fetch(base+'/health');
  assert.equal(health.status,200);
  assert.deepEqual(await health.json(),{ok:true});
  for (const action of ['lookup','submit','answer','review','document','decide','report','advanceTicket']) {
    assert.equal((await fetch(base+'/v1/bookings/'+action,{method:'POST'})).status,401, action);
  }
  for (const purpose of ['kost','room','facility','avatar','ticket','verification','identity','roomTicket']) {
    assert.equal((await fetch(base+'/v1/photos/'+purpose,{method:'POST'})).status,401,purpose);
  }
  assert.equal((await fetch(base+'/v1/media/identity/dummy/dummy.png')).status,401);
  assert.equal((await fetch(base+'/v1/papibot/chat',{method:'POST'})).status,401);
  assert.equal((await fetch(base+'/v1/admin/accounts/test',{method:'DELETE'})).status,401);
  assert.equal((await fetch(base+'/v1/photos/identity',{method:'POST'})).status,401);
  const user=await account('RENTER','BELUM_UPLOAD');
  const result=await fetch(base+'/v1/papibot/chat',{method:'POST',
    headers:{Authorization:'Bearer '+user.token,'Content-Type':'application/json'},
    body:JSON.stringify({message:'kost 2 juta'})});
  assert.equal(result.status,200);
});

test('patungan, owner decision, inventory and ticket survive a fresh renter session', async () => {
  const renter = await account('RENTER','TERVERIFIKASI');
  const friend = await account('RENTER','TERVERIFIKASI');
  const owner = await account('OWNER','TERVERIFIKASI');
  const listing = db.collection('kost').doc();
  await listing.create({ownerId:owner.uid,name:'Kost Dummy',verificationStatus:'ACC',pricePerMonth:900000,
    totalRooms:1,availableRooms:1,isSplitBillAvailable:true,kapasitas:2});
  await db.doc('rooms/'+listing.id).create({ownerId:owner.uid,isAvailable:true});
  async function post(action,actor,data) {
    const response = await fetch(base+'/v1/bookings/'+action,{method:'POST',
      headers:{Authorization:'Bearer '+actor.token,'Content-Type':'application/json'},body:JSON.stringify(data)});
    const result = await response.json();
    assert.equal(response.status,200,action+' '+(result.message ?? ''));
    return result;
  }
  const candidate = await post('lookup',renter,{email:friend.email});
  assert.equal(candidate.uid,friend.uid);
  const checkIn = new Date(Date.now()+7*3600000).toISOString().slice(0,10);
  const {id:bookingId} = await post('submit',renter,{requestId:randomUUID(),kamarId:listing.id,tipeSewa:'PATUNGAN',
    durasiBulan:1,checkIn,hargaDasar:900000,roommates:[candidate]});
  await post('answer',friend,{bookingId,answer:'ACC'});
  assert.equal((await post('review',owner,{bookingId})).participants.length,2);
  await post('decide',owner,{bookingId,decision:'ACC'});
  await post('decide',owner,{bookingId,decision:'ACC'});
  assert.equal((await listing.get()).get('availableRooms'),0);
  assert.equal((await db.doc('rooms/'+listing.id).get()).get('isAvailable'),false);
  const {id:ticketId} = await post('report',friend,{bookingId,requestId:randomUUID(),kategori:'AIR',
    judul:'Keran rusak',deskripsi:'Keran kamar dummy perlu diperbaiki.'});
  for (const status of ['DIPROSES','SELESAI']) await post('advanceTicket',owner,{ticketId,status});
  const login = await fetch('http://'+process.env.FIREBASE_AUTH_EMULATOR_HOST+
    '/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo',{method:'POST',
    headers:{'Content-Type':'application/json'},body:JSON.stringify({email:friend.email,password:friend.password,returnSecureToken:true})});
  assert.equal(login.status,200);
  const {idToken} = await login.json();
  for (const [path,field,value] of [['bookings/'+bookingId,'bookingStatus','DISETUJUI'],['tickets/'+ticketId,'status','SELESAI']]) {
    const stored = await fetch('http://'+process.env.FIRESTORE_EMULATOR_HOST+'/v1/projects/'+projectId+
      '/databases/(default)/documents/'+path,{headers:{Authorization:'Bearer '+idToken}});
    assert.equal(stored.status,200);
    assert.equal((await stored.json()).fields[field].stringValue,value);
  }
});

test('admin deletion removes an emulator login only after suspension and retains its media references', async () => {
  const admin = await account('ADMIN','TERVERIFIKASI'), renter = await account('RENTER','DITOLAK');
  const ref = db.doc('users/' + renter.uid);
  const remove = actor => fetch(base+'/v1/admin/accounts/'+renter.uid,{
    method:'DELETE',headers:{Authorization:'Bearer '+actor.token}
  });
  assert.equal((await remove(renter)).status,403);
  assert.equal((await remove(admin)).status,409);
  await ref.update({isActive:false, dokumen:{kkUrl:'dummy-retained-reference'}});
  assert.equal((await remove(admin)).status,200);
  await assert.rejects(getAuth(fixturesApp).getUser(renter.uid), e=>e.code==='auth/user-not-found');
  assert.equal((await ref.get()).exists,false);
  const removed = await db.doc('removedAccounts/'+renter.uid).get();
  assert.equal(removed.get('retainedMedia.documents.kkUrl'),'dummy-retained-reference');
  assert.equal((await remove(admin)).status,200);
});

test('historical booking documents remain scoped to the participant and pending review', async () => {
  const owner = await account('OWNER', 'TERVERIFIKASI');
  const renter = await account('RENTER', 'TERVERIFIKASI');
  const current = 'https://asia-southeast2-demo-papikost.cloudfunctions.net/api';
  const old = 'https://historical.example';
  const file = randomUUID();
  const path = '/v1/media/identity/' + renter.uid + '/' + file + '.png';
  const booking = db.collection('bookings').doc();
  await booking.create({ownerId: owner.uid, mainRenterId: renter.uid, bookingStatus: 'MENUNGGU_OWNER'});
  await db.doc('users/' + renter.uid).update({'dokumen.kkUrl': old + path});
  const input = {bookingId: booking.id, participantUid: renter.uid, kind: 'kk'};
  const read = (uid, download) => reviewPhoto(db, uid, input, current, download);
  await assert.rejects(read(owner.uid), e => e.status === 404);
  await db.doc('config/media').create({backendBase: current, legacyBackendBase: old});
  await assert.rejects(read(renter.uid), e => e.status === 403);
  assert.deepEqual(await read(owner.uid, async (id, format) => {
    assert.equal(id, 'papikost/identity/' + renter.uid + '/' + file);
    assert.equal(format, 'png');
    return png;
  }), png);
  const solo = db.collection('reservations').doc();
  await solo.create({ownerId:owner.uid, renterId:renter.uid, kostName:'Kost Dummy', status:'PENDING'});
  const soloInput = {...input, source:'reservations', bookingId:solo.id};
  assert.deepEqual(await reviewPhoto(db, owner.uid, soloInput, current, async () => png),png);
  await assert.rejects(reviewPhoto(db, renter.uid, soloInput, current, async () => png), e=>e.status===403);
  await solo.update({status:'APPROVED'});
  const notice = db.doc('notifications/solo-decision-'+solo.id);
  const deadline = Date.now()+30000;
  let decisionNotice;
  do {
    decisionNotice = (await notice.get()).data();
    if (decisionNotice) break;
    await new Promise(resolve => setTimeout(resolve,250));
  } while (Date.now()<deadline);
  assert.equal(decisionNotice?.recipientUid,renter.uid);
  assert.equal(decisionNotice?.referenceId,solo.id);
  await assert.rejects(reviewPhoto(db, owner.uid, soloInput, current, async () => png), e=>e.status===409);
  await assert.rejects(read(owner.uid, async () => {
    await booking.update({bookingStatus: 'DITOLAK'});
    return png;
  }), e => e.status === 409);
});

test('HTTP media workflow with dummy images and optional live providers', async t => {
  // Keep real provider credentials outside the Firebase CLI and its debug logs.
  const liveMedia = process.env.TEST_LIVE_MEDIA === '1';
  const liveChat = process.env.TEST_LIVE_CHAT === '1';
  const settings = liveMedia || liveChat ? parseEnv(readFileSync(process.env.PAPIKOST_TEST_ENV_FILE,'utf8')) : {};
  if (!liveMedia) {
    const assets = new Map();
    t.mock.method(cloudinary.uploader, 'upload_stream', (options, callback) => new Writable({
      write(bytes, encoding, done) {
        assets.set(options.public_id, {bytes:Buffer.from(bytes), type:options.type});
        callback(null, {public_id:options.public_id, format:'png', type:options.type,
          secure_url:'https://res.cloudinary.com/demo/image/upload/' + options.public_id + '.png'});
        done();
      }
    }));
    t.mock.method(cloudinary.utils, 'private_download_url', (id, format, options) => {
      const asset = assets.get(id);
      assert.equal(asset.type, 'authenticated');
      assert.equal(options.type, asset.type);
      return 'data:image/png;base64,' + asset.bytes.toString('base64');
    });
  }
  const keys = [
    ...(process.env.TEST_LIVE_MEDIA === '1' ? ['CLOUDINARY_CLOUD_NAME','CLOUDINARY_API_KEY','CLOUDINARY_API_SECRET'] : []),
    ...(process.env.TEST_LIVE_CHAT === '1' ? ['GEMINI_API_KEY'] : []),
  ];
  for (const key of keys) {
    assert.ok(settings[key],key+' missing');
    process.env[key]=settings[key];
  }
  process.env.GCLOUD_PROJECT=projectId;
  const {api} = await import('./index.mjs');
  const server=createServer(async(req,res)=>{
    const chunks=[];
    for await(const chunk of req) chunks.push(chunk);
    req.rawBody=Buffer.concat(chunks);
    await api(req,res);
  });
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>server.close(resolve)));
  const base='http://127.0.0.1:'+server.address().port;
  const owner=await account('OWNER','TERVERIFIKASI'), renter=await account('RENTER','BELUM_UPLOAD');
  if (settings.GEMINI_MODEL) process.env.GEMINI_MODEL=settings.GEMINI_MODEL;
  if (process.env.TEST_LIVE_CHAT === '1') await t.test('PapiBot answers a synthetic catalog question',async()=>{
    const response=await fetch(base+'/v1/papibot/chat',{method:'POST',
      headers:{'Content-Type':'application/json',Authorization:'Bearer '+renter.token},
      body:JSON.stringify({message:'Apakah tersedia kost dengan fasilitas WiFi?'})});
    assert.equal(response.status,200);
  });
  await db.doc('config/media').set({backendBase:'https://asia-southeast2-demo-papikost.cloudfunctions.net/api'}, {merge:true});
  const bookingId=randomUUID();
  await db.doc('reservations/'+bookingId).set({renterId:renter.uid,status:'APPROVED'});
  await db.doc('bookings/'+bookingId).set({mainRenterId:renter.uid,ownerId:owner.uid,bookingStatus:'DISETUJUI',
    checkInDate:Timestamp.fromMillis(Date.now()-86400000*2),checkOutDate:Timestamp.fromMillis(Date.now()+86400000*2)});
  const identity = {};
  for (const [label,purpose,actor,privateAsset] of [
    ['avatar','avatar',renter,false], ['kost','kost',owner,false], ['kamar','room',owner,false], ['fasilitas','facility',owner,false],
    ['KTP','identity',renter,true], ['KK','identity',renter,true], ['bukti kepemilikan','verification',owner,true],
    ['laporan reservasi','ticket',renter,true], ['laporan kamar','roomTicket',renter,true],
  ]) await t.test(label,async () => {
    const res=await fetch(base+'/v1/photos/'+purpose,{method:'POST',headers:{Authorization:'Bearer '+actor.token,
      'Content-Type':'image/png','X-Booking-Id':bookingId},body:png});
    assert.equal(res.status,201, 'upload '+purpose);
    const {url,public_id:id}=await res.json();
    if (purpose === 'identity') identity[label] = url;
    assert.ok(id.startsWith('papikost/'+purpose+'/'+actor.uid+'/'));
    if (!privateAsset) {
      assert.equal(new URL(url).hostname,'res.cloudinary.com');
      if (liveMedia) assert.equal((await fetch(url)).status,200);
      return;
    }
    const unsigned='https://res.cloudinary.com/'+settings.CLOUDINARY_CLOUD_NAME+'/image/authenticated/'+id+'.png';
    if (liveMedia) assert.ok([401,403,404].includes((await fetch(unsigned)).status));
    const path=new URL(url).pathname.slice('/api'.length);
    assert.equal((await fetch(base+path)).status,401);
    const other=actor===owner?renter:owner;
    assert.equal((await fetch(base+path,{headers:{Authorization:'Bearer '+other.token}})).status,403);
    const media=await fetch(base+path,{headers:{Authorization:'Bearer '+actor.token}});
    assert.equal(media.status,200);
    assert.match(media.headers.get('cache-control'),/no-store/);
    assert.ok((await media.arrayBuffer()).byteLength);
  });
  await t.test('persist dummy KTP/KK then retrieve as admin and booking owner', async () => {
    const admin = await account('ADMIN','TERVERIFIKASI');
    const data = {dokumen:{mapValue:{fields:{ktpUrl:{stringValue:identity.KTP},kkUrl:{stringValue:identity.KK},dokumenPendukungUrl:{nullValue:null}}}},
      verificationStatus:{stringValue:'MENUNGGU_VERIFIKASI'}, rejectionReason:{nullValue:null}};
    const masks = Object.keys(data).map(k=>'updateMask.fieldPaths='+k).join('&');
    const saved = await fetch('http://'+process.env.FIRESTORE_EMULATOR_HOST+'/v1/projects/'+projectId+'/databases/(default)/documents/users/'+renter.uid+'?'+masks,{
      method:'PATCH',headers:{Authorization:'Bearer '+renter.token,'Content-Type':'application/json'},body:JSON.stringify({fields:data})});
    assert.equal(saved.status,200);
    const record=(await db.doc('users/'+renter.uid).get()).get('dokumen');
    const booking=db.collection('bookings').doc();
    await db.doc('users/'+renter.uid).update({verificationStatus:'TERVERIFIKASI'});
    await booking.create({ownerId:owner.uid,mainRenterId:renter.uid,bookingStatus:'MENUNGGU_OWNER'});
    for (const kind of ['ktp','kk']) {
      const path=new URL(record[kind+'Url']).pathname.slice('/api'.length);
      assert.equal((await fetch(base+path,{headers:{Authorization:'Bearer '+admin.token}})).status,200);
      const review = await fetch(base+'/v1/bookings/document',{method:'POST',
        headers:{Authorization:'Bearer '+owner.token,'Content-Type':'application/json'},
        body:JSON.stringify({bookingId:booking.id,participantUid:renter.uid,kind})});
      assert.equal(review.status,200);
      assert.ok((await review.arrayBuffer()).byteLength);
    }
  });
});
