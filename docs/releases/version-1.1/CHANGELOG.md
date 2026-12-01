# Qirsh 1.1.0 changelog

1. Add a configurable month start to financial views and monthly reports.
2. Persist names entered in the optional income source field.
3. Require a version ceiling and store action for active optional update announcements.
4. Add the Qirsh SR install button to the iPhone shortcut guide.
5. Add Qirsh Tips with a bilingual, five-step guide built from the supplied screenshots. The bundled excerpts show the relevant controls and omit transaction amounts, balances, and card details.
6. Bundle Arabic and English 1.1.0 notes in What's New.

## Builds 204–206

- Recover an interrupted v1 replica migration without losing the financial month preference.
- Recheck account ownership after successful session renewal. On a cold launch with an expired session, wait for renewal before showing account sign-in. Show Retry for a temporary connection failure, and request sign-in when the saved credential is rejected.
- Settle all remaining installments in one payment and preserve progress entered before payment tracking.
- Apply subscription payments to the open billing cycle and advance the due date once the cycle is fully paid.
- Link an existing expense to a bill without creating another expense. Removing the payment link preserves the original expense.
- Check spacing between transactions before suggesting a monthly subscription. Show the original currency and hide already saved suggestions.
- Refresh reminders after bill changes and suppress them for paused or cancelled subscriptions and fully paid installment plans.
- Use `Qirsh | قِرش` as the iOS display name in build 206.

## Build 212

- Refresh the launch and loading screens with the original blue Qirsh coin.
- Refresh onboarding, including both story layouts, while retaining their original copy, order, and motion. First-run welcome progress belongs to the current installation.
- Support light and dark appearance on sign-in, setup, and the full-page Apple Shortcut guide. Place Qirsh SR in the SAR group.
- Respect the capture alert setting for the iOS shortcut's offline waiting notice. The server-side saved alert fix is active in `process-ios-sms` v32.
