# Changelog

All notable changes are listed here, newest first. Every commit adds an entry.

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
