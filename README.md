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
- A small panel next to the AH window shows the scan progress.
- Item tooltips show the AH price for your market (with how fast it sells) and the vendor price.

## What it never does

- It never posts, buys, bids on or cancels anything.
- It never reads seller names, your character names, your gold or anything about your account.
- It never connects to the internet (WoW addons can't). Scans are saved by the game in
  `WTF\Account\<ACCOUNT>\SavedVariables\ForeverGold.lua` when you `/reload` or log out, and only leave your PC if
  you send that file yourself, on forevergold.dad or with the one-line install below.

You can check all of this: the whole addon is in this repository, a few hundred lines of plain Lua.

## Install

The addon is being tested and isn't released yet. When it is, [forevergold.dad](https://forevergold.dad) will have a
download button and a one-line install for Windows PowerShell ([install.ps1](install.ps1): it finds your WoW Forever
folder, installs or updates the addon and sends your scans, nothing else).

To try it now: download this repository (**Code → Download ZIP**), unzip it, rename the folder to `ForeverGold` and
put it in `World of Warcraft\_forever_\Interface\AddOns`.

In game: `/fg` shows your market, your last scan and the date of the prices.

## Licence

MIT, see [LICENSE](LICENSE).
