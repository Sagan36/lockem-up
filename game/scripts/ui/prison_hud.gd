extends Control

# Modern, modular tactical HUD for Lock'em Up (Prison Architect 2D).
# Replaces the legacy full-width top/bottom strips with sleek translucent floating cards:
# - Top-Left: Role, Sector, Room, Objective & Dual Escape Route Tracker (Tunnel + Boat)
# - Top-Center: Routine Clock Bar, Access Pill, 5-Segment Heat Gauge & Emergency Banner
# - Top-Right: Partner Status Card (Sector, Voice Link, Graphical Mini-Inventory) & Live Event Feed
# - Bottom-Left: Proximity Voice [V] Equalizer + Guard Hearing Risk + Buffs/Favors Pills
# - Bottom-Center: Floating Context Action/Signal Banner + Graphical 3-Slot Inventory Hotbar
# - Bottom-Right: Compact Keybind Legend

const INK := Color("0e141a")
const CARD_BG := Color(0.055, 0.088, 0.120, 0.90)
const CARD_BORDER := Color(0.26, 0.39, 0.46, 0.92)
const PHASE_DURATIONS := {"free_time": 45.0, "meal_time": 35.0, "lockdown": 25.0}
const PHASE_LABELS := {"free_time": "FREE TIME", "meal_time": "MEAL TIME", "lockdown": "LOCKDOWN"}
const HEAT_COLORS := [
	Color("6ef5b8"), Color("ffe082"), Color("ffae52"), Color("ff6b52"), Color("ff3b3b"),
]
const CELLMATES := ["left_inner", "left_outer", "right_inner", "right_outer"]

var item_textures := {}
var state := {}
var role := ""
var room_code := ""
var sector_name := ""
var objective_text := ""
var prompt_text := ""
var voice_level := 0.0
var voice_status := "Hold V to talk"
var voice_talking := false
var voice_receiving := false
var anim_t := 0.0

# Top-Left widgets
var role_pill: PanelContainer
var role_label: Label
var sector_label: Label
var room_label: Label
var objective_label: Label
var routes_canvas: Control

# Top-Center widgets
var phase_label: Label
var access_pill: PanelContainer
var access_label: Label
var phase_bar_canvas: Control
var heat_canvas: Control
var alert_banner: PanelContainer
var alert_banner_label: Label

# Top-Right widgets
var partner_title: Label
var partner_sector_label: Label
var partner_voice_label: Label
var partner_sight_label: Label
var partner_inv_canvas: Control
var event_box: VBoxContainer
var event_labels: Array[Label] = []

# Bottom-Left widgets
var buffs_label: Label
var voice_canvas: Control
var voice_risk_label: Label

# Bottom-Center widgets
var reunion_card: PanelContainer
var reunion_label: Label
var reunion_bar_canvas: Control
var dialogue_card: PanelContainer
var dialogue_speaker_label: Label
var dialogue_badge_label: Label
var dialogue_text_label: Label
var dialogue_hint_label: Label
var action_pill: PanelContainer
var action_label: Label
var hotbar_canvas: Control

# Bottom-Right widgets
var keybinds_label: Label


class _PaintBox extends Control:
	var paint_cb: Callable

	func _draw() -> void:
		if paint_cb.is_valid():
			paint_cb.call(self)


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_left()
	_build_top_center()
	_build_top_right()
	_build_bottom_left()
	_build_bottom_center()
	_build_bottom_right()
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	anim_t += delta
	if voice_canvas:
		voice_canvas.queue_redraw()
	if phase_bar_canvas:
		phase_bar_canvas.queue_redraw()
	if reunion_card and reunion_card.visible and reunion_bar_canvas:
		reunion_bar_canvas.queue_redraw()


func _make_card(border_col := CARD_BORDER, pad := 10, radius := 8) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = CARD_BG
	style.border_color = border_col
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(pad)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = 6
	card.add_theme_stylebox_override("panel", style)
	return card


func _make_pill(bg: Color, border: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(4)
	s.content_margin_left = 8
	s.content_margin_right = 8
	p.add_theme_stylebox_override("panel", s)
	return p


func _build_top_left() -> void:
	var card := _make_card(Color("3b6373"), 11, 8)
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.offset_left = 14
	card.offset_top = 12
	card.custom_minimum_size = Vector2(365.0, 0.0)
	add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	role_pill = _make_pill(Color("194740"), Color("64f1d2"))
	role_label = Label.new()
	role_label.text = "NAVIGATOR"
	role_label.add_theme_font_size_override("font_size", 11)
	role_label.modulate = Color("8ef5de")
	role_pill.add_child(role_label)
	header.add_child(role_pill)

	sector_label = Label.new()
	sector_label.text = "CELL BLOCK"
	sector_label.add_theme_font_size_override("font_size", 16)
	sector_label.modulate = Color("f5efe0")
	sector_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sector_label)

	room_label = Label.new()
	room_label.text = "ROOM ------"
	room_label.add_theme_font_size_override("font_size", 11)
	room_label.modulate = Color("86a3b0")
	header.add_child(room_label)

	objective_label = Label.new()
	objective_label.text = "Leave your cell"
	objective_label.add_theme_font_size_override("font_size", 14)
	objective_label.modulate = Color("ffe6a8")
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(objective_label)

	routes_canvas = _PaintBox.new()
	routes_canvas.paint_cb = _draw_routes_tracker
	routes_canvas.custom_minimum_size = Vector2(340.0, 24.0)
	vbox.add_child(routes_canvas)


func _build_top_center() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	holder.offset_top = 12
	holder.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(holder)

	var center_row := CenterContainer.new()
	center_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(center_row)

	var card := _make_card(Color("3b5c6e"), 9, 8)
	card.custom_minimum_size = Vector2(370.0, 0.0)
	center_row.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	card.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	phase_label = Label.new()
	phase_label.text = "FREE TIME · 45s"
	phase_label.add_theme_font_size_override("font_size", 14)
	phase_label.modulate = Color("f5efe0")
	phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(phase_label)

	access_pill = _make_pill(Color("163d30"), Color("5fe3ae"))
	access_label = Label.new()
	access_label.text = "ALLOWED"
	access_label.add_theme_font_size_override("font_size", 11)
	access_label.modulate = Color("7ef5c4")
	access_pill.add_child(access_label)
	top_row.add_child(access_pill)

	phase_bar_canvas = _PaintBox.new()
	phase_bar_canvas.paint_cb = _draw_phase_bar
	phase_bar_canvas.custom_minimum_size = Vector2(348.0, 8.0)
	vbox.add_child(phase_bar_canvas)

	heat_canvas = _PaintBox.new()
	heat_canvas.paint_cb = _draw_heat_gauge
	heat_canvas.custom_minimum_size = Vector2(348.0, 20.0)
	vbox.add_child(heat_canvas)

	# Dynamic Emergency Banner (Blackout / Canteen Brawl / Frisking)
	var banner_center := CenterContainer.new()
	banner_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(banner_center)

	alert_banner = _make_card(Color("5ef0ff"), 6, 6)
	alert_banner_label = Label.new()
	alert_banner_label.add_theme_font_size_override("font_size", 13)
	alert_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert_banner.add_child(alert_banner_label)
	alert_banner.hide()
	banner_center.add_child(alert_banner)


func _build_top_right() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	holder.offset_left = -336
	holder.offset_right = -14
	holder.offset_top = 12
	holder.add_theme_constant_override("separation", 8)
	add_child(holder)

	# Partner Status & Mini-Inventory Card
	var pcard := _make_card(Color("4c5c6b"), 10, 8)
	holder.add_child(pcard)

	var pvbox := VBoxContainer.new()
	pvbox.add_theme_constant_override("separation", 5)
	pcard.add_child(pvbox)

	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 6)
	pvbox.add_child(prow)

	partner_title = Label.new()
	partner_title.text = "PARTNER · SMUGGLER"
	partner_title.add_theme_font_size_override("font_size", 12)
	partner_title.modulate = Color("ffc27a")
	partner_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(partner_title)

	partner_sector_label = Label.new()
	partner_sector_label.text = "CELL BLOCK"
	partner_sector_label.add_theme_font_size_override("font_size", 11)
	partner_sector_label.modulate = Color("b2c6d1")
	prow.add_child(partner_sector_label)

	partner_voice_label = Label.new()
	partner_voice_label.text = "VOICE: IN RANGE"
	partner_voice_label.add_theme_font_size_override("font_size", 11)
	partner_voice_label.modulate = Color("7ef0d6")
	pvbox.add_child(partner_voice_label)

	partner_sight_label = Label.new()
	partner_sight_label.text = "OUT OF SIGHT · MOVE TO BARS"
	partner_sight_label.add_theme_font_size_override("font_size", 10)
	partner_sight_label.modulate = Color("ffbe6b")
	pvbox.add_child(partner_sight_label)

	partner_inv_canvas = _PaintBox.new()
	partner_inv_canvas.paint_cb = _draw_partner_inventory
	partner_inv_canvas.custom_minimum_size = Vector2(298.0, 44.0)
	pvbox.add_child(partner_inv_canvas)

	# Live Prison Event Feed
	var ecard := _make_card(Color("2e4452"), 8, 8)
	holder.add_child(ecard)

	event_box = VBoxContainer.new()
	event_box.add_theme_constant_override("separation", 3)
	ecard.add_child(event_box)

	var etitle := Label.new()
	etitle.text = "LIVE PRISON FEED"
	etitle.add_theme_font_size_override("font_size", 10)
	etitle.modulate = Color("7ba0b0")
	event_box.add_child(etitle)

	event_labels.clear()
	for _i in 4:
		var el := Label.new()
		el.add_theme_font_size_override("font_size", 11)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.hide()
		event_box.add_child(el)
		event_labels.append(el)


func _build_bottom_left() -> void:
	var card := _make_card(Color("355e66"), 10, 8)
	card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_left = 14
	card.offset_top = -128
	card.offset_bottom = -12
	card.custom_minimum_size = Vector2(304.0, 0.0)
	add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	card.add_child(vbox)

	buffs_label = Label.new()
	buffs_label.text = "FAVORS: 0  ·  No active buffs"
	buffs_label.add_theme_font_size_override("font_size", 11)
	buffs_label.modulate = Color("ffe082")
	buffs_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	buffs_label.custom_minimum_size = Vector2(284.0, 0.0)
	vbox.add_child(buffs_label)

	voice_canvas = _PaintBox.new()
	voice_canvas.paint_cb = _draw_voice_widget
	voice_canvas.custom_minimum_size = Vector2(278.0, 44.0)
	vbox.add_child(voice_canvas)

	voice_risk_label = Label.new()
	voice_risk_label.text = "Safe to whisper · no guard in earshot"
	voice_risk_label.add_theme_font_size_override("font_size", 11)
	voice_risk_label.modulate = Color("7ef0d6")
	vbox.add_child(voice_risk_label)


func _build_bottom_center() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.alignment = BoxContainer.ALIGNMENT_END
	holder.offset_top = -152
	holder.offset_bottom = -12
	holder.add_theme_constant_override("separation", 7)
	add_child(holder)

	# Synchronized Courtyard Gate Progress Card
	var reunion_center := CenterContainer.new()
	reunion_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(reunion_center)

	reunion_card = _make_card(Color("64f1d2"), 8, 8)
	reunion_card.custom_minimum_size = Vector2(360.0, 0.0)
	var rvbox := VBoxContainer.new()
	rvbox.add_theme_constant_override("separation", 5)
	reunion_card.add_child(rvbox)

	reunion_label = Label.new()
	reunion_label.text = "Hold E together with partner"
	reunion_label.add_theme_font_size_override("font_size", 13)
	reunion_label.modulate = Color("8ef5de")
	reunion_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rvbox.add_child(reunion_label)

	reunion_bar_canvas = _PaintBox.new()
	reunion_bar_canvas.paint_cb = _draw_reunion_bar
	reunion_bar_canvas.custom_minimum_size = Vector2(340.0, 10.0)
	rvbox.add_child(reunion_bar_canvas)

	reunion_card.hide()
	reunion_center.add_child(reunion_card)

	# NPC Dialogue Card (sleek, compact, autowrapped directly above action_pill)
	var dialogue_center := CenterContainer.new()
	dialogue_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(dialogue_center)

	dialogue_card = _make_card(Color("5fa89a"), 11, 8)
	dialogue_card.custom_minimum_size = Vector2(560.0, 0.0)
	var dvbox := VBoxContainer.new()
	dvbox.add_theme_constant_override("separation", 5)
	dialogue_card.add_child(dvbox)

	var dheader := HBoxContainer.new()
	dheader.add_theme_constant_override("separation", 8)
	dvbox.add_child(dheader)

	dialogue_speaker_label = Label.new()
	dialogue_speaker_label.text = "INMATE 102"
	dialogue_speaker_label.add_theme_font_size_override("font_size", 13)
	dialogue_speaker_label.modulate = Color("f5efe0")
	dheader.add_child(dialogue_speaker_label)

	var badge_pill := _make_pill(Color("1c3540"), Color("64b8a6"))
	dialogue_badge_label = Label.new()
	dialogue_badge_label.text = "CELLMATE"
	dialogue_badge_label.add_theme_font_size_override("font_size", 10)
	dialogue_badge_label.modulate = Color("8ef5de")
	badge_pill.add_child(dialogue_badge_label)
	dheader.add_child(badge_pill)

	var dspacer := Control.new()
	dspacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dheader.add_child(dspacer)

	var dclose := Label.new()
	dclose.text = "[G] Close"
	dclose.add_theme_font_size_override("font_size", 10)
	dclose.modulate = Color("8aa6b5")
	dheader.add_child(dclose)

	dialogue_text_label = Label.new()
	dialogue_text_label.add_theme_font_size_override("font_size", 13)
	dialogue_text_label.modulate = Color("f2ebd9")
	dialogue_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text_label.custom_minimum_size = Vector2(534.0, 0.0)
	dvbox.add_child(dialogue_text_label)

	dialogue_hint_label = Label.new()
	dialogue_hint_label.add_theme_font_size_override("font_size", 11)
	dialogue_hint_label.modulate = Color("ffe082")
	dialogue_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_hint_label.custom_minimum_size = Vector2(534.0, 0.0)
	dialogue_hint_label.hide()
	dvbox.add_child(dialogue_hint_label)

	dialogue_card.hide()
	dialogue_center.add_child(dialogue_card)

	var prompt_center := CenterContainer.new()
	prompt_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(prompt_center)

	action_pill = _make_card(Color("ffe082"), 7, 6)
	action_label = Label.new()
	action_label.add_theme_font_size_override("font_size", 14)
	action_label.modulate = Color("fff5d6")
	action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action_pill.add_child(action_label)
	prompt_center.add_child(action_pill)

	var bar_center := CenterContainer.new()
	bar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bar_center)

	var bar_card := _make_card(Color("3c5e6e"), 8, 10)
	bar_center.add_child(bar_card)

	hotbar_canvas = _PaintBox.new()
	hotbar_canvas.paint_cb = _draw_inventory_hotbar
	hotbar_canvas.custom_minimum_size = Vector2(468.0, 74.0)
	bar_card.add_child(hotbar_canvas)


func _build_bottom_right() -> void:
	var card := _make_card(Color("2b3e4a"), 9, 8)
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_left = -274
	card.offset_right = -14
	card.offset_top = -112
	card.offset_bottom = -12
	add_child(card)

	var kvbox := VBoxContainer.new()
	kvbox.add_theme_constant_override("separation", 3)
	card.add_child(kvbox)

	var ktitle := Label.new()
	ktitle.text = "CONTROLS"
	ktitle.add_theme_font_size_override("font_size", 10)
	ktitle.modulate = Color("7ba0b0")
	kvbox.add_child(ktitle)

	keybinds_label = Label.new()
	keybinds_label.add_theme_font_size_override("font_size", 11)
	keybinds_label.modulate = Color("9ab2bd")
	keybinds_label.text = "[WASD] Move  [E] Use/Talk/Dig  [G] Drop/Close\n[V] Talk (Prox)   [Q] Crouch   [T] Rug Cover\n[C] Signals   [Wheel] Zoom   [Esc] Pause"
	kvbox.add_child(keybinds_label)


func apply_state(
		next_state: Dictionary,
		player_role: String,
		code: String,
		sec_name: String,
		obj_text: String,
		act_text: String,
		icons: Dictionary
) -> void:
	state = next_state
	role = player_role
	room_code = code
	sector_name = sec_name
	objective_text = obj_text
	prompt_text = act_text
	item_textures = icons

	var is_nav := role == "Navigator"
	role_label.text = role.to_upper()
	role_label.modulate = Color("8ef5de") if is_nav else Color("ffc88a")
	var rp_style := role_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if rp_style:
		rp_style.bg_color = Color("16423a") if is_nav else Color("4a2a14")
		rp_style.border_color = Color("64f1d2") if is_nav else Color("ffb662")

	sector_label.text = sector_name.to_upper()
	var caps := int(state.get("captures", 0))
	room_label.text = ("ROOM %s · %d CAUGHT" % [room_code, caps]) if caps > 0 else ("ROOM %s" % room_code)
	objective_label.text = objective_text

	# Routine & Access Pill
	var routine: Dictionary = state.get("routine", {})
	var phase := str(routine.get("phase", "free_time"))
	var rem := int(ceil(float(routine.get("remaining", 0.0))))
	var access := str(routine.get("access", "allowed"))
	phase_label.text = "%s · %ds" % [PHASE_LABELS.get(phase, phase.to_upper()), rem]
	access_label.text = access.to_upper()
	var ap_style := access_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if ap_style:
		if access == "restricted":
			ap_style.bg_color = Color("4f1818")
			ap_style.border_color = Color("ff5c52")
			access_label.modulate = Color("ff8078")
		elif access == "tolerated":
			ap_style.bg_color = Color("4a3714")
			ap_style.border_color = Color("f5c054")
			access_label.modulate = Color("ffe082")
		else:
			ap_style.bg_color = Color("163d30")
			ap_style.border_color = Color("5fe3ae")
			access_label.modulate = Color("7ef5c4")

	# Dynamic Emergency Banner (Frisking > Blackout > Brawl)
	var hud: Dictionary = state.get("hud", {})
	var power: Dictionary = state.get("power", {})
	var brawl: Dictionary = state.get("brawl", {})
	var ab_style := alert_banner.get_theme_stylebox("panel") as StyleBoxFlat
	if bool(hud.get("frisked", false)):
		alert_banner_label.text = "GUARD FRISKING YOU — HOLD STILL!"
		alert_banner_label.modulate = Color("ff6e66")
		if ab_style: ab_style.border_color = Color("ff4d42")
		alert_banner.show()
	elif bool(power.get("blackout", false)):
		alert_banner_label.text = "BLACKOUT ACTIVE (%ds) · CCTV & SPOTLIGHT OFFLINE!" % int(ceil(float(power.get("remaining", 0.0))))
		alert_banner_label.modulate = Color("78f0ff")
		if ab_style: ab_style.border_color = Color("5ce6ff")
		alert_banner.show()
	elif bool(brawl.get("active", false)):
		alert_banner_label.text = "CANTEEN BRAWL (%ds) · GUARD DISTRACTED!" % int(ceil(float(brawl.get("remaining", 0.0))))
		alert_banner_label.modulate = Color("ffbe6b")
		if ab_style: ab_style.border_color = Color("ff8c42")
		alert_banner.show()
	else:
		alert_banner.hide()

	# Partner Status Card
	var pinfo: Dictionary = state.get("partner_info", {})
	var voice: Dictionary = state.get("voice", {})
	var prole := str(pinfo.get("role", "Smuggler" if is_nav else "Navigator"))
	partner_title.text = "PARTNER · %s" % prole.to_upper()
	partner_title.modulate = Color("ffc27a") if prole == "Smuggler" else Color("7ef0d6")
	partner_sector_label.text = str(pinfo.get("sector", "cell_block")).replace("_", " ").to_upper()

	var p_dist := float(voice.get("distance", 0.0))
	var clarity := int(round(float(voice.get("clarity", 0.0)) * 100.0))
	if bool(voice.get("partner_talking", false)) or voice_receiving:
		partner_voice_label.text = "SPEAKING TO YOU (%d%% clarity)" % clarity
		partner_voice_label.modulate = Color("6ef5b8")
	elif bool(voice.get("in_range", false)):
		partner_voice_label.text = "IN VOICE RANGE · %.1fm (%d%% clarity)" % [p_dist, clarity]
		partner_voice_label.modulate = Color("86d9cc")
	else:
		partner_voice_label.text = "OUT OF VOICE RANGE · %.1fm (move closer)" % p_dist
		partner_voice_label.modulate = Color("7b8e99")

	var partner_in_sight := bool(state.get("partner_in_sight", state.has("partner")))
	var reunited := bool(state.get("reunited", false))
	if partner_in_sight:
		partner_sight_label.text = "PARTNER IN SIGHT · SIGNALS CLEAR"
		partner_sight_label.modulate = Color("6ef5b8")
	elif not reunited:
		partner_sight_label.text = "OUT OF SIGHT · MOVE TO BARS"
		partner_sight_label.modulate = Color("ffbe6b")
	else:
		partner_sight_label.text = "OUT OF SIGHT"
		partner_sight_label.modulate = Color("7b8e99")

	# Live Prison Event Feed
	var events: Array = state.get("events", [])
	for i in event_labels.size():
		var rev_idx := events.size() - 1 - i
		if rev_idx >= 0:
			var ev: Dictionary = events[rev_idx]
			var lvl := str(ev.get("level", "info"))
			event_labels[i].text = "• " + str(ev.get("text", ""))
			event_labels[i].modulate = (
				Color("ff786e") if lvl == "danger"
				else (Color("78f0ff") if lvl == "alert"
				else (Color("ffcf6b") if lvl == "warn"
				else (Color("7ef5c4") if lvl == "good" else Color("c5d6de"))))
			)
			event_labels[i].show()
		else:
			event_labels[i].hide()

	# Bottom-Left Buffs & Voice Guard Risk
	var favors := int(hud.get("favors", 0))
	var bparts := PackedStringArray(["FAVORS: %d" % favors])
	if bool(hud.get("crouching", false)):
		bparts.append("CROUCH")
	if float(hud.get("strength", 0.0)) > 0.0:
		bparts.append("+STR %ds" % int(ceil(float(hud.get("strength", 0.0)))))
	if float(hud.get("meal_alibi", 0.0)) > 0.0:
		bparts.append("ALIBI %ds" % int(ceil(float(hud.get("meal_alibi", 0.0)))))
	if bool(hud.get("focusing", false)):
		bparts.append("PATROL READ")
	buffs_label.text = " · ".join(bparts)
	buffs_label.modulate = Color("ffe082") if favors > 0 or bparts.size() > 1 else Color("8aa1ad")

	var masked := bool(hud.get("masked", false))
	var guard_risk := bool(voice.get("guard_risk", false))
	if masked:
		voice_risk_label.text = "SOUND MASKED · safe to talk & dig here"
		voice_risk_label.modulate = Color("6de8ff")
	elif guard_risk:
		voice_risk_label.text = "GUARD IN EARSHOT · talking alerts guard!"
		voice_risk_label.modulate = Color("ff8c52")
	else:
		voice_risk_label.text = "Clear · no guard close enough to hear you"
		voice_risk_label.modulate = Color("7ef0d6")

	# Synchronized Courtyard Gate Progress Card
	var mg_state: Dictionary = state.get("minigame", {})
	var in_minigame := not mg_state.is_empty()
	var reunion_ready := bool(hud.get("reunion_ready", false))
	var reunion_hold := clampf(float(hud.get("reunion_hold", 0.0)), 0.0, 1.0)
	if not reunited and not in_minigame and (reunion_ready or reunion_hold > 0.0):
		var pct := int(round(reunion_hold * 100.0))
		if reunion_hold > 0.0:
			reunion_label.text = "UNBOLTING COURTYARD GATE  %d%%" % pct
			reunion_label.modulate = Color("6ef5b8") if pct >= 70 else Color("ffe082")
		else:
			reunion_label.text = "Hold E together with partner"
			reunion_label.modulate = Color("8ef5de")
		reunion_bar_canvas.queue_redraw()
		reunion_card.show()
	else:
		reunion_card.hide()

	# NPC Dialogue Card
	var dialogue: Dictionary = hud.get("dialogue", {})
	if not dialogue.is_empty() and not in_minigame:
		var speaker := str(dialogue.get("speaker", "INMATE")).to_upper()
		var arch := str(dialogue.get("archetype", "inmate"))
		var npc_id := str(dialogue.get("npc_id", ""))
		var badge := "CELLMATE" if (arch == "inmate" and npc_id in CELLMATES) else arch.to_upper()
		dialogue_speaker_label.text = speaker
		dialogue_badge_label.text = badge
		dialogue_text_label.text = str(dialogue.get("text", ""))
		var hint_str := str(dialogue.get("hint", ""))
		if not hint_str.is_empty():
			dialogue_hint_label.text = "Tip: " + hint_str
			dialogue_hint_label.show()
		else:
			dialogue_hint_label.hide()
		dialogue_card.show()
	else:
		dialogue_card.hide()

	# Context Action Banner (clamped/autowrapped so long lines never stretch the HUD)
	if prompt_text.is_empty():
		action_pill.hide()
	else:
		var font := ThemeDB.fallback_font
		var raw_w := font.get_string_size(prompt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		action_label.custom_minimum_size.x = minf(ceilf(raw_w) + 6.0, 560.0)
		action_label.text = prompt_text
		action_pill.show()

	# Role-specific keybinds
	var kb := "[WASD] Move  [E] Use/Talk/Dig  [G] Drop/Close\n[V] Talk (Prox)   [Q] Crouch   [T] Rug Cover\n[C] Signals   [Wheel] Zoom   [Esc] Pause"
	if is_nav:
		kb += "\n[M] Tattoo Clue   [F] Patrol Read"
	keybinds_label.text = kb

	routes_canvas.queue_redraw()
	phase_bar_canvas.queue_redraw()
	heat_canvas.queue_redraw()
	partner_inv_canvas.queue_redraw()
	voice_canvas.queue_redraw()
	hotbar_canvas.queue_redraw()
	show()


func update_voice_live(talking: bool, level: float, status_str: String, receiving: bool) -> void:
	voice_talking = talking
	voice_level = level
	voice_status = status_str
	voice_receiving = receiving


# --- Custom Drawn Tactical Widgets ---

func _draw_reunion_bar(c: Control) -> void:
	var hud: Dictionary = state.get("hud", {})
	var hold := clampf(float(hud.get("reunion_hold", 0.0)), 0.0, 1.0)
	var bg := Rect2(0.0, 1.0, c.size.x, 8.0)
	c.draw_rect(bg, Color("141e26"))
	var col := Color("6ef5b8") if hold >= 0.7 else Color("ffe082")
	if hold > 0.0:
		c.draw_rect(Rect2(0.0, 1.0, c.size.x * hold, 8.0), col)
	c.draw_rect(bg, Color("3c5e6e"), false, 1.2)


func _draw_routes_tracker(c: Control) -> void:
	var font := ThemeDB.fallback_font
	var tun: Dictionary = state.get("tunnel", {})
	var boat: Dictionary = state.get("boat", {})

	# Left half: TUNNEL (3 stages)
	var t_open := bool(tun.get("open", false))
	var t_stage := int(tun.get("stage", 0))
	var t_cov := bool(tun.get("covered", false))
	c.draw_string(font, Vector2(0.0, 16.0), "TUNNEL", HORIZONTAL_ALIGNMENT_LEFT, 60.0, 11, Color("86b3bd"))
	for i in 3:
		var r := Rect2(54.0 + float(i) * 20.0, 5.0, 16.0, 12.0)
		var filled := t_open or i < t_stage
		c.draw_rect(r, Color("5fe3ae") if t_open else (Color("f2c44e") if filled else Color("1d2b36")))
		c.draw_rect(r, Color("486370"), false, 1.4)
	var t_txt := "OPEN!" if t_open else ("RUG" if t_cov else "%d/3" % t_stage)
	c.draw_string(font, Vector2(118.0, 16.0), t_txt, HORIZONTAL_ALIGNMENT_LEFT, 48.0, 11, Color("6ef5b8") if t_open else Color("d6e2e8"))

	# Right half: BOAT (Timber -> Repair -> Board)
	var b_del := bool(boat.get("timber_delivered", false))
	var b_rep := bool(boat.get("repaired", false))
	var b_cnt: int = (boat.get("boarded", []) as Array).size()
	c.draw_string(font, Vector2(178.0, 16.0), "BOAT", HORIZONTAL_ALIGNMENT_LEFT, 46.0, 11, Color("86b3bd"))
	var b_steps := [b_del, b_rep, b_cnt >= 2]
	for i in 3:
		var r := Rect2(222.0 + float(i) * 20.0, 5.0, 16.0, 12.0)
		c.draw_rect(r, Color("5fe3ae") if b_rep else (Color("f09348") if b_steps[i] else Color("1d2b36")))
		c.draw_rect(r, Color("486370"), false, 1.4)
	var b_txt := "READY!" if b_rep else ("ALIGN" if b_del else "TIMBER")
	c.draw_string(font, Vector2(286.0, 16.0), b_txt, HORIZONTAL_ALIGNMENT_LEFT, 60.0, 11, Color("6ef5b8") if b_rep else Color("d6e2e8"))


func _draw_phase_bar(c: Control) -> void:
	var routine: Dictionary = state.get("routine", {})
	var phase := str(routine.get("phase", "free_time"))
	var rem := float(routine.get("remaining", 0.0))
	var dur: float = float(PHASE_DURATIONS.get(phase, 45.0))
	var frac := clampf(rem / maxf(dur, 1.0), 0.0, 1.0)
	var bg := Rect2(0.0, 1.0, c.size.x, 6.0)
	c.draw_rect(bg, Color("141e26"))
	var col := Color("6ef5b8") if phase == "free_time" else (Color("ffcf6b") if phase == "meal_time" else Color("6fa8ff"))
	c.draw_rect(Rect2(0.0, 1.0, c.size.x * frac, 6.0), col)


func _draw_heat_gauge(c: Control) -> void:
	var font := ThemeDB.fallback_font
	var heat: Dictionary = state.get("heat", {})
	var lvl := int(heat.get("level", 1))
	var hlbl := str(heat.get("label", "CALM"))
	var hcol: Color = HEAT_COLORS[clampi(lvl - 1, 0, 4)]

	c.draw_string(font, Vector2(0.0, 14.0), "PRISON HEAT", HORIZONTAL_ALIGNMENT_LEFT, 86.0, 11, Color("8aa6b5"))
	for i in 5:
		var r := Rect2(86.0 + float(i) * 28.0, 3.0, 23.0, 12.0)
		var lit := i < lvl
		c.draw_rect(r, HEAT_COLORS[i] if lit else Color("18242e"))
		c.draw_rect(r, Color("3c5463"), false, 1.2)
	c.draw_string(font, Vector2(232.0, 14.0), "%d/5 · %s" % [lvl, hlbl], HORIZONTAL_ALIGNMENT_LEFT, 120.0, 11, hcol)


func _draw_partner_inventory(c: Control) -> void:
	var font := ThemeDB.fallback_font
	var pinfo: Dictionary = state.get("partner_info", {})
	var pinv: Array = pinfo.get("inventory", [])
	var pbulky := str(pinfo.get("bulky", ""))

	for i in 3:
		var rx := float(i) * 100.0
		var r := Rect2(rx, 2.0, 94.0, 38.0)
		var is_heavy := i == 2
		var has_it := (not pbulky.is_empty()) if is_heavy else (i < pinv.size())
		c.draw_rect(r, Color("162630") if has_it else Color("101920"))
		c.draw_rect(r, Color("ff9e6b") if (is_heavy and has_it) else (Color("5fe3ae") if has_it else Color("2b3e4a")), false, 1.5)
		if has_it:
			var cat := "bulky" if is_heavy else str(pinv[i].get("category", "discreet"))
			var iid := "boat_timber" if is_heavy else str(pinv[i].get("id", ""))
			var nm := pbulky if is_heavy else str(pinv[i].get("name", ""))
			var tex: Texture2D = item_textures.get(iid, item_textures.get(cat, null))
			if tex:
				c.draw_texture_rect(tex, Rect2(rx + 4.0, 6.0, 28.0, 28.0), false)
			var short_nm := nm.replace("Metal ", "").replace("Boat ", "").replace("Service ", "").replace("Copper ", "")
			c.draw_string(font, Vector2(rx + 34.0, 25.0), short_nm, HORIZONTAL_ALIGNMENT_LEFT, 58.0, 11, Color("f2ebd9"))
		else:
			c.draw_string(font, Vector2(rx + 8.0, 25.0), "HEAVY" if is_heavy else "POCKET %d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, 80.0, 10, Color("566b78"))


func _draw_voice_widget(c: Control) -> void:
	var font := ThemeDB.fallback_font
	var voice: Dictionary = state.get("voice", {})
	var in_r := bool(voice.get("in_range", false))
	var clarity := int(round(float(voice.get("clarity", 0.0)) * 100.0))
	var active := voice_talking or bool(voice.get("talking", false))

	var box := Rect2(0.0, 2.0, c.size.x, 38.0)
	var bg := Color("12362d") if active else Color("101a22")
	var bd := Color("6ef5b8") if active else (Color("3a5e6b") if in_r else Color("2a3a45"))
	c.draw_rect(box, bg)
	c.draw_rect(box, bd, false, 1.8)

	# Stylized Microphone badge
	var mic_col := Color("6ef5b8") if active else Color("7b95a3")
	c.draw_rect(Rect2(12.0, 10.0, 10.0, 15.0), mic_col)
	c.draw_arc(Vector2(17.0, 22.0), 8.0, 0.0, PI, 12, mic_col, 2.0)
	c.draw_line(Vector2(17.0, 30.0), Vector2(17.0, 34.0), mic_col, 2.0)

	# 5 Animated Live Equalizer Bars
	var live_lvl := voice_level
	if active and live_lvl < 0.25:
		live_lvl = 0.26 + 0.14 * absf(sin(anim_t * 11.0))
	for i in 5:
		var bx := 34.0 + float(i) * 8.0
		var threshold := float(i + 1) * 0.18
		var lit := active and (live_lvl >= threshold or i == 0)
		var bh := 7.0 + float(i) * 3.8
		var bar_col := Color("6ef5b8") if i < 3 else (Color("ffe082") if i == 3 else Color("ff7852"))
		c.draw_rect(Rect2(bx, 32.0 - bh, 5.0, bh), bar_col if lit else Color("263b47"))

	var main_txt := "HOLD [V] · PROXIMITY VOICE"
	if active:
		main_txt = "SPEAKING · PARTNER HEARS (%d%%)" % clarity if in_r else "SPEAKING · PARTNER TOO FAR"
	elif voice_receiving:
		main_txt = "RECEIVING PARTNER VOICE..."
	c.draw_string(font, Vector2(82.0, 18.0), main_txt, HORIZONTAL_ALIGNMENT_LEFT, 192.0, 11, Color("ffffff") if active else Color("d4e2e8"))
	var sub_txt := ("Mic active · " + voice_status if voice_talking else "Transmitting voice...") if active else ("Partner in range (%d%%)" % clarity if in_r else "Move closer to talk")
	c.draw_string(font, Vector2(82.0, 33.0), sub_txt, HORIZONTAL_ALIGNMENT_LEFT, 192.0, 10, Color("86d9cc") if in_r else Color("7b8e99"))


func _draw_inventory_hotbar(c: Control) -> void:
	var font := ThemeDB.fallback_font
	var hud: Dictionary = state.get("hud", {})
	var inv_list: Array = hud.get("inventory", [])
	var bulky := str(hud.get("bulky", ""))
	var has_str := float(hud.get("strength", 0.0)) > 0.0

	var widths := [146.0, 146.0, 160.0]
	var x := 0.0
	for i in 3:
		var w: float = widths[i]
		var r := Rect2(x, 2.0, w, 70.0)
		var is_heavy := i == 2
		var has_it := (not bulky.is_empty()) if is_heavy else (i < inv_list.size())

		var bg := Color("162630") if has_it else Color("0f1820")
		var bd := Color("2e4452")
		if has_it:
			if is_heavy:
				bd = Color("6ef5b8") if has_str else Color("ff965a")
			elif bool(inv_list[i].get("concealed", false)):
				bd = Color("6ef5b8")
			else:
				bd = Color("ffe082")
		c.draw_rect(r, bg)
		c.draw_rect(r, bd, false, 2.2 if has_it else 1.5)

		# Slot header label
		var hdr := "HEAVY CARGO" if is_heavy else "POCKET %d" % (i + 1)
		c.draw_string(font, Vector2(x + 8.0, 16.0), hdr, HORIZONTAL_ALIGNMENT_LEFT, w - 16.0, 10, Color("7ba0b0"))

		if has_it:
			var cat := "bulky" if is_heavy else str(inv_list[i].get("category", "discreet"))
			var iid := "boat_timber" if is_heavy else str(inv_list[i].get("id", ""))
			var nm := bulky if is_heavy else str(inv_list[i].get("name", ""))
			var tex: Texture2D = item_textures.get(iid, item_textures.get(cat, null))
			if tex:
				c.draw_texture_rect(tex, Rect2(x + 8.0, 22.0, 40.0, 40.0), false)
			c.draw_string(font, Vector2(x + 54.0, 38.0), nm, HORIZONTAL_ALIGNMENT_LEFT, w - 58.0, 12, Color("f5efe0"))
			var badge_txt := ("+STR FAST!" if has_str else "SLOW · LOUD") if is_heavy else ("HIDDEN" if bool(inv_list[i].get("concealed", false)) else cat.to_upper())
			var badge_col := (Color("6ef5b8") if has_str else Color("ff8c5a")) if is_heavy else (Color("6ef5b8") if bool(inv_list[i].get("concealed", false)) else Color("ffe082"))
			c.draw_string(font, Vector2(x + 54.0, 56.0), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, w - 58.0, 10, badge_col)
		else:
			c.draw_rect(Rect2(x + 12.0, 26.0, 32.0, 32.0), Color("16222b"), false, 1.5)
			c.draw_string(font, Vector2(x + 54.0, 46.0), "Empty", HORIZONTAL_ALIGNMENT_LEFT, w - 60.0, 12, Color("4c616e"))

		x += w + 8.0
