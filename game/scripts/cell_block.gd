extends Node2D

const Controls := preload("res://scripts/controls.gd")
const CellBlockMap := preload("res://scripts/world/cell_block_map.gd")
const Lobby := preload("res://scripts/online/lobby.gd")
const Online := preload("res://scripts/online/online.gd")
const PrisonSFX := preload("res://scripts/audio/prison_sfx.gd")
const Voice := preload("res://scripts/audio/voice.gd")
const PrisonHUD := preload("res://scripts/ui/prison_hud.gd")
const MinigameOverlay := preload("res://scripts/ui/minigame_overlay.gd")
const MatchOverlays := preload("res://scripts/ui/match_overlays.gd")
const HudFormatter := preload("res://scripts/ui/hud_formatter.gd")
const AtmosphereShader := preload("res://shaders/atmosphere_vignette.gdshader")
const GAME := "cell-block-1"
const DEFAULT_ZOOM := 0.82
const MIN_ZOOM := 0.56
const MAX_ZOOM := 1.35

var controls := Controls.new()
var lobby := Lobby.new()
var sfx := PrisonSFX.new()
var voice := Voice.new()
var prison_hud := PrisonHUD.new()
var overlays := MatchOverlays.new()
var online: Online
var view := {}
var role := ""
var room_code := ""
var local_avatar: Node2D
var partner_avatar: Node2D
var target_zoom := DEFAULT_ZOOM
var minigame_overlay: MinigameOverlay
var atmosphere_overlay: ColorRect
var atmosphere_mat: ShaderMaterial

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
	overlays.build(
		$HUD,
		func(): controls.menu = "play",
		request_restart,
		func(): sfx.muted = not sfx.muted,
		leave_room
	)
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
	online.waiting.connect(
		func(value: String):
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
	overlays.hide_all()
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


func _handle_mouse_input(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_LEFT:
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
	if event.pressed and not role.is_empty():
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_zoom = clampf(target_zoom + 0.08, MIN_ZOOM, MAX_ZOOM)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_zoom = clampf(target_zoom - 0.08, MIN_ZOOM, MAX_ZOOM)


func _handle_escape() -> void:
	if role.is_empty():
		back()
		return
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


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_mouse_input(event)
		return
	if not event is InputEventKey or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if (
		key in [KEY_X, KEY_O]
		and event.pressed
		and event.ctrl_pressed
		and (event.meta_pressed or event.shift_pressed)
		and role == Controls.NAV
	):
		controls.taps[role].append("toggle_guards" if key == KEY_X else "toggle_doors")
		get_viewport().set_input_as_handled()
	elif key == KEY_ESCAPE and event.pressed:
		_handle_escape()
		get_viewport().set_input_as_handled()
	elif key == KEY_V and not role.is_empty():
		voice.set_talking(event.pressed and str(view.get("mode", "play")) == "play")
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


func _init_avatars_for_ready(next: Dictionary) -> bool:
	if int(next.get("map_version", -1)) != block.map_version:
		leave_room("The server uses a different Cell Block map. Update the client or server.")
		return false
	role = next.role
	if local_avatar:
		local_avatar.queue_free()
		partner_avatar.queue_free()
	var other_role := Controls.SMUG if role == Controls.NAV else Controls.NAV
	local_avatar = block.characters.make_character(role)
	local_avatar.position = block.world_position(next.position)
	local_avatar.show()
	partner_avatar = block.characters.make_character(other_role)
	target_zoom = DEFAULT_ZOOM
	camera.zoom = Vector2(target_zoom, target_zoom)
	camera.position = local_avatar.position
	camera.reset_smoothing()
	prison_hud.show()
	if atmosphere_overlay:
		atmosphere_overlay.show()
	lobby.hide()
	return true


func apply_view(next: Dictionary) -> void:
	if next.type == "ready" and not _init_avatars_for_ready(next):
		return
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
	overlays.apply_mode(cur_mode, next.get("victory", {}))
	var panel: String = next.hud.get("panel", "accepted" if "A" in next.doors else "idle")
	block.gates_renderer.update_props(next.doors, panel)
	block.update_dynamic(next)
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
	block.characters.animate_character(
		local_avatar, block.world_position(view.position), delta, heavy, crouched
	)
	block.local_talking = voice.talking
	prison_hud.update_voice_live(voice.talking, voice.level, voice.status, voice.receiving)
	sfx.update_footsteps(local_avatar.position / CellBlockMap.TILE, delta, crouched, heavy)
	var tunnel: Dictionary = view.get("tunnel", {})
	sfx.update_digging(
		delta,
		bool(tunnel.get("digging", false)) and str(view.get("mode", "play")) != "won",
		str(tunnel.get("mode", "fast"))
	)
	camera.position = local_avatar.position
	var z_val := lerpf(camera.zoom.x, target_zoom, clampf(delta * 10.0, 0.0, 1.0))
	camera.zoom = Vector2(z_val, z_val)
	if partner_avatar and partner_avatar.visible and view.has("partner"):
		var pinfo: Dictionary = view.get("partner_info", {})
		block.characters.animate_character(
			partner_avatar,
			block.world_position(view.partner),
			delta,
			not str(pinfo.get("bulky", "")).is_empty(),
			bool(pinfo.get("crouching", false))
		)


func update_hud() -> void:
	var hud: Dictionary = view.hud
	var navigator := role == Controls.NAV
	var sector: Dictionary = block.sectors[view.sector]
	var routine: Dictionary = view.get("routine", {})
	var phase := str(routine.get("phase", "free_time"))
	var remaining := int(ceil(float(routine.get("remaining", 0.0))))
	var access_state := str(routine.get("access", "allowed"))
	heading.text = "%s  /  ROOM %s" % [sector.name.to_upper(), room_code]
	player_role.text = (
		"%s  ·  %s %ds [%s]"
		% [
			role.to_upper(),
			HudFormatter.PHASE_NAMES.get(phase, phase.to_upper()),
			remaining,
			HudFormatter.ACCESS_NAMES.get(access_state, access_state.to_upper()),
		]
	)
	player_role.modulate = Color("95dcc9") if navigator else Color("fac590")
	bindings.text = "WASD Mover · E Usar · G Largar/Passar/Sair · T Cobrir · Q Agachar · C Sinais · F3 Ajuda · Esc Pausa"
	if navigator:
		bindings.text += " · M Tattoo · F Patrol Read"
	contact.text = HudFormatter.build_contact_line(view, hud)
	objective.text = HudFormatter.build_objective(view, hud, role, sector)
	var formatted := HudFormatter.build_hints(view, hud, navigator, block, phase)
	status.text = formatted[0]
	prison_hud.apply_state(
		view, role, room_code, sector.name, objective.text, formatted[1], block.assets.items
	)
	HudFormatter.apply_atmosphere(atmosphere_mat, hud, view.get("power", {}), phase)


func request_restart() -> void:
	controls.clear()
	controls.menu = "restart"


func symbol_caption(symbol: String) -> String:
	return HudFormatter.symbol_caption(symbol)


func format_clue_sequence(hud: Dictionary) -> String:
	return HudFormatter.format_clue_sequence(hud)


func format_panel_slots(hud: Dictionary) -> String:
	return HudFormatter.format_panel_slots(hud)
