extends PanelContainer
const Steel := preload("res://scripts/ui/industrial_ui.gd")
const INK := Steel.INK
const Minigame3D := preload("res://scripts/ui/minigame_3d.gd")

const Art := preload("res://scripts/world/inmate_art.gd")
var actor := "Navigator"
var icons := {}
var title_label: Label
var viewport_box: SubViewportContainer
var viewport_3d: SubViewport
var scene_3d: Node3D
var feedback_label: Label
var hint_label: Label
var canvas: Control
var state := {}
var anim_t := 0.0
var pull_start := Vector2.INF


func shop_slot() -> int:
	if not visible:
		return -1
	if state.get("kind") == "library" and not state.preview:
		for i in 3:
			if Rect2(12 + i * 138, 104, 130, 120).has_point(canvas.get_local_mouse_position()):
				return i
	if state.get("kind") == "boxing":
		for i in 3:
			if Rect2(10 + i * 139, 154, 132, 52).has_point(canvas.get_local_mouse_position()):
				return i
	if state.get("kind") == "choice":
		for i in state.options.size():
			if Rect2(4, i * 44 + 2, canvas.size.x - 8, 38).has_point(
				canvas.get_local_mouse_position()
			):
				return i
	if state.get("kind") == "boxing":
		for i in 3:
			if Rect2(10 + i * 139, 154, 132, 52).has_point(canvas.get_local_mouse_position()):
				return i
	if state.get("kind") != "shop":
		return -1
	var point := canvas.get_local_mouse_position()
	for i in state.stock.size():
		if Rect2(3 + 107 * i, 6, 102, 174).has_point(point):
			return i
	return -1


func _work_text(
	c: Control, pos: Vector2, width: float, text: String, size: int, color: Color
) -> void:
	c.draw_string(Steel.display_font(), pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)
