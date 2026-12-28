# Developing Mouse Adventure

Edit the repository checkout. The installed mod is a runtime copy.

- `main.lua` registers the mod, options and input callbacks.
- `mouse_targets.lua` resolves click targets. `mouse_ui.lua` handles the dock and interface.
- `tests/controls.lua` and `tests/screens.lua` cover input and screen behavior.
- `tests/opening/` contains the live gameplay driver, routes and verifiers.

## One-time Windows setup

Use Windows PowerShell 5.1 or PowerShell 7, Git, Node.js 18+ with npm, and a working
Gen1Recomp Windows installation with your own imported game data. The current
baseline is engine 0.2.56 and mod API 2.

From the repository root:

```powershell
npm ci
if (!(Test-Path .dev.local.json)) { Copy-Item .dev.example.json .dev.local.json }
```

Edit `GameDirectory` in `.dev.local.json` to the folder containing
`gen1recomp.exe`. Relative paths resolve from the repository root, not the
shell's current directory. This file is ignored by Git. Alternatively supply
`-GameDirectory 'C:\Games\gen1recomp-win64'`, or set `GEN1RECOMP_DIR` when no
local configuration file exists. An explicit parameter takes precedence.

The script reads the installed executable's embedded LOVE ZIP and extracts
only engine Lua source into `.dev-cache\engine\<executable-sha256>`. It never
modifies the executable. A changed executable gets a separate source cache.
An unsupported bundle fails explicitly rather than testing unrelated source.
Engine source is local, ignored, and never included in the mod package.

## Test, build and install

Run commands from the repository root. Review `git diff` and run the tests
before committing. Keep local paths, game data, caches and builds out of Git.

| Command | Result |
| --- | --- |
| `.\scripts\dev.ps1 -Task Test` | Parse Lua 5.1, check manifest identity/version, run controls regressions |
| `.\scripts\dev.ps1 -Task Build` | Test, then write `dist\click_to_move-<version>.zip` |
| `.\scripts\dev.ps1 -Task Install` | Test, build, back up and install to `%APPDATA%\pokemon-love2d\mods\click_to_move` |
| `.\scripts\dev.ps1 -Task Run -Game yellow` | Install, start Yellow, and wait until the game closes |
| `.\scripts\dev.ps1 -Task Smoke -Game red` | Build and play through the first rival battle in an isolated profile |

Run also accepts `red` or `blue`. Use Run from a visible terminal when you
want to keep the game open. Neither Install nor Run closes a running game:
save and close it yourself first. Mod enable flags are not altered; enable
Mouse Adventure for the selected game in the mod manager if necessary.

Backups are under `.dev-cache\backups\<timestamp>` and contain the previous
installed mod folder. Only the seven allowlisted runtime files are overwritten;
unrecognized existing files are preserved. If deployment fails, do not launch
until you restore that backup with the game closed. Restore only this mod's
folder, never the whole user-data directory. Both cached sources and backups
are local development data; retain needed backups before removing caches.

The ZIP has seven files directly at its root:
`manifest.json`, `main.lua`, `mouse_ui.lua`, `mouse_targets.lua`, `README.md`,
`LICENSE`, and `THIRD_PARTY_NOTICES.md`. Tests, tooling, dependencies,
screenshots, other mods and game data are excluded.

## Regression checks

The headless runner uses installed engine Lua with simulated graphics,
audio, map data and saves. When supported replacement mods are installed,
it also checks their input methods. Missing optional mods skip those cases.
Check rendering and third-party combinations in the game.

For control changes, add regression cases alongside the relevant fixtures:

- **Input ownership.** Exercise quick key taps between polls, focus loss
  after release and changes to queued targets, items or prompts. The guide
  hotkey must yield to Game Boy bindings and work without an option setter.
- **Interactions.** Pair indoor PC and shoreline tests using native
  `tilesetHasWater`. A tile ID alone cannot distinguish them. Use disposable
  save fixtures for release confirmations.
- **Menus and battles.** Check quantity limits, fractional scrolling,
  cancellation on page changes, forced switches and fainted party members.
  Preserve native input handling and let the engine apply game outcomes.
- **Rendering.** Use the `Renderer:endFrame` snapshot for projection because
  the world override clears before `render.hud`. Check follower bounds
  independently of the steering anchor, including missing or stale frames.

Before release, check flat, tilt and voxel orbit near map edges, dock sizes
at narrow and high-DPI resolutions, and early clicks during sounds or page
changes. Test both default settings and opt-ins without changing the baseline
smoke profile.

## Automated playthroughs

Use a non-portable Windows installation with imported data for each
selected game. Pick **one** route and leave the game window alone while
the driver runs. Choose `-Game red`, `-Game blue`, `-Game yellow` (default)
or `-AllGames` for routes supporting all three.

```powershell
.\scripts\dev.ps1 -Task Smoke -Game red
.\scripts\dev.ps1 -Task Smoke -Healing -Game yellow -Fast
.\scripts\dev.ps1 -Task Smoke -Tour -AllGames -Fast
```

Every run starts a new game. All optional routes include the opening and
extended checks. Times are watchdog limits **per game**, not estimates.

| Route | Coverage | Isolated setup | Limit |
| --- | --- | --- | --- |
| Default | Title, naming, bedroom PC, starter and rival | None | 10 min |
| `-Extended` | Parcel, shop, Potion, catch, nickname, party, PC and reload | None | 30 min |
| `-Healing -Game yellow` | Interrupted walking and two separate Center visits | None | 90 min |
| `-Pewter -Game blue` | Train Squirtle to level 16, evolve and battle Brock | None | 7 h |
| `-Safari` | Admission, four commands, capture, exit and low funds | Gate warp | 90 min |
| `-Trades` | Cancellations, four trade evolutions and autosaves | Give and loopback partner | 130 min |
| `-Progression` | Evolution, eight leaders, Surf, League and postgame | Give and warp | 3 h |
| `-Tour` | Badge denial, Gym puzzles, trainers and rewards | Give and warp | 5 h |
| `-League` | Progression, rematch loss, second championship, badge gates and Victory Road | Give and warp | 6 h |

The engine’s `POKEPORT_DRIVER` sends mouse and wheel events through LOVE.
Setup commands stage encounters in the test profile. Victories, badges,
catch rolls and rewards still come from the game.

Add `-Fast` to any smoke route for quicker iteration. Gen1Recomp runs up
to ten driver and logic ticks per rendered frame. The driver waits for a
draw before targeting a new screen, still checks each step while walking
and gives screenshots time to finish. Real-time speedup depends on the
machine. Omit `-Fast` to reproduce a timing issue at normal speed.

Each game gets a fresh, unique `mouse-adventure-smoke-<game>-<uuid>` profile
under `%APPDATA%`. Only that game's already-imported `data`, `assets` and cache
marker are copied from the live profile. The PowerShell command extracts the
built ZIP into the run directory once. All games use those same seven files
and a snapshot of the driver and test settings. No existing saves or other
mods are copied. Portable mode is refused because it bypasses LOVE's isolated save identity. Normal installed
mods, options and saves are not modified.

### Interpreting checkpoints

- **Opening.** Either rival outcome advances the story. In Yellow,
  Gen1Recomp 0.2.56 may warn about having no healthy party before Oak’s
  scripted battle. Look for `oak-catch-prompt` after the demonstration.
- **Extended.** The driver must catch and name a second party member
  MOUSE, deposit and withdraw it, then restore the party, Pokédex, bag and
  money after CONTINUE. Oak’s demonstration cannot satisfy this check.
  Random damage, depleted supplies or a blackout can end the attempt.
- **Healing.** A fresh drag must reach the interrupted waypoint. Match each
  retreat to a separate Center visit in the log and check HP, status and PP.
- **Progression.** An initial loss to Blaine is intentional. Check recovery
  without rewards, level and stone evolution rules, Surf before and after
  Koga, all leader rewards and the uninterrupted Elite Four and Champion
  sequence. The postgame check sends a full-party catch to storage and
  verifies that reloading preserves both the catch and the League record.
- **Safari.** Red and Blue refuse admission below 500. Yellow accepts the
  remaining balance and issues fewer balls. Running out of steps or balls
  before a catch fails the route.
- **Trades.** The partner is already paired via `Net.loopbackPair`. A click
  while waiting must never confirm an unseen offer. Both cancellation paths
  preserve the save. Compare receipt and evolution autosaves for Alakazam,
  Machamp, Golem and Gengar. Network discovery and online play are untested.

### Reading the results

Reports live in `.dev-cache\smoke\<run>\<game>`. `environment.json` records the
isolated profile, speed and executable, mod and driver hashes. `result.json` records
milestones, state and any failure. The staged routes log each setup
command and its tick. Progression records trainer rosters, attacks,
switches and rewards. Safari records encounters, commands, steps and
balls spent. Trades records the partner choices and receipts and keeps
eight local `trade-*.snapshot` copies of the test save in the report
directory. `engine.log` contains engine output.
Milestone and failure screenshots are copied to `screenshots`. A run needs
the requested final checkpoint and a screenshot for each milestone. The
all-game command tries all three games and fails if any game fails.

A timeout stops only the process launched by the runner. Keep the isolated
profile and reports together for debugging. Tour, League and Pewter verify
screenshots, engine logs, saves and file hashes. To repeat verification
without launching the game, substitute the run directory and game below:

```powershell
node -e "const r = require('./tests/opening/verify')(...process.argv.slice(1)); console.log(r.game, r.scenario, r.images)" ".dev-cache/smoke/<run>" blue
```

These runs use the centered UI at normal speed by default with native animations
enabled and audio muted. OS mouse hardware delivery, replacement UI
layouts, game balance and an uninterrupted campaign remain outside the
automated route. Run the headless controls regressions as well.

## Release checklist

Keep the `click_to_move` ID and option keys stable. Update the version in
`manifest.json`, the startup log in `main.lua`, the README and changelog.
Build from the reviewed checkout and verify the seven ZIP entries. The ZIP
includes the README, so rebuild after documentation edits to that file.
Publishing a tag, release or catalog update is a separate step.
