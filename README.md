# Dungeon Hub

Auto farm for the wave dungeon game (place `85776757589518`), in the same menu style as the SPTS hub.

## Load

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Qryptic0/dungeon-hub/main/dungeon_hub.lua"))()
```

The repo is private, so the raw URL above only works with a token, or after making the repo public. You can also run the file from your executor's workspace.

## Features

- **Auto Farm**: clears rooms in order. It fights the current room (the first one whose exit barrier is still up), walks into the next room to spawn it, then goes to the boss. Walking uses pathfinding plus a character-sized obstacle check from the feet up, and switches to the planned route whenever it gets stuck.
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

Live result (Desert Temple, level 16-17): 21 kills in about 20 seconds, no deaths.

So this hub never moves your character by teleporting.
