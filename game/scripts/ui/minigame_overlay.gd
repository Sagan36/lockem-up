extends "res://scripts/ui/minigames/panel_state.gd"

const DRAWERS := {
	"lockpick": preload("res://scripts/ui/minigames/lockpick.gd"),
	"shop": preload("res://scripts/ui/minigames/shop.gd"),
	"job": preload("res://scripts/ui/minigames/job.gd"),
	"boat_hull": preload("res://scripts/ui/minigames/boat_hull.gd"),
	"gym": preload("res://scripts/ui/minigames/gym.gd"),
	"pool": preload("res://scripts/ui/minigames/pool.gd"),
	"cafeteria": preload("res://scripts/ui/minigames/cafeteria.gd"),
	"library": preload("res://scripts/ui/minigames/library.gd"),
	"power_sabotage": preload("res://scripts/ui/minigames/power_sabotage.gd"),
	"choice": preload("res://scripts/ui/minigames/choice.gd"),
	"boat_pressure": preload("res://scripts/ui/minigames/boat_pressure.gd"),
}


class _MinigameCanvas:
	extends Control
	var owner_panel: PanelContainer

	func _draw() -> void:
		if owner_panel:
			owner_panel._draw_minigame(self)


func _ready() -> void:
	var style := Steel.panel(Color("24211ef6"), Steel.EDGE, 14)
	theme = Steel.button_theme()
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(460.0, 210.0)
	position = Vector2(410.0, 368.0)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.modulate = Steel.AMBER
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_label)

	# Embedded 2.5D 3D SubViewport for the gym, cafeteria and circuit breakers.
	viewport_box = SubViewportContainer.new()
	viewport_box.custom_minimum_size = Vector2(430.0, 172.0)
	viewport_box.stretch = true
	viewport_3d = SubViewport.new()
	viewport_3d.own_world_3d = true
	viewport_3d.msaa_3d = Viewport.MSAA_4X
	viewport_3d.size = Vector2i(430, 172)
	viewport_3d.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	scene_3d = Minigame3D.new()
	viewport_3d.add_child(scene_3d)
	viewport_box.add_child(viewport_3d)
	viewport_box.hide()
	vbox.add_child(viewport_box)

	canvas = _MinigameCanvas.new()
	canvas.owner_panel = self
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	canvas.custom_minimum_size = Vector2(430.0, 114.0)
	vbox.add_child(canvas)

	feedback_label = Label.new()
	feedback_label.add_theme_font_size_override("font_size", 14)
	feedback_label.modulate = Color("ffe082")
	feedback_label.custom_minimum_size.x = 430
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(feedback_label)

	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.modulate = Steel.DIM
	hint_label.custom_minimum_size.x = 430
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(hint_label)

	hide()


func _process(delta: float) -> void:
	if (
		visible
		and state.get("kind") in ["job", "boxing", "lockpick", "pool", "choice", "shop", "library"]
	):
		anim_t += delta
		canvas.queue_redraw()


func apply_state(next: Dictionary) -> void:
	scene_3d.set_process(str(next.get("kind", "")) in ["gym", "cafeteria", "power_sabotage"])
	state = next
	if state.is_empty():
		viewport_box.hide()
		hide()
		return
	var kind := str(state.get("kind", ""))
	if kind != "pool" or state.get("stage") != "aim":
		pull_start = Vector2.INF
	var is_3d := kind in ["gym", "cafeteria", "power_sabotage"]
	viewport_box.visible = is_3d
	if is_3d:
		canvas.custom_minimum_size = Vector2(430.0, 48.0)
		position = Vector2(410, 148)
		scene_3d.apply_state(state)
	else:
		canvas.custom_minimum_size = Vector2(
			430, 182 if kind in ["choice", "lockpick", "shop"] else 114
		)
		position = Vector2(410, 238)
		if kind in ["boxing", "library"]:
			canvas.custom_minimum_size = Vector2(430, 238)
			position.y = 150
		if kind in ["job", "pool"]:
			canvas.custom_minimum_size = Vector2(556, 276)
			position.y = 126
	title_label.text = str(state.get("title", "MINIGAME"))
	if kind == "pool":
		title_label.text = (
			"SINUCA    /    %d de 2    ·    %d tacadas    ·    $%d"
			% [state.score, 4 - int(state.shots), state.bet]
		)
		if not state.get("duel", false) and not state.shots:
			title_label.text += "    /    2 MILO   3 EDDIE"
		if state.get("duel", false):
			title_label.text = (
				"SINUCA    /    TU  %d    ·    %s  %d      /      %s"
				% [
					state.score,
					str(state.opponent).to_upper(),
					state.rival,
					"RIVAL" if state.cpu else "TUA VEZ"
				]
			)
	elif kind == "lockpick":
		title_label.text += "    %d / %d" % [int(state.pin) + 1, int(state.pins)]
	feedback_label.text = str(state.get("feedback", ""))
	hint_label.text = str(state.get("hint", ""))
	reset_size()
	reset_size.call_deferred()
	position.x = (1280.0 - size.x) * 0.5
	show()
	canvas.queue_redraw()


func _draw_minigame(c: Control) -> void:
	var kind := str(state.get("kind", ""))
	var renderer: Variant = DRAWERS.get("gym" if kind == "boxing" else kind)
	if renderer:
		renderer.draw(c, self)


func cue_event(pressed: bool) -> String:
	if not visible or state.get("kind") != "pool" or state.stage != "aim":
		pull_start = Vector2.INF
		return ""
	var pointer := canvas.get_local_mouse_position()
	if pressed:
		pull_start = pointer if Rect2(Vector2.ZERO, canvas.size).has_point(pointer) else Vector2.INF
	elif pull_start != Vector2.INF:
		var pull := pull_start - pointer
		pull_start = Vector2.INF
		if pull.length() > 5:
			return (
				"cue:%d:%d"
				% [
					posmod(roundi(rad_to_deg(pull.angle()) * 10), 3600),
					mini(100, roundi(pull.length() / 1.5))
				]
			)
	return ""
