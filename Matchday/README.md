# Football Leagues — production rewrite candidate

Open `Matchday.xcodeproj` in Xcode 26 or newer. The redesigned score feed groups matches by competition; clubs, pinned leagues and saved fixtures are stored locally. Choose a system, light or dark theme in Settings. The original UIKit project remains in `../Football-Leagues/` unmodified; this target shares its bundle identifier to enable a future migration after signing ownership is checked.

- Run the **FootballLeagues** scheme to build; add `--demo-fixtures` to scheme launch arguments in Debug to review clearly labeled fictional scores.
- The preview build points to the HTTPS delayed-data gateway and the draft privacy policy. Override `FOOTBALL_API_BASE_URL` and `FOOTBALL_PRIVACY_URL` in Xcode build settings for production. Never add the provider token to the app. Free hosting can take up to about a minute to wake; delayed-data preview is not an always-on production service.
- Enable the Push Notifications capability and assign the verified Apple Developer team before testing on device. For signed builds, set `CODE_SIGN_ENTITLEMENTS=App/FootballLeagues.entitlements` and `APS_ENVIRONMENT` to the environment of the signing profile. Simulator CI does not request signing or push entitlements.
- Use the data provider's licensed plan and deploy the gateway before a release or TestFlight submission.

## Multi-sport roadmap

Football uses Football-Data.org; NBA, NFL and MLB use BALLDONTLIE through the existing gateway only when enabled by its verified capabilities route. Games are grouped by provider schedule date and use namespaced IDs and nullable scores. The foreground scoreboard requests best-effort updates every 30 seconds for today; the gateway coalesces, caches and honors its provider quota. Football remains delayed until a live plan is configured. Tennis and hockey need separate authorized data plans. Other sports have local saved games, not unverified statistics or push subscriptions.

Provider documentation: https://www.balldontlie.io/account/ and https://www.balldontlie.io/terms.

## Soccer match center

Optional server-side `PITCH_API_KEY` enriches the existing football-data.org fixture by matching the verified league ID, kickoff and both team names unambiguously. The match center shows confirmed lineup positions, substitutes, coach, timeline, team stats and player stats where available. For matches in play, a 15-second foreground refresh displays PitchAPI's best-effort live snapshot and actual provider fetch time. Delayed football-data.org match list remains intact, and the detail score falls back to that feed on stale or unavailable snapshots. No logos or photos are used; no paid stream, webhook or APNs changes.
