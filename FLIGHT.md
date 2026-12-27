# Initial authorized flight test

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/ultronaiiscool/interactv2/main/fly.luau"))()
```

Move horizontally with the normal Roblox thumbstick. Hold UP or DOWN for altitude, release both to request hover. Fly ON/OFF suspends the constraint; STOP / REMOVE destroys the controls and owned attachment/constraint. Executing the loader again also removes it. Fly OFF and STOP release hover, so gravity resumes. Speed buttons adjust horizontal speed between 4 and 60; the default is 26 studs/sec. Configure defaults at the top of fly.luau.

This is an initial controller based on the supplied client diagnostic: R6 Humanoid, unanchored root, AutoRotate enabled, WalkSpeed observed at 16/26/8, no observed local constraints. The diagnostic lasted only 5.2 seconds and did not establish all movement modes or server acceptance. One residual during a sharp turn does not demonstrate a server correction.

The script adds only an Attachment and finite-force LinearVelocity to the current root, drives it during PreSimulation, and removes its objects and event connections during cleanup. It reacquires the character after respawn. It does not edit WalkSpeed, gravity, collision, AutoRotate, PlatformStand, CFrame, server endpoints or game code. It pauses for anchoring, seating and PlatformStand. Collisions still apply; walls can stop movement. Game movement code, server corrections, custom input, stun and dash systems can still interfere. It does not attempt to bypass restrictions or repeatedly undo game state changes. StunUntil semantics have not been established and are not overridden. A game may restrict custom movement on the server even when client constraints appear active.

For the first in-game check, stop harvesting automation, stand in an open area, enable flight, then hold UP for two seconds. Check ascent, hover, thumbstick movement, DOWN, OFF and STOP. Use the existing movement diagnostic simultaneously if the controller jitters or cannot ascend; it will observe the temporary flight constraint. Share that report and what you saw. A full 45-second movement recording will be more useful than the earlier five-second run.

Verified locally: official Luau compilation and 12 helper assertions for speed bounds, opposed vertical inputs, frame-time smoothing and disconnect cleanup. Existing 39 interaction/movement fixture assertions also pass. Flight GUI wiring, multitouch, real constraints, physics, respawn behavior, Delta and live-game behavior have not been verified on a device. These are test results, not a claim of working in-game flight. The harvesting main.luau and diagnostic loader URLs remain unchanged.

## Revision flight-1.1: startup diagnosis

Controls use DisplayOrder 10000. Startup emits notifications when StarterGui supports them, prints phase messages, and attempts to save `NinjaFlightStatus.txt`. Setup and callback errors retain their exact message there and in `getgenv().__NinjaFlightLastStatus`; writing the status file is best-effort and is not claimed verified. A callback error removes the flight controller. Running the loader again stops the current revision; an older revision is cleaned up and replaced automatically. If no controls or notifications appear, check the HTTP/compilation loader separately: the script cannot report errors if it was never downloaded or executed.

Validation for this revision: Luau compilation, 12 helper assertions, and 50 combined integration assertions (39 previous diagnostic assertions plus 11 flight integration assertions). Mocked integration now covers GUI creation, display priority, frame callback, thumbstick velocity, UP touch handling, anchored pause, STOP, injected callback errors, error file output and connection cleanup. Actual mobile GUI visibility, physics and Delta remain unverified.
