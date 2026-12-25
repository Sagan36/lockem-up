extends Control

const Steel := preload("res://scripts/ui/industrial_ui.gd")
const MinimapWidget := preload("res://scripts/ui/minimap_widget.gd")
const DialoguePanel := preload("res://scripts/ui/dialogue.gd")

const INK := Steel.INK
const METAL_DARK := Color("302a23")
const METAL_MID := Steel.METAL
const METAL_HI := Steel.EDGE
const INTERIOR := Steel.INTERIOR
const AMBER := Steel.AMBER
const CRIMSON := Color("db3b30")
const GOLD := Color("e8a628")

var dock := preload("res://scripts/ui/inventory_dock.gd").new()
var dialogue_ui := DialoguePanel.new()
var exchange_panel: Control
var item_textures := {}
var portraits: Dictionary = {}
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
var controls_visible := false

var objective_strip: PanelContainer
var objective_role_label: Label
var objective_label: Label
var partner_mini_label: Label
var alert_banner: PanelContainer
var alert_banner_label: Label
var minimap: MinimapWidget
var toast_cards: Array[PanelContainer] = []
var toast_labels: Array[Label] = []
var reunion_card: PanelContainer
var reunion_label: Label
var dialogue_card: PanelContainer
var dialogue_speaker_label: Label
var dialogue_text_label: Label
var dialogue_hint_label: Label
var action_pill: PanelContainer
var action_keycap_pill: PanelContainer
var action_keycap_label: Label
var action_label: Label
var bottom_dock: Control
var controls_drawer: PanelContainer
var keybinds_label: Label


class _PaintBox:
	extends Control
	var paint_cb: Callable

	func _draw() -> void:
		if paint_cb.is_valid():
			paint_cb.call(self)


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_left()
	_build_top_center()
	_build_top_right()
	_build_bottom_dock_and_popups()
	_build_bottom_right()
	var exchange := _PaintBox.new()
	exchange.position = Vector2(16, 123)
	exchange.size = Vector2(286, 88)
	exchange.mouse_filter = Control.MOUSE_FILTER_IGNORE
	exchange.paint_cb = _draw_exchange
	add_child(exchange)
	exchange_panel = exchange
	hide()


func configure_map(map_layout: Array, doors_data: Dictionary, signs: Array = []) -> void:
	if minimap:
		minimap.configure_map(map_layout, doors_data, signs)


func toggle_controls_help() -> void:
	controls_visible = not controls_visible
	if controls_drawer:
		controls_drawer.visible = controls_visible


func _make_steel_panel(
	border_col := METAL_HI, bg := Color(0.14, 0.11, 0.09, 0.90), pad := 8, radius := 4
) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", Steel.panel(bg, border_col, pad, radius))
	return card


func _make_pill(bg: Color, border: Color, pad_x := 7, pad_y := 2) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	p.add_theme_stylebox_override("panel", s)
	return p


func _build_top_left() -> void:
	objective_strip = _make_steel_panel(Steel.METAL, Color(0.13, 0.10, 0.08, 0.80), 7, 3)
	objective_strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	objective_strip.offset_left = 14
	objective_strip.offset_top = 12
	objective_strip.custom_minimum_size = Vector2(310.0, 0.0)
	add_child(objective_strip)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	objective_strip.add_child(vbox)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)
	objective_role_label = Label.new()
	objective_role_label.text = "NAVIGATOR · ROOM"
	objective_role_label.add_theme_font_size_override("font_size", 10)
	objective_role_label.modulate = Color("64e8d4")
	objective_role_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(objective_role_label)
	partner_mini_label = Label.new()
	partner_mini_label.add_theme_font_size_override("font_size", 10)
	partner_mini_label.modulate = Color("d4a450")
	top_row.add_child(partner_mini_label)
	objective_label = Label.new()
	objective_label.text = "Leave your cell"
	objective_label.add_theme_font_size_override("font_size", 12)
	objective_label.modulate = Color("ebe7d5")
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.custom_minimum_size = Vector2(294.0, 0.0)
	vbox.add_child(objective_label)


func _build_top_center() -> void:
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	holder.offset_top = 12
	add_child(holder)
	alert_banner = _make_steel_panel(AMBER, Color(0.11, 0.11, 0.10, 0.94), 7, 4)
	alert_banner_label = Label.new()
	alert_banner_label.add_theme_font_size_override("font_size", 13)
	alert_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert_banner.add_child(alert_banner_label)
	alert_banner.hide()
	holder.add_child(alert_banner)


func _build_top_right() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	holder.offset_left = -232
	holder.offset_right = -14
	holder.offset_top = 10
	holder.add_theme_constant_override("separation", 5)
	add_child(holder)
	minimap = MinimapWidget.new()
	holder.add_child(minimap)
	toast_cards.clear()
	toast_labels.clear()
	for _i in 2:
		var tc := _make_steel_panel(Steel.METAL, Color(0.13, 0.10, 0.08, 0.84), 5, 3)
		var tl := Label.new()
		tl.add_theme_font_size_override("font_size", 10)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.custom_minimum_size = Vector2(204.0, 0.0)
		tc.add_child(tl)
		tc.hide()
		holder.add_child(tc)
		toast_cards.append(tc)
		toast_labels.append(tl)


func _build_bottom_dock_and_popups() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.alignment = BoxContainer.ALIGNMENT_END
	holder.offset_left = 14
	holder.offset_right = -14
	holder.offset_top = -220
	holder.offset_bottom = -12
	holder.add_theme_constant_override("separation", 6)
	add_child(holder)
	dialogue_ui.build(holder, _make_steel_panel, _make_pill)
	reunion_card = dialogue_ui.reunion_card
	reunion_label = dialogue_ui.reunion_label
	dialogue_card = dialogue_ui.dialogue_card
	dialogue_speaker_label = dialogue_ui.speaker_label
	dialogue_text_label = dialogue_ui.text_label
	dialogue_hint_label = dialogue_ui.hint_label
	var prompt_center := CenterContainer.new()
	prompt_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(prompt_center)
	action_pill = _make_steel_panel(Color("c99634"), Color(0.13, 0.10, 0.08, 0.92), 5, 4)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 8)
	action_pill.add_child(arow)
	action_keycap_pill = _make_pill(AMBER, Color("ffe29c"), 7, 1)
	action_keycap_label = Label.new()
	action_keycap_label.text = "E"
	action_keycap_label.add_theme_font_size_override("font_size", 12)
	action_keycap_label.modulate = INK
	action_keycap_pill.add_child(action_keycap_label)
	action_keycap_pill.hide()
	arow.add_child(action_keycap_pill)
	action_label = Label.new()
	action_label.add_theme_font_size_override("font_size", 13)
	action_label.modulate = Color("f2efe4")
	action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arow.add_child(action_label)
	prompt_center.add_child(action_pill)
	bottom_dock = _PaintBox.new()
	bottom_dock.paint_cb = _draw_industrial_bottom_dock
	bottom_dock.custom_minimum_size = Vector2(880.0, 124.0)
	holder.add_child(bottom_dock)


func _build_bottom_right() -> void:
	var holder := VBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	holder.offset_left = -246
	holder.offset_right = -14
	holder.offset_top = -170
	holder.offset_bottom = -12
	holder.alignment = BoxContainer.ALIGNMENT_END
	holder.add_theme_constant_override("separation", 5)
	add_child(holder)
	controls_drawer = _make_steel_panel(METAL_HI, Color(0.13, 0.10, 0.08, 0.94), 9, 4)
	var kvbox := VBoxContainer.new()
	kvbox.add_theme_constant_override("separation", 3)
	controls_drawer.add_child(kvbox)
	var ktitle := Label.new()
	ktitle.text = "CONTROLES  ([F1] ocultar)"
	ktitle.add_theme_font_size_override("font_size", 10)
	ktitle.modulate = AMBER
	kvbox.add_child(ktitle)
	keybinds_label = Label.new()
	keybinds_label.add_theme_font_size_override("font_size", 11)
	keybinds_label.modulate = Color("e0ded2")
	kvbox.add_child(keybinds_label)
	controls_drawer.hide()
	holder.add_child(controls_drawer)
	var chip_row := HBoxContainer.new()
	chip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip_row.alignment = BoxContainer.ALIGNMENT_END
	holder.add_child(chip_row)
	var chip := _make_pill(Color(0.13, 0.10, 0.08, 0.72), Color("58594e"), 8, 3)
	var clbl := Label.new()
	clbl.text = "[F1]"
	clbl.add_theme_font_size_override("font_size", 10)
	clbl.modulate = Color("b0b2a6")
	chip.add_child(clbl)
	chip_row.add_child(chip)


func _update_alert_banner(hud: Dictionary) -> void:
	var power: Dictionary = state.get("power", {})
	var brawl: Dictionary = state.get("brawl", {})
	var ab_style := alert_banner.get_theme_stylebox("panel") as StyleBoxFlat
	var warning := str(state.get("life", {}).get("warning", ""))
	if bool(hud.get("frisked", false)):
		alert_banner_label.text = "GUARDA REVISTANDO — FIQUE PARADO!"
		alert_banner_label.modulate = Color("ff786e")
		if ab_style:
			ab_style.border_color = CRIMSON
		alert_banner.show()
	elif not warning.is_empty():
		alert_banner_label.text = warning
		alert_banner_label.modulate = Color("ffc272")
		if ab_style:
			ab_style.border_color = AMBER
		alert_banner.show()
	elif bool(power.get("blackout", false)):
		var secs := int(ceil(float(power.get("remaining", 0.0))))
		alert_banner_label.text = "BLACKOUT (%ds) · CÂMERAS E HOLOFOTE OFFLINE" % secs
		alert_banner_label.modulate = Color("78f0ff")
		if ab_style:
			ab_style.border_color = Color("5ce6ff")
		alert_banner.show()
	elif bool(brawl.get("active", false)):
		var secs := int(ceil(float(brawl.get("remaining", 0.0))))
		alert_banner_label.text = "BRIGA NO REFEITÓRIO (%ds) · GUARDA DISTRAÍDO" % secs
		alert_banner_label.modulate = Color("ffbe6b")
		if ab_style:
			ab_style.border_color = AMBER
		alert_banner.show()
	else:
		alert_banner.hide()


func _update_toasts() -> void:
	var events: Array = state.get("events", [])
	var colors := {
		"danger": Color("ff786e"),
		"alert": Color("78f0ff"),
		"warn": Color("f5c556"),
		"good": Color("85ebbc"),
	}
	for i in toast_cards.size():
		var rev_idx := events.size() - 1 - i
		if rev_idx >= 0:
			var ev: Dictionary = events[rev_idx]
			toast_labels[i].text = str(ev.get("text", ""))
			toast_labels[i].modulate = colors.get(str(ev.get("level", "info")), Color("e0ded2"))
			toast_cards[i].show()
		else:
			toast_cards[i].hide()


func _update_action_pill() -> void:
	if prompt_text.is_empty():
		action_pill.hide()
		return
	var display_txt := prompt_text
	if display_txt.begins_with("E   ") or display_txt.begins_with("T   "):
		action_keycap_label.text = display_txt[0]
		action_keycap_pill.show()
		display_txt = display_txt.substr(4)
	else:
		action_keycap_pill.hide()
	var raw_w := (
		ThemeDB.fallback_font.get_string_size(display_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	)
	action_label.custom_minimum_size.x = minf(ceilf(raw_w) + 6.0, 480.0)
	action_label.text = display_txt
	action_pill.show()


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
	exchange_panel.queue_redraw()
	var is_nav := role == "Navigator"
	var caps := int(state.get("captures", 0))
	objective_role_label.text = (
		"%s · %s%s" % [role.to_upper(), room_code, (" · %d CAUGHT" % caps) if caps > 0 else ""]
	)
	objective_role_label.modulate = Color("5fe8d6") if is_nav else Color("f2a84b")
	objective_label.text = objective_text
	var pinfo: Dictionary = state.get("partner_info", {})
	var partner_in_sight := bool(state.get("partner_in_sight", state.has("partner")))
	var reunited := bool(state.get("reunited", false))
	var prole := (
		str(pinfo.get("role", "Smuggler" if is_nav else "Navigator")).substr(0, 4).to_upper()
	)
	var psec := str(pinfo.get("sector", "")).replace("_", " ").to_upper()
	partner_mini_label.text = (
		("%s: IN SIGHT" % prole)
		if partner_in_sight
		else (("%s: BARS" % prole) if not reunited else ("%s: %s" % [prole, psec]))
	)
	partner_mini_label.modulate = Color("72e8b0") if partner_in_sight else Color("d9a84e")
	if minimap:
		minimap.update_state(state, role, sector_name)
	var hud: Dictionary = state.get("hud", {})
	_update_alert_banner(hud)
	_update_toasts()
	dialogue_ui.update(hud, reunited, not state.get("minigame", {}).is_empty())
	_update_action_pill()
	bottom_dock.custom_minimum_size = Vector2(
		968.0 if not str(hud.get("bulky", "")).is_empty() else 880.0, 124.0
	)
	var kb := "[WASD] Mover   [E] Usar / Cavar\n[1-6 / Tab] Slot   [G] Largar / Passar\n[H] Reparar   [T] Tapete   [Q] Agachar\n[C] Sinais   [V] Voz   [Esc] Pausa"
	if is_nav:
		kb += "\n[M] Tatuagem   [F] Ler Patrulha\n[Ctrl+Shift+X] Debug: guardas    [Ctrl+Shift+O] Portas"
	keybinds_label.text = kb
	bottom_dock.queue_redraw()
	show()


func update_voice_live(talking: bool, level: float, status_str: String, receiving: bool) -> void:
	if voice_talking != talking:
		bottom_dock.queue_redraw()
	voice_talking = talking
	voice_level = level
	voice_status = status_str
	voice_receiving = receiving


func _draw_exchange(c: Control) -> void:
	dock.draw_exchange(c, state, item_textures)


func _draw_industrial_bottom_dock(c: Control) -> void:
	dock.draw_dock(c, state, role, portraits, item_textures, voice_talking)
