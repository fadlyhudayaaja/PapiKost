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

async function seed(reservation = {}) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const ts = Timestamp.now();
    await db.doc('users/renter-a').set({
      name: 'Renter A', email: 'renter-a@example.test', role: 'RENTER',
      isActive: true, isVerified: true, verificationStatus: 'TERVERIFIKASI',
      phone: '0812', createdAt: ts,
    });
    await db.doc('reservations/reservation-a').set({
      renterId: 'renter-a', ownerId: 'owner-a', kostId: 'room-a',
      kostName: 'Kost Melati', status: 'APPROVED',
      checkInDate: Timestamp.fromDate(yesterday),
      checkOutDate: Timestamp.fromDate(nextMonth), createdAt: ts,
      ...reservation,
    });
  });
}

async function send(label) {
  const db = env.authenticatedContext('renter-a').firestore();
  const id = `renter-a_${randomUUID()}`;
  try {
    await runTransaction(db, async (tx) => {
      await tx.get(doc(db, 'users/renter-a'));
      const r = (await tx.get(doc(db, 'reservations/reservation-a'))).data();
      await tx.get(doc(db, 'tickets', id));
      const name = (await tx.get(doc(db, 'users/renter-a'))).get('name');
      tx.set(doc(db, 'tickets', id), {
        title: 'Atap bocor', description: 'Air hujan masuk lewat atap.',
        category: 'STRUKTUR', incidentDate: Timestamp.fromDate(new Date()),
        imageUrls: [], reservationId: 'reservation-a',
        ownerId: r.ownerId, kostId: r.kostId, kostName: r.kostName,
        renterId: 'renter-a', renterName: name, status: 'PENDING',
        ownerNote: null, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
      });
      const nid = `${id}-owner-a-PENDING`;
      tx.set(doc(db, 'notifications', nid), {
        id: nid, referenceId: id, recipientUid: 'owner-a',
        type: 'TIKET_KERUSAKAN', title: 'Tiket kerusakan', message: 'PENDING',
        isRead: false, createdAt: serverTimestamp(),
      });
    });
    console.log(`OK   ${label}`);
  } catch (e) {
    console.log(`FAIL ${label}: ${e.code}`);
  }
}

console.log(`== ${rulesFile}`);
await seed();
await send('solo, lease active');
await seed({ checkOutDate: null });
await send('solo, open ended');
await seed({ checkInDate: Timestamp.fromDate(new Date()), checkOutDate: Timestamp.fromDate(new Date(Date.now() + 86400000)) });
await send('solo, starts today');

await env.cleanup();
