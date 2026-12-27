import { LIVE, FINAL, validDate } from './football.mjs';
// Cross-provider league identifiers were verified against PitchAPI's /leagues catalogue.
// Unknown cup/league mappings intentionally fall back to football-data.org.
export const PITCH_LEAGUES=Object.freeze({
  PL:'l_4WFCIZ',ELC:'l_4DWyTT',PD:'l_0ErfuF',SA:'l_0ALvwF',BL1:'l_1Isor4',
  FL1:'l_3FJFUl',DED:'l_4H43wr',PPL:'l_4QexZg',BSA:'l_1D8Xrl',CL:'l_0bfbkO',WC:'l_1XLtP0'
});
const aliases=Object.freeze({
  'man united':'manchester united','man utd':'manchester united','man city':'manchester city',
  'nottingham':'nottingham forest','amadora':'estrela da amadora','sporting cp':'sporting',
  'psg':'paris saint germain','paris sg':'paris saint germain','bayern':'bayern munchen',
  'bayern munich':'bayern munchen','inter':'internazionale','inter milan':'internazionale',
  'ac milan':'milan','atletico madrid':'atletico madrid','real madrid':'real madrid'
});
const failure=(message,status=503)=>Object.assign(new Error(message),{status});
const str=(v,max=110)=>typeof v==='string'?v.trim().slice(0,max):typeof v==='number'&&Number.isFinite(v)?String(v):null;
const number=v=>Number.isSafeInteger(v)&&v>=0?v:null;
const unit=v=>typeof v==='number'&&Number.isFinite(v)&&v>=0&&v<=1?v:null;
const notNull=v=>v!==null&&v!==undefined;
const idOK=v=>typeof v==='string'&&/^m_[A-Za-z0-9]+$/.test(v);
export function canonicalTeam(value){
  if(typeof value!=='string')return '';
  const name=value.normalize('NFKD').replace(/\p{M}/gu,'').toLowerCase()
     .replace(/[^a-z0-9 ]/g,' ').split(/\s+/).filter(x=>x&&!['fc','afc','cf','cd','sc','ac','sfc','ssc','bfc'].includes(x)).join(' ');
  return aliases[name]??name;
}
function names(team){return new Set([team?.name,team?.fullName].map(canonicalTeam).filter(Boolean));}
export function resolvePitchMatch(match,rows){
  const league=PITCH_LEAGUES[match?.competition?.code],start=Date.parse(match?.utcDate);
  if(!league||!Number.isFinite(start)||!Array.isArray(rows))return null;
  const home=names(match.home),away=names(match.away);
  const hits=rows.filter(p=>idOK(p?.id)&&p.league?.id===league&&
    Math.abs(Date.parse(p.time_utc)-start)<=5*60000&&home.has(canonicalTeam(p.home_team?.name))&&away.has(canonicalTeam(p.away_team?.name)));
  return hits.length===1?hits[0]:null;
}
const stateMap={started:'IN_PLAY',finished:'FINISHED',not_started:'TIMED',postponed:'POSTPONED',canceled:'CANCELLED',awarded:'AWARDED'};
function statValue(stat){
  const value=str(stat?.value,40);if(value===null)return null;
  const total=str(stat?.total,40);return total?value+'/'+total:value;
}
const interestingPlayerStats=new Set(['Minutes played','Goals','Assists','Shots on target','Total shots','Expected goals (xG)','Expected assists (xA)','Accurate passes','Touches','Chances created','Saves','Tackles','Interceptions','Rating']);
function staticPlayerStats(rows){
  const byID=new Map();
  for(const row of Array.isArray(rows)?rows:[]){
    const values=new Map();
    for(const group of row.stats??[])for(const [title,entry] of Object.entries(group.stats??{})){
      if(!interestingPlayerStats.has(title))continue;
      const value=statValue(entry.stat);if(value!==null)values.set(title,{title,value});
    }
    if(row.player?.id)byID.set(row.player.id,[...values.values()].slice(0,20));
  }
  return byID;
}
function directPlayerStats(values){
  return (Array.isArray(values)?values:[]).filter(x=>interestingPlayerStats.has(x.title)).map(x=>({title:str(x.title),value:statValue(x)})).filter(x=>x.title&&x.value!==null).slice(0,20);
}
function lineupSide(staticSide,liveSide,statsByID){
  if(!staticSide&&!liveSide)return null;
  const livePlayers=new Map([...(liveSide?.starters??[]),...(liveSide?.subs??[])].map(p=>[p.player_id,p]));
  function player(p){
    if(!p?.player_id||!str(p.name))return null;
    const current=livePlayers.get(p.player_id);
    return {id:str(p.player_id),name:str(p.name),number:str(p.shirt_number,8),captain:Boolean(p.is_captain),
      x:unit(p.pitch_x),y:unit(p.pitch_y),status:str(current?.status,25),
      stats:current?.stats?directPlayerStats(current.stats):(statsByID.get(p.player_id)??[])};
  }
  const basis=staticSide??liveSide;
  return {formation:str(basis.formation,20),confirmed:basis.confirmed===true,coach:str(basis.coach?.name),
    starters:(basis.starters??[]).map(player).filter(Boolean).slice(0,22),
    substitutes:(basis.subs??[]).map(player).filter(Boolean).slice(0,35)};
}
function normalizeStats(staticStats,liveStats){
  const raw=Array.isArray(liveStats)?liveStats:
    (staticStats?.periods?.find(x=>x.period==='All')?.groups??[]).flatMap(g=>(g.items??[]).map(x=>({...x,group:g.group_name})));
  const seen=new Set();
  return raw.map(x=>({
    id:str(x.key)||str(x.title),group:str(x.group)||'Match stats',title:str(x.title),home:str(x.home,50),away:str(x.away,50)
  })).filter(x=>x.id&&x.title&&(notNull(x.home)||notNull(x.away))&&!seen.has(x.id)&&seen.add(x.id)).slice(0,90);
}
function normalizeEvents(data,pitch){
  const rows=Array.isArray(data)?data:data?.events??[];
  return rows.slice(0,100).map((e,index)=>{
    const type=str(e.type??e.event_type,35)??'event';
    const side=e.team_id===pitch.home_team?.id?'home':e.team_id===pitch.away_team?.id?'away':null;
    return {id:index+':'+type+':'+(e.minute??''),type,minute:number(e.minute),added:number(e.added??e.minute_added),side,
      player:str(e.player?.name),playerIn:str(e.player_in?.name),playerOut:str(e.player_out?.name),assist:str(e.assist?.name),detail:str(e.detail)};
  });
}
export function verifiedLiveScore(match,live,now){
 const fetchedAt=Date.parse(live?.fetched_at);
 const age=typeof live?.age_seconds==='number'&&Number.isFinite(fetchedAt)?Math.max(live.age_seconds,Math.floor((now-fetchedAt)/1000),0):Infinity;
 const status=stateMap[live?.status];
 if(!live||live.stale!==false||!Number.isFinite(fetchedAt)||now-fetchedAt>90000||now-fetchedAt< -10000||age>90)return null;
 if(!status||(!live.live&&status!=='FINISHED')||(live.live&&status!=='IN_PLAY'))return null;
 const homeScore=number(live.score_home),awayScore=number(live.score_away);
 if(homeScore===null||awayScore===null)return null;
 return {matchId:match.id,status,clock:str(live.clock?.display,20),homeScore,awayScore,
   sourceFetchedAt:new Date(fetchedAt).toISOString(),live:Boolean(live.live)};
}
export function normalizeDetails(match,pitch,parts,now){
  const live=parts.live,fetchedAt=Date.parse(live?.fetched_at);
  const age=typeof live?.age_seconds==='number'&&Number.isFinite(fetchedAt)?Math.max(live.age_seconds,Math.floor((now-fetchedAt)/1000),0):null;
  const fresh=live&&live.stale===false&&Number.isFinite(fetchedAt)&&
    now-fetchedAt<=90000&&now-fetchedAt>=-10000&&age!==null&&age<=90;
  const stats=staticPlayerStats(parts.players);
  const confirmed=parts.lineups;
  const h=lineupSide(confirmed?.home,live?.lineups?.home,stats),a=lineupSide(confirmed?.away,live?.lineups?.away,stats);
  const actualStatus=stateMap[live?.status]??stateMap[pitch.status]??match.status;
  return {available:true,source:'PitchAPI',matchId:match.id,updatedAt:new Date(now).toISOString(),
    live:Boolean(live?.live&&fresh),stale:Boolean(live&&!fresh),sourceFetchedAt:Number.isFinite(fetchedAt)?new Date(fetchedAt).toISOString():null,
    sourceAgeSeconds:age,status:fresh?actualStatus:match.status,clock:fresh?str(live?.clock?.display,20):null,
    homeScore:fresh?(number(live.score_home)??match.homeScore):match.homeScore,
    awayScore:fresh?(number(live.score_away)??match.awayScore):match.awayScore,
    lineups:{home:h,away:a},
    events:normalizeEvents(live?.events??parts.events,pitch),stats:normalizeStats(parts.stats,live?.stats),
    partial:Boolean(parts.partial||!h||!a)};
}
export class PitchProvider {
 constructor({token,clock=Date.now,fetcher=fetch,officialMedia}={}){
  this.token=token;this.clock=clock;this.fetcher=fetcher;this.officialMedia=officialMedia;this.cache=new Map();this.pending=new Map();this.started=[];this.liveStarted=[];this.blockUntil=0;this.day='';this.dayCount=0;
 }
 async get(path,ttl){
  if(!this.token)throw failure('Detailed soccer data not configured',503);
  const now=this.clock(),cached=this.cache.get(path);
  if(cached&&now-cached.at<ttl)return cached.data;
  if(this.pending.has(path))return this.pending.get(path);
  const task=this.request(path,cached,now);
  this.pending.set(path,task);
  try{return await task;}finally{this.pending.delete(path);}
 }
 async request(path,cached,now){
  this.started=this.started.filter(t=>now-t<60000);this.liveStarted=this.liveStarted.filter(t=>now-t<60000);
  const date=new Date(now).toISOString().slice(0,10);if(date!==this.day){this.day=date;this.dayCount=0;}
  const isLive=path.endsWith('/live');
  // Conservative caps below the advertised free tier; one shared cache and no background polling.
  if(now<this.blockUntil||this.started.length>=90||(isLive&&this.liveStarted.length>=40)||this.dayCount>=10000){
    if(cached&&now-cached.at<5*60000){return isLive?{...cached.data,stale:true}:cached.data;}
    throw failure('PitchAPI quota temporarily limited',429);
  }
  this.started.push(now);if(isLive)this.liveStarted.push(now);this.dayCount++;
  try{
   const r=await this.fetcher('https://api.pitchapi.dev/v1'+path,{headers:{'X-API-KEY':this.token},signal:AbortSignal.timeout(8500)});
   if(r.status===429){const wait=Number(r.headers.get('retry-after')??60);this.blockUntil=now+Math.max(1,Number.isFinite(wait)?wait:60)*1000;}
   if(!r.ok)throw failure('PitchAPI data unavailable',r.status===404?404:r.status===429?429:502);
   const j=await r.json();if(j.data==null)throw failure('PitchAPI response missing data',502);
   if(this.cache.size>=256&&!this.cache.has(path))this.cache.delete(this.cache.keys().next().value);
   this.cache.set(path,{data:j.data,at:this.clock()});return j.data;
  }catch(e){if(cached&&now-cached.at<5*60000){return isLive?{...cached.data,stale:true}:cached.data;}throw e;}
 }
 async dateMatches(date){
  if(!validDate(date))throw failure('Invalid date',400);
  const j=await this.get('/date/'+date+'?status=all',60000);
  return Array.isArray(j.matches)?j.matches:[];
 }
 async liveOverlays(matches,date){
  const now=this.clock(),today=new Date(now).toISOString().slice(0,10);
  if(!this.token||date!==today)return {snapshots:[],partial:false};
  const candidates=matches.filter(m=>{
    const elapsed=now-Date.parse(m.utcDate);
    return !FINAL.has(m.status)&&(LIVE.has(m.status)||(elapsed>=0&&elapsed<=3*3600000));
  });
  if(!candidates.length)return {snapshots:[],partial:false};
  let rows;try{rows=await this.dateMatches(date);}catch{return {snapshots:[],partial:true};}
  // Bound requests to six exact fixtures per user-visible refresh. No background polling.
  const eligible=candidates.map(m=>({m,p:resolvePitchMatch(m,rows)})).filter(x=>x.p);
  const selected=eligible.slice(0,6),snapshots=[];
  let partial=eligible.length<candidates.length||eligible.length>selected.length;
  await Promise.all(selected.map(async({m,p})=>{
    try{const data=await this.get('/matches/'+p.id+'/live',15000);const score=verifiedLiveScore(m,data,this.clock());if(score)snapshots.push(score);else partial=true;}
    catch{partial=true;}
  }));
  return {snapshots:snapshots.sort((a,b)=>a.matchId-b.matchId),partial};
 }
 async details(match,date){
  const now=this.clock(),pitch=resolvePitchMatch(match,await this.dateMatches(date));
  if(!pitch)return {available:false,reason:'No uniquely verified PitchAPI fixture'};
  const base='/matches/'+pitch.id;
  const elapsed=now-Date.parse(match.utcDate);
  const active=LIVE.has(match.status)||(elapsed>=0&&elapsed<=3*3600000&&!FINAL.has(match.status));
  const completed=FINAL.has(match.status)||pitch.status==='finished';
  let parts={},partial=false;
  const jobs=[['lineups',this.get(base+'/lineups',completed?3600000:60000)]];
  if(active)jobs.push(['live',this.get(base+'/live',15000)]);
  else if(completed)jobs.push(['stats',this.get(base+'/stats',3600000)],['players',this.get(base+'/players',3600000)],['events',this.get(base+'/events',3600000)]);
  await Promise.all(jobs.map(async([key,p])=>{try{parts[key]=await p;}catch{partial=true;}}));
  if(!Object.keys(parts).length)throw failure('Match details temporarily unavailable',503);
  const result=normalizeDetails(match,pitch,{...parts,partial},this.clock());
  // Only request exact season metadata when an approved official player manifest exists,
  // and only use a confirmed lineup on today's fixture. Never match image by player name.
  if(this.officialMedia?.hasPlayerAssets('pitchapi','football')&&date===new Date(this.clock()).toISOString().slice(0,10)){
    try{
      const summary=await this.get(base,3600000);
      if(summary?.id===pitch.id&&summary.home_team?.id===pitch.home_team?.id&&summary.away_team?.id===pitch.away_team?.id&&typeof summary.season==='string'){
        for(const side of ['home','away']){
          const lineup=result.lineups?.[side],teamID=pitch[side+'_team']?.id;
          if(!lineup?.confirmed||!teamID)continue;
          for(const player of [...lineup.starters,...lineup.substitutes]){
            const asset=this.officialMedia.resolve({provider:'pitchapi',sport:'football',kind:'player',entityId:player.id,teamId:teamID,season:summary.season,date});
            if(asset)player.officialMedia=asset;
          }
        }
      }
    }catch{/* Keep portrait fallback; match detail remains available. */}
  }
  return result;
 }
}
