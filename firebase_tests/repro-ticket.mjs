import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import {
  initializeTestEnvironment,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  runTransaction,
  serverTimestamp,
  Timestamp,
  setLogLevel,
} from 'firebase/firestore';

if (process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:18086') {
  throw Error('Run through the dedicated emulator on 18086');
}
setLogLevel('silent');

const projectId = 'demo-papikost';
const env = await initializeTestEnvironment({
  projectId,
  firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
});

const yesterday = new Date(Date.now() - 86400000);
const nextMonth = new Date(Date.now() + 30 * 86400000);

await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  const ts = Timestamp.now();
  await db.doc('users/renter-a').set({
    name: 'Renter A', nama: 'Renter A', email: 'renter-a@example.test',
    role: 'RENTER', isActive: true, isVerified: true,
    verificationStatus: 'TERVERIFIKASI', phone: '0812', noHp: '0812',
    createdAt: ts,
  });
  await db.doc('users/owner-a').set({
    name: 'Owner A', nama: 'Owner A', email: 'owner-a@example.test',
    role: 'OWNER', isActive: true, verificationStatus: 'TERVERIFIKASI',
    phone: '0812', noHp: '0812', createdAt: ts,
  });
  await db.doc('bookings/booking-a').set({
    schema: 2, mainRenterId: 'renter-a', mainRenterName: 'Renter A',
    ownerId: 'owner-a', kamarId: 'room-a', namaKost: 'Kost Melati',
    fotoKamar: '', durasiBulan: 1, checkInDate: Timestamp.fromDate(yesterday),
    checkOutDate: Timestamp.fromDate(nextMonth), hargaDasar: 900000,
    hargaPerOrang: 450000, notes: '', accepted: ['renter-a'],
    roommates: [{ uid: 'renter-b', nama: 'Renter B' }],
    roommateUids: ['renter-b'], bookingStatus: 'DISETUJUI', createdAt: ts,
  });
  await db.doc('reservations/reservation-a').set({
    renterId: 'renter-a', ownerId: 'owner-a', kostId: 'room-a',
    kostName: 'Kost Melati', status: 'APPROVED',
    checkInDate: Timestamp.fromDate(yesterday),
    checkOutDate: Timestamp.fromDate(nextMonth), createdAt: ts,
  });
});

const db = env.authenticatedContext('renter-a').firestore();

const groupTicket = (bookingId, ticketId, fotoUrl = null) => ({
  id: ticketId, bookingId, judul: 'Kran bocor', deskripsi: 'Air mengalir di bawah wastafel.',
  kategori: 'AIR', fotoUrl, ownerId: 'owner-a', renterId: 'renter-a',
  renterName: 'Renter A', kamarId: 'room-a', namaKost: 'Kost Melati',
  status: 'MENUNGGU', createdAt: serverTimestamp(),
});

async function tryGroup(label, withNotice, fotoUrl) {
  const requestId = randomUUID();
  const ticketId = `renter-a_${requestId}`;
  try {
    await runTransaction(db, async (tx) => {
      await tx.get(doc(db, 'users/renter-a'));
      await tx.get(doc(db, 'bookings/booking-a'));
      await tx.get(doc(db, 'tickets', ticketId));
      tx.set(doc(db, 'tickets', ticketId), groupTicket('booking-a', ticketId, fotoUrl));
      if (withNotice) {
        const noticeId = `${ticketId}-owner-a-MENUNGGU`;
        tx.set(doc(db, 'notifications', noticeId), {
          id: noticeId, referenceId: ticketId, recipientUid: 'owner-a',
          type: 'TIKET_KERUSAKAN', title: 'Tiket kerusakan', message: 'MENUNGGU',
          isRead: false, createdAt: serverTimestamp(),
        });
      }
    });
    console.log(`OK   ${label}`);
  } catch (e) {
    console.log(`FAIL ${label}: ${e.code} :: ${e.message.split('\n')[0]}`);
  }
}

await tryGroup('group ticket, no photo, no notice', false, null);
await tryGroup('group ticket, no photo, with notice', true, null);
await tryGroup('group ticket, cloudinary roomTicket photo, with notice', true,
  'https://res.cloudinary.com/u4uspioj/image/upload/v1700000000/papikost/roomTicket/renter-a/123e4567-e89b-42d3-a456-426614174000.jpg');

// Solo ticket through the reservation schema.
const soloId = `renter-a_${randomUUID()}`;
try {
  await runTransaction(db, async (tx) => {
    await tx.get(doc(db, 'users/renter-a'));
    await tx.get(doc(db, 'reservations/reservation-a'));
    await tx.get(doc(db, 'tickets', soloId));
    tx.set(doc(db, 'tickets', soloId), {
      title: 'Atap bocor', description: 'Air hujan masuk lewat atap.',
      category: 'STRUKTUR', incidentDate: Timestamp.fromDate(new Date()),
      imageUrls: [], reservationId: 'reservation-a', ownerId: 'owner-a',
      kostId: 'room-a', kostName: 'Kost Melati', renterId: 'renter-a',
      renterName: 'Renter A', status: 'PENDING', ownerNote: null,
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
    });
    const noticeId = `${soloId}-owner-a-PENDING`;
    tx.set(doc(db, 'notifications', noticeId), {
      id: noticeId, referenceId: soloId, recipientUid: 'owner-a',
      type: 'TIKET_KERUSAKAN', title: 'Tiket kerusakan', message: 'PENDING',
      isRead: false, createdAt: serverTimestamp(),
    });
  });
  console.log('OK   solo ticket with notice');
} catch (e) {
  console.log(`FAIL solo ticket with notice: ${e.code} :: ${e.message.split('\n')[0]}`);
}

await env.cleanup();
