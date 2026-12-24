extends SceneTree
## Headless test runner, no dependencies.
##   godot --headless --path . -s tests/run_tests.gd
## Exit code 0 = all passed.

const SUITES := [
	"res://tests/test_keyboard_adapter.gd",
	"res://tests/test_ball_physics.gd",
	"res://tests/test_locomotion.gd",
	"res://tests/test_dribble.gd",
]


func _initialize() -> void:
	var total := 0
	var failed := 0
	for path: String in SUITES:
		var script: GDScript = load(path)
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			var suite: RefCounted = script.new()
			total += 1
			suite.call(name)
			var fails: PackedStringArray = suite.get("failures")
			if fails.is_empty():
				print("  PASS  %s :: %s" % [path.get_file(), name])
			else:
				failed += 1
				print("  FAIL  %s :: %s" % [path.get_file(), name])
				for f in fails:
					print("        - " + f)
	print("\n%d/%d tests passed" % [total - failed, total])
	quit(1 if failed > 0 else 0)
