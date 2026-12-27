import http from 'node:http';
import {Provider,validDate} from './football.mjs';
import {PushStore,apnsSender} from './push.mjs';
import {MultiSportsProvider} from './multi-sports.mjs';
import {PitchProvider} from './pitch.mjs';
import {ProfileEnrichmentProvider} from './profile-enrichment.mjs';
const provider=new Provider({token:process.env.FOOTBALL_DATA_TOKEN,mode:process.env.DATA_MODE,ttlMs:60000});
const multi=new MultiSportsProvider({token:process.env.BDL_API_KEY,enabled:(process.env.BDL_ENABLED_SPORTS??'').split(',')});
const pitch=new PitchProvider({token:process.env.PITCH_API_KEY});
const enrichment=new ProfileEnrichmentProvider();
const sender=apnsSender();const pushes=Boolean(sender&&provider.token&&provider.mode==='live');
const db=pushes?new PushStore(process.env.PUSH_DB_PATH??'push.sqlite'):null;
const buckets=new Map();
function json(res,status,data){res.writeHead(status,{'Content-Type':'application/json','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(JSON.stringify(data));}
async function readJSON(req){let n=0,chunks=[];for await(const c of req){n+=c.length;if(n>8192)throw Object.assign(Error('Request too large'),{status:413});chunks.push(c);}try{return JSON.parse(Buffer.concat(chunks));}catch{throw Object.assign(Error('Invalid JSON'),{status:400});}}
const allowedID=s=>typeof s==='string'&&/^[0-9a-fA-F-]{36}$/.test(s), allowedSecret=s=>typeof s==='string'&&/^[0-9a-fA-F-]{36}$/.test(s);
const server=http.createServer(async(req,res)=>{try{
 const url=new URL(req.url,'http://gateway'); const ip=req.socket.remoteAddress||'unknown',now=Date.now();
 const b=buckets.get(ip);if(b&&now<b.until){if(++b.count>180)return json(res,429,{error:'Too many requests'});} else {if(buckets.size>5000)buckets.clear();buckets.set(ip,{until:now+60000,count:1});}
 if(req.method==='GET'&&url.pathname==='/health')return json(res,200,{ok:true,configured:!!provider.token,dataMode:provider.mode,pushEnabled:pushes});
 if(req.method==='GET'&&url.pathname==='/v2/profile-enrichment')return json(res,200,await enrichment.enrichment({kind:url.searchParams.get('kind'),sport:url.searchParams.get('sport'),name:url.searchParams.get('name')??'',team:url.searchParams.get('team')??'',code:url.searchParams.get('code')??''}));
 if(req.method==='GET'&&url.pathname==='/v2/sports')return json(res,200,multi.capabilities());
 if(req.method==='GET'&&/^\/v2\/sports\/[A-Za-z]+\/games$/.test(url.pathname))return json(res,200,await multi.games(url.pathname.split('/')[3],url.searchParams.get('date')));
 if(req.method==='GET'&&/^\/v2\/football\/[0-9]+\/details$/.test(url.pathname)){
   const date=url.searchParams.get('date'),id=Number(url.pathname.split('/')[3]);
   if(!validDate(date)||!Number.isSafeInteger(id)||id<=0)return json(res,400,{error:'Invalid match or date'});
   if(!pitch.token)return json(res,200,{available:false,reason:'Match data is not configured'});
   const envelope=await provider.matches(date), match=envelope.matches.find(m=>m.id===id);
   if(!match)return json(res,404,{error:'Match not found'});
   return json(res,200,await pitch.details(match,date));
 }
 if(req.method==='GET'&&/^\/v2\/sports\/[A-Za-z]+\/teams$/.test(url.pathname))return json(res,200,await multi.teams(url.pathname.split('/')[3]));
 if(req.method==='GET'&&/^\/v2\/football\/teams\/[0-9]+$/.test(url.pathname))return json(res,200,await provider.teamProfile(Number(url.pathname.split('/').pop())));
 if(req.method==='GET'&&url.pathname==='/v1/matches')return json(res,200,await provider.matches(url.searchParams.get('date')));
 if(req.method==='GET'&&/^\/v1\/standings\/[A-Z0-9]+$/.test(url.pathname))return json(res,200,await provider.standings(url.pathname.split('/').pop()));
 if(req.method==='PUT'&&url.pathname==='/v1/device'){if(!db)return json(res,503,{error:'Live alerts not configured'});let p=await readJSON(req),secret=req.headers.authorization?.replace(/^Bearer /,'');if(!allowedID(p.id)||!allowedSecret(secret)||typeof p.token!=='string'||!/^[a-f0-9]{32,256}$/.test(p.token)||!Array.isArray(p.teams)||p.teams.length>50||p.teams.some(x=>!Number.isSafeInteger(x)||x<=0))return json(res,400,{error:'Invalid subscription'});let ok=db.register(p.id,secret,p.token,[...new Set(p.teams)]);return json(res,ok?200:403,{ok});}
 if(req.method==='DELETE'&&url.pathname==='/v1/device'){if(!db)return json(res,503,{error:'Live alerts not configured'});let p=await readJSON(req),secret=req.headers.authorization?.replace(/^Bearer /,'');if(!allowedID(p.id)||!allowedSecret(secret))return json(res,400,{error:'Invalid subscription'});db.remove(p.id,secret);return json(res,200,{ok:true});}
 return json(res,404,{error:'Not found'});
 }catch(e){return json(res,e.status??503,{error:e.status===400?e.message:'Data temporarily unavailable'});}});
server.requestTimeout=15000;server.headersTimeout=10000;
server.listen(Number(process.env.PORT??8080),'0.0.0.0',()=>console.log('Football gateway listening; mode='+provider.mode+', push='+pushes));
if(db&&sender){let busy=false;const poll=async()=>{if(busy)return;busy=true;try{let today=new Date().toISOString().slice(0,10),result=await provider.matches(today);if(!result.stale)await db.process(result.matches,sender);db.prune();}catch{}finally{busy=false;}};setInterval(poll,60000).unref();poll();}
