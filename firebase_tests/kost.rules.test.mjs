if (process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:18086') throw Error('Use the dedicated Firestore test emulator on port 18086');
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import {
  initializeTestEnvironment, assertFails, assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp,
  setDoc, setLogLevel, Timestamp, updateDoc, where, writeBatch, runTransaction,
} from 'firebase/firestore';

let environment;
function identity(uid, owner = false) {
  return {
    verificationStatus: 'MENUNGGU_VERIFIKASI', rejectionReason: null,
    dokumen: { ktpUrl: media('identity', uid, 1), kkUrl: media('identity', uid, 2),
      dokumenPendukungUrl: owner ? media('identity', uid, 3) : null },
  };
}
test('identity submission requires own complete private references and a valid transition', async () => {
  const uid = 'renter-a', ref = doc(database(uid), 'users', uid), pending = identity(uid);
  await environment.withSecurityRulesDisabled(ctx => updateDoc(doc(ctx.firestore(), 'users', uid), {verificationStatus: 'BELUM_UPLOAD'}));
  for (const url of [null, 'https://public.example/ktp.jpg', media('ticket', uid, 1),
      media('identity', 'renter-b', 1), pending.dokumen.kkUrl]) {
    await assertFails(updateDoc(ref, { ...pending, dokumen: { ...pending.dokumen, ktpUrl: url } }));
  }
  await assertFails(updateDoc(doc(database('renter-b'), 'users', uid), pending));
  await assertFails(updateDoc(ref, { ...pending, role: 'OWNER' }));
  await assertSucceeds(updateDoc(ref, pending));
  await assertFails(updateDoc(ref, { ...pending, dokumen: { ...pending.dokumen, kkUrl: media('identity', uid, 4) } }));
  await assertFails(getDoc(doc(database('renter-b'), 'users', uid)));
});

test('public identity photos are rejected even in the applicant folder', async () => {
  const uid = 'renter-a', ref = doc(database(uid), 'users', uid);
  await environment.withSecurityRulesDisabled(ctx => updateDoc(doc(ctx.firestore(), 'users', uid), {verificationStatus:'BELUM_UPLOAD'}));
  const pending = identity(uid);
  const base = 'https://res.cloudinary.com/u4uspioj/image/upload/v1/papikost/publicIdentity/';
  pending.dokumen.ktpUrl = base + uid + '/12345678-1234-4321-8765-123456789abc.jpg';
  const file = '/22345678-1234-4321-8765-123456789abc.png';
  pending.dokumen.kkUrl = base + 'renter-b' + file;
  await assertFails(updateDoc(ref, pending));
  pending.dokumen.kkUrl = base + uid + file;
  await assertFails(updateDoc(ref, pending));
});

test('rejected v2 owner must include certificate and can resubmit once', async () => {
  const uid = 'owner-a', ref = doc(database(uid), 'users', uid);
  await environment.withSecurityRulesDisabled(async ctx => updateDoc(doc(ctx.firestore(), 'users', uid),
    { schemaVersion: 2, verificationStatus: 'DITOLAK', rejectionReason: 'Tidak jelas' }));
  await assertFails(updateDoc(ref, identity(uid)));
  await assertSucceeds(updateDoc(ref, identity(uid, true)));
  assert.equal((await getDoc(ref)).data().rejectionReason, null);
});

test('suspended applicants and admin accounts cannot submit identity files', async () => {
  await environment.withSecurityRulesDisabled(async ctx =>
    updateDoc(doc(ctx.firestore(), 'users', 'renter-a'), { isActive: false }));
  for (const uid of ['renter-a', 'admin-a']) {
    await assertFails(updateDoc(doc(database(uid), 'users', uid), identity(uid)));
  }
});
const backendBase = 'https://media.example.test';
const media = (purpose, uid, n) =>
  `${backendBase}/v1/media/${purpose}/${uid}/00000000-0000-4000-8000-${String(n).padStart(12, '0')}.jpg`;
const profile = (role, name) => ({
  name, role, email: name + '@example.com', phone: '081234567890',
  isVerified: false, createdAt: Timestamp.now(), avatarUrl: null, bio: null,
});
const listing = (overrides = {}) => ({
  ownerId: 'owner-a', ownerName: 'Owner A', name: 'Kost Melati',
  address: 'Jalan Melati 10', city: 'Medan', pricePerMonth: 1000000,
  type: 'CAMPUR', facilities: ['WiFi'], imageUrls: [],
  isSplitBillAvailable: false, totalRooms: 5, availableRooms: 5,
  description: null, latitude: null, longitude: null, rating: null,
  reviewCount: 0, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  verificationStatus: 'PROSES', rejectionReason: null, reviewedBy: null, reviewedAt: null,
  ...overrides,
});
const database = (uid) => environment.authenticatedContext(
  uid, { email: uid + '@example.com' },
).firestore();

const publicAsset = (purpose,uid) =>
  'https://res.cloudinary.com/u4uspioj/image/upload/v1/papikost/'+purpose+'/'+uid+'/00000000-0000-4000-8000-000000000001.png';
test('an active user can set and remove their avatar but cannot claim another avatar', async () => {
  const ref=doc(database('renter-a'),'users','renter-a');
  await assertFails(updateDoc(ref,{avatarUrl:publicAsset('avatar','owner-a')}));
  await assertSucceeds(updateDoc(ref,{avatarUrl:publicAsset('avatar','renter-a')}));
  await assertSucceeds(updateDoc(ref,{avatarUrl:null}));
});
test('new facility media must belong to this listing owner and the existing cloud',async()=>{
  const ref=doc(database('owner-a'),'kost','test-facility');
  await assertFails(setDoc(ref,listing({facilityPhotoUrl:publicAsset('facility','owner-b')})));
  await assertFails(setDoc(ref,listing({facilityPhotoUrl:'https://example.test/image.jpg'})));
  await assertSucceeds(setDoc(ref,listing({facilityPhotoUrl:publicAsset('facility','owner-a')})));
});
test('canonical identity references work before any config/media document is provisioned',async()=>{
  const uid='renter-a';
  await environment.withSecurityRulesDisabled(async(ctx)=>{
    await deleteDoc(doc(ctx.firestore(),'config','media'));
    await updateDoc(doc(ctx.firestore(),'users',uid),{verificationStatus:'BELUM_UPLOAD'});
  });
  const submission=identity(uid);
  for (const key of ['ktpUrl','kkUrl']) submission.dokumen[key]=submission.dokumen[key].replace(backendBase,
    'https://asia-southeast2-papikost-913c2.cloudfunctions.net/api');
  await assertSucceeds(updateDoc(doc(database(uid),'users',uid),submission));
});
const seedKost = async (overrides = {}) => environment.withSecurityRulesDisabled(
  async (context) => setDoc(doc(context.firestore(), 'kost', 'listing-a'), listing({
    verificationStatus: 'ACC', ...overrides,
  })),
);

before(async () => {
  setLogLevel('silent');
  environment = await initializeTestEnvironment({
    projectId: 'demo-papikost',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(async () => environment?.cleanup());
beforeEach(async () => {
  await environment.clearFirestore();
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all([
      setDoc(doc(db, 'config', 'media'), { backendBase }),
      setDoc(doc(db, 'users', 'owner-a'), {...profile('OWNER', 'Owner A'), verificationStatus: 'TERVERIFIKASI'}),
      setDoc(doc(db, 'users', 'owner-b'), {...profile('OWNER', 'Owner B'), verificationStatus: 'TERVERIFIKASI'}),
      setDoc(doc(db, 'users', 'renter-a'), {...profile('RENTER', 'Renter A'), verificationStatus: 'TERVERIFIKASI'}),
      setDoc(doc(db, 'users', 'renter-b'), {...profile('RENTER', 'Renter B'), verificationStatus: 'TERVERIFIKASI'}),
      setDoc(doc(db, 'users', 'admin-a'), profile('ADMIN', 'Admin A')),
      setDoc(doc(db, 'users', 'admin-b'), profile('ADMIN', 'Admin B')),
    ]);
  });
});

test('an owner can create a listing belonging to their own UID', async () => {
  await assertSucceeds(setDoc(doc(database('owner-a'), 'kost', 'new-kost'), listing()));
});

const roomDecision = (status = 'ACC', overrides = {}) => ({
  verificationStatus: status, rejectionReason: status === 'ACC' ? null : 'Data kamar belum sesuai.',
  reviewedBy: 'admin-a', reviewedAt: serverTimestamp(), updatedAt: serverTimestamp(),
  ...overrides,
});

test('a newly created room is immediately available in the admin verification query', async () => {
  await assertSucceeds(setDoc(doc(database('owner-a'), 'kost', 'new-kost'), listing()));
  const snapshot = await assertSucceeds(getDocs(collection(database('admin-a'), 'kost')));
  assert.equal(snapshot.docs.length, 1);
  assert.equal(snapshot.docs[0].data().verificationStatus, 'PROSES');
});

test('owner cannot publish an already approved room or omit the review status', async () => {
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'forged'), listing({verificationStatus: 'ACC'})));
  const legacy = listing();
  delete legacy.verificationStatus;
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'missing-status'), legacy));
});

test('only admin can approve a room and room approval does not verify owner identity', async () => {
  await seedKost({verificationStatus: 'PROSES'});
  for (const uid of ['owner-a', 'owner-b', 'renter-a']) {
    await assertFails(updateDoc(doc(database(uid), 'kost', 'listing-a'), roomDecision()));
  }
  await assertSucceeds(updateDoc(doc(database('admin-a'), 'kost', 'listing-a'), roomDecision()));
  assert.equal((await getDoc(doc(database('owner-a'), 'users', 'owner-a'))).data().isVerified, false);
  await assertFails(updateDoc(doc(database('admin-b'), 'kost', 'listing-a'), roomDecision('TOLAK', {reviewedBy: 'admin-b'})));
});

test('room decisions enforce reviewer, server time, reason and immutable listing data', async () => {
  await seedKost({verificationStatus: 'PROSES'});
  const ref = doc(database('admin-a'), 'kost', 'listing-a');
  for (const changes of [
    {reviewedBy: 'admin-b'}, {reviewedAt: Timestamp.fromMillis(1)},
    {pricePerMonth: 1}, {ownerId: 'owner-b'},
  ]) {
    await assertFails(updateDoc(ref, roomDecision('ACC', changes)));
  }
  for (const rejectionReason of [null, 'singkat', '                ', 'x'.repeat(301)]) {
    await assertFails(updateDoc(ref, roomDecision('TOLAK', {rejectionReason})));
  }
  await assertSucceeds(updateDoc(ref, roomDecision('TOLAK')));
});

test('owner correction resubmits a rejected room and clears the prior decision', async () => {
  await seedKost({verificationStatus: 'PROSES'});
  await updateDoc(doc(database('admin-a'), 'kost', 'listing-a'), roomDecision('TOLAK'));
  const ref = doc(database('owner-a'), 'kost', 'listing-a');
  await assertFails(updateDoc(ref, {name: 'Kost Diperbaiki', updatedAt: serverTimestamp()}));
  await assertSucceeds(updateDoc(ref, {
    name: 'Kost Diperbaiki', verificationStatus: 'PROSES', rejectionReason: null,
    reviewedBy: null, reviewedAt: null, updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(updateDoc(doc(database('admin-a'), 'kost', 'listing-a'), roomDecision()));
});

test('existing rooms without review fields can still be approved by admin', async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    const legacy = listing();
    for (const field of ['verificationStatus', 'rejectionReason', 'reviewedBy', 'reviewedAt']) delete legacy[field];
    await setDoc(doc(context.firestore(), 'kost', 'legacy-room'), legacy);
  });
  await assertSucceeds(updateDoc(doc(database('admin-a'), 'kost', 'legacy-room'), roomDecision()));
});
test('an unauthenticated visitor cannot read the catalogue', async () => {
  await assertFails(getDocs(collection(environment.unauthenticatedContext().firestore(), 'kost')));
});
test('a renter can read the catalogue and detail', async () => {
  await seedKost();
  await assertFails(getDocs(collection(database('renter-a'), 'kost')));
  await assertSucceeds(getDocs(query(collection(database('renter-a'), 'kost'), where('verificationStatus', '==', 'ACC'))));
  await assertSucceeds(getDoc(doc(database('renter-a'), 'kost', 'listing-a')));
});
test('the owner query can filter by Firebase owner UID', async () => {
  await seedKost();
  await assertSucceeds(getDocs(query(
    collection(database('owner-a'), 'kost'), where('ownerId', '==', 'owner-a'),
  )));
});
test('a renter cannot create a listing', async () => {
  await assertFails(setDoc(doc(database('renter-a'), 'kost', 'new-kost'), listing({
    ownerId: 'renter-a', ownerName: 'Renter A',
  })));
});
test('an owner cannot impersonate a different owner', async () => {
  await assertFails(setDoc(doc(database('owner-b'), 'kost', 'new-kost'), listing()));
});
test('an owner cannot invent a different display name', async () => {
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'new-kost'), listing({
    ownerName: 'Someone Else',
  })));
});
test('an owner can edit their own listing', async () => {
  await seedKost();
  await assertSucceeds(updateDoc(doc(database('owner-a'), 'kost', 'listing-a'), {
    name: 'Kost Melati Baru', pricePerMonth: 1200000, updatedAt: serverTimestamp(),
    verificationStatus: 'PROSES', rejectionReason: null, reviewedBy: null, reviewedAt: null,
  }));
});
test('an owner cannot edit a different owners listing', async () => {
  await seedKost();
  await assertFails(updateDoc(doc(database('owner-b'), 'kost', 'listing-a'), {
    name: 'Taken Over', updatedAt: serverTimestamp(),
  }));
});
test('an owner cannot transfer the owner UID', async () => {
  await seedKost();
  await assertFails(updateDoc(doc(database('owner-a'), 'kost', 'listing-a'), {
    ownerId: 'owner-b', updatedAt: serverTimestamp(),
  }));
});
test('an owner cannot fabricate initial ratings', async () => {
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'new-kost'), listing({
    rating: 5, reviewCount: 100,
  })));
});
test('an owner cannot edit protected ratings', async () => {
  await seedKost();
  await assertFails(updateDoc(doc(database('owner-a'), 'kost', 'listing-a'), {
    rating: 5, reviewCount: 100, updatedAt: serverTimestamp(),
  }));
});
test('an owner cannot fabricate vacant rooms in an occupied property', async () => {
  await seedKost({ availableRooms: 3 });
  await assertFails(updateDoc(doc(database('owner-a'), 'kost', 'listing-a'), {
    availableRooms: 5, updatedAt: serverTimestamp(),
  }));
});
test('room totals can change while preserving occupied rooms', async () => {
  await seedKost({ availableRooms: 3 });
  await assertSucceeds(updateDoc(doc(database('owner-a'), 'kost', 'listing-a'), {
    totalRooms: 6, availableRooms: 4, updatedAt: serverTimestamp(),
    verificationStatus: 'PROSES', rejectionReason: null, reviewedBy: null, reviewedAt: null,
  }));
});
test('negative prices and inconsistent room counts are rejected', async () => {
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'negative-price'), listing({
    pricePerMonth: -1,
  })));
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'bad-rooms'), listing({
    availableRooms: 6,
  })));
});
test('private local photo paths cannot be published', async () => {
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'new-kost'), listing({
    imageUrls: ['/data/user/0/com.example.papikost/photo.jpg'],
  })));
});
test('HTTPS photo URLs are accepted', async () => {
  await assertSucceeds(setDoc(doc(database('owner-a'), 'kost', 'new-kost'), listing({
    imageUrls: ['https://res.cloudinary.com/u4uspioj/image/upload/kost.jpg'],
  })));
});
test('unknown fields and forged creation timestamps are rejected', async () => {
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'extra-field'), listing({
    isAdmin: true,
  })));
  await assertFails(setDoc(doc(database('owner-a'), 'kost', 'wrong-clock'), listing({
    createdAt: Timestamp.fromMillis(1),
  })));
});
test('an owner can delete their vacant listing', async () => {
  await seedKost();
  await assertSucceeds(deleteDoc(doc(database('owner-a'), 'kost', 'listing-a')));
});
test('occupied listings cannot be deleted', async () => {
  await seedKost({ availableRooms: 3 });
  await assertFails(deleteDoc(doc(database('owner-a'), 'kost', 'listing-a')));
});
test('a different owner cannot delete a listing', async () => {
  await seedKost();
  await assertFails(deleteDoc(doc(database('owner-b'), 'kost', 'listing-a')));
});
test('users still cannot escalate their account role or verification', async () => {
  await assertFails(updateDoc(doc(database('renter-a'), 'users', 'renter-a'), { role: 'ADMIN' }));
  await assertFails(updateDoc(doc(database('owner-a'), 'users', 'owner-a'), { isVerified: true }));
});
test('profiles remain private to their account', async () => {
  await assertSucceeds(getDoc(doc(database('owner-a'), 'users', 'owner-a')));
  await assertFails(getDoc(doc(database('owner-b'), 'users', 'owner-a')));
});
test('new account registration can still create its pending profile', async () => {
  const db = database('new-owner');
  await assertSucceeds(setDoc(doc(db, 'users', 'new-owner'), {
    ...profile('OWNER', 'New Owner'),
    email: 'new-owner@example.com',
    createdAt: serverTimestamp(),
  }));
});
test('self registration cannot create an administrator profile', async () => {
  const db = database('new-admin');
  await assertFails(setDoc(doc(db, 'users', 'new-admin'), {
    ...profile('ADMIN', 'New Admin'),
    email: 'new-admin@example.com',
    createdAt: serverTimestamp(),
  }));
});

const reservation = (overrides = {}) => ({
  ownerId: 'owner-a', kostId: 'listing-a', kostName: 'Kost Melati',
  kostAddress: 'Jalan Melati 10', kostImageUrl: null,
  renterId: 'renter-a', renterName: 'Renter A',
  renterEmail: 'Renter A@example.com', renterPhone: '081234567890',
  status: 'PENDING', isSplitBill: false, splitMemberCount: null,
  totalPrice: 1000000, pricePerPerson: null,
  checkInDate: Timestamp.fromMillis(Date.now() + 7 * 86400000),
  checkOutDate: null, notes: null,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  ...overrides,
});

function reserve(db, overrides = {}, id = 'reservation-a') {
  const data = reservation(overrides);
  const batch = writeBatch(db);
  batch.set(doc(db, 'reservations', id), data);
  batch.set(doc(db, 'users', data.renterId, 'reservationLocks', data.kostId), {
    renterId: data.renterId, kostId: data.kostId, reservationId: id,
  });
  return batch.commit();
}

function approve(db, id = 'reservation-a') {
  return runTransaction(db, async (transaction) => {
    const reservationRef = doc(db, 'reservations', id);
    const data = (await transaction.get(reservationRef)).data();
    if (data.status === 'APPROVED') return;
    if (data.status !== 'PENDING') throw new Error('already processed');
    const kostRef = doc(db, 'kost', data.kostId);
    const kost = (await transaction.get(kostRef)).data();
    if (kost.availableRooms < 1) throw new Error('full');
    if ('kapasitas' in kost && kost.availableRooms === 1) {
      transaction.update(doc(db, 'rooms', data.kostId), {isAvailable: false});
    }
    transaction.update(kostRef, {
      availableRooms: kost.availableRooms - 1,
      lastReservationId: id, updatedAt: serverTimestamp(),
    });
    transaction.update(reservationRef, { status: 'APPROVED', updatedAt: serverTimestamp() });
  });
}

test('a renter can submit a real reservation with its lock atomically', async () => {
  await seedKost();
  await assertSucceeds(reserve(database('renter-a')));
});

test('solo application validates calendar months and total and owner can approve it', async () => {
  await seedKost();
  const renter = database('renter-a');
  const date = new Date();
  // The end of the current month is always within the booking window.
  const start = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 0));
  const end = new Date(Date.UTC(start.getUTCFullYear(), start.getUTCMonth() + 3, 0));
  end.setUTCDate(Math.min(start.getUTCDate(), end.getUTCDate()));
  const terms = {checkInDate: Timestamp.fromDate(start), checkOutDate: Timestamp.fromDate(end), totalPrice: 2000000};
  await assertFails(reserve(renter, {...terms, totalPrice: 1000000}));
  await assertFails(reserve(renter, {...terms, checkOutDate: Timestamp.fromMillis(+end - 86400000)}));
  await assertSucceeds(reserve(renter, terms));
  await assertFails(reserve(renter, terms, 'duplicate'));
  await assertSucceeds(approve(database('owner-a')));
});

test('pending and rejected rooms cannot be reserved until approved by admin', async () => {
  for (const verificationStatus of ['PROSES', 'TOLAK']) {
    await seedKost({verificationStatus});
    await assertFails(reserve(database('renter-a')));
  }
  await seedKost({verificationStatus: 'PROSES'});
  await updateDoc(doc(database('admin-a'), 'kost', 'listing-a'), roomDecision());
  await assertSucceeds(reserve(database('renter-a')));
});

test('new patungan requires individual invitations even with a correct legacy split price', async () => {
  await seedKost({ isSplitBillAvailable: true });
  await assertFails(reserve(database('renter-a'), {
    isSplitBill: true, splitMemberCount: 3, pricePerPerson: 1000000 / 3,
  }));
});

test('owners and unauthenticated visitors cannot submit renter reservations', async () => {
  await seedKost();
  await assertFails(reserve(database('owner-a')));
  await assertFails(reserve(environment.unauthenticatedContext().firestore()));
});

test('renter identity, property owner, name, photo and price cannot be forged', async () => {
  await seedKost();
  for (const changes of [
    { renterId: 'renter-b' }, { renterName: 'Someone Else' },
    { renterEmail: 'stolen@example.com' }, { renterPhone: 'wrong' },
    { ownerId: 'owner-b' }, { kostName: 'Fake' },
    { kostAddress: 'Fake' }, { kostImageUrl: 'https://fake.example/photo.jpg' },
    { totalPrice: 1 }, { kostId: 'missing' },
  ]) {
    await assertFails(reserve(database('renter-a'), changes));
  }
});

test('a full or deleted property cannot receive a new reservation', async () => {
  await seedKost({ availableRooms: 0 });
  await assertFails(reserve(database('renter-a')));
  await environment.withSecurityRulesDisabled(
    async (context) => deleteDoc(doc(context.firestore(), 'kost', 'listing-a')),
  );
  await assertFails(reserve(database('renter-a')));
});

test('a renter cannot preapprove a request, add fields or forge timestamps', async () => {
  await seedKost();
  for (const changes of [
    { status: 'APPROVED' }, { status: 'REJECTED' }, { isAdmin: true },
    { createdAt: Timestamp.fromMillis(1) }, { updatedAt: Timestamp.fromMillis(1) },
  ]) await assertFails(reserve(database('renter-a'), changes));
});

test('invalid dates, notes and patungan details are rejected', async () => {
  await seedKost();
  for (const changes of [
    { checkInDate: Timestamp.fromMillis(Date.now() - 3 * 86400000) },
    { checkInDate: Timestamp.fromMillis(Date.now() + 100 * 86400000) },
    { checkOutDate: Timestamp.now() }, { notes: 'x'.repeat(2001) },
    { splitMemberCount: 2 }, { pricePerPerson: 500000 },
    { isSplitBill: true, splitMemberCount: 2, pricePerPerson: 500000 },
  ]) await assertFails(reserve(database('renter-a'), changes));
  await seedKost({ isSplitBillAvailable: true });
  for (const changes of [
    { isSplitBill: true, splitMemberCount: 1, pricePerPerson: 1000000 },
    { isSplitBill: true, splitMemberCount: 5, pricePerPerson: 200000 },
    { isSplitBill: true, splitMemberCount: 2, pricePerPerson: 1 },
  ]) await assertFails(reserve(database('renter-a'), changes));
});

test('a reservation cannot be submitted without its duplicate prevention lock', async () => {
  await seedKost();
  await assertFails(setDoc(doc(database('renter-a'), 'reservations', 'reservation-a'), reservation()));
});

test('a lock cannot be created without a corresponding new reservation', async () => {
  await seedKost();
  const db = database('renter-a');
  await assertFails(setDoc(doc(db, 'users', 'renter-a', 'reservationLocks', 'listing-a'), {
    renterId: 'renter-a', kostId: 'listing-a', reservationId: 'missing',
  }));
});

test('pending requests prevent duplicate submissions', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await assertFails(reserve(database('renter-a'), {}, 'duplicate'));
});

test('approved requests also prevent duplicate submissions', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await approve(database('owner-a'));
  await assertFails(reserve(database('renter-a'), {}, 'duplicate'));
});

test('a rejected request permits a new request while keeping the old history', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await updateDoc(doc(database('owner-a'), 'reservations', 'reservation-a'), {
    status: 'REJECTED', updatedAt: serverTimestamp(),
  });
  await assertSucceeds(reserve(database('renter-a'), {}, 'retry-a'));
  assert.equal((await getDoc(doc(database('renter-a'), 'reservations', 'reservation-a'))).data().status, 'REJECTED');
});

test('renter history and owner management queries are scoped to their account', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await assertSucceeds(getDocs(query(collection(database('renter-a'), 'reservations'), where('renterId', '==', 'renter-a'))));
  await assertSucceeds(getDocs(query(collection(database('owner-a'), 'reservations'), where('ownerId', '==', 'owner-a'))));
  await assertFails(getDocs(collection(database('renter-a'), 'reservations')));
  await assertFails(getDocs(collection(database('owner-a'), 'reservations')));
});

test('other accounts and unauthenticated visitors cannot read a private reservation', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await assertSucceeds(getDoc(doc(database('renter-a'), 'reservations', 'reservation-a')));
  await assertSucceeds(getDoc(doc(database('owner-a'), 'reservations', 'reservation-a')));
  await assertFails(getDoc(doc(database('renter-b'), 'reservations', 'reservation-a')));
  await assertFails(getDoc(doc(database('owner-b'), 'reservations', 'reservation-a')));
  await assertFails(getDoc(doc(environment.unauthenticatedContext().firestore(), 'reservations', 'reservation-a')));
});

test('another owner and the renter cannot approve or reject the reservation', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  for (const uid of ['renter-a', 'owner-b']) {
    await assertFails(updateDoc(doc(database(uid), 'reservations', 'reservation-a'), {
      status: 'REJECTED', updatedAt: serverTimestamp(),
    }));
    await assertFails(approve(database(uid)));
  }
});

test('approval without decrementing inventory is denied', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await assertFails(updateDoc(doc(database('owner-a'), 'reservations', 'reservation-a'), {
    status: 'APPROVED', updatedAt: serverTimestamp(),
  }));
});

test('inventory cannot be consumed without approving the matching pending reservation', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await assertFails(updateDoc(doc(database('owner-a'), 'kost', 'listing-a'), {
    availableRooms: 4, lastReservationId: 'reservation-a', updatedAt: serverTimestamp(),
  }));
});

test('owner approval consumes exactly one room and repeat approval is idempotent', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await assertSucceeds(approve(database('owner-a')));
  await assertSucceeds(approve(database('owner-a')));
  const db = database('owner-a');
  assert.equal((await getDoc(doc(db, 'kost', 'listing-a'))).data().availableRooms, 4);
  assert.equal((await getDoc(doc(db, 'reservations', 'reservation-a'))).data().status, 'APPROVED');
});

test('owner rejection leaves the available room count unchanged', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await assertSucceeds(updateDoc(doc(database('owner-a'), 'reservations', 'reservation-a'), {
    status: 'REJECTED', updatedAt: serverTimestamp(),
  }));
  assert.equal((await getDoc(doc(database('owner-a'), 'kost', 'listing-a'))).data().availableRooms, 5);
});

test('processed reservations cannot be reversed, edited or deleted', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await approve(database('owner-a'));
  for (const uid of ['owner-a', 'renter-a']) {
    const ref = doc(database(uid), 'reservations', 'reservation-a');
    await assertFails(updateDoc(ref, { status: 'PENDING', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { totalPrice: 1 }));
    await assertFails(deleteDoc(ref));
  }
});

test('an owner cannot change the renter or price while rejecting a request', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  for (const changes of [{ renterId: 'renter-b' }, { totalPrice: 1 }, { ownerId: 'owner-b' }]) {
    await assertFails(updateDoc(doc(database('owner-a'), 'reservations', 'reservation-a'), {
      ...changes, status: 'REJECTED', updatedAt: serverTimestamp(),
    }));
  }
});

test('locks remain private and cannot be removed to bypass duplicate prevention', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  const segments = ['users', 'renter-a', 'reservationLocks', 'listing-a'];
  await assertFails(getDoc(doc(database('renter-b'), ...segments)));
  await assertFails(deleteDoc(doc(database('renter-a'), ...segments)));
});

test('two concurrent approvals cannot consume the same final room', async () => {
  await seedKost({ totalRooms: 1, availableRooms: 1 });
  await reserve(database('renter-a'));
  await reserve(database('renter-b'), {
    renterId: 'renter-b', renterName: 'Renter B', renterEmail: 'Renter B@example.com',
  }, 'reservation-b');
  const db = database('owner-a');
  const results = await Promise.allSettled([approve(db, 'reservation-a'), approve(db, 'reservation-b')]);
  assert.equal(results.filter((item) => item.status === 'fulfilled').length, 1);
  assert.equal((await getDoc(doc(db, 'kost', 'listing-a'))).data().availableRooms, 0);
  const items = (await getDocs(query(collection(db, 'reservations'), where('ownerId', '==', 'owner-a')))).docs;
  assert.equal(items.filter((item) => item.data().status === 'APPROVED').length, 1);
});

test('two approvals cannot be coupled to one inventory decrement in a forged batch', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await reserve(database('renter-b'), {
    renterId: 'renter-b', renterName: 'Renter B', renterEmail: 'Renter B@example.com',
  }, 'reservation-b');
  const db = database('owner-a');
  const batch = writeBatch(db);
  batch.update(doc(db, 'kost', 'listing-a'), {
    availableRooms: 4, lastReservationId: 'reservation-a', updatedAt: serverTimestamp(),
  });
  for (const id of ['reservation-a', 'reservation-b']) batch.update(doc(db, 'reservations', id), {
    status: 'APPROVED', updatedAt: serverTimestamp(),
  });
  await assertFails(batch.commit());
});

test('a pending request on a removed property can still be rejected', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await deleteDoc(doc(database('owner-a'), 'kost', 'listing-a'));
  await assertSucceeds(updateDoc(doc(database('owner-a'), 'reservations', 'reservation-a'), {
    status: 'REJECTED', updatedAt: serverTimestamp(),
  }));
});

const ticketData = (overrides = {}) => ({
  title: 'Lampu kamar mati', description: 'Lampu di kamar tidak menyala sejak tadi pagi.',
  category: 'LISTRIK', incidentDate: Timestamp.now(), imageUrls: [],
  reservationId: 'reservation-a', ownerId: 'owner-a',
  kostId: 'listing-a', kostName: 'Kost Melati',
  renterId: 'renter-a', renterName: 'Renter A', status: 'PENDING', ownerNote: null,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...overrides,
});
const seedApprovedReservation = async (overrides = {}) => environment.withSecurityRulesDisabled(
  async (context) => setDoc(doc(context.firestore(), 'reservations', 'reservation-a'),
    reservation({ status: 'APPROVED', ...overrides })),
);
const createTicket = (db = database('renter-a'), overrides = {}) =>
  setDoc(doc(db, 'tickets', 'ticket-a'), ticketData(overrides));
const progressTicket = (db = database('owner-a')) =>
  updateDoc(doc(db, 'tickets', 'ticket-a'), { status: 'IN_PROGRESS', updatedAt: serverTimestamp() });

test('a renter can report damage after a real approved reservation', async () => {
  await seedKost();
  await reserve(database('renter-a'));
  await approve(database('owner-a'));
  await assertSucceeds(createTicket());
});

test('a ticket can include up to three HTTPS photos', async () => {
  await seedApprovedReservation();
  await assertSucceeds(createTicket(database('renter-a'), {
    imageUrls: [1, 2, 3].map(n => media('ticket', 'renter-a', n)),
  }));
});

test('tickets require an approved reservation belonging to the submitting renter', async () => {
  for (const status of ['PENDING', 'REJECTED']) {
    await seedApprovedReservation({ status });
    await assertFails(createTicket());
  }
  await seedApprovedReservation({ renterId: 'renter-b' });
  await assertFails(createTicket());
  await assertFails(createTicket(database('renter-a'), { reservationId: 'missing' }));
});

test('owners and unauthenticated visitors cannot create renter tickets', async () => {
  await seedApprovedReservation();
  await assertFails(createTicket(database('owner-a')));
  await assertFails(createTicket(environment.unauthenticatedContext().firestore()));
});

test('ticket owner, renter, reservation and property snapshots cannot be forged', async () => {
  await seedApprovedReservation();
  for (const changes of [
    { ownerId: 'owner-b' }, { renterId: 'renter-b' }, { renterName: 'Someone Else' },
    { kostId: 'other-kost' }, { kostName: 'Fake Name' }, { reservationId: 'missing' },
  ]) await assertFails(createTicket(database('renter-a'), changes));
});

test('a new ticket cannot start processed, contain owner notes or forge server timestamps', async () => {
  await seedApprovedReservation();
  for (const changes of [
    { status: 'DONE' }, { status: 'IN_PROGRESS' }, { ownerNote: 'Fake approval' },
    { createdAt: Timestamp.fromMillis(1) }, { updatedAt: Timestamp.fromMillis(1) },
    { isAdmin: true },
  ]) await assertFails(createTicket(database('renter-a'), changes));
});

test('ticket validation rejects invalid text, categories, dates and photo paths', async () => {
  await seedApprovedReservation();
  for (const changes of [
    { title: 'abc' }, { title: 'x'.repeat(101) },
    { description: 'too short' }, { description: 'x'.repeat(501) },
    { category: 'UNKNOWN' }, { incidentDate: 'yesterday' },
    { incidentDate: Timestamp.fromMillis(Date.now() + 3 * 86400000) },
    { incidentDate: Timestamp.fromMillis(Date.now() - 400 * 86400000) },
    { imageUrls: ['/data/user/0/photo.jpg'] }, { imageUrls: ['http://example.com/a.jpg'] },
    { imageUrls: ['https://example.com/1', 'https://example.com/2', 'https://example.com/3', 'https://example.com/4'] },
    { imageUrls: [1] },
  ]) await assertFails(createTicket(database('renter-a'), changes));
});

test('ticket queries are private and scoped by the renter or owner UID', async () => {
  await seedApprovedReservation();
  await createTicket();
  await assertSucceeds(getDocs(query(collection(database('renter-a'), 'tickets'), where('renterId', '==', 'renter-a'), where('status', 'in', ['PENDING','IN_PROGRESS','DONE']))));
  await assertSucceeds(getDocs(query(collection(database('owner-a'), 'tickets'), where('ownerId', '==', 'owner-a'))));
  await assertFails(getDocs(collection(database('renter-a'), 'tickets')));
  await assertFails(getDocs(collection(database('owner-a'), 'tickets')));
  for (const uid of ['renter-b', 'owner-b']) {
    await assertFails(getDoc(doc(database(uid), 'tickets', 'ticket-a')));
  }
  await assertFails(getDoc(doc(environment.unauthenticatedContext().firestore(), 'tickets', 'ticket-a')));
});

test('the reporting renter can edit pending ticket content and photos', async () => {
  await seedApprovedReservation();
  await createTicket();
  await assertSucceeds(updateDoc(doc(database('renter-a'), 'tickets', 'ticket-a'), {
    title: 'Lampu kamar rusak', description: 'Lampu kamar putus, perlu diganti dengan yang baru.',
    category: 'LAINNYA', imageUrls: [media('ticket', 'renter-a', 4)],
    incidentDate: Timestamp.now(), updatedAt: serverTimestamp(),
  }));
});

test('a renter cannot change ticket ownership, status, owner notes or linkage while editing', async () => {
  await seedApprovedReservation();
  await createTicket();
  for (const changes of [
    { ownerId: 'owner-b' }, { renterId: 'renter-b' }, { reservationId: 'other' },
    { kostId: 'other' }, { kostName: 'Other' }, { renterName: 'Fake' },
    { status: 'IN_PROGRESS' }, { ownerNote: 'Fake' }, { createdAt: Timestamp.now() },
  ]) await assertFails(updateDoc(doc(database('renter-a'), 'tickets', 'ticket-a'), {
    ...changes, updatedAt: serverTimestamp(),
  }));
});

test('another renter cannot edit or delete a pending ticket', async () => {
  await seedApprovedReservation();
  await createTicket();
  await assertFails(updateDoc(doc(database('renter-b'), 'tickets', 'ticket-a'), {
    title: 'Stolen ticket', updatedAt: serverTimestamp(),
  }));
  await assertFails(deleteDoc(doc(database('renter-b'), 'tickets', 'ticket-a')));
});

test('the reporting renter can delete a pending ticket', async () => {
  await seedApprovedReservation();
  await createTicket();
  await assertSucceeds(deleteDoc(doc(database('renter-a'), 'tickets', 'ticket-a')));
});

test('the owner can process a ticket with a note, then finish it', async () => {
  await seedApprovedReservation();
  await createTicket();
  const ref = doc(database('owner-a'), 'tickets', 'ticket-a');
  await assertSucceeds(updateDoc(ref, {
    status: 'IN_PROGRESS', ownerNote: 'Teknisi akan datang besok.', updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(updateDoc(ref, {
    status: 'DONE', ownerNote: 'Lampu sudah diganti.', updatedAt: serverTimestamp(),
  }));
  const result = (await getDoc(doc(database('renter-a'), 'tickets', 'ticket-a'))).data();
  assert.equal(result.status, 'DONE');
  assert.equal(result.ownerNote, 'Lampu sudah diganti.');
});

test('another owner cannot process someone elses ticket', async () => {
  await seedApprovedReservation();
  await createTicket();
  await assertFails(progressTicket(database('owner-b')));
});

test('an owner cannot skip processing or reverse ticket status', async () => {
  await seedApprovedReservation();
  await createTicket();
  const ref = doc(database('owner-a'), 'tickets', 'ticket-a');
  await assertFails(updateDoc(ref, { status: 'DONE', updatedAt: serverTimestamp() }));
  await progressTicket();
  await assertFails(updateDoc(ref, { status: 'PENDING', updatedAt: serverTimestamp() }));
  await updateDoc(ref, { status: 'DONE', updatedAt: serverTimestamp() });
  await assertFails(updateDoc(ref, { status: 'IN_PROGRESS', updatedAt: serverTimestamp() }));
});

test('owners cannot edit report content, identities or delete the report', async () => {
  await seedApprovedReservation();
  await createTicket();
  const ref = doc(database('owner-a'), 'tickets', 'ticket-a');
  for (const changes of [
    { title: 'Changed content' }, { description: 'Owner is changing the original damage report.' },
    { ownerId: 'owner-b' }, { renterId: 'renter-b' }, { kostId: 'other' }, { reservationId: 'other' },
  ]) await assertFails(updateDoc(ref, {
    ...changes, status: 'IN_PROGRESS', updatedAt: serverTimestamp(),
  }));
  await assertFails(deleteDoc(ref));
});

test('renters cannot edit or delete reports once processing has started', async () => {
  await seedApprovedReservation();
  await createTicket();
  await progressTicket();
  const ref = doc(database('renter-a'), 'tickets', 'ticket-a');
  await assertFails(updateDoc(ref, { title: 'Late content change', updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(ref));
  await updateDoc(doc(database('owner-a'), 'tickets', 'ticket-a'), { status: 'DONE', updatedAt: serverTimestamp() });
  await assertFails(updateDoc(ref, { title: 'Late content change', updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(ref));
});

test('oversized notes and forged status update timestamps are denied', async () => {
  await seedApprovedReservation();
  await createTicket();
  const ref = doc(database('owner-a'), 'tickets', 'ticket-a');
  await assertFails(updateDoc(ref, {
    status: 'IN_PROGRESS', ownerNote: 'x'.repeat(2001), updatedAt: serverTimestamp(),
  }));
  await assertFails(updateDoc(ref, { status: 'IN_PROGRESS', updatedAt: Timestamp.fromMillis(1) }));
});

test('creating a ticket cannot approve its reservation in the same client batch', async () => {
  await seedApprovedReservation({ status: 'PENDING' });
  const db = database('renter-a'), batch = writeBatch(db);
  batch.update(doc(db, 'reservations', 'reservation-a'), { status: 'APPROVED', updatedAt: serverTimestamp() });
  batch.set(doc(db, 'tickets', 'ticket-a'), ticketData());
  await assertFails(batch.commit());
});

const verificationData = (overrides = {}) => ({
  ownerId: 'owner-a', name: 'Owner A', email: 'Owner A@example.com', phone: '081234567890',
  ktpNumber: '1234567890123456', propertyName: 'Kost Melati',
  propertyAddress: 'Jalan Melati 10', propertyType: 'CAMPUR',
  ktpImageUrl: media('verification', 'owner-a', 1),
  sertifikatImageUrl: media('verification', 'owner-a', 2),
  fotoRumahImageUrl: media('verification', 'owner-a', 3),
  status: 'PROSES', rejectionReason: null, reviewedBy: null, reviewedAt: null,
  submittedAt: serverTimestamp(), updatedAt: serverTimestamp(), ...overrides,
});
const submitVerification = (overrides = {}, uid = 'owner-a') => setDoc(
  doc(database(uid), 'ownerVerifications', uid), verificationData(overrides),
);
const reviewData = (approve = true, reviewer = 'admin-a') => ({
  status: approve ? 'ACC' : 'TOLAK',
  rejectionReason: approve ? null : 'Foto KTP tidak terbaca, silakan perbaiki.',
  reviewedBy: reviewer, reviewedAt: serverTimestamp(), updatedAt: serverTimestamp(),
});
function reviewVerification(db, approve = true, overrides = {}) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'ownerVerifications', 'owner-a'), { ...reviewData(approve), ...overrides });
  batch.update(doc(db, 'users', 'owner-a'), { isVerified: approve });
  return batch.commit();
}

test('owner submits a real verification and admin can read the queue and owner profile', async () => {
  await assertSucceeds(submitVerification());
  await assertSucceeds(getDocs(collection(database('admin-a'), 'ownerVerifications')));
  await assertSucceeds(getDoc(doc(database('admin-a'), 'users', 'owner-a')));
  await assertSucceeds(getDoc(doc(database('owner-a'), 'ownerVerifications', 'owner-a')));
});
test('owner verification transaction accepts three registered encrypted files', async () => {
  const uid='owner-a', db=database(uid), attachments={};
  let sequence=0;
  for(const field of ['ktpImageUrl','sertifikatImageUrl','fotoRumahImageUrl']){
    const id='00000000-0000-4000-8000-'+String(++sequence).padStart(12,'0');
    const public_id='papikost/sealedidentity/'+uid+'/'+id;
    await setDoc(doc(db,'mediaUploads',id),{ownerUid:uid,purpose:'sealedidentity',public_id,
      secure_url:'https://res.cloudinary.com/u4uspioj/image/upload/v1/'+public_id+'.png',format:'png',bytes:800,version:1,createdAt:serverTimestamp()});
    attachments[field]='pkid1:'+uid+':'+id+':1:'+'A'.repeat(43)+'=';
  }
  const target=doc(db,'ownerVerifications',uid);
  await assertSucceeds(runTransaction(db,async tx=>{
    await tx.get(doc(db,'users',uid)); await tx.get(target);
    tx.set(target,verificationData({...attachments,ktpNumber:'0000000000000000'}));
  }));
  await assertSucceeds(getDoc(doc(database('admin-a'),'ownerVerifications',uid)));
});
test('verification documents are private to their owner and admins', async () => {
  await submitVerification();
  for (const uid of ['owner-b', 'renter-a']) {
    await assertFails(getDoc(doc(database(uid), 'ownerVerifications', 'owner-a')));
    await assertFails(getDocs(collection(database(uid), 'ownerVerifications')));
  }
  await assertFails(getDoc(doc(environment.unauthenticatedContext().firestore(), 'ownerVerifications', 'owner-a')));
  await assertSucceeds(getDocs(collection(database('admin-a'), 'users')));
  await assertSucceeds(getDoc(doc(database('admin-a'), 'users', 'renter-a')));
});
test('renter cannot submit and an owner cannot impersonate another owner', async () => {
  await assertFails(submitVerification({ ownerId: 'renter-a' }, 'renter-a'));
  await assertFails(setDoc(doc(database('owner-b'), 'ownerVerifications', 'owner-a'), verificationData()));
  await assertFails(submitVerification({ name: 'Another Name' }));
  await assertFails(submitVerification({ email: 'other@example.com' }));
});
test('invalid verification data and forged review metadata are denied', async () => {
  for (const overrides of [
    { ktpNumber: '123' }, { propertyName: '   ' }, { propertyAddress: '' },
    { propertyType: 'INVALID' }, { ktpImageUrl: '/local/ktp.jpg' },
    { ktpImageUrl: 'verificationDocuments/owner-a/12345678-1234-4234-a234-123456789012/ktp.png' },
    { ktpImageUrl: 'https://user:pass@example.com/ktp.jpg' },
    { ktpImageUrl: 'https://example.com/a\tb.jpg' },
    { ktpImageUrl: 'https://example.com/' + 'a'.repeat(2048) },
    { sertifikatImageUrl: 'http://example.com/file.jpg' },
    { fotoRumahImageUrl: 'https://example.com/a b.jpg' },
    { status: 'ACC' }, { reviewedBy: 'admin-a' }, { reviewedAt: Timestamp.now() },
    { rejectionReason: 'Alasan palsu oleh pemilik' },
    { submittedAt: Timestamp.fromMillis(1) }, { updatedAt: Timestamp.fromMillis(1) },
    { isVerified: true },
  ]) await assertFails(submitVerification(overrides));
});
test('pending verification cannot be overwritten by owner or reviewed by other roles', async () => {
  await submitVerification();
  await assertFails(submitVerification({ propertyName: 'Changed' }));
  for (const uid of ['owner-a', 'owner-b', 'renter-a']) {
    await assertFails(reviewVerification(database(uid), true, { reviewedBy: uid }));
  }
});
test('admin approval atomically updates the verification and owner flag', async () => {
  await submitVerification();
  await assertSucceeds(reviewVerification(database('admin-a')));
  assert.equal((await getDoc(doc(database('owner-a'), 'users', 'owner-a'))).data().isVerified, true);
  const data = (await getDoc(doc(database('owner-a'), 'ownerVerifications', 'owner-a'))).data();
  assert.equal(data.status, 'ACC');
  assert.equal(data.reviewedBy, 'admin-a');
  assert.ok(data.reviewedAt instanceof Timestamp);
});
test('approval cannot change only the verification or only the owner flag', async () => {
  await submitVerification();
  const db = database('admin-a');
  await assertFails(updateDoc(doc(db, 'ownerVerifications', 'owner-a'), reviewData()));
  await assertFails(updateDoc(doc(db, 'users', 'owner-a'), { isVerified: true }));
  await assertFails(updateDoc(doc(db, 'users', 'owner-b'), { isVerified: true }));
});
test('approval cannot change owner profile data, role, documents or reviewer identity', async () => {
  await submitVerification();
  const db = database('admin-a');
  for (const extra of [{ role: 'ADMIN' }, { name: 'Altered' }]) {
    const batch = writeBatch(db);
    batch.update(doc(db, 'ownerVerifications', 'owner-a'), reviewData());
    batch.update(doc(db, 'users', 'owner-a'), { isVerified: true, ...extra });
    await assertFails(batch.commit());
  }
  for (const overrides of [
    { reviewedBy: 'admin-b' }, { ktpNumber: '9999999999999999' },
    { reviewedAt: Timestamp.fromMillis(1) }, { updatedAt: Timestamp.fromMillis(1) },
    { rejectionReason: 'Approval cannot contain a rejection reason' },
  ]) await assertFails(reviewVerification(db, true, overrides));
});
test('rejection requires a reason and never verifies the owner', async () => {
  await submitVerification();
  const db = database('admin-a');
  for (const rejectionReason of [null, '', 'short', ' '.repeat(12), 'x'.repeat(301)]) {
    await assertFails(reviewVerification(db, false, { rejectionReason }));
  }
  const batch = writeBatch(db);
  batch.update(doc(db, 'ownerVerifications', 'owner-a'), reviewData(false));
  batch.update(doc(db, 'users', 'owner-a'), { isVerified: true });
  await assertFails(batch.commit());
  await assertSucceeds(reviewVerification(db, false));
  assert.equal((await getDoc(doc(database('owner-a'), 'users', 'owner-a'))).data().isVerified, false);
});
test('rejected owner can correct documents and resubmit with cleared audit fields', async () => {
  await submitVerification();
  await reviewVerification(database('admin-a'), false);
  await assertFails(reviewVerification(database('admin-b'), true, { reviewedBy: 'admin-b' }));
  await assertFails(submitVerification({ reviewedBy: 'admin-a' }));
  await assertSucceeds(submitVerification({ ktpImageUrl: media('verification', 'owner-a', 4) }));
  await assertSucceeds(reviewVerification(database('admin-a')));
});
test('approved decisions cannot be overwritten, resubmitted, or deleted', async () => {
  await submitVerification();
  await reviewVerification(database('admin-a'));
  await assertFails(reviewVerification(database('admin-b'), false, { reviewedBy: 'admin-b' }));
  await assertFails(submitVerification());
  for (const uid of ['admin-a', 'owner-a']) {
    await assertFails(deleteDoc(doc(database(uid), 'ownerVerifications', 'owner-a')));
  }
});
test('only one of two concurrent admin decisions can commit', async () => {
  await submitVerification();
  const results = await Promise.allSettled([
    reviewVerification(database('admin-a')),
    reviewVerification(database('admin-b'), false, { reviewedBy: 'admin-b' }),
  ]);
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
  const db = database('owner-a');
  const submission = (await getDoc(doc(db, 'ownerVerifications', 'owner-a'))).data();
  const owner = (await getDoc(doc(db, 'users', 'owner-a'))).data();
  assert.equal(owner.isVerified, submission.status === 'ACC');
});

test('only admins can list all user profiles for user management', async () => {
  const result = await assertSucceeds(getDocs(collection(database('admin-a'), 'users')));
  assert.equal(result.size, 6);
  for (const uid of ['owner-a', 'renter-a']) {
    await assertFails(getDocs(collection(database(uid), 'users')));
  }
  await assertFails(getDocs(collection(environment.unauthenticatedContext().firestore(), 'users')));
});
test('reading user management does not grant account mutation privileges', async () => {
  const db = database('admin-a');
  for (const uid of ['owner-a', 'renter-a', 'admin-b']) {
    await assertFails(updateDoc(doc(db, 'users', uid), { role: 'ADMIN' }));
    await assertFails(updateDoc(doc(db, 'users', uid), { name: 'Changed by admin' }));
    await assertFails(deleteDoc(doc(db, 'users', uid)));
  }
});

test('new owner submissions refuse external HTTPS image URLs with access tokens', async () => {
  await assertFails(submitVerification({
    ktpImageUrl: 'https://example.com/ktp%20pemilik.png?token=abc&alt=media',
    sertifikatImageUrl: 'https://example.com/images/certificate?id=123',
    fotoRumahImageUrl: 'https://example.com/property.webp',
  }));
});
test('old external attachments remain reviewable and unchanged references can be resubmitted', async () => {
  const db = database('owner-a');
  const old = {
    ktpImageUrl: 'https://legacy.example/ktp.jpg', sertifikatImageUrl: 'https://legacy.example/sertifikat.jpg',
    fotoRumahImageUrl: 'https://legacy.example/properti.jpg',
  };
  await environment.withSecurityRulesDisabled(async ctx =>
    setDoc(doc(ctx.firestore(), 'ownerVerifications', 'owner-a'),
      verificationData({ ...old, status: 'TOLAK', rejectionReason: 'Alamat perlu diperbaiki.' })));
  await assertFails(submitVerification({ ...old, ktpImageUrl: 'https://other.example/ktp.jpg' }));
  await assertSucceeds(submitVerification(old));
  await assertSucceeds(reviewVerification(database('admin-a')));
  assert.equal((await getDoc(doc(db, 'ownerVerifications', 'owner-a'))).data().ktpImageUrl, old.ktpImageUrl);
});
test('submission requires HTTPS URLs instead of legacy Storage references', async () => {
  for (const ktpImageUrl of [
    'verificationDocuments/owner-a/12345678-1234-4234-a234-123456789012/ktp.png',
    'verificationDocuments/owner-b/12345678-1234-4234-a234-123456789012/ktp.png',
    'verificationDocuments/owner-a/12345678-1234-4234-a234-123456789012/certificate.png',
    'verificationDocuments/owner-a/short/ktp.png',
    'verificationDocuments/owner-a/12345678-1234-4234-a234-123456789012/ktp.exe',
  ]) await assertFails(submitVerification({ ktpImageUrl }));
});

test('suspension denies protected profile and business access', async () => {
  await seedKost();
  const db = database('owner-a');
  await environment.withSecurityRulesDisabled(async ctx =>
    updateDoc(doc(ctx.firestore(), 'users', 'owner-a'), { isActive: false }));
  await assertFails(getDoc(doc(db, 'users', 'owner-a')));
  await assertFails(updateDoc(doc(db, 'users', 'owner-a'), { isActive: true }));
  await assertFails(updateDoc(doc(db, 'users', 'owner-a'), { name: 'Edit' }));
  await assertFails(getDoc(doc(db, 'kost', 'listing-a')));
  await assertFails(setDoc(doc(db, 'kost', 'own'), listing()));
});

test('transition profiles can edit names but cannot grant themselves verification', async () => {
  const uid = 'new-member';
  const ref = doc(database(uid), 'users', uid);
  const data = { ...profile('RENTER', uid), uid, schemaVersion: 2,
    nama: uid, noHp: '081234567890', pekerjaan: '', kotaAsal: '', isActive: true,
    verificationStatus: 'BELUM_UPLOAD', rejectionReason: null,
    dokumen: { ktpUrl: null, kkUrl: null, dokumenPendukungUrl: null }, createdAt: serverTimestamp() };
  await assertFails(setDoc(ref, { ...data, verificationStatus: 'TERVERIFIKASI' }));
  await assertSucceeds(setDoc(ref, data));
  await assertSucceeds(updateDoc(ref, { name: 'Nama', nama: 'Nama' }));
  await assertFails(updateDoc(ref, { verificationStatus: 'TERVERIFIKASI' }));
});

function createRoom(db, roomChanges = {}) {
  const k = listing({kapasitas: 2, totalRooms: 1, availableRooms: 1, isSplitBillAvailable: true});
  const id = 'listing-a', batch = writeBatch(db);
  batch.set(doc(db, 'kost', id), k);
  batch.set(doc(db, 'rooms', id), {
    id, ownerId: k.ownerId, ownerName: k.ownerName, namaKost: k.name,
    daerah: k.city, alamat: k.address, hargaDasar: k.pricePerMonth,
    kapasitas: k.kapasitas, fasilitas: k.facilities, fotoUrls: k.imageUrls,
    bisaPatungan: true, isAvailable: true, createdAt: k.createdAt, ...roomChanges,
  });
  return batch.commit();
}

test('room metadata, moderation, capacity and final stock share one listing ID', async () => {
  const owner = database('owner-a'), renter = database('renter-a');
  await assertFails(createRoom(owner, {hargaDasar: 1}));
  await assertSucceeds(createRoom(owner));
  const room = doc(owner, 'rooms', 'listing-a'), kost = doc(owner, 'kost', 'listing-a');
  await assertFails(updateDoc(room, {namaKost: 'stale'}));
  await assertFails(deleteDoc(kost));
  await assertFails(getDoc(doc(renter, 'rooms', 'listing-a')));
  await assertFails(getDoc(doc(renter, 'kost', 'listing-a')));
  await assertSucceeds(updateDoc(doc(database('admin-a'), 'kost', 'listing-a'), roomDecision()));
  await assertSucceeds(getDoc(doc(renter, 'rooms', 'listing-a')));
  await assertFails(reserve(renter, {isSplitBill: true, splitMemberCount: 4, pricePerPerson: 250000}));
  await assertSucceeds(reserve(renter));
  await assertSucceeds(approve(owner));
  assert.equal((await getDoc(room)).data().isAvailable, false);
  const batch = writeBatch(owner);
  batch.delete(kost); batch.delete(room);
  await assertFails(batch.commit());
});

test('only identity-verified accounts can manage listings and submit a reservation', async () => {
  await seedKost();
  await environment.withSecurityRulesDisabled(async ctx => {
    for (const uid of ['owner-a', 'renter-a']) {
      await updateDoc(doc(ctx.firestore(), 'users', uid), {verificationStatus: 'DITOLAK', isVerified: true});
    }
  });
  await assertFails(createRoom(database('owner-a')));
  await assertFails(deleteDoc(doc(database('owner-a'), 'kost', 'listing-a')));
  await assertFails(reserve(database('renter-a')));
});

test('verified owner can edit photos and remove a vacant room atomically', async () => {
  const db = database('owner-a'), kost = doc(db, 'kost', 'listing-a'),
    room = doc(db, 'rooms', 'listing-a'), photos = ['https://res.cloudinary.com/u4uspioj/image/upload/kamar.jpg'];
  await assertSucceeds(createRoom(db));
  const changes = {imageUrls: photos, verificationStatus: 'PROSES', updatedAt: serverTimestamp()};
  await assertFails(updateDoc(kost, changes));
  const edit = writeBatch(db);
  edit.update(kost, changes);
  edit.update(room, {fotoUrls: photos});
  await assertSucceeds(edit.commit());
  const remove = writeBatch(db);
  remove.delete(kost);
  remove.delete(room);
  await assertSucceeds(remove.commit());
});

test('a matching ID cannot overwrite another owner’s existing room', async () => {
  await environment.withSecurityRulesDisabled(ctx =>
    setDoc(doc(ctx.firestore(), 'rooms', 'listing-a'), {ownerId: 'owner-b'}));
  await assertFails(createRoom(database('owner-a')));
});

test('a pending modern booking prevents a second submission from a legacy solo client',async()=>{
  await seedKost();
  await environment.withSecurityRulesDisabled(ctx => setDoc(doc(ctx.firestore(),'users/renter-a/bookingLocks/listing-a'),{bookingId:'active'}));
  await assertFails(reserve(database('renter-a')));
});

test('old route keeps history but refuses new reports outside a dated legacy reservation', async () => {
  const before = Timestamp.fromMillis(Date.now()-86400000), later = Timestamp.fromMillis(Date.now()+86400000);
  await seedApprovedReservation({checkInDate:before,checkOutDate:later});
  await assertSucceeds(createTicket());
  await seedApprovedReservation({checkInDate:before,checkOutDate:before});
  await assertSucceeds(getDoc(doc(database('renter-a'),'tickets','ticket-a')));
  await assertFails(setDoc(doc(database('renter-a'),'tickets','another'),ticketData()));
  await seedApprovedReservation({checkInDate:later,checkOutDate:later});
  await assertFails(setDoc(doc(database('renter-a'),'tickets','another'),ticketData()));
});

test('demo markers are operator-managed and readable only by their active owner', async () => {
  const own = doc(database('renter-a'), 'demoAccounts/renter-a');
  await assertFails(setDoc(own, {}));
  await environment.withSecurityRulesDisabled(ctx => setDoc(doc(ctx.firestore(), 'demoAccounts/renter-a'), {}));
  await assertSucceeds(getDoc(own));
  await assertFails(getDoc(doc(database('owner-a'), 'demoAccounts/renter-a')));
  await assertFails(getDocs(collection(database('renter-a'), 'demoAccounts')));
  await environment.withSecurityRulesDisabled(ctx => updateDoc(doc(ctx.firestore(), 'users/renter-a'), {isActive:false}));
  await assertFails(getDoc(own));
});

test('solo review cards are restricted to the assigned owner while pending', async () => {
  const card = 'reservations/demo-solo/reviewCards/renter-a';
  const parent = 'reservations/demo-solo';
  await environment.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db,parent),{ownerId:'owner-a',renterId:'renter-a',status:'PENDING'});
    await setDoc(doc(db,card),{ktp:publicAsset('demoidentity','renter-a'),kk:publicAsset('demoidentity','renter-a')});
  });
  await assertSucceeds(getDoc(doc(database('owner-a'),card)));
  await assertFails(getDoc(doc(database('owner-b'),card)));
  await assertFails(getDoc(doc(database('renter-b'),card)));
  await assertFails(setDoc(doc(database('renter-a'),card),{ktp:'https://example.test/original.png'}));
  await environment.withSecurityRulesDisabled(ctx => updateDoc(doc(ctx.firestore(),parent),{status:'APPROVED'}));
  await assertFails(getDoc(doc(database('owner-a'),card)));
});

test('identity submission accepts only matching registered encrypted media and separate assets', async () => {
  const uid='renter-a';
  const ids=['00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000002'];
  const key='A'.repeat(43)+'=';
  const ref=(owner,id,version=1)=>['pkid1',owner,id,version,key].join(':');
  const db=database(uid), user=doc(db,'users',uid);
  await environment.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore();
    await updateDoc(doc(db,'users',uid),{verificationStatus:'BELUM_UPLOAD'});
    for(const id of ids){
      const public_id='papikost/sealedidentity/'+uid+'/'+id;
      await setDoc(doc(db,'mediaUploads',id),{purpose:'sealedidentity',ownerUid:uid,public_id,secure_url:'https://res.cloudinary.com/u4uspioj/image/upload/v1/'+public_id+'.png'});
    }
  });
  const submit=(ktp,kk)=>updateDoc(user,{verificationStatus:'MENUNGGU_VERIFIKASI',rejectionReason:null,dokumen:{ktpUrl:ktp,kkUrl:kk,dokumenPendukungUrl:null}});
  await assertFails(submit(ref('renter-b',ids[0]),ref(uid,ids[1])));
  await assertFails(submit(ref(uid,ids[0],2),ref(uid,ids[1])));
  await assertFails(submit(ref(uid,ids[0]),ref(uid,ids[0]).replace(key,'B'.repeat(43)+'=')));
  await assertSucceeds(submit(ref(uid,ids[0]),ref(uid,ids[1])));
  await assertFails(getDoc(doc(database('owner-b'),'users',uid)));
});

test('owner can submit three encrypted identity files but cannot reuse the KTP as a certificate', async () => {
  const uid='owner-a', db=database(uid), profileRef=doc(db,'users',uid);
  const ids=[1,2,3].map(n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0'));
  await environment.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore();
    await updateDoc(doc(db,'users',uid),{verificationStatus:'BELUM_UPLOAD'});
    for(const id of ids){
      const secure_url='https://res.cloudinary.com/u4uspioj/image/upload/v1/papikost/sealedidentity/'+uid+'/'+id+'.png';
      await setDoc(doc(db,'mediaUploads',id),{ownerUid:uid,purpose:'sealedidentity',secure_url});
    }
  });
  const [ktpUrl,kkUrl,certificate]=ids.map(id=>'pkid1:'+uid+':'+id+':1:'+'A'.repeat(43)+'=');
  const submit=dokumenPendukungUrl=>updateDoc(profileRef,{dokumen:{ktpUrl,kkUrl,dokumenPendukungUrl},verificationStatus:'MENUNGGU_VERIFIKASI',rejectionReason:null});
  await assertFails(submit(ktpUrl.replace('A'.repeat(43),'B'.repeat(43))));
  await assertSucceeds(submit(certificate));
});

test('registered media binds the sender, purpose, version and access scope', async () => {
  const id = '00000000-0000-4000-8000-000000000090';
  for (const [uid, purpose, allowed] of [
    ['owner-a','kost',true], ['renter-a','kost',false],
    ['renter-a','ticket',true], ['admin-a','avatar',true],
  ]) {
    const path = 'papikost/'+purpose+'/'+uid+'/'+id;
    const record = {ownerUid:uid,purpose,public_id:path,format:'png',bytes:512,version:1,
      secure_url:'https://res.cloudinary.com/u4uspioj/image/upload/v1/'+path+'.png',createdAt:serverTimestamp()};
    const ref = doc(database(uid),'mediaUploads',id);
    await assertFails(setDoc(ref,{...record,version:2}));
    if (!allowed) { await assertFails(setDoc(ref,record)); continue; }
    await assertSucceeds(setDoc(ref,record));
    await assertSucceeds(getDoc(ref));
    await assertFails(getDoc(doc(database('owner-b'),'mediaUploads',id)));
    await assertFails(updateDoc(ref,{bytes:400}));
    await environment.withSecurityRulesDisabled(ctx => deleteDoc(doc(ctx.firestore(),'mediaUploads',id)));
  }
});
