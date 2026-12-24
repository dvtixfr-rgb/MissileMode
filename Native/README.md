# Eclipse projectiles

This package belongs in the game project. The existing master loader runs on one client and cannot install server code. The package deliberately leaves the loader and control bindings alone.

## Wire it into the launcher

The included Rojo project maps two scripts. Merge the two mappings into the game's existing project, preserving its other services. The equivalent Roblox locations are listed below.

| File | Destination |
| --- | --- |
| EclipseProjectiles.luau | ServerScriptService / EclipseProjectiles (ModuleScript) |
| EclipseImpact.client.luau | StarterPlayer / StarterPlayerScripts / EclipseImpact (LocalScript) |

Require the module once at server startup. It creates a single server-to-client RemoteEvent called `EclipseImpactV1` under ReplicatedStorage. Keep one copy of the receiver in each client.

Call the adapter below at the point where the existing **server** launcher has authorized a shot, checked ammo and cooldown, and created or released a rocket. Use the same function for manual flight and H deployment. The adapter is an integration example because this repository does not include the original server launcher or damage handler.

```luau
local Flight = require(game:GetService("ServerScriptService"):WaitForChild("EclipseProjectiles"))

local function release(owner, rocket, initialDirection, launcherJeep, approvedTarget, applyImpact)
    return Flight.launch(rocket, {
        owner = owner,
        direction = initialDirection,
        vehicle = launcherJeep, -- optional, only this launcher's vehicle
        target = approvedTarget, -- nil in manual mode
        radius = 0.65, -- sweep radius in studs
        onHit = function(shooter, hit, id)
            -- Existing server damage/credit callback, without a second explosion visual.
            applyImpact(shooter, hit.Instance, hit.Position, hit.Normal, id)
        end,
    })
end
```

Use a fresh, standalone server-created BasePart in Workspace, clear of walls and detached from the rack. Keep the real mesh and trail. The forward axis is -Z. Pass an optional rotation-only CFrame as `rotation` for a different mesh orientation. The module takes over movement, expiry, collision and removal on successful launch. Disable the old movers, lifetime timers, touch handlers and local flight controller for these parts. Old scripts that destroy or steer the same part can cut a flight short. The part is anchored and moved by the server, with a swept sphere test for each segment. Rocket-to-rocket collisions are excluded. Spawn overlap is not detected by the sweep.

- **Manual** — Pass nil for the target. Keep the returned handle on the server and call `handle:aim(direction)` with validated aim input from that shot's owner. The method returns false for invalid directions, ended flights and guided shots.
- **H** — Pass a Player selected and authorized by the existing server game rules. One active assignment per owner and opponent is allowed. If launch returns `nil, reason`, leave the unused part in the rack and do not spend it. Green, Desert, Cave, Jungle and Snow teams are recognized. A target leaving, dying, becoming neutral or joining the owner's team cancels its flight.
- **Lifecycle** — Keep the handles of the current round. Call `handle:cancel()` on round end or recall. The optional `onEnd(reason, id)` runs on retirement. Give the module sole responsibility for the projectile once accepted. Damage and scoring stay in the server's `onHit` callback. The hit record survives destruction of the projectile. There is no client-supplied hit, victim, position or damage message.

## Impact behavior

A contact consumes the shot once. The server sends the flight ID and world position before removing the part, then defers gameplay callbacks. Each listening client creates one native visual Explosion, including when the projectile has already disappeared locally. The effect adds no pressure, joint destruction or craters. A shooter-side callback failure cannot suppress the broadcast. Cancellation, expiry, external removal and team invalidation do not generate impacts.

Clients can receive the event at slightly different times. Neither the visual event nor the current loader can guarantee that distant rocket meshes stream in, that a camera sees them, or that an existing game-specific killcam does not hide effects. Detours are local checks above and beside obstructions. A sealed enclosure or a blocked detour results in wall contact rather than passage through geometry.

## Verification

Run `lua5.1 test.lua` in this directory for deterministic mocked tests. The harness checks manual and guided contacts, duplicate delivery to two listeners, delayed effect delivery after removal, obstacles, independent cancellation, duplicate assignment, changes of team, expiry, vertical steering and callback errors at simulated frame rates. It does not simulate Roblox networking or streaming.

Before publishing the place, use two separate clients and the original game's launcher. Compare the server callback ID and position with the receiver's ID and position on both clients. Check fresh manual shots, H shots released after storage, a wall impact, and a cancellation. Expect one effect per listening client and one gameplay callback per genuine contact. A canceled flight should have neither. Keep the server launcher and damage handler available for this final integration test.
