// Editorial profile enrichment. Wikimedia data is CC0; every photograph is
// independently checked against Commons metadata. Do not use provider crest URLs.
// No name-only player matches, unknown rights, logos or made-up trophies.
export const COMPETITION_ENTITIES=Object.freeze({
  PL:'Q9448',PD:'Q324867',SA:'Q15804',BL1:'Q82595',FL1:'Q13394',DED:'Q167541',
  PPL:'Q182994',ELC:'Q19510',BSA:'Q206813',CL:'Q18756',WC:'Q19317',EC:'Q260858',CLI:'Q184795',
  basketball:'Q155223',americanFootball:'Q1215884',baseball:'Q1163715'
});
const SPORT=Object.freeze({football:'Q2736',basketball:'Q5372',americanFootball:'Q41323',baseball:'Q5369'});
const TEAM_CLASSES=Object.freeze({
 football:new Set(['Q476028','Q103229495','Q6979593']),
 basketball:new Set(['Q13393265']),americanFootball:new Set(['Q17156793']),baseball:new Set(['Q13027888'])
});
const USER_AGENT='FootballLeaguesPreview/1.0 (https://github.com/toto1949/Football-Leagues)';
const qid=x=>typeof x==='string'&&/^Q[1-9][0-9]{0,12}$/.test(x);
const clean=(v,n=160)=>typeof v==='string'?v.trim().slice(0,n):'';
const norm=v=>clean(v).normalize('NFKD').replace(/\p{M}/gu,'').toLowerCase().replace(/[^\p{L}\p{N} ]/gu,' ').replace(/\s+/g,' ').trim();
const teamAliases=Object.freeze({'man united':'manchester united','man utd':'manchester united','man city':'manchester city','psg':'paris saint germain','paris sg':'paris saint germain','bayern munich':'bayern munchen','inter milan':'internazionale','ac milan':'milan','sporting cp':'sporting','nottingham':'nottingham forest'});
export function normalizedTeam(s,sport){
 let value=norm(s);
 if(sport==='football')value=value.replace(/\b(?:a f c|f c|c f|s c|afc|fc|cf|sc|sfc|ssc|bfc)\b/g,' ').replace(/\s+/g,' ').trim();
 return teamAliases[value]??value;
}
const fail=(message,status=503)=>Object.assign(Error(message),{status});
const claims=(entity,prop)=>(entity?.claims?.[prop]??[]).filter(x=>x.rank!=='deprecated'&&x.mainsnak?.snaktype==='value');
const values=(entity,prop)=>claims(entity,prop).map(x=>x.mainsnak?.datavalue?.value).filter(x=>x!=null);
const ids=(entity,prop)=>new Set(values(entity,prop).map(x=>x?.id).filter(qid));
const labels=entity=>[entity?.labels?.en?.value,...(entity?.aliases?.en??[]).map(a=>a.value)].filter(Boolean);
const wiki=id=>'https://www.wikidata.org/wiki/'+id;
const asYear=value=>typeof value==='string'?(value.match(/(?:19|20)\d{2}/g)??[]).at(-1):null;
const yearFromTime=value=>typeof value==='string'?value.match(/^\+([12]\d{3})-/)?.[1]??null:null;
export function resolveTeam(entities,name,sport){
 const n=normalizedTeam(name,sport),classes=TEAM_CLASSES[sport];if(!n||!classes)return null;
 const candidates=entities.filter(e=>qid(e.id)&&ids(e,'P641').has(SPORT[sport])&&[...ids(e,'P31')].some(x=>classes.has(x))&&
  (sport==='football'||ids(e,'P118').has(COMPETITION_ENTITIES[sport]))&&labels(e).some(l=>normalizedTeam(l,sport)===n));
 return candidates.length===1?candidates[0]:null;
}
export function resolvePlayer(entities,name,teamID,sport){
 if(!qid(teamID)||sport!=='football')return null;
 const n=norm(name);
 const matches=entities.filter(e=>qid(e.id)&&ids(e,'P31').has('Q5')&&(ids(e,'P641').has(SPORT.football)||ids(e,'P106').has('Q937857'))&&
    ids(e,'P54').has(teamID)&&labels(e).some(l=>norm(l)===n));
 return matches.length===1?matches[0]:null;
}
function plain(value){
 return clean(value,600).replace(/<[^>]*>/g,' ').replace(/&amp;/g,'&').replace(/&quot;/g,'"').replace(/&#39;|&apos;/g,"'").replace(/&nbsp;/g,' ').replace(/\s+/g,' ').trim().slice(0,240);
}
function safeURL(value,hosts){
 try{const u=new URL(value);if(u.protocol!=='https:'||!hosts.includes(u.hostname)||u.username||u.password)return null;return u;}catch{return null;}
}
export function licensedPhoto(page){
 const info=page?.imageinfo?.[0],m=info?.extmetadata??{},read=k=>clean(m[k]?.value,1200);
 const title=clean(page?.title,240).replace(/^File:/i,'');
 if(!title||!['image/jpeg','image/png','image/webp'].includes(info?.mime)||/\b(logo|crest|badge|emblem|wordmark|coat of arms)\b|\.svg$/i.test(title))return null;
 // Skip images flagged with rights restrictions, unknown copyright or explicit trademark tags.
 if(read('Restrictions')||/non.?free|non.?commercial|fair use|trademark/i.test(read('UsageTerms')))return null;
 const license=read('LicenseShortName'),licenseURL=read('LicenseUrl').replace(/^http:\/\/creativecommons\.org\//,'https://creativecommons.org/'),author=plain(read('Artist'));
 const commons=safeURL(info.descriptionurl,['commons.wikimedia.org']);
 const thumbnail=safeURL(info.thumburl,['upload.wikimedia.org','thumb.wikimedia.org']);
 if(!commons||!commons.pathname.startsWith('/wiki/File:')||!thumbnail||!thumbnail.pathname.startsWith('/wikipedia/commons/'))return null;
 const isCC=/^CC BY(?:-SA)? (?:2\.0|2\.5|3\.0|4\.0)$/.test(license);
 const isPD=license==='Public domain'&&/^false$/i.test(read('Copyrighted'));
 const isCC0=/^CC0(?: 1\.0)?$/.test(license);
 if(!isCC&&!isPD&&!isCC0)return null;
 const licenseLink=isCC||isCC0?safeURL(licenseURL,['creativecommons.org']):null;
 if((isCC||isCC0)&&!licenseLink)return null;
 if(isCC&&!author)return null;
 // Keep the source file link, not third-party tracking arguments.
 thumbnail.search='';thumbnail.hash='';
 return {url:thumbnail.toString(),title,author:author||'Public-domain contributor',license,
   licenseUrl:licenseLink?.toString()??null,sourceUrl:commons.toString()};
}
const preferredImages=Object.freeze({
 Q99760796:['Cole Palmer 20042025 (1) (cropped).jpg'],
 Q670376:['Chase Field - 2011-07-11 - Interior North Lower.jpg'],
 Q159893:['State Farm Arena - Bulls VS Hawks NBA Game.jpg'],
 Q1215884:['TitansVsJaguars2025.jpg','NFL Kickoff Game 2013.jpg']
});
const official=Object.freeze({
 Q99760796:[
  ['PFA Young Player of the Year','2024','https://www.thepfa.com/news/2024/8/20/pfa-awards-young-player-of-the-year-cole-palmer'],
  ['Premier League Young Player of the Season','2023–24','https://www.premierleague.com/en/news/4010760'],
  ['FIFA Club World Cup Golden Ball','2025','https://www.fifa.com/en/tournaments/mens/club-world-cup/usa-2025/articles/palmer-sanchez-doue-garcia-award-winners']
 ],
 Q96105248:[
  ['FIFA World Cup Young Player Award','2022','https://www.fifa.com/en/tournaments/mens/worldcup/qatar2022/awards?id=186068'],
  ['FIFA World Cup winner with Argentina','2022','https://www.fifa.com/en/tournaments/mens/worldcup/qatar2022/articles/enzo-fernandez-the-rapid-rise-of-argentinas-award-winning-youngster']
 ],
 Q19580:[['FA Cup','1986–87','https://www.ccfc.co.uk/news/2025/may/16/on-this-day--coventry-city-win-the-1987-fa-cup-final-/']],
 Q9616:[
  ['UEFA Champions League','2011–12','https://www.chelseafc.com/en/2012-champions-league'],
  ['UEFA Champions League','2020–21','https://www.chelseafc.com/en/news/article/weve-won-it-all-again-chelseas-european-trophy-cabinet'],
  ['UEFA Conference League','2024–25','https://www.chelseafc.com/en/news/article/weve-won-it-all-again-chelseas-european-trophy-cabinet'],
  ['FIFA Club World Cup','2025','https://inside.fifa.com/official-documents/annual-report/2025/fifa-club-world-cup-2025/summary']
 ],
 Q159893:[['NBA championship (St. Louis Hawks franchise)','1958','https://www.nba.com/news/regular-season-kia-nba-most-valuable-player-award-winners-atlanta-hawks']],
 Q670376:[['World Series championship','2001','https://www.mlb.com/dbacks/video/d-backs-become-world-champions']]
});
function verifiedOfficial(id,kind){return (official[id]??[]).map(([title,period,sourceUrl],index)=>({id:'official:'+id+':'+index,title,period,sourceUrl,source:'Official record',kind:kind==='player'?'award':'title'}));}
export function mergeHonours(items){
 const seen=new Set();
 const keyFor=x=>{
  const title=norm(x.title).replace(/^uefa /,'').replace(/^fifa /,'').replace(/ championship$/,'').trim();
  // Preserve the year at the start of a season, not a guessed count.
  const y=x.period?.match(/(?:19|20)\d{2}/)?.[0]??'';
  return title+':'+y;
 };
 return items.filter(x=>x&&x.title&&x.sourceUrl&&!seen.has(keyFor(x))&&seen.add(keyFor(x)))
  .sort((a,b)=>(asYear(b.period)??'0000').localeCompare(asYear(a.period)??'0000')||a.title.localeCompare(b.title)).slice(0,50);
}
export class ProfileEnrichmentProvider{
 constructor({fetcher=fetch,clock=Date.now}={}){this.fetcher=fetcher;this.clock=clock;this.results=new Map();this.pending=new Map();this.requests=new Map();this.requestPending=new Map();this.started=[];this.blockedUntil=0;}
 async json(host,params,ttl=24*3600000){
  const url=new URL(host);for(const [k,v] of Object.entries(params))url.searchParams.set(k,v);
  const key=url.toString(),now=this.clock(),cached=this.requests.get(key);
  if(cached&&now-cached.at<ttl)return cached.data;
  if(this.requestPending.has(key))return this.requestPending.get(key);
  const task=(async()=>{
    this.started=this.started.filter(t=>now-t<60000);
    if(now<this.blockedUntil||this.started.length>=24)throw fail('Enrichment temporarily limited',429);
    this.started.push(now);
    const response=await this.fetcher(url,{headers:{'User-Agent':USER_AGENT,Accept:'application/json'},signal:AbortSignal.timeout(15000)});
    if(response.status===429||response.status===503){const delay=Number(response.headers.get('retry-after')??60);this.blockedUntil=Math.max(this.blockedUntil,now+Math.max(1,Math.min(Number.isFinite(delay)?delay:60,300))*1000);}
    if(!response.ok)throw fail('Enrichment source unavailable',response.status===429?429:502);
    const data=await response.json();if(data.error)throw fail('Enrichment source unavailable',502);
    if(this.requests.size>=512)this.requests.delete(this.requests.keys().next().value);
    this.requests.set(key,{at:this.clock(),data});return data;
  })();
  this.requestPending.set(key,task);try{return await task;}finally{this.requestPending.delete(key);}
 }
 async entities(qids,props='labels|aliases|claims'){
  const ids=[...new Set(qids.filter(qid))].slice(0,45);if(!ids.length)return [];
  const j=await this.json('https://www.wikidata.org/w/api.php',{action:'wbgetentities',ids:ids.join('|'),props,languages:'en',format:'json',maxlag:'5'});
  return Object.values(j.entities??{}).filter(e=>qid(e.id)&&!Object.hasOwn(e,'missing'));
 }
 async search(name){
  const j=await this.json('https://www.wikidata.org/w/api.php',{action:'wbsearchentities',search:name,language:'en',format:'json',limit:'8',maxlag:'5'});
  return this.entities((j.search??[]).map(x=>x.id));
 }
 async team(name,sport){let hits=await this.search(name);let match=resolveTeam(hits,name,sport);
  const canonical=normalizedTeam(name,sport);
  if(!match&&canonical!==norm(name)){hits=await this.search(canonical);match=resolveTeam(hits,name,sport);}
  return match;
 }
 async imageFor(entity,kind){
  let candidates=[...(preferredImages[entity.id]??[]),...values(entity,'P18').filter(x=>typeof x==='string')].slice(0,5);
  if(kind==='team'&&!candidates.length){
    const current=claims(entity,'P115').filter(x=>!(x.qualifiers?.P582?.length)).map(x=>x.mainsnak.datavalue?.value?.id).filter(qid);
    if(new Set(current).size===1){const venue=(await this.entities(current))[0];candidates=values(venue,'P18').filter(x=>typeof x==='string').slice(0,4);}
  }
  // NFL has no P18; the optional, manually confirmed photograph is editorial
  // and never an official wordmark. Additional candidates can be added after review.
  if(!candidates.length)return null;
  const j=await this.json('https://commons.wikimedia.org/w/api.php',{action:'query',titles:candidates.map(t=>'File:'+t).join('|'),prop:'imageinfo',iiprop:'url|mime|extmetadata',iiurlwidth:'500',format:'json',formatversion:'2',maxlag:'5'});
  const pages=j.query?.pages??[];
  for(const candidate of candidates){
    const p=pages.find(p=>norm(p.title?.replace(/^File:/i,''))===norm(candidate));const image=licensedPhoto(p);if(image)return image;
  }
  return null;
 }
 async awards(entity){
  const records=claims(entity,'P166').slice(0,40);
  const awards=await this.entities(records.map(x=>x.mainsnak.datavalue?.value?.id),'labels');
  const names=new Map(awards.map(e=>[e.id,e.labels?.en?.value]));
  return records.map((s,i)=>{
    const id=s.mainsnak.datavalue?.value?.id,title=names.get(id);if(!qid(id)||!title)return null;
    const period=yearFromTime(s.qualifiers?.P585?.[0]?.datavalue?.value?.time)??null;
    return {id:'award:'+entity.id+':'+i,title,period,sourceUrl:wiki(entity.id)+'#P166',source:'Wikidata',kind:'award'};
  }).filter(Boolean);
 }
 async titles(entity,kind){
  if(!qid(entity.id))return [];
  const q=kind==='team'?
   'SELECT ?edition ?editionLabel ?comp ?compLabel WHERE {?edition wdt:P1346 wd:'+entity.id+'; wdt:P3450 ?comp. SERVICE wikibase:label {bd:serviceParam wikibase:language "en".}} LIMIT 100':
   'SELECT ?edition ?editionLabel ?winner ?winnerLabel WHERE {?edition wdt:P3450 wd:'+entity.id+'; wdt:P1346 ?winner. SERVICE wikibase:label {bd:serviceParam wikibase:language "en".}} LIMIT 100';
  const data=await this.json('https://query.wikidata.org/sparql',{query:q,format:'json'},7*86400000);
  return (data.results?.bindings??[]).map(x=>{
    const id=x.edition?.value?.split('/').at(-1),period=clean(x.editionLabel?.value),title=clean(kind==='team'?x.compLabel?.value:x.winnerLabel?.value);
    if(!qid(id)||!period||!title||qid(title))return null;
    if(kind==='team'&&['Major League Baseball','National Football League','National Basketball Association'].includes(title))return null; // prefer explicitly named championship series over season-level duplicate records.
    return {id:'title:'+id+':'+title,title,period,sourceUrl:wiki(id),source:'Wikidata',kind:kind==='team'?'title':'champion'};
  }).filter(Boolean);
 }
 async enrichment({kind,sport,name='',team='',code=''}){
  if(!Object.hasOwn(SPORT,sport)||!['team','player','competition'].includes(kind)||name.length>120||team.length>120||code.length>25||/[\u0000-\u001f\u007f]/.test(name+team+code))throw fail('Invalid profile lookup',400);
  if(kind==='team'&&!name.trim()||kind==='player'&&(!name.trim()||!team.trim()||sport!=='football'))throw fail('Invalid profile lookup',400);
  const competitionID=kind==='competition'?COMPETITION_ENTITIES[sport==='football'?code:sport]:null;
  if(kind==='competition'&&!qid(competitionID))return {available:false,reason:'Competition enrichment unavailable',image:null,achievements:[],source:'Wikidata'};
  const key=JSON.stringify([kind,sport,norm(name),norm(team),competitionID]),now=this.clock(),cached=this.results.get(key);
  if(cached&&now-cached.at<(cached.data.partial?5*60000:24*3600000))return cached.data;
  if(this.pending.has(key))return this.pending.get(key);
  const job=this.load({kind,sport,name,team,competitionID,key});
  this.pending.set(key,job);try{return await job;}finally{this.pending.delete(key);}
 }
 async load({kind,sport,name,team,competitionID,key}){
  let entity;
  if(kind==='competition')entity=(await this.entities([competitionID]))[0];
  if(kind==='team')entity=await this.team(name,sport);
  if(kind==='player'){
    const club=await this.team(team,sport);
    if(club)entity=resolvePlayer(await this.search(name),name,club.id,sport);
  }
  if(!entity||!qid(entity.id))return {available:false,reason:'No unambiguous verified identity',image:null,achievements:[],source:'Wikidata'};
  let partial=false,image=null,items=verifiedOfficial(entity.id,kind);
  const jobs=[this.imageFor(entity,kind).then(v=>{image=v;})];
  if(kind==='player')jobs.push(this.awards(entity).then(v=>items.push(...v)));
  else if(kind==='team')jobs.push(this.titles(entity,kind).then(v=>items.push(...v)));
  for(const result of await Promise.allSettled(jobs)){if(result.status==='rejected')partial=true;}
  const record={available:true,entityId:entity.id,sourceUrl:wiki(entity.id),source:'Wikidata / Wikimedia Commons',image,achievements:mergeHonours(items),partial,updatedAt:new Date(this.clock()).toISOString()};
  if(this.results.size>=256)this.results.delete(this.results.keys().next().value);
  this.results.set(key,{at:this.clock(),data:record});return record;
 }
}
