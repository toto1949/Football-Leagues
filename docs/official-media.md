# Official sports media: rights registry

No official media is enabled by default. The data provider's API access, public
club website, or a public CDN URL does **not** by itself authorize republishing
sports logos or player portraits. Before adding an entry, retain written evidence
that the specific asset can be displayed in this commercial App Store app,
including the requested thumbnail/credit placement. Do not introduce assets
licensed only for prototype/demo or other limited use. Marketing materials or
store screenshots may require separate authorization. Recheck written rights
at renewal and revoke withdrawn rights promptly.

Set the server-only environment variable `OFFICIAL_MEDIA_MANIFEST_JSON` to a JSON
object with `version: 1`, `allowedHosts` (exact HTTPS host names for both public
asset and source links), and `entries`. The following is an illustrative,
**unapproved** example, not a production configuration or an actual license:

```json
{
  "version": 1,
  "allowedHosts": ["media.example.org", "rights.example.org"],
  "entries": [
    {
      "provider": "pitchapi",
      "sport": "football",
      "kind": "player",
      "entityId": "p_example",
      "teamId": "t_example",
      "season": "2026-27",
      "url": "https://media.example.org/portrait/example.jpg",
      "sourceUrl": "https://rights.example.org/asset/example",
      "title": "Example portrait",
      "credit": "Example rights holder",
      "validFrom": "2026-07-01",
      "validUntil": "2027-06-30",
      "writtenRightsProofReference": "REPLACE_WITH_VERIFIED_INTERNAL_DOCUMENT_REFERENCE",
      "commercialAppStoreApproved": false,
      "thumbnailAttributionPermitted": false
    }
  ]
}
```

Only verified written rights may justify both approval flags being true. Keep
the proof itself in a private, access-controlled record; place only its
reference in the server-only manifest. Never include the manifest in a client
bundle, repository, or API response. Remove all unapproved entries before
deploying; a malformed, ambiguous, or unapproved manifest disables all entries.
The registry never fetches or probes assets.

Providers and sports: `football-data` and `pitchapi` support `football`;
`balldontlie` supports `basketball`, `americanFootball`, `baseball`. Team or
competition records take their exact provider-native entity identifier; player
records additionally require same-provider team ID and season. Never convert
by display name, guess a season, rely on Wikipedia club history, or use an old
match as evidence of a present-day roster. When a transfer is confirmed, the
old team/season lookup must no longer be attempted for that player. If fresh
authoritative roster or season data are missing, use a neutral placeholder.

The date range is inclusive UTC, and rights must be valid both for the
requested date and the current server date. Public URLs must use exact
allowlisted hosts, HTTPS, no credentials, custom ports, fragments or queries;
the image must be an explicit public PNG/JPEG/WebP thumbnail. Clients must
enforce HTTPS and allowed final hosts (including redirects), image content type,
bounded size, and preserve the title, credit and source link wherever required
by the agreement. Expired/deleted rights must be reflected in client caches;
do not persist indefinitely. Missing or unavailable media use neutral
identity icons or separately verified, clearly labelled editorial photos.

The returned object omits the internal proof reference. A true `official`
field records that an operator has affirmatively configured a verified
approval, not that the data API licensed every asset.

Relevant terms: [Football-data.org](https://www.football-data.org/about),
[PitchAPI](https://pitchapi.dev/terms), [BALLDONTLIE](https://www.balldontlie.io/terms.html),
[Apple App Review](https://developer.apple.com/help/app-review/before-submitting-for-review/complete-review/).
