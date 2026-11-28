extends SceneTree
## Ejecuta todas las pruebas res://tests/test_*.gd.
## Uso: godot --headless --path . --script res://tests/test_runner.gd [-- --only=test_x.gd]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	var files: Array[String] = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_runner.gd" and f != "test_case.gd":
			if only == "" or f == only:
				files.append(f)
	files.sort()
	var passed := 0
	var failed := 0
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			var t = script.new()
			t.tree = self
			await t.call(name)
			t.cleanup()
			await physics_frame
			await physics_frame
			if t.failures.is_empty():
				passed += 1
				print("PASS %s::%s" % [f, name])
			else:
				failed += 1
				for msg in t.failures:
					print("FAIL %s::%s: %s" % [f, name, msg])
	print("RESULTADO: %d correctas, %d fallidas" % [passed, failed])
	quit(1 if failed > 0 or passed == 0 else 0)
