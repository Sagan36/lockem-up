extends Node

const Controls := preload("res://scripts/controls.gd")
const Overlay := preload("res://scripts/ui/overlay.gd")
const Wing := preload("res://scripts/world/wing.gd")
const Cues := preload("res://scripts/audio/cues.gd")
const Lobby := preload("res://scripts/online/lobby.gd")
const Online := preload("res://scripts/online/online.gd")
const Voice := preload("res://scripts/audio/voice.gd")
const CAMERA_OFFSET := Vector3(0, 14, 11)
const MERGE_DISTANCE := 5.1
const SPLIT_DISTANCE := 6.2

var controls := Controls.new()
var hud := Overlay.new()
var wing := Wing.new()
var cues := Cues.new()
var lobby := Lobby.new()
var voice := Voice.new()
var online: Online
var online_role := ""
var room_code := ""
var input_elapsed := 0.0
var views: Array[SubViewportContainer] = []
var cameras: Array[Camera3D] = []
var shared := false
var state := {}
var pipe: FileAccess
var pid := -1
var incoming := PackedByteArray()
var frames: Array[Dictionary] = []
var pending := false
var deadline := 0


func _ready() -> void:
	get_window().title = "Lock’em Up"
	get_window().min_size = Vector2i(800, 450)
	get_window().focus_exited.connect(on_focus_lost)
	var world := World3D.new()
	for i in 2:
		var pane := SubViewportContainer.new()
		add_child(pane)
		pane.position = Vector2(i * 641, Overlay.TOP)
		pane.size = Vector2(639, Overlay.BOTTOM - Overlay.TOP)
		pane.stretch = true
		views.append(pane)

		var viewport := SubViewport.new()
		viewport.world_3d = world
		viewport.msaa_3d = Viewport.MSAA_2X
		pane.add_child(viewport)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		viewport.add_child(camera)
		camera.position = CAMERA_OFFSET
		camera.look_at(Vector3.ZERO)
		camera.make_current()
		cameras.append(camera)
		if i == 0:
			viewport.add_child(wing)
	add_child(cues)
	add_child(voice)
	add_child(hud)
	add_child(lobby)
	lobby.connect_requested.connect(start_online)
	lobby.back.connect(close_lobby)
	voice.packet.connect(send_voice)
	hud.menu_action.connect(menu_action)
	hud.choice.connect(func(role: String, symbol: String): controls.taps[role].append(symbol))
	show_start()


func show_start() -> void:
	controls.clear()
	state = {"mode": "start"}
	hud.state = state
	hud.error_message = ""
	hud.online_role = ""
	hud.hover = ""
	hud.queue_redraw()


func _exit_tree() -> void:
	if online:
		online.close()
	stop_local()


func stop_local() -> void:
	pipe = null
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	pid = -1
	frames.clear()
	incoming.clear()
	pending = false


func close_lobby() -> void:
	if online:
		leave_room()
	else:
		lobby.hide()


func start_online(url: String, code: String) -> void:
	lobby.connecting()
	room_code = code
	online = Online.new()
	online.waiting.connect(
		func(value: String):
			room_code = value
			lobby.show_code(value)
	)
	online.failed.connect(leave_room)
	online.snapshot.connect(online_snapshot)
	online.audio.connect(receive_voice)
	online.connect_room(url, code)


func online_snapshot(next: Dictionary) -> void:
	if next.type == "ready":
		online_role = next.role
		hud.online_role = online_role
		lobby.hide()
		views[1].hide()
		views[0].size.x = 1280
		controls.clear()
		input_elapsed = 0.0
	apply_snapshot(next)


func leave_room(message := "") -> void:
	if online:
		online.close()
	online = null
	online_role = ""
	room_code = ""
	voice.reset()
	views[0].size.x = 639
	views[1].show()
	show_start()
	lobby.show_form(message)


func voice_allowed() -> bool:
	return online_role != "" and state.get("mode") == "play" and not state.caught


func send_voice(data: PackedByteArray) -> void:
	if voice_allowed():
		online.send_audio(data)


func receive_voice(data: PackedByteArray) -> void:
	if voice_allowed():
		voice.receive(data)


func poll_online(delta: float) -> void:
	online.poll()
	if online_role.is_empty():
		return
	hud.voice_status = voice.status
	input_elapsed += delta
	if input_elapsed >= 1.0 / 30.0 or not controls.menu.is_empty():
		input_elapsed = 0.0
		online.send_input(controls.frame(), online_role)


func start_session() -> void:
	state = {"mode": "loading"}
	hud.state = {}
	hud.queue_redraw()
	# Python cannot read inside a PCK. A packaged build ships a sidecar script.
	var script := OS.get_executable_path().get_base_dir().path_join("demo/session.py")
	if FileAccess.file_exists("res://project.godot"):
		var project_file := ProjectSettings.globalize_path("res://project.godot")
		script = project_file.get_base_dir().get_base_dir().path_join("server/session.py")
	var python := "python" if OS.get_name() == "Windows" else "python3"
	var child := OS.execute_with_pipe(python, PackedStringArray(["-u", script]), false)
	if child.is_empty():
		fail("Python 3 is required. Install it on PATH and relaunch.")
		return
	pid = child.pid
	pipe = child.stdio
	deadline = Time.get_ticks_msec() + 8000


func fail(message: String) -> void:
	push_error(message)
	hud.error_message = message
	hud.queue_redraw()
	stop_local()


func _physics_process(delta: float) -> void:
	if online:
		poll_online(delta)
		return
	if pipe == null:
		return
	incoming.append_array(pipe.get_buffer(8192))
	var newline := incoming.find(10)
	if newline >= 0:
		var value: Variant = JSON.parse_string(incoming.slice(0, newline).get_string_from_utf8())
		incoming = incoming.slice(newline + 1)
		if not value is Dictionary or not value.has("players"):
			fail("Invalid session data. Restart the game.")
			return
		apply_snapshot(value)
		pending = false
	if not OS.is_process_running(pid):
		fail("Session closed. Check Python 3 and the session script.")
		return
	if pending or state.mode == "loading":
		if Time.get_ticks_msec() > deadline:
			fail("Session timed out. Check Python 3 and the session script.")
			return
	if state.mode == "loading":
		return
	if state.mode != "play" and controls.menu.is_empty() and frames.is_empty():
		return
	if frames.size() < 12:
		frames.append(controls.frame())
	if pending:
		return
	if not pipe.store_string(JSON.stringify(frames) + "\n"):
		fail("Lost contact with the local session. Restart the game.")
		return
	frames = []
	pending = true
	deadline = Time.get_ticks_msec() + 5000


func apply_snapshot(next: Dictionary) -> void:
	if not state.has("players"):
		if wing.players.is_empty():
			wing.build(next.room)
	else:
		cues.compare(state, next, online_role)
		if state.mode != next.mode or state.caught != next.caught:
			controls.clear()
			frames.clear()
			voice.reset()
	var cut: bool = (
		not state.has("players") or state.stage != next.stage or state.caught != next.caught
	)
	state = next
	wing.update_state(state, cut)
	hud.update_state(state)
	if cut:
		update_cameras(1.0)


func _process(delta: float) -> void:
	if state.has("players"):
		update_cameras(1.0 - exp(-10.0 * delta))


func update_cameras(weight: float) -> void:
	if online_role:
		wing.exit_label.visible = state.open
		var target: Vector3 = wing.players[online_role].position
		target.x = clampf(target.x, -1.35, 1.35)
		target.z = lerpf(-1.36, 4.25, smoothstep(-3.4, 6.65, target.z))
		cameras[0].size = 7.6
		cameras[0].position = cameras[0].position.lerp(target + CAMERA_OFFSET, weight)
		return
	var a: Vector3 = wing.players[Controls.NAV].position
	var b: Vector3 = wing.players[Controls.SMUG].position
	var in_corridor: bool = state.open and minf(a.z, b.z) > (3.4 if shared else 3.95)
	var merge := in_corridor or a.distance_to(b) < (SPLIT_DISTANCE if shared else MERGE_DISTANCE)
	wing.exit_label.visible = state.open and merge
	if shared != merge:
		shared = merge
		views[1].visible = not shared
		views[0].size.x = 1280 if shared else 639
		weight = 1.0
	for i in 1 if shared else 2:
		var focus := ((a + b) / 2.0) if shared else (a if i == 0 else b)
		var height := 7.35
		if shared:
			height = maxf(7.6, absf(a.z - b.z) * 0.8 + 4.5)
			focus.x = 0.0
			focus.z = clampf(focus.z, -1.6, 4.15)
		else:
			# Align the inside edges of both panes with the bars. Pan if one
			# player crosses into the other bay while their partner hangs back.
			var half_span := height * 639.0 / (2 * views[i].size.y)
			var bay := -half_span if i == 0 else half_span
			focus.x = clampf(bay, focus.x - half_span + 1.1, focus.x + half_span - 1.1)
			focus.z = lerpf(-1.36, 4.25, smoothstep(-3.4, 6.65, focus.z))
		var camera := cameras[i]
		camera.size = lerpf(camera.size, height, weight)
		camera.position = camera.position.lerp(focus + CAMERA_OFFSET, weight)


func on_focus_lost() -> void:
	controls.clear()
	voice.set_talking(false)
	if not online and state.get("mode") == "play":
		menu_action("pause")


func menu_action(action: String) -> void:
	match action:
		"cell_block":
			get_tree().change_scene_to_file("res://scenes/cell_block.tscn")
		"online":
			lobby.show_form()
		"leave":
			leave_room()
		"quit":
			get_tree().quit()
		"sound":
			cues.muted = not cues.muted
			hud.muted = cues.muted
			hud.queue_redraw()
		"fullscreen":
			var full := get_window().mode == Window.MODE_FULLSCREEN
			get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
		_:
			if action == "play" and not online and pipe == null:
				start_session()
			controls.clear()
			controls.menu = action
			voice.set_talking(false)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if lobby.visible:
		if key == KEY_ESCAPE and event.pressed:
			lobby.back.emit()
			get_viewport().set_input_as_handled()
		return
	if key == KEY_V and online_role:
		voice.set_talking(event.pressed and voice_allowed())
		return
	if not event.pressed:
		controls.handle(key, false)
		return
	if key == KEY_F11:
		menu_action("fullscreen")
		return
	if key == KEY_F2:
		menu_action("sound")
		return
	if state.mode == "loading" or hud.error_message:
		if key == KEY_ESCAPE:
			stop_local()
			show_start()
		return
	var mode: String = state.mode
	if mode == "play":
		if key == KEY_ESCAPE:
			menu_action("pause")
		elif not state.caught:
			controls.handle(key, true, online_role)
	elif key == KEY_O and mode == "start" and pipe == null:
		menu_action("online")
	elif key == KEY_F3 and mode == "start" and pipe == null:
		menu_action("cell_block")
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		menu_action("restart" if mode == "won" else "play")
	elif key == KEY_R and mode in ["paused", "won"]:
		menu_action("restart")
	elif key == KEY_ESCAPE and mode == "paused":
		menu_action("play")
	elif key == KEY_X:
		menu_action("leave" if online else "quit")
