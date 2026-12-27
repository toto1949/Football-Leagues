# Release checklist — Football Leagues
Status: implementation candidate; delayed-data preview is configured, not submitted or production-verified.

## Product baseline and scope
The 2025 UIKit demo browses competitions, teams, matches and staff via a sample network layer. It relies on a configuration placeholder for the provider token, old iOS settings, and imagery with unverified reuse rights. The standalone `Matchday` project retains the previous project unchanged for reference while providing a modern SwiftUI implementation: date navigation, search, competition/status filtering, match details, standings, local favorites, offline/stale indicators, and explicit opt-in kickoff reminders and live alerts. Original graphics and generic club badges avoid team crests/photos pending rights. Debug demo fixtures are fictional and never available in a release build.

## Production data and notifications
- Existing provider: football-data.org v4. Free tier includes delayed scores, fixtures and tables for 12 competitions. Published live-scores tier is €12/month before applicable taxes. Confirm account rights, coverage and any required commercial permissions before purchase. See https://www.football-data.org/pricing and https://www.football-data.org/client/register.
- Gateway uses HTTPS to the provider, a server-side key, request coalescing, caching, throttling, explicit data mode, and UTC date boundaries. Configure an authorized key unique to this app. Never store provider keys in the public repo or app package.
- Live score/kickoff/final push logic uses opted-in device tokens and club IDs, Keychain-backed per-install secret and a durable SQLite subscription/event store. The worker polls at 60 seconds; delivery is best effort, not real-time guaranteed. No production alerts when delayed or unconfigured. APNs requires a valid app ID, signing capability, APNs key and installed physical device. A local kickoff alert is independent and must only be offered for verified upcoming fixtures.
- Deploy the gateway on an HTTPS service with durable persistent volume, a single worker instance (or distributed locking/DB before scaling), backups, IP-aware rate limiting/WAF, and runtime secret manager. Review provider plan, quotas, expected hosting cost, resilience and token rotation. A free service that sleeps is not suitable for continuously scheduled push. Free preview hosting is configured; no paid plan or subscriptions have been purchased.

## Required before submission
1. Run full Xcode CI and on-device acceptance tests; confirm Xcode/SDK meet current https://developer.apple.com/support/upcoming-requirements/.
2. Confirm signing team and original bundle ID ownership, then configure Push Notifications capability and APNs environment. Validate foreground/background notifications, permission denied/opt-out, revoked and invalid tokens.
3. Verify delayed-data HTTPS gateway, confirm plan rights; enable a live plan only if live alerts are part of the release. Verify real fixtures and scores end-to-end. Check actual score latency and rate-limit behavior with licensed data.
4. Verify all app name, data and image permissions; no third-party crests, league photos, promotional sports logos, or copied content without rights. https://developer.apple.com/help/app-review/before-submitting-for-review/complete-review/
5. Publish an accurate privacy policy and support page. Validate privacy manifest, App Store privacy labels (device token and followed teams if alerts enabled), retention, deletion, and access logging. https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/
6. Configure app icon, release build number, age rating, accessibility labels and dynamic text; capture actual device/simulator screenshots of real licensed data for listing. Test iPad, Dynamic Type and VoiceOver.
7. Run TestFlight on physical device and beta feedback. Complete App Review information, privacy and export questions with accurate facts; submit only when all checks pass and owner approves release. No fake live data or mock production screenshots.

## Suggested listing draft (not published)
Name: Football Leagues (availability not verified)
Subtitle: Match scores, tables & alerts
Description: Follow your favorite football clubs, explore upcoming and completed matches and standings, and set kickoff reminders. Live score alerts depend on the available data service and notification permission.
Keywords: football,soccer,scores,fixtures,standings,matches,clubs,reminders
