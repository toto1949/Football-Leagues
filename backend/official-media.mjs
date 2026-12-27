import {validDate} from './football.mjs';

const SPORTS_BY_PROVIDER = new Map([
  ['football-data', new Set(['football'])],
  ['pitchapi', new Set(['football'])],
  ['balldontlie', new Set(['basketball','americanFootball','baseball'])]
]);
const KINDS = new Set(['team','player','competition']);
const MAX_MANIFEST_LENGTH = 512 * 1024;
const isObject = v => v !== null && typeof v === 'object' && !Array.isArray(v);
const exactString = (v,max) => typeof v === 'string' && v.length > 0 &&
  v.length <= max && v.trim() === v && !/[\u0000-\u001f\u007f]/.test(v);
const id = v => {
  if (Number.isSafeInteger(v) && v > 0) return String(v);
  return exactString(v,100) && /^[A-Za-z0-9][A-Za-z0-9:_-]*$/.test(v) ? v : null;
};
const season = v => {
  if (Number.isSafeInteger(v)) v = String(v);
  return exactString(v,20) && /^\d{4}(?:[-/]\d{2,4})?$/.test(v) ? v : null;
};
const hostOK = v => exactString(v,253) && v.toLowerCase() === v &&
  /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])$/.test(v) &&
  !v.endsWith('.local') && !v.endsWith('.localhost') && !v.endsWith('.internal');
const httpsURL = (v,hosts,{image=false}={}) => {
  if (!exactString(v,2048)) return null;
  try {
    const u = new URL(v);
    if (u.protocol !== 'https:' || u.username || u.password || u.port ||
        !hosts.has(u.hostname) || u.search || u.hash || u.pathname === '/') return null;
    // No active SVG or opaque URLs. The licensed, public raster thumbnail must be explicit.
    if (image && !/\.(?:png|jpe?g|webp)$/i.test(u.pathname)) return null;
    return u.toString();
  } catch { return null; }
};
const identity = q => {
  if (!isObject(q) || !SPORTS_BY_PROVIDER.get(q.provider)?.has(q.sport) || !KINDS.has(q.kind)) return null;
  const entityId = id(q.entityId);
  if (!entityId) return null;
  if (q.kind === 'player') {
    const teamId = id(q.teamId), rosterSeason = season(q.season);
    if (!teamId || !rosterSeason) return null;
    return [q.provider,q.sport,q.kind,entityId,teamId,rosterSeason];
  }
  // A non-player identity may not be narrowed using player-only context.
  if (q.teamId != null || q.season != null) return null;
  return [q.provider,q.sport,q.kind,entityId,null,null];
};
const key = identity => JSON.stringify(identity);
function parseManifest(raw) {
  if (!exactString(raw,MAX_MANIFEST_LENGTH) && !(typeof raw === 'string' && raw.length <= MAX_MANIFEST_LENGTH && raw.trim())) return null;
  let manifest;
  try { manifest = JSON.parse(raw); } catch { return null; }
  if (!isObject(manifest) || manifest.version !== 1 || !Array.isArray(manifest.allowedHosts) ||
      !manifest.allowedHosts.length || manifest.allowedHosts.length > 128 ||
      !manifest.allowedHosts.every(hostOK) || !Array.isArray(manifest.entries) || manifest.entries.length > 2000) return null;
  const hosts = new Set(manifest.allowedHosts), records = new Map();
  for (const row of manifest.entries) {
    const identityKey = identity(row);
    if (!identityKey || !validDate(row.validFrom) || !validDate(row.validUntil) || row.validFrom > row.validUntil ||
        !exactString(row.writtenRightsProofReference,500) || !exactString(row.credit,300) ||
        !exactString(row.title,180) || row.commercialAppStoreApproved !== true ||
        row.thumbnailAttributionPermitted !== true) return null;
    const url = httpsURL(row.url,hosts,{image:true}), sourceUrl = httpsURL(row.sourceUrl,hosts);
    if (!url || !sourceUrl) return null;
    const k = key(identityKey), prior = records.get(k) ?? [];
    // Ambiguous overlapping approvals are a configuration error. No arbitrary first match.
    if (prior.some(p => p.validFrom <= row.validUntil && row.validFrom <= p.validUntil)) return null;
    // Proof is deliberately not retained or returned. Only the validated public fields survive.
    prior.push(Object.freeze({
      url, sourceUrl, title:row.title, credit:row.credit, validFrom:row.validFrom,
      validUntil:row.validUntil, provider:identityKey[0], sport:identityKey[1],
      kind:identityKey[2], entityId:identityKey[3], teamId:identityKey[4], season:identityKey[5],
      official:true
    }));
    records.set(k,prior);
  }
  return records;
}
export class OfficialMediaRegistry {
  #records;
  #clock;
  constructor({manifestJSON=process.env.OFFICIAL_MEDIA_MANIFEST_JSON,clock=Date.now}={}) {
    this.#records = parseManifest(manifestJSON);
    this.#clock = clock;
  }
  hasPlayerAssets(provider,sport){
    if(!this.#records)return false;
    return [...this.#records.values()].some(rows=>rows.some(r=>r.kind==='player'&&r.provider===provider&&r.sport===sport));
  }
  resolve(query) {
    if (!this.#records) return null;
    const identityKey = identity(query);
    if (!identityKey) return null;
    const now = new Date(this.#clock());
    if (!Number.isFinite(now.getTime())) return null;
    const today = now.toISOString().slice(0,10), date = query.date ?? today;
    if (!validDate(date)) return null;
    // Historical identity is not permission to publish expired assets today.
    const candidates = (this.#records.get(key(identityKey)) ?? []).filter(row =>
      row.validFrom <= date && date <= row.validUntil &&
      row.validFrom <= today && today <= row.validUntil);
    if (candidates.length !== 1) return null;
    return {...candidates[0]};
  }
}
