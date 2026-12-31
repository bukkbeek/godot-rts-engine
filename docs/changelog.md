# Changelog

All notable changes are listed here, newest first. Every commit adds an entry.

## 0.6.0 (2026-12-31): Godot 4.8 and maintenance

### Upgrading from 0.5.0
- The project now targets **Godot 4.8**.
- `RTSMatchSettings.match_speed` is new and is what the skirmish menu's Game speed sets. `game_speed` keeps its meaning (training, construction and research only). If your code set `game_speed` to speed up the whole match, set `match_speed`.
- Units turn at their `turn_speed`. Before, the value was ignored and they snapped round.
- `RTSMatch.transfer_entity` now cancels the entity's orders and production and empties its garrison.
- No class, file or resource was renamed or removed.

### Added
- `RTSMatchSettings.match_speed`, `RTSEntity.is_targetable()`, `RTSSpatialGrid.max_entity_radius`, `RTSSaveGame.load_settings()`.
- Test runner options `--shard=1/4` and `--only=<name>`, and tests for every fix below.
- GitHub Actions workflow that checks the content and runs the tests.
- MIT license, at the root and inside the addon folder.
- Credits in the README. The project icon is now our own instead of the Godot logo.

### Fixed
- Units ignored a move, gather or build order while fighting an enemy they had picked themselves, and Stop did not end the chase.
- Units inside a building could still be attacked if they were the target when they went in.
- Units leaving a building together all stood on the same spot.
- The menu's Game speed only sped up training and construction.
- Defensive units followed enemies across the whole map. They now turn back at their leash.
- A unit sent to a place it cannot reach, such as the middle of a large building, never became idle.
- Recalling a control group after one of its units died raised an error and selected nothing.
- "Next idle worker" could pick a worker sheltering in a building.
- Very large buildings (radius above about 6 m) could be overlapped, missed by auto-targeting and missed by splash damage.
- Capturing a building refunded its queue to the new owner and left the old owner's population reserved.
- Loading a save slot that had been overwritten could use the old match settings.
- Bots counted the same enemy again every time they saw it, which skewed counter units, and could wait forever where an enemy used to be.
- The camera and HUD notices ran faster or slower with the game speed.
- Two tests failed now and then depending on timing: the 10-minute bot match and the save round trip.
- A save that cannot be loaded now says so instead of doing nothing.
- The command card shows "Taking shelter", and a tech's button turns off as soon as it is queued.

### Changed
- `plugin.cfg` carries the same version as this file (it had stayed at 0.4.0).
- The README describes the project as it is now: features, what is not included, sample content, tools, and what to copy into your own project.
- The design document's sections are in order and no longer mention the removed editor dock.

## 0.5.0 (2026-12-04): Step 5, polish

### Added
- Skirmish menu (`RTSSkirmishMenu`, the new main scene `samples/menu/skirmish_menu.tscn`): choose a map with a start-point preview, 2 to 4 players with name, human or computer, faction, color, team and difficulty, plus fog of war and game speed. `RTSMapInfo` describes a map; the samples are Riverside and Four Corners.
- `RTSSkirmish`: launch a map with settings from code, restart it, or go back to the menu.
- Pause menu (F10 or the Menu button): game speed, Resume, Restart, Main menu. P pauses, + and - change speed from 0.5x to 3x. The top bar shows the speed.
- Theme styles for option buttons, popups and text fields.
- Siege: `RTSWeaponData.targets` (any, units or buildings). Sample **Battering Ram** (smashes buildings, ignores units, shrugs off arrows) from the new **Siege Workshop**.
- Sample **Watch Tower** (wood and stone): shoots arrows, sees far.
- Bots use stone: towers toward the nearest enemy and at outlying drop-offs, then extra town centers next to free resources (`towers`, `max_town_centers`, `expand_workers` on `RTSAIProfile`). Bots add a workshop and a few rams once their army is big (`siege_ratio`, `siege_min_army`).
- Tests: the menu's rules, launching with the human in any seat, pause, speed, restart and returning to the menu, siege targeting, the bots' tower and expansion choices, garrison, icons and hotkeys (255 checks).

- Garrison: right-click a town center or watch tower to shelter units inside. Each one adds an arrow per shot; any order or the Ungarrison button lets them out, and they all come out if the building falls. Bots hide their workers from raids (`shelter_workers`). New `garrison_tags` and `garrison_arrows` on `RTSBuildingData`, order `GARRISON`.

- Icons: `RTSIconRenderer` renders a picture of every unit, building and tech from its own primitive scene (techs get `icon_scene`), plus command icons. Rendered with `tools/render_icons.gd`. The command card, production queue and selection panel show the icons. All sample content has icons.

- Command card hotkeys: every slot has a key by position (`R T Y U I`, `F G H J K`, `Z X C V B`), shown in the button corner and the tooltip. Rebindable as `rts_card_0` to `rts_card_14`.

- Save and load: `RTSSaveGame` saves the whole match (resources, techs, every entity with health, construction, production queue, carried load, orders and garrison, resource amounts, explored fog, the bots' progress) to `user://saves/`. Save game and Load game in the pause menu, Load saved game in the skirmish menu. Components add their own state with `save_state` and `load_state`.
- Tests: save and load round trip, selection, and the hand-made template workflow.

### Changed
- The README opens with a short note that the project was made with extensive use of AI.
- Removed the **RTS** editor dock. Units and buildings are made by hand from the templates; the user guide now walks through both step by step. `RTSContentFactory` is now `RTSContentCheck` (find and validate content only), with the new `tools/validate_content.gd`. Icons are rendered with `tools/render_icons.gd`.
- The editor opens the sandbox in the 3D view when the project opens (project setting `rts_engine/editor/startup_scene`, empty by default for other projects).
- The human can sit in any seat: the player controller, fog of war and camera follow `RTSMatch.get_local_player_id()` by default (`player_id` and `viewer_player_id` default to -1). The camera starts at the local player's base facing the map center.
- The end screen's Restart and Quit replay the setup and return to the menu.
- Bots only shelter workers that are close to the raid, and the 10-minute bot test counts sheltered workers.
- `tools/bot_match.gd` shows how many units are garrisoned.
- Arrows (`pierce`) do 20% against the new `siege` armor type.

### Fixed
- "Lambda capture at index 0 was freed" errors from the HUD (`rts_hud.gd` `_process`): each rebuild of the production queue left the old progress bar's updater behind. Live labels are now bound methods that check their objects and drop themselves when anything they show is gone. New HUD test.
- Shift-click selection raised "Trying to assign an array of type Array to Array[RTSEntity]" (`RTSPlayerController.click_select`). New test covers click, shift-click, double-click and box select.
- The Validate tab found nothing when scanning from `res://`.
- An error was logged for every team-colored mesh on the Compatibility renderer the first time it was colored.

## 0.4.0 (2026-12-03): Step 4, fog of war, minimap, performance and editor tools

### Added
- `RTSFogOfWar`: per-player vision grid shared with allies, with explored memory, drawn by a depth-based full-screen shader (`fog_of_war.gdshader`). Modes in `RTSMatchSettings.fog_of_war`: off, normal, explored. Enemy units hide outside vision; buildings and resources are remembered once seen. Selection, orders, overlay and minimap respect it.
- `RTSMinimap` in the HUD (bottom left): terrain, fog, colored entity dots, the camera view; click to move the camera, right click to order units.
- Editor **RTS** dock: Create tab (new unit or building from a template, wired into a faction and producer) and Validate tab (project-wide content check). Backed by `RTSContentFactory`.
- `tools/stress_test.gd`: 300 units plus 300 buildings, prints logic time per tick.
- Tests grew to 184 checks: fog of war, team color fallback, content factory.

### Changed
- Performance: enemy search inlined into `RTSSpatialGrid.find_nearest_enemy`, stat cache keyed by data then stat, navigation readiness checked once per frame. 600 entities in battle cost about 3.3 ms of logic per tick (was 4.8 ms).
- Sample maps: small detail meshes cast no shadows and fade out past 60 m. Both sample maps include fog of war.
- HUD: the selection panel moved right to make room for the minimap.

## 0.3.0 (2026-12-03): Step 3, computer bots and full matches

### Added
- Computer players (`ai/`): `RTSAIController` plus four modules, `RTSAIScout`, `RTSAIEconomy`, `RTSAIBuilder` and `RTSAIMilitary`. Bots train and spread workers, follow a build order, keep housing, add drop-offs and farms, research, pick counter units from the damage table, defend, attack in waves and retreat. Custom modules via `RTSAIModule`.
- `RTSAIProfile` (personality), `RTSAIBuildStep`, `RTSAIDifficulty` (Easy, Normal, Hard, Expert presets in `defaults/ai/`).
- Victory: `RTSVictoryCondition`, `RTSEliminationCondition` (conquest preset in `defaults/victory_conquest.tres`), `RTSMatch.check_victory`, `defeat_player`, `end_match`, signals `player_defeated` and `match_ended`. Teams win together.
- HUD: every player's color and status in the top bar, defeat notices, and a Victory or Defeat screen.
- Sample content: archer and archery range, three AI personalities (Balanced, Rusher, Boomer), and a 4-player 2 vs 2 map (`samples/skirmish_4p/`).
- `tools/bot_match.gd`: headless computer-vs-computer match with a timeline.
- Tests grew to 162 checks: victory, teams, AI economy, counter choice, a bot winning a match, and a 10-minute bot-vs-bot match.

### Changed
- Building placement moved into `RTSMatch` (`get_placement_error`, `place_building`, `snap_position`) so the player and the bots share the same rules. The controller's `grid_size` became `RTSMatch.placement_grid`.
- Melee does 60% (was 25%) and pierce 15% (was 10%) against buildings; the town center has 1 armor (was 3), so attacks can actually take a base.
- Sample map generator builds any number of bases, rotated to face the center.

### Fixed
- Workers blocked next to a busy source or drop-off waited forever; they now start working when stopped close by, or walk again.
- Projectiles crashed when the shooter or target died mid-flight.
- Team colors showed gray in crowded scenes on the Compatibility renderer; it now uses one material copy per player color.

## 0.2.0 (2026-12-03): Step 2, playable core slice

### Added
- Orders: `RTSOrder` (move, attack, attack-move, gather, build) and a per-unit order queue with Shift to queue.
- Components: `RTSMoverComponent` (navigation agent, avoidance, formations), `RTSAttackComponent` (stances, auto-targeting, projectiles, splash), `RTSGathererComponent`, `RTSBuilderComponent` (construct and repair), `RTSResourceSourceComponent`.
- `RTSNavigationBaker` with async rebakes and carving obstacles for buildings.
- `RTSSpatialGrid` for fast nearest-entity queries.
- `RTSCameraRig`: WASD, edge pan, zoom, rotate, map bounds.
- `RTSPlayerController`: click, box and double-click selection, control groups, smart right-click orders, attack-move, idle worker, building placement with ghost and validity.
- Flat, sharp-edged HUD built from data: resource bar, selection panel, command card with costs and reasons, production queue. World overlay for health and construction bars.
- Sample content: farm, storehouse, trees, berry bushes, gold and stone mines, and a 2-player sandbox map with mirrored resources.
- Neutral materials for foliage, gold, berries and fields.
- Tests grew to 105 checks: movement, order queue, gathering, placement, construction, combat and rally points.

### Changed
- `RTSUnitData.buildable` replaced by `RTSBuildingData.builder_tags` so resource files never form cycles.
- Factions start with five villagers. The house no longer has a production component.
- Darker, less washed-out sandbox lighting and toned-down materials.

### Fixed
- Team colors looked pastel; the shader now linearizes the instance color.
- Instanced child scenes were duplicated by the sample generator.
- Units kept chasing a target that had already been freed.

## 0.1.0 (2026-12-03): Step 1, architecture and data model

### Added
- `addons/rts_engine` plugin skeleton for Godot 4.7 (GDScript only).
- Data Resources:
  - `RTSResourceType`, `RTSCost`
  - `RTSEntityData`, `RTSUnitData`, `RTSBuildingData`
  - `RTSWeaponData`, `RTSDamageTable`
  - `RTSTechData`, `RTSStatModifier`
  - `RTSFactionData`, `RTSColorPalette`, `RTSCapRule`
  - `RTSPlayerSlot`, `RTSMatchSettings`
- Runtime:
  - `RTSMatch`: players, entity registry, spawning and starting entities.
  - `RTSPlayer`: resources, population, caps, techs and stat modifiers.
  - `RTSEntity`, `RTSUnit`, `RTSBuilding` (construction state).
  - `RTSComponent`.
- Components:
  - `RTSHealthComponent`: damage table and armor.
  - `RTSSelectableComponent`: selection ring.
  - `RTSTeamColorComponent`: instance-uniform tinting.
  - `RTSProductionComponent`: training and research queue, costs, refunds and population reservation.
- Team color shader with one shared material for all players.
- Neutral placeholder materials.
- Defaults:
  - food, wood, gold and stone
  - a palette of 8 muted player colors
  - a cap rule of 300 shared: 150, 100 or 75 per player
  - a damage table
- Unit and building template scenes built from primitive meshes.
- The "Kingdom" sample faction:
  - units: villager, spearman, pikeman
  - buildings: town center, house, barracks, blacksmith, storehouse
  - techs: wheelbarrow, padded armor, iron spears
- Sandbox scene for 2 players at 1920x1080.
- Headless test runner (`tests/run_tests.gd`) with 70+ checks.
- Sample generator (`tools/build_samples.gd`).
- Documentation: README, design, user guide and this changelog.
