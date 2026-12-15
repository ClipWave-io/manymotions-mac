# Releasing ManyMotions

## One-time setup (this Mac)

- Signing identity `Developer ID Application: Ilai Bachrach (99PQ34696X)` in the login keychain.
- notarytool keychain profile `manymotions`
  (`xcrun notarytool store-credentials manymotions --apple-id … --team-id 99PQ34696X`).
- Sparkle EdDSA private key in the login keychain, account `manymotions-mac`. Its public key must
  match `SUPublicEDKey` in `Sources/ManyMotions/Resources/Info.plist`
  (`.build/artifacts/sparkle/Sparkle/bin/generate_keys --account manymotions-mac -p`).

No provisioning profile is needed: the app is signed with plain Developer ID + hardened runtime and
no restricted entitlements. Keychain items use the default login keychain.

## Each release

1. Bump `CFBundleShortVersionString` (e.g. `1.0.1`) and `CFBundleVersion` (integer, always
   increasing — Sparkle compares this) in `Sources/ManyMotions/Resources/Info.plist`.
2. Run `scripts/release.sh <version>`. It builds release (with the `BundledSpeech` trait), signs
   Sparkle's helpers and the app, notarizes and staples the app, builds the DMG, notarizes and
   staples the DMG, signs it for Sparkle, verifies everything (`codesign`, `spctl`, `stapler`) and
   writes:
   - `dist/ManyMotions-<version>.dmg` (the Sparkle update and website download)
   - `dist/ManyMotions-<version>.zip` (the stapled app, optional extra download)
   - `dist/appcast.xml` (also updated in the repo's `appcast.xml`, newest item first)
3. Create the GitHub release `v<version>` on `ClipWave-io/manymotions-mac` and upload the DMG and
   ZIP (the appcast enclosure points to
   `https://github.com/ClipWave-io/manymotions-mac/releases/download/v<version>/ManyMotions-<version>.dmg`).
   Also upload the same DMG a second time named `ManyMotions.dmg`: the website download
   (`MAC_DMG_URL` on Railway) is `https://github.com/ClipWave-io/manymotions-mac/releases/latest/download/ManyMotions.dmg`,
   so it follows the newest release without a website change.
4. Push the repo's `appcast.xml`: the website serves it at `https://manymotions.com/mac/appcast.xml` by proxying
   `MAC_APPCAST_URL` = `https://raw.githubusercontent.com/ClipWave-io/manymotions-mac/main/appcast.xml`.
5. Commit the bumped `Info.plist` and `appcast.xml`.

Optional env: `SWIFT_BUILD_JOBS` (default 3), `RELEASE_NOTES_URL` (adds `sparkle:releaseNotesLink`),
`SIGNING_IDENTITY`, `NOTARY_PROFILE`, `SPARKLE_ACCOUNT`.
