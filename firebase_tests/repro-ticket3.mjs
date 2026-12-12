import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, runTransaction, serverTimestamp, Timestamp, setLogLevel } from 'firebase/firestore';

if (process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:18086') throw Error('emulator required');
setLogLevel('silent');
const rulesFile = process.env.RULES_FILE || '../firestore.rules';
const env = await initializeTestEnvironment({
  projectId: 'demo-papikost',
  firestore: { rules: readFileSync(new URL(rulesFile, import.meta.url), 'utf8') },
});
const yesterday = new Date(Date.now() - 86400000);
const nextMonth = new Date(Date.now() + 30 * 86400000);
const photo = 'https://res.cloudinary.com/u4uspioj/image/upload/v1700000000/papikost/roomTicket/RENTER/123e4567-e89b-42d3-a456-426614174000.jpg';

async function seed(renter) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const ts = Timestamp.now();
    for (const uid of [renter, 'owner-a', 'friend']) {
      await db.doc(`users/${uid}`).set({
        name: uid, email: `${uid}@example.test`,
        role: uid === 'owner-a' ? 'OWNER' : 'RENTER', isActive: true,
        verificationStatus: 'TERVERIFIKASI', phone: '0812', createdAt: ts,
      });
    }
    await db.doc('bookings/booking-a').set({
      schema: 2, mainRenterId: 'renter-a', mainRenterName: 'renter-a',
      ownerId: 'owner-a', kamarId: 'room-a', namaKost: 'Kost Melati',
      fotoKamar: '', durasiBulan: 1, checkInDate: Timestamp.fromDate(yesterday),
      checkOutDate: Timestamp.fromDate(nextMonth), hargaDasar: 900000,
      hargaPerOrang: 450000, notes: '', accepted: ['renter-a', 'friend'],
      roommates: [{ uid: 'friend', nama: 'friend' }],
      roommateUids: ['friend'], bookingStatus: 'DISETUJUI', createdAt: ts,
    });
  });
}

async function send(renter, label, fotoUrl) {
  const db = env.authenticatedContext(renter).firestore();
  const ticketId = `${renter}_${randomUUID()}`;
  try {
    await runTransaction(db, async (tx) => {
      const b = (await tx.get(doc(db, 'bookings/booking-a'))).data();
      await tx.get(doc(db, 'tickets', ticketId));
      const name = (await tx.get(doc(db, `users/${renter}`))).get('name');
      tx.set(doc(db, 'tickets', ticketId), {
        id: ticketId, bookingId: 'booking-a', judul: 'Kran bocor',
        deskripsi: 'Air mengalir di bawah wastafel.', kategori: 'AIR',
        fotoUrl: fotoUrl?.replace('RENTER', renter) ?? null,
        ownerId: b.ownerId, renterId: renter, renterName: name,
        kamarId: b.kamarId, namaKost: b.namaKost, status: 'MENUNGGU',
        createdAt: serverTimestamp(),
      });
      const noticeId = `${ticketId}-${b.ownerId}-MENUNGGU`;
      tx.set(doc(db, 'notifications', noticeId), {
        id: noticeId, referenceId: ticketId, recipientUid: b.ownerId,
        type: 'TIKET_KERUSAKAN', title: 'Tiket kerusakan', message: 'MENUNGGU',
        isRead: false, createdAt: serverTimestamp(),
      });
    });
    console.log(`OK   ${label}`);
  } catch (e) {
    console.log(`FAIL ${label}: ${e.code}`);
  }
}

console.log(`== rules: ${rulesFile}`);
await seed('renter-a');
await send('renter-a', 'main renter, no photo', null);
await send('renter-a', 'main renter, roomTicket photo', photo);
await seed('friend');
await send('friend', 'roommate, no photo', null);
await send('friend', 'roommate, roomTicket photo', photo);

await env.cleanup();
