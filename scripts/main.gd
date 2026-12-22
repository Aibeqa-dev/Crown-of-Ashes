extends Node

const Network = preload("res://scripts/network_system.gd")
const ResourceAudit = preload("res://scripts/resource_audit.gd")
const StartupIntro = preload("res://StartupIntro.tscn")
const DEFAULT_PORT := 24680

var session: Node
var options := {}

func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--"):
			var parts := argument.trim_prefix("--").split("=", true, 1)
			options[parts[0]] = parts[1] if parts.size() == 2 else true
	if options.has("resource-audit"):
		var report := ResourceAudit.inspect(int(options.get("seed", 1848)),
			clampi(int(options.get("spawn", 0)), 0, 255), clampi(int(options.get("radius", 1)), 0, 4))
		print(JSON.stringify(report, "  "))
		get_tree().quit(0 if report.passed else 1)
		return
	if DisplayServer.get_name() != "headless" and not options.has("server") and not OS.has_feature("dedicated_server"):
		var intro := StartupIntro.instantiate()
		intro.connect(&"completed", _close_intro.bind(intro), CONNECT_ONE_SHOT)
		add_child(intro)
		return
	_start_session()

func _close_intro(intro: Control) -> void:
	intro.hide()
	intro.queue_free()
	_start_session()

func _start_session() -> void:
	session = Network.new()
	session.name = "Session"
	add_child(session)
	if options.has("server") or OS.has_feature("dedicated_server"):
		start_server()
	else:
		var client_scene: PackedScene = load("res://Client.tscn")
		if client_scene == null:
			get_tree().quit(1)
			return
		var client := client_scene.instantiate()
		client.bind(session, options)
		add_child(client)

func start_server() -> void:
	var port := int(options.get("port", ProjectSettings.get_setting("crown/network/default_port", DEFAULT_PORT)))
	if port < 1 or port > 65535:
		printerr("Invalid UDP port.")
		get_tree().quit(2)
		return
	var seed := int(options.get("seed", 1848))
	var slots := clampi(int(options.get("max-players", 8)), 2, 16)
	var save_file := project_path(str(options.get("save", "user://world.json")))
	var problem: String = session.listen(port, seed, save_file, slots)
	if not problem.is_empty():
		printerr(problem)
		get_tree().quit(2)
		return
	var seconds := float(options.get("run-seconds", 0.0))
	if seconds > 0.0:
		get_tree().create_timer(seconds).timeout.connect(stop_server)
	var stop_file := str(options.get("stop-file", ""))
	if not stop_file.is_empty():
		stop_file = project_path(stop_file)
		var watcher := Timer.new()
		watcher.wait_time = 0.5
		watcher.timeout.connect(func() -> void:
			if FileAccess.file_exists(stop_file):
				stop_server()
		)
		add_child(watcher)
		watcher.start()

func project_path(path: String) -> String:
	if path.is_absolute_path() or path.begins_with("res://") or path.begins_with("user://"):
		return path
	return "res://" + path

func stop_server() -> void:
	var result: Error = session.simulation.save()
	session.close(false)
	get_tree().quit(0 if result == OK else 1)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(session) and session.server_mode and \
			(options.has("server") or OS.has_feature("dedicated_server")):
		get_tree().auto_accept_quit = false
		stop_server()
