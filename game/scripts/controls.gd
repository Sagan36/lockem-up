extends RefCounted

# Both layouts are independent. Capture edges even if a tap begins and ends
# between two physics frames. Held actions are sampled at the simulation rate.
const NAV := "Navigator"
const SMUG := "Smuggler"
const HOLD_ONLY := ["left", "right", "up", "down", "crouch", "noise", "focus"]
const LAYOUT := {
	NAV:
	{
		KEY_A: "left",
		KEY_D: "right",
		KEY_W: "up",
		KEY_S: "down",
		KEY_CTRL: "crouch",
		KEY_Q: "crouch",
		KEY_V: "noise",
		KEY_E: "use",
		KEY_F: "focus",
		KEY_G: "drop",
		KEY_T: "cover",
		KEY_H: "repair",
		KEY_F3: "assist",
		KEY_C: "signal",
		KEY_M: "map",
		KEY_TAB: "cycle_slot",
		KEY_1: "Triangle",
		KEY_2: "Circle",
		KEY_3: "Square",
		KEY_4: "NOW",
		KEY_5: "slot_5",
		KEY_6: "slot_6",
	},
	SMUG:
	{
		KEY_KP_4: "left",
		KEY_KP_6: "right",
		KEY_KP_8: "up",
		KEY_KP_5: "down",
		KEY_LEFT: "left",
		KEY_RIGHT: "right",
		KEY_UP: "up",
		KEY_DOWN: "down",
		KEY_KP_PERIOD: "crouch",
		KEY_SHIFT: "crouch",
		KEY_U: "noise",
		KEY_KP_SUBTRACT: "noise",
		KEY_KP_0: "use",
		KEY_ENTER: "use",
		KEY_KP_ENTER: "use",
		KEY_KP_ADD: "signal",
		KEY_P: "signal",
		KEY_KP_1: "Triangle",
		KEY_KP_2: "Circle",
		KEY_KP_3: "Square",
		KEY_KP_9: "NOW",
		KEY_J: "Triangle",
		KEY_K: "Circle",
		KEY_L: "Square",
		KEY_I: "NOW",
	},
}
var down := {}
var taps := {NAV: [], SMUG: []}
var menu := ""


func clear() -> void:
	down.clear()
	taps = {NAV: [], SMUG: []}
	menu = ""


func handle(key: Key, pressed: bool, online_role := "") -> void:
	if not pressed:
		down.erase(key)
		return
	if down.has(key):
		return
	for layout: String in LAYOUT:
		if LAYOUT[layout].has(key):
			var action: String = LAYOUT[layout][key]
			var role: String = online_role if online_role else layout
			if online_role and action == "noise":
				return
			down[key] = [role, action]
			if action not in HOLD_ONLY:
				taps[role].append(action)
			return


func work_pointer(role: String, pressed: bool) -> void:
	if not pressed:
		down.erase("work_pointer")
	elif not down.has("work_pointer"):
		down["work_pointer"] = [role, "use"]
		taps[role].append("use")


func frame() -> Dictionary:
	var result := {NAV: {"held": [], "press": taps[NAV]}, SMUG: {"held": [], "press": taps[SMUG]}}
	for binding: Array in down.values():
		var action: String = binding[1]
		# Interact can be tapped or held. Menus and symbols only send a press.
		if action == "use" or action in HOLD_ONLY:
			var held: Array = result[binding[0]].held
			if action not in held:
				held.append(action)
	if menu != "":
		result["menu"] = menu
		menu = ""
	taps = {NAV: [], SMUG: []}
	return result
