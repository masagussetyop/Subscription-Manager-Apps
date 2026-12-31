# Subscription Manager

A macOS menu bar app that tracks your subscriptions, reminds you before you are charged, and shows how much money each card needs.

## Features

- Reminders 7, 3 and 1 days before a charge and on the day itself (your choice), grouped per card and date.
- A "Mark as paid" button right in the notification.
- Tick charges you have paid; ticked charges are no longer counted or reminded.
- Unticked charges from earlier months stay listed as "Overdue".
- Optional balance per payment method: the app warns when it will not cover the next 30 days, and the balance goes down as you tick charges.
- What each card needs for the next 7 days, in the menu bar.
- Monthly and yearly totals in one default currency; other currencies are converted automatically.
- A monthly calendar marking the billing dates.
- Payment history per month, a 6-month chart and cost by category.
- Categories filled in from the service name, a monthly budget, and a periodic "Still using these?" check.
- Shared accounts: split a bill evenly or with custom amounts, track who has paid you, and copy a reminder message. Totals count only your share.
- Trials become active subscriptions once they end.
- Optional one-way sync to a calendar (iCloud, Google, Outlook) added in System Settings.
- Recurring, fixed-term (a set number of payments) and one-time entries.
- A desktop widget with the next charges and what to set aside this week.
- Pick a common service or type your own. Several accounts of one service can be told apart with a label.
- Back up and restore everything as a single JSON file.
- CSV import and export (from a Google Sheet, for example). Sample: `samples/contoh.csv`.
- Indonesian or English. The app starts in Indonesian; switch under Pengaturan (Settings) > Bahasa (Language).

## Privacy

- Data stays on your Mac (`~/Library/Application Support/SubscriptionManager`). No account, no server, no telemetry. Card numbers are never asked for.
- Logos are fetched once from the App Store: only the service, bank or wallet name is sent to Apple, not the nickname of your payment method. You can turn this off in Settings.
- Exchange rates come from [Frankfurter](https://frankfurter.dev) (European Central Bank reference rates). None of your data is sent, and you can turn this off in Settings.

## Build

Requires macOS 14 or later and Xcode (Swift 6).

```bash
swift test
```

```bash
./scripts/build-app.sh
```

```bash
open build/SubscriptionManager.app
```

Move the app to your Applications folder before turning on "Open at login".

## Limitations

- No notifications while the Mac is off, and they can be missed while it sleeps.
- Only the next 64 reminders are scheduled; open the app now and then to refresh the schedule.
- Converted amounts are estimates; your card's rate may differ.
- The app is not notarized by Apple, so Gatekeeper warns about downloaded copies. Build from source to avoid this.

## Logos

The icons in `Resources/Logos/` come from the App Store and remain the property of their respective owners. The MIT license does not cover them.
