# MissileMode

One Luau camera controller for FastRocket and MultiRocket. Starts off. Use it in place of the two separate camera scripts.

## Controls

Press **G** on foot to arm the mode, then equip either launcher and fire. Press **G** again to turn it off. While seated, G stays available for vehicle controls.

| Input | Action |
| --- | --- |
| Mouse | Steer |
| U | Hold to boost to 400 studs/s |
| K | Hold for precision at 45 studs/s |
| L | Toggle position hold |
| End | Leave this flight and keep the mode armed |

Cruise speed is 135 studs/s. MultiRocket defaults to a horizontal line. Set HORIZONTAL to false in the source for the vertical stack.

## Setup

Use MissileMode.luau as a LocalScript in StarterPlayerScripts in your own experience. The optional loader below requires an environment that supports both game:HttpGet and loadstring. It executes the current main branch.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/dvtixfr-rgb/MissileMode/main/MissileMode.luau"))()
```

The controller expects an equipped FastRocket or MultiRocket with a Handle and projectiles at Workspace.Debris.Explosives.Rocket. It checks launch timing, direction, initial speed and local physics response. Supply a ShooterUserId attribute when available for stronger attribution. This client script does not assign network ownership or change damage rules.
