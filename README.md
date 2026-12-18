# Dungeon Hub

Auto farm for the wave dungeon game (place `85776757589518`), in the same menu style as the SPTS hub.

## Load

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/dungeon-hub/main/dungeon_hub.lua"))()
```

The repo is private, so the raw URL above only works with a token, or after making the repo public. You can also run the file from your executor's workspace.

## Features

- **Auto Farm**: walks to the nearest enemy with pathfinding (routes around walls, jumps when stuck), attacks, and stays on one target until it dies.
- **Use Abilities**: casts Q and E the moment they are off cooldown, using the same calls as the game's own keys.
- **Swing Speed**: 2, 3, 5 or 8 swings per second (default 3).
- **Survival**: walks away from enemies below a set HP and comes back once healed.
- **Dungeon**: Auto Start, Auto Ready and Auto Replay (the game's own replay setting).
- **Stats**: kills, deaths, gold and XP per hour.
- Settings are saved to `DungeonHub/config.json`. RightShift hides the menu.

## What we learned about the anti-cheat (2026-12-18)

| Action | Result |
|---|---|
| Teleporting next to enemies | **Kicked** ("Kicked by anti-cheat") |
| Walking + 3, 5, 8 swings/s | No kick |
| Casting a spell during its cooldown | Ignored by the server (cooldowns are server-side) |
| Fake damage / targets | Not possible: attacks and spells send no arguments |

So this hub never moves your character by teleporting.
