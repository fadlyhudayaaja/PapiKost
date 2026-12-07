import { FieldValue } from 'firebase-admin/firestore';

class RemovalFailure extends Error {
  constructor(status, message) { super(message); this.status = status; }
}

// Called only after the Firebase ID token has been verified. No cascade deletion.
export async function removeAccount(db, actor, uid, deleteAuthUser) {
  if (actor === uid) throw new RemovalFailure(403, 'Akun sendiri tidak dapat dihapus.');
  const profile = db.collection('users').doc(uid);
  const tombstone = db.collection('removedAccounts').doc(uid);
  const pending = await db.runTransaction(async tx => {
    const [admin, target, removed] = await tx.getAll(db.collection('users').doc(actor), profile, tombstone);
    if (admin.get('role') !== 'ADMIN' || (admin.get('isActive') !== undefined && admin.get('isActive') !== true))
      throw new RemovalFailure(403, 'Akses admin diperlukan.');
    if (removed.exists && !target.exists) return false;
    if (removed.get('state') === 'PENDING_AUTH' && target.get('isActive') === false) return true;
    if (!target.exists || target.get('isActive') !== false)
      throw new RemovalFailure(409, 'Suspend akun sebelum menghapus profil.');
    // Actor is a distinct active admin, so the last active admin cannot be removed.
    const checks = [
      ['kost','ownerId'], ['rooms','ownerId'],
      ...['ownerId','renterId'].map(field => ['reservations',field,'status',['PENDING','APPROVED']]),
      ...['ownerId','mainRenterId','roommateUids'].map(field =>
        ['bookings',field,'bookingStatus',['MENUNGGU_TEMAN','MENUNGGU_OWNER','DISETUJUI']]),
      ...['ownerId','renterId'].map(field => ['tickets',field,'status',['PENDING','IN_PROGRESS','MENUNGGU','DIPROSES']]),
    ];
    for (const [collection, field, state, active] of checks) {
      const query = db.collection(collection).where(field, field === 'roommateUids' ? 'array-contains' : '==', uid);
      const rows = await tx.get(state ? query.select(state) : query.limit(1).select());
      if (rows.docs.some(row => !state || active.includes(row.get(state))))
        throw new RemovalFailure(409, 'Akun masih terkait kamar, pemesanan, atau tiket aktif.');
    }
    const legacy = await tx.get(db.collection('ownerVerifications').doc(uid));
    if (legacy.get('status') === 'PROSES' || target.get('verificationStatus') === 'MENUNGGU_VERIFIKASI')
      throw new RemovalFailure(409, 'Selesaikan pengajuan verifikasi terlebih dahulu.');
    tx.create(tombstone, {state:'PENDING_AUTH', requestedAt:FieldValue.serverTimestamp(), removedBy:actor,
      retainedMedia:{avatarUrl:target.get('avatarUrl') ?? null, documents:target.get('dokumen') ?? {}}});
    return true;
  });
  if (!pending) return;
  try {
    await deleteAuthUser(uid);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
  }
  const batch = db.batch();
  batch.update(tombstone, {state:'COMPLETED', removedAt:FieldValue.serverTimestamp()});
  batch.delete(profile);
  await batch.commit();
}

export function removalHandler({ baseUrl, verify, db, deleteAuthUser }) {
  const prefix = new URL(baseUrl).pathname.replace(/\/+$/, '') + '/v1/admin/accounts/';
  return async function handle(request, response, next) {
    const path = new URL(request.url, baseUrl).pathname;
    if (!path.startsWith(prefix)) return next(request, response);
    const uid = path.slice(prefix.length);
    const reply = (status, message) => {
      response.writeHead(status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      response.end(JSON.stringify({ message }));
    };
    if (request.method !== 'DELETE' || !/^[\w-]{1,128}$/.test(uid)) return reply(404, 'Tidak ditemukan.');
    let actor;
    try {
      const bearer = request.headers.authorization?.match(/^Bearer (\S+)$/)?.[1];
      if (bearer) actor = (await verify(bearer)).uid;
    } catch { /* return the same response as an expired session */ }
    if (!actor) return reply(401, 'Silakan masuk kembali.');
    try {
      await removeAccount(db(), actor, uid, deleteAuthUser);
      reply(200, 'Akun telah dihapus.');
    } catch (err) {
      reply(err instanceof RemovalFailure ? err.status : 503,
        err instanceof RemovalFailure ? err.message : 'Layanan akun belum tersedia.');
    }
  };
}
