extends RefCounted

# Body silhouettes use the same feet origin in every direction and frame.
const PROFILES := {
	"Scholar": ["b66b31", "714429", "96664a", "241b15", "glasses"],
	"Veteran": ["cd732b", "7f412a", "be956c", "83786b", "bald"],
	"Navigator": ["b86c40", "744126", "c39975", "46332a", "ragged"],
	"Smuggler": ["cb864a", "86512b", "987052", "30251e", "crop"],
	"Guard": ["53534e", "30312e", "b98b68", "302923", "cap"],
	"Prisoner": ["b27649", "724929", "ab815d", "493428", "crop"],
	"InmateGray": ["a87b50", "704e32", "c39d78", "8f8170", "ragged"],
	"InmateCrop": ["b86e43", "744126", "91654b", "30251e", "bald"],
	"Athlete": ["ae7140", "6e442c", "90664f", "31251d", "crop"],
	"Hustler": ["b38453", "725237", "bd8c64", "382a22", "ragged"],
	"Brawler": ["a76337", "633b27", "9e795b", "2e231e", "bald"],
	"Bookworm": ["a87b50", "704e32", "c39d78", "8f8170", "glasses"],
	"Cook": ["b3a289", "70604f", "ac7852", "3e2e22", "cook"],
}
const WALK_FRAMES := 16
const ACTIONS := [
	"mining", "eating", "workshop", "kitchen", "carry", "boxing", "gardening", "library", "gym"
]
static var actions := {}


static func action_pose(
	kind: String, action: String, step: int, frame: int, facing := "front"
) -> Texture2D:
	var key := "%s/%s/%d/%d/%s" % [kind, action, step, frame, facing]
	if not actions.has(key):
		var img := Image.new()
		img.load_svg_from_string(_pose(PROFILES[kind], facing, frame, action, step / 11.0), 2)
		actions[key] = ImageTexture.create_from_image(img)
	return actions[key]


static func _hands(action: String, t: float, skin: String, shirt: String) -> String:
	var a := Vector2(17, 48)
	var b := Vector2(47, 48)
	var tool := ""
	match action:
		"mining", "workshop":
			var angle := lerpf(-1.3, .7, t)
			var dir := Vector2.RIGHT.rotated(angle)
			a = Vector2(26, 45) + dir * 4
			b = a + dir * 12
			var tip := a + dir * 32
			tool = _limb(a - dir * 5, tip, 3, "ae7234")
			var length := 9 if action == "mining" else 6
			tool += _limb(
				tip - dir.orthogonal() * length,
				tip + dir.orthogonal() * length,
				3 if action == "mining" else 7,
				"b8b2a1"
			)
		"eating", "kitchen":
			a = Vector2(24, 46)
			b = Vector2(39, 44).lerp(Vector2(43, 30), t)
			tool = _path("M20 42 H40 Q38 54 24 50Z", "d7bb8e")
			tool += _limb(b, b + Vector2(-8, -3), 1.6, "c7c4aa")
		"boxing":
			a = Vector2(20, 29 + t * 7)
			b = Vector2(43 + 13 * t, 34 - t * 8)
		"carry":
			a = Vector2(17, 47)
			b = Vector2(47, 47)
			tool = (
				_path("M2 42 L61 40 L62 49 L2 51Z", "b17842")
				+ _path("M5 45 L36 44 M25 48 L58 45", "", 0.8)
			)
		"library":
			tool = _path("M17 37 L32 40 L47 36 L47 50 L32 54 L17 51Z", "ead3a1")
			tool += _path("M32 40 V53 M21 42 L29 44 M35 43 L44 41", "", 0.8)
		"gym":
			a = Vector2(13, 44 - t * 23)
			b = Vector2(51, a.y)
			tool = _limb(a - Vector2(7, 0), b + Vector2(7, 0), 3, "a79681")
			for x in [6, 58]:
				tool += _limb(Vector2(x, a.y - 7), Vector2(x, a.y + 7), 6, "403d38")
		"gardening":
			a = Vector2(23, 47)
			b = Vector2(44, 40 + t * 6)
			tool = _path("M20 40 H42 V53 H20Z M41 46 L58 39 L58 44 L42 53Z", "567770")
	var arms := ""
	for i in 2:
		var hand := a if i == 0 else b
		var shoulder := Vector2(18 if i == 0 else 46, 33)
		var elbow := Vector2(12 if i == 0 else 52, clampf(hand.y + 5, 35, 48))
		arms += _limb(shoulder, elbow, 9, shirt) + _limb(elbow, hand, 6, skin)
		tool += _limb(
			hand,
			hand + Vector2(0, 1),
			9 if action == "boxing" else 6,
			"9b3b22" if action == "boxing" else skin
		)
	return arms + tool


static func make_set(kind: String) -> Dictionary:
	var frames := {}
	for facing in ["front", "side", "back"]:
		var poses: Array[ImageTexture] = []
		for frame in WALK_FRAMES + 1:
			var image := Image.new()
			image.load_svg_from_string(_pose(PROFILES[kind], facing, frame), 2.0)
			poses.append(ImageTexture.create_from_image(image))
		frames[facing] = poses
	return frames


static func _path(shape: String, color: String, width := 1.8) -> String:
	return (
		'<path d="%s" fill="%s" stroke="#251b16" stroke-width="%s"/>'
		% [
			shape,
			"none" if color.is_empty() else "#" + color,
			width,
		]
	)


static func _limb(a: Vector2, b: Vector2, width: float, color: String) -> String:
	var line := 'd="M%.2f %.2f L%.2f %.2f"' % [a.x, a.y, b.x, b.y]
	return (
		'<path %s stroke="#201711" stroke-width="%s"/><path %s stroke="#%s" stroke-width="%s"/>'
		% [
			line,
			width + 3.2,
			line,
			color,
			width,
		]
	)


static func _leg(
	hip: Vector2, phase: float, walking: bool, side: bool, back: bool, color: String
) -> String:
	# Stance travels backwards at floor speed. The returning foot clears the floor.
	var reach := cos(phase) if walking else 0.0
	var lift := maxf(0.0, -sin(phase)) if walking else 0.0
	var ankle := hip + Vector2(0, 25)
	if side:
		ankle += Vector2(reach * 14.0, -lift * 8.0)
	else:
		ankle.y += reach * (-4.0 if back else 4.0) - lift * 6.0
	var knee := hip.lerp(ankle, 0.48)
	knee += Vector2(3.0 + lift * 7.0, -lift * 3.0) if side else Vector2(0, -lift * 3.0)
	var leg := _limb(hip, knee, 12, color) + _limb(knee, ankle, 10, color)
	leg += _path("M%.1f %.1f l7 -1" % [knee.x - 4, knee.y], "", 1.1)
	leg += (
		'<g transform="translate(%s %s) rotate(%s)">' % [ankle.x, ankle.y, lift * 24 if side else 0]
	)
	var boot := (
		"M-5 -2 L4 -3 L11 1 Q13 6 8 6 L-5 5Z"
		if side
		else "M-6 -2 L5 -2 Q9 5 4 6 L-5 6 Q-8 4 -6 -2Z"
	)
	leg += _path(boot, "40342a")
	leg += _path("M-4 3 L5 3", "", 1.2)
	return leg + "</g>"


# Seen head-on, swing changes the projected arm length, not its angle across the hips.
static func _vertical_arm(left: bool, reach: float, shirt: String, skin: String) -> String:
	var arm := '<g transform="translate(64 0) scale(-1 1)">' if left else "<g>"
	arm += '<g transform="translate(0 39) scale(1 %s) translate(0 -39)">' % (1.0 + reach * 0.21)
	arm += _path("M46 37 L54 37 L56 48 L55 56 Q51 61 48 56 L48 50 L46 45Z", skin)
	arm += _path("M48 51 L51 50 M52 54 L52 57", "", 0.9)
	arm += "</g>"
	arm += _path("M43 28 Q50 27 53 34 L56 41 Q51 45 45 43 L42 36Z", shirt)
	arm += _path("M45 40 Q49 42 54 39", "", 1.1)
	return arm + "</g>"


static func _arm(side: int, stride: int, shirt: String, skin: String) -> String:
	var arm := '<g transform="scale(%d 1) rotate(%d 43 33)">' % [side, stride * 2]
	arm += _path("M40 28 Q48 26 52 35 L52 44 L48 50 L45 58 Q42 62 38 58 L39 53 L43 42Z", skin)
	arm += _path("M39 27 Q47 26 51 31 L54 41 Q51 45 43 44 L39 38Z", shirt)
	arm += _path("M45 42 L51 42 M42 55 L40 58", "", 0.9)
	return arm + "</g>"


static func _pose(profile: Array, facing: String, frame: int, action := "", t := 0.0) -> String:
	var shirt: String = profile[0]
	var shade: String = profile[1]
	var skin: String = profile[2]
	var hair: String = profile[3]
	var style: String = profile[4]
	var side := facing == "side"
	var back := facing == "back"
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="84" viewBox="0 0 64 84"><g stroke-linecap="round" stroke-linejoin="round">'
	var walking := frame > 0
	var phase := TAU * float(frame - 1) / WALK_FRAMES
	var stride := roundi(cos(phase) * 16.0) if walking else 0
	var bob := -2.4 * pow(sin(phase), 2) if walking else 0.0
	if action in ["mining", "workshop", "boxing"]:
		bob = t * 3.2
	var far_leg := _leg(Vector2(30 if side else 24, 47), phase + PI, walking, side, back, shade)
	var near_leg := _leg(Vector2(34 if side else 40, 47), phase, walking, side, back, shirt)
	svg += far_leg + near_leg if side or stride >= 0 else near_leg + far_leg
	svg += '<g transform="translate(0 %s)">' % bob
	if back and action == "carry":
		svg += _hands(action, t, skin, shirt)
	if side and action.is_empty():
		svg += '<g transform="translate(75 0)">' + _arm(-1, stride, shade, skin) + "</g>"
	if side:
		svg += '<g transform="translate(6 0) scale(.8 1)">'
	svg += _path("M23 27 L29 23 L38 24 L46 29 L48 38 L44 52 Q31 57 19 51 L17 36Z", shirt)
	svg += _path("M21 36 L26 43 L26 49 L41 50 L46 43 L44 51 Q31 57 19 51Z", shade, 0.0)
	svg += _path("M19 48 Q32 53 45 48", "", 1.3)
	svg += _path("M20 31 L24 29 L23 39 L26 48 L21 46Z M35 46 L43 42 L40 48Z", shade, 0)
	svg += _path("M27 48 L35 47 M28 42 L30 42 M38 29 L42 32", "", .7)
	if back:
		svg += _path("M23 32 L41 33 L40 39 L24 38Z", "c8ad83", 0.6)
	else:
		svg += _path("M27 27 L33 35 L39 27 L34 24Z", "b9a489", 1.1)
		svg += _path("M25 25 L20 30 L28 37 L32 33Z M38 25 L45 31 L37 37 L33 33Z", shirt, 1.2)
		svg += _path("M33 35 L31 50 M22 40 L27 41 L27 45 L22 44Z M37 40 L43 39", "", 0.85)
		if style == "cap":
			svg += _path("M39 37 L44 37 L43 42 L40 43Z M30 49 L36 49 L36 53 L30 53Z", "b88c4e", 0.9)
		elif style == "cook":
			svg += _path("M26 34 L38 34 L43 50 Q35 57 24 53Z", "bca78b", 1.1)
	if side:
		svg += "</g>"
	if side and action.is_empty():
		svg += '<g transform="translate(-10 0)">' + _arm(1, stride, shirt, skin) + "</g>"
	elif action.is_empty():
		var swing := float(stride) / 16.0
		svg += _vertical_arm(true, swing, shirt if swing >= 0 else shade, skin)
		svg += _vertical_arm(false, -swing, shirt if swing <= 0 else shade, skin)
	if side:
		svg += '<g transform="translate(5 0)">'
	var face := "M21 14 Q21 6 34 6 Q45 7 45 20 L44 25 Q41 32 33 32 Q25 31 22 24Z"
	if side:
		face = "M21 14 Q23 6 34 6 Q41 7 43 17 L48 23 L44 25 L43 29 L39 32 Q30 33 25 26Z"
	svg += _path(face, skin)
	svg += _path("M24 24 Q30 29 40 27 L37 31 Q29 33 24 24Z", "7f553b", 0.0)
	if back:
		svg += _path("M21 16 Q21 6 32 5 Q46 5 46 18 L43 25 L37 30 L27 27Z", hair)
	else:
		svg += _path("M36 19 L41 19 M37 22 L41 21 M37 27 L41 27", "", 1.1)
		if not side:
			svg += _path("M25 19 L30 19 M26 22 L29 22 M33 22 L32 26 L35 26", "", 0.9)
	if not back:
		svg += _path("M37 18 Q40 17 42 19 M37 21 L40 21 M32 28 L37 28", "", 1.0)
		svg += _path("M36 21 Q39 19 42 21 Q39 24 36 21Z", "f1d8ae", .6)
		svg += _path("M39 21 L40 21", "", 2.)
		if not side:
			svg += _path("M25 21 Q28 19 31 21 Q29 24 25 21Z", "f1d8ae", .6)
			svg += _path("M28 21 L29 21", "", 2.)
		if style in ["bald", "ragged"]:
			svg += _path("M25 24 L31 28 L39 29 L44 25 L41 31 L32 33 L27 30Z", hair, .7)
		if style in ["cap", "cook"]:
			svg += _path("M31 27 Q34 23 37 25 Q40 23 44 27 L38 26 L36 27Z", hair, .8)
	if style == "cap":
		svg += _path("M18 14 L21 8 L36 4 L47 9 L49 14 L43 19 L23 19Z", "464541")
		if not back:
			svg += _path("M23 16 Q37 14 49 17 L46 21 Q33 23 23 19Z", "2a2926")
			svg += _path("M35 10 L40 10 L39 14 L36 15Z", "c29859", 0.8)
	elif style == "cook":
		svg += _path("M20 17 L19 11 Q15 6 23 4 Q27 -1 36 4 Q49 3 47 12 L45 17Z", "c5ae89")
	elif style == "ragged":
		svg += _path(
			"M21 22 L18 17 L16 14 L20 11 L18 7 L25 7 L28 3 L33 6 L39 3 L40 8 L45 9 L46 15 L43 17 L39 13 L34 17 L31 13 L25 20 L23 26Z",
			hair
		)
	elif style != "bald":
		svg += _path(
			"M21 22 L19 16 Q17 7 29 5 Q41 3 46 12 L44 16 L40 13 L35 16 L30 13 L24 22Z", hair
		)
	if style == "crop":
		svg += _path("M22 14 Q25 4 38 7 L43 11 L36 10 L32 13 L30 10Z", "604231", .6)
	if style == "ragged":
		svg += _path("M21 13 L26 9 L30 10 M31 8 L36 11 L39 8 M24 16 L29 13", "", .8)
	if style == "glasses" and not back:
		svg += _path(
			"M24 19 L31 19 L30 24 L26 24Z M35 19 L43 19 L41 24 L36 24Z M31 20 L35 20", "", 1.3
		)
	if side:
		svg += "</g>"
	if side and action == "carry":
		svg += _limb(Vector2(33, 34), Vector2(29, 46), 9, shirt)
		svg += _limb(Vector2(29, 46), Vector2(50, 45), 7, skin)
		svg += _path("M45 32 L55 28 L61 55 L52 57Z", "ae743e")
		svg += _limb(Vector2(50, 45), Vector2(55, 44), 5, skin)
	elif not action.is_empty() and not back:
		svg += _hands(action, t, skin, shirt)
	return svg + "</g></g></svg>"
