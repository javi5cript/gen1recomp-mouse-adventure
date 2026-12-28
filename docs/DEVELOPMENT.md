# Developing Mouse Adventure

## Source of truth

Repository: <https://github.com/javi5cript/gen1recomp-mouse-adventure>.
Make changes here, review them with Git, then deploy the packaged result.
The installed `mods\click_to_move` folder is a runtime copy, not a workspace.

Mouse Adventure is interpreted Lua for Gen1Recomp. There is no engine compile,
executable patch, ROM modification or asset import in this workflow.

## One-time Windows setup

Use Windows PowerShell 5.1 or PowerShell 7, Git, Node.js with npm, and a working
Gen1Recomp Windows installation with your own imported game data. The current
baseline is engine 0.2.56 and mod API 2.

From the repository root:

```powershell
npm ci
Copy-Item .dev.example.json .dev.local.json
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

## Edit, commit, deploy

1. Edit the repository's Lua, documentation and regression scenarios.
2. Run `.\scripts\dev.ps1 -Task Test`, then review `git diff`.
3. Commit the intended files on your working branch. Do not add local paths,
   engine files, imported data, saves, `.dev-cache`, `node_modules` or `dist`.
4. Save and close Gen1Recomp, then run `.\scripts\dev.ps1 -Task Install`.
5. Launch the game and exercise the changed behavior. Push the source commit
   when ready; publishing a release or catalog update is a separate decision.

The helper intentionally does not commit or push on your behalf, and allows
uncommitted local builds for iteration. Installation always rebuilds from the
current checkout, so do not change files between the final commit and deploy
if you want the installed copy to match that commit exactly.

| Command | Result |
| --- | --- |
| `.\scripts\dev.ps1 -Task Test` | Parse Lua 5.1, check manifest identity/version, run controls regressions |
| `.\scripts\dev.ps1 -Task Build` | Test, then write `dist\click_to_move-<version>.zip` |
| `.\scripts\dev.ps1 -Task Install` | Test, build, back up and install to `%APPDATA%\pokemon-love2d\mods\click_to_move` |
| `.\scripts\dev.ps1 -Task Run -Game yellow` | Install, start Yellow, and wait until the game closes |
| `.\scripts\dev.ps1 -Task Smoke -AllGames` | Test/build, then run isolated Red, Blue and Yellow opening scenarios |
| `.\scripts\dev.ps1 -Task Smoke -Game red` | Run only the Red opening scenario |
| `.\scripts\dev.ps1 -Task Smoke -Extended -AllGames` | Continue each opening through a wild catch, storage and a save reload |
| `.\scripts\dev.ps1 -Task Smoke -Progression -AllGames` | Run the extended route, then isolated gym, evolution, League and postgame scenarios |
| `.\scripts\dev.ps1 -Task Smoke -Safari -AllGames` | Run the extended route, then the Safari Zone with the same balance and party |
| `.\scripts\dev.ps1 -Task Smoke -Progression -AllGames -Fast` | Run the same checks using the engine's scripted 10× speed |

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

## Regression and play coverage

`tests\run.js`, `tests\controls.lua` and `tests\screens.lua` form the development harness,
now tracked in this repository. Dependencies are locked in `package-lock.json`.
The runner loads native Input, GamepadMap, Player, Collision, Map, Camera,
bag, item effects, shop, quantity, storage, menu, intro, title, evolution,
Hall of Fame, League PC and credits modules
from the installed engine. It extracts the native overworld dispatch and
battle-message methods from that same source.

Graphics, audio, map data, save fixtures and surrounding game services are headless
doubles. These scenarios cover steering, native turn-and-interact dispatch,
counter reach, stale targets, dialogue, startup, menu selection and input
ownership. They do not prove every real map script, pickup reward, sound,
rendering path or external mod combination. Test those in-game before release.

Keep the paired indoor-object and shoreline cases on the native Map and
`tilesetHasWater` implementations. A tile ID alone cannot distinguish them.
For input ownership, exercise key-down and key-up before a single poll and
focus recovery after mouse release. The engine only sends pointer cancellation
events for contacts still held at the time of the reset.

The quantity tests cover every limit from 1 to 99. The battle bag tests
exercise Poké, Great, Ultra and Master Ball stacks of 1, 2 and 99 through
the native item and inventory code. They record calls to `throwBall`,
including after scrolling. Keep cancellation cases for changed
opponents, removed items and reorder mode. The extended route below checks
the actual throw, catch and save. Use disposable fixtures for RELEASE so a
stale confirmation can be tested without putting a real save at risk.

For isolated play coverage, enable only Mouse Adventure for the chosen game.
Include Red, Blue and Yellow; intro/title/Continue; NPCs, signs, item balls,
counters and scenery; dialogue and Oak's Yellow catching demonstration;
menu/battle/naming controls; held movement across doors and map connections.
Preserve saves and do not replace the user's mod settings automatically.

### v1.4.0 QoL coverage

Wheel navigation defaults to ON; early-click, click-versus-hold,
projected-anchor and four-way options default to OFF. Keep both the default
path and each enabled/disabled path in
the controls regressions. The harness uses native Pokedex entry update/cry
methods and PartyMenu input with BattleState's voluntary-switch callback in
addition to the existing menu, text and battle dispatch. Cover SWITCH, STATS
and CANCEL in native, Modern Party and recognized Gen1Party geometry,
active/fainted refusals, forced replacement and stale-click cancellation.
Replacement layout fixtures model the inspected mod geometry; they do not
load or prove the third-party renderer.

`tests\screens.lua` exercises native summary/trainer/map controllers and the
Pokedex's private action menu. When the recognized replacement mods are
installed, the runner extracts their input methods read-only for additional
Modern Party, Modern Pokedex and Gen1Dex cases. Missing optional mods skip
those cases; changed extraction contracts fail explicitly. Horizontal wheel
descriptors must be honored by the input transport, including fractional
notches, native page resets and cancellation before scrolling a different tab.

Dock labels must use dedicated fonts at native size, not a scaled copy of the
font left active by the game or another mod. Cover font inheritance, cache
reuse, DPI changes and pixel alignment alongside each dock size.

Projection tests supply explicit camera coordinates, canvas/DPI geometry and
rejected/missing-frame cases. They must model `Renderer:endFrame` clearing its
world override and `worldActive` flag before `render.hud`. UI target projection
must use the endFrame snapshot, including anchors and classic overlays inside
wide battles, rather than recomputing the now-different UI scale. Cover save
choices at centered/bottom/top-right layouts and unequal DPI scales.

Follower picking is separate from the optional steering anchor: projected
sprite bounds are collected even when centered steering is selected. Cover
native Pikachu and follower aliases, scaled sprites, near versus past clicks,
and missing/rejected/stale camera observations. These fixtures verify the adapter's math
and ownership, not the real GPU pipeline.

Before release, exercise flat/tilt/voxel map edges and camera transitions,
short click versus long hold near NPCs and counters, wheel navigation with
other mouse mods, early clicks during sounds and page changes, and all dock
sizes at narrow/high-DPI resolutions. Ensure a keyboard/controller press,
focus loss, changed list, changed page or changed target cancels queued intent.
Do not enable the opt-ins in the baseline opening profile implicitly.

The guide hotkey's session override must work without `mod.options:set`,
which the baseline engine does not expose. Keep failure-path cases for
engines that do expose setters/persistence; do not silently swallow failures.
Native control key bindings must keep precedence over the guide key.

## Automated playthroughs

Use Node.js 18 or newer and the normal, non-portable Windows game installation:

```powershell
.\scripts\dev.ps1 -Task Smoke -AllGames
.\scripts\dev.ps1 -Task Smoke -Extended -AllGames
.\scripts\dev.ps1 -Task Smoke -Progression -AllGames
.\scripts\dev.ps1 -Task Smoke -Safari -AllGames -Fast
.\scripts\dev.ps1 -Task Smoke -Trades -AllGames -Fast
# Choose a single game for a focused iteration.
.\scripts\dev.ps1 -Task Smoke -Game yellow
.\scripts\dev.ps1 -Task Smoke -Game yellow -Healing -Fast
.\scripts\dev.ps1 -Task Smoke -Tour -AllGames -Fast
.\scripts\dev.ps1 -Task Smoke -League -AllGames -Fast
.\scripts\dev.ps1 -Task Smoke -Pewter -Game blue -Fast
.\scripts\dev.ps1 -Task Smoke -Extended -Game red
.\scripts\dev.ps1 -Task Smoke -Progression -Game blue
.\scripts\dev.ps1 -Task Smoke -Progression -Game yellow -Fast
```

The smoke runner uses the engine's `POKEPORT_DRIVER` frame-driver interface.
It starts the executable, renders the game and sends mouse press, move,
release and wheel callbacks through the LOVE handlers that Mouse Adventure
receives. The opening and extended routes use mouse input throughout.
The optional routes above include the extended route, then
stage different scenarios. Run them separately so each starts from a fresh game.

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
mods are copied. Portable mode is
refused because it bypasses LOVE's isolated save identity. Normal installed
mods, options and saves are not modified.

The route starts at the intro/title, chooses NEW GAME, types ASH and GARY
on the mouse naming grid, scrolls down and back up in the bedroom PC menu,
clicks the quantity to withdraw one Potion, goes downstairs
and outside, triggers Oak at the northern grass, obtains Charmander in Red,
Squirtle in Blue or Pikachu in Yellow, then completes the first rival battle.
The default run stops there. Either a win or a loss can advance the story.

Yellow has an extra `oak-catch-prompt` checkpoint. Gen1Recomp 0.2.56 can
log a warning about having no healthy party when constructing this battle.
The engine then switches to its scripted demonstration. The checkpoint
requires the post-throw prompt to appear before the lab escort proceeds.

### Extended route

`-Extended` continues the same fresh game. A scripted demonstration alone
cannot satisfy the capture checks. The driver must complete these steps
using the native menus and actual game outcomes.

1. Cross Route 1, steer around the wandering youngster if needed, escape
   a wild battle, collect the parcel in Viridian City and deliver it to
   Oak. Verify the parcel leaves the bag and the Pokédex becomes available.
2. Click the clerk across the counter. Cancel a five-ball order and let
   the clerk refuse an unaffordable 99-ball order. Check that both leave
   money and items intact. Reopen BUY and purchase up to twelve Poké Balls
   with the wheel and price row, then verify the charge and inventory.
3. Find a wild encounter in grass. Try one Scratch or Tackle in Red or
   Blue, then use Growl or Tail Whip as needed to take damage. Back out
   of ITEM and verify that HP and items are unchanged. Reopen ITEM, heal
   the starter with the PC Potion and throw balls. If HP falls to half
   after healing, escape and visit the nurse before trying another
   encounter. Check the animation, total balls spent, Pokédex entry and
   nickname MOUSE on the actual second party member.
4. Inspect its summary and moves, switch the party order and restore it.
   Heal at the Pokémon Center and verify HP and PP. Deposit the caught
   Pokémon, verify that the PC refuses the last party member and withdraw
   the same Pokémon.
5. Save using the Start menu in the isolated profile, return to the title
   and click CONTINUE. Check that a freshly loaded save restores location,
   party order, nickname, Pokédex ownership, box count, money and items.

The driver uses the centered native UI and English menu labels. Wild
encounters, damage, catch rolls and other random outcomes remain under
engine control. A depleted bag or a blackout can end the attempt. Inspect
the last successful checkpoint and failure state before retrying.

### Gym tour, League rematch and Blue training

- `-Tour` checks the first badge gate without a badge, then exercises all
  eight Gyms, including puzzles, trainer battles and leader rewards.
- `-League` continues the progression route through a rematch loss and
  another championship, then checks the badge gates and Victory Road.
- `-Pewter -Game blue` trains Squirtle to level 16, checks evolution into
  Wartortle and challenges Brock without give or warp commands.

Tour and League use native give and warp commands for isolated setup.
After each run, the runner checks screenshots, battle logs, save data and
the recorded file hashes. Keep the isolated profile for offline verification.

### Yellow healing route

`-Healing` runs the extended route in Yellow only. The driver cancels a
drag on the way to Viridian Mart and checks that a fresh drag reaches
the original waypoint. After using the Potion, Pikachu takes damage and
retreats from two separate encounters. Each time, the driver waits for
a new healing record at the same Center and checks HP, status and move PP.
The runner matches both retreats to separate Center visits in the engine
log. It also checks the subsequent catch, party heal and save reload.
The route uses no setup commands and has a 90-minute timeout.

### Progression route

`-Progression` includes the extended route. After the first save reload,
the test driver uses Gen1Recomp's native `give` and `warp` commands in the
isolated profile. It stages a level 6 Caterpie, three level 100 party
members, supplies and starting tiles. It never grants badges, sets story
flags, awards victories or writes game data directly. The driver and
setup commands stay out of the mod ZIP. This tests controls and game
outcomes at selected checkpoints. It skips training, routes between
towns, gym puzzles and most intervening story events.

1. Challenge Blaine with the original two low-level Pokémon. Try a fainted
   replacement, send out the healthy member and lose. Verify the return to
   Viridian City, healing, money loss and absence of victory prizes. Later
   challenge Blaine again with the prepared team.
2. Use Rare Candy, cancel the level evolution, then use a Water Stone and
   check that right-click cannot cancel it. In Yellow, check the starter's
   refusal and preservation of the Thunder Stone.
3. Teach Surf, attempt it before the Soul Badge, and repeat at the same
   shoreline after Koga. Verify entering the water and returning to land.
4. Win all eight Gym Leader battles. Check team sizes, fainted opponents,
   prize money, badges, TM rewards and the trainer card. Revisit Brock.
   Try running and throwing a ball against the Cerulean Gym trainer.
   Switch against Misty, earn experience and complete Caterpie's evolution.
   Use Lt. Surge's TM, first trying to overwrite the protected HM.
5. Check the Cerulean Cave guard. Prepare in the Indigo Plateau lobby,
   enter the League and play through the Elite Four and Champion without
   setup between battles. Check retreat prevention, a free switch, the
   locked door, the winning roster and the rival's party.
6. Click through induction, wait for the credits to finish, click THE END
   and continue the autosave at home. Check healing and Hall of Fame data.
   Reenter the lobby and check that rematches unlock while the permanent
   Champion record remains.
7. Enter the now accessible cave, stage the final chamber and catch the
   level 70 encounter using a supplied Master Ball with a full party.
   Verify PC storage, review all six League PC entries, test the full-party
   withdrawal refusal and save again. Reload in the cave and verify the
   encounter stays gone, with the catch, badges and winning roster intact.

### Safari Zone route

`-Safari` keeps the extended route's two Pokémon, money and regular balls.
Its only setup command warps to the gate after the first save reload. All
encounters come from walking in the grass. The engine controls catch and
escape rolls. A wild Pokémon can flee between any two commands.

1. Decline entry, then pay 500. Check for 30 Safari Balls and 500 steps
   on arrival. Decline the early exit and verify there is no second charge.
2. Walk through the grass and click BAIT, THROW ROCK, RUN and BALL.
   Verify changes in catch rate, the ball animation, ball counts and a
   successful catch. Keep the lead's HP and the regular Poké Balls intact.
3. Leave, return the unused balls and try again with less than 500.
   Red and Blue should refuse entry. Yellow should take the remaining
   balance and issue a reduced number of Safari Balls.
4. Save and continue at the gate. Verify the catch and Pokédex entry
   remain and the Safari session has ended. Running out of steps or
   balls without catching anything fails the test.

### Offline trade route

`-Trades` uses the native link screen with the engine's in-memory
`Net.loopbackPair` transport and a simulated trading partner. It uses
`give` for four outgoing party members. The starter and the Pokémon
caught on Route 1 stay in the first two slots. The test starts with
an already paired connection. It does not test LAN discovery, the
online service or a second player's device.

1. Inspect both teams' stats with the mouse dock. Back out of the
   STATS / TRADE submenu.
2. Click CONFIRM on the waiting screen on the tick the partner picks a
   Pokémon. The game must still need a fresh confirmation. Cancel from
   the local side, then have the partner refuse a second offer. Check
   that both leave the save file unchanged.
3. Complete four exchanges. Check that Kadabra, Machoke, Graveler and
   Haunter evolve into Alakazam, Machamp, Golem and Gengar. Right-click
   during each animation to verify that trade evolution cannot be cancelled.
4. Compare the game's autosaves on receipt and after evolution. Quit
   without manually saving again, click CONTINUE and check the six
   party members, levels, original trainer, Pokédex entries and balance.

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

Stages have bounded waits. The process watchdog allows ten minutes per game
for the opening, thirty minutes for the extended route, ninety minutes for
Safari and healing, 130 minutes for trades, three hours for progression,
five hours for Tour, six hours for League and seven hours for Pewter.
A timeout stops only the test
process the runner launched. The game windows open normally.
Avoid interacting with them while the driver is active. Isolated
profiles and reports are retained locally for debugging, never committed or
shipped in the mod ZIP.

These runs use the centered UI at normal speed by default with native animations
enabled and audio muted. OS mouse hardware delivery, replacement UI
layouts, game balance and an uninterrupted campaign remain outside the
automated route. Run the headless controls regressions as well.

## Product language and compatibility

Name: **Mouse Adventure**.
Tagline: **Hold to move. Point to steer. Click to interact.**

Point-to-steer means holding the left button and choosing a direction relative
to the character. It is not a destination tile, pathfinding, auto-approach, or
real-time combat. Diagonals alternate native cardinal steps. Nearby object
clicks turn in place through native input, then send A once.

Keep the `click_to_move` ID and existing option keys stable. Do not rename the
repository, installed folder, or saved options merely to update the wording.
Version bumps, release assets and mod-index submissions are explicit release
steps, not side effects of building or installing.
