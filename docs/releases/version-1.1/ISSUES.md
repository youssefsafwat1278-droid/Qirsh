# Qirsh 1.1 issues

| ID | Finding | State |
|---|---|---|
| V11-01 | The previous transaction write path stripped the optional source when saving income. | Fixed in the local branch. Income names are stored as labels without creating merchant records. |
| V11-02 | An optional update announcement needs a version ceiling to stop showing after upgrade. The 1.0 delivery path uses catalog sync. | Admin validation and client filtering implemented. A live 1.0-to-1.1 check is pending. Clients with cloud catalog sync disabled do not receive a fresh announcement through the existing 1.0 delivery path. |
| V11-03 | The shared Qirsh SR link needs verification in Apple Shortcuts. | The public iCloud page resolves as Qirsh SR, and the app launches that URL. Import and execution on a physical iPhone are pending. |
| V11-04 | Devices can choose different financial month boundaries. | The day is saved in the local account database and applies on that device. The preference is outside Cloud Sync and backup transfer in 1.1. |

## Follow-up fixes

| ID | Finding | State |
|---|---|---|
| V11-05 | Starting from an expired session could show account sign-in before renewal finished, even when renewal succeeded. | Fixed in build 206. Verified in automated cold-start tests. |
| V11-06 | Paying all installments could settle only one, and paying a subscription did not advance its due date. | Fixed. Existing historical payoffs were not rewritten. |
| V11-07 | Suggested transactions opened details without a link action, and monthly suggestions could include widely spaced purchases. | Added explicit linking and checked the interval and currency for suggestions. |
| V11-08 | Paused subscriptions could still produce renewal reminders. | Fixed in reminder planning and rescheduling. |

### V11-09 — Income label lost on reopening

The startup category backfill cleared the income source label after it had saved successfully. The follow-up fix preserves the label during database initialization and when a synced income entry is restored. Income entries still have no merchant link. This fix was made after build 206.
