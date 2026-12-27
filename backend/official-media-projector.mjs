// Adds only license-approved assets to actual provider records; otherwise preserves
// the prior payload exactly. Client caches recheck rights expiry before rendering.
export function officialProjector(registry){
 const add=(item,provider,sport,kind,entityId,date)=>{
   const asset=registry.resolve({provider,sport,kind,entityId,date});
   return asset?{...item,officialMedia:asset}:item;
 };
 const club=(t,date)=>add(t,'football-data','football','team',t.id,date);
 const competition=(c,date)=>add(c,'football-data','football','competition',c.code,date);
 const participant=(t,sport,date)=>add(t,'balldontlie',sport,'team',String(t.id).replace(new RegExp('^'+sport+':'),''),date);
 const league=(sport)=>registry.resolve({provider:'balldontlie',sport,kind:'competition',entityId:({basketball:'NBA',americanFootball:'NFL',baseball:'MLB'})[sport]});
 return {
  matches(envelope){return {...envelope,matches:envelope.matches.map(m=>({...m,home:club(m.home,m.utcDate.slice(0,10)),away:club(m.away,m.utcDate.slice(0,10)),competition:competition(m.competition,m.utcDate.slice(0,10))}))};},
  standings(envelope,code){const media=registry.resolve({provider:'football-data',sport:'football',kind:'competition',entityId:code});return {...envelope,standings:envelope.standings.map(r=>({...r,team:club(r.team)})),...(media?{competitionMedia:media}:{})};},
  team(envelope,seasonContext=null){
   const squad=envelope.squad.map(p=>{
     const officialMedia=!envelope.stale&&seasonContext?registry.resolve({provider:'football-data',sport:'football',kind:'player',entityId:p.id,teamId:envelope.team.id,season:seasonContext}):null;
     return officialMedia?{...p,officialMedia}:p;
   });
   return {...envelope,squad,team:club(envelope.team),competitions:envelope.competitions.map(c=>competition(c))};
  },
  games(envelope,sport){const media=league(sport);return {...envelope,games:envelope.games.map(g=>({...g,home:participant(g.home,sport,g.scheduleDate),away:participant(g.away,sport,g.scheduleDate),...(media?{competitionMedia:media}:{})}))};},
  directory(envelope,sport){const media=league(sport);return {...envelope,teams:envelope.teams.map(t=>participant(t,sport)),...(media?{competitionMedia:media}:{})};}
 };
}
