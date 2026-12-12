import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { test } from 'node:test';
import { createPhotoHandler, MAX_BYTES } from '../photo-service.mjs';
const legacyBase = 'https://historical.example';

const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg==', 'base64');
const baseUrl = 'https://photos.example.com';
const photoId = '00000000-0000-4000-8000-000000000000';
const roles = { 'owner-a': 'OWNER', 'owner-b': 'OWNER', 'renter-a': 'RENTER', 'renter-b': 'RENTER', 'admin-a': 'ADMIN' };

async function server(t, overrides = {}) {
  const calls = [];
  const handler = createPhotoHandler({
    publicBaseUrl: baseUrl,
    readLegacyBase: async () => legacyBase,
    legacyResident: async uid => uid === 'renter-a',
    async verifyToken(token) {
      if (!roles[token]) throw new Error('bad token');
      return { uid: token };
    },
    firestore: {
      async readProfile(uid) { return { role: roles[uid], verificationStatus: 'TERVERIFIKASI' }; },
      async readVerification() { return null; },
      async ownsTicketPhoto() { return false; },
      ...overrides.firestore,
    },
    async upload(bytes, options) {
      calls.push({ bytes, options });
      return { public_id: options.public_id, format: 'png', type: options.type,
        secure_url: `https://res.cloudinary.com/demo/image/upload/v1/${options.public_id}.png` };
    },
    async download(id, format) { calls.push({ id, format }); return png; },
    ...Object.fromEntries(Object.entries(overrides).filter(([key]) => key !== 'firestore')),
  });
  const http = createServer(handler);
  await new Promise((resolve) => http.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => {
    http.close(resolve);
    http.closeAllConnections();
  }));
  return {
    calls,
    request: (path, token, options = {}) => fetch(`http://127.0.0.1:${http.address().port}${path}`, {
      ...options,
      headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}), ...options.headers },
    }),
  };
}
const uploadOptions = (bytes = png, type = 'image/png') => ({ method: 'POST', body: bytes, headers: { 'Content-Type': type } });

test('admin can read an exact historical reference through Functions; an unrelated user cannot', async t => {
  const path='/v1/media/verification/owner-a/'+photoId+'.png';
  const api=await server(t,{firestore:{async readVerification(){
    return {ktpImageUrl:legacyBase+path};
  }}});
  assert.equal((await api.request(path+'?legacy=1','admin-a')).status,200);
  assert.equal((await api.request(path+'?legacy=1','owner-b')).status,403);
  assert.equal((await api.request(path,'admin-a')).status,403);
  assert.deepEqual(api.calls,[{id:'papikost/verification/owner-a/'+photoId,format:'png'}]);
});

test('upload requires a valid Firebase login before reading or sending a photo', async (t) => {
  const api = await server(t);
  for (const token of [null, 'invalid']) {
    assert.equal((await api.request('/v1/photos/kost', token, uploadOptions())).status, 401);
  }
  assert.equal(api.calls.length, 0);
});

test('only owners upload catalog photos and only renters upload report photos', async (t) => {
  const api = await server(t);
  assert.equal((await api.request('/v1/photos/kost', 'renter-a', uploadOptions())).status, 403);
  assert.equal((await api.request('/v1/photos/verification', 'renter-a', uploadOptions())).status, 403);
  assert.equal((await api.request('/v1/photos/ticket', 'owner-a', uploadOptions())).status, 403);
  assert.equal(api.calls.length, 0);
});

test('catalog uploads use public delivery and a server-generated owner path', async (t) => {
  const api = await server(t);
  const response = await api.request('/v1/photos/kost', 'owner-a', uploadOptions());
  assert.equal(response.status, 201);
  const result = await response.json();
  assert.match(result.url, /^https:\/\/res\.cloudinary\.com\/demo\/image\/upload\//);
  assert.match(result.public_id, /^papikost\/kost\/owner-a\/[a-f0-9-]{36}$/);
  assert.equal(api.calls[0].options.overwrite, false);
  assert.equal(api.calls[0].options.type, 'upload');
});

test('verification and report uploads use authenticated assets and protected references', async (t) => {
  const api = await server(t);
  for (const [purpose, token] of [['verification', 'owner-a'], ['ticket', 'renter-a']]) {
    const response = await api.request(`/v1/photos/${purpose}`, token, uploadOptions());
    assert.equal(response.status, 201);
    const result = await response.json();
    assert.ok(result.url.startsWith(`${baseUrl}/v1/media/${purpose}/${token}/`));
    assert.equal(api.calls.at(-1).options.type, 'authenticated');
    assert.ok(!result.url.includes('res.cloudinary.com'));
  }
});

test('invalid MIME, mismatched image bytes, and oversized photos are rejected', async (t) => {
  const api = await server(t);
  assert.equal((await api.request('/v1/photos/kost', 'owner-a', uploadOptions(png, 'image/jpeg'))).status, 400);
  assert.equal((await api.request('/v1/photos/kost', 'owner-a', uploadOptions(Buffer.from('<svg/>')))).status, 400);
  assert.equal((await api.request('/v1/photos/kost', 'owner-a', uploadOptions(Buffer.alloc(MAX_BYTES + 1)))).status, 413);
  assert.equal(api.calls.length, 0);
});

test('private photos reject anonymous and unrelated accounts', async (t) => {
  const api = await server(t);
  const path = `/v1/media/verification/owner-a/${photoId}.png`;
  assert.equal((await api.request(path, null)).status, 401);
  assert.equal((await api.request(path, 'owner-b')).status, 403);
  assert.equal((await api.request(path, 'admin-a')).status, 403);
  assert.equal(api.calls.length, 0);
});

test('an uploader reads only their own private photo with no-store response', async (t) => {
  const api = await server(t);
  const response = await api.request(`/v1/media/verification/owner-a/${photoId}.png`, 'owner-a');
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('cache-control'), 'private, no-store');
  assert.equal(response.headers.get('content-type'), 'image/png');
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), png);
});

test('admin reads a verification image only when referenced in that owner submission', async (t) => {
  const path = `/v1/media/verification/owner-a/${photoId}.png`;
  const api = await server(t, { firestore: {
    async readVerification(uid, token) {
      assert.equal(token, 'admin-a');
      if (uid !== 'owner-a') return null;
      return { ktpImageUrl: `${baseUrl}${path}` };
    },
  } });
  assert.equal((await api.request(path, 'admin-a')).status, 200);
  assert.equal((await api.request(`/v1/media/verification/owner-b/${photoId}.png`, 'admin-a')).status, 403);
});

test('owner reads report image only when referenced by a ticket owned by them', async (t) => {
  const path = `/v1/media/ticket/renter-a/${photoId}.png`;
  const api = await server(t, { firestore: {
    async ownsTicketPhoto(uid, reference, token) {
      assert.equal(uid, token);
      return uid === 'owner-a' && reference === `${baseUrl}${path}`;
    },
  } });
  assert.equal((await api.request(path, 'owner-a')).status, 200);
  assert.equal((await api.request(path, 'owner-b')).status, 403);
  assert.equal((await api.request(path, 'renter-b')).status, 403);
});

test('provider errors do not expose signed links or secrets', async (t) => {
  const api = await server(t, { async upload() { throw new Error('secret=private-key'); } });
  const response = await api.request('/v1/photos/kost', 'owner-a', uploadOptions());
  assert.equal(response.status, 503);
  assert.ok(!(await response.text()).includes('private-key'));
});

test('upload rate is bounded per account', async (t) => {
  const api = await server(t, { maxUploadsPerMinute: 1 });
  assert.equal((await api.request('/v1/photos/kost', 'owner-a', uploadOptions())).status, 201);
  assert.equal((await api.request('/v1/photos/kost', 'owner-a', uploadOptions())).status, 429);
  assert.equal((await api.request('/v1/photos/kost', 'owner-b', uploadOptions())).status, 201);
});

test('malformed private paths are denied before Cloudinary is called', async (t) => {
  const api = await server(t);
  assert.equal((await api.request('/v1/media/verification/owner-a/other.svg', 'owner-a')).status, 404);
  assert.equal(api.calls.length, 0);
});

test('suspended profile cannot upload or read its own private photo', async t => {
  const api = await server(t, { firestore: { async readProfile() {
    return { role: 'OWNER', isActive: false };
  } } });
  assert.equal((await api.request('/v1/photos/kost', 'owner-a', uploadOptions())).status, 403);
  assert.equal((await api.request(`/v1/media/verification/owner-a/${photoId}.png`, 'owner-a')).status, 403);
  assert.equal(api.calls.length, 0);
});

test('both applicant roles upload private identity documents and pending accounts cannot upload more', async t => {
  const api = await server(t, { firestore: { async readProfile(uid) {
    return { role: roles[uid], verificationStatus: uid === 'owner-b' ? 'MENUNGGU_VERIFIKASI' : 'DITOLAK' };
  } } });
  for (const uid of ['owner-a', 'renter-a']) {
    const response = await api.request('/v1/photos/identity', uid, uploadOptions());
    assert.equal(response.status, 201);
    assert.ok((await response.json()).url.startsWith(`${baseUrl}/v1/media/identity/${uid}/`));
    assert.equal(api.calls.at(-1).options.type, 'authenticated');
  }
  for (const uid of ['owner-b', 'admin-a']) {
    assert.equal((await api.request('/v1/photos/identity', uid, uploadOptions())).status, 403);
  }
});

test('identity download allows applicant and assigned document review only', async t => {
  const path = `/v1/media/identity/renter-a/${photoId}.png`;
  const api = await server(t, { firestore: { async readProfile(uid) {
    return { role: roles[uid], dokumen: uid === 'renter-a' ? { kkUrl: baseUrl + path } : {} };
  } } });
  for (const uid of ['renter-a', 'admin-a']) assert.equal((await api.request(path, uid)).status, 200);
  for (const uid of ['renter-b', 'owner-a']) assert.equal((await api.request(path, uid)).status, 403);
  assert.equal((await api.request(path.replace('renter-a', 'renter-b'), 'admin-a')).status, 403);
});

test('unverified owner cannot upload catalog photos through the backend', async t => {
  const api = await server(t, { firestore: { async readProfile() { return {role: 'OWNER'}; } } });
  assert.equal((await api.request('/v1/photos/kost', 'owner-a', uploadOptions())).status, 403);
  assert.equal(api.calls.length, 0);
});

test('report evidence requires the selected active room on upload and rechecks access after download', async t => {
  let reads = 0;
  const api = await server(t, {roomPhotoAccess: async (uid, id, uploader, ref) =>
    id === 'room' && (ref ? ++reads === 1 : uid === uploader)});
  const upload = uploadOptions();
  assert.equal((await api.request('/v1/photos/roomTicket','renter-a',upload)).status,403);
  assert.equal((await api.request('/v1/photos/ticket','renter-b',upload)).status,403);
  upload.headers['X-Booking-Id'] = 'room';
  const response = await api.request('/v1/photos/roomTicket','renter-a',upload);
  assert.equal(response.status,201);
  assert.equal(api.calls[0].options.type,'authenticated');
  const path = new URL((await response.json()).url).pathname;
  assert.match(path, /^\/v1\/media\/roomTicket\/renter-a\/room_/);
  assert.equal((await api.request(path,'owner-a')).status,403);
  assert.equal(reads,2);
});
