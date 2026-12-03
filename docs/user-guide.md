# User Guide

How to use the RTS Engine framework and add your own content. For the internals, see [design.md](design.md).

## 1. Setup

1. Copy `addons/rts_engine/` into your Godot 4.7 project.
2. Enable **RTS Engine** in **Project Settings > Plugins**.
3. Open `addons/rts_engine/samples/sandbox/sandbox.tscn` and press **F6** to see it running.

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
| `RTSHud` (CanvasLayer) | The interface. Point **Controller** at the player controller |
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

## 3. Match settings

Create a new **RTSMatchSettings** resource (or duplicate `samples/sample_match_settings.tres`):

- **Players:** 2 to 4 `RTSPlayerSlot` entries. Each slot has a name, faction, color (an index into the palette, 0 to 7), team (0 = free-for-all; players with the same number are allies) and controller (human or computer).
- **Resource Types:** usually the four in `defaults/resource_types/`.
- **Palette:** `defaults/default_palette.tres` (8 colors).
- **Cap Rule:** `defaults/default_cap_rule.tres`. A pool of 300 is split per player: 150, 100 or 75 each. Change the pools or add overrides per player count.
- **Damage Table:** `defaults/default_damage_table.tres`.

## 4. Adding a unit

1. **Scene:** duplicate `addons/rts_engine/templates/unit_template.tscn` (or a sample unit). Replace or reshape the meshes. Leave the components (Health, Selectable, TeamColor) as children of the root.
   - Use `materials/team_cloth.tres` or `team_full.tres` on parts that should show the player color, and the `neutral_*` materials elsewhere.
2. **Data:** create a new resource of type **RTSUnitData**:
   - `id`: unique, for example `archer`
   - `tags`: for example `infantry` or `ranged` (used by upgrades and the AI)
   - `scene`: your new scene
   - `cost`: create an **RTSCost** and add entries such as `food: 25`, `wood: 45`
   - `build_time`, `max_health`, `armor_type`, `armor`, `radius`, `move_speed`, `weapons`
   - `required_techs`: techs needed before it can be trained (optional)
3. **Hook it up:**
   - add it to your faction's **Units**
   - add it to a building's **Trains** list
4. Run the tests. The faction validation reports anything missing.

## 5. Adding a building

1. **Scene:** duplicate `templates/building_template.tscn`. It already has a **Production** component, which you can delete if the building never trains or researches.
2. **Data:** create an **RTSBuildingData**:
   - `footprint`: grid cells (x, z)
   - `builder_tags`: which units can build it (default `villager`)
   - `trains`: units it produces
   - `researches`: techs it offers (this is what makes it a research building)
   - `drop_off_for`: resources villagers can drop here
   - `population_provided`: houses use 5, for example
3. Add it to your faction's **Buildings**.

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

## 9. Placing entities by hand

You can also drop a unit or building scene straight into a map. Set its **Data** and **Player Id** in the Inspector, because template scenes do not carry data. It registers with the match automatically.

## 10. Running the tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

The output must end with `ALL TESTS PASSED`.
