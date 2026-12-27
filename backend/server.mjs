import http from 'node:http';
import {Provider,validDate} from './football.mjs';
import {PushStore,apnsSender,pushWorkerPath,deviceSubscriptionResult} from './push.mjs';
import {MultiSportsProvider} from './multi-sports.mjs';
import {PitchProvider} from './pitch.mjs';
import {ProfileEnrichmentProvider} from './profile-enrichment.mjs';
import {OfficialMediaRegistry} from './official-media.mjs';
import {officialProjector} from './official-media-projector.mjs';
const provider=new Provider({token:process.env.FOOTBALL_DATA_TOKEN,mode:process.env.DATA_MODE,ttlMs:60000});
const multi=new MultiSportsProvider({token:process.env.BDL_API_KEY,enabled:(process.env.BDL_ENABLED_SPORTS??'').split(',')});
const officialMedia=new OfficialMediaRegistry(),media=officialProjector(officialMedia);
const pitch=new PitchProvider({token:process.env.PITCH_API_KEY,officialMedia});
const enrichment=new ProfileEnrichmentProvider();
const sender=apnsSender(),workerPath=pushWorkerPath();
// Existing durable subscriptions can still be revoked if the APNs/live feed is temporarily disabled.
let db=null;
if(process.env.PUSH_WORKER_READY==='true'&&process.env.PUSH_DB_PATH?.startsWith('/')){try{db=new PushStore(process.env.PUSH_DB_PATH);}catch{console.error('Push subscription storage unavailable');}}
const pushes=Boolean(sender&&provider.token&&workerPath&&db);
const buckets=new Map();
function json(res,status,data){res.writeHead(status,{'Content-Type':'application/json','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(JSON.stringify(data));}
async function readJSON(req){let n=0,chunks=[];for await(const c of req){n+=c.length;if(n>8192)throw Object.assign(Error('Request too large'),{status:413});chunks.push(c);}try{return JSON.parse(Buffer.concat(chunks));}catch{throw Object.assign(Error('Invalid JSON'),{status:400});}}
async function teamProfileWithMedia(id){
 const profile=await provider.teamProfile(id);
 let season=null;
 if(!profile.stale&&officialMedia.hasPlayerAssets('football-data','football')){
  try{
   const league=profile.competitions.filter(x=>['PL','PD','SA','BL1','FL1','DED','PPL','ELC','BSA'].includes(x.code));
   if(league.length===1){
    const data=await provider.get('competitions/'+league[0].code,3600000),s=data.data.currentSeason,today=new Date().toISOString().slice(0,10);
    if(!data.stale&&validDate(s?.startDate)&&validDate(s?.endDate)&&s.startDate<=today&&today<=s.endDate){
     const a=s.startDate.slice(0,4),b=s.endDate.slice(0,4);season=a===b?a:a+'/'+b;
    }
   }
  }catch{/* Original badge or credited editorial portrait remains available. */}
 }
 return media.team(profile,season);
}
const server=http.createServer(async(req,res)=>{try{
 const url=new URL(req.url,'http://gateway'); const ip=req.socket.remoteAddress||'unknown',now=Date.now();
 const b=buckets.get(ip);if(b&&now<b.until){if(++b.count>180)return json(res,429,{error:'Too many requests'});} else {if(buckets.size>5000)buckets.clear();buckets.set(ip,{until:now+60000,count:1});}
 if(req.method==='GET'&&url.pathname==='/health')return json(res,200,{ok:true,configured:!!provider.token,dataMode:provider.mode,pushEnabled:pushes});
 if(req.method==='GET'&&url.pathname==='/v2/profile-enrichment')return json(res,200,await enrichment.enrichment({kind:url.searchParams.get('kind'),sport:url.searchParams.get('sport'),name:url.searchParams.get('name')??'',team:url.searchParams.get('team')??'',code:url.searchParams.get('code')??''}));
 if(req.method==='GET'&&url.pathname==='/v2/sports')return json(res,200,multi.capabilities());
 if(req.method==='GET'&&/^\/v2\/sports\/[A-Za-z]+\/games$/.test(url.pathname)){const sport=url.pathname.split('/')[3];return json(res,200,media.games(await multi.games(sport,url.searchParams.get('date')),sport));}
 if(req.method==='GET'&&url.pathname==='/v2/football/live-overlays'){
   const date=url.searchParams.get('date');if(!validDate(date))return json(res,400,{error:'Invalid date'});
   if(date!==new Date().toISOString().slice(0,10)||!pitch.token)return json(res,200,{snapshots:[],partial:false});
   const envelope=await provider.matches(date);
   return json(res,200,envelope.stale?{snapshots:[],partial:true}:await pitch.liveOverlays(envelope.matches,date));
 }
 if(req.method==='GET'&&/^\/v2\/football\/[0-9]+\/details$/.test(url.pathname)){
   const date=url.searchParams.get('date'),id=Number(url.pathname.split('/')[3]);
   if(!validDate(date)||!Number.isSafeInteger(id)||id<=0)return json(res,400,{error:'Invalid match or date'});
   if(!pitch.token)return json(res,200,{available:false,reason:'Match data is not configured'});
   const envelope=await provider.matches(date), match=envelope.matches.find(m=>m.id===id);
   if(!match)return json(res,404,{error:'Match not found'});
   return json(res,200,await pitch.details(match,date));
 }
 if(req.method==='GET'&&/^\/v2\/sports\/[A-Za-z]+\/teams$/.test(url.pathname)){const sport=url.pathname.split('/')[3];return json(res,200,media.directory(await multi.teams(sport),sport));}
 if(req.method==='GET'&&/^\/v2\/football\/teams\/[0-9]+$/.test(url.pathname))return json(res,200,await teamProfileWithMedia(Number(url.pathname.split('/').pop())));
 if(req.method==='GET'&&url.pathname==='/v1/matches')return json(res,200,media.matches(await provider.matches(url.searchParams.get('date'))));
 if(req.method==='GET'&&/^\/v1\/standings\/[A-Z0-9]+$/.test(url.pathname)){const code=url.pathname.split('/').pop();return json(res,200,media.standings(await provider.standings(code),code));}
 if(['PUT','DELETE'].includes(req.method)&&url.pathname==='/v1/device'){
  if(!db||(req.method==='PUT'&&!pushes))return json(res,503,{error:'Live alerts not configured'});
  const result=deviceSubscriptionResult(db,req.method,await readJSON(req),req.headers.authorization);
  return json(res,result.status,result.body);
 }
 return json(res,404,{error:'Not found'});
 }catch(e){return json(res,e.status??503,{error:e.status===400?e.message:'Data temporarily unavailable'});}});
server.requestTimeout=15000;server.headersTimeout=10000;
server.listen(Number(process.env.PORT??8080),'0.0.0.0',()=>console.log('Football gateway listening; mode='+provider.mode+', push='+pushes));
if(pushes){let busy=false;const poll=async()=>{if(busy)return;busy=true;try{let today=new Date().toISOString().slice(0,10),result=await provider.matches(today);if(!result.stale&&result.dataMode==='live')await db.process(result.matches,sender,{sourceUpdatedAt:result.updatedAt});db.prune();}catch{}finally{busy=false;}};setInterval(poll,60000).unref();poll();}
