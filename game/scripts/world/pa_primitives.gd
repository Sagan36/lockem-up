extends RefCounted

# Anti-aliased 2D procedural drawing primitives and deterministic noise helpers.

const INK := Color("211914")


static func blend_px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or col.a <= 0.0:
		return
	if col.a >= 0.999:
		img.set_pixel(x, y, col)
		return
	var dst := img.get_pixel(x, y)
	var out_a := col.a + dst.a * (1.0 - col.a)
	if out_a <= 0.0001:
		return
	var r := (col.r * col.a + dst.r * dst.a * (1.0 - col.a)) / out_a
	var g := (col.g * col.a + dst.g * dst.a * (1.0 - col.a)) / out_a
	var b := (col.b * col.a + dst.b * dst.a * (1.0 - col.a)) / out_a
	img.set_pixel(x, y, Color(r, g, b, out_a))


static func fill_rect(img: Image, rx: float, ry: float, rw: float, rh: float, col: Color) -> void:
	var x0 := maxi(0, int(floor(rx)))
	var y0 := maxi(0, int(floor(ry)))
	var x1 := mini(img.get_width() - 1, int(ceil(rx + rw)))
	var y1 := mini(img.get_height() - 1, int(ceil(ry + rh)))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var px := float(x) + 0.5
			var py := float(y) + 0.5
			if px >= rx and px <= rx + rw and py >= ry and py <= ry + rh:
				blend_px(img, x, y, col)


static func _blend_sdf(
	img: Image, x: int, y: int, dist: float, fill: Color, stroke: Color, stroke_w: float
) -> void:
	if stroke_w > 0.0 and stroke.a > 0.0:
		var outer_a := clampf(0.5 - (dist - stroke_w * 0.5), 0.0, 1.0)
		if outer_a <= 0.0:
			return
		var inner_a := clampf(0.5 - (dist + stroke_w * 0.5), 0.0, 1.0)
		if inner_a > 0.0 and fill.a > 0.0:
			blend_px(img, x, y, Color(fill.r, fill.g, fill.b, fill.a * inner_a))
		var ring_a := clampf(outer_a - inner_a, 0.0, 1.0)
		if ring_a > 0.0:
			blend_px(img, x, y, Color(stroke.r, stroke.g, stroke.b, stroke.a * ring_a))
	else:
		var a := clampf(0.5 - dist, 0.0, 1.0)
		if a > 0.0 and fill.a > 0.0:
			blend_px(img, x, y, Color(fill.r, fill.g, fill.b, fill.a * a))


static func fill_rrect(
	img: Image,
	rx: float,
	ry: float,
	rw: float,
	rh: float,
	rad: float,
	fill: Color,
	stroke := Color.TRANSPARENT,
	stroke_w := 0.0
) -> void:
	var cx := rx + rw * 0.5
	var cy := ry + rh * 0.5
	var hx := maxf(0.0, rw * 0.5 - rad)
	var hy := maxf(0.0, rh * 0.5 - rad)
	var pad := int(ceil(stroke_w + 2.0))
	var x0 := maxi(0, int(floor(rx)) - pad)
	var y0 := maxi(0, int(floor(ry)) - pad)
	var x1 := mini(img.get_width() - 1, int(ceil(rx + rw)) + pad)
	var y1 := mini(img.get_height() - 1, int(ceil(ry + rh)) + pad)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var px := absf((float(x) + 0.5) - cx) - hx
			var py := absf((float(y) + 0.5) - cy) - hy
			var dist := (
				Vector2(maxf(px, 0.0), maxf(py, 0.0)).length() + minf(maxf(px, py), 0.0) - rad
			)
			_blend_sdf(img, x, y, dist, fill, stroke, stroke_w)


static func fill_circle(
	img: Image,
	cx: float,
	cy: float,
	r: float,
	fill: Color,
	stroke := Color.TRANSPARENT,
	stroke_w := 0.0
) -> void:
	fill_rrect(img, cx - r, cy - r, r * 2.0, r * 2.0, r, fill, stroke, stroke_w)


static func fill_ellipse(
	img: Image,
	cx: float,
	cy: float,
	rx: float,
	ry: float,
	fill: Color,
	stroke := Color.TRANSPARENT,
	stroke_w := 0.0
) -> void:
	var pad := int(ceil(stroke_w + 2.0))
	var x0 := maxi(0, int(floor(cx - rx)) - pad)
	var y0 := maxi(0, int(floor(cy - ry)) - pad)
	var x1 := mini(img.get_width() - 1, int(ceil(cx + rx)) + pad)
	var y1 := mini(img.get_height() - 1, int(ceil(cy + ry)) + pad)
	var scale := minf(rx, ry)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var nx := ((float(x) + 0.5) - cx) / maxf(rx, 0.001)
			var ny := ((float(y) + 0.5) - cy) / maxf(ry, 0.001)
			var dist := (sqrt(nx * nx + ny * ny) - 1.0) * scale
			_blend_sdf(img, x, y, dist, fill, stroke, stroke_w)


static func draw_seg(img: Image, a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var ab := b - a
	var len_sq := maxf(ab.length_squared(), 0.0001)
	var r := width * 0.5
	var pad := int(ceil(r + 2.0))
	var x0 := maxi(0, int(floor(minf(a.x, b.x))) - pad)
	var y0 := maxi(0, int(floor(minf(a.y, b.y))) - pad)
	var x1 := mini(img.get_width() - 1, int(ceil(maxf(a.x, b.x))) + pad)
	var y1 := mini(img.get_height() - 1, int(ceil(maxf(a.y, b.y))) + pad)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
			var alpha := clampf(0.5 - (p.distance_to(a + ab * t) - r), 0.0, 1.0)
			if alpha > 0.0:
				blend_px(img, x, y, Color(col.r, col.g, col.b, col.a * alpha))


static func hash_2d(x: int, y: int, seed_val: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n >> 13) ^ n) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


static func smooth_noise(x: float, y: float, freq: float, seed_val: int) -> float:
	var fx := x * freq
	var fy := y * freq
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a := hash_2d(ix, iy, seed_val)
	var b := hash_2d(ix + 1, iy, seed_val)
	var c := hash_2d(ix, iy + 1, seed_val)
	var d := hash_2d(ix + 1, iy + 1, seed_val)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


static func tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


static func make_light_glow(sz: int) -> ImageTexture:
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var d := Vector2(float(x) + 0.5 - half, float(y) + 0.5 - half).length() / half
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.1) * 0.32
			img.set_pixel(x, y, Color(1.0, 0.55, 0.19, a))
	return tex(img)
