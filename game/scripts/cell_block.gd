extends Node2D

const Controls := preload("res://scripts/controls.gd")
const CellBlockMap := preload("res://scripts/world/cell_block_map.gd")
const Lobby := preload("res://scripts/online/lobby.gd")
const Online := preload("res://scripts/online/online.gd")
const PrisonSFX := preload("res://scripts/audio/prison_sfx.gd")
const Voice := preload("res://scripts/audio/voice.gd")
const PrisonHUD := preload("res://scripts/ui/prison_hud.gd")
const MinigameOverlay := preload("res://scripts/ui/minigame_overlay.gd")
const Steel := preload("res://scripts/ui/industrial_ui.gd")
const AtmosphereShader := preload("res://shaders/atmosphere_vignette.gdshader")
const GAME := "cell-block-1"
const ICONS := {"Triangle": "△", "Circle": "○", "Square": "□"}
const PHASE_NAMES := {
	"meal_call": "TO MESS HALL", "night_call": "TO CELLS", "afternoon": "AFTERNOON",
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
var voice := Voice.new()
var prison_hud := PrisonHUD.new()
var online: Online
var view := {}
var role := ""
var room_code := ""
var local_avatar: Node2D
var partner_avatar: Node2D
var prisoners := {}
var prisoner_targets := {}
var target_zoom := DEFAULT_ZOOM
var minigame_overlay: MinigameOverlay
var atmosphere_overlay: ColorRect
var atmosphere_mat: ShaderMaterial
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
	get_window().focus_exited.connect(_on_focus_lost)
	lobby.title_note = "ONLINE CO-OP"
	lobby.play_hint = "Hold V to talk. Nearby guards can hear you."
	lobby.idle_back_caption = "Esc   Quit"
	add_child(sfx)
	add_child(voice)
	voice.packet.connect(_send_voice)
	$HUD/Top.hide()
	$HUD/Bottom.hide()
	atmosphere_overlay = ColorRect.new()
	atmosphere_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atmosphere_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atmosphere_mat = ShaderMaterial.new()
	atmosphere_mat.shader = AtmosphereShader
	atmosphere_overlay.material = atmosphere_mat
	atmosphere_overlay.hide()
	$HUD.add_child(atmosphere_overlay)
	$HUD.add_child(prison_hud)
	minigame_overlay = MinigameOverlay.new()
	$HUD.add_child(minigame_overlay)
	_build_pause_overlay()
	_build_victory_overlay()
	$HUD.add_child(lobby)
	lobby.connect_requested.connect(connect_room)
	lobby.back.connect(back)
	if block.build():
		minigame_overlay.icons = block.assets.items
		for player_kind in ["Navigator", "Smuggler"]:
			prison_hud.portraits[player_kind] = block.assets.characters[player_kind]["front"][0]
		lobby.portraits = prison_hud.portraits
		prison_hud.configure_map(block.layout, block.raw_doors, block.flow.signs)
		lobby.show_form()
	else:
		lobby.show_form("The Cell Block map could not load.")
		lobby.form.hide()


func _on_focus_lost() -> void:
	controls.clear()
	voice.set_talking(false)


func _voice_allowed() -> bool:
	return online != null and not role.is_empty() and str(view.get("mode", "play")) == "play"


func _send_voice(data: PackedByteArray) -> void:
	if _voice_allowed():
		online.send_audio(data)


func _receive_voice(data: PackedByteArray) -> void:
	if _voice_allowed():
		voice.receive(data)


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
	online.audio.connect(_receive_voice)
	online.failed.connect(leave_room)
	online.connect_room(url, code)


func leave_room(message := "") -> void:
	if online:
		online.close()
	online = null
	controls.clear()
	voice.reset()
	block.local_talking = false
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
	prison_hud.hide()
	if atmosphere_overlay:
		atmosphere_overlay.hide()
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
	voice.reset()
	if online:
		online.close()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var cue := minigame_overlay.cue_event(event.pressed)
		if cue != "" and not role.is_empty():
			controls.taps[role].append(cue)
		if not event.pressed:
			controls.work_pointer(role, false)
		elif not role.is_empty() and minigame_overlay.visible:
			var slot := minigame_overlay.shop_slot()
			if slot >= 0:
				controls.taps[role].append(["Triangle", "Circle", "Square", "NOW"][slot])
			elif minigame_overlay.state.get("kind") == "job":
				controls.work_pointer(role, true)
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
	if key in [KEY_X, KEY_O] and event.pressed and event.ctrl_pressed and (event.meta_pressed or event.shift_pressed) and role == Controls.NAV:
		controls.taps[role].append("toggle_guards" if key == KEY_X else "toggle_doors")
		get_viewport().set_input_as_handled()
	elif key == KEY_ESCAPE and event.pressed:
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
	elif key == KEY_V and not role.is_empty():
		var can_talk := str(view.get("mode", "play")) == "play"
		voice.set_talking(event.pressed and can_talk)
		get_viewport().set_input_as_handled()
	elif key == KEY_F1 and event.pressed and not role.is_empty():
		prison_hud.toggle_controls_help()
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
		prison_hud.show()
		if atmosphere_overlay:
			atmosphere_overlay.show()
		lobby.hide()
	var prev_view := view
	var prev_mode := str(prev_view.get("mode", "play"))
	view = next
	if not prev_view.is_empty() and next.type != "ready":
		sfx.compare_views(prev_view, next)
	var cur_mode := str(next.get("mode", "play"))
	if cur_mode != "play" and voice.talking:
		voice.set_talking(false)
	if prev_mode == "won" and cur_mode == "play" and local_avatar:
		local_avatar.position = block.world_position(next.position)
		camera.position = local_avatar.position
		camera.reset_smoothing()
		sfx.reset_steps()
	if minigame_overlay:
		minigame_overlay.actor = role
		minigame_overlay.apply_state(next.get("minigame", {}) if cur_mode == "play" else {})
		if minigame_overlay.state.get("kind") != "job":
			controls.work_pointer(role, false)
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
	if partner_avatar:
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
	block.local_talking = voice.talking
	prison_hud.update_voice_live(voice.talking, voice.level, voice.status, voice.receiving)
	sfx.update_footsteps(local_avatar.position / CellBlockMap.TILE, delta, crouched, heavy)
	var tunnel: Dictionary = view.get("tunnel", {})
	sfx.update_digging(delta, bool(tunnel.get("digging", false)) and str(view.get("mode", "play")) != "won", str(tunnel.get("mode", "fast")))
	camera.position = local_avatar.position
	var z_val := lerpf(camera.zoom.x, target_zoom, clampf(delta * 10.0, 0.0, 1.0))
	camera.zoom = Vector2(z_val, z_val)
	if partner_avatar and partner_avatar.visible and view.has("partner"):
		var pinfo: Dictionary = view.get("partner_info", {})
		block.animate_character(
			partner_avatar,
			block.world_position(view.partner),
			delta,
			not str(pinfo.get("bulky", "")).is_empty(),
			bool(pinfo.get("crouching", false))
		)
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
	bindings.text = "WASD Mover · E Usar · G Largar/Passar/Sair · T Cobrir · Q Agachar · C Sinais · F3 Ajuda · Esc Pausa"
	if navigator:
		bindings.text += " · M Tattoo · F Patrol Read"
	var contact_parts := PackedStringArray()
	var partner_in_sight := bool(view.get("partner_in_sight", view.has("partner")))
	if partner_in_sight:
		contact_parts.append("Partner in sight · Signals clear")
	elif not view.reunited:
		contact_parts.append("Partner out of sight · Move to bars")
	else:
		contact_parts.append("Partner out of sight")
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
	var power: Dictionary = view.get("power", {})
	if bool(power.get("blackout", false)):
		contact_parts.append("BLACKOUT %ds" % int(ceil(float(power.get("remaining", 0.0)))))
	if int(view.get("captures", 0)) > 0:
		contact_parts.append("Captures: %d" % int(view.get("captures", 0)))
	contact.text = "  ·  ".join(contact_parts)
	var tunnel: Dictionary = view.get("tunnel", {})
	var tun_open := bool(tunnel.get("open", false))
	var tun_stage := int(tunnel.get("stage", 0))
	var tun_stages := int(tunnel.get("stages", 3))
	var tun_ready: Array = tunnel.get("ready", [])
	var boat: Dictionary = view.get("boat", {})
	var boat_rep := bool(boat.get("repaired", false))
	var boat_deliv := bool(boat.get("timber_delivered", false))
	var boat_boarded: Array = boat.get("boarded", [])
	var server_objective := str(hud.get("objective", ""))
	var cur_mode := str(view.get("mode", "play"))
	if cur_mode == "won":
		objective.text = "Escaped together! Press R to play again"
	elif cur_mode == "paused":
		objective.text = "Game paused · press Esc to resume"
	elif not server_objective.is_empty():
		objective.text = server_objective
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
		objective.text = "Finish digging the cell tunnel (%d/%d) with a digging tool" % [tun_stage, tun_stages]
	elif view.reunited:
		objective.text = sector.guide
	elif view.sector == "corridor":
		objective.text = "Wait for your partner at the courtyard gate"
	elif "A" in view.doors:
		objective.text = "Meet in the lower corridor"
	elif partner_in_sight:
		objective.text = "Relay the 3 symbols to unlock the corridor"
	else:
		objective.text = "Find your partner at the gallery bars"

	var hints := PackedStringArray()
	var prompt := str(hud.get("prompt", ""))
	if not prompt.is_empty():
		hints.append(prompt)
	if not navigator and view.sector == "cell_block" and not view.reunited:
		var panel_state := str(hud.get("panel", "idle"))
		var panel_repaired := bool(hud.get("panel_repaired", true))
		var panel_len := maxi(1, int(hud.get("panel_length", 3)))
		var panel_prog := int(hud.get("panel_progress", 0))
		if not panel_repaired and bool(hud.get("near_panel", false)) and prompt.is_empty():
			hints.append("Panel wiring severed · needs Copper Wire from West Gallery")
		elif panel_state == "active":
			hints.append("Panel  %s  (%d/%d)  ·  Enter 1 △   2 ○   3 □" % [format_panel_slots(hud), panel_prog, panel_len])
		elif panel_state == "error":
			hints.append("Panel  %s  (%d/%d)  ·  Wrong symbol · sequence reset" % [format_panel_slots(hud), panel_prog, panel_len])
		elif panel_state == "accepted":
			hints.append("Accepted · corridor gates open")
	var access: String = hud.get("access", "")
	var inspection: String = hud.get("inspection", "")
	if not inspection.is_empty():
		var point: Dictionary = block.points[inspection]
		hints.append(point.text if hud.reading else "E   Inspect " + point.label)
	elif not access.is_empty():
		var door: Dictionary = block.door_defs[access]
		if access in view.doors:
			hints.append("%s · Open both ways" % door.name)
		elif view.get("reunited", false) and phase in ["meal_time", "lockdown"]:
			hints.append(door.name + " / Locked by schedule")
		elif door.access == "restricted":
			if prompt.is_empty() or not prompt.contains(str(door.name)):
				hints.append("%s · Restricted" % door.name)
		else:
			hints.append("E   Open " + door.name)
	var action_hints := hints.duplicate()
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
	if navigator and not view.reunited:
		var tattoo_txt := format_clue_sequence(hud)
		if not tattoo_txt.is_empty():
			var clue_txt := "Tattoo  " + tattoo_txt
			hints.append(clue_txt)
			action_hints.append(clue_txt)
	if not hud.received.is_empty():
		var rec_txt := "Received  " + symbol_caption(hud.received)
		hints.append(rec_txt)
		action_hints.append(rec_txt)
	if hud.signal_menu:
		var sig_txt := "Tubagem · 1 Agora   2 Espera   3 Guarda" if hud.get("pipe_connected", false) else "Enviar 1 △   2 ○   3 □   4 Agora"
		hints.append(sig_txt)
		action_hints.append(sig_txt)
	elif not hud.feedback.is_empty():
		hints.append(hud.feedback)
		action_hints.append(hud.feedback)
	if hints.is_empty():
		var fallback := ""
		if view.sector == "courtyard":
			fallback = "The crate stacks block line of sight"
		elif view.reunited:
			fallback = "Ringed tiles mark places to regroup and signal"
		elif "A" in view.doors:
			fallback = "Both players must reach the lower corridor"
		elif hud.in_cell:
			fallback = "Go to the cell door"
		else:
			fallback = "Use M to read your tattoo" if navigator else "Find the panel in your gallery"
		hints.append(fallback)
		action_hints.append(fallback)
	status.text = "    ·    ".join(hints)
	var hud_action := "" if not view.get("minigame", {}).is_empty() else "   ·   ".join(action_hints)
	prison_hud.apply_state(view, role, room_code, sector.name, objective.text, hud_action, block.assets.items)
	if atmosphere_mat:
		var vitals: Dictionary = hud.get("vitals", {})
		var pheat := float(vitals.get("personal_heat", 0))
		var is_frisk := bool(hud.get("frisked", false))
		var is_blackout := bool(power.get("blackout", false))
		var danger := 1.0 if is_frisk else clampf((pheat - 45.0) / 55.0, 0.0, 1.0)
		atmosphere_mat.set_shader_parameter("danger_pulse", danger)
		atmosphere_mat.set_shader_parameter("blackout_amount", 1.0 if is_blackout else 0.0)
		var vig := 0.56 if is_blackout else (0.46 if phase == "lockdown" else (0.34 if phase == "meal_time" else 0.28))
		atmosphere_mat.set_shader_parameter("vignette_strength", vig)
		var mood := Color(0.18, 0.10, 0.04, 0.08) if phase == "meal_time" else (Color(0.05, 0.09, 0.18, 0.14) if phase == "lockdown" else Color(0.04, 0.08, 0.12, 0.05))
		atmosphere_mat.set_shader_parameter("mood_tint", mood)


func request_restart() -> void:
	controls.clear()
	controls.menu = "restart"


func _menu_header(parent: Control, heading: String, summary: String) -> void:
	var band := HBoxContainer.new()
	band.alignment = BoxContainer.ALIGNMENT_CENTER
	band.add_theme_constant_override("separation", 20)
	parent.add_child(band)
	for text in ["///", heading, "///"]:
		var stamp := Label.new()
		stamp.text = text
		stamp.modulate = Steel.AMBER if text == "///" else Steel.PALE
		stamp.add_theme_font_size_override("font_size", 15)
		band.add_child(stamp)
	var detail := Label.new()
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.modulate = Steel.DIM
	detail.text = summary
	detail.add_theme_font_size_override("font_size", 13)
	parent.add_child(detail)
	parent.add_child(HSeparator.new())


func _build_pause_overlay() -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.color = Color("18100bd0")
	pause_overlay.theme = Steel.button_theme()
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.add_child(center)

	var card := PanelContainer.new()
	var style := Steel.panel(Steel.INTERIOR, Steel.EDGE, 26)
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size = Vector2(440.0, 0.0)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title := Label.new()
	_menu_header(vbox, "BLOCK A   /   CONTROL", "WASD   Move      E   Interact      G   Pass      C   Signal")
	title.text = "GAME PAUSED"
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color("f2ebd9")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var resume_btn := Button.new()
	resume_btn.text = "Resume (Esc)"
	resume_btn.add_theme_stylebox_override("normal", Steel.panel(Steel.AMBER, Steel.EDGE, 7))
	resume_btn.add_theme_color_override("font_color", Steel.INK)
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
	victory_overlay.color = Color("18100bdf")
	victory_overlay.theme = Steel.button_theme()
	victory_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	victory_overlay.add_child(center)

	var card := PanelContainer.new()
	var style := Steel.panel(Steel.INTERIOR, Steel.AMBER, 28)
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size = Vector2(520.0, 0.0)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)

	var title := Label.new()
	_menu_header(vbox, "RELEASE RECORD", "NAVIGATOR     +     SMUGGLER")
	title.text = "ESCAPED TOGETHER!"
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = Steel.AMBER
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
	victory_stats_label.modulate = Steel.DIM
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


func format_clue_sequence(hud: Dictionary) -> String:
	var seq: Array = hud.get("clue_sequence", [])
	if not seq.is_empty():
		var parts := PackedStringArray()
		for sym_var in seq:
			parts.append(symbol_caption(str(sym_var)))
		return " → ".join(parts)
	var clue_str := str(hud.get("clue", ""))
	if clue_str.is_empty():
		return ""
	if clue_str.contains("→"):
		var parts := PackedStringArray()
		for piece in clue_str.split("→"):
			parts.append(symbol_caption(piece.strip_edges()))
		return " → ".join(parts)
	return symbol_caption(clue_str)


func format_panel_slots(hud: Dictionary) -> String:
	var length := maxi(1, int(hud.get("panel_length", 3)))
	var entered: Array = hud.get("panel_entered", [])
	var slots := PackedStringArray()
	for i in length:
		if i < entered.size():
			var sym := str(entered[i])
			slots.append(str(ICONS.get(sym, sym)))
		else:
			slots.append("_")
	return " ".join(slots)
