# Qirsh 1.1 release plan

The Egyptian App Store showed Qirsh 1.0 on November 28, 2026. The public listing does not expose the signed build number or its source commit.

## Build and App Store

1. Identify the shipped 1.0.0 build and review the final 1.1.0 commit. Run the strict gate from the repository root as the store workflow expects.
2. Create the App Store Connect version `1.1.0`, add [the release notes](WHATS-NEW.md) to both localizations and start `ios-signed-release` on the approved `release/*` commit. Provide its SHA as `EXPECTED_REVIEWED_CI_SHA`. Codemagic resolves the build number from App Store Connect and verifies the package version.
3. Install the signed build on an iPhone, including an upgrade over the public 1.0 build. Run [the pending device checks](TEST-EVIDENCE.md).
4. Submit the verified build for App Review and confirm that 1.1.0 can be downloaded from the public listing before activating the update notice.

## Optional update notice

Use the existing in-app announcements console. First confirm the catalog endpoint on the production stack serves `update_available`. The recommended announcement payload follows.

| Setting | Value |
|---|---|
| Type | `update_available` |
| Minimum app version | `1.0.0` |
| Maximum app version | `1.0.0` |
| Dismissible | Yes |
| Action URL | `https://apps.apple.com/app/id6785476254` |
| Arabic title / action | تحديث قِرش 1.1 متاح / حدّث قِرش |
| English title / action | Qirsh 1.1 is available / Update Qirsh |

Verify the notice on a public 1.0.0 install with catalog sync enabled. Tap the store action, update to 1.1.0, then verify that the notice is gone. The 1.0 client only receives new announcements through its existing catalog sync path. Deactivate the announcement in the console to withdraw it.
