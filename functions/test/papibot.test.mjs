import test from 'node:test';
import assert from 'node:assert/strict';
import {catalogReply, interpret} from '../papibot.mjs';

test('bare rent, budget and strict upper bound produce different cards', async () => {
  const prices = [500000, 1200000, 2000000, 2100000];
  const query = {
    where() { return this; },
    select() { return this; },
    async get() {
      return {docs: prices.map(price => ({
        id: String(price),
        data: () => ({name:'Kost', address:'Medan', availableRooms:1, pricePerMonth:price}),
      }))};
    },
  };
  for (const [message, expected] of [
    ['kos 2 juta', [2000000]], ['cari kost 2 juta', [2000000]],
    ['kos maksimal 2 jt', [500000, 1200000, 2000000]],
    ['kos di bawah 2 juta', [500000, 1200000]], ['kost 1,8 juta', []],
  ]) {
    const filters = await interpret(message);
    const reply = await catalogReply({collection: () => query}, filters);
    assert.deepEqual(reply.rooms.map(r => r.pricePerMonth), expected, message);
    if (!expected.length) assert.match(reply.answer, /Belum ada.*tepat Rp1\.800\.000/);
  }
});

test('catalog search returns available approved rooms matching every requested criterion', async () => {
  const room = {name:'Kost A', address:'Jl. Kampus', city:'Medan', type:'PUTRI',
    availableRooms:1, pricePerMonth:900000, isSplitBillAvailable:true, facilities:['Wi-Fi', 'AC']};
  const variants = [{}, {availableRooms:0}, {pricePerMonth:1500000}, {type:'PUTRA'},
    {isSplitBillAvailable:false}, {city:'Binjai'}, {facilities:['Wi-Fi']}];
  const query = {
    where(field, op, value) {
      assert.deepEqual([field, op, value], ['verificationStatus', '==', 'ACC']);
      return this;
    },
    select() { return this; },
    async get() {
      return {docs:variants.map((v,i) => ({id:String(i), data:() => ({...room,...v})}))};
    },
  };
  const db = {collection(name) { assert.equal(name, 'kost'); return query; }};
  const filters = {search:true, type:'PUTRI', maxPrice:1000000, split:true,
    area:'Medan', facilities:['wifi','ac']};
  const {rooms} = await catalogReply(db, filters);
  assert.deepEqual(rooms.map(r => r.id), ['0']);
  const empty = await catalogReply(db, {...filters, maxPrice:100000});
  assert.deepEqual(empty.rooms, []);
});
