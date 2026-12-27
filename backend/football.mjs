export const COMPETITIONS = ['PL','PD','SA','BL1','FL1','CL','ELC','DED','PPL','BSA','WC','EC','CLI'];
export const LIVE = new Set(['IN_PLAY','PAUSED','EXTRA_TIME','PENALTY_SHOOTOUT']);
export const FINAL = new Set(['FINISHED','AWARDED']);
export const validDate = v => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v) && Number.isFinite(Date.parse(v+'T00:00:00Z')) && new Date(v+'T00:00:00Z').toISOString().slice(0,10)===v;
export function nextDay(date){const d=new Date(date+'T00:00:00Z'); d.setUTCDate(d.getUTCDate()+1); return d.toISOString().slice(0,10);}
const team = t => ({id:t?.id ?? 0,name:t?.shortName ?? t?.name ?? 'TBD',code:t?.tla ?? '',fullName:t?.name??t?.shortName??'TBD'});
export function normalizeMatch(m){
  return {id:m.id,utcDate:m.utcDate,status:m.status,competition:{code:m.competition?.code??'',name:m.competition?.name??'Competition'},home:team(m.homeTeam),away:team(m.awayTeam),homeScore:m.score?.fullTime?.home??null,awayScore:m.score?.fullTime?.away??null};
}
export function normalizeStandings(data){
 let group=data.standings?.find(s=>s.type==='TOTAL' && !s.group)??data.standings?.find(s=>s.type==='TOTAL');
 return (group?.table??[]).map(t=>({position:t.position,team:team(t.team),played:t.playedGames,won:t.won,draw:t.draw,lost:t.lost,goalDifference:t.goalDifference,points:t.points}));
}
export function transitions(prev,now){
 if(!prev)return [];
 let result=[];
 if(['SCHEDULED','TIMED'].includes(prev.status)&&now.status==='IN_PLAY') result.push({kind:'kickoff',key:'kickoff',title:'Kickoff',body:now.home.name+' vs '+now.away.name+' is underway.'});
 if(LIVE.has(prev.status)&&LIVE.has(now.status)&&[now.homeScore,now.awayScore,prev.homeScore,prev.awayScore].every(v=>Number.isSafeInteger(v)&&v>=0)&&now.homeScore>=prev.homeScore&&now.awayScore>=prev.awayScore&&(now.homeScore>prev.homeScore||now.awayScore>prev.awayScore)) result.push({kind:'score',key:'score:'+now.homeScore+':'+now.awayScore,title:'Score update',body:now.home.name+' '+now.homeScore+' – '+now.awayScore+' '+now.away.name});
 if(LIVE.has(prev.status)&&now.status==='FINISHED'&&[now.homeScore,now.awayScore].every(v=>Number.isSafeInteger(v)&&v>=0))result.push({kind:'final',key:'final',title:'Full time',body:now.home.name+' '+(now.homeScore??'–')+' – '+(now.awayScore??'–')+' '+now.away.name});
 return result;
}
export class Provider {
 constructor({token,mode='delayed',fetcher=fetch,clock=Date.now,ttlMs=60000}={}){
  this.token=token;this.mode=mode==='live'?'live':'delayed';this.fetcher=fetcher;this.clock=clock;this.ttlMs=Math.max(30000,ttlMs);this.cache=new Map();this.started=[];this.pending=new Map();this.blockedUntil=0;
 }
 async get(path,ttl=this.ttlMs){
  if(!this.token)throw Object.assign(Error('Data provider not configured'),{status:503});
  let now=this.clock(),cached=this.cache.get(path);
  if(cached&&now-cached.at<ttl)return {...cached,stale:false};
  if(this.pending.has(path))return this.pending.get(path);
  const task=this.request(path,cached,now);this.pending.set(path,task);
  try{return await task;}finally{this.pending.delete(path);}
 }
 async request(path,cached,now){
  try{
   this.started=this.started.filter(t=>now-t<60000);
   if(now<this.blockedUntil||this.started.length>=8)throw Object.assign(Error('Data refresh temporarily limited'),{status:429});
   this.started.push(now);
   const r=await this.fetcher('https://api.football-data.org/v4/'+path,{headers:{'X-Auth-Token':this.token},signal:AbortSignal.timeout(10000)});
   // Honor the actual per-minute quota and reset advertised by the provider.
   const remaining=r.headers.get('x-requests-available-minute');
   const reset=r.headers.get('x-requestcounter-reset');
   const retry=r.headers.get('retry-after');
   const seconds=Number(retry??reset??60);
   if(r.status===429||(remaining!==null&&Number(remaining)<=0)){
    this.blockedUntil=Math.max(this.blockedUntil,this.clock()+Math.max(1,Number.isFinite(seconds)?seconds:60)*1000);
   }
   if(!r.ok)throw Object.assign(Error('Data provider temporarily unavailable'),{status:r.status===429?429:502});
   const data=await r.json();const record={data,at:this.clock()};if(this.cache.size>=64&&!this.cache.has(path))this.cache.delete(this.cache.keys().next().value);this.cache.set(path,record);return {...record,stale:false};
  }catch(e){if(cached&&now-cached.at<15*60*1000)return {...cached,stale:true};throw e;}
 }
 async matches(date){
  if(!validDate(date))throw Object.assign(Error('Invalid date'),{status:400});
  const delta=Math.abs(Date.parse(date+'T00:00:00Z')-Date.parse(new Date(this.clock()).toISOString().slice(0,10)+'T00:00:00Z'));
  if(delta>14*86400000)throw Object.assign(Error('Date outside supported range'),{status:400});
  const p=await this.get('matches?dateFrom='+date+'&dateTo='+nextDay(date));
  return {matches:(p.data.matches??[]).map(normalizeMatch),updatedAt:new Date(p.at).toISOString(),dataMode:this.mode,stale:p.stale};
 }
 async teamProfile(id){
  if(!Number.isSafeInteger(id)||id<=0)throw Object.assign(Error('Invalid team'),{status:400});
  const p=await this.get('teams/'+id,6*3600000),t=p.data;
  if(t.id!==id||typeof t.name!=='string')throw Object.assign(Error('Unexpected team record'),{status:502});
  const clean=v=>typeof v==='string'&&v.trim()?v.trim().slice(0,120):null;
  return {team:team(t),name:clean(t.name),region:clean(t.area?.name),venue:clean(t.venue),
    founded:Number.isSafeInteger(t.founded)&&t.founded>1800?t.founded:null,
    competitions:(t.runningCompetitions??[]).filter(c=>COMPETITIONS.includes(c.code)).map(c=>({code:c.code,name:clean(c.name)??c.code})),
    squad:(t.squad??[]).filter(p=>Number.isSafeInteger(p.id)&&clean(p.name)).slice(0,80).map(p=>({id:p.id,name:clean(p.name),position:clean(p.position),nationality:clean(p.nationality)})),
    updatedAt:new Date(p.at).toISOString(),stale:p.stale,provider:'Football-Data.org'};
 }
 async standings(code){
  if(!COMPETITIONS.includes(code))throw Object.assign(Error('Unsupported competition'),{status:400});
  const p=await this.get('competitions/'+code+'/standings',5*60*1000);
  return {standings:normalizeStandings(p.data),updatedAt:new Date(p.at).toISOString(),dataMode:this.mode,stale:p.stale};
 }
}
