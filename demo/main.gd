extends Node

const Controls := preload("res://demo/controls.gd")
const Overlay := preload("res://demo/overlay.gd")
const Wing := preload("res://demo/wing.gd")
const Cues := preload("res://demo/cues.gd")
const CAMERA_OFFSET := Vector3(0, 14, 11)
const MERGE_DISTANCE := 5.1
const SPLIT_DISTANCE := 6.2

var controls := Controls.new()
var hud := Overlay.new()
var wing := Wing.new()
var cues := Cues.new()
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
	get_window().title = "Lock’em Up  /  Local co-op"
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
	add_child(hud)
	hud.menu_action.connect(menu_action)
	hud.choice.connect(func(role: String, symbol: String): controls.taps[role].append(symbol))
	start_session()


func _exit_tree() -> void:
	pipe = null
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)


func start_session() -> void:
	var script := ProjectSettings.globalize_path("res://demo/session.py")
	# Python cannot read inside a PCK. A packaged build ships a sidecar script.
	if not FileAccess.file_exists("res://project.godot"):
		script = OS.get_executable_path().get_base_dir().path_join("demo/session.py")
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
	pipe = null


func _physics_process(_delta: float) -> void:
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
		fail("Session closed. Check Python 3 and demo/session.py.")
		return
	if pending or state.is_empty():
		if Time.get_ticks_msec() > deadline:
			fail("Session timed out. Check Python 3 and demo/session.py.")
			return
	if state.is_empty():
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
	if state.is_empty():
		wing.build(next.room)
		print("Local co-op ready")
	else:
		cues.compare(state, next)
		if state.mode != next.mode or state.caught != next.caught:
			controls.clear()
			frames.clear()
	var cut: bool = state.is_empty() or state.stage != next.stage or state.caught != next.caught
	state = next
	wing.update_state(state, cut)
	hud.update_state(state)
	if cut:
		update_cameras(1.0)


func _process(delta: float) -> void:
	if not state.is_empty():
		update_cameras(1.0 - exp(-10.0 * delta))


func update_cameras(weight: float) -> void:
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
	for i in (1 if shared else 2):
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
	if state.get("mode") == "play":
		menu_action("pause")


func menu_action(action: String) -> void:
	match action:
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
			controls.clear()
			controls.menu = action


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if not event.pressed:
		controls.handle(key, false)
		return
	if key == KEY_F11:
		menu_action("fullscreen")
		return
	if key == KEY_F2:
		menu_action("sound")
		return
	if state.is_empty() or pipe == null:
		if key == KEY_ESCAPE:
			menu_action("quit")
		return
	var mode: String = state.mode
	if mode == "play":
		if key == KEY_ESCAPE:
			menu_action("pause")
		elif not state.caught:
			controls.handle(key, true)
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		menu_action("restart" if mode == "won" else "play")
	elif key == KEY_R and mode in ["paused", "won"]:
		menu_action("restart")
	elif key == KEY_ESCAPE and mode == "paused":
		menu_action("play")
	elif key == KEY_X:
		menu_action("quit")
