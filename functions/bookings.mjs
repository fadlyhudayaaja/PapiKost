import { MAX_BYTES, imageType } from './photo-service.mjs';
import { createHash } from 'node:crypto';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';

class BookingError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}
function requireValue(condition, status, message) {
  if (!condition) throw new BookingError(status, message);
}
const validId = value => typeof value === 'string' && /^[\w-]{1,128}$/.test(value);
const normalize = email => typeof email === 'string' ? email.trim().toLowerCase() : '';
const active = p => p && (!('isActive' in p) || p.isActive === true);
const eligible = p => active(p) && p.role === 'RENTER' && p.verificationStatus === 'TERVERIFIKASI';
const displayName = p => p.nama || p.name;
const unavailable = 'Teman sekamar tidak tersedia untuk diundang.';
const stamp = () => FieldValue.serverTimestamp();

export async function lookupRoommate(db, uid, input, authUidForEmail) {
  const email = normalize(input);
  requireValue(email.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email), 400, 'Periksa alamat email.');
  // Count misses as well as matches, across backend instances.
  await db.runTransaction(async tx => {
    const counter = db.collection('bookingLookupLimits').doc(uid);
    const [actor, previous] = await tx.getAll(db.collection('users').doc(uid), counter);
    requireValue(eligible(actor.data()), 403, 'Verifikasi akun penyewa diperlukan.');
    requireValue(email !== normalize(actor.get('email')), 400, 'Anda tidak dapat mengundang diri sendiri.');
    const now = Date.now(), sameWindow = previous.exists && now < previous.get('until');
    const count = sameWindow ? previous.get('count') : 0;
    requireValue(count < 15, 429, 'Terlalu banyak pencarian. Coba lagi dalam satu menit.');
    tx.set(counter, {count: count + 1, until: sameWindow ? previous.get('until') : now + 60000});
  });
  const matches = await db.collection('users').where('email', '==', email).limit(2).get();
  let candidate = matches.docs[0];
  // Older profiles may retain mixed case. Firebase Auth resolves email case-insensitively.
  if (matches.empty && authUidForEmail) {
    const legacyUid = await authUidForEmail(email);
    if (legacyUid) candidate = await db.collection('users').doc(legacyUid).get();
  }
  const p = candidate?.data();
  requireValue(matches.size < 2 && eligible(p) && candidate.id !== uid &&
    normalize(p.email) === email && displayName(p), 404, unavailable);
  return {uid: candidate.id, email, nama: displayName(p)};
}

function notification(tx, db, id, uid, bookingId, type, title, message, fields = {}) {
  tx.create(db.collection('notifications').doc(id), {id, recipientUid: uid, referenceId: bookingId,
    type, title, message, isRead: false, createdAt: stamp(), ...fields});
}

// Treat civil dates as UTC date keys. The day after the final rental day is exclusive.
export function leaseEnd(start, months) {
  const lastDay = new Date(Date.UTC(start.getUTCFullYear(), start.getUTCMonth() + months + 1, 0));
  requireValue(Number.isFinite(+lastDay) && lastDay.getUTCFullYear() <= 9999, 400, 'Durasi sewa terlalu panjang.');
  lastDay.setUTCDate(Math.min(start.getUTCDate(), lastDay.getUTCDate()));
  return lastDay;
}

export async function submitBooking(db, uid, input) {
  const {requestId, kamarId, tipeSewa, durasiBulan, checkIn, hargaDasar, roommates, notes = ''} = input;
  requireValue(typeof requestId === 'string' && /^[a-f\d-]{36}$/i.test(requestId) && validId(kamarId),
    400, 'Identitas permintaan tidak valid.');
  requireValue(Number.isSafeInteger(durasiBulan) && durasiBulan >= 1 &&
    typeof notes === 'string' && notes.length <= 2000 && typeof hargaDasar === 'number' && hargaDasar > 0,
    400, 'Periksa durasi, harga, dan catatan.');
  requireValue(Array.isArray(roommates) && roommates.length <= 3 &&
    roommates.every(m => m && validId(m.uid) && m.uid !== uid && normalize(m.email)) &&
    new Set(roommates.map(m => m.uid)).size === roommates.length &&
    new Set(roommates.map(m => normalize(m.email))).size === roommates.length &&
    (roommates.length ? tipeSewa === 'PATUNGAN' : tipeSewa === 'SOLO'), 400, 'Periksa daftar teman sekamar.');
  const start = new Date(checkIn + 'T00:00:00Z');
  requireValue(typeof checkIn === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(checkIn) &&
    Number.isFinite(+start) && start.toISOString().slice(0, 10) === checkIn, 400, 'Tanggal masuk tidak valid.');
  const end = leaseEnd(start, durasiBulan);
  const key = createHash('sha256').update(JSON.stringify([uid, requestId])).digest('hex');
  const requestHash = createHash('sha256').update(JSON.stringify([kamarId, tipeSewa, durasiBulan,
    checkIn, hargaDasar, notes, roommates.map(m => [m.uid, normalize(m.email)])])).digest('hex');
  const users = db.collection('users'), actorRef = users.doc(uid), ref = db.collection('bookings').doc(key);
  const lock = actorRef.collection('bookingLocks').doc(kamarId);
  return db.runTransaction(async tx => {
    const [actor, existing, listing, current, legacy] = await tx.getAll(actorRef, ref,
      db.collection('kost').doc(kamarId), lock, actorRef.collection('reservationLocks').doc(kamarId));
    requireValue(eligible(actor.data()), 403, 'Verifikasi akun penyewa diperlukan.');
    if (existing.exists) {
      requireValue(existing.get('requestHash') === requestHash, 409, 'Permintaan sebelumnya sudah tercatat. Periksa riwayat.');
      return {id: key, bookingStatus: existing.get('bookingStatus')};
    }
    const now = Date.now();
    requireValue(+start >= now - 86400000 && +start <= now + 91 * 86400000, 400, 'Pilih tanggal masuk dalam 90 hari.');
    requireValue(!current.exists, 409, 'Anda sudah memiliki pengajuan aktif untuk kamar ini.');
    if (legacy.exists) {
      const old = await tx.get(db.collection('reservations').doc(legacy.get('reservationId')));
      requireValue(old.get('status') === 'REJECTED', 409, 'Masih ada reservasi lama untuk kamar ini.');
    }
    const k = listing.data();
    requireValue(k?.verificationStatus === 'ACC' && k.availableRooms > 0 && k.ownerId !== uid &&
      k.pricePerMonth === hargaDasar, 409, 'Harga atau ketersediaan berubah. Buka kembali detail kamar.');
    requireValue(!roommates.length || (k.isSplitBillAvailable && roommates.length + 1 <= (k.kapasitas ?? 4)),
      409, 'Jumlah peserta melebihi kapasitas patungan.');
    const [owner, ...friends] = await tx.getAll(users.doc(k.ownerId), ...roommates.map(m => users.doc(m.uid)));
    requireValue(active(owner.data()) && owner.get('role') === 'OWNER', 409, 'Kamar tidak tersedia.');
    const members = friends.map((snap, i) => {
      const p = snap.data();
      requireValue(eligible(p) && displayName(p) && normalize(p.email) !== normalize(actor.get('email')) &&
        normalize(p.email) === normalize(roommates[i].email),
        409, unavailable);
      return {uid: snap.id, nama: displayName(p), email: normalize(p.email), statusInvite: 'PENDING'};
    });
    const bookingStatus = members.length ? 'MENUNGGU_TEMAN' : 'MENUNGGU_OWNER';
    tx.create(ref, {id: key, requestHash, kamarId, namaKost: k.name, fotoKamar: k.imageUrls?.[0] ?? '',
      ownerId: k.ownerId, mainRenterId: uid, mainRenterName: displayName(actor.data()), tipeSewa, durasiBulan,
      hargaDasar, hargaPerOrang: hargaDasar / (1 + members.length), checkInDate: Timestamp.fromDate(start),
      checkOutDate: Timestamp.fromDate(end),
      notes, roommates: members, roommateUids: members.map(m => m.uid), bookingStatus, createdAt: stamp()});
    tx.create(lock, {bookingId: key});
    for (const m of members) {
      notification(tx, db, key + '-' + m.uid, m.uid, key, 'INVITE_PATUNGAN', 'Undangan sewa patungan',
        displayName(actor.data()) + ' mengundang Anda menyewa ' + k.name + ' selama ' + durasiBulan + ' bulan.',
        {inviteStatus: 'PENDING', hargaPerOrang: hargaDasar / (1 + members.length)});
    }
    return {id: key, bookingStatus};
  });
}

export async function answerInvite(db, uid, {bookingId, answer}) {
  requireValue(validId(bookingId) && ['ACC','TOLAK'].includes(answer), 400, 'Jawaban tidak valid.');
  const ref = db.collection('bookings').doc(bookingId);
  return db.runTransaction(async tx => {
    const [actor, booking] = await tx.getAll(db.collection('users').doc(uid), ref);
    const p = actor.data(), b = booking.data();
    requireValue(active(p) && p.role === 'RENTER' && (answer === 'TOLAK' || eligible(p)), 403, 'Akses ditolak.');
    const member = b?.roommates.find(m => m.uid === uid);
    requireValue(member, 403, 'Undangan tidak tersedia.');
    if (member.statusInvite === answer) return {bookingStatus: b.bookingStatus};
    requireValue(b.bookingStatus === 'MENUNGGU_TEMAN' && member.statusInvite === 'PENDING', 409, 'Undangan sudah ditutup.');
    const members = b.roommates.map(m => m.uid === uid ? {...m, statusInvite: answer} : m);
    const bookingStatus = answer === 'TOLAK' ? 'DITOLAK' :
      members.every(m => m.statusInvite === 'ACC') ? 'MENUNGGU_OWNER' : 'MENUNGGU_TEMAN';
    if (bookingStatus === 'MENUNGGU_OWNER') {
      const participants = await tx.getAll(...[b.mainRenterId,...b.roommateUids].map(id => db.collection('users').doc(id)));
      requireValue(participants.every(s => eligible(s.data())), 409,
        'Kelayakan peserta berubah. Pengajuan tidak dapat diteruskan. Anda dapat menolak undangan.');
    }
    const lock = db.collection('users').doc(b.mainRenterId).collection('bookingLocks').doc(b.kamarId);
    const lockToRelease = answer === 'TOLAK' ? await tx.get(lock) : null;
    tx.update(ref, {roommates: members, bookingStatus});
    const notices = db.collection('notifications');
    tx.update(notices.doc(bookingId + '-' + uid), {inviteStatus: answer, isRead: true});
    if (bookingStatus === 'MENUNGGU_OWNER') {
      notification(tx, db, 'ready-' + bookingId, b.ownerId, bookingId, 'PENGAJUAN_SEWA',
        'Pengajuan patungan baru', 'Semua peserta sudah menyetujui pengajuan ' + b.namaKost + '.');
    }
    if (answer === 'TOLAK') {
      if (lockToRelease.get('bookingId') === bookingId) tx.delete(lock);
      for (const other of members.filter(m => m.uid !== uid)) {
        tx.update(notices.doc(bookingId + '-' + other.uid), {inviteStatus: 'DITUTUP'});
      }
      notification(tx, db, 'cancel-' + bookingId, b.mainRenterId, bookingId, 'STATUS_BOOKING',
        'Sewa patungan dibatalkan', 'Salah satu teman menolak undangan untuk ' + b.namaKost + '.');
    }
    return {bookingStatus};
  });
}

function ownerAccess(actor, booking, uid) {
  requireValue(active(actor) && actor.role === 'OWNER' && booking?.ownerId === uid, 403, 'Akses pengajuan ditolak.');
}

function participantIds(b) {
  const ids = [b.mainRenterId, ...(b.roommateUids ?? [])];
  const members = b.roommates ?? [];
  requireValue(ids.length <= 4 && ids.every(validId) && new Set(ids).size === ids.length &&
    members.length === ids.length - 1 && members.every((m, i) => m.uid === ids[i+1] && m.statusInvite === 'ACC'),
    409, 'Data peserta pengajuan belum lengkap.');
  return ids;
}

async function reviewContext(tx, db, uid, bookingId, source = 'bookings') {
  requireValue(validId(bookingId), 400, 'Pengajuan tidak valid.');
  requireValue(['bookings','reservations'].includes(source), 400, 'Jenis pengajuan tidak valid.');
  const [actor, booking] = await tx.getAll(db.collection('users').doc(uid), db.collection(source).doc(bookingId));
  const b = booking.data();
  ownerAccess(actor.data(), b, uid);
  if (source === 'reservations') {
    requireValue(b.status === 'PENDING' && (b.isSplitBill ?? false) === false && validId(b.renterId), 409, 'Reservasi solo tidak tersedia untuk diperiksa.');
    return {mainRenterId:b.renterId};
  }
  requireValue(b.bookingStatus === 'MENUNGGU_OWNER', 409, 'Pengajuan sudah ditutup.');
  return b;
}

export function reviewBooking(db, uid, {bookingId, source}) {
  return db.runTransaction(async tx => {
    const b = await reviewContext(tx, db, uid, bookingId, source);
    const profiles = await tx.getAll(...participantIds(b).map(id => db.collection('users').doc(id)));
    return {participants: profiles.map(doc => {
      const p = doc.data();
      if (!eligible(p)) return {uid:doc.id, available:false};
      return {uid:doc.id, available:true, nama:displayName(p), email:p.email, noHp:p.noHp ?? p.phone ?? '',
        pekerjaan:p.pekerjaan ?? '', kotaAsal:p.kotaAsal ?? ''};
    })};
  });
}

export async function reviewPhoto(db, uid, input, baseUrl, download) {
  const {bookingId, participantUid, kind, source: collection} = input;
  requireValue(validId(participantUid) && ['ktp','kk'].includes(kind), 400, 'Jenis dokumen tidak valid.');
  const reference = () => db.runTransaction(async tx => {
    const b = await reviewContext(tx, db, uid, bookingId, collection);
    requireValue(participantIds(b).includes(participantUid), 403, 'Akses dokumen ditolak.');
    const p = (await tx.get(db.collection('users').doc(participantUid))).data();
    requireValue(eligible(p), 403, 'Akses dokumen ditolak.');
    const url = p.dokumen?.[kind + 'Url'];
    let source = baseUrl;
    if (typeof url === 'string' && !url.startsWith(baseUrl + '/')) {
      const config = await tx.get(db.doc('config/media'));
      source = config.get('legacyBackendBase') ?? config.get('backendBase');
      requireValue(typeof source === 'string', 404, 'Dokumen privat belum tersedia.');
    }
    const prefix = source.replace(/\/+$/, '') + '/v1/media/identity/' + participantUid + '/';
    requireValue(typeof url === 'string' && url.startsWith(prefix), 404, 'Dokumen privat belum tersedia.');
    const file = url.slice(prefix.length);
    const match = /^([a-f\d]{8}-[a-f\d]{4}-[a-f\d]{4}-[a-f\d]{4}-[a-f\d]{12})\.(jpg|jpeg|png|webp)$/.exec(file);
    requireValue(match && match[0] === file, 404, 'Dokumen privat belum tersedia.');
    return {id:'papikost/identity/' + participantUid + '/' + match[1], format:match[2]};
  });
  const asset = await reference();
  const bytes = await download(asset.id, asset.format);
  requireValue(bytes.length <= MAX_BYTES && imageType(bytes), 502, 'Foto tidak dapat ditampilkan.');
  const current = await reference();
  requireValue(current.id === asset.id && current.format === asset.format, 409, 'Dokumen sudah berubah.');
  return bytes;
}

// Dates in bookings are civil date keys. The property catalogue operates in WIB.
export function rentalDay(now = new Date()) {
  const day = new Date(+now + 7 * 3600000);
  day.setUTCHours(0,0,0,0);
  return day;
}

async function changeInventory(tx, db, b, delta) {
  const kost = db.collection('kost').doc(b.kamarId);
  const k = (await tx.get(kost)).data();
  requireValue(k?.ownerId === b.ownerId && Number.isInteger(k.availableRooms) && Number.isInteger(k.totalRooms),
    409, 'Data stok kamar tidak tersedia.');
  const available = k.availableRooms + delta;
  requireValue(available >= 0 && available <= k.totalRooms, 409, 'Stok kamar sudah berubah.');
  if (delta < 0) {
    requireValue(k.verificationStatus === 'ACC' && k.pricePerMonth === b.hargaDasar &&
      (b.tipeSewa !== 'PATUNGAN' || (k.isSplitBillAvailable && b.roommates.length + 1 <= (k.kapasitas ?? 4))),
      409, 'Ketentuan kamar sudah berubah. Pengajuan dapat ditolak.');
  }
  if ('kapasitas' in k) {
    const room = db.collection('rooms').doc(b.kamarId);
    const projection = await tx.get(room);
    requireValue(projection.get('ownerId') === b.ownerId && projection.get('isAvailable') === (k.availableRooms > 0),
      409, 'Data ketersediaan kamar perlu diperiksa.');
    if ((available > 0) !== (k.availableRooms > 0)) tx.update(room, {isAvailable:available > 0});
  }
  tx.update(kost, {availableRooms:available, updatedAt:stamp()});
  return k;
}

export async function decideBooking(db, uid, {bookingId, decision}) {
  requireValue(validId(bookingId) && ['ACC','TOLAK'].includes(decision), 400, 'Keputusan tidak valid.');
  const ref = db.collection('bookings').doc(bookingId);
  const status = decision === 'ACC' ? 'DISETUJUI' : 'DITOLAK';
  return db.runTransaction(async tx => {
    const [actor, snap] = await tx.getAll(db.collection('users').doc(uid), ref);
    const b = snap.data();
    ownerAccess(actor.data(), b, uid);
    if (b.bookingStatus === status && b.decidedBy === uid) return {bookingStatus:status};
    requireValue(b.bookingStatus === 'MENUNGGU_OWNER', 409, 'Pengajuan sudah diproses.');
    const ids = participantIds(b);
    const lock = db.collection('users').doc(b.mainRenterId).collection('bookingLocks').doc(b.kamarId);
    const held = await tx.get(lock);
    let roomDetails;
    if (decision === 'ACC') {
      requireValue(held.get('bookingId') === bookingId && b.checkOutDate?.toMillis() > +rentalDay(),
        409, 'Pengajuan sudah kedaluwarsa atau tidak aktif.');
      const participants = await tx.getAll(...ids.map(id => db.collection('users').doc(id)));
      requireValue(participants.every(doc => eligible(doc.data())), 409, 'Kelayakan peserta berubah.');
      const k = await changeInventory(tx, db, b, -1);
      roomDetails = {alamat:k.address ?? '', daerah:k.city ?? '', fasilitas:k.facilities ?? [], ownerName:k.ownerName ?? ''};
    } else if (held.get('bookingId') === bookingId) {
      tx.delete(lock);
    }
    tx.update(ref, {bookingStatus:status, decidedBy:uid, decidedAt:stamp(), inventoryHeld:decision === 'ACC',
      ...(roomDetails ? {roomDetails} : {})});
    for (const id of ids) {
      notification(tx, db, 'decision-' + bookingId + '-' + id, id, bookingId, 'STATUS_BOOKING',
        decision === 'ACC' ? 'Pengajuan sewa disetujui' : 'Pengajuan sewa ditolak',
        'Pengajuan sewa ' + b.namaKost + ' ' + status.toLowerCase() + ' oleh pemilik.');
    }
    return {bookingStatus:status};
  });
}

export async function releaseExpiredBookings(db, now = new Date()) {
  const day = Timestamp.fromDate(rentalDay(now));
  const due = db.collection('bookings').where('inventoryHeld','==',true)
    .where('checkOutDate','<=',day).orderBy('checkOutDate').limit(100);
  let cursor, released = 0;
  const failures = [];
  do {
    const page = await (cursor ? due.startAfter(cursor) : due).get();
    for (const item of page.docs) {
      try {
        const changed = await db.runTransaction(async tx => {
          const b = (await tx.get(item.ref)).data();
          if (!b?.inventoryHeld || b.bookingStatus !== 'DISETUJUI' || b.checkOutDate.toMillis() > day.toMillis()) return false;
          const lock = db.collection('users').doc(b.mainRenterId).collection('bookingLocks').doc(b.kamarId);
          const held = await tx.get(lock);
          await changeInventory(tx, db, b, 1);
          if (held.get('bookingId') === item.id) tx.delete(lock);
          tx.update(item.ref, {inventoryHeld:false, inventoryReleasedAt:stamp()});
          return true;
        });
        if (changed) released++;
      } catch { failures.push(item.id); }
    }
    cursor = page.size === 100 ? page.docs.at(-1) : null;
  } while (cursor);
  return {released, failures};
}

function currentResident(b, uid) {
  const today = +rentalDay();
  return b?.bookingStatus === 'DISETUJUI' && b.checkInDate?.toMillis() <= today &&
    today < b.checkOutDate?.toMillis() && participantIds(b).includes(uid);
}

// A private attachment carries the booking id in its server-generated filename.
export async function roomPhotoAccess(db, uid, bookingId, uploader, reference) {
  if (!validId(bookingId)) return false;
  return db.runTransaction(async tx => {
    const [actor, room] = await tx.getAll(db.doc('users/' + uid), db.doc('bookings/' + bookingId));
    const p = actor.data(), b = room.data();
    if (!active(p) || !b) return false;
    const resident = p.role === 'RENTER' && currentResident(b, uid);
    if (!reference || uid === uploader) return resident && uid === uploader;
    if (!resident && !(p.role === 'OWNER' && b.ownerId === uid)) return false;
    const linked = await tx.get(db.collection('tickets').where('bookingId', '==', bookingId)
      .where('renterId', '==', uploader).where('fotoUrl', '==', reference).limit(1));
    return linked.docs.some(t => t.get('bookingId') === bookingId && t.get('renterId') === uploader);
  });
}

export async function reportTicket(db, uid, input, baseUrl) {
  const {bookingId, requestId, kategori, fotoUrl = null} = input;
  const judul = typeof input.judul === 'string' ? input.judul.trim() : '';
  const deskripsi = typeof input.deskripsi === 'string' ? input.deskripsi.trim() : '';
  requireValue(validId(bookingId) && typeof requestId === 'string' && /^[a-f0-9-]{36}$/.test(requestId) &&
    judul.length >= 5 && judul.length <= 100 && deskripsi.length >= 15 && deskripsi.length <= 500 &&
    ['AIR','LISTRIK','MEBEL','STRUKTUR','LAINNYA'].includes(kategori), 400, 'Periksa data laporan.');
  if (fotoUrl !== null) {
    const prefix = baseUrl.replace(/\/+$/, '') + '/v1/media/roomTicket/' + uid + '/' + bookingId + '_';
    requireValue(typeof fotoUrl === 'string' && fotoUrl.startsWith(prefix) &&
      /^[a-f0-9-]{36}\.(jpg|jpeg|png|webp)$/.test(fotoUrl.slice(prefix.length)), 400, 'Foto bukan bukti privat untuk kamar ini.');
  }
  const id = createHash('sha256').update(JSON.stringify([uid, requestId])).digest('hex');
  const ref = db.doc('tickets/' + id);
  return db.runTransaction(async tx => {
    const [actor, room, prior] = await tx.getAll(db.doc('users/' + uid), db.doc('bookings/' + bookingId), ref);
    const p = actor.data(), b = room.data();
    requireValue(active(p) && p.role === 'RENTER' && currentResident(b, uid), 403, 'Kamar aktif diperlukan.');
    const payload = {bookingId, kategori, judul, deskripsi, fotoUrl};
    if (prior.exists) {
      requireValue(Object.entries(payload).every(([k,v]) => prior.get(k) === v), 409, 'Permintaan sebelumnya sudah tercatat.');
      return {id};
    }
    tx.create(ref, {id, ...payload, kamarId:b.kamarId, namaKost:b.namaKost, renterId:uid,
      renterName:displayName(p), ownerId:b.ownerId, status:'MENUNGGU', createdAt:stamp()});
    notification(tx, db, 'ticket-' + id, b.ownerId, id, 'TIKET_KERUSAKAN', 'Laporan kerusakan baru', b.namaKost + ': ' + judul);
    return {id};
  });
}

export async function advanceTicket(db, uid, {ticketId, status, ownerNote = ''}) {
  requireValue(validId(ticketId) && ['DIPROSES','SELESAI'].includes(status) &&
    typeof ownerNote === 'string' && ownerNote.length <= 2000, 400, 'Periksa status dan catatan.');
  const ref = db.doc('tickets/' + ticketId);
  return db.runTransaction(async tx => {
    const [actor, ticket] = await tx.getAll(db.doc('users/' + uid), ref);
    const t = ticket.data();
    ownerAccess(actor.data(), t, uid);
    requireValue(validId(t.bookingId), 409, 'Jenis tiket berbeda.');
    if (t.status === status) return {status};
    requireValue((t.status === 'MENUNGGU' && status === 'DIPROSES') ||
      (t.status === 'DIPROSES' && status === 'SELESAI'), 409, 'Status tiket sudah berubah.');
    tx.update(ref, {status, ownerNote:ownerNote.trim(), updatedAt:stamp()});
    notification(tx, db, 'ticket-' + ticketId + '-' + status, t.renterId, ticketId, 'TIKET_KERUSAKAN',
      'Pembaruan tiket kerusakan', t.judul + ' di ' + t.namaKost + ' sudah ' + status.toLowerCase() + '.');
    return {status};
  });
}

export function bookingHandler({baseUrl, verify, db, authUidForEmail, download}) {
  const prefix = new URL(baseUrl).pathname.replace(/\/+$/, '') + '/v1/bookings/';
  return async (req, res, next) => {
    const path = new URL(req.url, baseUrl).pathname;
    if (!path.startsWith(prefix)) return next(req, res);
    const reply = (status, body) => {
      res.writeHead(status, {'Content-Type':'application/json', 'Cache-Control':'no-store'});
      res.end(JSON.stringify(body));
    };
    try {
      const action = path.slice(prefix.length);
      requireValue(req.method === 'POST' && ['lookup','submit','answer','review','document','decide','report','advanceTicket'].includes(action), 404, 'Tidak ditemukan.');
      const token = req.headers.authorization?.match(/^Bearer (\S+)$/)?.[1];
      let uid;
      if (token) { try { uid = (await verify(token)).uid; } catch { /* expired or revoked */ } }
      requireValue(validId(uid), 401, 'Silakan masuk kembali.');
      let size = 0;
      const chunks = [];
      for await (const chunk of req) {
        size += chunk.length;
        requireValue(size <= 16384, 413, 'Permintaan terlalu besar.');
        chunks.push(chunk);
      }
      let input;
      try { input = JSON.parse(Buffer.concat(chunks)); } catch { /* invalid JSON */ }
      requireValue(input && typeof input === 'object' && !Array.isArray(input), 400, 'Permintaan tidak valid.');
      const store = db();
      if (action === 'document') {
        const bytes = await reviewPhoto(store, uid, input, baseUrl, download);
        res.writeHead(200, {'Content-Type':imageType(bytes), 'Content-Length':bytes.length,
          'Cache-Control':'private, no-store', 'X-Content-Type-Options':'nosniff'});
        return res.end(bytes);
      }
      if (action === 'report') return reply(200, await reportTicket(store, uid, input, baseUrl));
      if (action === 'advanceTicket') return reply(200, await advanceTicket(store, uid, input));
      if (action === 'review') return reply(200, await reviewBooking(store, uid, input));
      if (action === 'decide') return reply(200, await decideBooking(store, uid, input));
      const result = action === 'lookup' ? await lookupRoommate(store, uid, input.email, authUidForEmail) :
        action === 'submit' ? await submitBooking(store, uid, input) : await answerInvite(store, uid, input);
      reply(200, result);
    } catch (err) {
      reply(err instanceof BookingError ? err.status : 503, {message: err instanceof BookingError ?
        err.message : 'Permintaan belum terkonfirmasi. Periksa riwayat atau coba lagi.'});
    }
  };
}
