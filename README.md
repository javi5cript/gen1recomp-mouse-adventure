# Mouse Adventure

**Hold to move. Point to steer. Click to interact.**

Use the mouse to explore, talk, shop and battle in Pokémon Red, Blue and
Yellow with [Gen1Recomp](https://github.com/bryanthaboi/gen1recomp).
The game still handles collision, battles, progression and saves.

![Steering guide and action dock](https://github.com/javi5cript/gen1recomp-mouse-adventure/raw/main/docs/screenshots/held-steering.png)

*Earlier dock layout shown with optional mods.*

## Installation

Requires Gen1Recomp 0.2.56 or later in the pre-2.0 series and your own
legally obtained game data.

1. Download the `click_to_move-<version>.zip` asset from [Releases](https://github.com/javi5cript/gen1recomp-mouse-adventure/releases).
   GitHub’s **Source code** archive has a different layout.
2. Save and close the game. In the launcher, choose **MODS → Import mod .zip**
   and select the downloaded file.
3. Enable **Mouse Adventure** for your game and start playing.

<details>
<summary>Manual installation and removal</summary>

With the game closed, back up the existing `mods\click_to_move` folder.
Extract the seven files directly into that folder, creating it if necessary.
On Windows, the full path is `%APPDATA%\pokemon-love2d\mods\click_to_move`.
Check that `manifest.json` sits directly inside `click_to_move`.

To remove the mod, disable it in the mod manager or close the game and
delete only that folder. Leave saves, carts and other mods alone.

</details>

## Mouse controls

| Input | Action |
| --- | --- |
| Hold left mouse button | Move in the direction of the cursor |
| Move the cursor while holding | Steer in eight directions |
| Release | Stop after the current tile step |
| Point at the player while holding | Pause inside the dead zone |
| Click a nearby character or object | Face it and interact once |
| Click a menu row or battle choice | Select and confirm |
| Click during a waiting dialogue prompt | Advance text |
| Hover a supported choice | Highlight its clickable area |
| Mouse wheel | Scroll a list, adjust a quantity or change supported Pokédex tabs without confirming |
| Right-click | Go back in menus, or cancel held steering |
| G in the overworld | Hide or show the steering guide |

Stand still beside an NPC, sign or item before clicking. Clerks and nurses
also respond across one counter. Click a following Pokémon directly to
talk. Point past it to steer. Distant clicks do not plan a route.
Diagonals alternate horizontal and vertical steps.

Keyboard and controller input take priority. Losing focus clears queued
clicks and scrolling. Start a fresh hold after a menu or battle. Touch
steering works outside the engine’s virtual controls.

## Common tasks

- **Load or save.** Click the title, **CONTINUE** and the information box.
  To save, choose **MENU → SAVE** and confirm.
- **Shop or use the PC.** Click a row, scroll up or down to adjust the
  amount, then click the quantity or price. Quantities wrap at the limits.
  Right-click to cancel. Overworld wheel zoom stays unchanged.
- **Catch a wild Pokémon.** Choose **ITEM** in battle and select a ball.
  Click through the Pokédex entry, answer the nickname prompt and click
  letters on the naming grid. Use **DONE** to finish.
- **Manage your party.** Choose **MENU → POKéMON** to inspect or reorder
  the party. Right-click during the flashing to cancel a level evolution.
  Stone and trade evolutions finish automatically.
- **Trade.** Inspect both parties with the arrows. Check both species
  before clicking **CONFIRM**. Use **BACK** to cancel before acceptance.
- **Hall of Fame.** Click a settled entry, banner or trainer stats to
  advance. Click **THE END** after the credits. In the League PC, click
  for the next entry or right-click to leave.

## Action dock

Use the strip below the game when a screen doesn’t accept direct clicks.
For field actions, face the target and use **INTERACT / A**.

| Control | Purpose |
| --- | --- |
| INTERACT / A or CONFIRM / A | Talk, confirm, advance text, select the current item |
| BACK / B | Cancel, close a menu, return to the previous screen |
| MENU | Open the native Start menu |
| SELECT | Native secondary action, including swapping moves where supported |
| UP / DOWN / LEFT / RIGHT | Hold to navigate or walk/face using native D-pad input |
| MODS | Open or close the engine's mod manager (the normal F10 action) |
| HELP | Show a short control reference in the dock |
| GUIDE ON/OFF | Toggle the steering guide without issuing game input |
| MORE | Show the next dock page when the window cannot fit every control |

### Optional overworld catching

With Wilds of Kanto's overworld catching enabled:

- **HOLD: THROW** charges a throw. Release inside the dock to throw.
- **NEXT BALL** cycles the selected ball.

Stop walking before charging. Right-click, focus loss, leaving the dock, or
opening another screen cancels the charge. Enable a throw-button combo in
Wilds' settings if the dock asks for one. The dock keeps these
buttons in place but disabled when catching is unavailable.

## Options

Open **MODS → Mouse Adventure** to change defaults. The guide key works
in the overworld for the current session and yields to custom Game Boy bindings.

| Option | Default | Purpose |
| --- | --- | --- |
| HOLD TO MOVE | ON | Enables held steering |
| STEERING GUIDE | ON | Draws a line and arrow toward the cursor |
| DEAD ZONE | 6 | Pause radius around the player, in world pixels (2-16) |
| MOUSE MENUS AND DIALOGUE | ON | Enables UI clicks, contextual B and the dock |
| MOUSE ACTION BAR | ON | Reserves space for visible controller and Wilds controls |
| GUIDE HOTKEY | ON | Enables the configured guide key in the overworld |
| GUIDE KEY | G | Choose G, H or J. Native Game Boy bindings retain priority |
| DOCK SIZE | COMPACT | Compact, comfortable or large buttons and text |
| WHEEL NAVIGATION | ON | Scroll lists, adjust quantities and change supported tabs without confirming |
| EARLY DIALOGUE CLICK | OFF | Buffer one click for up to 0.35 seconds during a visible prompt |
| TILT/VOXEL CLICK VS HOLD | OFF | Release to interact, hold for about 0.18 seconds or drag to steer |
| PROJECTED PLAYER ANCHOR | OFF | Steer relative to the rendered player in tilt/voxel views (experimental) |
| FOUR-DIRECTION STEERING | OFF | Dominant cardinal direction instead of alternating diagonals |
| DEAD ZONE / DIRECTION | OFF | Show pause radius and current direction during a hold |
| HIGH-CONTRAST GUIDE | OFF | Add a black outline beneath the steering arrow |
| GUIDE THICKNESS | 1 | Steering line width, 1-4 window units |

## Compatibility and limitations

This public beta supports native battle commands, move selection, Safari
choices, level-up messages, party and bag lists, and Pokédex pages.
Use the dock if a replacement interface ignores direct clicks.

Flat 2D, TILT and voxel orbit levels 1–5 support steering. Use the voxel
mod’s own controls for free-look levels 6 and 7.

- TILT and voxel orbit use the centre of the view for steering and the
  four adjacent directions for interactions. **PROJECTED PLAYER ANCHOR**
  follows the rendered player near map edges. If projection fails, steering
  falls back to the centre. Use **INTERACT / A** for a hard-to-click follower.
- Native screens have the widest coverage. Recognized Modern Party, Bag,
  PC and Pokédex layouts, Gen1Party and Gen1Dex support selected clicks.
  On supported Pokédex entries, scrolling moves through notes, moves or tabs.
  Trainer badges are display-only.
- With **Kanto Gear** loaded, use its controls or the dock for Gen1BattleUI
  grids. Other replacement screens may require their own controls.
- If **Gen1Arena** backdrops overlap voxel battles, turn off **BACKDROPS**.
  If the overlap persists, save, disable Gen1Arena and restart.

## Help and feedback

Report problems on the [issue tracker](https://github.com/javi5cript/gen1recomp-mouse-adventure/issues).
Include your game, Gen1Recomp and Mouse Adventure versions, active mods,
camera mode, and steps to reproduce. A screenshot helps with click-target
or layout problems.

For release changes, see the [changelog](https://github.com/javi5cript/gen1recomp-mouse-adventure/blob/main/CHANGELOG.md).
For building or contributing, see the [development guide](https://github.com/javi5cript/gen1recomp-mouse-adventure/blob/main/docs/DEVELOPMENT.md).

## Credits and license

Gen1Recomp is developed by bryanthaboi and contributors. Compatibility work
references the modern UI projects maintained by piftee, Gen1WildUI and
Gen1BattleUI by wild1walker, Wilds of Kanto by YoDrehDenSwagAuf, and Kanto Gear
by AverageConsumer. These are separate projects with their own licenses;
they are not bundled or required for the basic mouse controls.

Mod code is licensed under [MIT](LICENSE). See
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for acknowledgments and notices.
No ROMs, game assets or third-party mods are included.
Pokémon and related names belong to their respective owners. This is an
unofficial fan project, not affiliated with Nintendo, Creatures, or Game Freak.
The MIT license grants no rights to their games, artwork or trademarks.
