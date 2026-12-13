extends Node

const ROLE_COLORS := {"Navigator": Color("78d9cc"), "Smuggler": Color("ffbc79")}
const CAMERA_OFFSET := Vector3(0, 14, 11)
const CAMERA_MERGE_DISTANCE := 5.1
const CAMERA_SPLIT_DISTANCE := 6.2
const CONCRETE_WALL := preload("res://assets/prison-complex-builder/concrete-wall.glb")
const CELL_BARS := preload("res://assets/prison-complex-builder/cell-bars.glb")
const FURNITURE_MODELS := {
	"bunk": preload("res://assets/prison-complex-builder/cell-bunk.glb"),
	"toilet": preload("res://assets/prison-complex-builder/toilet-sink.glb"),
}
const CHARACTER_MODELS := {
	"Navigator": {
		"model": preload("res://assets/quaternius/man.glb"),
		"scale": 0.34,
		"idle": &"HumanArmature|Man_Idle",
		"walk": &"HumanArmature|Man_Walk",
		"shirt": "Shirt",
	},
	"Smuggler": {
		"model": preload("res://assets/quaternius/casual.glb"),
		"scale": 0.90,
		"idle": &"CharacterArmature|Idle",
		"walk": &"CharacterArmature|Walk",
		"shirt": "LightBrown",
	},
}

var pipe: FileAccess
var session_pid := -1
var incoming := PackedByteArray()
var ready_to_play := false
var step_pending := false
var startup_deadline := 0
var panes: Array[SubViewportContainer] = []
var viewports: Array[SubViewport] = []
var cameras: Array[Camera3D] = []
var captions: Array[Label] = []
var players := {}
var arena: Node3D
var arena_half_width := 0.0
var shared_view := false


func _ready() -> void:
	get_window().title = "Lock’em Up — Local Co-op"
	get_window().min_size = Vector2i(700, 420)
	build_split_screen()
	start_session()


func _exit_tree() -> void:
	pipe = null
	if session_pid > 0 and OS.is_process_running(session_pid):
		OS.kill(session_pid)


func _process(delta: float) -> void:
	if players.size() == 2:
		update_cameras(delta)


func _physics_process(_delta: float) -> void:
	if pipe == null:
		return
	read_messages()
	if not OS.is_process_running(session_pid):
		show_error("Python session closed. Check Python 3 and relaunch the game.")
		return
	if not ready_to_play:
		if Time.get_ticks_msec() >= startup_deadline:
			show_error("Python session did not start. Check Python 3 and relaunch the game.")
		return
	if step_pending:
		return
	var directions := {"Navigator": [0, 0], "Smuggler": [0, 0]}
	if get_window().has_focus():
		directions["Navigator"] = direction(KEY_A, KEY_D, KEY_W, KEY_S)
		directions["Smuggler"] = direction(KEY_KP_4, KEY_KP_6, KEY_KP_8, KEY_KP_5)
	if pipe.store_string(JSON.stringify(directions) + "\n"):
		step_pending = true
	else:
		show_error("Could not send input to the Python session.")


func direction(left: Key, right: Key, up: Key, down: Key) -> Array[int]:
	return [
		int(Input.is_physical_key_pressed(right)) - int(Input.is_physical_key_pressed(left)),
		int(Input.is_physical_key_pressed(down)) - int(Input.is_physical_key_pressed(up)),
	]


func start_session() -> void:
	var python := "python" if OS.get_name() == "Windows" else "python3"
	var child := OS.execute_with_pipe(python, PackedStringArray([
		"-u", ProjectSettings.globalize_path("res://demo/session.py"),
	]), false)
	if child.is_empty():
		show_error("Could not start Python. Check that Python 3 is on PATH.")
		return
	session_pid = child["pid"]
	pipe = child["stdio"]
	startup_deadline = Time.get_ticks_msec() + 4000


func read_messages() -> void:
	incoming.append_array(pipe.get_buffer(4096))
	var newline := incoming.find(10)
	while newline >= 0:
		var line := incoming.slice(0, newline).get_string_from_utf8()
		incoming = incoming.slice(newline + 1)
		var message: Variant = JSON.parse_string(line)
		if message is Dictionary:
			if message.get("type") == "ready":
				build_arena(message["room"])
				for role_index in range(captions.size()):
					captions[role_index].text = "WASD to move" if role_index == 0 else "Numpad 8 / 4 / 5 / 6 to move"
				ready_to_play = true
				print("Local co-op ready: Navigator (WASD), Smuggler (numpad 8/4/5/6)")
			elif message.get("type") == "state":
				step_pending = false
			show_players(message["players"])
		newline = incoming.find(10)


func show_error(message: String) -> void:
	push_error(message)
	for caption in captions:
		caption.text = message
	pipe = null


func build_split_screen() -> void:
	var layout := VBoxContainer.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	var headers := HBoxContainer.new()
	headers.add_theme_constant_override("separation", 3)
	layout.add_child(headers)
	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", 3)
	views.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(views)
	var world := World3D.new()
	for role in ROLE_COLORS:
		var header := PanelContainer.new()
		header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var background := StyleBoxFlat.new()
		background.bg_color = Color("151e28")
		background.border_color = ROLE_COLORS[role]
		background.border_width_bottom = 2
		background.content_margin_left = 18
		background.content_margin_right = 18
		background.content_margin_top = 9
		background.content_margin_bottom = 8
		header.add_theme_stylebox_override("panel", background)
		headers.add_child(header)
		var labels := VBoxContainer.new()
		labels.add_theme_constant_override("separation", 2)
		header.add_child(labels)
		var title := Label.new()
		title.text = role
		title.add_theme_color_override("font_color", ROLE_COLORS[role])
		title.add_theme_font_size_override("font_size", 22)
		labels.add_child(title)
		var caption := Label.new()
		caption.text = "Starting local co-op…"
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		labels.add_child(caption)
		captions.append(caption)

		var pane := SubViewportContainer.new()
		pane.stretch = true
		pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		views.add_child(pane)
		panes.append(pane)
		var viewport := SubViewport.new()
		viewport.world_3d = world
		pane.add_child(viewport)
		viewports.append(viewport)

		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		viewport.add_child(camera)
		var bay_center := -3.5 if role == "Navigator" else 3.5
		var focus := Vector3(bay_center, 0, 1.05)
		camera.position = focus + CAMERA_OFFSET
		camera.look_at(focus)
		camera.make_current()
		cameras.append(camera)
	build_lighting(viewports[0])


func update_cameras(delta: float) -> void:
	var navigator: Node3D = players["Navigator"]
	var smuggler: Node3D = players["Smuggler"]
	var separation := navigator.position.distance_to(smuggler.position)
	var use_shared_view := separation < (CAMERA_SPLIT_DISTANCE if shared_view else CAMERA_MERGE_DISTANCE)
	var view_changed := shared_view != use_shared_view
	if view_changed:
		shared_view = use_shared_view
		panes[1].visible = not shared_view
	var weight := 1.0 if view_changed else 1.0 - exp(-10.0 * delta)
	if shared_view:
		var center := (navigator.position + smuggler.position) * 0.5
		center.z = camera_depth(center.z)
		var horizontal_span := absf(navigator.position.x - smuggler.position.x) + 4.0
		var depth_span := absf(navigator.position.z - smuggler.position.z) + 4.0
		fit_camera(0, center, horizontal_span, maxf(10.1, depth_span), weight)
	else:
		fit_player_camera(0, navigator.position, weight)
		fit_player_camera(1, smuggler.position, weight)


func fit_player_camera(index: int, position: Vector3, weight: float) -> void:
	var x := clampf(position.x, -3.5, 3.5)
	fit_camera(index, Vector3(x, 0, camera_depth(position.z)), 8.6, 10.1, weight)


func camera_depth(z: float) -> float:
	return lerpf(1.05, 2.85, smoothstep(2.7, 7.2, z))


func fit_camera(index: int, focus: Vector3, width: float, height: float, weight: float) -> void:
	var viewport := viewports[index]
	var camera := cameras[index]
	var aspect := maxf(float(viewport.size.x) / maxf(viewport.size.y, 1.0), 0.01)
	var camera_size := maxf(height, width / aspect)
	if shared_view:
		var side_limit := maxf(0.0, arena_half_width - camera_size * aspect / 2.0)
		focus.x = clampf(focus.x, -side_limit, side_limit)
	camera.position = camera.position.lerp(focus + CAMERA_OFFSET, weight)
	camera.size = lerpf(camera.size, camera_size, weight)


func build_lighting(viewport: SubViewport) -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("10171f")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("c4d5e6")
	world.environment.ambient_light_energy = 0.6
	viewport.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -25, 0)
	light.light_energy = 0.9
	viewport.add_child(light)


func build_arena(room: Dictionary) -> void:
	arena = Node3D.new()
	arena.name = "PrisonWing"
	viewports[0].add_child(arena)
	var width: float = room["width"]
	arena_half_width = width / 2 + 0.2
	var depth: float = room["depth"]
	var corridor_depth: float = room["corridor_depth"]
	var wing_depth := depth + corridor_depth
	var wing_center_z := corridor_depth / 2
	var corridor_center_z := depth / 2 + corridor_depth / 2
	box(arena, Vector3(width + 0.4, 0.3, wing_depth + 0.4), Vector3(0, -0.15, wing_center_z), Color("252c36"))
	box(arena, Vector3(width - 0.3, 0.025, corridor_depth), Vector3(0, 0.008, corridor_center_z), Color("3b424d"))
	for side in [-1, 1]:
		var team_color: Color = ROLE_COLORS["Navigator" if side < 0 else "Smuggler"]
		box(arena, Vector3(width / 2 - 0.3, 0.025, depth - 0.3),
			Vector3(side * width / 4, 0.008, 0), Color("343e4a"))
		box(arena, Vector3(width / 2 - 0.5, 0.03, 0.045),
			Vector3(side * width / 4, 0.025, -depth / 2 + 0.35), team_color)
		build_wall(CONCRETE_WALL, Vector3(side * (width / 2 + 0.108), 0, wing_center_z), wing_depth, -side * PI / 2, 0.55)
	build_wall(CONCRETE_WALL, Vector3(0, 0, -depth / 2 - 0.108), width + 0.4, 0, 0.72)
	build_wall(CONCRETE_WALL, Vector3(0, 0, depth / 2 + corridor_depth + 0.108), width + 0.4, PI, 0.075)
	var partition: Array = room["partition"]
	build_wall(CELL_BARS, Vector3(partition[0], 0, partition[1]), partition[3], PI / 2, 0.62)
	for front: Array in room["cell_fronts"]:
		build_wall(CELL_BARS, Vector3(front[0], 0, front[1]), front[2], 0, 0.62)
	for piece: Dictionary in room["furniture"]:
		var bounds: Array = piece["bounds"]
		var furniture: Node3D = FURNITURE_MODELS[piece["model"]].instantiate()
		furniture.position = Vector3(bounds[0], 0, bounds[1])
		arena.add_child(furniture)


func build_wall(model: PackedScene, center: Vector3, length: float, yaw: float, height_scale: float) -> void:
	# Both wall models are one metre wide with their origins at the base centre.
	var sections := ceili(length)
	var section_width := length / sections
	for index in range(sections):
		var segment: Node3D = model.instantiate()
		var offset := (index + 0.5) * section_width - length / 2
		segment.position = center + Vector3(offset, 0, 0).rotated(Vector3.UP, yaw)
		segment.rotation.y = yaw
		segment.scale = Vector3(section_width, height_scale, 1.0)
		arena.add_child(segment)


func box(parent: Node3D, size: Vector3, center: Vector3, color: Color) -> void:
	var item := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	item.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	item.material_override = material
	parent.add_child(item)
	item.position = center


func show_players(snapshot: Dictionary) -> void:
	for role in snapshot:
		var point: Array = snapshot[role]
		var position := Vector3(point[0], 0, point[1])
		var character: Dictionary = CHARACTER_MODELS[role]
		if not players.has(role):
			players[role] = spawn_player(role, character, position)
			continue

		var avatar: Node3D = players[role]
		var movement := position - avatar.position
		var walking := movement.length_squared() > 0.000001
		if walking:
			# Both models face +Z in the imported scene.
			avatar.rotation.y = atan2(movement.x, movement.z)
		avatar.position = position
		var animation: AnimationPlayer = avatar.get_node("Model/AnimationPlayer")
		var clip: StringName = character["walk"] if walking else character["idle"]
		if animation.current_animation != clip:
			animation.play(clip, 0.15)


func spawn_player(role: String, character: Dictionary, position: Vector3) -> Node3D:
	var avatar := Node3D.new()
	avatar.name = role
	avatar.position = position
	arena.add_child(avatar)
	var model: Node3D = character["model"].instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE * character["scale"]
	avatar.add_child(model)
	var color: Color = ROLE_COLORS[role]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in range(mesh.mesh.get_surface_count()):
			var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if material != null and material.resource_name == character["shirt"]:
				var shirt := material.duplicate() as StandardMaterial3D
				shirt.albedo_color = color
				mesh.set_surface_override_material(surface, shirt)
	var animation: AnimationPlayer = model.get_node("AnimationPlayer")
	animation.get_animation(character["idle"]).loop_mode = Animation.LOOP_LINEAR
	animation.get_animation(character["walk"]).loop_mode = Animation.LOOP_LINEAR
	animation.play(character["idle"])

	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 34
	tag.pixel_size = 0.005
	tag.modulate = color
	tag.text = role
	tag.position.y = 1.95
	avatar.add_child(tag)
	return avatar
