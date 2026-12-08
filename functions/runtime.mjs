import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { bookingHandler, roomPhotoAccess } from './bookings.mjs';
import { papibotHandler } from './papibot.mjs';
import { removalHandler } from './account-removal.mjs';
import { v2 as cloudinary } from 'cloudinary';
import { createFirestoreClient } from './firebase-rest.mjs';
import { createPhotoHandler, MAX_BYTES } from './photo-service.mjs';


export function createHandler({baseUrl,projectId}) {
  cloudinary.config({
    cloud_name: process.env.CLOUDINARY_CLOUD_NAME,
    api_key: process.env.CLOUDINARY_API_KEY,
    api_secret: process.env.CLOUDINARY_API_SECRET,
    secure: true,
  });

  async function download(publicId, format) {
    const url = cloudinary.utils.private_download_url(publicId, format, {
      type: 'authenticated', resource_type: 'image',
      expires_at: Math.floor(Date.now() / 1000) + 60,
    });
    const response = await fetch(url, {
      signal: AbortSignal.timeout(20000), redirect: 'error',
    });
    if (!response.ok) throw new Error('Media unavailable');
    const chunks = [];
    let size = 0;
    for await (const chunk of response.body) {
      size += chunk.length;
      if (size > MAX_BYTES) throw new Error('Media too large');
      chunks.push(Buffer.from(chunk));
    }
    return Buffer.concat(chunks);
  }

  const handler = createPhotoHandler({
    publicBaseUrl: baseUrl,
    readLegacyBase: async () => {
      const config = await getFirestore().doc('config/media').get();
      return config.get('legacyBackendBase') ?? config.get('backendBase');
    },
    verifyToken: (token) => getAuth().verifyIdToken(token, true),
    firestore: createFirestoreClient({ projectId: projectId }),
    roomPhotoAccess: (...args) => roomPhotoAccess(getFirestore(), ...args),
    async legacyResident(uid) {
      const reservations = await getFirestore().collection('reservations').where('renterId','==',uid).get();
      return reservations.docs.some(doc => {
        const r = doc.data();
        return r.status === 'APPROVED' && (!r.checkOutDate ||
          (r.checkInDate?.toMillis() <= Date.now() && Date.now() < r.checkOutDate.toMillis()));
      });
    },
    upload: (bytes, options) => new Promise((resolve, reject) => {
      const stream = cloudinary.uploader.upload_stream({ ...options, timeout: 60000 }, (error, result) => {
        if (error) reject(error); else resolve(result);
      });
      stream.end(bytes);
    }),
    download,
  });
  const removeAccount = removalHandler({
    deleteAuthUser: uid => getAuth().deleteUser(uid),
    baseUrl: baseUrl,
    verify: token => getAuth().verifyIdToken(token, true),
    db: getFirestore,
  });
  const bookings = bookingHandler({
    download,
    baseUrl: baseUrl,
    verify: token => getAuth().verifyIdToken(token, true),
    db: getFirestore,
    async authUidForEmail(email) {
      try { return (await getAuth().getUserByEmail(email)).uid; }
      catch (err) { if (err.code !== 'auth/user-not-found') throw err; return null; }
    },
  });
  const chat = papibotHandler({
    baseUrl: baseUrl,
    verify: token => getAuth().verifyIdToken(token, true),
    db: getFirestore,
  });
  return (req, res) => chat(req, res, (r,s) => bookings(r,s,(br,bs) => removeAccount(br,bs,handler)));
}
