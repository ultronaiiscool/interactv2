# Ninja diagnostics

Copy the entire main.luau file into your authorized client test environment. It is standalone and uses no remote loader. First execution enables it; second execution stops it, releases any held prompt, disconnects connections, and exports JSON. No GUI is created. A later execution starts a fresh session.

Configuration is the Config table at the top. The default 20-second manual phase records ordinary interactions before automation begins. During that phase manually harvest a nearby target. Automation then cycles hold, executor prompt, and immediate begin/end methods. For controlled comparisons select one method per run, use the same resource, distance and inventory conditions, and avoid unrelated inventory activity. ClickDetectors use fireclickdetector when present. Methods that cannot be invoked receive UNSUPPORTED_METHOD. No missing API is synthesized.

Roots restrict activation to SHC_World.Resources and Drops; discovery still covers all client-accessible prompts/detectors. IncludeNames and ExcludeNames are lowercase literal path substrings. Interval sets spacing AFTER an observation finishes; only one target is active. RetryCooldown and MaxBackoff bound retries of unchanged resources. Entering activation range or a relevant property change resets scheduling. OutOfRangeBudget defaults to zero; enable only a small budget if you need diagnostic probes. No position, range, enabled state or hold property is changed.

Inventory detection observes numeric IntValue/NumberValue descendants in the configured Player folders, configured numeric Player attributes, and Tool counts across Backpack and Character combined. Configure these paths/attributes for your test inventory. CONFIRMED_INVENTORY_CHANGE means an observed positive delta in those fields during an attempt, not proven causation or durable server persistence. Leaderstats may include noninventory statistics: remove it if those would contaminate results.

Reports contain ordered events, snapshots, invocation return values and durations, target IDs, lifecycle records, aggregate classifications, per-method mean observation latency and read-back export status. Individual invocation duration is distinct from observation latency. Resource enabling/disabling is observable state change; arbitrary property changes are logged but do not constitute resource success. Removal is classified UNLOADED, since streaming and depletion cannot be distinguished reliably. Replacement instances get fresh IDs. Lifecycle paths permit human comparison but do not prove a respawn.

Clipboard and file APIs are detected. Missing read-back APIs produce invoked_unverified, never verified. The exported payload includes the initial export checks. Final-payload export checks are printed and stored in getgenv().__NinjaDiagnosticsExportStatus. The structured report and exact final JSON are also retained as __NinjaDiagnosticsLastReport and __NinjaDiagnosticsLastJSON. If exporting fails, inspect those variables. JSON serialization errors are reported. History is bounded; aggregate totals persist and dropped-record counts are included. A blocked activation invocation stops the run at its observation deadline instead of accumulating workers; an executor call that ignores cancellation may still return later.

Verification: `python run_tests.py` executes Lua fixtures via the system Lua 5.4 shared library. The source deliberately uses Lua-compatible syntax accepted by Luau. 27 assertions passed, including all classifications, approach retries, cooldowns, bounded backoff, dynamic discovery, event correlation, inventory deltas, unsupported API, mocked export read-back and cleanup. Three automated attempts ran in the integration fixture. The fixture executes the production scanner/scheduler against mocked Roblox services. The JSON encoder and export APIs are mocks; this does not test actual JSON output, device storage, clipboard permissions, Roblox physics, streaming delivery, Delta, or the live game. No Roblox Studio or Delta testing was performed.

Limits: event-driven tracking still iterates the tracked candidate set each Tick to recalculate distances; it does not rediscover Workspace each tick. Discovery covers replicated instances only. Normal InputHoldBegin/End calls are synthetic client input, not proof of ordinary physical input. RequiresLineOfSight is observed, not raycast-validated. Availability has no game-specific depletion adapter; disabled/unloaded targets are skipped and unchanged targets back off up to MaxBackoff. Local inventory replication, unrelated pickups, anti-automation restrictions, input focus and server validation can affect interpretation. Manual interaction during automation can contaminate the active record. For authoritative server attribution, instrument the authorized Studio server and inventory transaction code. Compatibility with a particular Delta build must be checked on the device.

## Stable remote loader

Repository: https://github.com/ultronaiiscool/interactv2

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/ultronaiiscool/interactv2/main/main.luau"))()
```

Execute once to start, again to stop and export. The URL stays the same across normal commits to main. GitHub raw caching may briefly serve an earlier revision. This HTTP loader is intended for the authorized executor environment; it has not been tested on Delta. No GitHub login or secret belongs in the loader.

Before publishing updates, compile `main.luau` with the official `luau-compile`, then run `python run_tests.py` on a Linux machine with liblua5.4.so.0 installed. The initial deployment passed both compilation and 27 fixture assertions. Preserve previous versions through Git commit history and restore with a revert commit.
