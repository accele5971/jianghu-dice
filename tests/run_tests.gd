## Headless test runner.
## Usage: godot --headless --path . -s res://tests/run_tests.gd [-- name_filter]
extends SceneTree

func _initialize() -> void:
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var files: Array[String] = []
	_collect("res://tests", files)
	files.sort()
	var total := 0
	var failed := 0
	for path in files:
		var script: Script = load(path)
		if script == null:
			print("LOAD FAIL ", path)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			if filter != "" and not (path + ":" + name).contains(filter):
				continue
			var inst = script.new()
			total += 1
			inst.call(name)
			if inst.failures.is_empty():
				print("  ok   ", path.get_file(), ":", name)
			else:
				failed += 1
				print("  FAIL ", path.get_file(), ":", name)
				for f in inst.failures:
					print("       - ", f)
	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)

func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	for d in dir.get_directories():
		_collect(dir_path.path_join(d), out)
