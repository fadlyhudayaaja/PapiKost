import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {test} from 'node:test';
import {bookingHandler,leaseEnd} from '../bookings.mjs';

test('booking HTTP routes require POST, valid identity and bounded JSON before any database call',async t=>{
  let calls=0;
  const handle=bookingHandler({baseUrl:'https://example.invalid/api',
    async verify(token){ if(token!=='valid') throw Error(); return {uid:'renter'}; },
    db(){calls++; throw Error();}});
  const server=createServer((req,res)=>handle(req,res,(_,r)=>{r.writeHead(404);r.end();}));
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>{server.close(resolve);server.closeAllConnections();}));
  const url='http://127.0.0.1:'+server.address().port+'/api/v1/bookings/lookup';
  const post=(token,body)=>fetch(url,{method:'POST',headers:{Authorization:'Bearer '+token},body});
  assert.equal((await fetch(url)).status,404);
  assert.equal((await post('expired','{}')).status,401);
  assert.equal((await post('valid','invalid')).status,400);
  assert.equal((await post('valid','x'.repeat(20000))).status,413);
  assert.equal(calls,0);
});

test('rental end is exclusive and clamps the check-in day to the last day of the destination month',()=>{
  for(const [start,months,end] of [['2028-01-31',1,'2028-02-29'],['2027-01-31',1,'2027-02-28'],
    ['2026-11-27',3,'2027-02-27']]) {
    assert.equal(leaseEnd(new Date(start+'T00:00:00Z'),months).toISOString().slice(0,10),end);
  }
});
