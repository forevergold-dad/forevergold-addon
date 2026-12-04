# Forever Gold addon

Auction house prices for **WoW Forever**, from [forevergold.dad](https://forevergold.dad).

The addon scans your auction house while you play and shows AH prices for your own realm type and faction right in
your item tooltips. Every scan you send keeps prices fresh for everyone on your realm type, especially RP and
RP-PvP realms, which other tools barely cover.

## What it does

- When you open the auction house, it asks the game for the full auction list (at most once every 15 minutes, a
  game limit) and reads it a little at a time, so the game never freezes.
- For each item it keeps: lowest unit buyout, a typical price (the cheapest 20% of copies on sale), quantity listed
  and number of auctions. Plus the market it came from: region (EU/US), realm type (Normal, PvP, RP, RP-PvP),
  faction or neutral AH, and the realm's server number from the game.
- When you open a vendor, it notes what the vendor sells for gold: item, price, stack size and limited stock. Forever's
  vendors don't always match the game files, so this keeps vendor prices on the site true to the game. Only the
  vendor's NPC number is kept, nothing about you.
- When you sell items to a vendor, it notes what the vendor actually paid you for each one (from the buyback tab), so
  the site can check its vendor sell prices against what Forever's servers really pay.
- A small panel next to the AH window shows the scan progress.
- AH selling helper: at the auction house, a second panel suggests items to sell one by one, with a price just under
  the cheapest other seller (dumped auctions below a floor are ignored). Nothing is ever posted without your click or
  key press (the game requires one per auction). `/fg vente off` turns it off, `/fg marge N` sets the minimum margin
  over the vendor price.
- Item tooltips show the AH price for your market: from your own latest scan when you have one (less than 3 days old),
  otherwise from forevergold.dad, with how fast it sells and the vendor price.

## What it never does

- It never posts, buys, bids on or cancels anything.
- It never reads seller names, your character names, your gold or anything about your account.
- It never connects to the internet (WoW addons can't). Scans are saved by the game in
  `WTF\Account\<ACCOUNT>\SavedVariables\ForeverGold.lua` when you `/reload` or log out, and only leave your PC if
  you send that file yourself, on [forevergold.dad/scan](https://forevergold.dad/scan) or with the one-line install below.

You can check all of this: the whole addon is in this repository, a few hundred lines of plain Lua.

## Install

- **One line (Windows PowerShell):** `irm https://forevergold.dad/api/scans/install.ps1 | iex`
  ([read the script first](install.ps1)). It finds your WoW Forever folder, installs the addon (or updates it when a
  new version is out) and sends your scans, nothing else. Run it again after playing to send your new scans.
- **By hand:** download the addon on [forevergold.dad/scan](https://forevergold.dad/scan) and unzip it into
  `World of Warcraft\_forever_\Interface\AddOns`. Send your scans on the same page.

In game: `/fg` shows your market, your last scan and the date of the prices. An auction house you scanned less than
4 hours ago isn't scanned again on its own; `/fg scan` scans it again right away (still once every 15 minutes at most).

## Licence

MIT, see [LICENSE](LICENSE).
