# Changelog

## 0.4.8
- Stacks in tooltips: the unit price on the AH and vendor lines ("each"), and a grey line below with the price of
  the whole stack, like Goldmind.

## 0.4.7
- Sell speed shown as three small bars (green: sells fast, yellow: slowly, red: rarely, grey: unknown). Hover them in
  the selling panel, or hold Shift on an item tooltip, to read it in words.

## 0.4.6
- Prices show the game's gold, silver and copper coin icons instead of g/s/c letters, without empty parts.

## 0.4.5
- AH selling helper: uses your own scan's price when it's less than 2 hours old; otherwise asks the AH live, waits
  while the AH is busy (during the full scan), asks again, and takes a late answer. Fixes "no known price" on items
  with thousands on sale (commodities not recognised yet were searched the wrong way).
- Tooltips redone: two short lines with icons (AH price with a coloured sell-speed dot and the age of the price,
  vendor price).
- Prices follow you when you walk into a neutral auction house.
- The installer now downloads the prices of every market (EU and US, all realm types and factions, about 0.4 MB):
  a new player sees prices in tooltips before their first scan, and so does an alt on another realm.
- Near a neutral auction house (Booty Bay, Gadgetzan, Everlook), the site's prices for your faction are used.

## 0.4.4
- When an update adds new files, the installer and the addon now tell you to restart the game: WoW only lists an
  addon's files at startup, so /reload can't load them ("Error loading ...VenteHV.lua").

## 0.4.3
- Scans now carry the addon's real version (it was stuck at 0.4.0).
- All code comments are in English.

## 0.4.2
- An auction house you scanned less than 4 hours ago is no longer scanned again every time you open it.
- New `/fg scan` command: scan the auction house again right away (still once every 15 minutes at most, a game limit).

## 0.4.1
- Notes what vendors actually pay when you sell to them (from the buyback tab), so the site can check its vendor sell
  prices against Forever's servers.
- Installer: clear message when your saved file has no auction house scan yet, and a count of vendor prices sent.

## 0.4.0
- AH selling helper: a panel at the auction house suggests items to sell one by one, priced from your own scan.
  Follows RottenPlanner's decisions when it's installed. `/fg vente on|off`, `/fg marge N`, key bindings.

## 0.3.1
- Tooltip prices come from your own latest scan first (what you'll really find at your AH), then from forevergold.dad.
- The installer downloads the site's prices for your markets.

## 0.3.0
- Notes what vendors sell for gold (item, price, stack, limited stock), so the site shows Forever's real vendor prices.

## 0.2.6
- A single 15-minute wait between scans for the whole account, whatever the realm (the game enforces it that way).

## 0.2.5
- Fixed a tooltip error on the Forever client (uses C_Item.GetItemInfo).

## 0.2.4
- The game's refusal of a scan is detected after 45 seconds and shown in the panel.

## 0.2.3
- Reads the whole auction list, which the server sends in chunks (0.2.2 stopped after the first chunk).

## 0.2.2
- The scan request is watched every second; panel layout fixes.

## 0.2.0
- Panel next to the AH window: market, status, progress bar, scan done.

## 0.1.0
- First version: full auction house scan (RP markets included) and prices in item tooltips.
