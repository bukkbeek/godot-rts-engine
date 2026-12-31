# Godot RTS Engine

> [!NOTE]
> **Made with extensive use of AI.** This project was built with a lot of help from AI tools. If that is not for you, no hard feelings, and now you know up front. If you are happy with that, welcome, and have fun building!

A simple, data-driven, plug-and-play framework for building Age of Empires-style 3D real-time strategy games in **Godot 4.8** with **GDScript**.

Units, buildings, techs and factions are Godot Resources (`.tres`) plus scenes (`.tscn`). To add a unit you duplicate a template scene, change the model, fill in a Resource, then list it in a faction and in the building that trains it. There is no engine code to touch.

**Current version: 0.6.0.** The planned feature set is complete and playable from the menu to the victory screen. See the [changelog](docs/changelog.md) for what changed.

## What you get

- **Economy:** gathering and drop-offs, farms, construction and repair, production queues, population and building caps, and a tech tree researched at buildings.
- **Combat:** melee, ranged and siege weapons, damage and armor types, attack-move, watch towers, and garrisons that add arrows.
- **Controls:** WASD and edge-pan camera, box selection, control groups, queued orders, rally points and rebindable command card hotkeys.
- **Computer players:** four difficulty levels and three sample personalities. They build, scout, research, attack, defend and expand, and you can add your own behaviour.
- **Matches:** 2 to 4 players, free-for-all or teams, configurable victory conditions, fog of war, minimap, pause, game speed from 0.5x to 3x, and save and load.
- **Sample content:** the Kingdom faction (5 units, 9 buildings, 3 techs), four resource types, two maps (Riverside for 2 players, Four Corners for up to 4) and a skirmish menu.
- **Scale:** designed for 300 units plus 300 buildings in a match.

**Not included:** multiplayer, sound and music, and character animation. The models are simple placeholder shapes, ready for you to replace.

## Quick start

1. Open the project in Godot 4.8. The **RTS Engine** plugin is already enabled. The first time, wait for Godot to finish importing.
2. Press **F5**. The skirmish menu opens: pick a map, set up 2 to 4 players (faction, color, team, computer difficulty) and press **Start match**. Exactly one player is you; the rest are computer players. You can also open a map such as `addons/rts_engine/samples/sandbox/sandbox.tscn` and press **F6** to play its built-in setup.
3. The controls are in the [user guide](docs/user-guide.md#controls).
4. To add your own content, follow the step-by-step guides for [a unit](docs/user-guide.md#4-adding-a-unit), [a building](docs/user-guide.md#5-adding-a-building), [a tech](docs/user-guide.md#6-adding-a-tech) or [a faction](docs/user-guide.md#7-adding-a-faction).

## Using it in your own project

1. Copy `addons/rts_engine/` into your Godot 4.8 project and enable **RTS Engine** in **Project Settings > Plugins**.
2. Duplicate the sample map `addons/rts_engine/samples/sandbox/sandbox.tscn` and change it. It already has everything a map needs: the match, start points, camera, player controls, HUD, navigation and fog of war. [Making a map](docs/user-guide.md#2-making-a-map) explains each node.
3. Copy `tools/validate_content.gd` and `tools/render_icons.gd` into a `tools/` folder too if you want the content check and icon rendering. They are not part of the addon folder.

## Checks and tools

Run these from the project folder, with `godot` replaced by the path to your Godot 4.8 program if it is not on your PATH. In a fresh clone, open the project in the editor once first, or run `godot --headless --path . --import`.

| Command | What it does |
| --- | --- |
| `godot --headless --path . --script res://tests/run_tests.gd` | Runs all tests. Add `-- --shard=1/4` (then `2/4` and so on, at the same time) to finish sooner, or `-- --only=garrison` to run only matching tests |
| `godot --headless --path . --script res://tools/validate_content.gd` | Checks every unit, building, tech, faction and match setting for mistakes |
| `godot --headless --path . --script res://tools/bot_match.gd` | Plays computer against computer and prints a timeline |
| `godot --headless --path . --script res://tools/stress_test.gd` | Measures speed with 300 units and 300 buildings |
| `godot --path . --script res://tools/render_icons.gd` | Renders the icons (needs a GPU, then [two more commands](docs/user-guide.md#icons)) |

`tools/build_samples.gd` regenerates the templates and sample content, and **overwrites** any edits you made to those files.

## Documentation

| Document | What it covers |
| --- | --- |
| [docs/user-guide.md](docs/user-guide.md) | How to use and extend the framework: maps, controls, units, buildings, techs, factions, computer players, scripting |
| [docs/design.md](docs/design.md) | The complete design: goals, decisions, architecture, conventions and roadmap. It is the source of truth for contributors and AI agents |
| [docs/changelog.md](docs/changelog.md) | What changed, in each commit |

## Project layout

```
addons/rts_engine/     The framework (copy this folder into any project)
  data/                Resource classes: unit, building, tech, faction, weapon, AI profile, match settings...
  core/                Runtime: match, players, units, buildings, orders, fog of war, save and load
  components/          Behaviour nodes: health, selection, team color, production, mover, attack, gatherer, builder...
  editor/              Content check and icon renderer (run through tools/)
  ai/                  Computer players: controller plus economy, builder, military and scout modules
  controller/          Camera rig and the human player controller
  ui/                  HUD, minimap, skirmish menu, world overlay and theme
  shaders/ materials/  Team color and fog shaders, team and neutral materials
  templates/           Starting scenes for new units and buildings
  defaults/            Resource types, 8-color palette, cap rule, damage table, AI difficulties, conquest, command icons
  samples/             The Kingdom faction, resource nodes, two maps and the skirmish menu
docs/                  Documentation
tests/                 Headless test runner
.github/workflows/     Runs the tests and content check on every push and pull request
tools/                 Content check, icon renderer, bot match, stress test and sample generator
```

## Credits

- **Models, icons, materials, shaders and maps:** made for this project. Models are Godot primitive meshes built by `tools/build_samples.gd`, and every icon in the game is rendered from them by `tools/render_icons.gd`. The repository contains no third-party models, textures, fonts, sounds or code.
- **Engine:** [Godot Engine](https://godotengine.org), MIT license. A game you export contains Godot, so include [its license notice](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html) with your game.

## License

[MIT](LICENSE). You can use, change and sell what you build with it. Keep the license file with the addon: there is a copy in `addons/rts_engine/`.

## Principles

- **Simple to use, robust enough for a real game.** Clarity beats cleverness.
- **Everything is data.** No hardcoded game rules.
- **Native Godot.** Resources, scenes and nodes, with no custom editors needed to get started.
- **In-house placeholder art.** All assets are primitive meshes made in this repository.
