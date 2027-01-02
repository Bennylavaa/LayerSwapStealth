# LayerSwap Stealth

## v1.2.5 (2027-01-01)

- **The Swap button fades when idle.** After 30 seconds without use it fades to 15%. Hover over it or start a swap and it's back to full. It never fades during a swap. Untick **Fade the button when it's idle** in `/lss options` to keep it solid. The minimap button doesn't fade.

## v1.2.4 (2026-12-30)

Checked with LayerSwap 1.14.93.

- **Minimap button.** Prefer something smaller? Tick **Use a minimap button instead** in `/lss options`, or type `/lss minimap`. It replaces the big Swap button and does the same things: click to swap, stop or leave the group, hover for the details, right-click for options. Its icon changes with the swap and turns amber when you need to do something.
- **Tells you when the group ends too soon.** If the host leaves before the game moves you, Stealth now says so in chat instead of just going back to **Swap layer**. Hosts can do this with LayerSwap's new "Leave guests who stay" option, which leaves after 10 seconds.

## v1.2.3 (2026-12-28)

Updated for LayerSwap 1.14.92.

- **More on the Swap button.** A second line shows what's going on: how many players were asked and heard you, when to accept an invite, the countdown to leaving the group, whether your layer still needs reading, and whether LayerSwap's Host is on or off. The tooltip has the details.
- **Follows LayerSwap's Auto leave every time.** With Auto leave off, Stealth now stays in the host's group even when the swap didn't move you. Click **Leave group** when you're ready.
- **Uses your leave time.** Stealth leaves the group after the number of seconds you picked in LayerSwap's options (3.5 unless you changed it) instead of always 6.
- **More patience with slow swaps.** Stealth waits up to 30 seconds for the game to move you, up from 15, and 12 seconds instead of 6 when the host looks to be on your layer.

## v1.2.2 (2026-12-26)

- **Stealth has its own Swap button.** One button for every swap, whether you're alive, dead or in combat. LayerSwap 1.14.91 changed its panel so Stealth no longer worked from the panel's Swap button.
- **It shows where the swap is:** Swap layer, Cancel swap, Stop asking, Leave group, or how long to wait when the zone's swaps are used up, each with its own icon. It hides in instances.
- **It counts your swaps.** The button shows how many of the zone's 10 swaps you've used in the last hour, like `3/10`, and its tooltip shows when the next one comes back. Swaps made with LayerSwap's own button are included.
- **Put it where you like.** Drag it anywhere; its place is saved per character. `/lss options` can move it, reset its place or turn it off.
- `/lss swap` now works while you're alive and out of combat too.
- LayerSwap's own panel, mini bar logo and swap key still work. While you're dead or in combat, the mini bar logo and swap key ask through Stealth, as before.
- A host's group is recognised even when its invite wasn't, so Stealth still leaves it for you after the swap.

## v1.2.1 (2026-12-21)

Checked with LayerSwap 1.14.88. No changes were needed.

## v1.2.0 (2026-12-14)

- **New logo.** LayerSwap Stealth has its own icon now: three stacked layers inside two circling swap arrows, with the top layer drawn as a dashed ghost and a moon in the corner. It replaces the old one, which was based on LayerSwap's logo.
- **Rewritten internals.** The settings page, zone lookup, layer reading, player search and swap counting were rewritten from scratch. They work as before.
- **Settings page.** It has a new layout with section dividers. Your settings are kept.
- **Searches every class.** Paladins and shamans are no longer skipped for one faction, since both factions have them on WoW Forever, so swaps while dead or in combat reach more hosts.
- Stealth's own swap count starts fresh with this update. LayerSwap's count is still read, so a used-up zone is still respected.

## v1.1.9 (2026-12-10)

Updated for LayerSwap 1.14.81.

- **Your greeting after a swap.** If you've written a greeting in LayerSwap's new "Greeting after a swap" option, Stealth now says it once in the host's group when a swap while dead or in combat works, as LayerSwap does after its own swaps. Leave LayerSwap's field empty and nothing is said.

## v1.1.8 (2026-12-08)

- **The Loader installs as its own add-on, for real this time.** v1.1.7 still put the **LayerSwap Stealth Loader** inside the LayerSwapStealth folder, where the game can't load it. It now sits next to LayerSwapStealth in AddOns. After updating, **restart the game** (a `/reload` doesn't find new add-ons), check that "LayerSwap Stealth Loader" is enabled in the AddOns list, and swapping while dead or in combat works again.

## v1.1.7 (2026-12-08)

- **The Loader really is in the download now.** In v1.1.6 the **LayerSwap Stealth Loader** (`!LayerSwapStealthLoader`) ended up inside the LayerSwapStealth folder, where the game doesn't load it, so swapping while dead or in combat still said "LayerSwap blocked the request". It now installs as its own folder next to LayerSwapStealth. Update, check that the Loader is enabled in the AddOns list, and `/reload`. You can delete any `LayerSwapStealth\LayerSwapStealth` folder an older version left behind.

## v1.1.6 (2026-12-08)

Updated for LayerSwap 1.14.80.

- **LayerSwap's Swap button works after a Stealth swap.** LayerSwap 1.14.79 won't swap while another addon has changed its saved data, and Stealth used to add its swaps to LayerSwap's own swap count, which could leave LayerSwap's Swap button doing nothing until a `/reload`. Stealth now keeps its swaps in its own count and only reads LayerSwap's. It still waits when the two together use up a zone, but LayerSwap's button and mini bar no longer include Stealth's swaps in their "swaps left".
- **The Loader is in the download now.** v1.1.4 and v1.1.5 needed the **LayerSwap Stealth Loader** (`!LayerSwapStealthLoader`) to swap while dead or in combat, but it was missing from their download, so every request said "LayerSwap blocked the request". It now comes with LayerSwap Stealth and installs next to it as its own folder. Update, check that the Loader is enabled in the AddOns list, and `/reload`.
- The blocked message now says to update LayerSwap Stealth to get the Loader.

## v1.1.5 (2026-12-07)

Updated for LayerSwap 1.14.77.

- **More invites from your own layer turned away.** In a crowded zone, a swap while dead or in combat now turns away up to 10 invites from hosts on your own layer in one request, where it was 5, as LayerSwap now does. The invite left for you to accept is more often one that moves you.
- **Why the game moved you back.** If the game puts you back on your old layer when you leave the host's group, Stealth now says why, as LayerSwap's new box does: your preferred language and region (Options - Languages and Social) aren't the ones most players around you use. Turning off Auto leave in LayerSwap's options keeps you in the host's group, and on the new layer. That host is still skipped for 10 minutes.

## v1.1.4 (2026-12-05)

Updated for LayerSwap 1.14.72.

- **Swapping while dead or in combat works again.** LayerSwap 1.14.72 stopped other addons' messages going out under its name, which stopped every Stealth request. A small new folder, **LayerSwap Stealth Loader** (`!LayerSwapStealthLoader`), loads before LayerSwap so Stealth can still send them. Keep both folders installed and enabled. If a request is blocked anyway, Stealth says why instead of "the game held back every request".
- **Heads-up when you're dead.** A host on LayerSwap 1.14.72 or newer won't invite you again for 24 hours after you join it dead or as a ghost. Stealth tells you this the first time you ask while dead. Swaps in combat aren't affected.

## v1.1.3 (2026-12-04)

Updated for LayerSwap 1.14.71.

- **No wait after a refused swap.** If the game doesn't move you and fewer than 10 swaps are counted in the zone, Stealth no longer holds the zone. That host is skipped for 10 minutes and you can press Swap layer again straight away, as LayerSwap now does. This replaces v1.1.2's 15-minute short wait and one free retry, and any short wait already saved is ignored.
- With 10 swaps counted, a refusal still means the zone is used up for an hour from the last swap.

## v1.1.2 (2026-12-03)

Updated for LayerSwap 1.14.69.

- **Finds more players.** The game ignores the class filter on a player search, so each new search now names the class in the search text, as LayerSwap does. Every press finds a different set of players.
- **Shorter wait after a refused swap.** If the game refuses a swap and fewer than 10 swaps are counted in the zone, Stealth now waits 15 minutes instead of up to an hour, and LayerSwap shows it as a short wait, not a used-up zone. This matches how LayerSwap now counts it.
- **One free retry.** When a host stays on its layer and the game just doesn't move you, that isn't always the swap limit: the game also does it when it pulls you back to your guild's layer, or when a move is slow. With fewer than 10 swaps counted, the first time this happens in a zone Stealth skips that host for 10 minutes and holds nothing, so your next press tries another host. A second time within 15 minutes starts the short wait. If the game pulls the host over to you instead, the wait starts at once, since that's a clear sign of the limit.
- **Clearer messages.** A short wait now says "the game didn't move you here" with its time left, instead of calling the zone used up, and the Swap button's tooltip during a wait explains which one it is.
- Leaves the host's group 6 seconds after the move, matching LayerSwap's Auto leave.

## v1.1.1 (2026-12-02)

- **Uses LayerSwap's own Swap button.** No separate Stealth button any more. While you're dead or in combat, just use LayerSwap's Swap button as usual: the panel button, the mini bar logo or your swap key. `/lss swap` works too. The rest of the time, LayerSwap's button works exactly as before.
- **Hosts on your own layer** are handled as LayerSwap handles them: an invite the game marks as coming from your own layer is declined, since joining wouldn't move you. After 3 in a row Stealth says most players in the zone share your layer, and after 5 in one ask it leaves the next invite to you.
- **Leaves a group that won't move you.** If the host turns out to be on your own layer, or the game doesn't move you within 15 seconds, Stealth leaves the group and tells you why.
- **Counts toward the zone's swap limit.** The game allows about 10 swaps an hour in each zone. Stealth's swaps go into the same count LayerSwap shows on its Swap button, panel and mini bar, so the "swaps left" and "Wait" timers stay right, and Stealth waits too when a zone is used up. A swap the game refuses (no move, or the host pulled to you instead) is counted the way LayerSwap counts it.
- **Skips hosts whose swap didn't hold.** If the game moves you back to your old layer right after a swap, that host isn't asked again for 10 minutes.
- **Leaves the host's group reliably.** Leaving after the move now works with WoW Forever surnames too.
- The "hide the swap button" setting is gone, since there's no separate button to hide.
- If LayerSwapWhileDead is also installed, Stealth's settings page has a button that turns it off and reloads.

## v1.1.0 (2026-11-30)

- **Swap while dead or in combat (WoW Forever).** LayerSwap won't ask for a swap while you're dead, a ghost, in combat or for 6 seconds after it, so Stealth now asks for you. A Stealth button appears beside LayerSwap's mini bar and under its panel only while LayerSwap can't swap; `/lss swap` does the same and can go in a macro. Stealth reads your layer, finds players in your zone and sends them LayerSwap's usual request, so hosts answer it as normal. Accept the invite and Stealth leaves the host's group once you've moved, unless LayerSwap's Auto leave is off. An invite the game marks as coming from your own layer is declined, as LayerSwap does.
- **Settings page reorganised.** Options → AddOns → LayerSwap Stealth now has a Host section and a Swapping section, plus a switch to hide the swap button.
- If LayerSwapWhileDead is also installed, Stealth tells you to turn it off so you don't get two buttons asking twice.

## v1.0.7 (2026-11-29)

- **Host stays off after a swap.** LayerSwap 1.14.62 turns Host on for 4 minutes after a swap if it was off. Stealth now turns it straight back off. There's a new setting, "Keep Host off after a swap" (on to start), to allow it again. No LayerSwap patch needed.

## v1.0.6 (2026-11-23)

- **Quieter login.** LayerSwap's full status (several lines on Forever) is no longer printed when Stealth turns Host off. You get one line instead: `Host kept off.`
- **Tells you if it fails.** If Host is still on after Stealth tries to turn it off, for example because a LayerSwap update changed something, it says so in chat.
- **New `/lss` command.** `/lss` shows whether Stealth is active and whether Host is on. `/lss pause` stops Stealth on this character, and `/lss resume` starts it again.
- **Settings page.** Stealth now has its own page under Options → AddOns (or `/lss options`). It has switches to keep Host off at login and to keep the login quiet, shows whether Host is on right now, and has a button to turn Host on or off.
- **Swap while dead / in combat (WoW Forever).** Two new settings lift LayerSwap's Forever-only rules against asking for a swap while dead or in combat. They need a small patch to LayerSwap: run `tools\patch-layerswap.ps1` once, and again after every LayerSwap update. The settings page shows whether the patch is in place, and Stealth warns at login if a setting is on but the patch is gone.
- LayerSwap is now listed as a required dependency on CurseForge, so the CurseForge app installs it too.

## v1.0.5 (2026-11-21)

- **Remembers your Host setting.** If you log out with Host on, it stays on at your next login. If you log out with Host off, Stealth turns it off again when you log in.
- **Off from the first load.** The first time Stealth loads on a character, it turns Host off right away, even after just a `/reload`, so a fresh install takes effect without a relog.
- The setting is saved separately for each character.

## v1.0.4 (2026-11-21)

- Removed the bypass for LayerSwap's 4-minute Host lock after a swap. LayerSwap 1.14.34 removed the lock itself, so it's no longer needed.

## v1.0.3

- LayerSwap's 4-minute Host lock after a swap is cleared as soon as it starts.

## v1.0.2 (2026-11-12)

- First release on CurseForge.
- Turns LayerSwap's Host off at every login.
