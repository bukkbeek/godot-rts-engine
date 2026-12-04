# Changelog

All notable changes are listed here, newest first. Every commit adds an entry.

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
