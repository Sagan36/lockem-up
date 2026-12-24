extends Node3D

# Self-contained 2.5D (3D SubViewport) studio renderer for interactive prison minigames:
# - "pool": 3D wooden mahogany & emerald felt pool table, cue stick, balls & pocket shot animation
# - "gym": 3D Yard Gym bench press with animated Quaternius lifter & heavy cast-iron barbell
# - "cafeteria": 3D stainless steel counter, food pans, sneeze guard & partitioned meal tray

const LIFTER_MODEL := preload("res://assets/quaternius/man.glb")

var cam: Camera3D
var accent_light: OmniLight3D

var pool_stage: Node3D
var pool_cue_pivot: Node3D
var pool_cue_stick: Node3D
var pool_guide: MeshInstance3D
var pool_sight: Node3D
var pool_cue_ball: MeshInstance3D
var pool_target_ball: MeshInstance3D

var gym_stage: Node3D
var gym_barbell: Node3D
var gym_lifter: Node3D
var gym_bar_y := 1.08

var cafe_stage: Node3D
var cafe_slot_nodes: Array[Node3D] = []
var cafe_last_portions: Array = []

var power_stage: Node3D
var power_levers: Array[Node3D] = []
var power_bulb_mats: Array[StandardMaterial3D] = []

var active_kind := ""
var state := {}
var anim_t := 0.0


func _ready() -> void:
	_setup_studio()
	_build_pool_stage()
	_build_gym_stage()
	_build_cafeteria_stage()
	_build_power_stage()
	_hide_all()


func _make_mat(col: Color, roughness := 0.72, metallic := 0.0, emission := Color.BLACK, emission_e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	if emission_e > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_e
	return m


func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = sz
	var inst := MeshInstance3D.new()
	inst.mesh = b
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.material_override = mat
	parent.add_child(inst)
	return inst


func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = 16
	var inst := MeshInstance3D.new()
	inst.mesh = c
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.material_override = mat
	parent.add_child(inst)
	return inst


func _sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 10
	var inst := MeshInstance3D.new()
	inst.mesh = s
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)
	return inst


func _setup_studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("231c17")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("caba9e")
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_color = Color("fff4df")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

	accent_light = OmniLight3D.new()
	accent_light.position = Vector3(0.0, 2.2, 0.8)
	accent_light.light_color = Color("ffe09e")
	accent_light.light_energy = 1.0
	accent_light.omni_range = 8.0
	add_child(accent_light)

	cam = Camera3D.new()
	cam.fov = 38.0
	cam.current = true
	add_child(cam)


func _build_pool_stage() -> void:
	pool_stage = Node3D.new()
	add_child(pool_stage)

	var wood := _make_mat(Color("482814"), 0.55)
	var felt := _make_mat(Color("0c4135"), 0.88)
	var pocket := _make_mat(Color("0c1014"), 0.95)
	var brass := _make_mat(Color("d6ae4b"), 0.30, 0.75)

	# Concrete floor under table
	_box(pool_stage, Vector3(10, 0.1, 8), Vector3(0.0, -0.05, 0.0), _make_mat(Color("1e1916"), 0.92))
	# Mahogany table base, rails, legs & emerald felt surface
	_box(pool_stage, Vector3(3.15, 0.24, 1.95), Vector3(0.0, 0.62, 0.0), wood)
	_box(pool_stage, Vector3(2.82, 0.06, 1.62), Vector3(0.0, 0.74, 0.0), felt)
	for lx in [-1.35, 1.35]:
		for lz in [-0.75, 0.75]:
			_box(pool_stage, Vector3(0.18, 0.55, 0.18), Vector3(lx, 0.275, lz), wood)
	# Cushioned wooden borders
	_box(pool_stage, Vector3(3.22, 0.10, 0.14), Vector3(0.0, 0.79, -0.92), wood)
	_box(pool_stage, Vector3(3.22, 0.10, 0.14), Vector3(0.0, 0.79, 0.92), wood)
	_box(pool_stage, Vector3(0.14, 0.10, 1.98), Vector3(-1.54, 0.79, 0.0), wood)
	_box(pool_stage, Vector3(0.14, 0.10, 1.98), Vector3(1.54, 0.79, 0.0), wood)
	# 6 dark recessed pockets + brass caps
	for p in [
		Vector3(-1.40, 0.775, -0.78), Vector3(0.0, 0.775, -0.82), Vector3(1.40, 0.775, -0.78),
		Vector3(-1.40, 0.775, 0.78), Vector3(0.0, 0.775, 0.82), Vector3(1.40, 0.775, 0.78),
	]:
		_cyl(pool_stage, 0.11, 0.11, 0.04, p, pocket)
	for cpos in [Vector3(-1.54, 0.84, -0.92), Vector3(1.54, 0.84, -0.92), Vector3(-1.54, 0.84, 0.92), Vector3(1.54, 0.84, 0.92)]:
		_box(pool_stage, Vector3(0.18, 0.04, 0.18), cpos, brass)

	for side in [-1, 1]:
		for i in range(-4, 5):
			if i != 0:
				_box(pool_stage, Vector3(0.027, 0.012, 0.027), Vector3(i * 0.30, 0.845, side * 0.92), brass)
		_box(pool_stage, Vector3(0.055, 0.05, 1.62), Vector3(side * 1.435, 0.795, 0), felt)
	pool_sight = Node3D.new()
	pool_stage.add_child(pool_sight)
	pool_sight.position = Vector3(-0.75, 0.8, 0)
	var chalk := _make_mat(Color("eee4cd"), 0.65)
	for i in 8:
		_cyl(pool_sight, 0.013, 0.013, 0.008, Vector3(0.14 + i * 0.11, 0, 0), chalk)

	# Decorative extra billiard balls
	_sphere(pool_stage, 0.075, Vector3(0.95, 0.845, 0.42), _make_mat(Color("ebca46"), 0.2, 0.1))
	_sphere(pool_stage, 0.075, Vector3(1.12, 0.845, -0.35), _make_mat(Color("161a1f"), 0.2, 0.1))
	_sphere(pool_stage, 0.075, Vector3(0.68, 0.845, -0.52), _make_mat(Color("3b78cf"), 0.2, 0.1))

	# Active White Cue Ball & Red Target Ball
	pool_cue_ball = _sphere(pool_stage, 0.078, Vector3(-0.75, 0.848, 0.0), _make_mat(Color("f5f4ee"), 0.18, 0.05))
	pool_target_ball = _sphere(pool_stage, 0.078, Vector3(0.28, 0.848, 0.0), _make_mat(Color("e04238"), 0.20, 0.08))

	# Emerald target aim guide line on the felt
	pool_guide = _box(pool_stage, Vector3(1.85, 0.012, 0.032), Vector3(0.15, 0.778, 0.0), _make_mat(Color("6ef5b8"), 0.3, 0.0, Color("4be09d"), 1.6))

	# Wooden Pool Cue Pivot centered at the Cue Ball
	pool_cue_pivot = Node3D.new()
	pool_cue_pivot.position = Vector3(-0.75, 0.88, 0.0)
	pool_stage.add_child(pool_cue_pivot)
	pool_cue_stick = Node3D.new()
	pool_cue_pivot.add_child(pool_cue_stick)
	_cyl(pool_cue_stick, 0.014, 0.028, 1.55, Vector3(-0.92, 0.04, 0.0), _make_mat(Color("dec292"), 0.45), Vector3(0.0, 0.0, 86.0))
	_cyl(pool_cue_stick, 0.028, 0.032, 0.48, Vector3(-1.46, 0.08, 0.0), _make_mat(Color("2e241f"), 0.55), Vector3(0.0, 0.0, 86.0))


func _build_gym_stage() -> void:
	gym_stage = Node3D.new()
	add_child(gym_stage)

	var mat_rubber := _make_mat(Color("36312b"), 0.90)
	var mat_steel := _make_mat(Color("6e6556"), 0.38, 0.72)
	var mat_pad := _make_mat(Color("a83228"), 0.75)
	var mat_iron := _make_mat(Color("25231e"), 0.45, 0.65)
	var mat_chrome := _make_mat(Color("d6e2e8"), 0.20, 0.90)

	# Rubber yard gym floor + bench frame + padded cushion + barbell rack uprights
	_box(gym_stage, Vector3(4.5, 0.08, 3.6), Vector3(0.0, -0.04, 0.0), mat_rubber)
	_box(gym_stage, Vector3(1.65, 0.14, 0.52), Vector3(0.0, 0.50, 0.0), mat_pad)
	_box(gym_stage, Vector3(0.12, 0.48, 0.44), Vector3(-0.62, 0.24, 0.0), mat_steel)
	_box(gym_stage, Vector3(0.12, 0.48, 0.44), Vector3(0.62, 0.24, 0.0), mat_steel)
	# Twin rack uprights holding the barbell
	for uz in [-0.58, 0.58]:
		_box(gym_stage, Vector3(0.10, 1.32, 0.10), Vector3(-0.55, 0.66, uz), mat_steel)
		_box(gym_stage, Vector3(0.26, 0.06, 0.26), Vector3(-0.55, 0.03, uz), mat_steel)

	# 3D Quaternius character standing / spotting / pumping at the bench!
	gym_lifter = LIFTER_MODEL.instantiate()
	gym_lifter.scale = Vector3.ONE * 0.30
	gym_lifter.position = Vector3(0.18, 0.04, -0.35)
	gym_lifter.rotation_degrees = Vector3(0.0, 22.0, 0.0)
	for child in gym_lifter.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi and mi.mesh:
			for s in mi.mesh.get_surface_count():
				var bm := mi.mesh.surface_get_material(s) as StandardMaterial3D
				if bm and bm.resource_name == "Shirt":
					var custom := bm.duplicate() as StandardMaterial3D
					custom.albedo_color = Color("e67d32")
					mi.set_surface_override_material(s, custom)
	var anim: AnimationPlayer = gym_lifter.get_node_or_null("AnimationPlayer")
	if anim and anim.has_animation(&"HumanArmature|Man_Idle"):
		anim.get_animation(&"HumanArmature|Man_Idle").loop_mode = Animation.LOOP_LINEAR
		anim.play(&"HumanArmature|Man_Idle")
	gym_stage.add_child(gym_lifter)

	# Heavy 3D Chrome Barbell + 4 Cast-Iron Weight Plates
	gym_barbell = Node3D.new()
	gym_barbell.position = Vector3(-0.45, 1.08, 0.0)
	gym_stage.add_child(gym_barbell)
	_cyl(gym_barbell, 0.032, 0.032, 1.95, Vector3.ZERO, mat_chrome, Vector3(90.0, 0.0, 0.0))
	for pz in [-0.76, -0.66, 0.66, 0.76]:
		var pr := 0.28 if absf(pz) < 0.70 else 0.22
		_cyl(gym_barbell, pr, pr, 0.065, Vector3(0.0, 0.0, pz), mat_iron, Vector3(90.0, 0.0, 0.0))


func _build_cafeteria_stage() -> void:
	cafe_stage = Node3D.new()
	add_child(cafe_stage)

	var steel := _make_mat(Color("9e9381"), 0.32, 0.72)
	var tray_mat := _make_mat(Color("c5b8a5"), 0.28, 0.65)
	var tray_well := _make_mat(Color("887c69"), 0.40, 0.55)
	var counter_base := _make_mat(Color("5d5a4f"), 0.75)

	# Counter top + backdrop hot-food pans
	_box(cafe_stage, Vector3(4.4, 0.50, 2.2), Vector3(0.0, 0.25, -0.2), counter_base)
	_box(cafe_stage, Vector3(4.5, 0.08, 2.3), Vector3(0.0, 0.54, -0.2), steel)

	# 3 Hot-Food Serving Pans along the back of the counter (Salad, Stew, Mash)
	var pan_cols := [Color("5ea844"), Color("a84932"), Color("ebd06e")]
	for i in 3:
		var px := -1.1 + float(i) * 1.1
		_box(cafe_stage, Vector3(0.86, 0.14, 0.62), Vector3(px, 0.64, -0.82), steel)
		_box(cafe_stage, Vector3(0.74, 0.10, 0.50), Vector3(px, 0.68, -0.82), _make_mat(pan_cols[i], 0.75))

	# Front-and-center 3D Partitioned Cafeteria Meal Tray
	_box(cafe_stage, Vector3(1.85, 0.05, 1.05), Vector3(0.0, 0.605, 0.28), tray_mat)
	_box(cafe_stage, Vector3(0.76, 0.03, 0.76), Vector3(-0.44, 0.628, 0.28), tray_well)
	_box(cafe_stage, Vector3(0.76, 0.03, 0.76), Vector3(0.44, 0.628, 0.28), tray_well)

	# Two compartment anchors where 3D food portions drop in!
	cafe_slot_nodes.clear()
	for sx in [-0.44, 0.44]:
		var anchor := Node3D.new()
		anchor.position = Vector3(sx, 0.66, 0.28)
		cafe_stage.add_child(anchor)
		cafe_slot_nodes.append(anchor)


func _spawn_food_mesh(parent: Node3D, portion_name: String) -> void:
	for child in parent.get_children():
		child.queue_free()
	if portion_name == "Green Salad":
		var leaf := _make_mat(Color("4e9c3e"), 0.85)
		var tom := _make_mat(Color("e04238"), 0.40)
		for ox in [-0.14, 0.0, 0.14]:
			for oz in [-0.10, 0.10]:
				_sphere(parent, 0.13, Vector3(ox, 0.09, oz), leaf)
		_sphere(parent, 0.065, Vector3(-0.08, 0.20, 0.02), tom)
		_sphere(parent, 0.065, Vector3(0.10, 0.19, -0.05), tom)
	elif portion_name == "Hearty Stew":
		var bowl := _make_mat(Color("e6e2d8"), 0.35)
		var broth := _make_mat(Color("8f3b26"), 0.30)
		var carrot := _make_mat(Color("eb8c34"), 0.70)
		_cyl(parent, 0.28, 0.20, 0.18, Vector3(0.0, 0.09, 0.0), bowl)
		_cyl(parent, 0.24, 0.22, 0.06, Vector3(0.0, 0.16, 0.0), broth)
		_box(parent, Vector3(0.08, 0.05, 0.08), Vector3(-0.08, 0.20, 0.04), carrot)
		_box(parent, Vector3(0.09, 0.05, 0.07), Vector3(0.07, 0.20, -0.05), _make_mat(Color("543322"), 0.75))
	else:
		# Mashed Potatoes with gravy pat
		var mash := _make_mat(Color("f0da84"), 0.88)
		var gravy := _make_mat(Color("784d2a"), 0.35)
		_sphere(parent, 0.22, Vector3(0.0, 0.10, 0.0), mash)
		_sphere(parent, 0.15, Vector3(0.04, 0.22, -0.02), mash)
		_cyl(parent, 0.11, 0.13, 0.04, Vector3(0.03, 0.33, -0.02), gravy)


func _build_power_stage() -> void:
	power_stage = Node3D.new()
	add_child(power_stage)

	var steel := _make_mat(Color("4c4840"), 0.50, 0.65)
	var cabinet := _make_mat(Color("302a25"), 0.62, 0.55)
	var copper := _make_mat(Color("c47c44"), 0.32, 0.78)
	var handle_red := _make_mat(Color("d94538"), 0.45)
	var hazard_y := _make_mat(Color("e6b843"), 0.55)

	# Concrete back wall & industrial steel breaker cabinet
	_box(power_stage, Vector3(5.0, 3.2, 0.2), Vector3(0.0, 0.8, -0.55), _make_mat(Color("595043"), 0.92))
	_box(power_stage, Vector3(2.8, 1.85, 0.45), Vector3(0.0, 0.85, -0.22), cabinet)
	_box(power_stage, Vector3(2.9, 0.12, 0.52), Vector3(0.0, 1.80, -0.22), hazard_y)
	# Twin copper transformer coils mounted on top
	for cx in [-0.72, 0.72]:
		_cyl(power_stage, 0.20, 0.20, 0.46, Vector3(cx, 2.08, -0.22), copper)
		_cyl(power_stage, 0.24, 0.24, 0.06, Vector3(cx, 2.28, -0.22), steel)

	# 3 hinged industrial knife-switch breakers with live status indicator bulbs
	power_levers.clear()
	power_bulb_mats.clear()
	for i in 3:
		var bx := -0.82 + float(i) * 0.82
		_box(power_stage, Vector3(0.56, 1.15, 0.08), Vector3(bx, 0.82, 0.02), steel)
		var bmat := _make_mat(Color("655b4e"), 0.25, 0.0, Color("ff3b30"), 0.0)
		power_bulb_mats.append(bmat)
		_sphere(power_stage, 0.11, Vector3(bx, 1.48, 0.08), bmat)
		# Hinged lever pivot
		var pivot := Node3D.new()
		pivot.position = Vector3(bx, 0.80, 0.06)
		power_stage.add_child(pivot)
		_box(pivot, Vector3(0.08, 0.42, 0.08), Vector3(0.0, 0.20, 0.12), copper)
		_cyl(pivot, 0.06, 0.06, 0.34, Vector3(0.0, 0.40, 0.14), handle_red, Vector3(0.0, 0.0, 90.0))
		pivot.rotation_degrees = Vector3(-40.0, 0.0, 0.0)
		power_levers.append(pivot)


func _hide_all() -> void:
	pool_stage.hide()
	gym_stage.hide()
	cafe_stage.hide()
	power_stage.hide()


func apply_state(next: Dictionary) -> void:
	state = next
	var kind := str(next.get("kind", ""))
	if kind != active_kind:
		active_kind = kind
		_hide_all()
		accent_light.light_energy = 0.18 if kind == "pool" else 1.0
		cafe_last_portions.clear()
		if kind == "pool":
			pool_stage.show()
			cam.position = Vector3(0, 3.65, 1.38)
			cam.look_at(Vector3(0.0, 0.77, 0.0), Vector3.UP)
			accent_light.light_color = Color("ffe8b8")
		elif kind == "gym":
			gym_stage.show()
			cam.position = Vector3(1.85, 1.85, 2.35)
			cam.look_at(Vector3(-0.20, 0.88, 0.0), Vector3.UP)
			accent_light.light_color = Color("ffcf80")
		elif kind == "cafeteria":
			cafe_stage.show()
			cam.position = Vector3(0.0, 2.15, 2.05)
			cam.look_at(Vector3(0.0, 0.58, -0.05), Vector3.UP)
			accent_light.light_color = Color("fff2d4")
		elif kind == "power_sabotage":
			power_stage.show()
			cam.position = Vector3(0.0, 1.35, 3.05)
			cam.look_at(Vector3(0.0, 1.02, -0.15), Vector3.UP)
			accent_light.light_color = Color("ffd27a")

	if kind == "cafeteria":
		var portions: Array = next.get("portions", [])
		if portions != cafe_last_portions:
			cafe_last_portions = portions.duplicate()
			for i in cafe_slot_nodes.size():
				if i < portions.size():
					_spawn_food_mesh(cafe_slot_nodes[i], str(portions[i]))
				else:
					for ch in cafe_slot_nodes[i].get_children():
						ch.queue_free()


func _process(delta: float) -> void:
	if active_kind.is_empty():
		return
	anim_t += delta
	if active_kind == "pool":
		_animate_pool(delta)
	elif active_kind == "gym":
		_animate_gym(delta)
	elif active_kind == "cafeteria":
		for i in cafe_slot_nodes.size():
			cafe_slot_nodes[i].position.y = 0.66 + sin(anim_t * 3.0 + float(i)) * 0.008
	elif active_kind == "power_sabotage":
		_animate_power(delta)


func _animate_pool(_delta: float) -> void:
	var stage := str(state.get("stage", "aim"))
	var aim := float(state.get("aim", 0.0))
	var target_aim := float(state.get("target_aim", 0.0))
	var power := float(state.get("power", 0.15))
	var roll_p := float(state.get("roll_progress", 0.0))
	var shot_hit := bool(state.get("shot_hit", false))

	var target_yaw := -target_aim * 0.58
	pool_guide.rotation.y = target_yaw
	pool_guide.position = Vector3(-0.75, 0.778, 0.0) + Vector3(cos(target_yaw), 0.0, -sin(target_yaw)) * 0.95
	pool_guide.visible = stage != "roll"

	var cue_yaw := -aim * 0.58
	pool_cue_pivot.rotation.y = cue_yaw
	pool_sight.rotation.y = cue_yaw
	pool_sight.visible = stage != "roll"
	var target_start := Vector3(-0.75, 0.848, 0.0) + Vector3(cos(target_yaw), 0.0, -sin(target_yaw)) * 1.05

	if stage == "roll":
		# Animate cue strike + cue ball colliding with target ball into pocket!
		var pullback := lerpf(-0.45, 0.10, clampf(roll_p * 5.0, 0.0, 1.0))
		pool_cue_stick.position.x = pullback
		var t1 := clampf((roll_p - 0.14) / 0.30, 0.0, 1.0)
		var cue_dir := Vector3(cos(cue_yaw), 0.0, -sin(cue_yaw))
		if shot_hit:
			pool_cue_ball.position = Vector3(-0.75, 0.848, 0.0).lerp(target_start - cue_dir * 0.15, t1)
			var t2 := clampf((roll_p - 0.44) / 0.56, 0.0, 1.0)
			var pocket_pos := Vector3(1.40, 0.848, -0.78 if target_start.z <= 0.0 else 0.78)
			pool_target_ball.position = target_start.lerp(pocket_pos, t2)
			pool_target_ball.position.y = 0.848 - maxf(0.0, (t2 - 0.82) * 0.8)
		else:
			pool_cue_ball.position = Vector3(-0.75, 0.848, 0.0) + cue_dir * (clampf((roll_p - 0.14) / 0.86, 0.0, 1.0) * (0.32 + power * 1.18))
			pool_target_ball.position = target_start
	else:
		pool_cue_ball.position = Vector3(-0.75, 0.848, 0.0)
		pool_target_ball.position = target_start
		pool_cue_stick.position.x = -0.10 - (power * 0.45 if stage == "power" else 0.0)


func _animate_gym(delta: float) -> void:
	var reps := int(state.get("reps", 0))
	var cursor := float(state.get("cursor", 0.5))
	var last_res := str(state.get("last_result", ""))
	var pulse := bool(state.get("pulse", false))

	var target_y := 1.05 + float(reps) * 0.12 + sin(cursor * PI) * 0.16
	if pulse and last_res == "lift":
		target_y += 0.24
		accent_light.light_color = Color("6ef5b8")
	elif pulse and last_res == "miss":
		target_y = 0.96
		accent_light.light_color = Color("ff664d")
	else:
		accent_light.light_color = Color("ffcf80")

	gym_bar_y = lerpf(gym_bar_y, target_y, clampf(delta * 14.0, 0.0, 1.0))
	gym_barbell.position.y = gym_bar_y
	gym_barbell.rotation.x = sin(anim_t * 32.0) * 0.05 if (pulse and last_res == "miss") else 0.0
	gym_lifter.position.y = 0.04 + maxf(0.0, (gym_bar_y - 1.15) * 0.15)


func _animate_power(delta: float) -> void:
	var target_b := int(state.get("target", 0))
	var flipped: Array = state.get("flipped", [false, false, false])
	var spark := bool(state.get("spark", false))
	var pulse := 0.55 + 0.45 * sin(anim_t * 11.0)
	for i in power_levers.size():
		var is_down := i < flipped.size() and bool(flipped[i])
		var want_x := 46.0 if is_down else -40.0
		power_levers[i].rotation_degrees.x = lerpf(power_levers[i].rotation_degrees.x, want_x, clampf(delta * 16.0, 0.0, 1.0))
		var bmat := power_bulb_mats[i]
		if is_down:
			bmat.albedo_color = Color("5fe3ae")
			bmat.emission = Color("4be09d")
			bmat.emission_energy_multiplier = 1.6
		elif i + 1 == target_b:
			bmat.albedo_color = Color("ff4d42")
			bmat.emission = Color("ff3b30")
			bmat.emission_energy_multiplier = 1.6 + pulse * 1.8
		else:
			bmat.albedo_color = Color("6b6053")
			bmat.emission_energy_multiplier = 0.0
	if spark:
		accent_light.light_color = Color("7ce8ff")
		accent_light.light_energy = 2.6 + sin(anim_t * 45.0) * 0.8
	else:
		accent_light.light_color = Color("ffd27a")
		accent_light.light_energy = 1.05
