# CI and TestFlight delivery

## Continuous integration

`.github/workflows/ci.yml` runs for pushes and pull requests targeting `main`. It uses the GitHub-hosted `macos-26` runner with Xcode 26.0.1, caches Swift package checkouts, resolves dependencies, runs the `Untitled9` scheme's unit and UI tests, then installs and launches the simulator app. The workflow uploads its launch log, screenshot, and XCTest result bundle as `returnclock-simulator-evidence`. CI does not need distribution-signing secrets.

## TestFlight delivery

`.github/workflows/testflight.yml` runs for tags beginning with `v` or by manual `workflow_dispatch`. It imports the Apple Distribution certificate into a temporary keychain, installs the app and widget provisioning profiles, archives and exports an App Store Connect IPA with Xcode, then uploads it using Xcode's bundled `iTMSTransporter` and an App Store Connect API key. This uses Apple's built-in signing/export/upload tools and avoids an extra Fastlane dependency. A cleanup step removes the temporary keychain, profiles, private key, and generated signing files even when an earlier step fails.

The current Xcode targets use these identifiers:

- App: `com.organizationName.ReturnClock`
- Widget extension: `com.organizationName.ReturnClock.untitled9widgetextension`
- Shared App Group: `group.com.organizationName.ReturnClock.shared`

Create or update these identifiers and enable the shared App Group in the Apple Developer account before preparing the profiles. If you change the identifiers in Xcode, create matching profiles and ensure the app and widget entitlements use the same registered App Group. The profiles ZIP must contain an App Store distribution provisioning profile for each target, both with the shared App Group entitlement.

## GitHub Actions secrets for TestFlight

Add these under the repository's **Settings → Secrets and variables → Actions → New repository secret**. Do not put their values in the repository.

| Secret | Expected format | Where to get it |
| --- | --- | --- |
| `APPLE_TEAM_ID` | The 10-character Apple Developer Team ID. | Apple Developer account membership details. |
| `APPLE_DISTRIBUTION_CERTIFICATE_BASE64` | Base64-encoded `.p12` containing an Apple Distribution certificate and its private key. | Export the certificate and private key from Keychain Access to a password-protected `.p12`. |
| `APPLE_DISTRIBUTION_CERTIFICATE_PASSWORD` | The password used when exporting the `.p12`. | Set it during export; store the same value here. |
| `APPLE_PROVISIONING_PROFILES_BASE64` | Base64-encoded ZIP containing the app and widget `.mobileprovision` App Store profiles. | Create both profiles in Apple Developer → Certificates, Identifiers & Profiles, then ZIP the two profile files. |
| `APP_STORE_CONNECT_API_KEY_ID` | The key ID shown for the API key. | Create an API key in App Store Connect → Users and Access → Integrations → App Store Connect API. Give it a role permitted to upload builds. |
| `APP_STORE_CONNECT_ISSUER_ID` | The issuer UUID shown for the API key. | The same App Store Connect API page. |
| `APP_STORE_CONNECT_API_KEY_BASE64` | Base64-encoded contents of the downloaded `AuthKey_<KEY_ID>.p8` file. | Download the key when creating it (Apple only offers the private key once). |

On macOS, encode each binary file for its matching secret with `base64 -i FILE | tr -d '\n'`. For the provisioning profiles, first create a ZIP containing both `.mobileprovision` files, then encode that ZIP. Never commit the certificate, profile ZIP, or API private key.

The TestFlight workflow requires all seven secrets. It gives each uploaded build a unique GitHub Actions run number. The app record and bundle ID must already exist in App Store Connect, and the Apple account must have access to that app.

## Manual setup

- Enable GitHub Actions for the repository and ensure the account can use GitHub-hosted `macos-26` runners.
- Create the App Store Connect app record and Apple Developer identifiers, App Group, distribution certificate, and two matching provisioning profiles; then add the secrets above.
- Push a version tag such as `v1.0.0` or run **TestFlight Delivery → Run workflow** to start distribution. CI runs on pushes and pull requests to `main` without any signing secrets.
