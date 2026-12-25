extends Node3D

const Crouch := preload("res://scripts/world/crouch.gd")
const NAV := "Navigator"
const SMUG := "Smuggler"
const ROLE_COLORS := {NAV: Color("64f1d2"), SMUG: Color("ffb662")}
const STEEL := Color("303f50")
const SIGNAL := Color("e6c46a")
const MINT := Color("76f4c1")
const RED := Color("ff5f54")
const CONCRETE_WALL := preload("res://assets/prison-complex-builder/concrete-wall.glb")
const CELL_BARS := preload("res://assets/prison-complex-builder/cell-bars.glb")
const FURNITURE_MODELS := {
	"bunk": preload("res://assets/prison-complex-builder/cell-bunk.glb"),
	"toilet": preload("res://assets/prison-complex-builder/toilet-sink.glb"),
}
const CHARACTER_MODELS := {
	"Navigator":
	{
		"model": preload("res://assets/quaternius/man.glb"),
		"scale": 0.34,
		"idle": &"HumanArmature|Man_Idle",
		"walk": &"HumanArmature|Man_Walk",
		"shirt": "Shirt",
	},
	"Smuggler":
	{
		"model": preload("res://assets/quaternius/casual.glb"),
		"scale": 0.90,
		"idle": &"CharacterArmature|Idle",
		"walk": &"CharacterArmature|Walk",
		"shirt": "LightBrown",
	},
}

var players := {}
var gates: Array[Node3D] = []
var levers := {}
var postures := {}
var tags := {}
var lamps := {}
var gate_lights: Array[MeshInstance3D] = []
var exit_pad: MeshInstance3D
var exit_label: Label3D
var panel_display: Label3D
var officer: Node3D
var beam: MeshInstance3D
var beam_geometry := ImmediateMesh.new()
var room: Dictionary
var last_stage := 0
var lift := 0.0
var last_spread := 0.0
var colors := {}


func build(geometry: Dictionary) -> void:
	room = geometry
	build_lighting()
	build_arena()
	build_stations()
	build_patrol()


func build_lighting() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("101821")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dce7fa")
	env.ambient_light_energy = 0.65
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -28, 0)
	sun.light_energy = 0.88
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 36
	add_child(sun)
	for side in [-1, 1]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(side * 3.5, 2.5, -2.0)
		lamp.light_color = Color("92defa") if side < 0 else Color("ffc28b")
		lamp.omni_range = 6.0
		lamp.light_energy = 0.9
		add_child(lamp)


func paint(color: Color, lit := true) -> StandardMaterial3D:
	var key := str(color) + str(lit)
	if not colors.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.82
		if not lit:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if color.a < 1:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		colors[key] = mat
	return colors[key]


func box(
	parent: Node3D, size: Vector3, center: Vector3, color: Color, lit := true
) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	item.mesh = mesh
	item.material_override = paint(color, lit)
	parent.add_child(item)
	item.position = center
	if not lit:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return item


func label(parent: Node3D, title: String, center: Vector3, color: Color, height := 0.30) -> Label3D:
	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 56
	tag.pixel_size = height / 56
	tag.outline_size = 14
	tag.outline_modulate = Color("0d1420")
	tag.modulate = color
	tag.text = title
	tag.position = center
	parent.add_child(tag)
	return tag


func wall(model: PackedScene, center: Vector3, length: float, yaw: float, height: float) -> void:
	var sections := ceili(length)
	for index in sections:
		var segment: Node3D = model.instantiate()
		var offset := (index + 0.5) * length / sections - length / 2
		segment.position = center + Vector3(offset, 0, 0).rotated(Vector3.UP, yaw)
		segment.rotation.y = yaw
		segment.scale = Vector3(length / sections, height / 3.0, 1.0)
		add_child(segment)


func build_arena() -> void:
	var depth: float = room.depth
	var width: float = room.width
	var wing_depth: float = depth + room.corridor_depth
	var front := depth * 0.5
	box(self, Vector3(width + 0.4, 0.36, wing_depth + 0.4), Vector3(0, -0.18, 1.5), Color("242f3b"))
	box(self, Vector3(width, 0.04, depth), Vector3(0, 0, 0), Color("495663"))
	box(self, Vector3(width, 0.04, room.corridor_depth), Vector3(0, 0, 6), Color("374452"))
	# Expansion joints and drainage channels in the concrete floor.
	for i in range(-4, 5):
		box(self, Vector3(0.022, 0.005, wing_depth), Vector3(1.5 * i, 0.021, 1.5), STEEL)
	for i in range(-2, 5):
		box(self, Vector3(width, 0.005, 0.022), Vector3(0, 0.022, 1.5 * i), STEEL)
	for side in [-1, 1]:
		var x: float = side * 3.5
		var tint: Color = ROLE_COLORS[NAV if side < 0 else SMUG]
		wall(
			CONCRETE_WALL,
			Vector3(side * (width / 2 + 0.108), 0, 1.5),
			wing_depth,
			-side * PI / 2,
			1.65
		)
		# Service pipes just outside the walkable perimeter.
		for offset in [0.42, 0.76]:
			var edge := Vector3(side * (width / 2 + offset), 0.41, 1.5)
			box(self, Vector3(0.23, 0.22, wing_depth), edge, Color("233140"))
			for j in 5:
				box(self, Vector3(0.27, 0.26, 0.11), edge + Vector3(0, 0, j * 2.5 - 5), STEEL)
		box(self, Vector3(6.7, 0.035, 0.07), Vector3(x, 0.025, -4.18), tint, false)
		box(self, Vector3(1.8, 0.10, 0.15), Vector3(x, 1.48, -4.32), tint, false)
		for j in 3:
			box(
				self,
				Vector3(0.07, 0.015, 0.58),
				Vector3(side * 5.85, 0.04, 0.5 + j),
				Color("25323f")
			)
		for j in 2:
			var stripe := box(
				self,
				Vector3(0.47, 0.02, 0.10),
				Vector3(x + (j - 0.5) * 0.41, 0.04, 1.31),
				tint,
				false
			)
			stripe.rotation.y = (j - 0.5) * 1.02
	wall(CONCRETE_WALL, Vector3(0, 0, -front - 0.108), width + 0.4, 0, 2.05)
	wall(CONCRETE_WALL, Vector3(0, 0, front + room.corridor_depth + 0.108), width + 0.4, PI, 0.25)
	var solid: Array = room.screen
	wall(CONCRETE_WALL, Vector3(0, 0, solid[1]), solid[3], PI / 2, 2.0)
	var end: float = solid[1] + solid[3] / 2
	wall(CELL_BARS, Vector3(0, 0, (front + end) / 2), front - end, PI / 2, 1.65)
	# A cutaway divider cap distinguishes solid cover from open sight lines.
	box(self, Vector3(0.27, 0.06, solid[3]), Vector3(0, 2.02, solid[1]), STEEL)
	for j in 5:
		box(self, Vector3(0.28, 0.07, 0.16), Vector3(0, 2.03, end - 0.32 - j * 0.60), SIGNAL, false)
	for j in 11:
		box(self, Vector3(0.14, 0.06, 0.1), Vector3(0, 1.66, end + 0.22 + j * 0.53), STEEL)
	for bars: Array in room.cell_fronts:
		wall(CELL_BARS, Vector3(bars[0], 0, bars[1]), bars[2], 0, 1.25)
	for piece: Dictionary in room.furniture:
		var bounds: Array = piece.bounds
		var furniture: Node3D = FURNITURE_MODELS[piece.model].instantiate()
		furniture.position = Vector3(bounds[0], 0.02, bounds[1])
		add_child(furniture)


func build_stations() -> void:
	for role: String in ROLE_COLORS:
		var pos: Array = room.levers[role]
		var side := -1 if role == NAV else 1
		var tint: Color = ROLE_COLORS[role]
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.position = Vector3(pos[0], 0, pos[1])
		box(pivot, Vector3(1.88, 0.025, 1.45), Vector3(0, 0.041, 0), Color("222f3e"))
		for i in [-1, 1]:
			box(pivot, Vector3(0.065, 0.02, 1.45), Vector3(0.91 * i, 0.06, 0), tint, false)
		var base := Vector3(side * 1.02, 0.32, 0)
		box(pivot, Vector3(0.45, 0.62, 0.54), base, STEEL)
		var lever := Node3D.new()
		pivot.add_child(lever)
		lever.position = base + Vector3.UP * 0.28
		levers[role] = lever
		box(lever, Vector3(0.085, 0.48, 0.085), Vector3.UP * 0.24, Color("b8c2c8"))
		lamps[role] = box(lever, Vector3(0.40, 0.16, 0.16), Vector3.UP * 0.50, SIGNAL, false)
		label(pivot, "A" if side < 0 else "B", Vector3(side * 1.35, 1.43, 0), tint, 0.36)
		for j in 4:
			var stripe := box(
				self,
				Vector3(0.22, 0.02, 0.07),
				Vector3(pos[0] + (j - 1.5) * 0.42, 0.05, 4.12),
				SIGNAL,
				false
			)
			stripe.rotation.y = 0.7
	# Panel is recessed into the floor so players never collide with its display.
	var point := Vector3(room.panel[0], 0, room.panel[1])
	box(self, Vector3(1.65, 0.08, 1.18), point + Vector3.UP * 0.04, Color("18252e"))
	for j in 3:
		box(
			self,
			Vector3(0.35, 0.03, 0.53),
			point + Vector3((j - 1) * 0.45, 0.095, 0),
			ROLE_COLORS[SMUG],
			false
		)
	panel_display = label(
		self, "PANEL", point + Vector3(-0.88, 0.46, -0.48), ROLE_COLORS[SMUG], 0.28
	)
	for bounds: Array in room.gates:
		var gate := Node3D.new()
		add_child(gate)
		gate.position = Vector3(bounds[0], 0, bounds[1])
		gates.append(gate)
		for j in 9:
			box(gate, Vector3(0.068, 1.2, 0.1), Vector3((j - 4) * 0.226, 0.60, 0), STEEL)
		for y in [0.18, 1.16]:
			box(gate, Vector3(bounds[2], 0.11, 0.14), Vector3(0, y, 0), STEEL)
		for side in [-1, 1]:
			var light := Vector3(bounds[0] + side * 1.06, 1.32, bounds[1])
			box(self, Vector3(0.17, 1.32, 0.2), light * Vector3(1, 0.5, 1), STEEL)
			gate_lights.append(box(self, Vector3(0.22, 0.12, 0.23), light, RED, false))
	var pad: Array = room.exit
	exit_pad = box(self, Vector3(pad[2], 0.02, pad[3]), Vector3(pad[0], 0.04, pad[1]), STEEL, false)
	for side in [-1, 1]:
		for j in [-1, 1]:
			var arrow := box(
				self,
				Vector3(0.075, 0.025, 0.44),
				Vector3(side * 2.83, 0.06, pad[1] + j * 0.18),
				MINT,
				false
			)
			arrow.rotation.y = side * j * 0.60
		box(
			self,
			Vector3(0.07, 0.025, pad[3]),
			Vector3(side * pad[2] / 2, 0.05, pad[1]),
			MINT,
			false
		)
	exit_label = label(self, "", Vector3(0, 0.12, 6.9), MINT, 0.31)


func build_patrol() -> void:
	officer = spawn_player("Guard", CHARACTER_MODELS[NAV], Vector3.ZERO)
	box(officer, Vector3(0.43, 0.14, 0.43), Vector3(0, 1.65, 0), Color("152036"))
	box(officer, Vector3(0.36, 0.04, 0.19), Vector3(0, 1.60, 0.23), Color("152036"))
	beam = MeshInstance3D.new()
	beam.mesh = beam_geometry
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)


func update_guard(g: Dictionary, frozen: bool) -> void:
	officer.visible = last_stage == 2
	beam.visible = officer.visible
	if not officer.visible:
		return
	var dx: float = g.x - officer.position.x
	officer.position = Vector3(g.x, 0.04, room.guard_z)
	officer.rotation.y = PI - clampf(dx * 18, -0.7, 0.7)
	play_clip(officer, CHARACTER_MODELS[NAV], absf(dx) > 0.0001 and not frozen, frozen)
	var tint: Color = RED if g.alert > 0 else (SIGNAL if g.investigating else Color("ffc274"))
	beam.position = Vector3(g.x, 0.13, room.guard_z)
	beam.material_override = paint(Color(tint, 0.34), false)
	if last_spread != g.spread:
		last_spread = g.spread
		var end: float = room.beam_end - room.guard_z
		var span := 0.34 + last_spread
		beam_geometry.clear_surfaces()
		beam_geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for v in [
			Vector3(-0.34, 0, 0), Vector3(0.34, 0, 0), Vector3(-span, 0, end), Vector3(span, 0, end)
		]:
			beam_geometry.surface_add_vertex(v)
		beam_geometry.surface_end()


func update_state(state: Dictionary, cut: bool) -> void:
	var frozen: bool = state.mode != "play" or state.caught
	last_stage = int(state.stage)
	for role: String in state.players:
		var point: Array = state.players[role]
		var pos := Vector3(point[0], 0.06, point[1])
		var character: Dictionary = CHARACTER_MODELS[role]
		if not players.has(role):
			players[role] = spawn_player(role, character, pos)
		var avatar: Node3D = players[role]
		var movement := pos - avatar.position
		var walking := movement.length_squared() > 0.000001 and not cut
		if walking:
			avatar.rotation.y = atan2(movement.x, movement.z)
		elif cut:
			avatar.rotation.y = 0.0
		avatar.position = pos
		postures[role].lowered = state.hud[role].crouch
		tags[role].position.y = 1.78 if state.hud[role].crouch else 2.15
		play_clip(avatar, character, walking, frozen, state.hud[role].crouch)
		var pulled: bool = state.open or state.hud[role].holding
		levers[role].rotation.x = 0.88 if pulled else -0.7
		lamps[role].material_override = paint(
			MINT if pulled else (SIGNAL if state.armed else RED), false
		)
	var goal := -1.38 if state.open else 0.0
	lift = goal if cut else move_toward(lift, goal, 0.15)
	for gate in gates:
		gate.position.y = lift
	for lamp in gate_lights:
		lamp.material_override = paint(
			MINT if state.open else (SIGNAL if state.armed else RED), false
		)
	panel_display.text = "OK" if state.armed else "PANEL"
	panel_display.modulate = MINT if state.armed else ROLE_COLORS[SMUG]
	exit_pad.material_override = paint(Color("256b60") if state.open else Color("243341"), false)
	exit_label.text = (
		("LIFT" if last_stage == 1 else "EXIT")
		+ "   %d / 2" % (int(state.hud[NAV].exit) + int(state.hud[SMUG].exit))
	)
	update_guard(state.guard, frozen)


func play_clip(
	avatar: Node3D, character: Dictionary, walking: bool, frozen: bool, crouching := false
) -> void:
	var animation: AnimationPlayer = avatar.get_node("Model/AnimationPlayer")
	var clip: StringName = character.walk if walking else character.idle
	if animation.current_animation != clip:
		animation.play(clip, 0.13)
	animation.speed_scale = 0.0 if frozen else (0.72 if crouching else 1.0)


func spawn_player(role: String, character: Dictionary, position: Vector3) -> Node3D:
	var avatar := Node3D.new()
	avatar.name = role
	avatar.position = position
	add_child(avatar)
	var model: Node3D = character["model"].instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE * character["scale"]
	avatar.add_child(model)
	var color: Color = ROLE_COLORS.get(role, Color("293960"))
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

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.36
	torus.outer_radius = 0.42
	torus.rings = 32
	torus.ring_segments = 8
	ring.mesh = torus
	ring.material_override = paint(RED if role == "Guard" else color, false)
	avatar.add_child(ring)
	ring.position.y = 0.085
	if role == "Guard":
		label(avatar, "!", Vector3(0, 2.15, 0), RED, 0.32)
	else:
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		postures[role] = Crouch.new()
		skeleton.add_child(postures[role])
		tags[role] = label(avatar, "P1" if role == NAV else "P2", Vector3(0, 2.15, 0), color, 0.32)
	return avatar
