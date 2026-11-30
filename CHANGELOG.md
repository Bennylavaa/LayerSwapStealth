# LayerSwap Stealth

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
