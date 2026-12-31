# User Guide

How to use the RTS Engine framework and add your own content. For the internals, see [design.md](design.md).

### How it fits together

Everything in a game is made of two files:

- a **scene** (`.tscn`): what the thing looks like, plus small component nodes that give it abilities (Health, Mover, Attack, Gatherer, Builder, Production and so on);
- a **data resource** (`.tres`): its numbers and rules (id, cost, health, speed, weapons, what it trains), pointing at the scene.

A **faction** (`RTSFactionData`) lists the units, buildings and techs a player can use. A **map** is a 3D scene with an `RTSMatch` node, and **match settings** say who plays which faction. There are no menus or wizards to learn: you copy a template scene, create a data resource in the Inspector, and add it to a faction. The sample faction in `addons/rts_engine/samples/kingdom/` is a complete example of every step below. Open its files side by side with your own whenever you are unsure.

## 1. Setup

1. Copy `addons/rts_engine/` into your Godot 4.8 project.
2. Enable **RTS Engine** in **Project Settings > Plugins**.
3. Open `addons/rts_engine/samples/menu/skirmish_menu.tscn` and press **F6** to set up and play a match, or open a map such as `samples/sandbox/sandbox.tscn` and press **F6** to play it straight away.

## 2. Making a map

The quickest start is to duplicate `samples/sandbox/sandbox.tscn`. A map is any 3D scene that contains:

| Node | Why |
| --- | --- |
| `RTSMatch` (Node) | Runs the match. Set **Settings** to an `RTSMatchSettings` resource and **Map Half Size** to the playable area |
| One `Node3D` or `Marker3D` per player | Start positions. Assign them, in player order, to **Start Points** on the match |
| A `Node3D` for entities (optional) | Assign it to **Entities Root** to keep spawned units tidy |
| `RTSNavigationBaker` | Bakes the navmesh. Put the ground's `StaticBody3D` in the group `rts_navigation_source` |
| `RTSCameraRig` with a `Camera3D` child | The RTS camera |
| `RTSPlayerController` | Mouse and keyboard input for the human player. Point **Camera** at the camera |
| `RTSHud` (CanvasLayer) | The interface, including the minimap. Point **Controller** at the player controller |
| `RTSFogOfWar` (optional) | Fog of war for the human player. Without it, everything is visible |
| Light and `WorldEnvironment` | As in any 3D scene |

When the match starts, each player's faction `starting_entities` spawn at that player's start point. Buildings go on the point and units are lined up in front of them.

### Resource nodes

Trees, mines and berry bushes are ordinary entity scenes with an `RTSResourceSourceComponent` and `player_id = -1` (neutral). Drop the sample ones from `samples/nature/` into your map, or make your own: set **Resource** (for example `defaults/resource_types/wood.tres`) and **Amount**. A farm is a building with the same component and **Owner Only** turned on.

## Controls

| Input | Action |
| --- | --- |
| WASD or arrows, mouse at the screen edge | Pan the camera |
| Mouse wheel | Zoom |
| Q / E, or middle mouse drag | Rotate the camera |
| Left click, left drag | Select; drag selects units first |
| Double click | Select all visible of that type |
| Ctrl + 1 to 9, then 1 to 9 | Store and recall a control group |
| Right click | Smart order: move, gather, build or repair, attack, set rally point |
| Shift + right click | Queue the order |
| Attack Move button, then left click | Attack-move |
| Period | Select the next idle worker |
| Delete | Destroy the selection |
| Esc | Cancel placement or targeting |
| Minimap: left click or drag | Move the camera there |
| Minimap: right click | Send the selected units there |
| R T Y U I / F G H J K / Z X C V B | Command card buttons, by position (top row, middle row, bottom row). The letter shows in each button's corner. Rebind `rts_card_0` to `rts_card_14` in the Input Map |
| Right click an own town center or tower | Garrison the selected units (each adds an arrow); any order or the Ungarrison button lets them out |
| F10 or the Menu button | Pause menu: game speed, save, load, restart, back to the main menu |
| P or Pause | Pause or resume |
| + / - | Faster or slower game speed (0.5x to 3x) |
| Alt + Enter | Full screen (built into Godot 4.8) |

### Sample maps

| Map | Menu name | Players | Built-in setup (F6) |
| --- | --- | --- | --- |
| `samples/sandbox/sandbox.tscn` | Riverside | 2 | You against one computer player |
| `samples/skirmish_4p/skirmish_4p.tscn` | Four Corners | up to 4 | 2 vs 2: you and a computer ally against two computer players |

### The skirmish menu

`samples/menu/skirmish_menu.tscn` is the project's main scene. It is an `RTSSkirmishMenu` node with three exports:

- **Maps:** `RTSMapInfo` resources (name, description, scene, max players). To add your map, make a map scene with at least as many start points as **Max Players**, create an `RTSMapInfo` for it and add it here. The menu draws a preview from the scene's start points.
- **Factions:** the factions players can pick.
- **Base Settings:** match settings that hold everything except the players (palette, cap rule, damage table, resource types, victory conditions, AI difficulties). The menu copies them and fills in the players, fog and game speed.

Exactly one player must be human (any seat). The menu remembers the last setup while the game runs. The HUD's Restart replays the same setup, and Main menu returns here.

To start a match from your own code or UI instead, build an `RTSMatchSettings` and call:

```gdscript
RTSSkirmish.launch(get_tree(), "res://maps/valley.tscn", settings)
```

## 3. Match settings

Create a new **RTSMatchSettings** resource (or duplicate `samples/sample_match_settings.tres`):

- **Players:** 2 to 4 `RTSPlayerSlot` entries. Each slot has a name, faction, color (an index into the palette, 0 to 7), team (0 = free-for-all; players with the same number are allies), controller (human or computer), difficulty and an optional AI profile.
- **Resource Types:** usually the four in `defaults/resource_types/`.
- **Palette:** `defaults/default_palette.tres` (8 colors).
- **Cap Rule:** `defaults/default_cap_rule.tres`. A pool of 300 is split per player: 150, 100 or 75 each. Change the pools or add overrides per player count.
- **Damage Table:** `defaults/default_damage_table.tres`.
- **Victory Conditions:** `defaults/victory_conquest.tres` (lose every unit and building). See section 11.
- **Match Speed:** how fast the whole match runs when it starts (the menu's Game speed). Players can change it during the match. **Game Speed** is different: it multiplies training, construction and research only.
- **Fog Of War:** Off, Normal (unexplored is black, explored areas stay dim and remember buildings), or Explored (map revealed, enemy units hidden outside vision). Needs an `RTSFogOfWar` node in the map.
- **AI Difficulties:** the four files in `defaults/ai/` (Easy, Normal, Hard, Expert), in that order.

## 4. Adding a unit

This example adds a **Guard**, a soldier trained at the barracks. The same steps make any unit.

**Step 1: make a folder.** In the FileSystem dock, right-click `res://` > **New > Folder** and create, for example, `game/units/guard/`. Keep each unit's files together.

**Step 2: copy the template scene.**

1. In the FileSystem dock, open `addons/rts_engine/templates/`.
2. Right-click `unit_template.tscn` > **Duplicate...**, name it `guard.tscn`, and drag the copy into `game/units/guard/`.
   - Starting from a sample unit instead (for example `samples/kingdom/units/spearman.tscn`) works the same and gives you a finished model to change.
3. Never edit the template itself, so it stays a clean starting point.

**Step 3: shape the model.** Double-click `guard.tscn` to open it.

- The root node (an `RTSUnit`) stays as it is. Its **Data** field stays empty, because the data resource points at the scene, not the other way round.
- Change or add `MeshInstance3D` nodes for the look. Simple primitives (capsule, box, sphere, cylinder) are fine. The unit stands on the origin, faces **+Z** (along the blue axis), and is about 1.8 m tall.
- For parts that show the player's color, set **Material Override** to `addons/rts_engine/materials/team_cloth.tres` (partly tinted) or `team_full.tres` (fully tinted). Use the `neutral_*` materials for everything else.
- Keep the component nodes: **Health, Selectable, TeamColor, Mover, Attack**. They are plain child nodes and need no settings.
- For a **worker**, add two more components: select the root, click **+** (Add Child Node), search for `RTSGathererComponent` and add it, then do the same for `RTSBuilderComponent`.
- For a unit that never fights, you can delete **Attack**.
- Save the scene (Ctrl+S).

**Step 4: create the data resource.**

1. Right-click `game/units/guard/` > **New > Resource...**, search for **RTSUnitData**, and click **Create**.
2. Save it as `guard_data.tres`. It opens in the Inspector.

**Step 5: fill in the Inspector.** Fields are grouped, and every field has a tooltip.

| Group | Field | What to put |
| --- | --- | --- |
| Identity | **Id** | A unique lowercase id, for example `guard`. Code, saves and techs use it |
| | **Display Name**, **Description** | Shown in the interface |
| | **Tags** | Words that upgrades and the AI look for: `military`, `infantry`, `ranged`, `human` (can garrison), `villager` (can build) |
| | **Scene** | Drag `guard.tscn` here |
| Cost | **Cost** | Click `<empty>` > **New RTSCost**, open it, and add entries to **Amounts**: key `food`, value `40` (keys are resource ids: `food`, `wood`, `gold`, `stone`) |
| | **Build Time** | Seconds to train |
| | **Required Techs** | Techs that must be researched first (optional) |
| Stats | **Max Health**, **Armor Type**, **Armor**, **Vision Range**, **Radius** | Armor types are matched against weapon damage types in the damage table (`light`, `heavy`, `siege`, `building`) |
| | **Weapons** | Add an element and drag a weapon in, for example `samples/kingdom/weapons/spear.tres`, or make a new **RTSWeaponData** (damage, damage type, range, cooldown, projectile, what it may target) |
| Population | **Population Cost** | Usually 1 |
| Movement | **Move Speed**, **Turn Speed** | Meters and degrees per second |
| Economy (workers only) | **Gatherable**, **Gather Rate**, **Carry Capacity**, **Build Rate** | Add resource types from `defaults/resource_types/` to **Gatherable** |

Save (Ctrl+S).

**Step 6: hook it up.**

1. Open your faction resource (for example `samples/kingdom/kingdom_faction.tres`) and add `guard_data.tres` to **Units**.
2. Open the data of the building that should train it (for example `samples/kingdom/buildings/barracks_data.tres`) and add `guard_data.tres` to **Trains**.

**Step 7: give it an icon (optional).** Run `tools/render_icons.gd` (see [Icons](#icons) below), or drag any image into the data's **Icon** field. Without an icon, buttons show the name.

**Step 8: try it.** Open `samples/sandbox/sandbox.tscn` and press **F6**. Build or select the barracks: the Guard button is on its command card. Then run the content check (section 12) to catch anything missing.

Making a siege unit: give its weapon `damage_type = siege` and `targets = Buildings`. It then ignores units, and bots train a few once their army is big enough.

## 5. Adding a building

This example adds a **Guard House** that trains the Guard.

**Step 1: copy the template scene.** Duplicate `addons/rts_engine/templates/building_template.tscn` as `game/buildings/guard_house/guard_house.tscn`, the same way as for a unit. A sample building (for example `samples/kingdom/buildings/barracks.tscn`) is also a good start.

**Step 2: shape the model.** Open the scene.

- The root (an `RTSBuilding`) stays as it is. The building is centered on the origin. Make it about as wide as its footprint (step 4): 3 x 3 cells is 3 x 3 m with the default **Placement Grid** of 1 m on `RTSMatch`.
- Use `team_trim.tres` or `team_full.tres` on parts that show the player color.
- Keep **Health, Selectable, TeamColor**. Keep **Production** if the building trains units or researches techs, otherwise delete it.
- For a tower that shoots, add an `RTSAttackComponent` (and give the data a weapon in step 4).
- For a farm, add an `RTSResourceSourceComponent`, set its **Resource** to `food` and turn on **Owner Only**.
- Save.

**Step 3: create the data resource.** Right-click the folder > **New > Resource... > RTSBuildingData**, and save it as `guard_house_data.tres`.

**Step 4: fill in the Inspector.** The Identity, Cost and Stats groups work as for units (section 4, step 5). Set **Armor Type** to `building` and **Blocks Navigation** on. Then:

| Group | Field | What to put |
| --- | --- | --- |
| Placement | **Footprint** | Grid cells (x, z), for example 3 x 3 |
| Construction | **Builder Tags** | Units with one of these tags can build it (default `villager`) |
| Function | **Trains** | Units it produces: add `guard_data.tres` |
| | **Researches** | Techs it offers. This is what makes it a research building |
| | **Drop Off For** | Resources workers can drop here (resource types) |
| | **Population Provided** | Houses give 5, for example |
| | **Garrison Capacity**, **Garrison Tags**, **Garrison Arrows** | See [Garrison](#garrison) |
| | **Queue Size** | How many items fit in its production queue |

**Step 5: hook it up.** Add `guard_house_data.tres` to your faction's **Buildings**. Workers whose tags match **Builder Tags** now show it on their build card. If a unit it trains is new, add that unit to the faction's **Units** too.

**Step 6: try it.** Press **F6** in the sandbox, select a villager and build it. Then run the content check (section 12).

### Garrison

Give a building **Garrison Capacity** above 0. **Garrison Tags** limits who fits (the samples allow `human`, so rams stay out). **Garrison Arrows** is how many extra arrows each unit inside adds to the building's weapon. Units inside are safe until the building falls, then they all come out.

## 6. Adding a tech

1. Create an **RTSTechData**:
   - `id`, `cost`, `research_time`
   - `required_techs` (optional)
   - `modifiers`: one or more **RTSStatModifier** entries:
     - `stat`: the data property to change, for example `max_health`, `armor`, `move_speed`, `gather_rate` or `build_time`
     - `operation`: ADD, MULTIPLY or SET
     - `value`
     - `target_tags` and/or `target_ids` (if both are empty, the modifier affects everything)
2. Add it to your faction's **Techs**, and to the **Researches** list of the building that should offer it.
3. To make a tech unlock a unit or building, add the tech to that unit's or building's **Required Techs**.

## 7. Adding a faction

Create an **RTSFactionData**:
- list its units, buildings and techs
- **Bonuses**: permanent modifiers, for example `max_health ×1.1` for the `landmark` tag
- **Starting Entities**: repeat an entry to spawn more than one
- **AI Profiles**: personalities computer players of this faction pick from (optional, see section 10)

Assign the faction to a player slot.

## 8. Scripting against the framework

```gdscript
var rts := RTSMatch.current
var me := rts.get_player(0)
me.resources_changed.connect(func(id, amount): print(id, " = ", amount))

var tc := rts.get_entities(0).filter(func(e): return e.data.id == &"town_center")[0]
var production := tc.get_component(RTSProductionComponent) as RTSProductionComponent
if production.can_queue(villager_data):
    production.enqueue(villager_data)
else:
    print("Cannot train: ", production.get_queue_error(villager_data))
```

Useful signals:
- `RTSPlayer`: `resources_changed`, `population_changed`, `tech_researched`, `entity_counts_changed`
- `RTSMatch`: `match_started`, `entity_added`, `entity_removed`
- `RTSProductionComponent`: `queue_changed`, `item_started`, `item_completed`, `blocked`
- `RTSHealthComponent`: `health_changed`, `damaged`, `died`

### Saving and loading

The pause menu's **Save game** writes a quick save to `user://saves/quicksave`; **Load game** (and **Load saved game** in the skirmish menu) brings it back. From code:

```gdscript
RTSSaveGame.save_match(RTSMatch.current, "slot1")
RTSSaveGame.load_match(get_tree(), "slot1")
```

A custom component keeps its state across a save by overriding two functions:

```gdscript
func save_state(_saver: RTSSaveGame) -> Dictionary:
    return {"charge": charge}

func load_state(state: Dictionary, _saver: RTSSaveGame) -> void:
    charge = state.get("charge", 0.0)
```

To save a reference to another entity, store `saver.entity_index(entity)` and read it back with `saver.entity_at(index)`.

## 9. Placing entities by hand

You can also drop a unit or building scene straight into a map. Set its **Data** and **Player Id** in the Inspector, because template scenes do not carry data. It registers with the match automatically.

## 10. Computer players

Set a slot's **Controller** to Computer. The match adds an AI for it automatically.

**Difficulty** (`RTSAIDifficulty`, one file per level in `defaults/ai/`) decides how well the bot plays:

| Level | Thinks every | Gathers | First attack after | Extras |
| --- | --- | --- | --- | --- |
| Easy | 2.5 s | 70% | 10 min | Does not defend, research or counter |
| Normal | 1.5 s | 100% | 5.5 min | Defends and researches |
| Hard | 1.0 s | 100% | 3.3 min | Also picks counter units |
| Expert | 0.6 s | 120% | 2.5 min | Also knows where everything is |

**Personality** (`RTSAIProfile`) decides how it plays. The sample faction has three in `samples/kingdom/ai/`: **Balanced**, **Rusher** (few workers, early pressure) and **Boomer** (big economy first). A bot picks one of its faction's `ai_profiles` at random, unless its slot sets **AI Profile**.

To make your own personality, duplicate a profile and change:

- **Economy:** `worker_target`, `gather_weights` (share of workers per resource id), `farm_building`.
- **Build order:** a list of `RTSAIBuildStep` (item, how many to own, wait for this many workers). The bot saves up for each step in turn. If an item needs a building or tech first, the bot gets that first.
- **Army:** `army_units` (leave empty to use every military unit), `first_attack_size`, `attack_growth`, `retreat_ratio`, `defend_radius`, `target_weakest`, `siege_ratio` and `siege_min_army` (how much of the army may be siege, and from what army size).
- **Stone:** `towers` (how many defensive towers), `max_town_centers` and `expand_workers` (extra town centers next to free resources once the bot has that many workers). `tower_building` and `expansion_building` are found from your data when left empty.
- **Research:** `tech_priority`, `research_all`.

An empty profile still plays a full game with any faction: the AI reads everything from your data. Its worker is the first unit with **Gatherable** that some building trains; its army is every unit with weapons and no **Gatherable**.

**Custom behaviour:** write a script that extends `RTSAIModule`, implement `think(delta)`, and add it to the profile's **Custom Modules**. Use the helpers on `ai` (`ai.train(item)`, `ai.build(data, near)`, `ai.command_group(units, point)`, `ai.workers`, `ai.army`, `ai.known_enemies`).

**Watching bots:** `godot --headless --path . --script res://tools/bot_match.gd` plays a computer-vs-computer match and prints a timeline. Set `MAP=skirmish_4p`, `MINUTES=20` or `DIFF=1,3` to change it.

## 11. Victory and teams

A player is defeated when any of the match's **Victory Conditions** says so. The match ends when only allies are left, and they all win. The HUD then shows **Victory** or **Defeat** with Keep watching, Restart and Quit (connect `RTSHud.end_screen_action` to handle Restart and Quit yourself).

`RTSEliminationCondition` covers the usual rules:

- **Conquest** (default): counts units and buildings.
- **Landmarks:** turn off **Count Units** and set **Required Tags** to `landmark`. Losing every town center loses the game.

For anything else, extend `RTSVictoryCondition` and override `is_defeated(player, rts_match)`. Scripts can also call `RTSMatch.current.defeat_player(player)` or `player.resign()`.

Signals: `RTSMatch.player_defeated(player)`, `RTSMatch.match_ended(winners)`, `RTSPlayer.defeated`.

## 12. Checking content and icons

**Startup scene.** When the project opens, the editor shows the scene in the project setting `rts_engine/editor/startup_scene` in the 3D view (this repository uses the sandbox; F5 still runs the skirmish menu). Clear the setting to turn this off.

**Content check.** Every unit, building, tech, faction, AI profile and match settings resource can check itself. To check them all at once:

```
godot --headless --path . --script res://tools/validate_content.gd
```

It lists missing scenes, bad or duplicate ids, references to things that are not in the faction, and costs in unknown resources, and ends with a count. Pass a folder after `--` to check only part of the project. Run it after adding content and before you ship. The same check runs in the tests for the samples.

### Icons

Every unit, building and tech can have an **Icon**. You do not need to draw them: `tools/render_icons.gd` photographs each unit and building scene (and each tech's **Icon Scene**, a small scene you build from primitives like any other), saves `icons/<id>.png` next to the data, and sets the Icon. Re-render whenever you change a model. Rendering needs a GPU, so the first command runs without `--headless`:

```
godot --path . --script res://tools/render_icons.gd
godot --headless --path . --import
godot --headless --path . --script res://tools/render_icons.gd -- --assign
```

To change the size or the team color in the pictures, set `size` and `team_color` on `RTSIconRenderer` in your own script.

## 13. Fog of war and performance

Add an `RTSFogOfWar` node to the map (the samples have one) and pick a mode in the match settings. **Cell Size** (1 m) sets the detail; **Update Interval** (0.1 s) sets how often vision refreshes. The colors of unexplored and explored areas are exports too.

The framework is built for 150 units and 150 buildings per player in a 2-player match (the cap). To check your own content at that scale:

```
godot --headless --path . --script res://tools/stress_test.gd
```

It prints the game-logic time per physics tick (keep it under about 10 ms). Run it without `--headless` to measure rendering too. Keep unit meshes simple, reuse materials (the team color shader shares one material across players), and give tiny decorative meshes a visibility range.

## 14. Running the tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

The output must end with `ALL TESTS PASSED`. The whole run takes one to two minutes. Options go after a `--`:

- `-- --shard=1/4` runs a quarter of the tests. Start `1/4` to `4/4` in four terminals to finish sooner.
- `-- --only=garrison` runs only the tests with that word in their name.

On GitHub, `.github/workflows/tests.yml` runs the content check and all tests on every push to `main` and on every pull request.
