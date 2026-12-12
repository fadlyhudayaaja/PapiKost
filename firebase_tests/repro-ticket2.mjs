import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  doc, runTransaction, serverTimestamp, Timestamp, setLogLevel,
} from 'firebase/firestore';

if (process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:18086') throw Error('emulator required');
setLogLevel('silent');

const rulesFile = process.env.RULES_FILE || '../firestore.rules';
const projectId = 'demo-papikost';
const env = await initializeTestEnvironment({
  projectId,
  firestore: { rules: readFileSync(new URL(rulesFile, import.meta.url), 'utf8') },
});

const yesterday = new Date(Date.now() - 86400000);
const nextMonth = new Date(Date.now() + 30 * 86400000);

async function reset(userDoc, bookingDoc = {}) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const ts = Timestamp.now();
    await db.doc('users/renter-a').set(userDoc(ts));
    await db.doc('users/owner-a').set({
      name: 'Owner A', email: 'owner-a@example.test', role: 'OWNER',
      isActive: true, phone: '0812', createdAt: ts,
    });
    await db.doc('bookings/booking-a').set({
      schema: 2, mainRenterId: 'renter-a', mainRenterName: 'Renter A',
      ownerId: 'owner-a', kamarId: 'room-a', namaKost: 'Kost Melati',
      fotoKamar: '', durasiBulan: 1, checkInDate: Timestamp.fromDate(yesterday),
      checkOutDate: Timestamp.fromDate(nextMonth), hargaDasar: 900000,
      hargaPerOrang: 450000, notes: '', accepted: ['renter-a'],
      roommates: [], roommateUids: [], bookingStatus: 'DISETUJUI', createdAt: ts,
      ...bookingDoc,
    });
  });
}

async function sendGroup(name) {
  const db = env.authenticatedContext('renter-a').firestore();
  const ticketId = `renter-a_${randomUUID()}`;
  try {
    await runTransaction(db, async (tx) => {
      const profile = (await tx.get(doc(db, 'users/renter-a'))).data();
      const b = (await tx.get(doc(db, 'bookings/booking-a'))).data();
      await tx.get(doc(db, 'tickets', ticketId));
      if (profile.role !== 'RENTER') throw Error('role');
      tx.set(doc(db, 'tickets', ticketId), {
        id: ticketId, bookingId: 'booking-a', judul: 'Kran bocor',
        deskripsi: 'Air mengalir di bawah wastafel.', kategori: 'AIR',
        fotoUrl: null, ownerId: b.ownerId, renterId: 'renter-a',
        renterName: profile.name ?? profile.nama, kamarId: b.kamarId,
        namaKost: b.namaKost, status: 'MENUNGGU', createdAt: serverTimestamp(),
      });
      const noticeId = `${ticketId}-${b.ownerId}-MENUNGGU`;
      tx.set(doc(db, 'notifications', noticeId), {
        id: noticeId, referenceId: ticketId, recipientUid: b.ownerId,
        type: 'TIKET_KERUSAKAN', title: 'Tiket kerusakan', message: 'MENUNGGU',
        isRead: false, createdAt: serverTimestamp(),
      });
    });
    console.log(`OK   ${name}`);
  } catch (e) {
    console.log(`FAIL ${name}: ${e.code}`);
  }
}

console.log(`== rules: ${rulesFile}`);
await reset((ts) => ({
  name: 'Renter A', email: 'renter-a@example.test', role: 'RENTER',
  isActive: true, isVerified: true, verificationStatus: 'TERVERIFIKASI',
  phone: '0812', createdAt: ts,
}));
await sendGroup('complete user doc (name)');

await reset((ts) => ({
  nama: 'Renter A', email: 'renter-a@example.test', role: 'RENTER',
  isActive: true, isVerified: true, verificationStatus: 'TERVERIFIKASI',
  phone: '0812', createdAt: ts,
}));
await sendGroup('legacy user doc (nama only)');

await reset((ts) => ({
  name: 'Renter A', email: 'renter-a@example.test', role: 'RENTER',
  isActive: true, verificationStatus: 'TERVERIFIKASI', phone: '0812', createdAt: ts,
}), { checkOutDate: Timestamp.fromDate(nextMonth), checkInDate: Timestamp.fromDate(new Date()) });
await sendGroup('check-in is today');

await reset((ts) => ({
  name: 'Renter A', email: 'renter-a@example.test', role: 'RENTER',
  isActive: true, verificationStatus: 'TERVERIFIKASI', phone: '0812', createdAt: ts,
}), { checkOutDate: Timestamp.fromDate(nextMonth), checkInDate: Timestamp.fromDate(new Date(Date.now() + 86400000)) });
await sendGroup('check-in tomorrow');

await env.cleanup();
