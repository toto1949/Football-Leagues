# Football Leagues privacy policy (release candidate)

Football Leagues is an independent sports information app. The preview displays football fixtures, standings, match details and best-effort score snapshots, plus NBA, NFL and MLB games and team directories. It is not affiliated with the clubs, athletes or leagues. Football data provided by Football-Data.org; detail snapshots by PitchAPI; other sports data by BALLDONTLIE. Preview functionality and this policy must be reviewed before a public App Store release.

## Data on your device

Your optional display name, selected sport, team follows, pinned competitions, saved fixtures, appearance, local reminder preferences and cached sport responses stay on your device. There is no account or cloud profile synchronization. Remove individual follows/saves/reminders using the app or delete the app to clear local data. Notification permission is controlled in iOS Settings.

## Network requests

The app requests sports schedules, tables, profiles, events and scores from our HTTPS gateway. Date, sport and public entity identifiers or names may be sent to retrieve relevant data. The gateway contacts Football-Data.org, PitchAPI, BALLDONTLIE and Wikidata/Commons using server-side provider credentials. It does not send your personal display name or favorites to these data providers. Optional editorial images are loaded from Wikimedia Commons; any approved licensed assets are loaded from their listed source. Network providers may receive IP address, user-agent and routine request metadata. Each displayed editorial image includes its source and license; no official branding rights are assumed from data API access. No advertising, tracking, contact access, location permission or in-app analytics is required.

## Notifications

Opt-in local kickoff reminders are scheduled by iOS for selected verified upcoming games. They can fire while the app is closed; times are reconciled when a fresh schedule is obtained, so changes made while the app is offline may not be reflected until the next refresh. All reminders can be canceled from the app.

Background live score push alerts are not enabled in the free preview. When a licensed live-data plan, a durable always-on worker and Apple Push Notification service are configured, a separate explicit opt-in may register a device token, pseudonymous device identifier, authentication secret hash and followed football club IDs on our gateway solely to deliver opted-in alerts. Turning this off stops local registration immediately and requests server removal; if offline the app retries the removal and displays the pending status. A request already sent to APNs cannot be recalled. Final notification permissions, data-retention settings and App Store privacy disclosures must be reviewed and physically tested before enabling this service.

## Support

For technical feedback or privacy questions, use [the project's support page](https://github.com/toto1949/Football-Leagues/issues). Never include device identifiers, private API keys, or other private information in public issues.
