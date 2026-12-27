# Football Leagues — production rewrite candidate

Open `Matchday.xcodeproj` in Xcode 26 or newer. The redesigned score feed groups matches by competition; clubs, pinned leagues and saved fixtures are stored locally. Choose a system, light or dark theme in Settings. The original UIKit project remains in `../Football-Leagues/` unmodified; this target shares its bundle identifier to enable a future migration after signing ownership is checked.

- Run the **FootballLeagues** scheme to build; add `--demo-fixtures` to scheme launch arguments in Debug to review clearly labeled fictional scores.
- The preview build points to the HTTPS delayed-data gateway and the draft privacy policy. Override `FOOTBALL_API_BASE_URL` and `FOOTBALL_PRIVACY_URL` in Xcode build settings for production. Never add the provider token to the app. Free hosting can take up to about a minute to wake; delayed-data preview is not an always-on production service.
- Enable the Push Notifications capability and assign the verified Apple Developer team before testing on device. For signed builds, set `CODE_SIGN_ENTITLEMENTS=App/FootballLeagues.entitlements` and `APS_ENVIRONMENT` to the environment of the signing profile. Simulator CI does not request signing or push entitlements.
- Use the data provider's licensed plan and deploy the gateway before a release or TestFlight submission.

## Multi-sport roadmap

Football uses Football-Data.org; NBA, NFL and MLB use BALLDONTLIE through the existing gateway only when enabled by its verified capabilities route. Games are grouped by provider schedule date and use namespaced IDs and nullable scores. The foreground scoreboard requests best-effort updates every 30 seconds for today; the gateway coalesces, caches and honors its provider quota. Football remains delayed until a live plan is configured. Tennis and hockey need separate authorized data plans. Other sports support local saved games, team follows and reminders; official standings and background score pushes require suitable licensed feeds.

Provider documentation: https://www.balldontlie.io/account/ and https://www.balldontlie.io/terms.

## Soccer match center

Optional server-side `PITCH_API_KEY` enriches the existing football-data.org fixture by matching the verified league ID, kickoff and both team names unambiguously. The match center shows confirmed lineup positions, substitutes, coach, timeline, team stats and player stats where available. For matches in play, a 15-second foreground refresh displays PitchAPI's best-effort live snapshot and actual provider fetch time. Delayed football-data.org match list remains intact, and the detail score falls back to that feed on stale or unavailable snapshots. No paid stream or webhook is enabled. Optional editorial photos and explicitly licensed official assets are subject to the rights policy below.

## Production readiness and capabilities

- One selected sport/date across Matches, Tables, Following and Profile. Favorites, pins, saved fixtures, reminders and optional display name are stored locally; no account/cloud sync is implied. Previous legacy UIKit target remains untouched.
- Football score list remains delayed unless a current, exact PitchAPI snapshot is confirmed. A bounded on-demand overlay enriches up to six eligible today fixtures per refresh; source timestamps and stale fallback are preserved. No background polling on the free host.
- Notifications: select a verified future football, NBA, NFL or MLB fixture and choose 5/10/30/60-minute lead time. Manage/cancel pending local reminders under Profile > Notifications. Tapping a reminder selects the relevant sport/date and opens the available fixture. Local notification permission and physical-device delivery must be tested; do not claim continuous background live pushes.
- Remote football APNs is supported only after a licensed live data plan, valid APNs credentials, Apple Push capability/signing, an always-available push worker and durable DB path are configured. Set `MATCHDAY_PUSH_ENTITLEMENTS=App/FootballLeagues.entitlements` for signed iPhone builds after capability is enabled; the simulator and normal preview intentionally do not request signing or the push entitlement. Backend requires `PUSH_WORKER_READY=true` and appropriate APNs variables. Never store provider or APNs secrets in the app.
- Editorial photos are copyright-license checked and visibly credited. Official crests and current-team portraits require explicit written commercial App Store rights; configure the server-only `OFFICIAL_MEDIA_MANIFEST_JSON` documented in [official media](../docs/official-media.md). No official assets are included or authorized by default. Current-team portraits require an exact provider player/team/season match from a verified roster or confirmed current-date lineup, not a name guess.
- The SwiftUI preview is split into root/navigation, score views, match center, following/settings/alerts, profiles and official media components. `python3 Matchday/scripts/generate_project.py` regenerates the project after adding source files. Use a clean worktree for testing if Xcode has local signing changes.
