import { validDate } from './football.mjs';

export const SPORTS = Object.freeze({
  basketball:{league:'NBA', path:'v1/games'},
  americanFootball:{league:'NFL', path:'nfl/v1/games'},
  baseball:{league:'MLB', path:'mlb/v1/games'}
});
const states=new Set(['scheduled','in_progress','final','postponed','canceled','delayed','suspended','abandoned','unknown']);
const failure=(message,status=503)=>Object.assign(new Error(message),{status});
const validID=id=>Number.isSafeInteger(id)&&id>0;
const text=(v,fallback='')=>typeof v==='string'&&v.trim()?v.trim().slice(0,100):fallback;
const score=v=>Number.isSafeInteger(v)&&v>=0&&v<=1000?v:null;
const dateISO=v=> typeof v==='string'&&v.includes('T')&&Number.isFinite(Date.parse(v))?new Date(v).toISOString():null;
function team(kind,t,name){
  if (!validID(t?.id)) return null;
  return {id:kind+':'+t.id,name:text(t.full_name||t.display_name||name||t.name,'Unknown team'),code:text(t.abbreviation)};
}
export function normalizeSportGame(kind,g,date){
  if(!SPORTS[kind]||!validID(g?.id))return null;
  const home=team(kind,g.home_team,g.home_team_name);
  const away=team(kind,g.visitor_team??g.away_team,g.away_team_name);
  const start=dateISO(g.datetime??g.date);
  if(!home||!away||!start)return null;
  const status=states.has(g.status_state)?g.status_state:'unknown';
  // Scheduled upstream score fields often contain zero placeholders; never show those as a result.
  const played=['in_progress','final','suspended'].includes(status);
  const h=kind==='baseball'?g.home_team_data?.runs:g.home_team_score;
  const a=kind==='baseball'?g.away_team_data?.runs:g.visitor_team_score;
  let detail=null;
  if(status==='in_progress'){
    if(kind==='basketball' && Number.isInteger(g.period)&&g.period>0){
      detail=(g.period<=4?'Q'+g.period:'OT '+(g.period-4))+(text(g.time)?' · '+text(g.time):'');
    }else if(kind==='baseball'&&Number.isInteger(g.period)&&g.period>0) detail='Inning '+g.period;
    else if(kind==='americanFootball') detail=text(g.status)||null;
  }
  return {id:kind+':'+g.id,sport:kind,league:SPORTS[kind].league,startsAt:start,scheduleDate:date,status,detail,
    home,away,homeScore:played?score(h):null,awayScore:played?score(a):null,venue:text(g.venue)||null};
}
export class MultiSportsProvider{
 constructor({token,enabled=[],fetcher=fetch,clock=Date.now}={}){
  this.token=token;this.enabled=new Set(enabled.filter(x=>Object.hasOwn(SPORTS,x)));
  this.fetcher=fetcher;this.clock=clock;this.cache=new Map();this.pending=new Map();this.started=[];this.blockedUntil=0;
 }
 capabilities(){return {sports:Object.keys(SPORTS).filter(x=>this.token&&this.enabled.has(x)),
    mode:'bestEffort',refreshSeconds:30,provider:'BALLDONTLIE'};}
 async games(kind,date){
  if(!Object.hasOwn(SPORTS,kind)||!validDate(date))throw failure('Invalid sport or date',400);
  if(!this.token||!this.enabled.has(kind))throw failure('Sport not configured',503);
  const now=this.clock(),today=new Date(now).toISOString().slice(0,10);
  if(Math.abs(Date.parse(date+'T00:00:00Z')-Date.parse(today+'T00:00:00Z'))>366*86400000)throw failure('Date outside supported range',400);
  const key=kind+':'+date,cached=this.cache.get(key);
  const ttl=date===today?30000:300000;
  if(cached&&now-cached.at<ttl)return this.envelope(cached,false);
  if(this.pending.has(key))return this.pending.get(key);
  const promise=this.refresh(kind,date,key,cached);
  this.pending.set(key,promise);
  try{return await promise;}finally{this.pending.delete(key);}
 }
 envelope(record,stale){return {games:record.games,updatedAt:new Date(record.at).toISOString(),dataMode:'bestEffort',stale,refreshSeconds:30,provider:'BALLDONTLIE'};}
 async refresh(kind,date,key,cached){
  try{
   const now=this.clock();
   this.started=this.started.filter(t=>now-t<60000);
   if(this.started.length>=4||now<this.blockedUntil)throw failure('Refresh limited',429);
   this.started.push(now);
   const url=new URL('https://api.balldontlie.io/'+SPORTS[kind].path);
   url.searchParams.append('dates[]',date);url.searchParams.set('per_page','100');
   const r=await this.fetcher(url,{headers:{Authorization:this.token},signal:AbortSignal.timeout(12000)});
   const remaining=r.headers.get('x-ratelimit-remaining'),reset=r.headers.get('x-ratelimit-reset'),retry=r.headers.get('retry-after');
   if(r.status===429||(remaining!==null&&Number(remaining)<=0)){
      const resetMs=reset!==null?Number(reset)*1000:now+60000;
      const retryMs=retry!==null&&Number.isFinite(Number(retry))?now+Number(retry)*1000:0;
      this.blockedUntil=Math.max(this.blockedUntil,now+1000,Number.isFinite(resetMs)?resetMs:now+60000,retryMs);
   }
   if(!r.ok)throw failure('Sports data temporarily unavailable',r.status===429?429:502);
   const j=await r.json();
   if(!Array.isArray(j.data)||j.meta?.next_cursor!=null)throw failure('Unsupported or incomplete provider page',502);
   const games=j.data.map(g=>normalizeSportGame(kind,g,date)).filter(Boolean);
   if(games.length!==j.data.length)throw failure('Incomplete provider data',502);
   const record={games,at:this.clock()};
   if(this.cache.size>=64&&!this.cache.has(key))this.cache.delete(this.cache.keys().next().value);
   this.cache.set(key,record);
   return this.envelope(record,false);
  }catch(e){
   if(cached&&this.clock()-cached.at<15*60*1000)return this.envelope(cached,true);
   throw e;
  }
 }
}
