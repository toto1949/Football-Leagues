# Football Leagues — production rewrite candidate

Open `Matchday.xcodeproj` in Xcode 26 or newer. The original UIKit project remains in `../Football-Leagues/` unmodified; this target shares its bundle identifier to enable a future migration after signing ownership is checked.

- Run the **FootballLeagues** scheme to build; add `--demo-fixtures` to scheme launch arguments in Debug to review clearly labeled fictional scores.
- Configure `FOOTBALL_API_BASE_URL` and `FOOTBALL_PRIVACY_URL` via Xcode build settings (HTTPS only). Never add the provider token to the app.
- Enable the Push Notifications capability and assign the verified Apple Developer team before testing on device. For signed builds, set `CODE_SIGN_ENTITLEMENTS=App/FootballLeagues.entitlements` and `APS_ENVIRONMENT` to the environment of the signing profile. Simulator CI does not request signing or push entitlements.
- Use the data provider's licensed plan and deploy the gateway before a release or TestFlight submission.
