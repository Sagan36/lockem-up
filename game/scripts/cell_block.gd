extends Node2D

const Controls := preload("res://scripts/controls.gd")
const CellBlockMap := preload("res://scripts/world/cell_block_map.gd")
const Lobby := preload("res://scripts/online/lobby.gd")
const Online := preload("res://scripts/online/online.gd")
const PrisonSFX := preload("res://scripts/audio/prison_sfx.gd")
const MinigameOverlay := preload("res://scripts/ui/minigame_overlay.gd")
const GAME := "cell-block-1"
const ICONS := {"Triangle": "△", "Circle": "○", "Square": "□"}
const PHASE_NAMES := {
	"free_time": "FREE TIME", "meal_time": "MEAL TIME", "lockdown": "LOCKDOWN",
}
const ACCESS_NAMES := {
	"allowed": "ALLOWED", "tolerated": "TOLERATED", "restricted": "RESTRICTED",
}
const DEFAULT_ZOOM := 0.82
const MIN_ZOOM := 0.56
const MAX_ZOOM := 1.35

var controls := Controls.new()
var lobby := Lobby.new()
var sfx := PrisonSFX.new()
var online: Online
var view := {}
var role := ""
var room_code := ""
var local_avatar: Node2D
var partner_avatar: Node2D
var prisoners := {}
var prisoner_targets := {}
var target_zoom := DEFAULT_ZOOM
var inv_panel: PanelContainer
var inv_slots: Array[Label] = []
var bulky_slot: Label
var status_slot: Label
var minigame_overlay: MinigameOverlay
var pause_overlay: ColorRect
var victory_overlay: ColorRect
var victory_route_label: Label
var victory_stats_label: Label

@onready var block: CellBlockMap = $Block
@onready var camera: Camera2D = $Block/Camera2D
@onready var heading: Label = %Heading
@onready var objective: Label = %Objective
@onready var contact: Label = %Contact
@onready var player_role: Label = %PlayerRole
@onready var status: Label = %Status
@onready var bindings: Label = %Bindings


func _ready() -> void:
	get_window().title = "Lock’em Up"
	get_window().min_size = Vector2i(800, 450)
	get_window().focus_exited.connect(controls.clear)
	lobby.title_note = "PRISON ARCHITECT 2D"
	lobby.play_hint = "Two players · Top-Down 2D · Routine, Guards, Frisking, Inventory & Acoustics"
	lobby.idle_back_caption = "Esc   Quit"
	add_child(sfx)
	$HUD.add_child(lobby)
	_build_inventory_hud()
	minigame_overlay = MinigameOverlay.new()
	$HUD.add_child(minigame_overlay)
	_build_pause_overlay()
	_build_victory_overlay()
	lobby.connect_requested.connect(connect_room)
	lobby.back.connect(back)
	if block.build():
		lobby.show_form()
	else:
		lobby.show_form("The Cell Block map could not load.")
		lobby.form.hide()


func connect_room(url: String, code: String) -> void:
	lobby.connecting()
	room_code = code
	online = Online.new()
	online.game = GAME
	online.waiting.connect(func(value: String):
		room_code = value
		lobby.show_code(value)
	)
	online.snapshot.connect(apply_view)
	online.failed.connect(leave_room)
	online.connect_room(url, code)


func leave_room(message := "") -> void:
	if online:
		online.close()
	online = null
	controls.clear()
	view.clear()
	role = ""
	room_code = ""
	for avatar_var in prisoners.values():
		var av: Node2D = avatar_var
		av.hide()
	prisoner_targets.clear()
	if local_avatar:
		local_avatar.hide()
	if partner_avatar:
		partner_avatar.hide()
	block.update_dynamic({})
	sfx.reset_steps()
	if inv_panel:
		inv_panel.hide()
	if minigame_overlay:
		minigame_overlay.hide()
	if pause_overlay:
		pause_overlay.hide()
	if victory_overlay:
		victory_overlay.hide()
	lobby.show_form(message)


func back() -> void:
	if online:
		leave_room()
	else:
		get_tree().quit()


func _exit_tree() -> void:
	if online:
		online.close()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not role.is_empty():
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_zoom = clampf(target_zoom + 0.08, MIN_ZOOM, MAX_ZOOM)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_zoom = clampf(target_zoom - 0.08, MIN_ZOOM, MAX_ZOOM)
			return
	if not event is InputEventKey or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key == KEY_ESCAPE and event.pressed:
		if not role.is_empty():
			var mode_now := str(view.get("mode", "play"))
			if not view.get("minigame", {}).is_empty():
				controls.handle(KEY_G, true, role)
				controls.handle(KEY_G, false, role)
			elif mode_now == "paused":
				controls.menu = "play"
			elif mode_now == "play":
				controls.menu = "pause"
			else:
				leave_room()
		else:
			back()
		get_viewport().set_input_as_handled()
	elif key == KEY_F2 and event.pressed:
		sfx.muted = not sfx.muted
		get_viewport().set_input_as_handled()
	elif key == KEY_R and event.pressed and str(view.get("mode", "play")) in ["won", "paused"]:
		request_restart()
		get_viewport().set_input_as_handled()
	elif not role.is_empty():
		controls.handle(key, event.pressed, role)


func _physics_process(_delta: float) -> void:
	if online:
		online.poll()
	if online and not role.is_empty():
		online.send_input(controls.frame(), role)


func apply_view(next: Dictionary) -> void:
	if next.type == "ready":
		if int(next.get("map_version", -1)) != block.map_version:
			leave_room("The server uses a different Cell Block map. Update the client or server.")
			return
		role = next.role
		if local_avatar:
			local_avatar.queue_free()
			partner_avatar.queue_free()
		var other_role := Controls.SMUG if role == Controls.NAV else Controls.NAV
		local_avatar = block.make_character(role)
		local_avatar.position = block.world_position(next.position)
		local_avatar.show()
		partner_avatar = block.make_character(other_role)
		target_zoom = DEFAULT_ZOOM
		camera.zoom = Vector2(target_zoom, target_zoom)
		camera.position = local_avatar.position
		camera.reset_smoothing()
		if inv_panel:
			inv_panel.show()
		lobby.hide()
	var prev_view := view
	var prev_mode := str(prev_view.get("mode", "play"))
	view = next
	if not prev_view.is_empty() and next.type != "ready":
		sfx.compare_views(prev_view, next)
	var cur_mode := str(next.get("mode", "play"))
	if prev_mode == "won" and cur_mode == "play" and local_avatar:
		local_avatar.position = block.world_position(next.position)
		camera.position = local_avatar.position
		camera.reset_smoothing()
		sfx.reset_steps()
	if minigame_overlay:
		minigame_overlay.apply_state(next.get("minigame", {}) if cur_mode == "play" else {})
	if pause_overlay:
		pause_overlay.visible = cur_mode == "paused"
	if victory_overlay:
		if cur_mode == "won":
			_show_victory(next.get("victory", {}))
		else:
			victory_overlay.hide()
	var panel: String = next.hud.get("panel", "accepted" if "A" in next.doors else "idle")
	block.update_props(next.doors, panel)
	block.update_dynamic(next)
	if not next.has("npcs"):
		for id_var in prisoners:
			var pid: String = str(id_var)
			var p_existing: Node2D = prisoners[pid]
			p_existing.visible = next.prisoners.has(pid)
		for id_var in next.prisoners:
			var pid: String = str(id_var)
			if not prisoners.has(pid):
				prisoners[pid] = block.make_character("Prisoner")
			var pnode: Node2D = prisoners[pid]
			var target := block.world_position(next.prisoners[pid])
			if not pnode.visible:
				pnode.position = target
			prisoner_targets[pid] = target
			pnode.show()
	if next.has("partner") and not partner_avatar.visible:
		partner_avatar.position = block.world_position(next.partner)
	partner_avatar.visible = next.has("partner")
	update_hud()


func _process(delta: float) -> void:
	if role.is_empty() or not local_avatar:
		return
	var hud: Dictionary = view.get("hud", {})
	var crouched := bool(hud.get("crouching", false))
	var heavy := not str(hud.get("bulky", "")).is_empty()
	block.animate_character(local_avatar, block.world_position(view.position), delta, heavy, crouched)
	sfx.update_footsteps(local_avatar.position / CellBlockMap.TILE, delta, crouched, heavy)
	var tunnel: Dictionary = view.get("tunnel", {})
	sfx.update_digging(delta, bool(tunnel.get("digging", false)) and str(view.get("mode", "play")) != "won", str(tunnel.get("mode", "fast")))
	camera.position = local_avatar.position
	var z_val := lerpf(camera.zoom.x, target_zoom, clampf(delta * 10.0, 0.0, 1.0))
	camera.zoom = Vector2(z_val, z_val)
	if partner_avatar and partner_avatar.visible and view.has("partner"):
		block.animate_character(partner_avatar, block.world_position(view.partner), delta)
	for id_var in prisoners:
		var pid: String = str(id_var)
		var pnode: Node2D = prisoners[pid]
		if pnode.visible and prisoner_targets.has(pid):
			block.animate_character(pnode, prisoner_targets[pid], delta)


func update_hud() -> void:
	var hud: Dictionary = view.hud
	var navigator := role == Controls.NAV
	var sector: Dictionary = block.sectors[view.sector]
	var routine: Dictionary = view.get("routine", {})
	var phase := str(routine.get("phase", "free_time"))
	var remaining := int(ceil(float(routine.get("remaining", 0.0))))
	var access_state := str(routine.get("access", "allowed"))
	heading.text = "%s  /  ROOM %s" % [sector.name.to_upper(), room_code]
	player_role.text = "%s  ·  %s %ds [%s]" % [
		role.to_upper(), PHASE_NAMES.get(phase, phase.to_upper()), remaining, ACCESS_NAMES.get(access_state, access_state.to_upper())
	]
	player_role.modulate = Color("95dcc9") if navigator else Color("fac590")
	bindings.text = "WASD Move · E Use/Pick/Dig · G Drop/Pass · T Cover · Q Crouch · C Signals · Esc Pause"
	if navigator:
		bindings.text += " · M Tattoo · F Patrol Read"
	var contact_parts := PackedStringArray()
	if bool(hud.get("crouching", false)):
		contact_parts.append("Crouched")
	if bool(hud.get("masked", false)):
		contact_parts.append("Sound masked")
	if bool(hud.get("focusing", false)):
		contact_parts.append("Patrol read active")
	if bool(hud.get("frisked", false)):
		contact_parts.append("BEING FRISKED!")
	if float(hud.get("strength", 0.0)) > 0.0:
		contact_parts.append("+STRENGTH %ds" % int(ceil(float(hud.get("strength", 0.0)))))
	if float(hud.get("meal_alibi", 0.0)) > 0.0:
		contact_parts.append("MEAL ALIBI %ds" % int(ceil(float(hud.get("meal_alibi", 0.0)))))
	if bool(view.get("brawl", {}).get("active", false)):
		contact_parts.append("CANTEEN BRAWL!")
	if int(view.get("captures", 0)) > 0:
		contact_parts.append("Captures: %d" % int(view.get("captures", 0)))
	if contact_parts.is_empty():
		contact_parts.append("Top-down overview active")
	contact.text = "  ·  ".join(contact_parts)
	_update_inventory_hud(hud)
	var tunnel: Dictionary = view.get("tunnel", {})
	var tun_open := bool(tunnel.get("open", false))
	var tun_stage := int(tunnel.get("stage", 0))
	var tun_stages := int(tunnel.get("stages", 3))
	var tun_ready: Array = tunnel.get("ready", [])
	var boat: Dictionary = view.get("boat", {})
	var boat_rep := bool(boat.get("repaired", false))
	var boat_deliv := bool(boat.get("timber_delivered", false))
	var boat_boarded: Array = boat.get("boarded", [])
	var cur_mode := str(view.get("mode", "play"))
	if cur_mode == "won":
		objective.text = "Escaped together! Press R to play again"
	elif cur_mode == "paused":
		objective.text = "Game paused · press Esc to resume"
	elif boat_rep and role in boat_boarded:
		objective.text = "On board the boat · wait for your partner (%d/2)" % boat_boarded.size()
	elif tun_open and role in tun_ready:
		objective.text = "Wait for your partner at the coastal tunnel exit (%d/2)" % tun_ready.size()
	elif boat_rep:
		objective.text = "Boat repaired! Both players board at the dock to escape"
	elif tun_open:
		objective.text = "Tunnel open! Crawl through the cell hole to escape together"
	elif boat_deliv and view.sector in ["dock", "coast"]:
		objective.text = "Align timber plank at the boat & test at the Dock Lever"
	elif hud.in_cell and not view.reunited:
		objective.text = "Leave your cell"
	elif tun_stage > 0:
		objective.text = "Finish digging the cell tunnel (%d/%d) with the Metal Spoon" % [tun_stage, tun_stages]
	elif view.reunited:
		objective.text = sector.guide
	elif view.sector == "corridor":
		objective.text = "Wait for your partner at the courtyard gate"
	elif "A" in view.doors:
		objective.text = "Meet in the lower corridor"
	elif view.has("partner"):
		objective.text = "Relay one symbol to unlock the corridor"
	else:
		objective.text = "Find your partner at the gallery bars"

	var hints := PackedStringArray()
	if hud.in_cell:
		hints.append("E   Open your cell door" if hud.near_door else "Go to the cell door")
	elif view.sector == "cell_block" and not view.reunited and not navigator:
		match hud.panel:
			"active": hints.append("Enter 1 △   2 ○   3 □")
			"error": hints.append("Wrong symbol · try again")
			"accepted": hints.append("Accepted · corridor gates open")
			_:
				if hud.near_panel:
					hints.append("E   Open the panel")
	var access: String = hud.get("access", "")
	var inspection: String = hud.get("inspection", "")
	if not inspection.is_empty():
		var point: Dictionary = block.points[inspection]
		hints.append(point.text if hud.reading else "E   Inspect " + point.label)
	elif not access.is_empty():
		var door: Dictionary = block.door_defs[access]
		if access in view.doors:
			hints.append("%s · Open both ways" % door.name)
		elif door.access == "restricted":
			hints.append("%s · Restricted" % door.name)
		else:
			hints.append("E   Open " + door.name)
	var prompt := str(hud.get("prompt", ""))
	if not prompt.is_empty() and not (hud.in_cell and hud.near_door):
		hints.append(prompt)
	var bag_parts := PackedStringArray()
	var inv_list: Array = hud.get("inventory", [])
	for entry_var in inv_list:
		var entry: Dictionary = entry_var
		bag_parts.append(str(entry.name) + (" (hidden)" if bool(entry.get("concealed", false)) else ""))
	var bulky := str(hud.get("bulky", ""))
	if not bulky.is_empty():
		bag_parts.append(bulky + " [HEAVY]")
	if not bag_parts.is_empty():
		hints.append("Carry: " + ", ".join(bag_parts))
	if navigator and not hud.clue.is_empty() and not view.reunited:
		hints.append("Tattoo  " + symbol_caption(hud.clue))
	if not hud.received.is_empty():
		hints.append("Received  " + symbol_caption(hud.received))
	if hud.signal_menu:
		hints.append("Send 1 △   2 ○   3 □   4 NOW")
	elif not hud.feedback.is_empty():
		hints.append(hud.feedback)
	if hints.is_empty():
		if view.sector == "courtyard":
			hints.append("The crate stacks block line of sight")
		elif view.reunited:
			hints.append("Ringed tiles mark places to regroup and signal")
		elif "A" in view.doors:
			hints.append("Both players must reach the lower corridor")
		else:
			hints.append("Use M to read your tattoo" if navigator else "Find the panel in your gallery")
	status.text = "    ·    ".join(hints)


func _build_inventory_hud() -> void:
	inv_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.09, 0.12, 0.90)
	style.border_color = Color(0.33, 0.47, 0.50, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	inv_panel.add_theme_stylebox_override("panel", style)
	inv_panel.position = Vector2(960.0, 90.0)
	inv_panel.custom_minimum_size = Vector2(296.0, 0.0)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	inv_panel.add_child(vbox)

	var title := Label.new()
	title.text = "INVENTORY"
	title.add_theme_font_size_override("font_size", 14)
	title.modulate = Color("86b3bd")
	vbox.add_child(title)

	inv_slots.clear()
	for i in 2:
		var slot := Label.new()
		slot.text = "Pocket %d:  Empty" % (i + 1)
		slot.add_theme_font_size_override("font_size", 15)
		slot.modulate = Color("8a9aa3")
		vbox.add_child(slot)
		inv_slots.append(slot)

	bulky_slot = Label.new()
	bulky_slot.text = "Heavy Load:  None"
	bulky_slot.add_theme_font_size_override("font_size", 15)
	bulky_slot.modulate = Color("8a9aa3")
	vbox.add_child(bulky_slot)

	status_slot = Label.new()
	status_slot.text = "Favors: 0  ·  Buffs: None"
	status_slot.add_theme_font_size_override("font_size", 13)
	status_slot.modulate = Color("86b3bd")
	vbox.add_child(status_slot)

	inv_panel.hide()
	$HUD.add_child(inv_panel)


func _update_inventory_hud(hud: Dictionary) -> void:
	if not inv_panel:
		return
	var inv_list: Array = hud.get("inventory", [])
	for i in inv_slots.size():
		if i < inv_list.size():
			var entry: Dictionary = inv_list[i]
			var tag := "[HIDDEN]" if bool(entry.get("concealed", false)) else "[%s]" % str(entry.get("category", "")).to_upper()
			inv_slots[i].text = "Pocket %d:  %s %s" % [i + 1, str(entry.name), tag]
			inv_slots[i].modulate = Color("8ef0c8") if bool(entry.get("concealed", false)) else Color("ffe082")
		else:
			inv_slots[i].text = "Pocket %d:  Empty" % (i + 1)
			inv_slots[i].modulate = Color("7b8c96")
	var bulky := str(hud.get("bulky", ""))
	if bulky.is_empty():
		bulky_slot.text = "Heavy Load:  None"
		bulky_slot.modulate = Color("7b8c96")
	else:
		var fast_tag := "[+STR]" if float(hud.get("strength", 0.0)) > 0.0 else "[SLOW]"
		bulky_slot.text = "Heavy Load:  %s %s" % [bulky, fast_tag]
		bulky_slot.modulate = Color("8ef0c8") if float(hud.get("strength", 0.0)) > 0.0 else Color("ff8c5a")
	var favors := int(hud.get("favors", 0))
	var buffs := PackedStringArray()
	if float(hud.get("strength", 0.0)) > 0.0:
		buffs.append("STR %ds" % int(ceil(float(hud.get("strength", 0.0)))))
	if float(hud.get("meal_alibi", 0.0)) > 0.0:
		buffs.append("ALIBI %ds" % int(ceil(float(hud.get("meal_alibi", 0.0)))))
	status_slot.text = "Favors: %d  ·  %s" % [favors, ", ".join(buffs) if not buffs.is_empty() else "No buffs"]
	status_slot.modulate = Color("ffe082") if favors > 0 or not buffs.is_empty() else Color("7b8c96")


func request_restart() -> void:
	controls.clear()
	controls.menu = "restart"


func _build_pause_overlay() -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.color = Color(0.035, 0.06, 0.09, 0.78)
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.add_child(center)

	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.11, 0.15, 0.96)
	style.border_color = Color("7bc9d4")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(26)
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size = Vector2(360.0, 0.0)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "GAME PAUSED"
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color("f2ebd9")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var resume_btn := Button.new()
	resume_btn.text = "Resume (Esc)"
	resume_btn.custom_minimum_size = Vector2(240.0, 38.0)
	resume_btn.pressed.connect(func(): controls.menu = "play")
	vbox.add_child(resume_btn)

	var restart_btn := Button.new()
	restart_btn.text = "Restart Match (R)"
	restart_btn.custom_minimum_size = Vector2(240.0, 38.0)
	restart_btn.pressed.connect(request_restart)
	vbox.add_child(restart_btn)

	var mute_btn := Button.new()
	mute_btn.text = "Toggle Sound (F2)"
	mute_btn.custom_minimum_size = Vector2(240.0, 38.0)
	mute_btn.pressed.connect(func(): sfx.muted = not sfx.muted)
	vbox.add_child(mute_btn)

	var leave_btn := Button.new()
	leave_btn.text = "Leave Room"
	leave_btn.custom_minimum_size = Vector2(240.0, 38.0)
	leave_btn.pressed.connect(leave_room)
	vbox.add_child(leave_btn)

	pause_overlay.hide()
	$HUD.add_child(pause_overlay)


func _build_victory_overlay() -> void:
	victory_overlay = ColorRect.new()
	victory_overlay.color = Color(0.035, 0.06, 0.09, 0.82)
	victory_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	victory_overlay.add_child(center)

	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.11, 0.15, 0.96)
	style.border_color = Color("5fe3ae")
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(28)
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size = Vector2(520.0, 0.0)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "ESCAPED TOGETHER!"
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = Color("6ef5b8")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	victory_route_label = Label.new()
	victory_route_label.text = "Route: Spoon & Tunnel"
	victory_route_label.add_theme_font_size_override("font_size", 20)
	victory_route_label.modulate = Color("f2ebd9")
	victory_route_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(victory_route_label)

	victory_stats_label = Label.new()
	victory_stats_label.text = ""
	victory_stats_label.add_theme_font_size_override("font_size", 17)
	victory_stats_label.modulate = Color("a6bcc4")
	victory_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(victory_stats_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	vbox.add_child(buttons)

	var replay_btn := Button.new()
	replay_btn.text = "Play Again (R)"
	replay_btn.custom_minimum_size = Vector2(180.0, 42.0)
	replay_btn.pressed.connect(request_restart)
	buttons.add_child(replay_btn)

	var lobby_btn := Button.new()
	lobby_btn.text = "Leave Room (Esc)"
	lobby_btn.custom_minimum_size = Vector2(180.0, 42.0)
	lobby_btn.pressed.connect(leave_room)
	buttons.add_child(lobby_btn)

	victory_overlay.hide()
	$HUD.add_child(victory_overlay)


func _show_victory(info: Dictionary) -> void:
	var route_name := str(info.get("route_name", "Spoon & Tunnel"))
	var elapsed := int(round(float(info.get("elapsed", 0.0))))
	@warning_ignore("integer_division")
	var mins := elapsed / 60
	var secs := elapsed % 60
	var caps := int(info.get("captures", 0))
	var stages := int(info.get("stages", 3))
	victory_route_label.text = "Route: %s" % route_name
	victory_stats_label.text = "Time  %02d:%02d   ·   Captures  %d   ·   Tunnel  %d/%d" % [mins, secs, caps, stages, stages]
	victory_overlay.show()


func symbol_caption(symbol: String) -> String:
	return "%s %s" % [ICONS[symbol], symbol] if ICONS.has(symbol) else symbol
