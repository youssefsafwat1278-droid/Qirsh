# Qirsh 1.1 test evidence

## Local checks

Local checks completed on November 28, 2026.

| Check | Result |
|---|---|
| Flutter regression suite | 506 passed. Covered the financial month, v1 settings upgrade, income source names, saved rules and later capture, Shortcuts link, Settings, Tips, What's New, Transactions, Budgets, Home and Analytics. |
| Final Flutter smoke run | 14 passed after adjusting the displayed last day of the previous month. Included the version contract, date presets, Settings and Analytics. |
| Flutter static analysis | No issues found. |
| Admin tests | 191 passed, 1 skipped by the existing suite, 0 failed. |
| Supabase and Codemagic static contracts | 5 passed. |
| Apple public checks | The supplied iCloud URL returned HTTP 200 with the name Qirsh SR. The Egyptian App Store listing for `com.youssefsafwat.mali` showed version 1.0. |

Later checks for builds 204–206 are listed below.

## Physical iPhone and store checks

- Upgrade over the public 1.0 install with existing transactions and check that day 1 is selected. Choose 25, verify matching periods in Home, Budgets and Analytics, then restart and check that the setting persists.
- Rename a previously captured income transaction to «إيداع», reopen it and verify its title, amount and type in the list and details.
- Follow the illustrated correction using a synthetic merchant, check Saved Rules, then capture one more matching transaction.
- Install Qirsh SR from inside the App Store build and test the actual shortcut on the device.
- Confirm the 1.0 to 1.1 notice journey in [the release plan](RELEASE-PLAN.md).

## Follow-up verification

| Check | Result |
|---|---|
| Subscription, bill payment, reminder and UI suites | 106 passed, including payoff, existing payment history, renewal dates and duplicate transaction linking. |
| Cold startup, resume and account routing | 14 selected integration tests passed. A separate five-case cold-start run covered Cloud on and off, offline retry, late renewal and rejected credentials. |
| Lock, local read, router and startup controls | 48 passed. Static analysis of the changed files passed. |
| Device and release packaging | Xcode confirmed build 205 installed over USB. Build 206 was signed and checked for the new display name and matching app and share-extension versions. |

## Build 212 follow-up

- Targeted runs passed for onboarding and shortcut themes (190), reinstall and story behavior (52), and the startup loader (11). These runs were executed as the respective fixes were made.
- The server capture tests passed (79), including suppression during replay. Production `process-ios-sms` v32 is active.
- Validate actual capture notifications and the launch appearance on the physical iPhone. Installation alone does not prove these behaviors.
