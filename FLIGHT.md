# Initial authorized flight test

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/ultronaiiscool/interactv2/main/fly.luau"))()
```

Use the dedicated FLIGHT STICK at bottom left. Forward follows the camera look direction, backward reverses it, and sideways strafes. Look up/down to steer forward/backward movement vertically. Hold UP or DOWN for altitude, release both to request hover. Fly ON/OFF suspends the constraint; STOP / REMOVE destroys the controls and owned attachment/constraint. Executing the loader again restores the controls; tap STOP to remove it. Fly OFF and STOP release hover, so gravity resumes. Speed buttons adjust horizontal speed between 4 and 120; the default is 26 studs/sec. Configure defaults at the top of fly.luau.

This is an initial controller based on the supplied client diagnostic: R6 Humanoid, unanchored root, AutoRotate enabled, WalkSpeed observed at 16/26/8, no observed local constraints. The diagnostic lasted only 5.2 seconds and did not establish all movement modes or server acceptance. One residual during a sharp turn does not demonstrate a server correction.

The script adds only an Attachment and finite-force LinearVelocity to the current root, drives it during PreSimulation, and removes its objects and event connections during cleanup. It reacquires the character after respawn. It does not edit WalkSpeed, gravity, collision, AutoRotate, PlatformStand, CFrame, server endpoints or game code. It pauses for anchoring, seating and PlatformStand. Collisions still apply; walls can stop movement. Game movement code, server corrections, custom input, stun and dash systems can still interfere. It does not attempt to bypass restrictions or repeatedly undo game state changes. StunUntil semantics have not been established and are not overridden. A game may restrict custom movement on the server even when client constraints appear active.

For the first in-game check, stop harvesting automation, stand in an open area, enable flight, then hold UP for two seconds. Check ascent, hover, thumbstick movement, DOWN, OFF and STOP. Use the existing movement diagnostic simultaneously if the controller jitters or cannot ascend; it will observe the temporary flight constraint. Share that report and what you saw. A full 45-second movement recording will be more useful than the earlier five-second run.

Verified locally: official Luau compilation and 12 helper assertions for speed bounds, opposed vertical inputs, frame-time smoothing and disconnect cleanup. Existing 39 interaction/movement fixture assertions also pass. Flight GUI wiring, multitouch, real constraints, physics, respawn behavior, Delta and live-game behavior have not been verified on a device. These are test results, not a claim of working in-game flight. The harvesting main.luau and diagnostic loader URLs remain unchanged.

## Revision flight-1.1: startup diagnosis

Controls use DisplayOrder 10000. Startup emits notifications when StarterGui supports them, prints phase messages, and attempts to save `NinjaFlightStatus.txt`. Setup and callback errors retain their exact message there and in `getgenv().__NinjaFlightLastStatus`; writing the status file is best-effort and is not claimed verified. A callback error removes the flight controller. Running the loader again stops the current revision; an older revision is cleaned up and replaced automatically. If no controls or notifications appear, check the HTTP/compilation loader separately: the script cannot report errors if it was never downloaded or executed.

Validation for this revision: Luau compilation, 12 helper assertions, and 50 combined integration assertions (39 previous diagnostic assertions plus 11 flight integration assertions). Mocked integration now covers GUI creation, display priority, frame callback, thumbstick velocity, UP touch handling, anchored pause, STOP, injected callback errors, error file output and connection cleanup. Actual mobile GUI visibility, physics and Delta remain unverified.

## Revision flight-1.2: integrated flight diagnostics

Use the same fly.luau loader. Horizontal speed buttons now reach 120 studs/sec; the default remains 26, vertical speed remains 18, and total commanded velocity is capped at 120. This does not change the game WalkSpeed or resolve server/game position correction.

Diagnostics run continuously with flight. Tap EXPORT REPORT to export without stopping, or STOP / REMOVE to export and clean up. Output is NinjaFlightDiagnostics.json plus clipboard when available. The report includes requested and actual velocity, position, distance from the current character's flight start, sample timing, motion residual, distance returned toward start, Humanoid state, WalkSpeed, seating/anchoring/PlatformStand, gravity, mass, force limit, movement attributes StunUntil/CD_Dash and root-child constraint names. Samples also continue while Fly is OFF, allowing comparisons.

Position discontinuities are labelled possible corrections or movement discontinuities, not confirmed server rejection. Client data cannot distinguish server validation from game movement scripts, dashes, teleports, or collisions. Raw residual thresholds may miss gradual correction or flag intentional movement. No attempt is made to defeat position validation.

Reports retain the latest 600 samples (nominally two minutes at 5 Hz) and 200 events in chronological order using bounded ring buffers; totals and overwritten-record counts are included. Respawning/rebinding resets the reference position and increments generation. The JSON, structured report and final export read-back status are retained in __NinjaFlightLastJSON, __NinjaFlightLastReport and __NinjaFlightExportStatus. The JSON contains the first export verification pass; final-payload verification is printed and retained separately. Missing reader APIs result in invoked_unverified.

Validation: official Luau compilation passed; 13 helper assertions and 55 combined mocked integration assertions passed. Added checks cover chronological bounded buffers, integrated samples, requested velocity, an injected movement discontinuity, report read-back, and exporting without stopping flight. The integration suite includes 39 previous diagnostic assertions. Actual Delta export permissions, real physics, mobile touch controls and server acceptance still require device testing.

## Revision flight-1.3: restore visible mobile controls

The current revision supersedes the earlier toggle-off behavior: executing the flight loader again restores its controls without stopping the current session. Use STOP / REMOVE to stop and export. Controls are centered at the top with a version title and increased display priority. A one-second watchdog restores a disabled ScreenGui or rebuilds a removed GUI up to twelve times per session. Rebuilds disconnect old UI listeners and clear held inputs. Explicit loader execution can restore the controls again. Game overlay behavior still needs device testing.

A diagnostic sampling failure now pauses only diagnostics and records the error. A flight callback failure disables the owned constraint but keeps controls visible for reporting or removal. Tap the main flight button to retry after a controller error. STOP always disconnects both UI and global listeners and removes owned objects. No game interface is deleted or disabled.

Validation: official Luau compilation, 13 helper checks and 59 combined integration assertions pass. Added cases cover repeated execution, removal recovery, disabled GUI recovery and retaining controls after an injected controller error. These are mocked Roblox-service checks; actual rendering and multitouch on Delta iOS remain unverified.

## Revision flight-1.4: joystick flight without ground walking

Joystick input now drives flight directly. When the replicated default PlayerModule exposes GetControls/GetMoveVector, it supplies the joystick vector; that vector is converted to a camera-relative horizontal direction. Otherwise the script captures the current Humanoid MoveDirection after the normal render input step. It then clears the Humanoid walking command while flight is active. The input source and captured joystick direction are recorded in flight reports.

Flight enters Humanoid Physics once per activation and temporarily disables AutoRotate. An owned AlignOrientation holds the character's initial orientation to avoid tumbling. The script does not repeatedly force Physics if another game script changes the state. Fly OFF, STOP, character release, external pause, or input/controller error restores the changed movement settings where they are still owned, removes the render binding on STOP, and cleans up the orientation constraint. Normal ground walking resumes when flight is off. Stamina values, sprint remotes, anti-cheat and kick checks are never changed.

This changes the local locomotion behavior; it does not establish server authorization for flight or fix a server stamina rule. Custom game sprint flags or animations may still need an authorized server/controller integration. The report contains joystickWorld, moveDirection, inputSource and ownsPhysicsState to verify the new behavior. If the game changes the Humanoid state during flight, the report records the observed state rather than claiming the character stayed in Physics.

Validation: official Luau compilation, 13 helper assertions and 68 combined mocked integration assertions pass. New cases exercise direct joystick capture with zero walking input, Physics entry, AutoRotate restoration, unchanged WalkSpeed, OFF/STOP cleanup, render unbinding, input-failure recovery and the owned orientation constraint. No claim of live stamina/kick compatibility or Delta device testing is made.

## Revision flight-1.5: separate touch joystick and full camera flight

This revision replaces the previous default-joystick capture. The FLIGHT STICK touch pad at bottom left is the flight joystick. Drag from its center toward an edge to set direction/strength; release to request hover. The camera rotation maps its forward/back/side axes into full 3D velocity. Looking upward while pushing forward ascends, looking downward descends, and reversing the stick reverses that direction. UP/DOWN remain optional world-vertical controls. The owned orientation constraint follows camera rotation so the body turns with flight.

While active, flight disables the normal PlayerModule walking controller through its Disable method. The flight stick does not obtain input from that controller or Humanoid.MoveDirection. The normal controller's prior enabled flag is preserved when available (unknown is treated as enabled for restoration); Fly OFF, STOP, external pause, character release and input/controller errors restore the prior enabled behavior. If PlayerModule controls cannot be obtained, flight reports an error instead of silently using walking input. This script does not disable animation scripts or stop animation tracks. It changes local input routing and Humanoid physics as described above.

This is an original implementation of the requested camera-relative flight behavior, not downloaded Infinity Yield code. The normal joystick may be hidden while flight is active; use FLIGHT STICK instead. Reports now include joystickAxis, joystickWorld, inputSource and normalControlsDisabled. Server sprint flags, stamina and kick rules are not changed or bypassed. Game scripts may maintain separate sprint state or override Humanoid Physics; live acceptance cannot be established with local mocks.

Validation: official Luau compilation, 13 helper checks and 76 combined mocked integration assertions passed. Tests exercise camera-directed ascent/descent, stick release/hover, separate walking-controller disable/restore, unchanged Animate.Disabled, input errors and existing diagnostics/GUI recovery. Actual mobile rendering, custom Ninja Civ controllers and server stamina behavior remain unverified.

## Revision flight-1.6: optional normal-controller integration

The previous revision incorrectly required a default PlayerModule Disable/Enable interface even though flight has its own joystick. The supplied device screenshot exposed that assumption. Missing, custom or failing normal-control interfaces now produce diagnostic information while the dedicated flight stick continues to work. Normal controls are disabled/restored only when supported; a Disable invocation failure attempts to restore a partial disable before continuing. Reports include normalControlSupport with availability, status and exact invocation/load error when applicable.

Use FLIGHT STICK rather than the game's original joystick. When the normal API is unavailable, the original joystick can remain visible and its controller has NOT been verified disabled. Custom game input and server sprint/stamina flags can still interfere and are not modified. This revision fixes the identified startup blocker, not server flight authorization. It continues to use camera-directed 3D velocity and does not suppress animations.

Validation: official Luau compilation, 13 helper checks and 89 combined mocked integration assertions passed. New regression cases cover missing PlayerModule, custom interfaces, Disable errors, partial-disable restoration, independent stick movement and cleanup. Actual iOS behavior and game movement validation still require an authorized device test.
