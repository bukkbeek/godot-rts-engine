# Design: Godot RTS Engine

This is the single source of truth for the framework's design. **Keep it current.** Anyone picking up the work, human or AI agent, should be able to continue from this file alone. When a decision changes, update it here in the same commit.

Last updated: 2026-12-03 (step 1 complete).

---

## 1. Goal

A **simple but powerful** framework for building Age of Empires-style 3D RTS games in Godot. Developers extend it with Resources and scenes, not engine code. It should be simple to use but robust enough to ship a good game on. Favor clarity over cleverness.

## 2. Decisions

| Topic | Decision |
| --- | --- |
| Engine | Godot **4.7**, Forward+ renderer, Jolt physics |
| Language | **GDScript only** (no C#) |
| Mode | Single player against computer bots. **No multiplayer.** |
| Players | 2 to 4 per match, free-for-all or teams |
| Caps | A pool of 300 is split per player: **150** with 2 players, **100** with 3, **75** with 4. This applies to population and, separately, to buildings. Configurable in `RTSCapRule` |
| Factions | Data-driven `RTSFactionData`. Players pick from a palette of **8 colors** |
| Ages | **None.** Progress comes from the tech tree |
| Tech tree | Techs are **researched at research buildings**. A building lists the techs it offers in `researches` |
| Art | **In-house primitive meshes only** (a human is a capsule, a building is boxes). No third-party assets |
| Look | Neutral, muted materials. Team color is used as an accent (roofs, cloth, shields) |
| UI | Crisp and clear, with **sharp, flat edges** (no rounded corners). Native **1920x1080** |
| Camera | **WASD** movement plus mouse (edge pan, wheel zoom, rotate) |
| Docs | `README.md` is the entry point. All docs live in `docs/`: `design.md` (this file), `user-guide.md`, `changelog.md` |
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
| `RTSFactionData` | A roster | `units`, `buildings`, `techs`, `bonuses`, `starting_entities` |
| `RTSColorPalette` | Player colors (8 by default) | `colors`, `names` |
| `RTSCapRule` | Caps by player count | `unit_pool`, `building_pool`, overrides |
| `RTSPlayerSlot` | One seat in a match | `faction`, `color_index`, `team`, `controller`, `difficulty` |
| `RTSMatchSettings` | Everything needed to start a match | `players`, `resource_types`, `palette`, `cap_rule`, `damage_table`, `game_speed` |

Every data class that can be misconfigured has `get_validation_errors() -> PackedStringArray`. Tests use it now, and the editor tools will use it in step 4.

### 3.3 Runtime (`core/`)

- **`RTSMatch`** (Node, one per map; `RTSMatch.current` is static):
  - creates an `RTSPlayer` per slot in `_enter_tree`
  - spawns starting entities (deferred) and emits `match_started`
  - keeps the entity registry: `register_entity`, `unregister_entity`, `get_entities`
  - `spawn_entity(data, player_id, position, yaw)`
  - `transfer_entity(entity, new_player_id)`
- **`RTSPlayer`** (Node, child of the match):
  - resources: `can_afford`, `spend`, `refund`, `add_resource`
  - population: used + reserved ≤ `min(provided, unit_cap)`
  - building cap
  - techs: `add_tech`, `can_research`, `is_unlocked`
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
| `RTSMoverComponent` | Done | `NavigationAgent3D` with RVO avoidance, `move_to`, `stop`, `face`, stuck detection. Falls back to straight-line movement when no navigation map exists. Keeps the spatial grid up to date |
| `RTSAttackComponent` | Done | Uses the data's `weapons`. Auto-targets through the spatial grid. Stances: AGGRESSIVE, DEFENSIVE, STAND_GROUND (default for workers), PASSIVE. Ranged weapons fire `RTSProjectile` (homing, optional splash). Buildings with weapons (town center) shoot too |
| `RTSGathererComponent` | Done | States IDLE, TO_SOURCE, GATHERING, TO_DROP_OFF. Carries up to `carry_capacity`, returns to the nearest constructed drop-off for that resource, then goes back. When a source runs out it looks for another within 20 m |
| `RTSBuilderComponent` | Done | Constructs foundations and repairs damaged buildings. After finishing a drop-off or a farm it starts gathering there automatically |
| `RTSResourceSourceComponent` | Done | Put on trees, mines, bushes or farms: `resource`, `amount`, `gather_multiplier`, `owner_only` (farms). The entity is destroyed when empty |
| `RTSGarrisonComponent` | Later | |

### 3.4.1 Orders

`RTSOrder` is a small Resource: `type` (MOVE, ATTACK, ATTACK_MOVE, GATHER, BUILD), `position`, `target`. `RTSUnit.issue(order, queue)` replaces or appends to the unit's queue. The unit asks each component `can_handle_order(order)`, calls `start_order` on the one that accepts, and the component calls `unit.complete_order()` when it finishes. Shift-click queues orders. To add a new order type, add a component that handles it; nothing else changes.

### 3.4.2 Navigation and space

- `RTSNavigationBaker` (a `NavigationRegion3D`) bakes the navmesh from the `rts_navigation_source` group (static colliders) and rebakes asynchronously when a blocking entity appears or disappears. Agent radius 0.5, height 2.0, cell 0.25.
- Every entity whose data has `blocks_navigation` (all buildings except farms) adds a carving `NavigationObstacle3D`.
- `RTSSpatialGrid` (8 m cells, `RTSMatch.current.grid`) answers "nearest enemy / source / drop-off" queries without scanning every entity.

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

### 3.5 Team color

`shaders/team_color.gdshader` takes `base_color`, `team_tint` (0 to 1) and an optional `team_mask` texture, plus `instance uniform team_color`. The component sets `team_color` per instance, so **one material is shared by all players** and still batches. Instance uniforms are not color-converted automatically, so the shader linearizes the sRGB value itself.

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
- **Tests:** add a check to `tests/run_tests.gd` for every rule. Run `godot --headless --path . --script res://tests/run_tests.gd`. It must print `ALL TESTS PASSED`.
- **Every commit** updates `docs/changelog.md`, and this file whenever the design changes.

## 5. Roadmap

| Step | Scope | Status |
| --- | --- | --- |
| 1. Architecture and data model | Addon layout, data Resources, runtime core, health, selection, team color and production components, templates, sample faction, sandbox, tests, docs | **Done** |
| 2. Playable core slice | RTS camera (WASD, edge pan, zoom, rotate), box and click selection, control groups, command queue, NavigationServer3D movement and formations, gathering and drop-off, building placement (ghost, grid, validity) and construction, combat, resource nodes (trees, mines, berries), HUD (flat, sharp-edged, 1080p) generated from Resources | **Done** |
| 3. Computer bots and full matches | Modular AI (economy, build orders, military, scouting), personalities and difficulty as Resources, 2 to 4 players with teams, win conditions | Next |
| 4. Scale and end-user tooling | Fog of war, minimap, performance pass (300 units plus 300 buildings at 60 fps: spatial grid, time-sliced AI, MultiMesh and LOD), editor creation wizard and validation dock, docs | Planned |

## 6. Open questions

- Should training be gated by the building cap? (Currently only placement will check `can_add_building()`.)
- Should a destroyed building refund its queue? (Currently yes, 100%.)
