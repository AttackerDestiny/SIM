# SIM

Rime Valley automation for RPG Simulator.

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/AttackerDestiny/SIM/main/auto.lua"))()
```

Same script via loader file:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/AttackerDestiny/SIM/main/loader.lua"))()
```

## Files

- `auto.lua` — hub auto-join for Rime Valley, queue-on-teleport reload, boss fight automation, hazard dodging, hover/noclip movement, heal orb pickup, instant `RestartNow` retry, kill aura, super optimization pass.
- `bypass.lua` — standalone WalkSpeed / Noclip / CFrame tween test module (F6 speed, F7 noclip).
- `loader.lua` — one-line HTTP loader.

## Status HUD

- Draggable panel (mouse on desktop, touch on Android) built on `gethui()` with `PlayerGui` fallback.
- Shows uptime, win attempts, wins, current Rime Coins (`WINTER2026`), Rime Coins/hour for the session, round, and HP.
- `x` button or **F8** stops the script.
- On small Android viewports the panel scales itself down to fit Arceus X screens.

## Behaviour

- Run in the RPG Simulator hub or directly in the Raids place.
- In the hub it fires `raidEvent:FireServer("Raid", "Rime Valley", false)`, queues itself for the teleport, and automatically continues in the Raids place.
- In the Raids place it fights `True Frost Dragon`, dodges Cast/Volley attacks, breaks FrostCrystal phase targets, collects NatureBlessing heal orbs, immediately retries rounds on Victory/Failed, and stays alive through post-Victory transition.
- Android / Arceus X: `gethui`, `queue_on_teleport`, `firesignal`, native key/mouse, and VIM paths all have guarded fallbacks.
- Stops with **F8** on desktop or the HUD `x` button on touch devices.
