# XPLog

Tiny WoW addon that saves an XP snapshot every time you log in, `/reload`, level up or log out:
level, XP, XP needed, rested XP, XP from completed quests not yet turned in, `/played` and zone.

Snapshots go to a per-character SavedVariables file, so alts stay separate:
`WTF/Account/<account>/<realm>/<character>/SavedVariables/XPLog.lua`

`/xplog` adds a manual snapshot (written to disk on the next `/reload`).

Built for WoW Forever; the TOC lists modern, Classic and Forever interface versions.

## Install
Copy this folder to `Interface/AddOns/XPLog` and restart the game.
