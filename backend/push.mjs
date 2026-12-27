import {createHash,createPrivateKey,createSign,timingSafeEqual} from 'node:crypto';
import {isAbsolute} from 'node:path';
import http2 from 'node:http2';
import {DatabaseSync} from 'node:sqlite';
import {transitions} from './football.mjs';
export const hash=s=>createHash('sha256').update(s).digest('hex');
const matchesSecret=(stored,secret)=>{
 const actual=Buffer.from(hash(secret),'hex'), expected=Buffer.from(stored,'hex');
 return actual.length===expected.length&&timingSafeEqual(actual,expected);
};
const uuid=s=>typeof s==='string'&&/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(s);
export function deviceSubscriptionResult(db,method,payload,authorization){
 if(!db)return {status:503,body:{error:'Live alerts not configured'}};
 const secret=typeof authorization==='string'?authorization.match(/^Bearer ([0-9a-f-]{36})$/i)?.[1]:null;
 if(!payload||typeof payload!=='object'||Array.isArray(payload)||!uuid(payload.id)||!uuid(secret))
  return {status:400,body:{error:'Invalid subscription'}};
 if(method==='PUT'){
  if(typeof payload.token!=='string'||!/^[0-9a-f]{32,256}$/.test(payload.token)||
   !Array.isArray(payload.teams)||payload.teams.length>50||payload.teams.some(x=>!Number.isSafeInteger(x)||x<=0))
   return {status:400,body:{error:'Invalid subscription'}};
  const ok=db.register(payload.id,secret,payload.token,[...new Set(payload.teams)]);
  return {status:ok?200:403,body:{ok}};
 }
 if(method==='DELETE'){
  // An absent ID is an idempotent success; existing registrations require their secret.
  const ok=db.remove(payload.id,secret);
  return {status:ok?200:403,body:{ok}};
 }
 return {status:405,body:{error:'Method not allowed'}};
}
export class PushStore {
 constructor(path=':memory:',{clock=Date.now}={}){
  this.db=new DatabaseSync(path);this.clock=clock;this.queue=Promise.resolve();
  this.db.exec(`CREATE TABLE IF NOT EXISTS devices(id TEXT PRIMARY KEY, secretHash TEXT NOT NULL, token TEXT NOT NULL UNIQUE, teams TEXT NOT NULL, updated INTEGER NOT NULL); CREATE TABLE IF NOT EXISTS snapshots(matchID INTEGER PRIMARY KEY, data TEXT NOT NULL, updated INTEGER NOT NULL); CREATE TABLE IF NOT EXISTS deliveries(deviceID TEXT NOT NULL, event TEXT NOT NULL, created INTEGER NOT NULL, PRIMARY KEY(deviceID,event));`);
 }
 register(id,secret,token,teams){
  const existing=this.db.prepare('SELECT secretHash FROM devices WHERE id=?').get(id);
  if(existing&&!matchesSecret(existing.secretHash,secret))return false;
  const collision=this.db.prepare('SELECT id FROM devices WHERE token=?').get(token);
  if(collision&&collision.id!==id)return false;
  this.db.prepare('INSERT INTO devices VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET token=excluded.token,teams=excluded.teams,updated=excluded.updated').run(id,hash(secret),token,JSON.stringify(teams),this.clock());return true;
 }
 remove(id,secret){
  const existing=this.db.prepare('SELECT secretHash FROM devices WHERE id=?').get(id);
  if(!existing)return true;
  if(!matchesSecret(existing.secretHash,secret))return false;
  this.db.prepare('DELETE FROM devices WHERE id=? AND secretHash=?').run(id,existing.secretHash);
  return true;
 }
 prune(){const now=this.clock();this.db.prepare('DELETE FROM devices WHERE updated<?').run(now-30*86400000);this.db.prepare('DELETE FROM snapshots WHERE updated<?').run(now-7*86400000);this.db.prepare('DELETE FROM deliveries WHERE created<?').run(now-7*86400000);}
 process(matches,send,{sourceUpdatedAt}={}){
  // Serialise batches even if a caller accidentally overlaps polling ticks.
  // Stale/cached batches with a provider timestamp cannot overwrite a newer snapshot.
  const explicit=sourceUpdatedAt!==undefined,at=explicit?Date.parse(sourceUpdatedAt):this.clock();
  const task=this.queue.then(()=>this.processBatch(matches,send,at,explicit));
  this.queue=task.catch(()=>{});
  return task;
 }
 async processBatch(matches,send,at,explicit){
  const now=this.clock();
  if(!Number.isFinite(at)||at>now+30000||now-at>90_000)return;
  for(const m of matches){
   const prev=this.db.prepare('SELECT data,updated FROM snapshots WHERE matchID=?').get(m.id);
   if(prev&&explicit&&prev.updated>=at)continue;
   // Do not backfill events after a sleeping/restarted worker or an upstream outage.
   const events=transitions(prev&&at-prev.updated<=180_000?JSON.parse(prev.data):null,m);
   this.db.prepare('INSERT INTO snapshots VALUES(?,?,?) ON CONFLICT(matchID) DO UPDATE SET data=excluded.data,updated=excluded.updated').run(m.id,JSON.stringify(m),at);
   for(const event of events){
    const subscribers=this.db.prepare('SELECT id FROM devices').all();
    for(const {id} of subscribers){
     // Recheck after every awaited send, as consent/team membership/token may have changed.
     const d=this.db.prepare('SELECT id,token,teams,updated FROM devices WHERE id=?').get(id);
     if(!d||this.clock()-d.updated>30*86400000||!JSON.parse(d.teams).some(t=>t===m.home.id||t===m.away.id))continue;
     if(this.clock()-at>90_000)return;
     const key=m.id+':'+event.key;
     if(!this.db.prepare('INSERT OR IGNORE INTO deliveries VALUES(?,?,?)').run(d.id,key,this.clock()).changes)continue;
     try{
      const status=await send(d.token,event,m.id,m.utcDate);
      // A late rejection must not remove a replacement token or newer registration.
      if(status===410)this.db.prepare('DELETE FROM devices WHERE id=? AND token=? AND updated=?').run(d.id,d.token,d.updated);
     }catch{ /* Uncertain delivery: at most one attempt per event/device; do not spam. */ }
    }
   }
  }
 }
}
export function pushWorkerPath(env=process.env){
 // Explicit operator acknowledgement: an always-on worker and persistent storage
 // have been provisioned. Never enable remote alerts on a sleeping/ephemeral preview.
 const path=env.PUSH_DB_PATH;
 return env.PUSH_WORKER_READY==='true'&&env.DATA_MODE==='live'&&typeof path==='string'&&isAbsolute(path)?path:null;
}
export function apnsSender(env=process.env){
 const {APNS_KEY_ID:keyID,APNS_TEAM_ID:teamID,APNS_PRIVATE_KEY:privateKey,APNS_TOPIC:topic,APNS_ENV:environment}=env;
 if(!/^[A-Z0-9]{10}$/.test(keyID??'')||!/^[A-Z0-9]{10}$/.test(teamID??'')||
  !/^[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$/.test(topic??'')||!['sandbox','production'].includes(environment)||!privateKey)return null;
 let key;
 try{key=createPrivateKey(privateKey.replace(/\\n/g,'\n'));if(key.asymmetricKeyType!=='ec'||key.asymmetricKeyDetails?.namedCurve!=='prime256v1')return null;}catch{return null;}
 const host=environment==='sandbox'?'https://api.sandbox.push.apple.com':'https://api.push.apple.com';
 let jwt='',issued=0;
 function auth(){const now=Math.floor(Date.now()/1000);if(now-issued<45*60&&jwt)return jwt;const encode=v=>Buffer.from(JSON.stringify(v)).toString('base64url');const data=encode({alg:'ES256',kid:keyID})+'.'+encode({iss:teamID,iat:now});const sign=createSign('SHA256');sign.update(data);jwt=data+'.'+sign.sign({key,dsaEncoding:'ieee-p1363'}).toString('base64url');issued=now;return jwt;}
 return (token,event,matchID,utcDate)=>new Promise((resolve,reject)=>{
  const client=http2.connect(host);let ended=false;
  const finish=(err,status)=>{if(ended)return;ended=true;client.destroy();err?reject(err):resolve(status);};
  client.on('error',err=>finish(err));
  let req;
  try{req=client.request({':method':'POST',':path':'/3/device/'+token,authorization:'bearer '+auth(),'apns-topic':topic,'apns-push-type':'alert','apns-priority':'10','apns-expiration':'0','apns-collapse-id':String(matchID)+':'+event.kind});}
  catch(e){finish(e);return;}
  let status=500;req.on('response',h=>status=Number(h[':status']));req.on('data',()=>{});req.on('end',()=>finish(null,status));req.on('error',e=>finish(e));req.setTimeout(8000,()=>finish(Error('APNs timeout')));
  req.end(JSON.stringify({aps:{alert:{title:event.title,body:event.body},sound:'default'},sport:'football',matchID,providerDate:typeof utcDate==='string'?utcDate.slice(0,10):null}));
 });
}
