# Initial authorized flight test

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/ultronaiiscool/interactv2/main/fly.luau"))()
```

Move horizontally with the normal Roblox thumbstick. Hold UP or DOWN for altitude, release both to request hover. Fly ON/OFF suspends the constraint; STOP / REMOVE destroys the controls and owned attachment/constraint. Executing the loader again also removes it. Fly OFF and STOP release hover, so gravity resumes. Speed buttons adjust horizontal speed between 4 and 60; the default is 26 studs/sec. Configure defaults at the top of fly.luau.

This is an initial controller based on the supplied client diagnostic: R6 Humanoid, unanchored root, AutoRotate enabled, WalkSpeed observed at 16/26/8, no observed local constraints. The diagnostic lasted only 5.2 seconds and did not establish all movement modes or server acceptance. One residual during a sharp turn does not demonstrate a server correction.

The script adds only an Attachment and finite-force LinearVelocity to the current root, drives it during PreSimulation, and removes its objects and event connections during cleanup. It reacquires the character after respawn. It does not edit WalkSpeed, gravity, collision, AutoRotate, PlatformStand, CFrame, server endpoints or game code. It pauses for anchoring, seating and PlatformStand. Collisions still apply; walls can stop movement. Game movement code, server corrections, custom input, stun and dash systems can still interfere. It does not attempt to bypass restrictions or repeatedly undo game state changes. StunUntil semantics have not been established and are not overridden. A game may restrict custom movement on the server even when client constraints appear active.

For the first in-game check, stop harvesting automation, stand in an open area, enable flight, then hold UP for two seconds. Check ascent, hover, thumbstick movement, DOWN, OFF and STOP. Use the existing movement diagnostic simultaneously if the controller jitters or cannot ascend; it will observe the temporary flight constraint. Share that report and what you saw. A full 45-second movement recording will be more useful than the earlier five-second run.

Verified locally: official Luau compilation and 12 helper assertions for speed bounds, opposed vertical inputs, frame-time smoothing and disconnect cleanup. Existing 39 interaction/movement fixture assertions also pass. Flight GUI wiring, multitouch, real constraints, physics, respawn behavior, Delta and live-game behavior have not been verified on a device. These are test results, not a claim of working in-game flight. The harvesting main.luau and diagnostic loader URLs remain unchanged.
