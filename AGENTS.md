# Maintaining this project

The deployed repository is ultronaiiscool/interactv2. Its entry point is the standalone main.luau on main. Keep that path and branch stable; include all runtime logic in that file and never add credentials or remote dependency loaders.

For user-requested updates, modify the existing main.luau, compile it with the official Luau compiler (`luau-compile main.luau`), and run `python run_tests.py`. The fixtures execute the production source against mocked Roblox services using liblua5.4.so.0. They do not test Delta, the live game, or real export permissions. Preserve this distinction in release reports.

Publish only after validation passes, using a descriptive commit and an ordinary fast-forward update to main. Never force-push or rewrite version history. Fetch the stable raw URL without authentication after publishing and verify its bytes match main.luau. Do not claim a working Delta runtime without device testing. Keep tests and documentation alongside the entry point. Restore previous versions with a revert commit, then repeat validation and raw verification.
