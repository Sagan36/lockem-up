extends RefCounted

# Builds the surrounding island exterior (ocean, cliffs, perimeter fence,
# watchtowers, coastal pines, rocks, exterior pipes/lamps) and interior
# architectural details (wall coping caps, cell fixtures, dock pilings,
# strategic warm lights, hazard markings) so the prison feels grounded
# and immersive with zero empty black void outside the walls.

const HD2DAssets := preload("res://scripts/world/hd2d_assets.gd")


static func build_all(parent: Node3D, layout: Array, assets: HD2DAssets) -> void:
	var map_h := layout.size()
	var map_w := 0
	for line_var in layout:
		map_w = maxi(map_w, str(line_var).length())

	_build_island_exterior(parent, map_w, map_h, assets)
	_build_wall_caps_and_details(parent, layout, assets)
	_build_cell_details(parent, layout)
	_build_room_props_and_decals(parent)
	_build_dock_details(parent, layout, assets)
	_build_interior_lights(parent)


static func _make_mat(col: Color, roughness := 0.85, metallic := 0.0, emission := Color.BLACK, emission_e := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_e > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_e
	return mat


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, cast_shadow := true) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = box
	inst.position = pos
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


static func _add_mm(parent: Node3D, mesh: Mesh, mat: Material, transforms: Array[Transform3D], cast_shadow := true) -> void:
	if transforms.is_empty():
		return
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
	parent.add_child(inst)


static func _build_island_exterior(parent: Node3D, map_w: int, map_h: int, assets: HD2DAssets) -> void:
	var cx := float(map_w) * 0.5
	var cz := float(map_h) * 0.5

	# 1. Vast surrounding ocean so the camera never sees empty black void.
	var sea_plane := PlaneMesh.new()
	sea_plane.size = Vector2(260.0, 260.0)
	var sea_mat := StandardMaterial3D.new()
	sea_mat.albedo_texture = assets.textures["floor_water"]
	sea_mat.albedo_color = Color("7faec2")
	sea_mat.uv1_scale = Vector3(130.0, 130.0, 1.0)
	sea_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sea_mat.roughness = 0.30
	sea_mat.metallic = 0.14
	var sea := MeshInstance3D.new()
	sea.mesh = sea_plane
	sea.material_override = sea_mat
	sea.position = Vector3(cx, -0.24, cz)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sea)

	# 2. Island rocky cliff base & grassy cliff tops around North, West, and East of the prison.
	var cliff_mat := _make_mat(Color("3f4a4f"), 0.94)
	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_texture = assets.textures["floor_yard"]
	grass_mat.albedo_color = Color("7a8763")
	grass_mat.uv1_scale = Vector3(24.0, 24.0, 1.0)
	grass_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	grass_mat.roughness = 0.92

	var apron_mat := StandardMaterial3D.new()
	apron_mat.albedo_texture = assets.textures["floor_path"]
	apron_mat.albedo_color = Color("6b7378")
	apron_mat.uv1_scale = Vector3(18.0, 18.0, 1.0)
	apron_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	apron_mat.roughness = 0.90

	# Main island bedrock under the prison & surrounding cliffs (stops at z=58 so the south beach/dock opens to sea).
	_add_box(parent, Vector3(float(map_w) + 26.0, 0.70, 72.0), Vector3(cx, -0.44, 24.0), cliff_mat, false)
	# Grassy cliff terrace outside the compound walls (North, West, East).
	_add_box(parent, Vector3(float(map_w) + 22.0, 0.14, 11.0), Vector3(cx, -0.10, -5.5), grass_mat, false)
	_add_box(parent, Vector3(11.0, 0.14, 60.0), Vector3(-5.5, -0.10, 29.0), grass_mat, false)
	_add_box(parent, Vector3(11.0, 0.14, 60.0), Vector3(float(map_w) + 5.5, -0.10, 29.0), grass_mat, false)

	# Concrete service apron immediately hugging the outer North, West, and East prison walls.
	_add_box(parent, Vector3(float(map_w) + 7.6, 0.08, 3.8), Vector3(cx, -0.02, -1.9), apron_mat, false)
	_add_box(parent, Vector3(3.8, 0.08, 59.0), Vector3(-1.9, -0.02, 29.5), apron_mat, false)
	_add_box(parent, Vector3(3.8, 0.08, 59.0), Vector3(float(map_w) + 1.9, -0.02, 29.5), apron_mat, false)

	# 3. Exterior industrial pipes running along the outer prison walls.
	var pipe_mat := _make_mat(Color("2e3c47"), 0.55, 0.45)
	var clamp_mat := _make_mat(Color("5b6b75"), 0.50, 0.60)
	for py in [0.35, 0.68]:
		_add_box(parent, Vector3(float(map_w) + 0.8, 0.14, 0.14), Vector3(cx, py, -0.22), pipe_mat)
		_add_box(parent, Vector3(0.14, 0.14, 58.0), Vector3(-0.22, py, 29.0), pipe_mat)
		_add_box(parent, Vector3(0.14, 0.14, 58.0), Vector3(float(map_w) + 0.22, py, 29.0), pipe_mat)

	var clamp_xf: Array[Transform3D] = []
	for ix in range(2, map_w, 4):
		clamp_xf.append(Transform3D(Basis.IDENTITY, Vector3(float(ix), 0.52, -0.22)))
	for iz in range(2, 58, 4):
		clamp_xf.append(Transform3D(Basis.IDENTITY, Vector3(-0.22, 0.52, float(iz))))
		clamp_xf.append(Transform3D(Basis.IDENTITY, Vector3(float(map_w) + 0.22, 0.52, float(iz))))
	var clamp_box := BoxMesh.new()
	clamp_box.size = Vector3(0.22, 0.54, 0.22)
	_add_mm(parent, clamp_box, clamp_mat, clamp_xf, false)

	# 4. Outer perimeter security fence (posts + horizontal wire rails).
	var post_mat := _make_mat(Color("5a6870"), 0.55, 0.65)
	var wire_mat := _make_mat(Color("8a99a3"), 0.45, 0.70)
	var post_xf: Array[Transform3D] = []
	var rail_x_xf: Array[Transform3D] = []
	var rail_z_xf: Array[Transform3D] = []

	var fx_min := -4.2
	var fx_max := float(map_w) + 4.2
	var fz_min := -4.2
	var fz_max := 58.5

	var x_pos := fx_min
	while x_pos <= fx_max + 0.01:
		post_xf.append(Transform3D(Basis.IDENTITY, Vector3(x_pos, 0.95, fz_min)))
		if x_pos + 2.4 <= fx_max + 0.01:
			for ry in [0.55, 1.15, 1.72]:
				rail_x_xf.append(Transform3D(Basis.IDENTITY, Vector3(x_pos + 1.2, ry, fz_min)))
		x_pos += 2.4

	var z_pos := fz_min
	while z_pos <= fz_max + 0.01:
		post_xf.append(Transform3D(Basis.IDENTITY, Vector3(fx_min, 0.95, z_pos)))
		post_xf.append(Transform3D(Basis.IDENTITY, Vector3(fx_max, 0.95, z_pos)))
		if z_pos + 2.4 <= fz_max + 0.01:
			for ry in [0.55, 1.15, 1.72]:
				rail_z_xf.append(Transform3D(Basis.IDENTITY, Vector3(fx_min, ry, z_pos + 1.2)))
				rail_z_xf.append(Transform3D(Basis.IDENTITY, Vector3(fx_max, ry, z_pos + 1.2)))
		z_pos += 2.4

	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.055
	post_mesh.bottom_radius = 0.065
	post_mesh.height = 1.95
	post_mesh.radial_segments = 6
	_add_mm(parent, post_mesh, post_mat, post_xf, true)

	var rail_x_mesh := BoxMesh.new()
	rail_x_mesh.size = Vector3(2.4, 0.04, 0.04)
	_add_mm(parent, rail_x_mesh, wire_mat, rail_x_xf, false)

	var rail_z_mesh := BoxMesh.new()
	rail_z_mesh.size = Vector3(0.04, 0.04, 2.4)
	_add_mm(parent, rail_z_mesh, wire_mat, rail_z_xf, false)

	# 5. Corner Guard Watchtowers outside the prison walls.
	for tower_pos in [
		Vector3(-5.8, 0.0, -5.8),
		Vector3(float(map_w) + 5.8, 0.0, -5.8),
		Vector3(-5.8, 0.0, 29.0),
		Vector3(float(map_w) + 5.8, 0.0, 29.0),
		Vector3(-5.8, 0.0, 56.0),
		Vector3(float(map_w) + 5.8, 0.0, 56.0),
	]:
		_build_watchtower(parent, tower_pos)

	# 6. Exterior yard/perimeter floodlight poles along the service apron.
	var lamp_positions := [
		Vector3(3.5, 0.0, -2.6),
		Vector3(18.5, 0.0, -2.6),
		Vector3(33.5, 0.0, -2.6),
		Vector3(-2.6, 0.0, 6.0),
		Vector3(float(map_w) + 2.6, 0.0, 6.0),
		Vector3(-2.6, 0.0, 22.0),
		Vector3(float(map_w) + 2.6, 0.0, 22.0),
		Vector3(-2.6, 0.0, 42.0),
		Vector3(float(map_w) + 2.6, 0.0, 42.0),
	]
	_build_exterior_lamps(parent, lamp_positions)

	# 7. Coastal pine trees and island boulders on the outer cliffs.
	_build_foliage_and_rocks(parent, map_w)


static func _build_watchtower(parent: Node3D, base_pos: Vector3) -> void:
	var steel := _make_mat(Color("34404a"), 0.65, 0.45)
	var concrete := _make_mat(Color("5d6a70"), 0.88)
	var roof := _make_mat(Color("273138"), 0.78)
	var glow := _make_mat(Color("ffe29e"), 0.2, 0.0, Color("ffcf70"), 2.4)

	# 4 corner legs
	for ox in [-0.75, 0.75]:
		for oz in [-0.75, 0.75]:
			_add_box(parent, Vector3(0.20, 3.0, 0.20), base_pos + Vector3(ox, 1.5, oz), steel)
	# Platform + cabin + warm lit window strip + roof
	_add_box(parent, Vector3(2.3, 0.22, 2.3), base_pos + Vector3(0.0, 3.05, 0.0), concrete)
	_add_box(parent, Vector3(1.8, 0.75, 1.8), base_pos + Vector3(0.0, 3.52, 0.0), concrete)
	_add_box(parent, Vector3(1.88, 0.48, 1.88), base_pos + Vector3(0.0, 4.10, 0.0), glow, false)
	_add_box(parent, Vector3(2.5, 0.24, 2.5), base_pos + Vector3(0.0, 4.48, 0.0), roof)


static func _build_exterior_lamps(parent: Node3D, positions: Array) -> void:
	var pole_mat := _make_mat(Color("2b353d"), 0.55, 0.60)
	var bulb_mat := _make_mat(Color("fff0c2"), 0.2, 0.0, Color("ffd782"), 2.6)
	var pole_xf: Array[Transform3D] = []
	var head_xf: Array[Transform3D] = []
	var bulb_xf: Array[Transform3D] = []

	for pos_var in positions:
		var p: Vector3 = pos_var
		pole_xf.append(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 1.45, 0.0)))
		head_xf.append(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 2.95, 0.0)))
		bulb_xf.append(Transform3D(Basis.IDENTITY, p + Vector3(0.0, 2.86, 0.0)))

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.06
	pole_mesh.bottom_radius = 0.09
	pole_mesh.height = 2.9
	pole_mesh.radial_segments = 6
	_add_mm(parent, pole_mesh, pole_mat, pole_xf, true)

	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.45, 0.12, 0.45)
	_add_mm(parent, head_mesh, pole_mat, head_xf, false)

	var bulb_mesh := BoxMesh.new()
	bulb_mesh.size = Vector3(0.32, 0.08, 0.32)
	_add_mm(parent, bulb_mesh, bulb_mat, bulb_xf, false)


static func _build_foliage_and_rocks(parent: Node3D, map_w: int) -> void:
	var trunk_mat := _make_mat(Color("4f3b2c"), 0.92)
	var foliage_dark := _make_mat(Color("2d4a3a"), 0.90)
	var foliage_mid := _make_mat(Color("3b5e46"), 0.88)
	var rock_mat := _make_mat(Color("525c61"), 0.95)

	var trunk_xf: Array[Transform3D] = []
	var cone_low_xf: Array[Transform3D] = []
	var cone_high_xf: Array[Transform3D] = []
	var rock_xf: Array[Transform3D] = []

	var tree_spots: Array[Vector2] = [
		Vector2(-8.0, -7.5), Vector2(-2.5, -8.8), Vector2(4.5, -8.0), Vector2(11.5, -9.0),
		Vector2(21.0, -8.2), Vector2(28.0, -8.8), Vector2(34.5, -7.8), Vector2(43.5, -7.5),
		Vector2(-8.2, 2.5), Vector2(-9.0, 11.5), Vector2(-7.8, 19.5), Vector2(-8.8, 36.5),
		Vector2(-8.0, 46.5), Vector2(-9.2, 52.5),
		Vector2(float(map_w) + 8.2, 3.0), Vector2(float(map_w) + 9.0, 12.0),
		Vector2(float(map_w) + 7.8, 21.0), Vector2(float(map_w) + 8.8, 38.0),
		Vector2(float(map_w) + 8.0, 48.0), Vector2(float(map_w) + 9.0, 53.5),
	]
	for i in tree_spots.size():
		var t := tree_spots[i]
		var s := 0.85 + float(i % 4) * 0.14
		trunk_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), Vector3(t.x, 0.45 * s, t.y)))
		cone_low_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), Vector3(t.x, 1.35 * s, t.y)))
		cone_high_xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s * 0.78, s * 0.85, s * 0.78)), Vector3(t.x, 2.25 * s, t.y)))

	var rock_spots: Array[Vector3] = [
		Vector3(-6.2, -0.02, -1.5), Vector3(-9.5, -0.05, 6.8), Vector3(-7.0, -0.02, 15.2),
		Vector3(-9.8, -0.05, 25.0), Vector3(-6.8, -0.02, 41.0), Vector3(-10.0, -0.05, 58.0),
		Vector3(float(map_w) + 6.5, -0.02, -2.0), Vector3(float(map_w) + 9.5, -0.05, 8.0),
		Vector3(float(map_w) + 7.2, -0.02, 17.5), Vector3(float(map_w) + 9.6, -0.05, 33.0),
		Vector3(float(map_w) + 6.8, -0.02, 44.5), Vector3(float(map_w) + 9.8, -0.05, 57.5),
		Vector3(1.5, -0.05, -6.8), Vector3(15.0, -0.05, -7.2), Vector3(25.5, -0.05, -6.6),
		Vector3(3.2, -0.08, 60.5), Vector3(33.5, -0.08, 61.0), Vector3(14.0, -0.10, 65.5),
		Vector3(31.0, -0.10, 66.2),
	]
	for i in rock_spots.size():
		var r := rock_spots[i]
		var b := Basis(Vector3.UP, float(i) * 0.9).scaled(Vector3(1.0 + float(i % 3) * 0.35, 0.55 + float(i % 2) * 0.3, 0.9 + float((i + 1) % 3) * 0.3))
		rock_xf.append(Transform3D(b, r))

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 6
	_add_mm(parent, trunk_mesh, trunk_mat, trunk_xf, true)

	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.02
	cone_mesh.bottom_radius = 1.05
	cone_mesh.height = 1.65
	cone_mesh.radial_segments = 7
	_add_mm(parent, cone_mesh, foliage_dark, cone_low_xf, true)
	_add_mm(parent, cone_mesh, foliage_mid, cone_high_xf, true)

	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.72
	rock_mesh.height = 1.15
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	_add_mm(parent, rock_mesh, rock_mat, rock_xf, true)


static func _build_wall_caps_and_details(parent: Node3D, layout: Array, assets: HD2DAssets) -> void:
	var cap_xf: Array[Transform3D] = []
	var hazard_xf: Array[Transform3D] = []
	var sconce_xf: Array[Transform3D] = []

	for z in layout.size():
		var line: String = str(layout[z])
		for x in line.length():
			var mark := line[x]
			var cx := float(x) + 0.5
			var cz := float(z) + 0.5
			if mark == "#":
				cap_xf.append(Transform3D(Basis.IDENTITY, Vector3(cx, 1.40, cz)))
				# Place subtle interior wall sconces at spaced intervals on south-facing walls.
				if z + 1 < layout.size() and x % 6 == 3 and str(layout[z + 1])[x] in [":", "m", "f", "b", "g", "a", "u", "v"]:
					sconce_xf.append(Transform3D(Basis.IDENTITY, Vector3(cx, 1.06, cz + 0.53)))
			elif mark in ["J", "S", "M", "D"]:
				hazard_xf.append(Transform3D(Basis.IDENTITY, Vector3(cx, 0.018, cz)))

	# Dark architectural coping cap on top of every wall.
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(1.04, 0.11, 1.04)
	_add_mm(parent, cap_mesh, assets.materials["wall_top"], cap_xf, false)

	# Warm glowing wall sconces mounted along interior walls.
	var sconce_mat := _make_mat(Color("ffdf96"), 0.2, 0.0, Color("ffbe55"), 2.2)
	var sconce_mesh := BoxMesh.new()
	sconce_mesh.size = Vector3(0.32, 0.14, 0.10)
	_add_mm(parent, sconce_mesh, sconce_mat, sconce_xf, false)

	# Caution/threshold plates under restricted & heavy security doors.
	var haz_mat := _make_mat(Color("d6a23e"), 0.72)
	var haz_mesh := BoxMesh.new()
	haz_mesh.size = Vector3(0.92, 0.02, 0.92)
	_add_mm(parent, haz_mesh, haz_mat, hazard_xf, false)


static func _build_cell_details(parent: Node3D, layout: Array) -> void:
	if layout.size() < 7:
		return
	var metal_mat := _make_mat(Color("9aa8b0"), 0.35, 0.65)
	var dark_mat := _make_mat(Color("253038"), 0.85)
	var wood_mat := _make_mat(Color("8a6242"), 0.85)
	var chair_mat := _make_mat(Color("3c556e"), 0.80)
	var rug_red := _make_mat(Color("a8382b"), 0.95)
	var rug_gold := _make_mat(Color("d9a84e"), 0.90)
	var grate_mat := _make_mat(Color("38434a"), 0.55, 0.55)
	var sconce_mat := _make_mat(Color("ffe4a8"), 0.2, 0.0, Color("ffc86b"), 2.0)

	# Six cells along z=1..5, each spanning 5 interior tiles (x = 1..5, 7..11, 13..17, 19..23, 25..29, 31..35).
	for idx in 6:
		var cell_x := 1 + idx * 6
		var center_x := float(cell_x) + 2.5

		# Wall-mounted steel toilet/sink fixture tucked cleanly in the NE corner.
		_add_box(parent, Vector3(0.58, 0.42, 0.46), Vector3(float(cell_x) + 4.52, 0.21, 1.38), metal_mat)
		_add_box(parent, Vector3(0.40, 0.08, 0.30), Vector3(float(cell_x) + 4.52, 0.44, 1.38), dark_mat, false)
		_add_box(parent, Vector3(0.46, 0.56, 0.26), Vector3(float(cell_x) + 4.52, 0.64, 1.16), metal_mat)

		# Small cell desk + stool tucked in the NW corner (z=1.36).
		_add_box(parent, Vector3(0.76, 0.56, 0.44), Vector3(float(cell_x) + 0.56, 0.28, 1.34), wood_mat)
		_add_box(parent, Vector3(0.32, 0.36, 0.32), Vector3(float(cell_x) + 0.56, 0.18, 1.72), chair_mat)

		# Rich red & gold woven rug in the center of the cell (flush, no collision).
		_add_box(parent, Vector3(1.65, 0.014, 1.10), Vector3(center_x, 0.008, 3.65), rug_red, false)
		_add_box(parent, Vector3(1.38, 0.016, 0.84), Vector3(center_x, 0.010, 3.65), rug_gold, false)
		_add_box(parent, Vector3(1.22, 0.018, 0.68), Vector3(center_x, 0.012, 3.65), rug_red, false)

		# Floor shower/drainage grate in the SE cell corner (flush).
		_add_box(parent, Vector3(0.56, 0.015, 0.56), Vector3(float(cell_x) + 4.50, 0.009, 5.45), grate_mat, false)

		# Warm wall sconce on the north cell wall.
		_add_box(parent, Vector3(0.38, 0.14, 0.10), Vector3(center_x, 1.08, 1.04), sconce_mat, false)

		# Stenciled floor label "CELL 01..06" (Prison Architect style).
		_add_floor_stencil(parent, "CELL 0%d" % (idx + 1), Vector3(center_x, 0.022, 4.95), 0.012)

		# Cell number plaque above the cell front wall.
		var plaque := Label3D.new()
		plaque.text = "C-0%d" % (idx + 1)
		plaque.font_size = 30
		plaque.pixel_size = 0.0075
		plaque.modulate = Color("d8e3e8")
		plaque.outline_modulate = Color("121a21")
		plaque.outline_size = 8
		plaque.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		plaque.position = Vector3(center_x, 1.56, 6.5)
		parent.add_child(plaque)


static func _add_floor_stencil(parent: Node3D, text: String, pos: Vector3, px_size := 0.022) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 64
	lbl.pixel_size = px_size
	lbl.modulate = Color(0.10, 0.13, 0.16, 0.42)
	lbl.outline_size = 0
	lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	lbl.position = pos
	parent.add_child(lbl)


static func _add_potted_plant(parent: Node3D, pos: Vector3) -> void:
	var pot_mat := _make_mat(Color("8c5236"), 0.88)
	var leaf_mat := _make_mat(Color("3b7a47"), 0.85)
	_add_box(parent, Vector3(0.38, 0.34, 0.38), pos + Vector3(0.0, 0.17, 0.0), pot_mat)
	_add_box(parent, Vector3(0.56, 0.42, 0.56), pos + Vector3(0.0, 0.48, 0.0), leaf_mat)
	_add_box(parent, Vector3(0.36, 0.30, 0.36), pos + Vector3(0.0, 0.72, 0.0), leaf_mat)


static func _build_room_props_and_decals(parent: Node3D) -> void:
	var grate_mat := _make_mat(Color("344048"), 0.50, 0.60)
	var rug_red := _make_mat(Color("a33529"), 0.95)
	var rug_gold := _make_mat(Color("d9a84e"), 0.90)
	var pool_green := _make_mat(Color("2a7d4a"), 0.80)
	var ping_blue := _make_mat(Color("28768c"), 0.75)
	var wood_dark := _make_mat(Color("5c3d28"), 0.82)
	var white_mat := _make_mat(Color("e6edf0"), 0.65)
	var water_jug := _make_mat(Color("5cc5eb"), 0.25, 0.1)
	var metal_dark := _make_mat(Color("2d3740"), 0.55, 0.55)
	var vend_glow := _make_mat(Color("7ae8c8"), 0.2, 0.0, Color("48c9a8"), 1.5)
	var led_green := _make_mat(Color("5ee887"), 0.2, 0.0, Color("3cd96d"), 1.8)
	var barrel_rust := _make_mat(Color("944b34"), 0.75, 0.3)
	var chalk_mat := _make_mat(Color(0.92, 0.94, 0.88, 0.55), 0.95)
	chalk_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Bold Prison Architect-style stenciled sector titles painted on the floor.
	_add_floor_stencil(parent, "CELL BLOCK", Vector3(9.5, 0.022, 10.2), 0.018)
	_add_floor_stencil(parent, "CELL BLOCK", Vector3(27.5, 0.022, 10.2), 0.018)
	_add_floor_stencil(parent, "COURTYARD", Vector3(18.5, 0.022, 24.5), 0.028)
	_add_floor_stencil(parent, "LIBRARY", Vector3(5.5, 0.022, 34.5), 0.020)
	_add_floor_stencil(parent, "CANTEEN", Vector3(18.5, 0.022, 34.5), 0.024)
	_add_floor_stencil(parent, "SECURITY", Vector3(31.5, 0.022, 34.5), 0.020)
	_add_floor_stencil(parent, "DIRECTOR", Vector3(5.5, 0.022, 46.5), 0.018)
	_add_floor_stencil(parent, "MAINTENANCE", Vector3(18.5, 0.022, 46.5), 0.020)
	_add_floor_stencil(parent, "STORAGE", Vector3(31.5, 0.022, 46.5), 0.020)
	_add_floor_stencil(parent, "PERIMETER", Vector3(18.5, 0.022, 52.5), 0.022)

	# Corridor & gallery floor grates.
	for gx in [5.5, 11.5, 25.5, 31.5]:
		_add_box(parent, Vector3(0.72, 0.014, 0.72), Vector3(gx, 0.008, 15.5), grate_mat, false)

	# Courtyard chalk exercise lines & corner planters (purely visual, flush or in corners).
	_add_box(parent, Vector3(10.0, 0.012, 0.08), Vector3(18.5, 0.010, 20.5), chalk_mat, false)
	_add_box(parent, Vector3(10.0, 0.012, 0.08), Vector3(18.5, 0.010, 27.5), chalk_mat, false)
	_add_box(parent, Vector3(0.08, 0.012, 7.0), Vector3(13.5, 0.010, 24.0), chalk_mat, false)
	_add_box(parent, Vector3(0.08, 0.012, 7.0), Vector3(23.5, 0.010, 24.0), chalk_mat, false)
	for p in [
		Vector3(1.5, 0.0, 18.6), Vector3(35.5, 0.0, 18.6),
		Vector3(1.5, 0.0, 28.4), Vector3(35.5, 0.0, 28.4),
		Vector3(11.6, 0.0, 30.6), Vector3(25.4, 0.0, 30.6),
		Vector3(1.6, 0.0, 30.6), Vector3(9.4, 0.0, 42.6),
	]:
		_add_potted_plant(parent, p)

	# Recreation props tucked along courtyard walls (pool table & ping-pong table in NW/NE yard nooks).
	# Pool table near west yard wall (x=2.3, z=24.0)
	_add_box(parent, Vector3(1.4, 0.62, 2.2), Vector3(2.3, 0.31, 24.0), wood_dark)
	_add_box(parent, Vector3(1.16, 0.06, 1.96), Vector3(2.3, 0.64, 24.0), pool_green)
	# Ping-pong table near east yard wall (x=34.5, z=24.0)
	_add_box(parent, Vector3(1.4, 0.64, 2.2), Vector3(34.5, 0.32, 24.0), ping_blue)
	_add_box(parent, Vector3(1.44, 0.14, 0.05), Vector3(34.5, 0.70, 24.0), white_mat)

	# Mess Hall water cooler & vending machine against east/west canteen walls + red rugs by counter.
	_add_box(parent, Vector3(0.46, 0.75, 0.46), Vector3(25.45, 0.375, 34.5), white_mat)
	_add_box(parent, Vector3(0.34, 0.44, 0.34), Vector3(25.45, 0.96, 34.5), water_jug)
	_add_box(parent, Vector3(0.56, 1.25, 0.92), Vector3(11.45, 0.625, 36.5), metal_dark)
	_add_box(parent, Vector3(0.58, 0.64, 0.68), Vector3(11.45, 0.74, 36.5), vend_glow, false)
	for rx in [16.0, 18.5, 21.0]:
		_add_box(parent, Vector3(1.2, 0.015, 0.85), Vector3(rx, 0.009, 37.3), rug_red, false)
		_add_box(parent, Vector3(0.95, 0.017, 0.62), Vector3(rx, 0.011, 37.3), rug_gold, false)

	# Director's Office ornate rug & side filing cabinet.
	_add_box(parent, Vector3(4.2, 0.015, 2.6), Vector3(5.5, 0.009, 45.5), rug_red, false)
	_add_box(parent, Vector3(3.6, 0.017, 2.0), Vector3(5.5, 0.011, 45.5), rug_gold, false)
	_add_box(parent, Vector3(3.2, 0.019, 1.6), Vector3(5.5, 0.013, 45.5), rug_red, false)
	_add_box(parent, Vector3(0.56, 1.15, 1.4), Vector3(1.45, 0.575, 44.5), metal_dark)

	# Security server/radio racks against east wall with glowing green status strips.
	for sz in [31.6, 33.0]:
		_add_box(parent, Vector3(0.54, 1.32, 0.96), Vector3(35.5, 0.66, sz), metal_dark)
		_add_box(parent, Vector3(0.56, 0.08, 0.70), Vector3(35.5, 1.05, sz), led_green, false)

	# Maintenance & Storage industrial barrels tucked in corners.
	for bp in [Vector3(11.6, 0.42, 47.4), Vector3(12.3, 0.42, 47.4), Vector3(35.3, 0.42, 41.5), Vector3(35.3, 0.42, 42.3)]:
		var barrel := CylinderMesh.new()
		barrel.top_radius = 0.28
		barrel.bottom_radius = 0.28
		barrel.height = 0.84
		barrel.radial_segments = 10
		var bi := MeshInstance3D.new()
		bi.mesh = barrel
		bi.material_override = barrel_rust
		bi.position = bp
		parent.add_child(bi)


static func _build_dock_details(parent: Node3D, layout: Array, assets: HD2DAssets) -> void:
	var piling_xf: Array[Transform3D] = []
	var bollard_xf: Array[Transform3D] = []
	var lantern_xf: Array[Transform3D] = []

	for z in layout.size():
		var line: String = str(layout[z])
		for x in line.length():
			if line[x] != "w":
				continue
			var left_water := x > 0 and line[x - 1] == "~"
			var right_water := x + 1 < line.length() and line[x + 1] == "~"
			if (left_water or right_water) and z % 2 == 0:
				var px := float(x) + (0.14 if left_water else 0.86)
				var pz := float(z) + 0.5
				piling_xf.append(Transform3D(Basis.IDENTITY, Vector3(px, -0.15, pz)))
				bollard_xf.append(Transform3D(Basis.IDENTITY, Vector3(px, 0.22, pz)))
				if z == 66 or z == 70:
					lantern_xf.append(Transform3D(Basis.IDENTITY, Vector3(px, 0.52, pz)))

	var piling_mesh := CylinderMesh.new()
	piling_mesh.top_radius = 0.11
	piling_mesh.bottom_radius = 0.12
	piling_mesh.height = 0.70
	piling_mesh.radial_segments = 8
	_add_mm(parent, piling_mesh, assets.materials["table"], piling_xf, true)

	var bollard_mat := _make_mat(Color("3c4850"), 0.55, 0.55)
	var bollard_mesh := CylinderMesh.new()
	bollard_mesh.top_radius = 0.13
	bollard_mesh.bottom_radius = 0.10
	bollard_mesh.height = 0.28
	bollard_mesh.radial_segments = 8
	_add_mm(parent, bollard_mesh, bollard_mat, bollard_xf, true)

	var lantern_mat := _make_mat(Color("ffe094"), 0.2, 0.0, Color("ffbe4f"), 2.6)
	var lantern_mesh := BoxMesh.new()
	lantern_mesh.size = Vector3(0.20, 0.26, 0.20)
	_add_mm(parent, lantern_mesh, lantern_mat, lantern_xf, false)


static func _build_interior_lights(parent: Node3D) -> void:
	# Strategic warm/cool OmniLights so each wing has real depth and mood,
	# especially during meal_time sunset and lockdown night.
	var light_defs := [
		{"pos": Vector3(3.5, 2.3, 4.0), "col": Color("ffd799"), "range": 10.0, "energy": 0.75},
		{"pos": Vector3(33.5, 2.3, 4.0), "col": Color("ffd799"), "range": 10.0, "energy": 0.75},
		{"pos": Vector3(18.5, 2.6, 12.0), "col": Color("cfe6f5"), "range": 14.0, "energy": 0.65},
		{"pos": Vector3(18.5, 3.2, 26.5), "col": Color("fff1d4"), "range": 16.0, "energy": 0.55},
		{"pos": Vector3(17.5, 2.5, 37.5), "col": Color("ffdfa8"), "range": 13.0, "energy": 0.65},
		{"pos": Vector3(5.5, 2.4, 41.0), "col": Color("ffd494"), "range": 11.0, "energy": 0.65},
		{"pos": Vector3(31.5, 2.4, 39.0), "col": Color("b8dcf0"), "range": 11.0, "energy": 0.60},
		{"pos": Vector3(23.5, 2.2, 67.5), "col": Color("ffd180"), "range": 11.0, "energy": 0.75},
	]
	for d in light_defs:
		var light := OmniLight3D.new()
		light.position = d["pos"]
		light.light_color = d["col"]
		light.omni_range = float(d["range"])
		light.light_energy = float(d["energy"])
		light.shadow_enabled = false
		parent.add_child(light)
