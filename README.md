# The Absolute Wonder of Norkelp

A single-player isometric action RPG, made in Godot. Grunch, a small robot, goes from world to world, each one deeper and
harder, for loot and body parts to wear, and has a home of his own to build. This is the 3D version; it replaces the 2D one.

**Private repo.** The game's downloads are public, on [itch.io](https://killgorack.itch.io/the-absolute-wonder-of-norkelp) and
killgorack.com; the source is not. Art and sounds by others, with their licenses, are listed in `ATTRIBUTION.md`.

## Running it

1. Install Godot 4.7 (the standard version, not .NET).
2. Clone the repo, and import `project.godot` in Godot's Project Manager.
3. Wait for the first import: it makes the `.godot/` folder, which is not in the repo.
4. Press F5. The keys are listed (and changed) in the menu's Settings.

## Not in the repo

| What | Where it is |
|---|---|
| Blender files of the monsters, drops, body parts, most props | `~/dev/blender/renders/Norkelp/` |
| Blender files of the tiles, NPC, crystal bug, barrel, crate, computer parts | `~/dev/blender/renders/` |
| The publish script | `~/dev/godot/_publish_workflows/` |
| Exported builds | `binaries/`, made again by publishing |
| Characters and settings | Godot's user data folder (**Project > Open User Data Folder**) |

None of these are needed to run or change the game: the exported models (`.glb`) are in the repo. The Blender files are needed
to export a model again.

## Where things are

| Folder | Holds |
|---|---|
| `level/` | `world_layout.gd` plans a world from a seed (the same map the 2D game makes), `world.gd` builds it and runs what happens in it, `game.gd` has life, travel, attacks and buffs, `home_builder.gd` is the Build icon at home, `rehearsal.gd` draws everything once behind the first black screen so nothing stutters later (add new monsters and effects to it), `themes/` one file per kind of world, `starter_home.cfg` the home a new character gets (a copy of a character's `home.cfg`) |
| `globals/` | Stats, inventory, characters, quests, controls, music, the Discord status |
| `tiles/` | The blocks (`blocks.glb`), the trees, and a material per texture in `materials/` |
| `character/` | Grunch. `body.gd` colours the worn parts, `walker.gd` is shared with the monsters |
| `monsters/` | The spider, scorpion, crystal bug and tank, the boss Insolitus (in an arena below every 25th depth), their grades and skins, `difficulty_ramp.tres` (how depths get harder) |
| `npcs/` | Ned, who gives quests in the stitched worlds and pays for them at home, and the gear over his head (`quest_marker.gd`) |
| `quests/` | `data/` holds one file per quest, `items/` the things only quests ask for; both filled in through the Inspector. `kill_goal.gd` and `collect_goal.gd` are the kinds of goal |
| `combat/` | The shots, waves, lightning, fireball, explosion and the buffs' mark on the floor. `puff.gd` has every attack's particles and their colours, `floor_mark.gd` the burns they leave, `strike_mark.gd` the warning before a boss's lightning |
| `items/`, `skills/`, `weapons/`, `buffs/` | One `.tres` per item, skill, attack and buff, as in the 2D game |
| `props/` | The chests, waypoint, hearth, barrels, crates and lamp posts (how many: `level/themes/`) |
| `ui/`, `graphics/`, `audio/` | The interface, its pictures, music and sounds |
| `_dev/` | Export scripts, the affix table for the site, and this project's own `grunch.blend` (Norkelp's, turned 5° to face straight ahead) |

Numbers in stats and `.tres` files stay in the 2D game's pixels: 64 px there is 1 metre here (`World.PX`).
A tile keeps the coordinates it has in the 2D game's atlas: (column = shape, row = materials).

## Adding a quest

1. In the FileSystem panel, right-click a file in `quests/data/` and choose **Duplicate...**.
2. Double-click the new file and change it in the Inspector. Hold the mouse over a name to see what it does.
3. For several pages of talk, put `---` on a line of its own between them.
4. **Goal**: click it and pick **New KillGoal** or **New CollectGoal**. A CollectGoal has a row for each thing to find (**Things**: Add Element, then New QuestFind): the item, how many, how rare and what drops it. A new thing to find is an ItemData file in `quests/items/`; duplicate one there.
5. Save with Ctrl+S. The game picks up every file in the folder.

Ned offers the next quest while others are still under way, in the order of the file names. To make one wait for another, set its **After**. The counts carry on from world to world, and he pays at home for all that are done. Don't rename a file players may already have: saves know it by that name.

## Publishing

**Project > Tools** in the editor has five entries, and each asks first:

- **Publish to itch...** and **Publish to killgorack.com...** export the Linux and Windows builds into `binaries/` and replace the ones there.
- **Push affixes to killgorack.com...** replaces the site's Norkelp Affixes table: each prefix, suffix and Bespoke stat, its lowest and highest roll, and the item level that reaches the highest. Edit the numbers in Godot, not on the site: a push overwrites them there.
- **Clear all game data...** deletes this computer's characters, home chest and shop. The audio and key settings stay.
- **Reset all quests...** lets every character do every quest again; nothing else changes. Close the game first.

Raise `config/version` in `project.godot` for a new release: itch shows it. The work is done by
`~/dev/godot/_publish_workflows/publish_game.py --game norkelp`.

In a material's `.tres`, write whole numbers with a point (`1.0`): the exported game drops a shader's `1`.

## After changing something in Blender

Run from this folder, then go back to Godot, which imports it by itself. The scripts never save the `.blend`.

```
blender -b _dev/grunch.blend -P _dev/export_grunch.py
blender -b -P _dev/export_monsters.py
blender -b -P _dev/export_props.py
blender -b ~/dev/blender/renders/Characters/Sessions/character_organized.blend -P _dev/export_npc.py
blender -b -P _dev/export_parts.py
blender -b -P _dev/export_drops.py
blender -b ~/dev/blender/renders/ISO_Tilesheets/Sessions/iso_tileset_factory_native_angle.blend -P _dev/export_tiles.py
```

`export_tiles.py` writes `tiles/materials/` again, so change a tile's look in Blender, not there.
