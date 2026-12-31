<div align="center">

<img src="docs/icon.png" width="128" alt="Subscription Manager icon">

# Subscription Manager

**Know before the money runs out.**

A macOS menu bar app, with an iPhone companion, that tracks your subscriptions, reminds you before you are charged, and shows whether each card has enough to cover what is coming.

[![Test](https://github.com/masagussetyop/Subscription-Manager-Apps/actions/workflows/test.yml/badge.svg)](https://github.com/masagussetyop/Subscription-Manager-Apps/actions/workflows/test.yml)
[![Release](https://img.shields.io/github/v/release/masagussetyop/Subscription-Manager-Apps)](https://github.com/masagussetyop/Subscription-Manager-Apps/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black)
![iOS 17+](https://img.shields.io/badge/iOS-17%2B-black)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[**Download**](https://github.com/masagussetyop/Subscription-Manager-Apps/releases/latest/download/SubscriptionManager.dmg) · [**Website**](https://subscription-manager-mac.vercel.app) · [Install](#install) · [iPhone](#iphone) · [Features](#features) · [Privacy](#privacy)

</div>

![Summary: totals, short balances and unpaid charges](docs/screenshots/summary.jpg)

| Calendar | History |
| --- | --- |
| ![Monthly calendar with a logo on each billing date](docs/screenshots/calendar.jpg) | ![Payment history chart and cost by category](docs/screenshots/history.jpg) |

![Subscriptions, grouped into Shared and Personal](docs/screenshots/subscriptions.jpg)

<sub>The data in these screenshots is made up.</sub>

## Features

### Reminders and payments

- Reminders 7, 3 and 1 day before a charge and on the day itself. Pick which ones, and at what hour.
- Charges are grouped per card and date, with a **Mark as paid** button on the notification.
- Tick what you have paid. Ticked charges are no longer counted or reminded.
- Unticked charges from earlier months stay listed as **Overdue**. **Skip** the ones that were never charged; the balance does not move, and **Undo** brings it back.

### Money

- Give a payment method a balance and the app warns when it will not cover the next 30 days. The balance goes down as you tick charges.
- The menu bar shows what each card needs for the next 7 days.
- Monthly and yearly totals in one default currency. Other currencies are converted automatically.
- A monthly budget, and a periodic **Still using these?** check.

### Overview

- Summary page with a greeting, totals, warnings and unpaid charges.
- Monthly calendar with each service on its billing date.
- History per month as a bar, line or area chart over 6 or 12 months.
- Cost by category, as bars or a donut.
- Desktop widget with the next charges and what to set aside this week.

### Shared accounts

- Split a bill evenly or with custom amounts, track who has paid you, and copy a reminder message.
- Or mark that you chip in on someone else's account, and who you pay.
- Totals count only your share.

### Entries

- Recurring, fixed-term (a set number of payments) and one-time.
- Free trials become active subscriptions once they end.
- Pick a common service or type your own, with your own logo if you like.
- Several accounts of one service can be told apart with a label.
- Visa or Mastercard mark on a payment method.
- Delete several entries at once.

### Safety and data

- Undo a deletion, or restore it from **Recently deleted** for 30 days.
- An automatic backup once a day. The last 7 are kept.
- Back up and restore everything as one JSON file, settings and your own logos included.
- CSV import and export.
- Optional one-way sync to a calendar (iCloud, Google, Outlook).
- Indonesian and English.

## Install

For the Mac. For the phone, see [iPhone](#iphone).

Requires **macOS 14 or later**, on Apple silicon or Intel.

1. Download [SubscriptionManager.dmg](https://github.com/masagussetyop/Subscription-Manager-Apps/releases/latest/download/SubscriptionManager.dmg).
2. Open it and drag **Subscription Manager** into **Applications**.
3. Open the app. macOS blocks it the first time, because it is not notarized by Apple.
4. Go to **System Settings > Privacy & Security**, scroll down and choose **Open Anyway**.
5. Allow notifications when asked. If you missed it: **System Settings > Notifications > Subscription Manager**.

Only do step 4 for a copy downloaded from this repository or its website.

### First steps

1. The app starts in Indonesian. To switch: **Pengaturan > Bahasa > English**.
2. Add a payment method under **Payment Methods**. A nickname is enough; a balance is optional.
3. Add subscriptions under **Subscriptions**, or click a date in **Calendar**.
4. In **Settings**, choose when to be reminded and turn on **Open at login**.
5. For the widget, right-click the desktop and choose **Edit Widgets**.

### Update

Download the latest DMG and replace the app. Your data is kept outside it.

### Uninstall

Turn off **Open at login** in Settings, quit the app from its menu bar icon and move it to the Trash. To remove your data too, delete `~/Library/Application Support/SubscriptionManager`. This cannot be undone, so save a backup first if you might want it.

## iPhone

An iPhone version (iOS 17 or later) is built from source; there is no download.

1. Create `iOS/Local.xcconfig` (git ignores it) with your team, found in Xcode under **Settings > Accounts**:

   ```
   DEVELOPMENT_TEAM = ABCDE12345
   ```

2. Open `iOS/SubscriptionManager.xcodeproj` in Xcode. If it says the bundle identifier is taken, add `APP_ID = com.yourname.subscriptions` to the same file.
3. Connect the iPhone, choose it as the destination and press **Run**.
4. On the iPhone, turn on **Developer Mode** and trust your developer profile when asked.

With a free Apple ID the app stops opening after 7 days. Run it again from Xcode; your data stays.

The two apps do not sync. To move data, send a backup from one (**Settings > Data** on the Mac, **More > Data** on the iPhone), for example over AirDrop, and restore it on the other. Restoring adds and updates, it never deletes.

In the Shortcuts app, **Due in 7 days** and **Monthly cost** read your totals without changing anything. With Siri, say "What is due in Subscriptions" (the phrases are English).

For the widget, touch and hold the Home Screen, choose **Edit > Add Widget** and pick **Subscriptions**. Calendar sync is under **More > Settings**.

## Web (beta)

[Try it here](https://subscription-manager-mac.vercel.app/app/). `site/app` is a web version for Windows, Android, iPhone or any browser. It can be installed to the home screen and works offline.

- Your data stays in the browser. No account, no server. Clearing site data removes it, so save a backup now and then.
- It reads and writes the same backup file as the Mac app. Importing on the web **replaces** what is there; restoring on the Mac adds and updates.
- It has subscriptions, payment methods, the calendar, paid ticks, Skip and `.ics` export. It does not have reminders, charts, CSV import, logo download, or editing how a shared bill is split (your share is still counted).

Run it locally, then open http://127.0.0.1:8765/app/:

```bash
python3 -m http.server 8765 --bind 127.0.0.1 --directory site
```

Tests: `node --test web-tests/*.test.mjs`. Billing rules are checked against reference data made by the Swift code (`UPDATE_WEB_FIXTURES=1 swift test`).

## Import from a spreadsheet

Export your sheet as CSV, then use **Settings > Import CSV**. You can match the columns and preview the result before anything is added. These headers are recognised automatically:

| Column | Accepted headers | Example |
| --- | --- | --- |
| Name | `nama`, `name` | `Netflix` |
| Price | `harga`, `price`, `amount` | `Rp 186.000` |
| Next date | `tanggal`, `date`, `jatuh tempo` | `05/01/2027` |
| Cycle | `siklus`, `cycle` | `bulanan`, `monthly`, `yearly`, `weekly` |
| Payment method | `metode`, `method`, `kartu` | `BCA Debit` |
| Category | `kategori`, `category` | `Entertainment` |

A sample is in [`samples/contoh.csv`](samples/contoh.csv).

## Privacy

Your data stays on your Mac and iPhone. No account, no server, no telemetry. Card numbers are never asked for.

| What | Where it goes | Can be turned off |
| --- | --- | --- |
| Subscriptions, payment methods, history | `~/Library/Application Support/SubscriptionManager` | Stays local |
| Logo lookup | Service, bank or wallet name sent to Apple's App Store search, not your nickname for a payment method | Yes |
| Exchange rates | Fetched from [Frankfurter](https://frankfurter.dev); none of your data is sent | Yes |
| Calendar sync | Service names and prices are written to the calendar account you pick | Off by default |

## Build from source

Requires Xcode with Swift 6.

```bash
git clone https://github.com/masagussetyop/Subscription-Manager-Apps.git
cd Subscription-Manager-Apps
```

| Command | Result |
| --- | --- |
| `swift test` | Runs the tests |
| `./scripts/build-app.sh` | `build/SubscriptionManager.app` for this Mac |
| `./scripts/make-dmg.sh` | `build/SubscriptionManager.dmg` for Apple silicon and Intel |

### Project layout

| Path | Contents |
| --- | --- |
| `Sources/SubscriptionCore` | Logic with no UI: billing dates, money, reminders, CSV |
| `Sources/SubscriptionManager` | The SwiftUI app, stored with SwiftData |
| `Sources/SubscriptionWidget` | The desktop widget |
| `iOS` | The iPhone app and its Xcode project; shares data and logic with the Mac app |
| `Tests` | Swift Testing suites for the app and the core |
| `site` | The website, one static page |
| `docs` | Screenshots and design notes (in Indonesian) |

No third-party packages.

### Website

To publish a change:

```bash
cd site && vercel deploy --prod
```

## Limitations

- No notifications while the Mac is off, and they can be missed while it sleeps.
- Only the next 64 reminders are scheduled. Open the app now and then to refresh them.
- Converted amounts are estimates; your card's rate may differ.
- Calendar sync is one way. Turning it off leaves the events already there; to remove them, set the destination to **Choose…** first.
- Not notarized by Apple, so the first launch needs **Open Anyway**.
- The iPhone app is installed from Xcode and does not sync with the Mac.

## Contributing

Issues and pull requests are welcome. Run `swift test` before opening one, and keep sample data made up.

## License

[MIT](LICENSE). The icons in `Resources/Logos/` come from the App Store and remain the property of their owners; the license does not cover them.
