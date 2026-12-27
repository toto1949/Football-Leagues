import {test} from 'node:test';
import assert from 'node:assert/strict';
import {resolvePitchMatch,normalizeDetails,PitchProvider} from '../pitch.mjs';
const now=Date.parse('2026-12-27T20:10:00Z');
const match={id:560704,utcDate:'2026-12-27T19:00:00Z',status:'IN_PLAY',competition:{code:'PL'},home:{name:'Crystal Palace',fullName:'Crystal Palace FC'},away:{name:'Arsenal',fullName:'Arsenal FC'},homeScore:0,awayScore:0};
const pitch={id:'m_123',league:{id:'l_4WFCIZ'},time_utc:match.utcDate,home_team:{id:'t_home',name:'Crystal Palace'},away_team:{id:'t_away',name:'Arsenal'},status:'not_started'};
test('linking refuses different league, teams, time or ambiguous matches',()=>{
 assert.equal(resolvePitchMatch(match,[pitch]).id,'m_123');
 assert.equal(resolvePitchMatch(match,[{...pitch,league:{id:'l_46aZMC'}}]),null);
 assert.equal(resolvePitchMatch(match,[{...pitch,time_utc:'2026-12-27T20:00:00Z'}]),null);
 assert.equal(resolvePitchMatch(match,[{...pitch,away_team:{name:'Chelsea'}}]),null);
 assert.equal(resolvePitchMatch(match,[pitch,{...pitch,id:'m_456'}]),null);
});
test('fresh live fields replace delayed scores only when explicit snapshot is current',()=>{
 const live={live:true,stale:false,fetched_at:new Date(now-2000).toISOString(),age_seconds:2,status:'started',clock:{display:"55'"},score_home:0,score_away:2};
 let d=normalizeDetails(match,pitch,{live},now);
 assert.equal(d.live,true);assert.equal(d.awayScore,2);assert.equal(d.clock,"55'");
 d=normalizeDetails(match,pitch,{live:{...live,stale:true}},now);
 assert.equal(d.live,false);assert.equal(d.awayScore,0);assert.equal(d.clock,null);
});
test('actual lineup positions, player stats and null values preserved without imagery',()=>{
 const player={player_id:'p_1',name:'Example Player',shirt_number:'9',pitch_x:0.7,pitch_y:0.5};
 const lineup={home:{confirmed:true,formation:'4-3-3',starters:[player],subs:[]},away:{confirmed:true,formation:'4-4-2',starters:[{...player,player_id:'p_2',pitch_x:1.4}],subs:[]}};
 const stats={periods:[{period:'All',groups:[{group_name:'Top stats',items:[{title:'Shots',key:'total_shots',home:'2',away:'0'}]}]}]};
 const d=normalizeDetails(match,pitch,{lineups:lineup,stats},now);
 assert.equal(d.lineups.home.starters[0].x,0.7);assert.equal(d.lineups.away.starters[0].x,null);
 assert.equal(d.stats[0].away,'0');assert.equal(d.lineups.home.confirmed,true);
});
test('configured provider caches lookups and coalesces live snapshots',async()=>{
 let calls=0;
 const fetcher=async url=>{
  calls++;
  let data=url.includes('/date/')?{matches:[pitch]}:url.endsWith('/live')?{live:true,stale:false,fetched_at:new Date(now).toISOString(),age_seconds:0,status:'started',clock:{display:"50'"},score_home:1,score_away:0}:{home:{confirmed:true,starters:[],subs:[]},away:{confirmed:true,starters:[],subs:[]}};
  return new Response(JSON.stringify({data}));
 };
 const p=new PitchProvider({token:'test',clock:()=>now,fetcher});
 const [a,b]=await Promise.all([p.details(match,'2026-12-27'),p.details(match,'2026-12-27')]);
 assert.equal(calls,3);assert.equal(a.available,true);assert.equal(b.homeScore,1);
});

test('score overlay rejects stale or invalid snapshots and only emits actual scores',async()=>{
 const {verifiedLiveScore}=await import('../pitch.mjs');
 const now=Date.parse('2026-12-27T18:00:00Z');
 const match={id:42};
 const live={status:'started',live:true,stale:false,age_seconds:2,fetched_at:new Date(now-2000).toISOString(),score_home:0,score_away:1,clock:{display:"55'"}};
 assert.equal(verifiedLiveScore(match,live,now)?.homeScore,0);
 assert.equal(verifiedLiveScore(match,{...live,stale:true},now),null);
 assert.equal(verifiedLiveScore(match,{...live,score_home:null},now),null);
 assert.equal(verifiedLiveScore(match,{...live,age_seconds:200},now),null);
 assert.equal(verifiedLiveScore(match,{...live,live:false,status:'finished'},now)?.status,'FINISHED');
});
