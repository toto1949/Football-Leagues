import {createHash,createSign} from 'node:crypto';
import http2 from 'node:http2';
import {DatabaseSync} from 'node:sqlite';
import {transitions,LIVE} from './football.mjs';
export const hash=s=>createHash('sha256').update(s).digest('hex');
export class PushStore {
 constructor(path=':memory:'){this.db=new DatabaseSync(path);this.db.exec(`CREATE TABLE IF NOT EXISTS devices(id TEXT PRIMARY KEY, secretHash TEXT NOT NULL, token TEXT NOT NULL UNIQUE, teams TEXT NOT NULL, updated INTEGER NOT NULL); CREATE TABLE IF NOT EXISTS snapshots(matchID INTEGER PRIMARY KEY, data TEXT NOT NULL, updated INTEGER NOT NULL); CREATE TABLE IF NOT EXISTS deliveries(deviceID TEXT NOT NULL, event TEXT NOT NULL, created INTEGER NOT NULL, PRIMARY KEY(deviceID,event));`);}
 register(id,secret,token,teams){
  const existing=this.db.prepare('SELECT secretHash FROM devices WHERE id=?').get(id);
  if(existing&&existing.secretHash!==hash(secret))return false;
  const collision=this.db.prepare('SELECT id FROM devices WHERE token=?').get(token);
  if(collision&&collision.id!==id)return false;
  this.db.prepare('INSERT INTO devices VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET token=excluded.token,teams=excluded.teams,updated=excluded.updated').run(id,hash(secret),token,JSON.stringify(teams),Date.now());return true;
 }
 remove(id,secret){return this.db.prepare('DELETE FROM devices WHERE id=? AND secretHash=?').run(id,hash(secret)).changes>0;}
 prune(){const now=Date.now();this.db.prepare('DELETE FROM devices WHERE updated<?').run(now-30*86400000);this.db.prepare('DELETE FROM snapshots WHERE updated<?').run(now-7*86400000);this.db.prepare('DELETE FROM deliveries WHERE created<?').run(now-7*86400000);}
 async process(matches,send){
  for(const m of matches){
   const prev=this.db.prepare('SELECT data FROM snapshots WHERE matchID=?').get(m.id);
   let events=transitions(prev?JSON.parse(prev.data):null,m);
   this.db.prepare('INSERT INTO snapshots VALUES(?,?,?) ON CONFLICT(matchID) DO UPDATE SET data=excluded.data,updated=excluded.updated').run(m.id,JSON.stringify(m),Date.now());
   for(const event of events){
    for(const d of this.db.prepare('SELECT id,token,teams FROM devices').all()){
     let teams=JSON.parse(d.teams);if(!teams.includes(m.home.id)&&!teams.includes(m.away.id))continue;
     let key=m.id+':'+event.key;
     if(!this.db.prepare('INSERT OR IGNORE INTO deliveries VALUES(?,?,?)').run(d.id,key,Date.now()).changes)continue;
     try{let status=await send(d.token,event,m.id);if(status===410)this.db.prepare('DELETE FROM devices WHERE id=?').run(d.id);}catch{ /* At most one attempt per event/device; never spam on uncertain delivery. */ }
    }
   }
  }
 }
}
export function apnsSender(env=process.env){
 let {APNS_KEY_ID:keyID,APNS_TEAM_ID:teamID,APNS_PRIVATE_KEY:privateKey,APNS_TOPIC:topic}=env;
 if(!keyID||!teamID||!privateKey||!topic)return null;
 const host=env.APNS_ENV==='sandbox'?'https://api.sandbox.push.apple.com':'https://api.push.apple.com';
 let jwt='',issued=0;
 function auth(){let now=Math.floor(Date.now()/1000);if(now-issued<45*60&&jwt)return jwt; const encode=v=>Buffer.from(JSON.stringify(v)).toString('base64url');let data=encode({alg:'ES256',kid:keyID})+'.'+encode({iss:teamID,iat:now});let sign=createSign('SHA256');sign.update(data);jwt=data+'.'+sign.sign({key:privateKey.replace(/\\n/g,'\n'),dsaEncoding:'ieee-p1363'}).toString('base64url');issued=now;return jwt;}
 return (token,event,matchID)=>new Promise((resolve,reject)=>{const client=http2.connect(host);let ended=false;const finish=(err,status)=>{if(ended)return;ended=true;client.destroy();err?reject(err):resolve(status);};client.on('error',err=>finish(err));const req=client.request({':method':'POST',':path':'/3/device/'+token,authorization:'bearer '+auth(),'apns-topic':topic,'apns-push-type':'alert','apns-priority':'10','apns-expiration':'0','apns-collapse-id':String(matchID)+':'+event.kind});let status=500;req.on('response',h=>status=Number(h[':status']));req.on('data',()=>{});req.on('end',()=>finish(null,status));req.on('error',e=>finish(e));req.setTimeout(8000,()=>finish(Error('APNs timeout')));req.end(JSON.stringify({aps:{alert:{title:event.title,body:event.body},sound:'default'},matchID}));});
}
