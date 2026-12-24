extends Control

const Steel := preload("res://scripts/ui/industrial_ui.gd")
const MinimapWidget := preload("res://scripts/ui/minimap_widget.gd")

const INK := Steel.INK
const METAL_DARK := Color("302a23")
const METAL_MID := Steel.METAL
const METAL_HI := Steel.EDGE
const INTERIOR := Steel.INTERIOR
const AMBER := Steel.AMBER
const CRIMSON := Color("db3b30")
const GOLD := Color("e8a628")
const CELLMATES := ["left_inner", "left_outer", "right_inner", "right_outer"]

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
var anim_t := 0.0
var controls_visible := false

# Top-Left minimal objective ribbon
var objective_strip: PanelContainer
var objective_role_label: Label
var objective_label: Label
var partner_mini_label: Label

# Top-Center dynamic emergency banner
var alert_banner: PanelContainer
var alert_banner_label: Label

# Top-Right octagonal blueprint minimap + auto-hiding event toasts
var minimap: MinimapWidget
var toast_cards: Array[PanelContainer] = []
var toast_labels: Array[Label] = []

# Bottom contextual cards (reunion / dialogue / action pill) + unified riveted dock
var reunion_card: PanelContainer
var reunion_label: Label
var reunion_bar_canvas: Control
var dialogue_card: PanelContainer
var dialogue_speaker_label: Label
var dialogue_badge_label: Label
var dialogue_text_label: Label
var dialogue_hint_label: Label
var action_pill: PanelContainer
var action_keycap_pill: PanelContainer
var action_keycap_label: Label
var action_label: Label
var bottom_dock: Control

# Bottom-Right [F1] toggle
var controls_drawer: PanelContainer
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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_left()
	_build_top_center()
	_build_top_right()
	_build_bottom_dock_and_popups()
	_build_bottom_right()
	var exchange := _PaintBox.new()
	exchange.position = Vector2(16,123)
	exchange.size = Vector2(286,88)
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


func _process(delta: float) -> void:
	if not visible:
		return
	anim_t += delta
	if voice_talking or voice_receiving:
		bottom_dock.queue_redraw()
	if reunion_card and reunion_card.visible and reunion_bar_canvas:
		reunion_bar_canvas.queue_redraw()


func _make_steel_panel(border_col := METAL_HI, bg := Color(0.14, 0.11, 0.09, 0.90), pad := 8, radius := 4) -> PanelContainer:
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
	# Whisper-slim industrial directive ribbon (keeps screen open like the mockup!)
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
	partner_mini_label.text = ""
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

	# Reunion Progress Card
	var reunion_center := CenterContainer.new()
	reunion_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(reunion_center)

	reunion_card = _make_steel_panel(AMBER, Color(0.14, 0.11, 0.09, 0.94), 8, 4)
	reunion_card.custom_minimum_size = Vector2(360.0, 0.0)
	var rvbox := VBoxContainer.new()
	rvbox.add_theme_constant_override("separation", 5)
	reunion_card.add_child(rvbox)

	reunion_label = Label.new()
	reunion_label.text = "Hold E together with partner"
	reunion_label.add_theme_font_size_override("font_size", 13)
	reunion_label.modulate = Color("f5e4b8")
	reunion_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rvbox.add_child(reunion_label)

	reunion_bar_canvas = _PaintBox.new()
	reunion_bar_canvas.paint_cb = _draw_reunion_bar
	reunion_bar_canvas.custom_minimum_size = Vector2(340.0, 10.0)
	rvbox.add_child(reunion_bar_canvas)
	reunion_card.hide()
	reunion_center.add_child(reunion_card)

	# NPC Dialogue Card (matching weathered-steel industrial theme)
	var dialogue_center := CenterContainer.new()
	dialogue_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(dialogue_center)

	dialogue_card = _make_steel_panel(Color("8a8a78"), Color(0.14, 0.11, 0.09, 0.95), 10, 4)
	dialogue_card.custom_minimum_size = Vector2(510.0, 0.0)
	var dvbox := VBoxContainer.new()
	dvbox.add_theme_constant_override("separation", 4)
	dialogue_card.add_child(dvbox)

	var dheader := HBoxContainer.new()
	dheader.add_theme_constant_override("separation", 8)
	dvbox.add_child(dheader)

	dialogue_speaker_label = Label.new()
	dialogue_speaker_label.text = "INMATE 102"
	dialogue_speaker_label.add_theme_font_size_override("font_size", 13)
	dialogue_speaker_label.modulate = Color("f0ece0")
	dheader.add_child(dialogue_speaker_label)

	var badge_pill := _make_pill(Color("2e2a1e"), Color("c99838"))
	dialogue_badge_label = Label.new()
	dialogue_badge_label.text = "CELLMATE"
	dialogue_badge_label.add_theme_font_size_override("font_size", 10)
	dialogue_badge_label.modulate = Color("f0c464")
	badge_pill.add_child(dialogue_badge_label)
	dheader.add_child(badge_pill)

	var dspacer := Control.new()
	dspacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dheader.add_child(dspacer)

	var dclose := Label.new()
	dclose.text = "[G] Fechar"
	dclose.add_theme_font_size_override("font_size", 10)
	dclose.modulate = Color("999b94")
	dheader.add_child(dclose)

	dialogue_text_label = Label.new()
	dialogue_text_label.add_theme_font_size_override("font_size", 13)
	dialogue_text_label.modulate = Color("ebe7d8")
	dialogue_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text_label.custom_minimum_size = Vector2(486.0, 0.0)
	dvbox.add_child(dialogue_text_label)

	dialogue_hint_label = Label.new()
	dialogue_hint_label.add_theme_font_size_override("font_size", 11)
	dialogue_hint_label.modulate = Color("f2c252")
	dialogue_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_hint_label.custom_minimum_size = Vector2(486.0, 0.0)
	dialogue_hint_label.hide()
	dvbox.add_child(dialogue_hint_label)
	dialogue_card.hide()
	dialogue_center.add_child(dialogue_card)

	# Action Prompt Pill with warm amber [E] Keycap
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
	keybinds_label.text = "[WASD] Mover   [E] Usar / Cavar\n[1-6 / Tab] Slot   [G] Largar / Passar\n[H] Reparar   [T] Tapete   [Q] Agachar\n[C] Sinais   [V] Voz   [Esc] Pausa"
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
	objective_role_label.text = "%s · %s%s" % [role.to_upper(), room_code, (" · %d CAUGHT" % caps) if caps > 0 else ""]
	objective_role_label.modulate = Color("5fe8d6") if is_nav else Color("f2a84b")
	objective_label.text = objective_text

	var pinfo: Dictionary = state.get("partner_info", {})
	var partner_in_sight := bool(state.get("partner_in_sight", state.has("partner")))
	var reunited := bool(state.get("reunited", false))
	var prole := str(pinfo.get("role", "Smuggler" if is_nav else "Navigator")).substr(0, 4).to_upper()
	partner_mini_label.text = ("%s: IN SIGHT" % prole) if partner_in_sight else (("%s: BARS" % prole) if not reunited else ("%s: %s" % [prole, str(pinfo.get("sector", "")).replace("_", " ").to_upper()]))
	partner_mini_label.modulate = Color("72e8b0") if partner_in_sight else Color("d9a84e")

	if minimap:
		minimap.update_state(state, role, sector_name)

	# Dynamic Emergency Banner
	var hud: Dictionary = state.get("hud", {})
	var power: Dictionary = state.get("power", {})
	var brawl: Dictionary = state.get("brawl", {})
	var ab_style := alert_banner.get_theme_stylebox("panel") as StyleBoxFlat
	if bool(hud.get("frisked", false)):
		alert_banner_label.text = "GUARDA REVISTANDO — FIQUE PARADO!"
		alert_banner_label.modulate = Color("ff786e")
		if ab_style: ab_style.border_color = CRIMSON
		alert_banner.show()
	elif not str(state.get("life",{}).get("warning","")).is_empty():
		alert_banner_label.text = str(state.life.warning)
		alert_banner_label.modulate = Color("ffc272")
		if ab_style: ab_style.border_color = AMBER
		alert_banner.show()
	elif bool(power.get("blackout", false)):
		alert_banner_label.text = "BLACKOUT (%ds) · CÂMERAS E HOLOFOTE OFFLINE" % int(ceil(float(power.get("remaining", 0.0))))
		alert_banner_label.modulate = Color("78f0ff")
		if ab_style: ab_style.border_color = Color("5ce6ff")
		alert_banner.show()
	elif bool(brawl.get("active", false)):
		alert_banner_label.text = "BRIGA NO REFEITÓRIO (%ds) · GUARDA DISTRAÍDO" % int(ceil(float(brawl.get("remaining", 0.0))))
		alert_banner_label.modulate = Color("ffbe6b")
		if ab_style: ab_style.border_color = AMBER
		alert_banner.show()
	else:
		alert_banner.hide()

	# Auto-Hiding Toasts (only 2 latest, invisible when empty)
	var events: Array = state.get("events", [])
	for i in toast_cards.size():
		var rev_idx := events.size() - 1 - i
		if rev_idx >= 0:
			var ev: Dictionary = events[rev_idx]
			var lvl := str(ev.get("level", "info"))
			var col := (
				Color("ff786e") if lvl == "danger"
				else (Color("78f0ff") if lvl == "alert"
				else (Color("f5c556") if lvl == "warn"
				else (Color("85ebbc") if lvl == "good" else Color("e0ded2"))))
			)
			toast_labels[i].text = str(ev.get("text", ""))
			toast_labels[i].modulate = col
			toast_cards[i].show()
		else:
			toast_cards[i].hide()

	# Synchronized Courtyard Gate Progress
	var mg_state: Dictionary = state.get("minigame", {})
	var in_minigame := not mg_state.is_empty()
	var reunion_ready := bool(hud.get("reunion_ready", false))
	var reunion_hold := clampf(float(hud.get("reunion_hold", 0.0)), 0.0, 1.0)
	if not reunited and not in_minigame and (reunion_ready or reunion_hold > 0.0):
		var pct := int(round(reunion_hold * 100.0))
		reunion_label.text = ("ABRINDO PORTÃO DO PÁTIO  %d%%" % pct) if reunion_hold > 0.0 else "Segurem E juntos no Portão"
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
		if dialogue.get("trust",0) > 0:
			dialogue_badge_label.text = "%s · %d" % [dialogue.interest, dialogue.trust]
		dialogue_text_label.text = str(dialogue.get("text", ""))
		var hint_str := str(dialogue.get("hint", ""))
		dialogue_hint_label.text = "Dica: " + hint_str
		dialogue_hint_label.visible = not hint_str.is_empty()
		dialogue_card.show()
	else:
		dialogue_card.hide()

	# Keycap Context Action Pill
	if prompt_text.is_empty():
		action_pill.hide()
	else:
		var display_txt := prompt_text
		if display_txt.begins_with("E   "):
			action_keycap_label.text = "E"
			action_keycap_pill.show()
			display_txt = display_txt.substr(4)
		elif display_txt.begins_with("T   "):
			action_keycap_label.text = "T"
			action_keycap_pill.show()
			display_txt = display_txt.substr(4)
		else:
			action_keycap_pill.hide()
		var font := ThemeDB.fallback_font
		var raw_w := font.get_string_size(display_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		action_label.custom_minimum_size.x = minf(ceilf(raw_w) + 6.0, 480.0)
		action_label.text = display_txt
		action_pill.show()

	# Dynamic bottom dock width (add 7th Heavy slot ONLY when carrying Boat Timber)
	var has_heavy := not str(hud.get("bulky", "")).is_empty()
	bottom_dock.custom_minimum_size = Vector2(968.0 if has_heavy else 880.0, 124.0)

	var kb := "[WASD] Mover   [E] Usar / Cavar\n[1-6 / Tab] Slot   [G] Largar / Passar\n[H] Reparar   [T] Tapete   [Q] Agachar\n[C] Sinais   [V] Voz   [Esc] Pausa"
	if is_nav:
		kb += "\n[M] Tatuagem   [F] Ler Patrulha"
	if is_nav:
		kb += "\n[Ctrl+Shift+X] Debug: guardas    [Ctrl+Shift+O] Portas"
	keybinds_label.text = kb

	bottom_dock.queue_redraw()
	show()


func update_voice_live(talking: bool, level: float, status_str: String, receiving: bool) -> void:
	voice_talking = talking
	voice_level = level
	voice_status = status_str
	voice_receiving = receiving


# --- Sculpted Riveted-Steel Drawing Primitives (matching mockup art direction!) ---

func _draw_riveted_plate(c: Control, r: Rect2, ch: float, fill := INTERIOR, frame := METAL_MID) -> void:
	c.draw_colored_polygon(Steel.chamfer(Rect2(r.position + Vector2(0.0, 4.0), r.size), ch), Color(0.0, 0.0, 0.0, 0.50))
	var outer := Steel.chamfer(r, ch)
	c.draw_colored_polygon(outer, frame)
	var inner := Steel.chamfer(r.grow(-5.0), maxf(2.0, ch - 2.0))
	c.draw_colored_polygon(inner, fill)
	var o_close := outer.duplicate()
	o_close.append(outer[0])
	c.draw_polyline(o_close, INK, 2.6)
	Steel.weather_bevel(c, r, ch)
	var i_close := inner.duplicate()
	i_close.append(inner[0])
	c.draw_polyline(i_close, Color("2e302b"), 1.4)
	# Corner steel rivets
	for pt in [
		Vector2(r.position.x + ch + 1.0, r.position.y + 3.5),
		Vector2(r.end.x - ch - 1.0, r.position.y + 3.5),
		Vector2(r.position.x + ch + 1.0, r.end.y - 3.5),
		Vector2(r.end.x - ch - 1.0, r.end.y - 3.5),
	]:
		Steel.rivet(c, pt, 1.9)


func _draw_exchange(c: Control) -> void:
	var swap: Dictionary = state.get("exchange",{})
	if swap.is_empty() or not state.get("minigame",{}).is_empty():
		return
	var font := Steel.display_font()
	_draw_riveted_plate(c,Rect2(0,0,286,88),8)
	var direct: bool = swap.direct
	for i in 2:
		var entry: Dictionary = swap.incoming if i else swap.outgoing
		var text := ("PARCEIRO" if direct else "E  RECOLHER") if i else ("G  ENTREGAR" if direct else "G  DEPOSITAR")
		var blocked: bool = not direct and not i and not swap.incoming.is_empty()
		var y := 10+i*36
		var icon: Texture2D = item_textures.get(entry.get("id",""))
		if icon:
			c.draw_texture_rect(icon,Rect2(11,y,32,32),false)
		if blocked:
			text = "OCUPADO"
		elif entry.get("loan",false):
			text = "EMPRÉSTIMO"
		elif entry.get("full",false) and (direct or i):
			text = "SEM ESPAÇO"
			blocked = true
		elif entry.is_empty():
			text = "PARCEIRO" if direct and i else ("TABULEIRO" if i else "TU")
		c.draw_string(font,Vector2(49,y+21),text,HORIZONTAL_ALIGNMENT_LEFT,99,13,CRIMSON if blocked else AMBER)
		c.draw_string(font,Vector2(150,y+21),entry.get("name","—"),HORIZONTAL_ALIGNMENT_LEFT,125,14,Steel.PALE)


func _draw_industrial_bottom_dock(c: Control) -> void:
	var font := Steel.display_font()
	var hud: Dictionary = state.get("hud", {})
	var vitals: Dictionary = hud.get("vitals", {})
	var hotbar: Dictionary = hud.get("hotbar", {})
	var slots: Array = hotbar.get("slots", [])
	var sel := int(hotbar.get("selected", 0))
	var bulky := str(hud.get("bulky", ""))
	var voice: Dictionary = state.get("voice", {})

	var hp := int(vitals.get("hp", 100))
	var max_hp := maxi(1, int(vitals.get("max_hp", 100)))
	var en := int(vitals.get("energy", 100))
	var max_en := maxi(1, int(vitals.get("max_energy", 100)))
	var pheat := int(vitals.get("personal_heat", 0))
	var money := int(vitals.get("money", 0))

	# 1. Subtle micro status pills above the Vitals plate ONLY when active (zero clutter when calm!)
	var chip_x := 4.0
	var active_mic := voice_talking or bool(voice.get("talking", false))
	var guard_risk := bool(voice.get("guard_risk", false))
	var chips: Array = []
	var day: Dictionary = state.get("routine", {})
	var life: Dictionary = state.get("life", {})
	if state.get("pipe", "") != "":
		chips.append({"txt": "SINAL · " + str(state.pipe), "col": AMBER})
	if day.get("delivery", false):
		chips.append({"txt": "EXPEDIÇÃO ABERTA", "col": GOLD})
	if int(day.get("permit", 0)) > 0:
		chips.append({"txt": "PASSE %ds" % day.permit, "col": GOLD})
	if int(life.get("impound", 0)) > 0:
		chips.append({"txt": "DEPÓSITO %d" % life.impound, "col": AMBER})
	if int(life.get("linen", 0)) > 0:
		chips.append({"txt": "ROUPA %ds" % life.linen, "col": GOLD})
	if int(day.get("emergency", 0)) > 0 or int(day.get("alert", 0)) > 0:
		chips.append({"txt": "ALERTA %ds" % maxi(day.emergency, day.alert), "col": AMBER})
	if state.get("doors_override", false):
		chips.append({"txt": "DEBUG / OPEN", "col": AMBER})
	if state.get("guards_disabled", false):
		chips.append({"txt": "DEBUG / GUARDS OFF", "col": AMBER})
	if pheat > 0:
		chips.append({"txt": "HEAT %d" % pheat, "col": Color("ff5c52") if pheat >= 70 else AMBER})
	if money > 0:
		chips.append({"txt": "$%d" % money, "col": GOLD})
	if active_mic:
		chips.append({"txt": "[V] FALANDO", "col": Color("6ef5b8")})
	elif guard_risk:
		chips.append({"txt": "VOZ ARRISCADA", "col": AMBER})
	if bool(hud.get("crouching", false)):
		chips.append({"txt": "AGACHADO", "col": Color("7ed6f0")})
	if float(hud.get("strength", 0.0)) > 0.0:
		chips.append({"txt": "+FORÇA", "col": Color("85ebbc")})
	if float(hud.get("meal_alibi", 0.0)) > 0.0:
		chips.append({"txt": "ÁLIBI", "col": GOLD})
	for ch in chips:
		var cw := font.get_string_size(ch["txt"], HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
		var cr := Rect2(chip_x, 0.0, cw, 16.0)
		c.draw_rect(cr.grow(1.0), INK)
		c.draw_rect(cr, Color(0.13, 0.10, 0.08, 0.90))
		c.draw_rect(cr, ch["col"], false, 1.0)
		c.draw_string(font, Vector2(cr.position.x, cr.position.y + 12.0), ch["txt"], HORIZONTAL_ALIGNMENT_CENTER, cw, 10, ch["col"])
		chip_x += cw + 5.0

	# 2. Left Riveted Chamfered Vitals Plate (326 x 84, matching user mockup!)
	var dock_y := 20.0
	var vit_r := Rect2(0.0, dock_y, 326.0, 99.0)
	_draw_riveted_plate(c, vit_r, 9.0)

	# Portrait Box (left inside vitals plate)
	var port_r := Rect2(vit_r.position.x + 12.0, dock_y + 10.0, 62.0, 79.0)
	c.draw_rect(port_r.grow(1.0), INK)
	c.draw_rect(port_r, Color("342c22"))
	c.draw_rect(port_r, METAL_HI, false, 1.4)
	var portrait: Texture2D = portraits.get(role)
	if portrait:
		c.draw_texture_rect_region(portrait, port_r.grow(-3.0), Rect2(26, 0, 84, 118))
	var role_color := Color("71c6b7") if role == "Navigator" else Steel.AMBER
	c.draw_rect(Rect2(port_r.position + Vector2(4, 72), Vector2(port_r.size.x - 8, 3)), role_color)

	# Right side: VIDA (10 crimson segments) + ENERGIA (10 amber segments)
	var bx := port_r.end.x + 12.0
	var bw := vit_r.end.x - bx - 14.0
	_draw_segmented_bar(c, font, Vector2(bx, dock_y + 10.0), bw, "hp", "VIDA", hp, max_hp, CRIMSON, Color("2e1d1d"))
	_draw_segmented_bar(c, font, Vector2(bx, dock_y + 46.0), bw, "en", "ENERGIA", en, max_en, GOLD, Color("2e281a"))

	# 3. Six Chamfered Riveted Inventory Slots [1..6] immediately beside Vitals Plate!
	var stats: Dictionary = hud.get("stats", {})
	if not stats.is_empty():
		var caption := "STR %d   INT %d   SPD %d" % [int(stats.get("strength", 0)), int(stats.get("intellect", 0)), int(stats.get("speed", 0))]
		c.draw_string(font, Vector2(bx + 26, dock_y + 89), caption, HORIZONTAL_ALIGNMENT_LEFT, bw - 26, 11, Steel.DIM)

	var slot_sz := 82.0
	var gap := 8.0
	var sx0 := vit_r.end.x + 14.0
	var sy := dock_y + 14.0
	for i in 6:
		var sx := sx0 + float(i) * (slot_sz + gap)
		var sr := Rect2(sx, sy, slot_sz, slot_sz)
		var entry: Dictionary = slots[i] if i < slots.size() and slots[i] is Dictionary else {}
		var has_it := not entry.is_empty()
		var is_sel := i == sel

		_draw_riveted_plate(c, sr, 8.0, Color("332b23") if is_sel else INTERIOR, Color("8b6d4e") if is_sel else METAL_MID)

		# Bold white slot number in top-left corner
		c.draw_string(font, Vector2(sx + 10.0, sy + 21.0), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, 16.0, 14, Steel.PALE if is_sel else Steel.DIM)

		if has_it:
			var iid := str(entry.get("id", ""))
			var cat := str(entry.get("category", "discreet"))
			var tex: Texture2D = item_textures.get(iid, item_textures.get(cat, null))
			if tex:
				c.draw_texture_rect(tex, Rect2(sx + 17.0, sy + 16.0, 48.0, 48.0), false)
			if bool(entry.get("concealed", false)):
				c.draw_string(font, Vector2(sx + 38.0, sy + 19.0), "HID", HORIZONTAL_ALIGNMENT_RIGHT, 34.0, 9, Color("6ef5b8"))
			elif bool(entry.get("contraband", false)):
				c.draw_circle(Vector2(sx + slot_sz - 12.0, sy + 14.0), 3.4, CRIMSON)
			var dur_pct := int(entry.get("durability_pct", -1))
			if dur_pct >= 0:
				var dcol := Color("6ef5b8") if dur_pct > 50 else (AMBER if dur_pct > 25 else CRIMSON)
				var dbar := Rect2(sx + 11.0, sr.end.y - 11.0, slot_sz - 22.0, 4.0)
				c.draw_rect(dbar, INK)
				c.draw_rect(Rect2(dbar.position.x, dbar.position.y, dbar.size.x * clampf(float(dur_pct) / 100.0, 0.0, 1.0), dbar.size.y), dcol)
				c.draw_string(font, Vector2(sx + 34.0, sr.end.y - 14.0), "%d%%" % dur_pct, HORIZONTAL_ALIGNMENT_RIGHT, 38.0, 10, dcol)

		# Glowing Amber Chamfered Corner Brackets on the Active Selected Slot
		if is_sel:
			var rim := Steel.chamfer(sr.grow(1.0), 9.0)
			for k in [1, 3, 5, 7]:
				var before := rim[posmod(k - 1, 8)]
				var corner := rim[k]
				var next := rim[(k + 1) % 8]
				var after := rim[(k + 2) % 8]
				var bracket := PackedVector2Array([corner.move_toward(before, 12.0), corner, next, next.move_toward(after, 12.0)])
				c.draw_polyline(bracket, Color("f49e494c"), 6.0, true)
				c.draw_polyline(bracket, AMBER, 2.8, true)


	# 4. Dynamic 7th Heavy Slot ONLY when hauling Boat Timber
	if not bulky.is_empty():
		var hx := sx0 + 6.0 * (slot_sz + gap)
		var hr := Rect2(hx, sy, slot_sz, slot_sz)
		_draw_riveted_plate(c, hr, 8.0, Color("291f17"), Color("78583c"))
		var htex: Texture2D = item_textures.get("boat_timber", item_textures.get("bulky", null))
		if htex:
			c.draw_texture_rect(htex, Rect2(hx + 17.0, sy + 16.0, 48.0, 48.0), false)
		c.draw_string(font, Vector2(hx + 4.0, hr.end.y - 9.0), "CARGA", HORIZONTAL_ALIGNMENT_CENTER, slot_sz - 8.0, 10, AMBER)


func _draw_segmented_bar(
		c: Control, font: Font, pos: Vector2, width: float,
		kind: String, label_txt: String, val: int, max_val: int,
		fill_col: Color, empty_col: Color
) -> void:
	# Icon on left
	var ic := Vector2(pos.x + 9.0, pos.y + 15.0)
	if kind == "hp":
		c.draw_circle(ic + Vector2(-3.6, -2.2), 4.4, fill_col)
		c.draw_circle(ic + Vector2(3.6, -2.2), 4.4, fill_col)
		c.draw_colored_polygon(PackedVector2Array([
			ic + Vector2(-8.0, -0.5), ic + Vector2(8.0, -0.5), ic + Vector2(0.0, 8.2),
		]), fill_col)
	else:
		c.draw_colored_polygon(PackedVector2Array([
			ic + Vector2(2.2, -9.0), ic + Vector2(-6.0, 1.0), ic + Vector2(0.0, 1.0),
			ic + Vector2(-2.2, 9.0), ic + Vector2(6.0, -1.0), ic + Vector2(0.0, -1.0),
		]), fill_col)

	var bx := pos.x + 26.0
	var bw := width - 26.0
	c.draw_string(font, Vector2(bx, pos.y + 11.0), label_txt, HORIZONTAL_ALIGNMENT_LEFT, 90.0, 12, Steel.PALE)
	c.draw_string(font, Vector2(bx, pos.y + 11.0), "%d/%d" % [val, max_val], HORIZONTAL_ALIGNMENT_RIGHT, bw, 12, Steel.PALE)

	# 10 Crisp Segmented Blocks (exact match to mockup!)
	var segs := 10
	var gap := 3.0
	var seg_w := (bw - gap * float(segs - 1)) / float(segs)
	var by := pos.y + 16.0
	var bh := 12.0
	var filled_f := clampf(float(val) / float(maxi(1, max_val)), 0.0, 1.0) * float(segs)
	for i in segs:
		var sr := Rect2(bx + float(i) * (seg_w + gap), by, seg_w, bh)
		c.draw_rect(sr.grow(1.0), INK)
		c.draw_rect(sr, empty_col)
		var part := clampf(filled_f - float(i), 0.0, 1.0)
		if part > 0.01:
			c.draw_rect(Rect2(sr.position.x, sr.position.y, sr.size.x * part, sr.size.y), fill_col)
			c.draw_rect(Rect2(sr.position.x, sr.position.y, sr.size.x * part, 3.0), Color(1.0, 1.0, 1.0, 0.22))


func _draw_reunion_bar(c: Control) -> void:
	var hud: Dictionary = state.get("hud", {})
	var hold := clampf(float(hud.get("reunion_hold", 0.0)), 0.0, 1.0)
	var bg := Rect2(0.0, 1.0, c.size.x, 8.0)
	c.draw_rect(bg, Color("141617"))
	var col := Color("72e8b0") if hold >= 0.7 else AMBER
	if hold > 0.0:
		c.draw_rect(Rect2(0.0, 1.0, c.size.x * hold, 8.0), col)
	c.draw_rect(bg, METAL_HI, false, 1.2)
