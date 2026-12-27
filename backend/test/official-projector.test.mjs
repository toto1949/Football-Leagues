import {test} from 'node:test';
import assert from 'node:assert/strict';
import {OfficialMediaRegistry} from '../official-media.mjs';
import {officialProjector} from '../official-media-projector.mjs';
const clock=()=>Date.parse('2026-12-27T15:00:00Z');
const registry=new OfficialMediaRegistry({clock,manifestJSON:undefined});
test('unconfigured official media preserves existing provider response and never inserts guessed URLs',()=>{
 const m={id:1,utcDate:'2026-12-27T15:30:00Z',home:{id:1,name:'A',code:'A'},away:{id:2,name:'B',code:'B'},competition:{code:'PL',name:'Premier League'}};
 const input={matches:[m],stale:false};
 assert.deepEqual(officialProjector(registry).matches(input),input);
 const profile={team:m.home,competitions:[m.competition],squad:[{id:9,name:'Actual player'}],stale:false};
 assert.deepEqual(officialProjector(registry).team(profile),profile);
});
test('approved current team and current roster season are decorated; wrong season never is',()=>{
 const base={provider:'football-data',sport:'football',title:'Licensed asset',credit:'Authorized provider',validFrom:'2026-08-01',validUntil:'2027-06-01',writtenRightsProofReference:'internal-proof',commercialAppStoreApproved:true,thumbnailAttributionPermitted:true,sourceUrl:'https://licensed.example.com/credit',url:'https://licensed.example.com/photo.jpg'};
 const verified=new OfficialMediaRegistry({clock,manifestJSON:JSON.stringify({version:1,allowedHosts:['licensed.example.com'],entries:[{...base,kind:'team',entityId:'1'},{...base,kind:'player',entityId:'9',teamId:'1',season:'2026/2027'}]})});
 const profile={team:{id:1,name:'A',code:'A'},competitions:[],squad:[{id:9,name:'Player'}],stale:false};
 const p=officialProjector(verified);
 assert.equal(p.team(profile,'2026/2027').squad[0].officialMedia.entityId,'9');
 assert.equal(p.team(profile,'2025/2026').squad[0].officialMedia,undefined);
 assert.equal(p.team({...profile,stale:true},'2026/2027').squad[0].officialMedia,undefined);
 assert.equal(p.team(profile).team.officialMedia.entityId,'1');
 assert.equal(p.team(profile).team.officialMedia.writtenRightsProofReference,undefined);
});
