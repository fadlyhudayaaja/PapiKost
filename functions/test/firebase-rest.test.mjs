import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createFirestoreClient } from '../firebase-rest.mjs';

test('profile reads use caller Firebase ID token and decode the role', async () => {
  const client = createFirestoreClient({ projectId: 'demo-papikost', async fetchImpl(url, options) {
    assert.ok(url.endsWith('/users/owner-a'));
    assert.equal(options.headers.Authorization, 'Bearer user-token');
    assert.equal(options.redirect, 'error');
    return Response.json({ fields: { role: { stringValue: 'OWNER' } } });
  } });
  assert.deepEqual(await client.readProfile('owner-a', 'user-token'), { role: 'OWNER' });
});

test('ticket photo query is scoped to owner and exact image reference', async () => {
  const reference = 'https://photos.example.com/v1/media/ticket/renter-a/id.png';
  const client = createFirestoreClient({ projectId: 'demo-papikost', async fetchImpl(url, options) {
    assert.ok(url.endsWith('/documents:runQuery'));
    const query = JSON.parse(options.body).structuredQuery;
    assert.equal(query.limit, 1);
    assert.equal(query.where.compositeFilter.filters[0].fieldFilter.value.stringValue, 'owner-a');
    assert.equal(query.where.compositeFilter.filters[1].fieldFilter.value.stringValue, reference);
    assert.equal(options.headers.Authorization, 'Bearer owner-token');
    return Response.json([{ document: { fields: {
      ownerId: { stringValue: 'owner-a' },
      imageUrls: { arrayValue: { values: [{ stringValue: reference }] } },
    } } }]);
  } });
  assert.equal(await client.ownsTicketPhoto('owner-a', reference, 'owner-token'), true);
});

test('Firestore denials are not interpreted as successful access', async () => {
  const client = createFirestoreClient({ projectId: 'demo-papikost', async fetchImpl() {
    return new Response('{}', { status: 403 });
  } });
  await assert.rejects(() => client.readProfile('owner-a', 'token'));
  await assert.rejects(() => client.ownsTicketPhoto('owner-a', 'photo', 'token'));
});
