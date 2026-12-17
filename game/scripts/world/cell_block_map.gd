extends Node3D

const HD2DAssets := preload("res://scripts/world/hd2d_assets.gd")
const Crouch := preload("res://scripts/world/crouch.gd")
const PrisonScenery := preload("res://scripts/world/prison_scenery.gd")
const MAP_PATH := "res://maps/cell_block.json"

const CHARACTER_MODELS := {
	"Navigator": {
		"model": preload("res://assets/quaternius/man.glb"),
		"scale": 0.28,
		"idle": &"HumanArmature|Man_Idle",
		"walk": &"HumanArmature|Man_Walk",
		"materials": {
			"Shirt": Color("4ad6b8"),
			"Pants": Color("2a3947"),
		},
		"ring": Color("64f1d2"),
		"crouch": true,
	},
	"Smuggler": {
		"model": preload("res://assets/quaternius/casual.glb"),
		"scale": 0.74,
		"idle": &"CharacterArmature|Idle",
		"walk": &"CharacterArmature|Walk",
		"materials": {
			"LightBrown": Color("f09348"),
			"LightBlue": Color("2f3540"),
		},
		"ring": Color("ffb662"),
		"crouch": true,
	},
	"Guard": {
		"model": preload("res://assets/quaternius/man.glb"),
		"scale": 0.29,
		"idle": &"HumanArmature|Man_Idle",
		"walk": &"HumanArmature|Man_Walk",
		"materials": {
			"Shirt": Color("1e3554"),
			"Pants": Color("141f2e"),
		},
		"ring": Color("f5c054"),
		"crouch": false,
		"cap": true,
	},
	"Prisoner": {
		"model": preload("res://assets/quaternius/man.glb"),
		"scale": 0.27,
		"idle": &"HumanArmature|Man_Idle",
		"walk": &"HumanArmature|Man_Walk",
		"materials": {
			"Shirt": Color("738799"),
			"Pants": Color("465463"),
		},
		"crouch": false,
	},
}

const SECTOR_TINTS := {
	"library": Color("d8b898"),
	"director": Color("d4a49c"),
	"security": Color("9cbac6"),
	"maintenance": Color("b5c4aa"),
	"storage": Color("c2b392"),
	"perimeter": Color("a8baba"),
}

var assets := HD2DAssets.new()
var map_version: int
var layout: Array
var sectors: Dictionary
var points: Dictionary
var door_defs := {}
var door_nodes := {}
var panel_mesh: MeshInstance3D
var previous_doors: Array = []
var previous_panel := ""

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var dynamic_mesh := ImmediateMesh.new()
var dynamic_instance: MeshInstance3D
var guard_nodes := {}
var item_nodes := {}
var distractor_nodes := {}
var anim_time := 0.0
var target_phase := "free_time"


func build() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	if (not data is Dictionary or not data.get("layout") is Array or not data.has("version")
			or not data.get("sectors") is Dictionary or not data.get("doors") is Dictionary
			or not data.get("points") is Dictionary):
		push_error("Cell Block map is missing or incompatible.")
		return false

	map_version = int(data.version)
	layout = data.layout
	sectors = data.sectors
	points = data.points
	assets.build_all()
	_setup_lighting()

	var floor_sectors := {}
	for sector_var in sectors:
		var sector_name: String = str(sector_var)
		var tiles_str: String = str(sectors[sector_name].tiles)
		for i in tiles_str.length():
			floor_sectors[tiles_str[i]] = sector_name
	for mark_var in data.doors:
		var definition: Dictionary = data.doors[mark_var]
		door_defs[str(definition.id)] = definition
		door_nodes[str(definition.id)] = []

	var floor_buckets := {}
	var wall_positions: Array[Vector3] = []
	var crate_positions: Array[Vector3] = []
	var bar_transforms: Array[Transform3D] = []
	var water_positions: Array[Vector3] = []

	for z in layout.size():
		var line: String = layout[z]
		for x in line.length():
			var mark := line[x]
			if mark == " ":
				continue
			var cx := float(x) + 0.5
			var cz := float(z) + 0.5
			if mark == "~":
				water_positions.append(Vector3(cx, -0.18, cz))
				continue
			if mark == "Q":
				water_positions.append(Vector3(cx, -0.18, cz))
				if (x == 0 or line[x - 1] != "Q") and (z == 0 or layout[z - 1][x] != "Q"):
					_build_boat(Vector3(float(x) + 2.0, 0.0, float(z) + 1.0))
				continue

			# Determine floor material for this cell.
			var sector_name: String = floor_sectors.get(mark, "")
			var floor_key := _floor_key_for(mark, sector_name)
			if not floor_buckets.has(floor_key):
				floor_buckets[floor_key] = []
			floor_buckets[floor_key].append(Vector3(cx, 0.0, cz))

			match mark:
				"#":
					wall_positions.append(Vector3(cx, 0.68, cz))
				"X":
					crate_positions.append(Vector3(cx, 0.52, cz))
				"|":
					for oz in [-0.30, 0.0, 0.30]:
						bar_transforms.append(Transform3D(Basis.IDENTITY, Vector3(cx, 0.65, cz + oz)))
				"=":
					for ox in [-0.30, 0.0, 0.30]:
						bar_transforms.append(Transform3D(Basis.IDENTITY, Vector3(cx + ox, 0.65, cz)))
				"P":
					panel_mesh = _make_box(Vector3(0.75, 1.05, 0.45), Vector3(cx, 0.53, cz), assets.materials["panel_idle"])
					add_child(panel_mesh)
				"+":
					var mat := StandardMaterial3D.new()
					mat.albedo_color = Color("7ad9c0")
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					var tile_mark := _make_box(Vector3(0.55, 0.03, 0.55), Vector3(cx, 0.02, cz), mat)
					add_child(tile_mark)
				"T", "K", "L", "F", "U", "O":
					if x == 0 or line[x - 1] != mark:
						var end := x + 1
						while end < line.length() and line[end] == mark:
							end += 1
						_build_furniture(x, z, end - x, mark)

			if data.doors.has(mark):
				var def: Dictionary = data.doors[mark]
				var door_id := str(def.id)
				var access := str(def.access)
				if access != "passage":
					var mat_key := "door_restricted" if access == "restricted" else "door_closed"
					var is_vertical: bool = (z > 0 and layout[z - 1][x] == mark) or (z + 1 < layout.size() and layout[z + 1][x] == mark)
					var sz := Vector3(0.26, 1.25, 0.96) if is_vertical else Vector3(0.96, 1.25, 0.26)
					var door_node := _make_box(sz, Vector3(cx, 0.63, cz), assets.materials[mat_key])
					add_child(door_node)
					door_nodes[door_id].append(door_node)

	# Build batched MultiMeshes for floors, water, walls, crates, and iron bars.
	for key_var in floor_buckets:
		var key: String = str(key_var)
		var positions: Array = floor_buckets[key]
		var mat := _floor_material_for(key)
		var plane := PlaneMesh.new()
		plane.size = Vector2(1.0, 1.0)
		_add_multimesh_positions(plane, mat, positions, false)

	if not water_positions.is_empty():
		var water_plane := PlaneMesh.new()
		water_plane.size = Vector2(1.0, 1.0)
		_add_multimesh_positions(water_plane, assets.materials["floor_water"], water_positions, false)

	if not wall_positions.is_empty():
		var wall_box := BoxMesh.new()
		wall_box.size = Vector3(1.0, 1.36, 1.0)
		_add_multimesh_positions(wall_box, assets.materials["wall_side"], wall_positions, true)

	if not crate_positions.is_empty():
		var crate_box := BoxMesh.new()
		crate_box.size = Vector3(0.92, 1.04, 0.92)
		_add_multimesh_positions(crate_box, assets.materials["crate"], crate_positions, true)

	if not bar_transforms.is_empty():
		var bar_mesh := CylinderMesh.new()
		bar_mesh.top_radius = 0.055
		bar_mesh.bottom_radius = 0.055
		bar_mesh.height = 1.30
		bar_mesh.radial_segments = 6
		var bar_mat := StandardMaterial3D.new()
		bar_mat.albedo_color = Color("7b8f99")
		bar_mat.metallic = 0.65
		bar_mat.roughness = 0.4
		_add_multimesh_transforms(bar_mesh, bar_mat, bar_transforms, true)

	_build_points()
	PrisonScenery.build_all(self, layout, assets)

	# Dynamic 3D ground overlay mesh (guard cones, acoustic rings, masks, patrol preview).
	dynamic_instance = MeshInstance3D.new()
	dynamic_instance.mesh = dynamic_mesh
	var dyn_mat := StandardMaterial3D.new()
	dyn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dyn_mat.vertex_color_use_as_albedo = true
	dyn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dyn_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dynamic_instance.material_override = dyn_mat
	add_child(dynamic_instance)
	return true


func _setup_lighting() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	sun.light_color = Color("fff6e3")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)

	world_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1f3547")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("89a5ba")
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.18
	env.glow_hdr_threshold = 1.15
	world_env.environment = env
	add_child(world_env)


func _process(delta: float) -> void:
	anim_time += delta
	if sun and world_env and world_env.environment:
		var env := world_env.environment
		var target_sun := Color("fff6e3")
		var target_energy := 1.15
		var target_amb := Color("89a5ba")
		var target_amb_e := 0.62
		var target_fog := Color("243b4d")
		if target_phase == "meal_time":
			target_sun = Color("ffd599")
			target_energy = 0.98
			target_amb = Color("b59b84")
			target_amb_e = 0.54
			target_fog = Color("3c3330")
		elif target_phase == "lockdown":
			target_sun = Color("7da6e8")
			target_energy = 0.56
			target_amb = Color("3a5275")
			target_amb_e = 0.40
			target_fog = Color("0f1b2b")
		var w := clampf(delta * 2.5, 0.0, 1.0)
		sun.light_color = sun.light_color.lerp(target_sun, w)
		sun.light_energy = lerpf(sun.light_energy, target_energy, w)
		env.ambient_light_color = env.ambient_light_color.lerp(target_amb, w)
		env.ambient_light_energy = lerpf(env.ambient_light_energy, target_amb_e, w)
		env.background_color = env.background_color.lerp(target_fog, w)

	# Smoothly animate visible 3D guards every frame.
	for guard_var in guard_nodes.values():
		var gnode: Node3D = guard_var
		if gnode.visible and gnode.has_meta("target_pos"):
			var target_pos: Vector3 = gnode.get_meta("target_pos")
			var facing_dir: Vector2 = gnode.get_meta("target_dir", Vector2(0.0, 1.0))
			animate_character(gnode, target_pos, delta, false, false, facing_dir)

	# Gentle bob for world items.
	for item_node_var in item_nodes.values():
		var item_node: Node3D = item_node_var
		if item_node.visible:
			item_node.position.y = 0.46 + 0.06 * sin(anim_time * 3.5 + item_node.position.x)


func _floor_key_for(mark: String, sector_name: String) -> String:
	if mark == "w":
		return "floor_wood"
	if mark in ["c"]:
		return "floor_yard"
	if mark in ["y", "h"]:
		return "floor_path"
	if sector_name == "coast":
		return "floor_sand"
	if sector_name in ["library", "director"]:
		return "floor_wood"
	if sector_name in SECTOR_TINTS:
		return "tint:" + sector_name
	if mark == ".":
		return "floor_cell"
	return "floor_gallery"


func _floor_material_for(key: String) -> StandardMaterial3D:
	if key.begins_with("tint:"):
		var sector_name := key.substr(5)
		return assets.tinted_material("floor_gallery", SECTOR_TINTS[sector_name])
	return assets.materials[key]


func _add_multimesh_positions(mesh: Mesh, mat: Material, positions: Array, cast_shadow: bool) -> void:
	var transforms: Array[Transform3D] = []
	for pos_var in positions:
		var pos: Vector3 = pos_var
		transforms.append(Transform3D(Basis.IDENTITY, pos))
	_add_multimesh_transforms(mesh, mat, transforms, cast_shadow)


func _add_multimesh_transforms(mesh: Mesh, mat: Material, transforms: Array[Transform3D], cast_shadow: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _make_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = pos
	mesh.material_override = mat
	return mesh


func _build_furniture(x: int, z: int, width: int, mark: String) -> void:
	var cx := float(x) + float(width) * 0.5
	var cz := float(z) + 0.5
	var w := float(width) - 0.12
	var metal_dark := StandardMaterial3D.new()
	metal_dark.albedo_color = Color("2b343b")
	metal_dark.metallic = 0.55
	metal_dark.roughness = 0.45

	match mark:
		"O":
			# Prison bunk/cot: steel frame, headboard, mattress, folded blanket, and pillow.
			var frame_mat := metal_dark
			var pillow_mat := StandardMaterial3D.new()
			pillow_mat.albedo_color = Color("e8e0c8")
			pillow_mat.roughness = 0.92
			var blanket_mat := StandardMaterial3D.new()
			blanket_mat.albedo_color = Color("4c6157")
			blanket_mat.roughness = 0.95
			add_child(_make_box(Vector3(w, 0.12, 0.78), Vector3(cx, 0.24, cz), frame_mat))
			for lx in [-w * 0.46, w * 0.46]:
				for lz in [-0.34, 0.34]:
					add_child(_make_box(Vector3(0.08, 0.26, 0.08), Vector3(cx + lx, 0.13, cz + lz), frame_mat))
			# Headboard & footboard
			add_child(_make_box(Vector3(0.08, 0.62, 0.80), Vector3(cx - w * 0.48, 0.31, cz), frame_mat))
			add_child(_make_box(Vector3(0.08, 0.46, 0.80), Vector3(cx + w * 0.48, 0.23, cz), frame_mat))
			# Mattress, pillow, and folded blanket
			add_child(_make_box(Vector3(w - 0.12, 0.16, 0.72), Vector3(cx, 0.38, cz), assets.materials["bed"]))
			add_child(_make_box(Vector3(0.42, 0.11, 0.54), Vector3(cx - w * 0.34, 0.50, cz), pillow_mat))
			add_child(_make_box(Vector3(w * 0.56, 0.07, 0.74), Vector3(cx + w * 0.15, 0.48, cz), blanket_mat))
		"T":
			# Mess hall / reading table with legs, benches, and steel trays.
			var tray_mat := StandardMaterial3D.new()
			tray_mat.albedo_color = Color("b8c6cc")
			tray_mat.metallic = 0.65
			tray_mat.roughness = 0.35
			add_child(_make_box(Vector3(w, 0.10, 0.76), Vector3(cx, 0.60, cz), assets.materials["table"]))
			for lx in [-w * 0.42, w * 0.42]:
				for lz in [-0.30, 0.30]:
					add_child(_make_box(Vector3(0.09, 0.56, 0.09), Vector3(cx + lx, 0.28, cz + lz), metal_dark))
			# Metal food trays resting on the table
			var tray_count := maxi(1, width - 1)
			for i in tray_count:
				var tx := cx - w * 0.34 + float(i) * (w * 0.68 / maxf(1.0, float(tray_count - 1)))
				add_child(_make_box(Vector3(0.36, 0.03, 0.26), Vector3(tx, 0.665, cz - 0.12), tray_mat))
		"L":
			# Office / Security desk with drawers, paper stack, and glowing monitor/lamp.
			var desk_mat: StandardMaterial3D = assets.materials["table"]
			var paper_mat := StandardMaterial3D.new()
			paper_mat.albedo_color = Color("ede3c8")
			var screen_mat := StandardMaterial3D.new()
			screen_mat.albedo_color = Color("7be3c8")
			screen_mat.emission_enabled = true
			screen_mat.emission = Color("4dc7a8")
			screen_mat.emission_energy_multiplier = 1.6
			add_child(_make_box(Vector3(w, 0.10, 0.80), Vector3(cx, 0.68, cz), desk_mat))
			add_child(_make_box(Vector3(w * 0.28, 0.64, 0.72), Vector3(cx - w * 0.34, 0.32, cz), desk_mat))
			add_child(_make_box(Vector3(w * 0.28, 0.64, 0.72), Vector3(cx + w * 0.34, 0.32, cz), desk_mat))
			add_child(_make_box(Vector3(0.34, 0.04, 0.26), Vector3(cx - 0.32, 0.75, cz + 0.08), paper_mat))
			add_child(_make_box(Vector3(0.46, 0.34, 0.08), Vector3(cx + 0.26, 0.90, cz - 0.14), metal_dark))
			add_child(_make_box(Vector3(0.38, 0.24, 0.09), Vector3(cx + 0.26, 0.91, cz - 0.13), screen_mat))
		"K":
			# Mess hall serving counter with overhanging stainless top and food warming pans.
			var top_mat := StandardMaterial3D.new()
			top_mat.albedo_color = Color("b2c2c7")
			top_mat.metallic = 0.55
			top_mat.roughness = 0.32
			var pan_mat := StandardMaterial3D.new()
			pan_mat.albedo_color = Color("d99a4e")
			pan_mat.roughness = 0.65
			add_child(_make_box(Vector3(w, 0.78, 0.76), Vector3(cx, 0.39, cz), assets.materials["counter"]))
			add_child(_make_box(Vector3(w + 0.08, 0.08, 0.86), Vector3(cx, 0.82, cz), top_mat))
			for i in maxi(2, width - 2):
				var px := cx - w * 0.36 + float(i) * (w * 0.72 / maxf(1.0, float(maxi(2, width - 2) - 1)))
				add_child(_make_box(Vector3(0.44, 0.06, 0.42), Vector3(px, 0.88, cz), pan_mat))
		"F":
			# Tall wooden bookshelf with side frames, top cornice, and colorful book rows.
			var wood_mat: StandardMaterial3D = assets.materials["table"]
			add_child(_make_box(Vector3(w, 1.38, 0.72), Vector3(cx, 0.69, cz), assets.materials["bookshelf"]))
			add_child(_make_box(Vector3(w + 0.08, 0.09, 0.80), Vector3(cx, 1.41, cz), wood_mat))
			add_child(_make_box(Vector3(0.08, 1.38, 0.78), Vector3(cx - w * 0.48, 0.69, cz), wood_mat))
			add_child(_make_box(Vector3(0.08, 1.38, 0.78), Vector3(cx + w * 0.48, 0.69, cz), wood_mat))
		"U":
			# Steel storage lockers with top lip and chrome handles.
			var handle_mat := StandardMaterial3D.new()
			handle_mat.albedo_color = Color("d0dde0")
			handle_mat.metallic = 0.8
			handle_mat.roughness = 0.25
			add_child(_make_box(Vector3(w, 1.40, 0.76), Vector3(cx, 0.70, cz), assets.materials["locker"]))
			add_child(_make_box(Vector3(w + 0.06, 0.07, 0.80), Vector3(cx, 1.42, cz), metal_dark))
			for i in width:
				var hx := float(x) + float(i) + 0.72
				add_child(_make_box(Vector3(0.04, 0.16, 0.06), Vector3(hx, 0.76, cz + 0.40), handle_mat))
		_:
			add_child(_make_box(Vector3(w, 0.62, 0.80), Vector3(cx, 0.31, cz), assets.materials["table"]))


func _build_boat(center: Vector3) -> void:
	var wood_mat: StandardMaterial3D = assets.materials["table"]
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color("473429")
	dark_mat.roughness = 0.88
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("c9b38c")
	trim_mat.roughness = 0.82
	# Hull bottom + raised gunwales (left/right/stern/bow)
	add_child(_make_box(Vector3(3.6, 0.36, 1.72), center + Vector3(0.0, 0.06, 0.0), dark_mat))
	add_child(_make_box(Vector3(3.3, 0.24, 0.14), center + Vector3(0.0, 0.36, -0.78), wood_mat))
	add_child(_make_box(Vector3(3.3, 0.24, 0.14), center + Vector3(0.0, 0.36, 0.78), wood_mat))
	add_child(_make_box(Vector3(0.18, 0.26, 1.66), center + Vector3(-1.68, 0.36, 0.0), wood_mat))
	add_child(_make_box(Vector3(0.45, 0.30, 1.15), center + Vector3(1.75, 0.36, 0.0), dark_mat))
	# Inner deck + benches + wooden oar
	add_child(_make_box(Vector3(3.1, 0.14, 1.38), center + Vector3(0.0, 0.24, 0.0), wood_mat))
	add_child(_make_box(Vector3(0.32, 0.26, 1.48), center + Vector3(-0.7, 0.36, 0.0), trim_mat))
	add_child(_make_box(Vector3(0.32, 0.26, 1.48), center + Vector3(0.7, 0.36, 0.0), trim_mat))
	var oar := _make_box(Vector3(2.1, 0.06, 0.12), center + Vector3(-0.1, 0.44, 0.42), trim_mat)
	oar.rotation_degrees = Vector3(0.0, 11.0, 0.0)
	add_child(oar)


func _build_points() -> void:
	for point_var in points.values():
		var point: Dictionary = point_var
		var at := world_position(point.at)
		match str(point.kind):
			"sign":
				var lbl := Label3D.new()
				lbl.text = str(point.label)
				lbl.font_size = 38
				lbl.pixel_size = 0.0085
				lbl.modulate = Color("f5e3bb")
				lbl.outline_modulate = Color("121d24")
				lbl.outline_size = 10
				lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				lbl.position = at + Vector3(0.0, 1.45, 0.0)
				add_child(lbl)
			"inspect":
				var sp := Sprite3D.new()
				sp.texture = assets.item_textures["note"]
				sp.pixel_size = 0.042
				sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
				sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				sp.position = at + Vector3(0.0, 0.55, 0.0)
				add_child(sp)


func update_props(open_doors: Array, panel: String) -> void:
	if open_doors != previous_doors:
		for id_var in door_nodes:
			var door_id: String = str(id_var)
			var is_open := door_id in open_doors
			for node_var in door_nodes[door_id]:
				var node: Node3D = node_var
				node.visible = not is_open
		previous_doors = open_doors
	if panel != previous_panel and panel_mesh:
		var key := "panel_" + panel
		if assets.materials.has(key):
			panel_mesh.material_override = assets.materials[key]
		previous_panel = panel


func make_character(kind: String) -> Node3D:
	var spec: Dictionary = CHARACTER_MODELS.get(kind, CHARACTER_MODELS["Prisoner"])
	var root := Node3D.new()
	var model: Node3D = (spec["model"] as PackedScene).instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE * float(spec["scale"])
	root.add_child(model)

	var mat_overrides: Dictionary = spec.get("materials", {})
	var meshes: Array[MeshInstance3D] = []
	for child_node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := child_node as MeshInstance3D
		if mesh_inst == null or mesh_inst.mesh == null:
			continue
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		meshes.append(mesh_inst)
		for surface in range(mesh_inst.mesh.get_surface_count()):
			var base_mat := mesh_inst.mesh.surface_get_material(surface) as StandardMaterial3D
			if base_mat != null and mat_overrides.has(base_mat.resource_name):
				var custom := base_mat.duplicate() as StandardMaterial3D
				custom.albedo_color = mat_overrides[base_mat.resource_name]
				mesh_inst.set_surface_override_material(surface, custom)

	var anim: AnimationPlayer = model.get_node("AnimationPlayer")
	var idle_clip: StringName = spec["idle"]
	var walk_clip: StringName = spec["walk"]
	anim.get_animation(idle_clip).loop_mode = Animation.LOOP_LINEAR
	anim.get_animation(walk_clip).loop_mode = Animation.LOOP_LINEAR
	anim.play(idle_clip)

	var crouch_mod: Crouch = null
	if bool(spec.get("crouch", false)):
		var skeletons := model.find_children("*", "Skeleton3D", true, false)
		if not skeletons.is_empty():
			crouch_mod = Crouch.new()
			(skeletons[0] as Skeleton3D).add_child(crouch_mod)

	if bool(spec.get("cap", false)):
		var cap_mat := StandardMaterial3D.new()
		cap_mat.albedo_color = Color("131e30")
		cap_mat.roughness = 0.72
		var badge_mat := StandardMaterial3D.new()
		badge_mat.albedo_color = Color("f0c850")
		badge_mat.metallic = 0.75
		badge_mat.roughness = 0.3
		root.add_child(_make_box(Vector3(0.36, 0.11, 0.36), Vector3(0.0, 1.39, 0.0), cap_mat))
		root.add_child(_make_box(Vector3(0.30, 0.035, 0.16), Vector3(0.0, 1.35, 0.19), cap_mat))
		root.add_child(_make_box(Vector3(0.07, 0.055, 0.02), Vector3(0.0, 1.40, 0.185), badge_mat))

	# Soft ground shadow disc under feet.
	var shadow := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.32
	disc.bottom_radius = 0.32
	disc.height = 0.012
	disc.radial_segments = 16
	shadow.mesh = disc
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.02, 0.04, 0.06, 0.42)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.material_override = smat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position = Vector3(0.0, 0.012, 0.0)
	root.add_child(shadow)

	if spec.has("ring"):
		var ring := MeshInstance3D.new()
		ring.name = "Ring"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.30
		torus.outer_radius = 0.35
		torus.rings = 24
		torus.ring_segments = 8
		ring.mesh = torus
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = spec["ring"]
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = rmat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0.0, 0.026, 0.0)
		root.add_child(ring)
		root.set_meta("ring_mat", rmat)
		root.set_meta("ring_base", spec["ring"])

	root.set_meta("kind", kind)
	root.set_meta("anim", anim)
	root.set_meta("idle_clip", idle_clip)
	root.set_meta("walk_clip", walk_clip)
	if crouch_mod != null:
		root.set_meta("crouch", crouch_mod)
	root.set_meta("meshes", meshes)
	root.set_meta("blended", false)
	root.hide()
	add_child(root)
	return root


func animate_character(
		node: Node3D,
		target_pos: Vector3,
		delta: float,
		is_blended := false,
		is_crouched := false,
		facing_override := Vector2.ZERO
) -> void:
	var prev: Vector3 = node.position
	var weight := 1.0 - exp(-22.0 * delta)
	node.position = node.position.lerp(target_pos, weight)

	var step_vec := Vector2(node.position.x - prev.x, node.position.z - prev.z)
	var speed := step_vec.length() / maxf(delta, 0.001)
	var moving := speed > 0.16

	if moving:
		var target_yaw := atan2(step_vec.x, step_vec.y)
		node.rotation.y = lerp_angle(node.rotation.y, target_yaw, clampf(delta * 16.0, 0.0, 1.0))
	elif facing_override.length_squared() > 0.01:
		var look_yaw := atan2(facing_override.x, facing_override.y)
		node.rotation.y = lerp_angle(node.rotation.y, look_yaw, clampf(delta * 10.0, 0.0, 1.0))

	var anim: AnimationPlayer = node.get_meta("anim")
	var idle_clip: StringName = node.get_meta("idle_clip")
	var walk_clip: StringName = node.get_meta("walk_clip")
	var desired_clip: StringName = walk_clip if moving else idle_clip
	if anim.current_animation != desired_clip:
		anim.play(desired_clip, 0.13)
	if moving:
		anim.speed_scale = 0.72 if is_crouched else clampf(speed * 0.36, 0.85, 1.45)
	else:
		anim.speed_scale = 1.0

	if node.has_meta("crouch"):
		var crouch_mod: Crouch = node.get_meta("crouch")
		crouch_mod.lowered = is_crouched

	var was_blended: bool = bool(node.get_meta("blended", false))
	if is_blended != was_blended:
		node.set_meta("blended", is_blended)
		var meshes: Array = node.get_meta("meshes", [])
		for m_var in meshes:
			var mesh_inst: MeshInstance3D = m_var
			mesh_inst.transparency = 0.42 if is_blended else 0.0
		if node.has_meta("ring_mat"):
			var rmat: StandardMaterial3D = node.get_meta("ring_mat")
			var base_col: Color = node.get_meta("ring_base")
			rmat.albedo_color = Color(base_col.r, base_col.g, base_col.b, 0.35 if is_blended else 0.92)


func update_dynamic(next: Dictionary) -> void:
	dynamic_mesh.clear_surfaces()
	if next.is_empty():
		for gn_var in guard_nodes.values():
			var gn: Node3D = gn_var
			gn.hide()
		for in_var in item_nodes.values():
			var itn: Node3D = in_var
			itn.hide()
		for dn_var in distractor_nodes.values():
			var dn: Node3D = dn_var
			dn.hide()
		return

	var routine: Dictionary = next.get("routine", {})
	target_phase = str(routine.get("phase", "free_time"))

	# Update 3D guard models + floating state labels.
	var guards: Dictionary = next.get("guards", {})
	for id_var in guard_nodes:
		var gid: String = str(id_var)
		var existing_g: Node3D = guard_nodes[gid]
		existing_g.visible = guards.has(gid)
	for id_var in guards:
		var gid: String = str(id_var)
		var g: Dictionary = guards[gid]
		if not guard_nodes.has(gid):
			var created_g := make_character("Guard")
			var lbl := Label3D.new()
			lbl.name = "AlertLabel"
			lbl.font_size = 44
			lbl.pixel_size = 0.011
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lbl.outline_modulate = Color("10161c")
			lbl.outline_size = 10
			lbl.position = Vector3(0.0, 1.78, 0.0)
			created_g.add_child(lbl)
			guard_nodes[gid] = created_g
		var gnode: Node3D = guard_nodes[gid]
		var gpos := world_position(g.pos)
		var gdir := Vector2(float(g.dir[0]), float(g.dir[1]))
		if not gnode.visible:
			gnode.position = gpos
			if gdir.length_squared() > 0.01:
				gnode.rotation.y = atan2(gdir.x, gdir.y)
		gnode.set_meta("target_pos", gpos)
		gnode.set_meta("target_dir", gdir)
		gnode.show()
		var state := str(g.get("state", "patrol"))
		var alert_lbl: Label3D = gnode.get_node("AlertLabel")
		var ring_col := Color("f5c054")
		if state == "curious":
			alert_lbl.text = "?"
			alert_lbl.modulate = Color("f5c054")
			ring_col = Color("f5c054")
		elif state == "investigating":
			alert_lbl.text = "!"
			alert_lbl.modulate = Color("ff7043")
			ring_col = Color("ff7043")
		elif state == "frisking":
			alert_lbl.text = "FRISK!"
			alert_lbl.modulate = Color("ef5350")
			ring_col = Color("ef5350")
		else:
			alert_lbl.text = ""
			ring_col = Color("7b9cb8")
		if gnode.has_meta("ring_mat"):
			var rmat: StandardMaterial3D = gnode.get_meta("ring_mat")
			rmat.albedo_color = ring_col

	# Update 3D world item sprites.
	var seen_items := {}
	var world_items: Array = next.get("items", [])
	for item_var in world_items:
		var item: Dictionary = item_var
		var iid := str(item.id)
		seen_items[iid] = true
		if not item_nodes.has(iid):
			var holder := Node3D.new()
			var sp := Sprite3D.new()
			var cat := str(item.get("category", "discreet"))
			sp.texture = assets.item_textures.get(cat, assets.item_textures["discreet"])
			sp.pixel_size = 0.055
			sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sp.shaded = false
			holder.add_child(sp)
			var ilbl := Label3D.new()
			ilbl.text = str(item.get("name", iid))
			ilbl.font_size = 28
			ilbl.pixel_size = 0.007
			ilbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			ilbl.modulate = Color("8ef0c8") if cat == "concealable" else (Color("ffe082") if cat == "discreet" else Color("ff9e6b"))
			ilbl.outline_modulate = Color("0e141a")
			ilbl.outline_size = 8
			ilbl.position = Vector3(0.0, 0.56, 0.0)
			holder.add_child(ilbl)
			add_child(holder)
			item_nodes[iid] = holder
		var inode: Node3D = item_nodes[iid]
		var ipos := world_position(item.pos)
		inode.position = Vector3(ipos.x, 0.46, ipos.z)
		inode.show()
	for id_var in item_nodes:
		var iid: String = str(id_var)
		if not seen_items.has(iid):
			var hidden_item: Node3D = item_nodes[iid]
			hidden_item.hide()

	# Update 3D distractor sprites (carts / tray racks / compressor).
	var distractors: Array = next.get("distractors", [])
	for dist_var in distractors:
		var dist: Dictionary = dist_var
		var did := str(dist.id)
		if not distractor_nodes.has(did):
			var dholder := Node3D.new()
			var sp := Sprite3D.new()
			sp.name = "Icon"
			sp.texture = assets.item_textures["distractor"]
			sp.pixel_size = 0.062
			sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sp.shaded = false
			dholder.add_child(sp)
			var dlbl := Label3D.new()
			dlbl.text = str(dist.get("name", did))
			dlbl.font_size = 26
			dlbl.pixel_size = 0.0068
			dlbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			dlbl.modulate = Color("ffd97d")
			dlbl.outline_modulate = Color("0e141a")
			dlbl.outline_size = 8
			dlbl.position = Vector3(0.0, 0.62, 0.0)
			dholder.add_child(dlbl)
			add_child(dholder)
			distractor_nodes[did] = dholder
		var dnode: Node3D = distractor_nodes[did]
		var dpos := world_position(dist.pos)
		dnode.position = Vector3(dpos.x, 0.48, dpos.z)
		var dicon: Sprite3D = dnode.get_node("Icon")
		dicon.modulate = Color("ffe082") if bool(dist.get("active", false)) else (Color.WHITE if float(dist.get("cooldown", 0.0)) <= 0.0 else Color("8a9aa3"))
		dnode.show()

	# Draw 3D ground triangles (guard vision cones).
	var has_tris := false
	for id_var in guards:
		var g: Dictionary = guards[id_var]
		if not has_tris:
			dynamic_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			has_tris = true
		var center := world_position(g.pos) + Vector3(0.0, 0.04, 0.0)
		var dir := Vector2(float(g.dir[0]), float(g.dir[1])).normalized()
		var state := str(g.get("state", "patrol"))
		var vr := float(g.get("vision_range", 6.0))
		var half_fov := deg_to_rad(float(g.get("fov_deg", 90.0)) * 0.5)
		var col := Color(0.95, 0.88, 0.45, 0.22)
		if state == "curious":
			col = Color(0.98, 0.72, 0.25, 0.30)
		elif state == "investigating":
			col = Color(0.98, 0.42, 0.22, 0.34)
		elif state == "frisking":
			col = Color(0.95, 0.18, 0.22, 0.40)
		var base_angle := dir.angle()
		for i in 12:
			var a0 := base_angle - half_fov + (half_fov * 2.0) * (float(i) / 12.0)
			var a1 := base_angle - half_fov + (half_fov * 2.0) * (float(i + 1) / 12.0)
			var p0 := center + Vector3(cos(a0) * vr, 0.0, sin(a0) * vr)
			var p1 := center + Vector3(cos(a1) * vr, 0.0, sin(a1) * vr)
			dynamic_mesh.surface_set_color(col)
			dynamic_mesh.surface_add_vertex(center)
			dynamic_mesh.surface_set_color(Color(col.r, col.g, col.b, col.a * 0.35))
			dynamic_mesh.surface_add_vertex(p0)
			dynamic_mesh.surface_add_vertex(p1)
	if has_tris:
		dynamic_mesh.surface_end()

	# Draw 3D ground lines (rings for masks, noises, blend spots, stashes, pass-throughs, patrol preview).
	dynamic_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var drew_line := false

	var ambient_masks: Array = next.get("ambient_masks", [])
	for mask_var in ambient_masks:
		var mask: Dictionary = mask_var
		if bool(mask.get("active", false)):
			_add_ring(world_position(mask.pos), float(mask.radius), 0.05, Color(0.35, 0.88, 0.95, 0.65), 28)
			drew_line = true

	for dist_var in distractors:
		var dist: Dictionary = dist_var
		if bool(dist.get("active", false)):
			_add_ring(world_position(dist.pos), float(dist.radius), 0.05, Color(0.98, 0.78, 0.30, 0.75), 28)
			drew_line = true

	var noises: Array = next.get("noises", [])
	for noise_var in noises:
		var noise: Dictionary = noise_var
		var alpha := clampf(float(noise.get("alpha", 0.5)), 0.0, 1.0)
		var r := maxf(float(noise.radius) * (1.0 - alpha * 0.45), 0.25)
		var col := Color(0.35, 0.85, 0.95, alpha * 0.85) if bool(noise.get("masked", false)) else Color(0.98, 0.45, 0.25, alpha * 0.92)
		_add_ring(world_position(noise.pos), r, 0.06, col, 24)
		drew_line = true

	var stashes: Array = next.get("stashes", [])
	for stash_var in stashes:
		var stash: Dictionary = stash_var
		var stash_items: Array = stash.get("items", [])
		var col := Color("f6d575") if not stash_items.is_empty() else Color("6ca3b8")
		_add_ring(world_position(stash.pos), 0.36, 0.05, col, 12)
		drew_line = true

	var pass_throughs: Array = next.get("pass_throughs", [])
	for pt_var in pass_throughs:
		var pt: Dictionary = pt_var
		var has_item := not str(pt.get("item", "")).is_empty()
		var col := Color("ffe082") if has_item else Color("7fa6a6")
		_add_ring(world_position(pt.pos), 0.42, 0.05, col, 12)
		drew_line = true

	for id_var in guards:
		var g: Dictionary = guards[id_var]
		if g.has("patrol_preview"):
			var preview: Dictionary = g.patrol_preview
			var p0 := world_position(g.pos) + Vector3(0.0, 0.12, 0.0)
			var p1 := world_position(preview.next) + Vector3(0.0, 0.12, 0.0)
			dynamic_mesh.surface_set_color(Color(0.58, 0.95, 0.85, 0.92))
			dynamic_mesh.surface_add_vertex(p0)
			dynamic_mesh.surface_add_vertex(p1)
			_add_ring(world_position(preview.next), 0.32, 0.12, Color(0.58, 0.95, 0.85, 0.92), 12)
			drew_line = true

	if drew_line:
		dynamic_mesh.surface_end()
	else:
		dynamic_mesh.surface_set_color(Color(0, 0, 0, 0))
		dynamic_mesh.surface_add_vertex(Vector3.ZERO)
		dynamic_mesh.surface_add_vertex(Vector3.ZERO)
		dynamic_mesh.surface_end()


func _add_ring(center: Vector3, radius: float, y: float, col: Color, segs: int) -> void:
	dynamic_mesh.surface_set_color(col)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		dynamic_mesh.surface_add_vertex(Vector3(center.x + cos(a0) * radius, y, center.z + sin(a0) * radius))
		dynamic_mesh.surface_add_vertex(Vector3(center.x + cos(a1) * radius, y, center.z + sin(a1) * radius))


func world_position(coords: Array) -> Vector3:
	return Vector3(float(coords[0]), 0.0, float(coords[1]))
