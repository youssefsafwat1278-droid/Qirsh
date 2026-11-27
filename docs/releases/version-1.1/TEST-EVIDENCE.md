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

The release workflow's strict gate and signed iPhone run remain pending.

## Physical iPhone and store checks

- Upgrade over the public 1.0 install with existing transactions and check that day 1 is selected. Choose 25, verify matching periods in Home, Budgets and Analytics, then restart and check that the setting persists.
- Rename a previously captured income transaction to «إيداع», reopen it and verify its title, amount and type in the list and details.
- Follow the illustrated correction using a synthetic merchant, check Saved Rules, then capture one more matching transaction.
- Install Qirsh SR from inside the App Store build and test the actual shortcut on the device.
- Confirm the 1.0 to 1.1 notice journey in [the release plan](RELEASE-PLAN.md).
