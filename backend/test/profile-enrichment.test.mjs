import {test} from 'node:test';
import assert from 'node:assert/strict';
import {resolveTeam,resolvePlayer,licensedPhoto,mergeHonours,ProfileEnrichmentProvider} from '../profile-enrichment.mjs';
const item=id=>({rank:'normal',mainsnak:{snaktype:'value',datavalue:{value:{id}}}});
const claim=value=>({rank:'normal',mainsnak:{snaktype:'value',datavalue:{value}}});
const make=(id,name,claims,aliases=[])=>({id,labels:{en:{value:name}},aliases:{en:aliases.map(value=>({value}))},claims});
const club=make('Q9616','Chelsea F.C.',{P31:[item('Q103229495')],P641:[item('Q2736')],P18:[claim('Stamford Bridge.jpg')]});
const player=make('Q99760796','Cole Palmer',{P31:[item('Q5')],P641:[item('Q2736')],P54:[item('Q9616')],P18:[claim('portrait.jpg')]});
test('refuses wrong sport, wrong team, same-name ambiguities and non-player identity',()=>{
 assert.equal(resolveTeam([club],'Chelsea','football')?.id,'Q9616');
 assert.equal(resolveTeam([club],'Chelsea','basketball'),null);
 assert.equal(resolveTeam([club,{...club,id:'Q123456'}],'Chelsea','football'),null);
 assert.equal(resolvePlayer([player],'Cole Palmer','Q9616','football')?.id,'Q99760796');
 assert.equal(resolvePlayer([player],'Cole Palmer','Q19580','football'),null);
 assert.equal(resolvePlayer([player,{...player,id:'Q123456'}],'Cole Palmer','Q9616','football'),null);
});
const meta=(value)=>({value});
const page={title:'File:Stadium photo.jpg',imageinfo:[{
 mime:'image/jpeg',thumburl:'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/ab/photo.jpg/500px-photo.jpg?utm_source=test',
 descriptionurl:'https://commons.wikimedia.org/wiki/File:Stadium_photo.jpg',
 extmetadata:{Artist:meta('<a href="https://commons.wikimedia.org/wiki/User:Photographer">Photographer</a>'),LicenseShortName:meta('CC BY-SA 4.0'),LicenseUrl:meta('https://creativecommons.org/licenses/by-sa/4.0'),Restrictions:meta(''),UsageTerms:meta('Creative Commons Attribution ShareAlike')}
}]};
test('accepts only individually licensed raster photos and preserves credits',()=>{
 const photo=licensedPhoto(page);assert.equal(photo.author,'Photographer');assert.equal(photo.license,'CC BY-SA 4.0');assert.ok(!photo.url.includes('utm_source'));
 assert.equal(licensedPhoto({...page,title:'File:Club logo.png'}),null);
 for(const [key,value] of [['LicenseShortName','CC BY-NC 4.0'],['Artist',''],['Restrictions','Trademarked'],['LicenseUrl','https://wrong.site/']]){
  const b=structuredClone(page);b.imageinfo[0].extmetadata[key]=meta(value);assert.equal(licensedPhoto(b),null);
 }
 const b=structuredClone(page);b.imageinfo[0].thumburl='https://wrong.site/image.jpg';assert.equal(licensedPhoto(b),null);
});
test('awards use verified sources without fabricated totals or duplicate season rows',()=>{
 const rows=mergeHonours([{title:'FA Cup',period:'1986–87',sourceUrl:'https://club.example',id:'a'},{title:'FA Cup',period:'1986–87 FA Cup',sourceUrl:'https://www.wikidata.org/wiki/Q1',id:'b'},{title:'World Series championship',period:'2001',sourceUrl:'https://mlb.example',id:'c'},{title:'World Series',period:'2001 World Series',sourceUrl:'https://www.wikidata.org/wiki/Q2',id:'d'}]);
 assert.equal(rows.length,2);assert.equal(rows.find(x=>x.title==='FA Cup').id,'a');
});
test('matches a known player by club then caches attributed photo and verified awards',async()=>{
 let calls=0;const provider=new ProfileEnrichmentProvider({fetcher:async url=>{
  calls++;
  const action=url.searchParams.get('action');
  if(action==='wbsearchentities'){const v=url.searchParams.get('search');return new Response(JSON.stringify({search:[{id:v==='Chelsea'?'Q9616':'Q99760796'}]}));}
  if(action==='wbgetentities'){const id=url.searchParams.get('ids');return new Response(JSON.stringify({entities:{[id]:id==='Q9616'?club:player}}));}
  const img=structuredClone(page);img.title='File:Cole Palmer 20042025 (1) (cropped).jpg';
  return new Response(JSON.stringify({query:{pages:[img]}}));
 }});
 const q={kind:'player',sport:'football',name:'Cole Palmer',team:'Chelsea'};
 const a=await provider.enrichment(q);assert.equal(a.entityId,'Q99760796');assert.equal(a.achievements.length,3);assert.ok(a.image);const previous=calls;
 const b=await provider.enrichment(q);assert.equal(a,b);assert.equal(calls,previous);
 await assert.rejects(provider.enrichment({kind:'team',sport:'bad',name:'X'}),{status:400});
});
