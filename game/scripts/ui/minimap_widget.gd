extends Control

const Steel := preload("res://scripts/ui/industrial_ui.gd")

const INK := Steel.INK
const METAL_DARK := Color("302a23")
const METAL_MID := Steel.METAL
const METAL_HI := Steel.EDGE
const INTERIOR := Steel.INTERIOR
const AMBER := Color("f09c24")
const HAZARD := Color("c99224")
const CYAN := Color("3de6e6")
const PHASE_LABELS := {"roll_call":"CONTAGEM","free_time":"LIVRE","meal_call":"À MESA","meal_time":"ALMOÇO",
	"afternoon":"TARDE","recreation":"RECREIO","night_call":"CELAS","lockdown":"NOITE"}
const VIEW_TILES_W := 24.0
const VIEW_TILES_H := 20.0

var layout: Array = []
var routes: Array = []
var map_w := 0
var map_h := 0
var door_defs := {}
var door_tiles := {}
var base_tex: ImageTexture
var state := {}
var role := ""
var sector_title := "CELL BLOCK"
var anim_t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(218.0, 258.0)


func configure_map(map_layout: Array, doors_data: Dictionary, signs: Array = []) -> void:
	layout = map_layout
	routes = signs
	door_defs = doors_data
	map_h = layout.size()
	map_w = 0
	for line_var in layout:
		map_w = maxi(map_w, str(line_var).length())
	door_tiles.clear()
	if map_w <= 0 or map_h <= 0:
		return

	# Bake architectural blueprint floorplan ONCE (dark charcoal floor, crisp light-grey wall edges)
	var scale := 4
	var img := Image.create_empty(map_w * scale, map_h * scale, false, Image.FORMAT_RGBA8)
	var floor_c := Color("292520")
	var ext_c := Color("201c18")
	var wall_fill := Color("554a3e")
	var wall_edge := Color("b8a78d")
	var bar_c := Color("8a7b65")
	var furn_c := Color("3c352b")

	for z in map_h:
		var line := str(layout[z])
		for x in map_w:
			var mark := line[x] if x < line.length() else " "
			if doors_data.has(mark):
				var did := str(doors_data[mark].id)
				if not door_tiles.has(did):
					door_tiles[did] = []
				door_tiles[did].append(Vector2i(x, z))

			var is_wall := mark == "#"
			var col := floor_c
			if is_wall:
				col = wall_fill
			elif mark in ["~", " "]:
				col = ext_c
			elif mark in ["|", "="]:
				col = bar_c
			elif mark in ["X", "F", "U", "T", "K", "L", "O", "Q"]:
				col = furn_c

			for dy in scale:
				for dx in scale:
					var px := col
					if is_wall:
						var edge := false
						if dy == 0 and z > 0 and (x >= str(layout[z - 1]).length() or str(layout[z - 1])[x] != "#"):
							edge = true
						elif dy == scale - 1 and z + 1 < map_h and (x >= str(layout[z + 1]).length() or str(layout[z + 1])[x] != "#"):
							edge = true
						elif dx == 0 and x > 0 and line[x - 1] != "#":
							edge = true
						elif dx == scale - 1 and x + 1 < line.length() and line[x + 1] != "#":
							edge = true
						if edge:
							px = wall_edge
					img.set_pixel(x * scale + dx, z * scale + dy, px)
	base_tex = ImageTexture.create_from_image(img)
	queue_redraw()


func update_state(next_state: Dictionary, player_role: String, sec_name: String) -> void:
	state = next_state
	role = player_role
	sector_title = sec_name.to_upper()
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	anim_t += delta


func _draw() -> void:
	var font := Steel.display_font()
	var w := size.x
	var oct_h := 208.0
	var outer := Rect2(4.0, 8.0, w - 8.0, oct_h)
	var chamfer := 32.0

	# 1. Drop shadow + Heavy riveted gunmetal octagon housing
	var sh_poly := Steel.chamfer(Rect2(outer.position + Vector2(0.0, 5.0), outer.size), chamfer)
	draw_colored_polygon(sh_poly, Color(0.0, 0.0, 0.0, 0.52))

	var outer_poly := Steel.chamfer(outer, chamfer)
	draw_colored_polygon(outer_poly, METAL_MID)
	var inner_frame := Steel.chamfer(outer.grow(-7.0), chamfer - 4.0)
	draw_colored_polygon(inner_frame, METAL_DARK)
	var screen_poly := Steel.chamfer(outer.grow(-11.0), chamfer - 6.0)
	draw_colored_polygon(screen_poly, INTERIOR)

	# Crisp comic-ink outlines & metallic highlight bevels
	var close_outer := outer_poly.duplicate()
	close_outer.append(outer_poly[0])
	draw_polyline(close_outer, INK, 3.0)
	Steel.weather_bevel(self, outer, chamfer)
	var close_screen := screen_poly.duplicate()
	close_screen.append(screen_poly[0])
	draw_polyline(close_screen, Steel.EDGE, 1.6)

	# 8 bolted steel rivets at the chamfer corners
	for pt in [
		Vector2(outer.position.x + chamfer + 4.0, outer.position.y + 4.5),
		Vector2(outer.end.x - chamfer - 4.0, outer.position.y + 4.5),
		Vector2(outer.end.x - 4.5, outer.position.y + chamfer + 4.0),
		Vector2(outer.end.x - 4.5, outer.end.y - chamfer - 4.0),
		Vector2(outer.end.x - chamfer - 4.0, outer.end.y - 4.5),
		Vector2(outer.position.x + chamfer + 4.0, outer.end.y - 4.5),
		Vector2(outer.position.x + 4.5, outer.end.y - chamfer - 4.0),
		Vector2(outer.position.x + 4.5, outer.position.y + chamfer + 4.0),
	]:
		Steel.rivet(self, pt, 2.2)

	# 2. Top-Center Amber Beacon Lamp Notch (exact match to mockup!)
	var heat: Dictionary = state.get("heat", {})
	var heat_lvl := int(heat.get("level", 1))
	var blackout := bool(state.get("power", {}).get("blackout", false))
	var notch := Rect2(w * 0.5 - 24.0, 2.0, 48.0, 12.0)
	draw_rect(notch.grow(1.5), INK)
	draw_rect(notch, METAL_MID)
	var lamp_col := Color("4cc9f0") if blackout else (Color("ff4438") if heat_lvl >= 4 else AMBER)
	var lamp := Rect2(w * 0.5 - 14.0, 5.0, 28.0, 6.0)
	draw_rect(lamp.grow(1.0), INK)
	draw_rect(lamp, lamp_col)
	draw_rect(Rect2(lamp.position.x + 2.0, lamp.position.y + 1.0, lamp.size.x - 4.0, 2.0), Color(1.0, 0.96, 0.80, 0.72))

	# 3. Blueprint Map Viewport inside the octagon
	var map_rect := Rect2(outer.position.x + 22.0, outer.position.y + 20.0, outer.size.x - 44.0, outer.size.y - 54.0)
	if base_tex and map_w > 0 and map_h > 0:
		var pos_arr: Array = state.get("position", [18.0, 12.0])
		var px := float(pos_arr[0]) if pos_arr.size() >= 2 else 18.0
		var pz := float(pos_arr[1]) if pos_arr.size() >= 2 else 12.0
		var cam_x := clampf(px - VIEW_TILES_W * 0.5, 0.0, maxf(0.0, float(map_w) - VIEW_TILES_W))
		var cam_z := clampf(pz - VIEW_TILES_H * 0.5, 0.0, maxf(0.0, float(map_h) - VIEW_TILES_H))
		var view_w := minf(VIEW_TILES_W, float(map_w))
		var view_h := minf(VIEW_TILES_H, float(map_h))
		var src := Rect2(cam_x * 4.0, cam_z * 4.0, view_w * 4.0, view_h * 4.0)
		draw_texture_rect_region(base_tex, map_rect, src)

		var sx := map_rect.size.x / view_w
		var sz := map_rect.size.y / view_h
		var to_mini := func(wx: float, wz: float) -> Vector2:
			return Vector2(map_rect.position.x + (wx - cam_x) * sx, map_rect.position.y + (wz - cam_z) * sz)

		# Closed doors in subtle rust-red, open doors clear
		var open_doors: Array = state.get("doors", [])
		for did_var in door_tiles:
			var did := str(did_var)
			if did in open_doors:
				continue
			for cell: Vector2i in door_tiles[did]:
				var p: Vector2 = to_mini.call(float(cell.x), float(cell.y))
				if map_rect.intersects(Rect2(p, Vector2(sx, sz))):
					draw_rect(map_rect.intersection(Rect2(p, Vector2(sx, sz))), Color("c94a3c"))

		# Guards (subtle slate-blue dots; red when chasing)
		var guards: Dictionary = state.get("guards", {})
		for gid in guards:
			var g: Dictionary = guards[gid]
			var gp: Array = g.get("pos", [])
			if gp.size() < 2:
				continue
			var mp: Vector2 = to_mini.call(float(gp[0]), float(gp[1]))
			if not map_rect.grow(-4.0).has_point(mp):
				continue
			var gst := str(g.get("state", "patrol"))
			var gcol := Color("ff4c42") if gst in ["investigating", "frisking"] else Color("6fa8dc")
			draw_circle(mp, 3.2, INK)
			draw_circle(mp, 2.2, gcol)

		var lower: Dictionary = state.get("foundations", {})
		var pit := Rect2(to_mini.call(39, 50), Vector2(21 * sx, 15 * sz))
		if lower.is_empty():
			for entry: Array in routes:
				var at: Vector2 = to_mini.call(entry[0],entry[1])
				if map_rect.grow(-5).has_point(at):
					preload("res://scripts/world/wing_details.gd").sign(self, at, entry, true)
			if pit.intersects(map_rect):
				draw_rect(map_rect.intersection(pit), INTERIOR)
		else:
			draw_rect(map_rect, INTERIOR)
			for z in range(50,65):
				for x in range(39,60):
					if layout[z][x] == "#":
						continue
					var tile := Rect2(to_mini.call(x,z), Vector2(sx,sz))
					if tile.intersects(map_rect):
						draw_rect(map_rect.intersection(tile), METAL_HI)
			for block: Array in lower.tiles:
				var rock: Vector2 = to_mini.call(block[0]+.5,block[1]+.5)
				if map_rect.grow(-4).has_point(rock):
					draw_circle(rock, 3.5, Color("c9482d"))
			for key in ["lower_entry","chute","lower_exit"]:
				var point: Vector2 = to_mini.call(lower[key][0],lower[key][1])
				if map_rect.grow(-5).has_point(point):
					_draw_diamond(point, 4, AMBER)

		# Orange Diamond ◇ for Partner (when visible) or Tunnel landmark
		if state.has("partner"):
			var pp: Array = state.get("partner", [])
			if pp.size() >= 2:
				var pmp: Vector2 = to_mini.call(float(pp[0]), float(pp[1]))
				var clamped := Vector2(
					clampf(pmp.x, map_rect.position.x + 8.0, map_rect.end.x - 8.0),
					clampf(pmp.y, map_rect.position.y + 8.0, map_rect.end.y - 8.0)
				)
				_draw_diamond(clamped, 6.0, AMBER)

		# Cyan Player Chevron ▶ (exact match to mockup!)
		var lmp: Vector2 = to_mini.call(px, pz)
		_draw_chevron(lmp, CYAN if role == "Navigator" else Color("ffaa33"), 6.2)

	# 4. Crisp North Compass Indicator ("N ▲") at top center of radar
	var nx := w * 0.5
	var ny := outer.position.y + 22.0
	draw_string(font, Vector2(nx - 10.0, ny + 4.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 20.0, 11, Steel.PALE)
	draw_colored_polygon(PackedVector2Array([
		Vector2(nx, ny + 7.0), Vector2(nx - 4.0, ny + 14.0), Vector2(nx + 4.0, ny + 14.0),
	]), Steel.PALE)

	# 5. Bottom Hazard-Striped Sector Nameplate ("/// CELL BLOCK ///")
	var plate := Rect2(outer.position.x + chamfer + 2.0, outer.end.y - 26.0, outer.size.x - (chamfer + 2.0) * 2.0, 20.0)
	draw_rect(plate.grow(1.0), INK)
	draw_rect(plate, Color("1f2220"))
	# Diagonal amber hazard stripes left & right
	for side in [-1, 1]:
		var base_x := (plate.position.x + 4.0) if side == -1 else (plate.end.x - 24.0)
		for k in 3:
			var sx0 := base_x + float(k) * 7.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(sx0 + 3.0, plate.position.y + 3.0),
				Vector2(sx0 + 7.0, plate.position.y + 3.0),
				Vector2(sx0 + 4.0, plate.end.y - 3.0),
				Vector2(sx0, plate.end.y - 3.0),
			]), HAZARD)
	draw_string(font, Vector2(plate.position.x + 24.0, plate.position.y + 14.0), sector_title, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x - 48.0, 11, Steel.PALE)

	# 6. Whisper-compact Clock + Phase + 5-star strip right under the octagon
	var routine: Dictionary = state.get("routine", {})
	var clock_str := str(routine.get("clock", "08:00"))
	var phase := str(routine.get("phase", "free_time"))
	var access := str(routine.get("access", "allowed"))
	var sub_r := Rect2(outer.position.x + 14.0, outer.end.y + 4.0, outer.size.x - 28.0, 18.0)
	draw_rect(sub_r.grow(1.0), INK)
	draw_rect(sub_r, Steel.INTERIOR)
	var acc_col := Color("ff665c") if access == "restricted" else (Color("f0b442") if access == "tolerated" else Color("98b8a8"))
	draw_string(font, Vector2(sub_r.position.x + 6.0, sub_r.position.y + 13.0), "%s · %s" % [clock_str, PHASE_LABELS.get(phase, "FREE")], HORIZONTAL_ALIGNMENT_LEFT, 96.0, 10, acc_col)
	var access_row := Rect2(sub_r.position + Vector2(0, 19), sub_r.size)
	draw_rect(access_row, Steel.INTERIOR)
	var remaining := maxi(0, ceili(float(routine.get("remaining", 0.0))))
	var status: String = {"restricted":"RESTRITO", "allowed":"LIVRE", "tolerated":"ATENÇÃO"}.get(access, access)
	var next := {"roll_call":"MANHÃ", "free_time":"CHAMADA", "meal_call":"ALMOÇO", "meal_time":"TARDE",
		"afternoon":"RECREIO", "recreation":"RECOLHER", "night_call":"NOITE", "lockdown":"CONTAGEM"}
	if remaining <= 10 and phase in ["meal_call", "night_call"]:
		acc_col = Color("ff8356")
	var access_text := "%s · %ds → %s" % [status, remaining, next.get(phase, "")]
	draw_string(font, access_row.position + Vector2(6, 13), access_text, HORIZONTAL_ALIGNMENT_LEFT, access_row.size.x - 42, 10, acc_col)
	draw_string(font, access_row.position + Vector2(access_row.size.x - 35, 13), "L%d" % int(state.get("layer", 1)), HORIZONTAL_ALIGNMENT_RIGHT, 29, 10, Steel.DIM)
	# 5 compact security pips on right
	for i in 5:
		var lit := i < heat_lvl
		var sc := Color("ff4c42") if (lit and heat_lvl >= 4) else (AMBER if lit else Color("303538"))
		draw_circle(Vector2(sub_r.end.x - 54.0 + float(i) * 11.0, sub_r.position.y + 9.0), 3.4, sc)


func _draw_chevron(center: Vector2, col: Color, r: float) -> void:
	var pts := PackedVector2Array([
		center + Vector2(r, 0.0),
		center + Vector2(-r * 0.75, -r * 0.78),
		center + Vector2(-r * 0.35, 0.0),
		center + Vector2(-r * 0.75, r * 0.78),
	])
	var bg := PackedVector2Array()
	for p in pts:
		bg.append(center + (p - center) * 1.32)
	draw_colored_polygon(bg, INK)
	draw_colored_polygon(pts, col)


func _draw_diamond(center: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, -r), center + Vector2(r, 0.0),
		center + Vector2(0.0, r), center + Vector2(-r, 0.0),
		center + Vector2(0.0, -r),
	])
	draw_polyline(pts, INK, 4.2)
	draw_polyline(pts, col, 2.2)
