# Movement diagnosis before flight

Run this separate loader in the authorized test client:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/ultronaiiscool/interactv2/main/movement-diagnostics.luau"))()
```

Stop the interaction automation first with its existing loader if enabled, so harvesting does not complicate observations. This diagnostic runs for 45 seconds and exports automatically. Execute the movement loader again to stop early. No GUI is created and no movement properties are changed.

Suggested run: stand still for 5 seconds, walk for 10, jump several times, sprint/dash, then climb or use the game's special movement if available. Include an ordinary respawn in a second run if needed. Share NinjaMovementDiagnostics.json or the clipboard report. Clipboard writes without a getter are marked unverified. Final export statuses are printed and stored in getgenv().__NinjaMovementExportStatus. The exact JSON and report are retained as __NinjaMovementLastJSON and __NinjaMovementLastReport.

Observes root position, velocities and orientation, Humanoid states and movement properties, camera type/look, jump requests, character replacement, selected attribute names, collisions, and character-local constraints, BodyMovers, controller managers and LocalScript metadata. It never reads script source, bypasses a movement check, or invokes a server endpoint. Character tracking, event logs and samples are bounded. Properties unsupported by an instance are skipped. Raw screen touch coordinates and arbitrary attribute values are not collected.

A position/velocity prediction residual above 8 studs is logged as a motion anomaly only for sample intervals up to 0.5 seconds. This is a heuristic: it cannot distinguish a dash, teleport, collision, or server correction. Absence of an observed constraint does not rule out external movement code or server validation. We need the actual device report before choosing a flight implementation. Flight controls are not included in this diagnostic.

Validation: official Luau compiler accepted movement-diagnostics.luau. `python run_movement_tests.py` passed 39 combined assertions: 27 existing interaction checks and 12 movement checks. Movement checks cover bounded logging, sampling, anomaly thresholds, passive behavior, mocked export read-back, toggle cleanup, disconnected signals and automatic duration stop. The integration mocks do not validate actual physics, a real Humanoid, Delta or the live game.
