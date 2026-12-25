extends RefCounted

const INK := Color("18130f")
const INTERIOR := Color("24211e")
const METAL := Color("655d4d")
const EDGE := Color("a69778")
const PALE := Color("efe0c6")
const DIM := Color("c2ae94")
const AMBER := Color("ffb448")

static var _display_font: SystemFont


static func display_font() -> Font:
	if not _display_font:
		_display_font = SystemFont.new()
		_display_font.font_names = PackedStringArray(["Bahnschrift", "Arial Narrow", "DejaVu Sans"])
		_display_font.font_weight = 650
	return _display_font


static func panel(fill := INTERIOR, border := METAL, pad := 10, radius := 3) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.border_width_top = 3
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(pad)
	style.shadow_color = Color("100c09a8")
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 3)
	return style


static func button_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = display_font()
	theme.default_font_size = 16
	theme.set_stylebox("normal", "Button", panel(Color("2d2822")))
	theme.set_stylebox("hover", "Button", panel(Color("45392a"), AMBER))
	theme.set_stylebox("pressed", "Button", panel(Color("5b4024"), AMBER))
	theme.set_stylebox("focus", "Button", panel(Color.TRANSPARENT, PALE, 0))
	theme.set_color("font_color", "Button", PALE)
	theme.set_color("font_hover_color", "Button", PALE)
	return theme


static func chamfer(r: Rect2, cut: float) -> PackedVector2Array:
	var x := r.position.x
	var y := r.position.y
	var e := r.end
	return PackedVector2Array(
		[
			Vector2(x + cut, y),
			Vector2(e.x - cut, y),
			Vector2(e.x, y + cut),
			Vector2(e.x, e.y - cut),
			Vector2(e.x - cut, e.y),
			Vector2(x + cut, e.y),
			Vector2(x, e.y - cut),
			Vector2(x, y + cut),
		]
	)


static func rivet(canvas: CanvasItem, at: Vector2, radius: float) -> void:
	canvas.draw_circle(at, radius + 1.0, INK, true, -1.0, true)
	canvas.draw_circle(at, radius, EDGE, true, -1.0, true)
	canvas.draw_line(at + Vector2(-1, 0.6), at + Vector2(1, -0.6), INK, 1.0)


static func weather_bevel(canvas: CanvasItem, rect: Rect2, cut: float) -> void:
	var bevel := chamfer(rect, cut)
	for i in [0, 1, 7]:
		canvas.draw_line(bevel[i], bevel[(i + 1) % 8], EDGE, 1.5, true)
	for i in [3, 4, 5]:
		canvas.draw_line(bevel[i], bevel[(i + 1) % 8], Color("32271c"), 2.0, true)
	# Chips sit on the frame, leaving panel text and icons untextured.
	for i in range(6, int(rect.size.x - cut * 2), 8):
		var seed_value := hash(Vector2i(i, int(rect.position.x)))
		var top := rect.position + Vector2(cut + i, 2 + posmod(seed_value, 2))
		var bottom := Vector2(top.x, rect.end.y - 3)
		canvas.draw_line(top, top + Vector2(2 + posmod(seed_value, 4), -1), Color("c7ae8380"), 1.0)
		canvas.draw_line(bottom, bottom + Vector2(2, 1), Color("b9753e95"), 1.0)
