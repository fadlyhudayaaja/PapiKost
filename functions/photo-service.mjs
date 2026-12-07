import { randomUUID } from 'node:crypto';

export const MAX_BYTES = 5 * 1024 * 1024;
const publicPurposes = new Set(['kost', 'room', 'facility', 'avatar']);
const purposes = new Set([...publicPurposes, 'ticket', 'verification', 'identity', 'roomTicket']);
const uidPattern = /^[A-Za-z0-9_-]{1,128}$/;
const idPattern = /^[a-f0-9-]{36}$/;
const formats = new Set(['jpg', 'jpeg', 'png', 'webp']);

class HttpFailure extends Error {
  constructor(status, message) { super(message); this.status = status; }
}
const reject = (status, message) => { throw new HttpFailure(status, message); };

export function imageType(bytes) {
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (bytes.length >= 8 && bytes.subarray(0, 8).equals(Buffer.from([137,80,78,71,13,10,26,10]))) return 'image/png';
  if (bytes.length >= 12 && bytes.toString('ascii', 0, 4) === 'RIFF' && bytes.toString('ascii', 8, 12) === 'WEBP') return 'image/webp';
  return null;
}

export function createPhotoHandler({
  publicBaseUrl, verifyToken, firestore, upload, download, roomPhotoAccess, legacyResident, readLegacyBase,
  now = () => Date.now(), maxUploadsPerMinute = 10,
}) {
  const base = new URL(publicBaseUrl);
  if (base.protocol !== 'https:' || base.username || base.password || base.search || base.hash) {
    throw new Error('PUBLIC_BASE_URL must be a clean HTTPS URL');
  }
  const prefix = base.pathname.replace(/\/+$/, '');
  const baseUrl = `${base.origin}${prefix}`;
  const counters = new Map();
  function rateLimit(uid) {
    const time = now();
    for (const [key, value] of counters) {
      if (value.reset <= time) counters.delete(key);
    }
    const record = counters.get(uid) ?? { count: 0, reset: time + 60000 };
    record.count++;
    counters.set(uid, record);
    if (record.count > maxUploadsPerMinute) reject(429, 'Too many uploads');
  }
  function json(response, status, value) {
    response.writeHead(status, {
      'Content-Type': 'application/json', 'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
    });
    response.end(JSON.stringify(value));
  }
  return async function handle(request, response) {
    try {
      const pathname = new URL(request.url, baseUrl).pathname;
      if (request.method === 'GET' && pathname === `${prefix}/health`) {
        return json(response, 200, { ok: true });
      }
      const uploadMatch = pathname.match(new RegExp(`^${prefix.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}/v1/photos/(kost|room|facility|avatar|ticket|verification|identity|roomTicket)$`));
      const mediaMatch = pathname.startsWith(`${prefix}/v1/media/`)
        ? pathname.slice(`${prefix}/v1/media/`.length).split('/') : null;
      if (!(request.method === 'POST' && uploadMatch) &&
          !(request.method === 'GET' && mediaMatch?.length === 3)) {
        return json(response, 404, { error: 'Not found' });
      }
      const bearer = request.headers.authorization?.match(/^Bearer (\S+)$/)?.[1];
      if (!bearer) reject(401, 'Login required');
      let user;
      try { user = await verifyToken(bearer); } catch { reject(401, 'Invalid session'); }
      if (!uidPattern.test(user?.uid ?? '')) reject(401, 'Invalid session');
      const profile = await firestore.readProfile(user.uid, bearer);
      if (!profile || ('isActive' in profile && profile.isActive !== true)) reject(403, 'Active profile required');

      if (uploadMatch) {
        const purpose = uploadMatch[1];
        const expectedRole = ['ticket', 'roomTicket'].includes(purpose) ? 'RENTER' : 'OWNER';
        if (purpose === 'avatar') {
          if (!['ADMIN', 'OWNER', 'RENTER'].includes(profile.role)) reject(403, 'Upload not allowed');
        } else if (purpose === 'identity') {
          if (!['RENTER', 'OWNER'].includes(profile.role) ||
              !['BELUM_UPLOAD', 'DITOLAK'].includes(profile.verificationStatus ?? 'BELUM_UPLOAD')) {
            reject(403, 'Submission unavailable');
          }
        } else if (profile.role !== expectedRole) reject(403, 'Upload not allowed');
        if (['kost','room','facility'].includes(purpose) && profile.verificationStatus !== 'TERVERIFIKASI') {
          reject(403, 'Verified owner required');
        }
        const bookingId = request.headers['x-booking-id'];
        if (purpose === 'roomTicket' && (!uidPattern.test(bookingId ?? '') ||
          !await roomPhotoAccess(user.uid, bookingId, user.uid))) reject(403, 'Active booking required');
        if (purpose === 'ticket' && !await legacyResident(user.uid)) reject(403, 'Approved reservation required');
        rateLimit(user.uid);
        const length = Number(request.headers['content-length']);
        if (Number.isFinite(length) && length > MAX_BYTES) reject(413, 'Photo too large');
        const chunks = [];
        let size = 0;
        for await (const chunk of request) {
          size += chunk.length;
          if (size > MAX_BYTES) reject(413, 'Photo too large');
          chunks.push(chunk);
        }
        const bytes = Buffer.concat(chunks);
        const type = imageType(bytes);
        if (!type || type !== request.headers['content-type']?.split(';')[0]) {
          reject(400, 'Use a JPG, PNG, or WebP photo');
        }
        const id = (purpose === 'roomTicket' ? bookingId + '_' : '') + randomUUID();
        const publicId = `papikost/${purpose}/${user.uid}/${id}`;
        const deliveryType = publicPurposes.has(purpose) ? 'upload' : 'authenticated';
        const asset = await upload(bytes, {
          public_id: publicId, resource_type: 'image', type: deliveryType,
          overwrite: false, allowed_formats: ['jpg', 'jpeg', 'png', 'webp'],
        });
        if (asset.public_id !== publicId || !formats.has(asset.format) || asset.type !== deliveryType) {
          throw new Error('Unexpected media response');
        }
        const url = publicPurposes.has(purpose) ? asset.secure_url
          : `${baseUrl}/v1/media/${purpose}/${user.uid}/${id}.${asset.format}`;
        return json(response, 201, { url, public_id: publicId });
      }

      const [purpose, ownerUid, file] = mediaMatch;
      const dot = file.lastIndexOf('.');
      const id = file.slice(0, dot);
      const format = file.slice(dot + 1);
      const split = id.lastIndexOf('_');
      const bookingId = id.slice(0, split);
      const validFile = purpose === 'roomTicket' ? split > 0 && uidPattern.test(bookingId) &&
        idPattern.test(id.slice(split + 1)) : idPattern.test(id);
      if (!purposes.has(purpose) || publicPurposes.has(purpose) || !uidPattern.test(ownerUid) ||
          !validFile || !formats.has(format)) reject(404, 'Not found');
      const sourceBase = new URL(request.url, baseUrl).searchParams.get('legacy') === '1'
        ? await readLegacyBase() : baseUrl;
      if (!sourceBase) reject(404, 'Historical media configuration missing');
      const reference = `${sourceBase.replace(/\/+$/, '')}/v1/media/${purpose}/${ownerUid}/${id}.${format}`;
      let allowed = user.uid === ownerUid &&
        (purpose === 'identity' ? ['OWNER', 'RENTER'].includes(profile.role) :
          profile.role === (purpose === 'ticket' ? 'RENTER' : 'OWNER'));
      if (purpose === 'roomTicket') allowed = await roomPhotoAccess(user.uid, bookingId, ownerUid, reference);
      if (!allowed && purpose === 'identity' && profile.role === 'ADMIN') {
        const applicant = await firestore.readProfile(ownerUid, bearer);
        allowed = ['ktpUrl', 'kkUrl', 'dokumenPendukungUrl']
          .some(key => applicant?.dokumen?.[key] === reference);
      }
      if (!allowed && purpose === 'verification' && profile.role === 'ADMIN') {
        const submission = await firestore.readVerification(ownerUid, bearer);
        allowed = ['ktpImageUrl', 'sertifikatImageUrl', 'fotoRumahImageUrl']
          .some((key) => submission?.[key] === reference);
      }
      if (!allowed && purpose === 'ticket' && profile.role === 'OWNER') {
        allowed = await firestore.ownsTicketPhoto(user.uid, reference, bearer);
      }
      if (!allowed) reject(403, 'Photo access denied');
      const bytes = await download(`papikost/${purpose}/${ownerUid}/${id}`, format);
      if (!bytes.length || bytes.length > MAX_BYTES || !imageType(bytes)) {
        throw new Error('Invalid media response');
      }
      if (purpose === 'roomTicket' && !await roomPhotoAccess(user.uid, bookingId, ownerUid, reference)) {
        reject(403, 'Photo access denied');
      }
      response.writeHead(200, {
        'Content-Type': imageType(bytes), 'Content-Length': bytes.length,
        'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff',
      });
      response.end(bytes);
    } catch (error) {
      // Provider errors can contain signed URLs or credentials; never expose them.
      if (!response.headersSent) {
        json(response, error instanceof HttpFailure ? error.status : 503, {
          error: error instanceof HttpFailure ? error.message : 'Photo service unavailable',
        });
      } else response.end();
    }
  };
}
