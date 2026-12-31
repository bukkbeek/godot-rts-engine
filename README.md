# Godot RTS Engine

> [!NOTE]
> **Made with extensive use of AI.** This project was built with a lot of help from AI tools. If that is not for you, no hard feelings, and now you know up front. If you are happy with that, welcome, and have fun building!

A simple, data-driven, plug-and-play framework for building Age of Empires-style 3D real-time strategy games in **Godot 4.8** with **GDScript**.

Units, buildings, techs and factions are Godot Resources (`.tres`) plus scenes (`.tscn`). To add a new unit you duplicate a template scene, swap the mesh, fill in a Resource and list it in a faction. There is no engine code to touch.

> **Status (0.6.0):** all five roadmap steps are done: the data model, a playable core (camera, selection, orders, gathering, building, combat, HUD), computer bots with personalities, difficulty levels, teams and victory conditions, fog of war, a minimap, a performance pass (300 units plus 300 buildings), and polish (skirmish menu, pause and speed, siege, towers, garrison, rendered icons, hotkeys, save and load). See [docs/changelog.md](docs/changelog.md).

## Quick start

1. Open the project in Godot 4.8. The **RTS Engine** plugin is already enabled.
2. Press **F5**. The skirmish menu opens: pick a map, 2 to 4 players (faction, color, team, computer difficulty) and press **Start match**. Controls are in the [user guide](docs/user-guide.md#controls). You can also open a map scene such as `samples/sandbox/sandbox.tscn` and press **F6** to play its built-in setup.
3. To add your own unit or building, follow the step-by-step guide: [adding a unit](docs/user-guide.md#4-adding-a-unit) and [adding a building](docs/user-guide.md#5-adding-a-building). Check your content with `godot --headless --path . --script res://tools/validate_content.gd`.
4. Run the tests headlessly:
   ```
   godot --headless --path . --script res://tests/run_tests.gd
   ```
   To finish sooner, start several shards at the same time: add `-- --shard=1/4`, `-- --shard=2/4` and so on. `-- --only=garrison` runs only the tests with that word in their name.

## Using it in your own project

Copy `addons/rts_engine/` into your project and enable the plugin in **Project Settings > Plugins**. Then add an `RTSMatch` node to your map scene and give it an `RTSMatchSettings` resource and one start point per player. See the [user guide](docs/user-guide.md).

## Documentation

| Document | What it covers |
| --- | --- |
| [docs/user-guide.md](docs/user-guide.md) | How to use and extend the framework: adding units, buildings, techs and factions |
| [docs/design.md](docs/design.md) | The complete design: goals, decisions, architecture, conventions and roadmap. This is the source of truth for contributors and AI agents |
| [docs/changelog.md](docs/changelog.md) | What changed, in each commit |

## Project layout

```
addons/rts_engine/     The framework (copy this folder into any project)
  data/                Resource classes: unit, building, tech, faction, match settings...
  core/                Runtime: RTSMatch, RTSPlayer, RTSEntity, RTSUnit, RTSBuilding
  components/          Behaviour nodes: health, selection, team color, production, mover, attack, gatherer, builder...
  editor/              Content check and icon renderer (used by tools/)
  ai/                  Computer players: controller plus economy, builder, military and scout modules
  controller/          Camera rig and the human player controller
  ui/                  Flat HUD, world overlay and theme
  shaders/ materials/  Team color shader and neutral placeholder materials
  templates/           Starting scenes for new units and buildings
  defaults/            Default resource types, 8-color palette, cap rule, damage table, AI difficulties, conquest
  samples/             The "Kingdom" sample faction and the sandbox scene
docs/                  Documentation
tests/                 Headless test runner
.github/workflows/     Runs the tests and content check on every push and pull request
tools/                 Developer tools (sample generator, headless bot match, stress test)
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
