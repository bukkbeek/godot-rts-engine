extends SceneTree
## Checks every RTS resource in the project (factions, units, buildings, techs,
## AI profiles, match settings) and lists the problems: missing scenes, bad or
## duplicate ids, references to things that do not exist, costs in unknown
## resources. Exit code 1 when something is wrong.
##
##   godot --headless --path . --script res://tools/validate_content.gd
## Pass a folder to check only that part:
##   godot --headless --path . --script res://tools/validate_content.gd -- res://my_game


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var root: String = args[0] if not args.is_empty() else "res://"
	var checked := RTSContentCheck.find_content(root).size()
	var problems := RTSContentCheck.validate_project(root)
	for problem: Dictionary in problems:
		print(problem["path"])
		for error: String in problem["errors"]:
			print("  - " + error)
	print("validate_content: checked %d resources, %d with problems." % [checked, problems.size()])
	quit(1 if not problems.is_empty() else 0)
