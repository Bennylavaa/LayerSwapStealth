<p align="center">
  <img src="Media/icon.png" alt="LayerSwap Stealth icon" width="128">
</p>

<h1 align="center">LayerSwap Stealth</h1>

<p align="center">
  <b>Log in stealthed.</b> A small add-on for <b>LayerSwap</b> that keeps Host off across logins unless you turn it on yourself.
</p>

---

## Why

LayerSwap is built to turn **Host** back on at every login, even if you switched it off last session. If you don't want to be inviting strangers into your group, LayerSwap Stealth keeps you out of the host pool.

## What it does

- **First load:** the first time it loads on a character, it turns Host off right away, even after just a `/reload`.
- **Logged out with Host off:** about 2 seconds after your next login, it turns Host off again with LayerSwap's own `/ls off` command.
- **Logged out with Host on:** it leaves Host on. If you turn Host on with the panel button, the minimap menu or `/ls on`, it stays on until you turn it off.
- **`/reload`:** nothing changes. LayerSwap already keeps your Host setting across reloads.
- The setting is saved separately for each character.

LayerSwap's other features still work: swapping layers, seeing which layer you're on, the panel and the mini bar.

## One Swap button (WoW Forever)

LayerSwap won't ask for a swap while you're dead, a ghost, in combat or just out of it. Stealth's own Swap button works at those times and the rest of the time too.

- It shows where the swap is: asking, in the host's group, or waiting for the zone's swap limit.
- It shows how many of the zone's 10 swaps you've used, how many players heard you, and whether LayerSwap's Host is on or off.
- It follows LayerSwap's Auto leave setting and the leave time you picked there.
- Drag it anywhere. `/lss options` can move it, reset its place or turn it off.
- It fades to 15% after 30 seconds without use and comes back when you hover over it or swap. `/lss options` can turn that off.
- Prefer a minimap button? Tick **Use a minimap button instead** in `/lss options`, or type `/lss minimap`.
- `/lss swap` does the same as the button.
- LayerSwap's own buttons still work. While you're dead or in combat, its mini bar logo and swap key ask through Stealth.

## Requirements

- **LayerSwap** by Adam5288, installed and enabled. LayerSwap Stealth is a separate add-on by [Bennylavaa](https://github.com/Bennylavaa) and isn't made or supported by LayerSwap's author.
- WoW Classic Era / Season of Discovery, Classic Anniversary (Forever) or TBC Anniversary. It runs on the same game versions as LayerSwap.

## Installation

1. Download **`LayerSwapStealth-x.x.zip`** from the latest [**release**](https://github.com/Bennylavaa/LayerSwapStealth/releases/latest).
2. Extract it into your AddOns folder, for example:
   ```
   World of Warcraft\_classic_era_\Interface\AddOns\
   ```
3. Restart the game and enable **LayerSwap Stealth** in the AddOns list on the character select screen.

> If you use **Code → Download ZIP** instead, the folder extracts as `LayerSwapStealth-main` and contains repo files. Rename the folder to **`LayerSwapStealth`** or the game won't load it. The release zip doesn't have this problem.

The folder should end up like this:

```
Interface\AddOns\LayerSwapStealth\
├── LayerSwapStealth.toc
├── LayerSwapStealth.lua
└── Media\
    ├── icon.png
    ├── logo.tga
    └── state_*.tga

Interface\AddOns\!LayerSwapStealthLoader\
├── !LayerSwapStealthLoader.toc
└── Loader.lua
```

The `!LayerSwapStealthLoader` folder is needed to swap while dead or in combat on WoW Forever. The release zip has both folders; extract both into AddOns.

## When you log in

Because it uses LayerSwap's own command, LayerSwap prints its normal status line in chat when Host goes off, like this:

```
LayerSwap: you are on layer ... Hosting is OFF ...
```

That line means it worked.

## License

[MIT](LICENSE)
