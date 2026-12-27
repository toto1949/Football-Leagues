import {test} from 'node:test';
import assert from 'node:assert/strict';
import {normalizeSportGame,MultiSportsProvider} from '../multi-sports.mjs';
const date='2026-12-27', base={id:12,datetime:date+'T18:00:00Z',date:date+'T18:00:00Z',home_team:{id:1,full_name:'Example Home',abbreviation:'EH'},visitor_team:{id:2,full_name:'Example Visitor',abbreviation:'EV'},home_team_score:0,visitor_team_score:0,status_state:'scheduled'};
test('scheduled scores are null, namespaced IDs and zero in progress retained',()=>{
 let g=normalizeSportGame('basketball',base,date);
 assert.equal(g.id,'basketball:12');assert.equal(g.home.id,'basketball:1');assert.equal(g.homeScore,null);
 let n=normalizeSportGame('americanFootball',{...base,status_state:'in_progress',status:'1st Qtr'},date);
 assert.equal(n.homeScore,0);assert.equal(n.status,'in_progress');assert.notEqual(n.id,g.id);
 assert.equal(normalizeSportGame('basketball',{...base,status_state:'unexpected'},date).status,'unknown');
});
test('MLB uses innings and runs, not football or basketball score fields',()=>{
 const g=normalizeSportGame('baseball',{...base,visitor_team:undefined,away_team:{id:2,display_name:'Example Away'},status_state:'final',home_team_data:{runs:3},away_team_data:{runs:4}},date);
 assert.equal(g.homeScore,3);assert.equal(g.awayScore,4);assert.equal(g.status,'final');
});
test('capabilities require configured key and explicit enabled sports',()=>{
 assert.deepEqual(new MultiSportsProvider({enabled:['basketball']}).capabilities().sports,[]);
 assert.deepEqual(new MultiSportsProvider({token:'test',enabled:['basketball','tennis']}).capabilities().sports,['basketball']);
});
test('coalesces refresh, throttles and returns stale prior scores instead of fake live data',async()=>{
 let clock=Date.parse(date+'T18:00:00Z'),calls=0,fail=false;
 let p=new MultiSportsProvider({token:'test',enabled:['basketball'],clock:()=>clock,fetcher:async(url,opts)=>{
  calls++;assert.equal(url.pathname,'/v1/games');assert.equal(url.searchParams.get('dates[]'),date);assert.equal(opts.headers.Authorization,'test');
  if(fail)return new Response('{}',{status:429,headers:{'retry-after':'60'}});
  return new Response(JSON.stringify({data:[base],meta:{next_cursor:null}}));
 }});
 const first=await Promise.all([p.games('basketball',date),p.games('basketball',date)]);
 assert.equal(first[0].games.length,1);assert.equal(calls,1);
 clock+=31000;fail=true;
 assert.equal((await p.games('basketball',date)).stale,true);
 await p.games('basketball',date);assert.equal(calls,2);
 await assert.rejects(p.games('tennis',date),{status:400});
});
test('incomplete pages and malformed records never masquerade as empty scores',async()=>{
 const p=new MultiSportsProvider({token:'test',enabled:['basketball'],clock:()=>Date.parse(date+'T18:00:00Z'),fetcher:async()=>new Response(JSON.stringify({data:[base],meta:{next_cursor:2}}))});
 await assert.rejects(p.games('basketball',date),{status:502});
});
test('team directories remain sport-scoped, cached, and share the games quota',async()=>{
 let requests=0;const provider=new MultiSportsProvider({token:'test',enabled:['basketball','baseball'],clock:()=>Date.parse(date+'T18:00:00Z'),fetcher:async(url)=>{
  requests++;
  if(url.pathname.endsWith('/teams'))return new Response(JSON.stringify({data:[{id:7,full_name:'Example Team',city:'City',conference:'East',division:'Central',abbreviation:'EX'}]}));
  return new Response(JSON.stringify({data:[base]}));
 }});
 const [a,b]=await Promise.all([provider.teams('basketball'),provider.teams('basketball')]);
 assert.equal(requests,1);assert.equal(a.teams[0].id,'basketball:7');assert.deepEqual(a,b);assert.equal(a.standingsAvailable,false);
 const c=await provider.teams('baseball');assert.equal(c.teams[0].id,'baseball:7');assert.equal(c.teams[0].conference,'East');
 await provider.games('basketball',date);assert.equal(requests,3);
 await assert.rejects(provider.teams('tennis'),{status:400});
});
