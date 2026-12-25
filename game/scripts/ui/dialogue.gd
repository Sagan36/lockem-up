extends RefCounted

# Modular NPC dialogue card and synchronized courtyard gate reunion progress card.

const Steel := preload("res://scripts/ui/industrial_ui.gd")
const INK := Steel.INK
const METAL_HI := Steel.EDGE
const AMBER := Steel.AMBER
const CELLMATES := ["left_inner", "left_outer", "right_inner", "right_outer"]

var reunion_card: PanelContainer
var reunion_label: Label
var reunion_bar: Control
var dialogue_card: PanelContainer
var speaker_label: Label
var badge_label: Label
var text_label: Label
var hint_label: Label
var hold_fraction := 0.0


class _ReunionBar:
	extends Control
	var owner_ref: RefCounted

	func _draw() -> void:
		if owner_ref:
			owner_ref.draw_reunion_bar(self)


func build(holder: VBoxContainer, make_panel: Callable, make_pill: Callable) -> void:
	_build_reunion(holder, make_panel)
	_build_dialogue(holder, make_panel, make_pill)


func _build_reunion(holder: VBoxContainer, make_panel: Callable) -> void:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(center)
	reunion_card = make_panel.call(AMBER, Color(0.14, 0.11, 0.09, 0.94), 8, 4)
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
	var bar := _ReunionBar.new()
	bar.owner_ref = self
	bar.custom_minimum_size = Vector2(340.0, 10.0)
	reunion_bar = bar
	rvbox.add_child(bar)
	reunion_card.hide()
	center.add_child(reunion_card)


func _build_dialogue(holder: VBoxContainer, make_panel: Callable, make_pill: Callable) -> void:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(center)
	dialogue_card = make_panel.call(Color("8a8a78"), Color(0.14, 0.11, 0.09, 0.95), 10, 4)
	dialogue_card.custom_minimum_size = Vector2(510.0, 0.0)
	var dvbox := VBoxContainer.new()
	dvbox.add_theme_constant_override("separation", 4)
	dialogue_card.add_child(dvbox)
	var dheader := HBoxContainer.new()
	dheader.add_theme_constant_override("separation", 8)
	dvbox.add_child(dheader)
	speaker_label = Label.new()
	speaker_label.text = "INMATE 102"
	speaker_label.add_theme_font_size_override("font_size", 13)
	speaker_label.modulate = Color("f0ece0")
	dheader.add_child(speaker_label)
	var badge_pill: PanelContainer = make_pill.call(Color("2e2a1e"), Color("c99838"))
	badge_label = Label.new()
	badge_label.text = "CELLMATE"
	badge_label.add_theme_font_size_override("font_size", 10)
	badge_label.modulate = Color("f0c464")
	badge_pill.add_child(badge_label)
	dheader.add_child(badge_pill)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dheader.add_child(spacer)
	var close_lbl := Label.new()
	close_lbl.text = "[G] Fechar"
	close_lbl.add_theme_font_size_override("font_size", 10)
	close_lbl.modulate = Color("999b94")
	dheader.add_child(close_lbl)
	text_label = Label.new()
	text_label.add_theme_font_size_override("font_size", 13)
	text_label.modulate = Color("ebe7d8")
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.custom_minimum_size = Vector2(486.0, 0.0)
	dvbox.add_child(text_label)
	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.modulate = Color("f2c252")
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.custom_minimum_size = Vector2(486.0, 0.0)
	hint_label.hide()
	dvbox.add_child(hint_label)
	dialogue_card.hide()
	center.add_child(dialogue_card)


func update(hud: Dictionary, reunited: bool, in_minigame: bool) -> void:
	var reunion_ready := bool(hud.get("reunion_ready", false))
	hold_fraction = clampf(float(hud.get("reunion_hold", 0.0)), 0.0, 1.0)
	if not reunited and not in_minigame and (reunion_ready or hold_fraction > 0.0):
		var pct := int(round(hold_fraction * 100.0))
		reunion_label.text = (
			("ABRINDO PORTÃO DO PÁTIO  %d%%" % pct)
			if hold_fraction > 0.0
			else "Segurem E juntos no Portão"
		)
		reunion_bar.queue_redraw()
		reunion_card.show()
	else:
		reunion_card.hide()
	var dialogue: Dictionary = hud.get("dialogue", {})
	if not dialogue.is_empty() and not in_minigame:
		var arch := str(dialogue.get("archetype", "inmate"))
		var npc_id := str(dialogue.get("npc_id", ""))
		speaker_label.text = str(dialogue.get("speaker", "INMATE")).to_upper()
		var badge := "CELLMATE" if (arch == "inmate" and npc_id in CELLMATES) else arch.to_upper()
		badge_label.text = (
			("%s · %d" % [dialogue.interest, dialogue.trust])
			if dialogue.get("trust", 0) > 0
			else badge
		)
		text_label.text = str(dialogue.get("text", ""))
		var hint_str := str(dialogue.get("hint", ""))
		hint_label.text = "Dica: " + hint_str
		hint_label.visible = not hint_str.is_empty()
		dialogue_card.show()
	else:
		dialogue_card.hide()


func draw_reunion_bar(c: Control) -> void:
	var bg := Rect2(0.0, 1.0, c.size.x, 8.0)
	c.draw_rect(bg, Color("141617"))
	var col := Color("72e8b0") if hold_fraction >= 0.7 else AMBER
	if hold_fraction > 0.0:
		c.draw_rect(Rect2(0.0, 1.0, c.size.x * hold_fraction, 8.0), col)
	c.draw_rect(bg, METAL_HI, false, 1.2)
