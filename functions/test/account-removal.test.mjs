import assert from 'node:assert/strict';
import { test } from 'node:test';
import { removalHandler } from '../account-removal.mjs';

test('privileged account endpoint requires DELETE and a verified session under the configured prefix', async () => {
  let calls = 0;
  const handler = removalHandler({
    baseUrl: 'https://photos.example.com/api',
    verify: async () => { throw Error('expired'); },
    db: () => { calls++; throw Error('unexpected database access'); },
  });
  async function request(method, url, authorization) {
    let status;
    await handler({method,url,headers:{authorization}}, {
      writeHead(value) {status=value;}, end() {},
    }, () => {status=404;});
    return status;
  }
  assert.equal(await request('GET','/api/v1/admin/accounts/r'),404);
  assert.equal(await request('DELETE','/api/v1/admin/accounts/r'),401);
  assert.equal(await request('DELETE','/api/v1/admin/accounts/r','Bearer expired'),401);
  assert.equal(await request('DELETE','/v1/admin/accounts/r'),404);
  assert.equal(calls,0);
});
