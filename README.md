# SIM

Rime Valley and Ocean Floor automation for RPG Simulator.

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/AttackerDestiny/SIM/main/auto.lua"))()
```

Same script via loader file:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/AttackerDestiny/SIM/main/loader.lua"))()
```

## Files

- `auto.lua` — lobby UI, dungeon dispatcher, and Rime Valley engine. In the hub shows a draggable panel with toggles `Rime Valley` and `Ocean Floor` plus `Normal` / `Hardcore` mode buttons. Queues itself for the teleport and loads the selected dungeon engine in Raids.
- `ocean.lua` — Ocean Floor (`Leviathan`) engine: auto-fetched by `auto.lua` in Raids when Ocean Floor is selected. Safe-altitude orbit, short skill dives, red-telegraph detection, smart buff/damage skill ordering, auto skill range from module `Range` + target hitbox, statue phase handling, instant retry.
- `bypass.lua` — standalone WalkSpeed / Noclip / CFrame tween test module (F6 speed, F7 noclip).
- `loader.lua` — one-line HTTP loader.

## Lobby UI (hub place `2990100290`)

- **Rime Valley** toggle — auto-joins Rime Valley in the selected mode.
- **Ocean Floor** toggle — auto-joins Ocean Floor in the selected mode.
- **Normal / Hardcore** — selects the third `raidEvent` hardcore flag (`false` / `true`).
- Toggles are radio-style: enabling one joins it; tapping the active toggle stops retrying. Changing mode while a toggle is on re-queues and joins with the new mode.
- Draggable from the header (mouse + touch), `x` or F8 closes the UI.

## Status HUD (Raids place)

- Draggable panel (mouse on desktop, touch on Android) built on `gethui()` with `PlayerGui` fallback.
- Rime Valley: uptime, win attempts, wins, Rime Coins (`WINTER2026`), Rime Coins/hour, round, HP.
- Ocean Floor: uptime, win attempts, wins, Rime Coins, Rime Coins/hour, boss/statue HP %, round, HP, deaths, mode.
- `x` button or **F8** stops the script.
- On small Android viewports the panel scales itself down to fit Arceus X screens.

## Behaviour

- Run in the RPG Simulator hub to choose the dungeon and mode, or run directly in the Raids place (auto-detects Ocean Floor when Leviathan is present, otherwise Rime Valley).
- Hub fires `raidEvent:FireServer("Raid", dungeon, hardcore)`, queues itself for the teleport, and automatically continues in the Raids place.
- Rime Valley: fights `True Frost Dragon`, dodges Cast/Volley attacks, breaks FrostCrystal targets, collects heal/StarBlessing orbs, hovers unanchored with a vertical BodyVelocity, instant `RestartNow` retry.
- Ocean Floor: fights `Leviathan` at safe altitude, holds support buffs so `Calamity Shout` / `Enraged Havoc` are cast right before the damage skill for maximum boosted hits, pre-dives before the damage cooldown finishes, and fires the remote the instant cooldown reaches zero. Dive picks the clearest of 24 angles around the boss without waiting, locks position for a ping-adaptive settle (`ping + 0.12s`, clamped `0.18–0.30s`), fires from a stationary locked spot, then freezes briefly while aimed at the boss; `qAttempts/qHits/qMisses` telemetry tracks the landing rate. `Enraged Havoc` only casts above the server's 20.5% HP requirement; emergency retreat climbs to safe altitude if HP drops below 15% and resumes only after healing past 24% with Enrage expired, so hits never turn into a death. Prioritises the three `Statue` phase mobs at 50% boss HP. Skill classification uses `Support`, `HPLoss`, `Range`, and `Duration` from `Shared.Skills.Basic`. Skills and M1 Slash are fired through the game's own `attack` RemoteEvent instead of simulated keys so Arceus X / Android can cast reliably.
- Rime Valley: desktop uses VIM input; Arceus X / mobile executors use the same direct `attack:FireServer("Skill", ...)` / `Slash` remote path with VIM fallback.
- Android / Arceus X: `gethui`, `queue_on_teleport`, `firesignal`, native key/mouse, remote skill input, and VIM paths all have guarded fallbacks.
- Stops with **F8** on desktop or the HUD `x` button on touch devices.
