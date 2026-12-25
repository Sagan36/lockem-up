extends "res://scripts/world/map_part.gd"


func make_character(kind: String) -> Node2D:
	var root := Node2D.new()
	root.hide()
	world.entities_layer.add_child(root)
	if kind in ["Navigator", "Smuggler"]:
		world.player_nodes[kind] = root

	var shadow := Sprite2D.new()
	shadow.name = "Shadow"
	shadow.texture = world.assets.char_shadow
	shadow.scale = Vector2(0.56, 0.56)
	shadow.position = Vector2(2.0, 3.0)
	root.add_child(shadow)

	var body := Sprite2D.new()
	body.name = "Body"
	var charset: Dictionary = world.assets.characters.get(kind, world.assets.characters["Prisoner"])
	body.texture = charset["front"][0]
	body.offset.y = -72.0
	body.scale = Vector2(0.41, 0.41)
	body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	root.add_child(body)

	if kind == "Guard":
		var torch := Sprite2D.new()
		torch.name = "Torch"
		torch.material = world.unshaded
		torch.texture = world.assets.guard_torch
		torch.offset.x = 12.0
		torch.scale = Vector2(0.56, 0.56)
		torch.hide()
		root.add_child(torch)

	# Carried bulky timber plank (hidden unless carrying heavy item)
	var cargo := Sprite2D.new()
	cargo.name = "Cargo"
	cargo.texture = world.assets.characters["timber_carry"]
	cargo.scale = Vector2(0.58, 0.58)
	cargo.position = Vector2(0.0, -20.0)
	cargo.hide()
	root.add_child(cargo)

	if kind in ["Navigator", "Smuggler", "Guard"]:
		var tag_bg := ColorRect.new()
		tag_bg.name = "TagBg"
		tag_bg.color = Color("211914de")
		tag_bg.material = world.unshaded
		tag_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_bg.size = Vector2(72.0 if kind == "Guard" else 52.0, 18.0)
		tag_bg.position = Vector2(-tag_bg.size.x * 0.5, 8.0)
		tag_bg.z_index = 7
		root.add_child(tag_bg)

		var tag := Label.new()
		tag.name = "Tag"
		root.add_child(tag)
		tag.text = "NAV" if kind == "Navigator" else ("SMUG" if kind == "Smuggler" else "Patrol")
		world._style_tag(tag, 10)
		tag.modulate = (
			Color("7ef0d6")
			if kind == "Navigator"
			else (Color("ffc27a") if kind == "Smuggler" else Color("d6e2e8"))
		)
		tag.size = tag_bg.size
		tag.position = tag_bg.position
		tag.z_index = 7

	root.set_meta("kind", kind)
	root.set_meta("walk_phase", 0.0)
	return root


func animate_character(
	node: Node2D,
	target_pos: Vector2,
	delta: float,
	is_heavy := false,
	is_crouched := false,
	facing_override := Vector2.ZERO
) -> void:
	var prev := node.position
	var snapped := prev.distance_to(target_pos) > TILE * 2.5
	node.position = target_pos if snapped else prev.lerp(target_pos, 1.0 - exp(-22.0 * delta))
	var step := Vector2.ZERO if snapped else node.position - prev
	var moving := step.length() > 10.0 * maxf(delta, 0.001)
	var dir := facing_override
	if dir.is_zero_approx() and moving:
		dir = step

	var kind := str(node.get_meta("kind", "Prisoner"))
	var body: Sprite2D = node.get_node("Body")
	var cargo: Sprite2D = node.get_node("Cargo")
	var last := str(node.get_meta("last_facing", "front"))
	var facing := last
	if not dir.is_zero_approx():
		# Dead band around diagonals prevents flicker as directions are rounded.
		var threshold := 0.88 if last == "side" else 1.12
		if absf(dir.x) > absf(dir.y) * threshold:
			facing = "side"
		else:
			facing = "back" if dir.y < 0.0 else "front"
		body.flip_h = facing == "side" and dir.x < 0.0
	node.set_meta("last_facing", facing)
	var charset: Dictionary = world.assets.characters.get(kind, world.assets.characters["Prisoner"])
	var poses: Array = charset[facing]
	var phase := float(node.get_meta("walk_phase"))
	var frame := 0
	if moving:
		var cycle_length := 64.0 if is_crouched or is_heavy else 78.0
		phase = fposmod(phase + step.length() / cycle_length, 1.0)
		node.set_meta("walk_phase", phase)
		frame = 1 + int(phase * (poses.size() - 1))
	body.texture = poses[frame]
	body.scale = Vector2(0.41, 0.34 if is_crouched else 0.41)
	body.position.y = 0.0 if moving else sin(world.anim_time * 2.6 + node.position.x) * 0.6
	cargo.position.y = -20.0 - (1.6 * absf(sin(phase * TAU)) if moving else 0.0)
	if node.get_meta("npc_state", "") == "working_out":
		body.position.y = -absf(sin(world.anim_time * 5.0 + node.position.x)) * 4.0
	var action := str(node.get_meta("npc_state", ""))
	if kind in ["Navigator", "Smuggler"]:
		action = str(
			world.dynamic_state.get(
				"pose" if kind == world.dynamic_state.get("role") else "partner_pose", ""
			)
		)
	if is_heavy:
		action = "carry"
	var poses_by_state := {
		"boat_pressure": "workshop",
		"cooking": "kitchen",
		"cafeteria": "eating",
		"harvest": "gardening",
		"working_out": "gym",
		"fighting": "boxing",
		"reading": "library",
		"boat_hull": "workshop"
	}
	action = poses_by_state.get(action, action)
	var motion := (
		.5
		- (
			.5
			* cos(
				(
					world.anim_time * (8.5 if action in ["boxing", "mining"] else 5.2)
					+ node.position.x * .02
				)
			)
		)
	)
	if kind in ["Navigator", "Smuggler"] and not is_heavy:
		var effort := float(
			world.dynamic_state.get(
				"effort" if kind == world.dynamic_state.get("role") else "partner_effort", -1
			)
		)
		if effort >= 0:
			motion = clampf(effort, 0, 1)
	if action in Art.ACTIONS and (not moving or is_heavy):
		var view_angle := facing if is_heavy else "front"
		body.texture = Art.action_pose(
			kind, action, 0 if is_heavy else roundi(motion * 11), frame, view_angle
		)
		body.flip_h = view_angle == "side" and body.flip_h
	body.rotation = -1.32 if action == "sleeping" and not moving else 0
	cargo.visible = false
	if kind == "Guard":
		var torch: Sprite2D = node.get_node("Torch")
		torch.visible = node.get_meta("flashlight", false)
		torch.position = Vector2(-13.0 if body.flip_h else 13.0, -24.0) + body.position
		torch.rotation = dir.angle()


func _npc_kind_for(archetype: String) -> String:
	match archetype:
		"athlete":
			return "Athlete"
		"hustler":
			return "Hustler"
		"brawler":
			return "Brawler"
		"bookworm":
			return "Bookworm"
		"cook":
			return "Cook"
		_:
			return "Prisoner"


func _update_npc_nodes(npcs: Array) -> void:
	var seen := {}
	for n_var in npcs:
		var npc: Dictionary = n_var
		var nid := str(npc.id)
		seen[nid] = true
		if not world.npc_nodes.has(nid):
			var kind := _npc_kind_for(str(npc.get("archetype", "inmate")))
			if nid in ["athlete_2", "hustler_2", "bookworm_2", "brawler_rico"]:
				kind = {
					"athlete_2": "InmateCrop",
					"hustler_2": "InmateGray",
					"bookworm_2": "Scholar",
					"brawler_rico": "Veteran"
				}[nid]
			if kind == "Prisoner":
				kind = ["Prisoner", "InmateGray", "InmateCrop"][posmod(hash(nid), 3)]
			var created := make_character(kind)
			var ntag := Label.new()
			ntag.name = "NpcTag"
			created.add_child(ntag)
			world._style_tag(ntag, 10)
			ntag.size = Vector2(128.0, 16.0)
			ntag.position = Vector2(-64.0, -78.0)
			ntag.z_index = 7
			world.npc_nodes[nid] = created
		var nnode: Node2D = world.npc_nodes[nid]
		var npos := world.world_position(npc.pos)
		var ndir := Vector2(float(npc.dir[0]), float(npc.dir[1]))
		if not nnode.visible:
			nnode.position = npos
		nnode.set_meta("target_pos", npos)
		nnode.set_meta("target_dir", ndir)
		var st := str(npc.get("state", "idle"))
		nnode.set_meta("npc_state", st)
		var lbl: Label = nnode.get_node("NpcTag")
		var arch := str(npc.get("archetype", "inmate"))
		if st == "fighting":
			lbl.text = "BRAWL!"
			lbl.modulate = Color("ff5c52")
		elif arch == "brawler":
			lbl.text = str(npc.get("name", "Brawler"))
			lbl.modulate = Color("ff9e6b")
		elif arch == "cook":
			lbl.text = "Chef Sal"
			lbl.modulate = Color("f2ebd9")
		elif arch == "athlete" and st == "working_out":
			lbl.text = "Lifting"
			lbl.modulate = Color("8ef0c8")
		elif arch == "hustler" and st == "shooting_pool":
			lbl.text = str(npc.get("name", ""))
			lbl.modulate = Color("ffe082")
		else:
			lbl.text = ""
		if bool(npc.get("can_talk", arch == "brawler" and st != "fighting")):
			if lbl.text.is_empty():
				lbl.text = str(npc.get("name", ""))
			lbl.text += " [E]"
			lbl.modulate = Color("ffe082")
		_update_speech(nid, npc, nnode.position)
		nnode.show()
	for id_var in world.npc_nodes:
		var nid := str(id_var)
		if not seen.has(nid):
			(world.npc_nodes[nid] as Node2D).hide()
			if world.speech_bubbles.has(nid):
				world.speech_bubbles[nid].hide()


func _make_speech_bubble() -> PanelContainer:
	var bubble := PanelContainer.new()
	bubble.material = world.unshaded
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("e8edf2f5")
	style.border_color = Color("141c24")
	style.set_border_width_all(2)
	style.set_corner_radius_all(7)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	bubble.add_theme_stylebox_override("panel", style)

	var label := Label.new()
	label.name = "Speech"
	label.material = world.unshaded
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("10161c"))
	bubble.add_child(label)

	var pointer := Polygon2D.new()
	pointer.name = "Pointer"
	pointer.material = world.unshaded
	pointer.color = Color("141c24")
	pointer.polygon = PackedVector2Array([Vector2(-7, -1), Vector2(7, -1), Vector2(0, 7)])
	bubble.add_child(pointer)
	world.speech_layer.add_child(bubble)
	return bubble


func _update_speech(nid: String, npc: Dictionary, pos: Vector2) -> void:
	var speech := str(npc.get("speech", "")).strip_edges()
	var ttl := float(npc.get("speech_ttl", INF))
	if speech.is_empty() or ttl <= 0.0:
		if world.speech_bubbles.has(nid):
			world.speech_bubbles[nid].hide()
		return
	if not world.speech_bubbles.has(nid):
		world.speech_bubbles[nid] = _make_speech_bubble()
	var bubble: PanelContainer = world.speech_bubbles[nid]
	var label: Label = bubble.get_node("Speech")
	if label.text != speech:
		var font := label.get_theme_font("font")
		var width := font.get_string_size(speech, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		label.custom_minimum_size.x = clampf(ceilf(width), 28.0, 210.0)
		label.size.x = label.custom_minimum_size.x
		label.text = speech
		bubble.reset_size()
	bubble.set_meta("ttl", ttl)
	bubble.show()
	_position_speech(bubble, pos, 0.0)


func _position_speech(bubble: PanelContainer, pos: Vector2, delta: float) -> void:
	if not bubble.visible:
		return
	var ttl := float(bubble.get_meta("ttl")) - delta
	bubble.set_meta("ttl", ttl)
	bubble.visible = ttl > 0.0
	bubble.modulate.a = smoothstep(0.0, 0.6, ttl)
	var anchor := Vector2(bubble.size.x * 0.5, bubble.size.y)
	bubble.position = pos + Vector2(0, -48) - anchor
	bubble.get_node("Pointer").position = anchor
