# Football Leagues — production rewrite candidate

Open `Matchday.xcodeproj` in Xcode 26 or newer. The original UIKit project remains in `../Football-Leagues/` unmodified; this target shares its bundle identifier to enable a future migration after signing ownership is checked.

- Run the **FootballLeagues** scheme to build; add `--demo-fixtures` to scheme launch arguments in Debug to review clearly labeled fictional scores.
- The preview build points to the HTTPS delayed-data gateway and the draft privacy policy. Override `FOOTBALL_API_BASE_URL` and `FOOTBALL_PRIVACY_URL` in Xcode build settings for production. Never add the provider token to the app. Free hosting can take up to about a minute to wake; delayed-data preview is not an always-on production service.
- Enable the Push Notifications capability and assign the verified Apple Developer team before testing on device. For signed builds, set `CODE_SIGN_ENTITLEMENTS=App/FootballLeagues.entitlements` and `APS_ENVIRONMENT` to the environment of the signing profile. Simulator CI does not request signing or push entitlements.
- Use the data provider's licensed plan and deploy the gateway before a release or TestFlight submission.
