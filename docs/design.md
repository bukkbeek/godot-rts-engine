# Design: Godot RTS Engine

This is the single source of truth for the framework's design. **Keep it current.** Anyone picking up the work, human or AI agent, should be able to continue from this file alone. When a decision changes, update it here in the same commit.

Last updated: 2026-12-31 (0.6.0: Godot 4.8 and maintenance).

---

## 1. Goal

A **simple but powerful** framework for building Age of Empires-style 3D RTS games in Godot. Developers extend it with Resources and scenes, not engine code. It should be simple to use but robust enough to ship a good game on. Favor clarity over cleverness.

## 2. Decisions

| Topic | Decision |
| --- | --- |
| Engine | Godot **4.8**, Forward+ renderer, Jolt physics |
| Language | **GDScript only** (no C#) |
| Mode | Single player against computer bots. **No multiplayer.** |
| Players | 2 to 4 per match, free-for-all or teams |
| Caps | A pool of 300 is split per player: **150** with 2 players, **100** with 3, **75** with 4. This applies to population and, separately, to buildings. Configurable in `RTSCapRule` |
| Factions | Data-driven `RTSFactionData`. Players pick from a palette of **8 colors** |
| Ages | **None.** Progress comes from the tech tree |
| Tech tree | Techs are **researched at research buildings**. A building lists the techs it offers in `researches` |
| Art | **In-house primitive meshes only** (a human is a capsule, a building is boxes). No third-party assets; if that ever changes, credit them in the README |
| Look | Neutral, muted materials. Team color is used as an accent (roofs, cloth, shields) |
| UI | Crisp and clear, with **sharp, flat edges** (no rounded corners). Native **1920x1080** |
| Camera | **WASD** movement plus mouse (edge pan, wheel zoom, rotate) |
| Docs | `README.md` is the entry point. All docs live in `docs/`: `design.md` (this file), `user-guide.md`, `changelog.md` |
| Computer players | Data-driven bots: personality in `RTSAIProfile`, skill in `RTSAIDifficulty` (Easy, Normal, Hard, Expert). Nothing faction-specific is hardcoded |
| Winning | `RTSVictoryCondition` resources; default is conquest (lose every unit and building). Allies win together |
| Fog of war | Per-player vision grid, shared with allies. Modes: off, normal (explored areas stay dim and remember buildings), explored (map revealed, enemies hidden outside vision) |
| Performance target | 300 units plus 300 buildings at 60 fps |
| Match flow | `RTSSkirmishMenu` (main scene) builds `RTSMatchSettings` and `RTSSkirmish.launch` loads the map with them. One human seat, any position. Game speed (0.5x to 3x) is `Engine.time_scale`, set from the pause menu or + / - |
| Workflow | Commit locally as each piece is finished, and add a changelog entry each time. The owner pushes |

## 3. Architecture

### 3.1 Layers

```
Data (Resources, .tres)        what things ARE     addons/rts_engine/data/
   |  referenced by
Scenes (.tscn)                 what things LOOK like and which components they HAVE
   |  root script
Runtime (Nodes)                what things DO      addons/rts_engine/core/, components/
```

- **Data** never references runtime nodes. Scenes do not reference their own data; `RTSMatch.spawn_entity` assigns it. This keeps resource files free of cycles.
- **Godot cannot load circular resource references.** For example, a unit's data must not list a building whose data lists that unit back. Relationships that would be two-way are stored on one side only. For example, `RTSBuildingData.builder_tags` says who may construct a building; units do not list the buildings they can build.

### 3.2 Data classes (`data/`)

| Class | Purpose | Key fields |
| --- | --- | --- |
| `RTSResourceType` | A resource such as food or wood | `id`, `starting_amount`, `color` |
| `RTSCost` | Resource amounts | `amounts: Dictionary[StringName, int]` |
| `RTSEntityData` | Base for units and buildings | `id`, `tags`, `scene`, `cost`, `build_time`, `required_techs`, `max_health`, `armor_type`, `armor`, `vision_range`, `radius`, `weapons` |
| `RTSUnitData` | A trainable unit | `population_cost`, `move_speed`, `gatherable`, `gather_rate`, `carry_capacity`, `build_rate` |
| `RTSBuildingData` | A building | `footprint`, `builder_tags`, `trains`, `researches`, `drop_off_for`, `population_provided`, `garrison_capacity`, `queue_size` |
| `RTSWeaponData` | An attack | `damage`, `damage_type`, `attack_range`, `cooldown`, `projectile_speed`, `splash_radius` |
| `RTSDamageTable` | Damage-type vs armor-type multipliers | `multipliers` |
| `RTSTechData` | A research item | `cost`, `research_time`, `required_techs`, `modifiers` |
| `RTSStatModifier` | A change to one numeric stat | `stat`, `operation` (ADD, MULTIPLY or SET), `value`, `target_ids`, `target_tags` |
| `RTSFactionData` | A roster | `units`, `buildings`, `techs`, `bonuses`, `starting_entities`, `ai_profiles` |
| `RTSColorPalette` | Player colors (8 by default) | `colors`, `names` |
| `RTSCapRule` | Caps by player count | `unit_pool`, `building_pool`, overrides |
| `RTSPlayerSlot` | One seat in a match | `faction`, `color_index`, `team`, `controller`, `difficulty`, `ai_profile` |
| `RTSMatchSettings` | Everything needed to start a match | `players`, `resource_types`, `palette`, `cap_rule`, `damage_table`, `game_speed` (training, building and research only), `match_speed` (the whole match, as `Engine.time_scale`), `victory_conditions`, `remove_defeated_entities`, `ai_difficulties` |
| `RTSVictoryCondition` | Base for "when has a player lost?" rules | `is_defeated(player, match)` |
| `RTSEliminationCondition` | Lose when nothing that counts is left (conquest, or landmark-only with tags) | `count_units`, `count_buildings`, `count_foundations`, `required_tags` |
| `RTSAIProfile` | A bot personality | `worker_target`, `gather_weights`, `build_order`, `farm_building`, `housing_margin`, `max_production_buildings`, `expand_bank`, `tech_priority`, `army_units`, `first_attack_size`, `attack_growth`, `retreat_ratio`, `defend_radius`, `scout`, `custom_modules` |
| `RTSAIBuildStep` | One step of an opening | `item` (unit, building or tech), `count`, `min_workers` |
| `RTSAIDifficulty` | Bot skill | `think_interval`, `gather_multiplier`, `worker_multiplier`, `army_multiplier`, `first_attack_time`, `defends`, `uses_counters`, `researches`, `omniscient` |

Every data class that can be misconfigured has `get_validation_errors() -> PackedStringArray`. The tests and `tools/validate_content.gd` use it.

### 3.3 Runtime (`core/`)

- **`RTSMatch`** (Node, one per map; `RTSMatch.current` is static):
  - creates an `RTSPlayer` per slot in `_enter_tree`
  - spawns starting entities (deferred) and emits `match_started`
  - keeps the entity registry: `register_entity`, `unregister_entity`, `get_entities`
  - `spawn_entity(data, player_id, position, yaw)`
  - `transfer_entity(entity, new_player_id)`: cancels orders and production (refunding the old owner) and empties the garrison first
  - building placement shared by the human and the bots: `snap_position`, `get_placement_error(player_id, data, position)`, `get_space_error`, `place_building`
  - victory: `check_victory()` every `victory_check_interval` seconds, `defeat_player`, `end_match`; signals `player_defeated`, `match_ended(winners)`; `elapsed` match time
  - creates an `RTSAIController` for each computer slot (`create_ai`, on by default)
- **`RTSPlayer`** (Node, child of the match):
  - resources: `can_afford`, `spend`, `refund`, `add_resource`
  - population: used + reserved ≤ `min(provided, unit_cap)`
  - building cap
  - techs: `add_tech`, `can_research`, `is_unlocked`
  - `is_defeated`, `has_owned_entities` (players who never owned anything are never checked), `resign()`, `is_human()`, `is_computer()`, `add_modifier()`
  - **stats:** `get_stat(data, stat)` applies faction bonuses and tech modifiers (ADD, then MULTIPLY, then SET). Results are cached per data id and stat, and the cache is cleared when a tech is researched
- **`RTSEntity`** (Node3D):
  - holds `data` and `player_id` (-1 = neutral)
  - registers itself with the match in `_ready`, then calls `_entity_ready()` on each child `RTSComponent`
  - `get_component(Type)`, `get_stat()`, `destroy()`
- **`RTSUnit`** and **`RTSBuilding`**: typed roots. A building has `is_constructed`, `construction_progress`, `add_construction_progress()` and `complete_construction()`. Only constructed buildings provide population or produce.

**Lifecycle:** `RTSMatch._enter_tree` creates the players. Each entity's `_ready` calls `register_entity`, then each component's `_entity_ready()`. If an entity is ready before the match exists, it registers deferred.

### 3.4 Components (`components/`)

A component is a direct child `Node` of an entity that extends `RTSComponent`. It reads numbers from the entity's data through `entity.get_stat()`, so upgrades apply automatically.

| Component | Status | Notes |
| --- | --- | --- |
| `RTSHealthComponent` | Done | Damage table, flat armor (minimum 1 damage), death destroys the entity, max HP follows upgrades |
| `RTSSelectableComponent` | Done | Group `rts_selectable` and a selection ring in the owner's color |
| `RTSTeamColorComponent` | Done | Sets the `team_color` instance uniform on every mesh that uses a ShaderMaterial |
| `RTSProductionComponent` | Done | One queue for units and techs. Pays when an item is queued and refunds when it is cancelled. Units reserve population when training starts, and the queue blocks with reason `"population"` when full. Spawns in front of the building. Has a rally point |
| `RTSMoverComponent` | Done | `NavigationAgent3D` with RVO avoidance, `move_to`, `stop`, `face` (at `turn_speed`), stuck detection. A move to an unreachable place ends where the path ends. Falls back to straight-line movement when no navigation map exists. Keeps the spatial grid up to date |
| `RTSAttackComponent` | Done | Uses the data's `weapons`. Auto-targets through the spatial grid. Any new order drops a target the unit picked itself. A DEFENSIVE unit chases up to `defensive_leash` from its post, then walks back. Stances: AGGRESSIVE, DEFENSIVE, STAND_GROUND (default for workers), PASSIVE. Ranged weapons fire `RTSProjectile` (homing, optional splash). Buildings with weapons (town center) shoot too |
| `RTSGathererComponent` | Done | States IDLE, TO_SOURCE, GATHERING, TO_DROP_OFF. Carries up to `carry_capacity`, returns to the nearest constructed drop-off for that resource, then goes back. When a source runs out it looks for another within 20 m |
| `RTSBuilderComponent` | Done | Constructs foundations and repairs damaged buildings. After finishing a drop-off or a farm it starts gathering there automatically |
| `RTSResourceSourceComponent` | Done | Put on trees, mines, bushes or farms: `resource`, `amount`, `gather_multiplier`, `owner_only` (farms). The entity is destroyed when empty |

### 3.4.1 Orders

`RTSOrder` is a small Resource: `type` (MOVE, ATTACK, ATTACK_MOVE, GATHER, BUILD), `position`, `target`. `RTSUnit.issue(order, queue)` replaces or appends to the unit's queue. The unit asks each component `can_handle_order(order)`, calls `start_order` on the one that accepts, and the component calls `unit.complete_order()` when it finishes. Shift-click queues orders. To add a new order type, add a component that handles it; nothing else changes.

### 3.4.2 Navigation and space

- `RTSNavigationBaker` (a `NavigationRegion3D`) bakes the navmesh from the `rts_navigation_source` group (static colliders) and rebakes asynchronously when a blocking entity appears or disappears. Agent radius 0.5, height 2.0, cell 0.25.
- Every entity whose data has `blocks_navigation` (all buildings except farms) adds a carving `NavigationObstacle3D`.
- `RTSSpatialGrid` (8 m cells, `RTSMatch.current.grid`, with `max_entity_radius` so large buildings are found by their edge) answers "nearest enemy / source / drop-off" queries without scanning every entity.

### 3.4.3 Player control and HUD (`controller/`, `ui/`)

- `RTSCameraRig`: WASD or arrows and screen-edge pan, wheel zoom (10 to 70 m), Q/E or middle-drag rotate, clamped to `RTSMatch.map_half_size`.
- `RTSPlayerController`:
  - left click or drag to select (drag prefers units), double-click selects every visible entity of that type, Ctrl+digit stores a control group, a digit recalls it
  - right click gives the smart order (`get_default_order`): gather a source, build or repair a friendly foundation, attack an enemy, otherwise move in formation; buildings set their rally point
  - the Attack Move button, then left click: attack-move. Period: next idle worker. Delete: destroy selection. Esc: cancel
  - building placement: a ghost of the building, grid snapping, and `get_placement_error` (building_cap, cannot_afford, blocked). Placing spends the cost, spawns a foundation and orders the selected builders to it
- `RTSHud` is built entirely in code from the data (no per-unit UI work):
  - top bar: resources, population (red when full), match timer, player color and name
  - selection panel (bottom left): single entity details or a grid of types with counts
  - command card (bottom right): orders, buildable buildings, trainable units and techs with costs and tooltips explaining why an item is unavailable; the production queue with a progress bar (click to cancel)
- `RTSWorldOverlay` draws health bars, construction progress and the drag rectangle.
- `RTSTheme`: flat `StyleBoxFlat`, corner radius 0, dark neutral panels, crisp text at 1920x1080.

- HUD live labels (health bar, status, queue progress) are bound methods with untyped parameters in `_dynamic_labels`, not lambdas. A lambda whose captured object was freed errors before its body runs, so each updater checks `is_instance_valid` and returns false to be dropped. Use the same pattern for any long-lived callback that refers to entities or controls.

### 3.4.4 Victory, defeat and teams

- A player is defeated as soon as **any** condition in `settings.victory_conditions` says so. An empty list means the match never ends by itself.
- When a player is defeated their AI stops and (with `remove_defeated_entities`) their remaining entities are destroyed.
- The match ends when every surviving player is an ally of every other (same non-zero `team`). The survivors are the winners. If nobody survives it is a draw.
- Teams: `RTSPlayer.is_ally` (same non-zero team). Allied units never fight, and allies can use each other's drop-offs. Validation rejects a match where everyone is on one team.

### 3.4.5 Computer players (`ai/`)

`RTSAIController` (a Node under the match, one per computer player) owns shared state and helper actions, and every `difficulty.think_interval` seconds runs its modules in order. Bots are staggered so they never think on the same frame. Each module is an `RTSAIModule` (`RefCounted` with `think(delta)`):

| Module | What it does |
| --- | --- |
| `RTSAIScout` | Remembers enemies its own entities can see (a slice of 40 lookers per tick, using `vision_range`), or everything with `omniscient`. Sends the fastest military unit (or a worker) past the enemy start points once |
| `RTSAIEconomy` | Trains workers up to `worker_target × worker_multiplier` (max 60% of the cap). Splits workers by `gather_weights`, shifted toward what the current build goal is missing and away from resources piling up in the bank (above 300 less, above 600 none, below 80 more). Sends idle workers to the nearest free source near a drop-off (2 per source, 1 per farm), and moves one worker per tick from an over-staffed to an under-staffed resource |
| `RTSAIBuilder` | Staffs unfinished and damaged buildings, keeps population room with the cheapest housing building, follows `build_order` (saving resources for the current step in `ai.reserved`, building the producer or researching the prerequisite first when needed), adds drop-offs where workers walk too far, builds farms when natural food runs out, adds production buildings when rich (a siege workshop only once the army has `siege_min_army` units), spends stone on `towers` (first toward the nearest enemy, then at outlying drop-offs) and on extra town centers up to `max_town_centers` next to the best unclaimed resource cluster once it has `expand_workers`, and researches techs. Tower and expansion buildings are found from the data unless the profile names them |
| `RTSAIMilitary` | Trains the army at every military building (keeps 2 queued), choosing units by strength for price, range, and counters against seen enemies from the damage table. Siege (a unit whose weapon only targets buildings) is trained only while it is below `siege_ratio` of an army of at least `siege_min_army`. States: GATHERING at a rally point, DEFENDING when enemies come within `defend_radius` of a building, ATTACKING the nearest (or weakest) enemy's known buildings once the army reaches the attack size and `first_attack_time` has passed. Retreats below `retreat_ratio`, then the next wave needs `attack_growth` times more units |

Priorities: workers spend first; the build order reserves what it needs; the army and research only spend what is not reserved. Custom behaviour: list extra `RTSAIModule` scripts in `profile.custom_modules`. The AI knows the faction only through data: its worker is the first trainable unit with `gatherable`, its army is every unit with weapons and no `gatherable`.

`tools/bot_match.gd` plays a headless bot-vs-bot match and prints a timeline for tuning. A 33-minute Normal vs Normal match on the sandbox ends with one bot winning by conquest.

### 3.4.6 Fog of war and minimap

- `RTSFogOfWar` (Node3D in the map, sets `RTSMatch.current.fog`) keeps two grids of `cell_size` metres for the viewing player (`viewer_player_id`, usually the human): **visible** now and **explored** ever. Every `update_interval` (0.1 s) it clears the visible grid and stamps a cached circle brush (`blend_rect`) for each entity owned by the player or an ally, sized by `vision_range`. No per-cell script loops.
- `shaders/fog_of_war.gdshader` draws it: a full-screen quad that rebuilds world position from the depth buffer and darkens unexplored (`unexplored_color`) and explored-but-not-visible (`explored_color`) ground, with smoothed edges. It works on Forward+, Mobile and Compatibility.
- Hiding: enemy **units** are hidden outside vision. **Buildings and resources** stay visible once explored (remembered). `is_entity_shown(entity)` is the single rule; the controller (selection, smart orders), world overlay and minimap all use it.
- `settings.fog_of_war`: `OFF`, `NORMAL`, `EXPLORED`. Bots never read the fog: they use their own memory (`RTSAIScout`) unless their difficulty is `omniscient`.
- `RTSMinimap` (Control, bottom left of the HUD, 220 px): ground, fog layer (`shaders/minimap_fog.gdshader` on the same images), a dot per shown entity in its player color (buildings bigger), and the camera view as a trapezoid. Left click or drag moves the camera; right click orders the selected units there. Redraws every 0.1 s.

### 3.4.7 Performance

Measured with `tools/stress_test.gd` (headless, 150 units plus 150 buildings per player, both armies fighting, 600 entities): game logic costs about **3.3 ms per physics tick** on average (p95 5 to 6 ms), well inside the 16.7 ms budget of 60 fps. What keeps it there:

- `RTSSpatialGrid` for every nearest-enemy, source and drop-off query, with the enemy scan inlined (no lambdas in hot loops).
- Stat lookups cached per player as `_stat_cache[data][stat]` (no string keys), and cleared only when a modifier changes.
- Auto-targeting and AI thinking are time-sliced and staggered between entities and bots.
- `RTSMoverComponent` checks once per physics frame whether navigation is ready, not once per unit.
- Rendering: one shared team color material per mesh (instances batch), small detail meshes (under 0.5 m) cast no shadows and fade out past 60 m (`visibility_range_end`). Fog is two small image uploads every 0.1 s.

`tools/stress_test.gd` options: `SECONDS`, `UNITS`, `BUILDINGS`, plus `AVOID=0`, `NAV=0` and `DISABLE=<component>` to isolate costs. Run it without `--headless` to include your GPU's rendering time.

### 3.4.8 Editor tools (`editor/`)

The plugin adds no docks or menus (removed in 0.5.0 at the project owner's request): content is made by hand, by duplicating `templates/unit_template.tscn` or `templates/building_template.tscn` and creating the data resource in the Inspector. The user guide (sections 4 and 5) is the step-by-step reference, and the test "templates: a new unit and building made by hand" follows the same steps in code.

- `RTSContentCheck` (plain `@tool` class): `find_content(root)` lists RTS resources by reading each `.tres` header (`VALIDATED_CLASSES`, including plain `RTSEntityData` such as trees and mines); `validate_project(root)` returns every problem their `get_validation_errors()` reports. `tools/validate_content.gd` prints them and exits with 1 when any exist.
- Icons: `RTSIconRenderer` (see 3.4.12), run through `tools/render_icons.gd`.
- `plugin.gd` opens `rts_engine/editor/startup_scene` (if set) in the 3D view once per editor run, after the file system scan and the restore of last-open scenes.

### 3.4.9 Match flow: skirmish menu, pause and speed

- `RTSMapInfo` (data): `display_name`, `description`, `scene_path`, `max_players`, optional `preview`.
- `RTSSkirmishMenu` (ui, Control built in code): lists `maps`, offers `factions`, and copies `base_settings` for everything except the players. A seat is a Dictionary (name, human, faction, color, team, difficulty). Rules: 2 to the map's `max_players` seats, exactly one human, unique colors (picking a taken color swaps it), and `RTSMatchSettings.get_validation_errors()` must pass. The preview instantiates the map scene once and reads the `RTSMatch` start points and `map_half_size`. The setup is kept in a static so it survives a trip into a match and back.
- `RTSSkirmish` (core, static helpers): `launch(tree, scene_path, settings)` instantiates the map, sets `RTSMatch.settings` before it enters the tree, and swaps it in as the current scene on the next idle frame. It remembers the launch for `restart(tree)`; `leave(tree)` goes to `menu_scene_path` (set by the menu) or quits. All of them clear pause and reset `Engine.time_scale`; a launched match then starts at `settings.match_speed`.
- Local seat: `RTSMatch.get_local_player_id()` is the first human slot. `RTSPlayerController.player_id`, `RTSFogOfWar.viewer_player_id` default to -1, meaning "the local player", and `RTSCameraRig.start_at_local_player` moves the camera to that player's start point, facing the map center. With no human, the fog is off (spectating).
- Pause and speed live in `RTSHud` (which runs with `PROCESS_MODE_ALWAYS`): F10 or the Menu button opens the pause menu (pauses the tree; speed buttons, Resume, Restart, Main menu or Quit), P pauses without the menu, + / - step through `RTSHud.SPEEDS`. The end screen's Restart and Quit go through `RTSSkirmish` unless `end_screen_action` is connected. New input actions: `rts_menu`, `rts_pause`, `rts_speed_up`, `rts_speed_down`.

### 3.4.10 Siege and defenses

- `RTSWeaponData.targets` (`ANY`, `UNITS`, `BUILDINGS`) limits what a weapon may hit. Auto-targeting passes it to `RTSSpatialGrid.find_nearest_enemy(entity, radius, targets)`, attack orders on the wrong kind are refused, and the smart right-click falls back to a move. `can_target(entity)` is the single rule.
- Sample siege: the **Battering Ram** (`siege` damage, x3 against buildings, `targets = BUILDINGS`, armor type `siege`, 2 population) from the **Siege Workshop**. The damage table gives `pierce` only 0.2 against `siege`, so arrows barely scratch rams and infantry has to deal with them.
- Sample defense: the **Watch Tower** (50 wood, 125 stone), a building with tower arrows and long vision. It is the faction's stone sink besides the town center.

### 3.4.11 Garrison

- `RTSBuildingData.garrison_capacity`, `garrison_tags` (empty = any unit) and `garrison_arrows` (extra arrows per shot per unit inside). `RTSBuilding` owns the list (`garrison`, `can_garrison`, `garrison_unit`, `ungarrison`, `ungarrison_all`, signal `garrison_changed`).
- Order `GARRISON`, handled by `RTSMoverComponent` (every unit has one, so existing unit scenes need no change): walk to the building, then enter.
- A garrisoned unit (`RTSUnit.garrisoned_in`) is hidden, its processing is disabled and it is removed from the spatial grid, and `is_targetable()` is false, so nothing can target it and attackers lose it. It still counts for population and victory. Fog of war leaves it hidden.
- Any new order to a garrisoned unit brings it out first. Destroying the building lets everyone out. Ungarrison sends units to the rally point when there is one.
- Player: right-click an own building that has room (after the gather and build checks); the Ungarrison button on the building's command card. AI: with `profile.shelter_workers`, workers near a raid of 2 or more enemies that outnumber the defenders shelter in buildings within reach, and come out when the threat is gone or after 40 s (then 30 s before sheltering again). Garrisoned units are left out of `ai.workers` and `ai.army`.
- Samples: Town Center (15) and Watch Tower (5), units tagged `human` only.

### 3.4.12 Icons (`RTSIconRenderer`)

In-house icons, rendered from the same primitive scenes the game uses, so the HUD shows pictures instead of text.

- `RTSIconRenderer` (`editor/`, `@tool`, works at runtime too) loads a scene into an off-screen `SubViewport` with its own world, a transparent background, a key and fill light and filmic tonemapping. It strips the scene's scripts (nothing registers with a match), tints team-colored materials with `team_color` (the material-copy path, so it works on every renderer), frames the meshes' combined AABB from a three-quarter view (`yaw` 35°, `pitch` 28°, `fov` 30°), renders at 2x and downsamples, then adds a thin dark outline so icons read on any panel. Default size 128 px.
- Files: `<data folder>/icons/<id>.png` (`icon_path_for`). Units and buildings use `data.scene`; techs use the new `RTSTechData.icon_scene`. Command icons (`stop`, `attack_move`, `ungarrison`) are rendered from `defaults/icons/props/*.tscn` into `defaults/icons/` (`render_folder`).
- `assign_icons(root)` points each resource at its imported PNG and saves it. PNGs must be imported first (the editor does this on scan; from the command line run `--import`).
- Rendering needs a real renderer: run `tools/render_icons.gd` without `--headless`. Pipeline for the samples: `build_samples.gd` (builds scenes and props, assigns existing icons) → `render_icons.gd` → `--import` → `build_samples.gd` again.
- HUD: command card buttons, the production queue, the group selection grid and the single selection portrait show icons when a resource has one (`RTSHud.decorate_icon_button`), and fall back to text when it does not.

### 3.4.13 Command card hotkeys

The command card is a 5 x 3 grid. Each slot has an input action, `rts_card_0` to `rts_card_14`, created by `RTSInput.ensure_actions()` with keys that mirror the grid on the keyboard and stay clear of the camera (WASD, Q/E) and pause (P): `R T Y U I` / `F G H J K` / `Z X C V B`. Because hotkeys follow position, every unit, building and tech gets one for free and nothing per-item has to be configured. The key letter is drawn in the slot's corner and appended to the tooltip's first line; `RTSInput.card_key_label(i)` reads the current binding, so rebinding in the Input Map updates the labels. `RTSHud.press_card_slot(i)` presses a slot (disabled and empty slots are ignored). Hotkeys are off while the game is paused or the pause menu is open, and Ctrl+key is left to control groups.

### 3.4.14 Save and load (`RTSSaveGame`)

- A save is two files in `user://saves/`: `<name>.rtssave` (the state, a Dictionary written with `var_to_str`, so it is readable text) and `<name>.settings.tres` (a copy of the match settings). `RTSSaveGame.VERSION` is stored; newer saves are refused.
- `save_match(rts, name)` captures: map scene path, `elapsed`, per player resources, researched techs (by resource path), defeat, and the bot's build order step, attack waves and profile; per entity its data path, owner, position, yaw, construction state, garrison and orders. Links between entities (order targets, rally targets, garrisons) are saved as indices into the saved entity list (`entity_index`, `entity_at`). The explored fog is a PNG buffer.
- Components save their own state through the virtual pair `RTSComponent.save_state(saver) -> Dictionary` and `load_state(state, saver)`, keyed by the component's node name. Implemented by health, production (queue, progress, rally; a started unit reserves its population again), resource source (amount left), gatherer (carried load) and attack (stance). A custom component adds its state the same way.
- `load_match(tree, name)` instantiates the saved map, frees the map's own entities (trees, mines, placed buildings: the save has them all), sets `settings`, `spawn_starting_entities = false` and `RTSMatch.restore_state`, then swaps the scene in. `RTSMatch._start()` calls `apply()` (spawn everything, then components, garrisons, orders, defeat, fog), creates the bots and then calls `apply_ai()`.
- Not saved: selection, control groups, camera, projectiles in flight and the bots' short-lived plans (they re-plan within a second).
- UI: the pause menu has **Save game** and **Load game** (one quick-save slot, `RTSHud.QUICK_SAVE`); the skirmish menu has **Load saved game**.

### 3.5 Team color

`shaders/team_color.gdshader` takes `base_color`, `team_tint` (0 to 1) and an optional `team_mask` texture, plus `instance uniform team_color`. The component sets `team_color` per instance, so **one material is shared by all players** and still batches. Instance uniforms are not color-converted automatically, so the shader linearizes the sRGB value itself.

The **Compatibility** renderer does not handle instance uniforms reliably in crowded scenes, so there the component swaps in one cached material copy per player color (`use_material_color`). Forward+ and Mobile keep the single shared material.

Shared materials are in `materials/`:
- team-tinted: `team_full`, `team_cloth`, `team_trim`
- neutral: `neutral_stone`, `neutral_wood`, `neutral_metal`, `neutral_skin`, `neutral_ground`, `neutral_foliage`, `neutral_gold`, `neutral_berry`, `neutral_field`

### 3.6 Production rules (AoE-style)

1. An item can be queued only if all of these hold:
   - the building is constructed
   - the item is in the building's `trains` or `researches` list
   - it is unlocked (faction roster plus required techs)
   - the tech is not already researched or in progress
   - the queue is not full
   - the player can afford it
2. The cost is paid when the item is queued. Cancelling refunds 100%.
3. A unit can start training only if the player has free population. Starting reserves the population, and spawning releases it (the living unit then counts instead).
4. The duration is `get_stat(build_time)` or `research_time`, divided by `game_speed`.

## 4. Conventions

- **Class names** start with `RTS`. **File names** are snake_case versions of the class name.
- **Ids** are `StringName`, lowercase snake_case (`&"town_center"`). Ids must be unique within a faction.
- **Doc comments:** use `##` on every class and public member, so they show in Godot's built-in help.
- **No autoloads.** Reach the running match through `RTSMatch.current`.
- **Static typing everywhere.**
- **Signals for state changes** (`resources_changed`, `population_changed`, `queue_changed` and so on) so the UI and AI never poll.
- **Placeholder art** is built by `tools/build_samples.gd` from primitives. Re-run it after changing sample definitions:
  ```
  godot --headless --path . --script res://tools/build_samples.gd
  ```
- **Tests:** add a check to `tests/run_tests.gd` for every rule. Run `godot --headless --path . --script res://tests/run_tests.gd`. Tests are independent of each other, so `-- --shard=1/4` splits the run. GitHub Actions (`.github/workflows/tests.yml`) runs them on every push to `main` and every pull request. It must print `ALL TESTS PASSED`.
- **Every commit** updates `docs/changelog.md`, and this file whenever the design changes.

## 5. Roadmap

| Step | Scope | Status |
| --- | --- | --- |
| 1. Architecture and data model | Addon layout, data Resources, runtime core, health, selection, team color and production components, templates, sample faction, sandbox, tests, docs | **Done** |
| 2. Playable core slice | RTS camera (WASD, edge pan, zoom, rotate), box and click selection, control groups, command queue, NavigationServer3D movement and formations, gathering and drop-off, building placement (ghost, grid, validity) and construction, combat, resource nodes (trees, mines, berries), HUD (flat, sharp-edged, 1080p) generated from Resources | **Done** |
| 3. Computer bots and full matches | Modular AI (economy, build orders, military, scouting), personalities and difficulty as Resources, 2 to 4 players with teams, win conditions, end screen, 4-player sample map | **Done** |
| 4. Scale and end-user tooling | Fog of war (the AI already only acts on what it has seen), minimap, performance pass (300 units plus 300 buildings at 60 fps: spatial grid, time-sliced AI, caches, LOD), editor creation wizard and validation dock (the dock was removed in step 5 in favor of the manual template workflow), docs | **Done** |
| 5. Polish | Skirmish setup menu and match flow, pause menu and game speed, a siege unit and workshop, watch towers, bots that use siege and stone (towers, extra town centers), garrison, icon renderer, command hotkeys, save and load, docs | **Done** |
| 6. Maintenance | Godot 4.8, bug fixes, continuous integration, credits | **Done** |

## 6. Open questions

- MultiMesh rendering for very large unit counts was not needed to reach the target; it stays an option if a game needs thousands of units.
- Fog of war is computed for one viewer. A spectator mode that switches viewers would only need to change `viewer_player_id` and call `refresh()`.

- Should training be gated by the building cap? (Currently only placement will check `can_add_building()`.)
- Should a destroyed building refund its queue? (Currently yes, 100%.)
