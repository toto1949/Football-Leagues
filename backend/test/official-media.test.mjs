import {test} from 'node:test';
import assert from 'node:assert/strict';
import {OfficialMediaRegistry} from '../official-media.mjs';

const player = {
  provider:'pitchapi',sport:'football',kind:'player',entityId:'p_abc',teamId:'t_xyz',season:'2026-27',
  url:'https://media.example.org/portraits/p_abc.png',sourceUrl:'https://rights.example.org/asset/p_abc',
  title:'Example player portrait',credit:'Example rights holder',validFrom:'2026-07-01',validUntil:'2027-06-30',
  writtenRightsProofReference:'PRIVATE-EXAMPLE-DO-NOT-USE',commercialAppStoreApproved:true,thumbnailAttributionPermitted:true
};
const team = {...player,provider:'football-data',kind:'team',entityId:'61',url:'https://media.example.org/crests/61.png'};
delete team.teamId;
delete team.season;
const cfg = entries => JSON.stringify({version:1,allowedHosts:['media.example.org','rights.example.org'],entries});
const now = Date.parse('2026-12-27T12:00:00Z');
const registry = (entries,clock=()=>now) => new OfficialMediaRegistry({manifestJSON:cfg(entries),clock});
const playerQuery = {provider:'pitchapi',sport:'football',kind:'player',entityId:'p_abc',teamId:'t_xyz',season:'2026-27'};
const teamQuery = {provider:'football-data',sport:'football',kind:'team',entityId:61};

test('returns approved exact identity; public output contains no internal proof',()=>{
  const r=registry([player,team]), p=r.resolve(playerQuery);
  assert.equal(p.url,player.url);
  assert.equal(p.credit,player.credit);
  assert.equal(p.official,true);
  assert.equal(p.season,'2026-27');
  assert.equal(r.resolve(teamQuery).entityId,'61');
  assert.ok(!JSON.stringify(p).includes('PRIVATE-EXAMPLE'));
  assert.equal(p.writtenRightsProofReference,undefined);
  p.credit='mutated';
  assert.equal(r.resolve(playerQuery).credit,player.credit);
});
test('each player identity component and current team/season must match exactly',()=>{
  const r=registry([player]);
  for(const changes of [
    {provider:'football-data'},{sport:'basketball'},{kind:'team'},{entityId:'p_other'},
    {teamId:'t_new'},{teamId:null},{season:'2027-28'},{season:null},{season:'2026/27'},
    {date:'2026-06-30'},{date:'2027-07-01'},{date:'2026-02-30'}
  ]) assert.equal(r.resolve({...playerQuery,...changes}),null);
});
test('expired or future approvals are unavailable even when requesting a date within them',()=>{
  for(const ms of [Date.parse('2026-06-30T23:59:59Z'),Date.parse('2027-07-01T00:00:00Z')])
    assert.equal(registry([player],()=>ms).resolve({...playerQuery,date:'2026-12-27'}),null);
  assert.ok(registry([player],()=>Date.parse('2027-06-30T23:59:59Z')).resolve(playerQuery));
  assert.equal(registry([player],()=>NaN).resolve(playerQuery),null);
});
test('missing, malformed, default-denied rights or unsafe URLs disable the manifest',()=>{
  for (const raw of [undefined,'','null','{}','not json','{"version":1,"allowedHosts":[],"entries":[]}'])
    assert.equal(new OfficialMediaRegistry({manifestJSON:raw??'',clock:()=>now}).resolve(playerQuery),null);
  for (const changes of [
    {commercialAppStoreApproved:false},{commercialAppStoreApproved:'true'},
    {thumbnailAttributionPermitted:false},{thumbnailAttributionPermitted:undefined},
    {writtenRightsProofReference:''},{credit:' '},{title:''},
    {url:'http://media.example.org/p.png'},{url:'https://media.example.org.attacker.test/p.png'},
    {url:'https://media.example.org@attacker.test/p.png'},{url:'https://media.example.org:8443/p.png'},
    {url:'https://media.example.org/p.svg'},{url:'https://media.example.org/p.png?token=private'},
    {sourceUrl:'https://attacker.test/source'},{sourceUrl:'https://rights.example.org/source#proof'},
    {validFrom:'2026-02-30'},{validUntil:'2026-06-30'}
  ]) assert.equal(registry([{...player,...changes}]).resolve(playerQuery),null);
  assert.equal(registry([player,{...team,commercialAppStoreApproved:false}]).resolve(playerQuery),null);
});
test('same identity overlapping approvals are rejected; non-overlapping editions allowed',()=>{
  assert.equal(registry([player,{...player,url:'https://media.example.org/p-v2.png'}]).resolve(playerQuery),null);
  assert.equal(registry([player,{...player,validFrom:'2027-07-01',validUntil:'2028-06-30'}]).resolve(playerQuery).url,player.url);
  assert.equal(registry([team]).resolve({...teamQuery,season:'2026'}),null);
});
