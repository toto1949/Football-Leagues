import {test} from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync} from 'node:crypto';
import {PushStore,deviceSubscriptionResult,apnsSender,pushWorkerPath} from '../push.mjs';
import {transitions} from '../football.mjs';
const id='12345678-1234-1234-1234-123456789012';
const secret='87654321-4321-4321-4321-210987654321';
const wrong='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const token='a'.repeat(64),replacement='b'.repeat(64);
const m={id:1,utcDate:'2026-12-27T12:00:00Z',status:'TIMED',home:{id:1,name:'Home'},away:{id:2,name:'Away'},homeScore:null,awayScore:null};
const live={...m,status:'IN_PLAY',homeScore:0,awayScore:0};
const iso=ms=>new Date(ms).toISOString();
test('authenticated revocation is idempotent but rejects an existing ID with the wrong secret',()=>{
 const db=new PushStore();
 try{
  const put=(body,auth)=>deviceSubscriptionResult(db,'PUT',body,auth);
  const del=(auth)=>deviceSubscriptionResult(db,'DELETE',{id},auth);
  assert.equal(put({id,token,teams:[1,1]},'Bearer '+secret).status,200);
  assert.equal(put({id,token,teams:[2]},'Bearer '+wrong).status,403);
  assert.equal(del('Bearer '+wrong).status,403);
  assert.equal(db.db.prepare('SELECT COUNT(*) count FROM devices').get().count,1);
  assert.equal(del('Bearer '+secret).status,200);
  assert.equal(del('Bearer '+secret).status,200);
  assert.equal(db.db.prepare('SELECT COUNT(*) count FROM devices').get().count,0);
  assert.equal(del('Basic '+secret).status,400);
  assert.equal(put(null,'Bearer '+secret).status,400);
  assert.equal(deviceSubscriptionResult(null,'DELETE',{id},'Bearer '+secret).status,503);
 }finally{db.db.close();}
});
test('do not treat invalid APNs credentials or implicit production environment as configured',()=>{
 const key=generateKeyPairSync('ec',{namedCurve:'prime256v1'}).privateKey.export({type:'pkcs8',format:'pem'});
 const good={APNS_KEY_ID:'ABCDE12345',APNS_TEAM_ID:'12345ABCDE',APNS_TOPIC:'com.example.Sports-App',APNS_ENV:'sandbox',APNS_PRIVATE_KEY:key};
 assert.equal(typeof apnsSender(good),'function');
 assert.equal(apnsSender({...good,APNS_ENV:undefined}),null);
 assert.equal(apnsSender({...good,APNS_PRIVATE_KEY:'not a key'}),null);
 assert.equal(apnsSender({...good,APNS_TOPIC:'bad/topic'}),null);
 const rsa=generateKeyPairSync('rsa',{modulusLength:2048}).privateKey.export({type:'pkcs8',format:'pem'});
 assert.equal(apnsSender({...good,APNS_PRIVATE_KEY:rsa}),null);
 assert.equal(pushWorkerPath({DATA_MODE:'delayed',PUSH_WORKER_READY:'true',PUSH_DB_PATH:'/data/push.sqlite'}),null);
 assert.equal(pushWorkerPath({DATA_MODE:'live',PUSH_DB_PATH:'/data/push.sqlite'}),null);
 assert.equal(pushWorkerPath({DATA_MODE:'live',PUSH_WORKER_READY:'true',PUSH_DB_PATH:'push.sqlite'}),null);
 assert.equal(pushWorkerPath({DATA_MODE:'live',PUSH_WORKER_READY:'true',PUSH_DB_PATH:'/data/push.sqlite'}),'/data/push.sqlite');
});
test('live notifications reject out-of-order snapshots, stale source data and long outage backfill',async()=>{
 let clock=Date.parse('2026-12-27T12:00:00Z'),db=new PushStore(':memory:',{clock:()=>clock});
 const sent=[],send=async(_,event)=>{sent.push(event.kind);return 200;};
 try{
  db.register(id,secret,token,[1]);
  await db.process([m],send,{sourceUpdatedAt:iso(clock)});
  clock+=60000;
  await db.process([live],send,{sourceUpdatedAt:iso(clock)});
  await db.process([m],send,{sourceUpdatedAt:iso(clock-60000)});
  await db.process([live],send,{sourceUpdatedAt:iso(clock)});
  clock+=60000;
  await db.process([{...live,homeScore:1}],send,{sourceUpdatedAt:iso(clock-120000)});
  assert.deepEqual(sent,['kickoff']);
  clock+=4*60000;
  await db.process([{...live,homeScore:2}],send,{sourceUpdatedAt:iso(clock)});
  assert.deepEqual(sent,['kickoff']);
  clock+=60000;
  await db.process([{...live,homeScore:3}],send,{sourceUpdatedAt:iso(clock)});
  assert.deepEqual(sent,['kickoff','score']);
 }finally{db.db.close();}
});
test('no correction, canceled game or awarded result is announced as a goal or full-time score',()=>{
 assert.deepEqual(transitions({...live,homeScore:2,awayScore:0},{...live,homeScore:1,awayScore:1}),[]);
 assert.deepEqual(transitions({...live,status:'CANCELLED'},live),[]);
 assert.deepEqual(transitions(live,{...live,status:'AWARDED'}),[]);
 assert.deepEqual(transitions(live,{...live,status:'FINISHED',homeScore:null}),[]);
 assert.equal(transitions(live,{...live,status:'FINISHED',homeScore:1})[0].kind,'final');
});
test('overlapping batches are serialized and a revoked recipient is rechecked before its next send',async()=>{
 let clock=Date.parse('2026-12-27T12:00:00Z'),db=new PushStore(':memory:',{clock:()=>clock});
 const sent=[];
 try{
  db.register(id,secret,token,[1]);db.register(wrong,secret,replacement,[1]);
  await db.process([m],()=>{throw Error('no initial alerts');},{sourceUpdatedAt:iso(clock)});
  clock+=60000;
  let release;const firstSent=new Promise(resolve=>{release=resolve;});
  let proceed;const wait=new Promise(resolve=>{proceed=resolve;});
  const send=async(t,e)=>{sent.push([t,e.kind]);if(t===token){release();await wait;}return 200;};
  const first=db.process([live],send,{sourceUpdatedAt:iso(clock)});
  const next=db.process([live],send,{sourceUpdatedAt:iso(clock)});
  await firstSent;
  assert.equal(db.remove(wrong,secret),true);
  proceed();await Promise.all([first,next]);
  assert.deepEqual(sent,[[token,'kickoff']]);
 }finally{db.db.close();}
});
test('late APNs invalid-token rejection does not revoke a newer replacement registration',async()=>{
 let clock=Date.parse('2026-12-27T12:00:00Z'),db=new PushStore(':memory:',{clock:()=>clock});
 try{
  db.register(id,secret,token,[1]);await db.process([m],async()=>200);
  clock+=60000;
  await db.process([live],async()=>{db.register(id,secret,replacement,[1]);return 410;});
  assert.equal(db.db.prepare('SELECT token FROM devices WHERE id=?').get(id).token,replacement);
 }finally{db.db.close();}
});
