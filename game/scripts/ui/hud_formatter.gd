extends RefCounted

# Pure formatting helpers for HUD objectives, contact badges, action hints, and atmosphere shaders.

const ICONS := {"Triangle": "△", "Circle": "○", "Square": "□"}
const PHASE_NAMES := {
	"meal_call": "TO MESS HALL",
	"night_call": "TO CELLS",
	"afternoon": "AFTERNOON",
	"free_time": "FREE TIME",
	"meal_time": "MEAL TIME",
	"lockdown": "LOCKDOWN",
}
const ACCESS_NAMES := {
	"allowed": "ALLOWED",
	"tolerated": "TOLERATED",
	"restricted": "RESTRICTED",
}


static func symbol_caption(symbol: String) -> String:
	return "%s %s" % [ICONS[symbol], symbol] if ICONS.has(symbol) else symbol


static func format_clue_sequence(hud: Dictionary) -> String:
	var seq: Array = hud.get("clue_sequence", [])
	if not seq.is_empty():
		var parts := PackedStringArray()
		for sym_var in seq:
			parts.append(symbol_caption(str(sym_var)))
		return " → ".join(parts)
	var clue_str := str(hud.get("clue", ""))
	if clue_str.is_empty():
		return ""
	if clue_str.contains("→"):
		var parts := PackedStringArray()
		for piece in clue_str.split("→"):
			parts.append(symbol_caption(piece.strip_edges()))
		return " → ".join(parts)
	return symbol_caption(clue_str)


static func format_panel_slots(hud: Dictionary) -> String:
	var length := maxi(1, int(hud.get("panel_length", 3)))
	var entered: Array = hud.get("panel_entered", [])
	var slots := PackedStringArray()
	for i in length:
		if i < entered.size():
			var sym := str(entered[i])
			slots.append(str(ICONS.get(sym, sym)))
		else:
			slots.append("_")
	return " ".join(slots)


static func build_contact_line(view: Dictionary, hud: Dictionary) -> String:
	var parts := PackedStringArray()
	var partner_in_sight := bool(view.get("partner_in_sight", view.has("partner")))
	if partner_in_sight:
		parts.append("Partner in sight · Signals clear")
	elif not view.reunited:
		parts.append("Partner out of sight · Move to bars")
	else:
		parts.append("Partner out of sight")
	if bool(hud.get("crouching", false)):
		parts.append("Crouched")
	if bool(hud.get("masked", false)):
		parts.append("Sound masked")
	if bool(hud.get("focusing", false)):
		parts.append("Patrol read active")
	if bool(hud.get("frisked", false)):
		parts.append("BEING FRISKED!")
	if float(hud.get("strength", 0.0)) > 0.0:
		parts.append("+STRENGTH %ds" % int(ceil(float(hud.get("strength", 0.0)))))
	if float(hud.get("meal_alibi", 0.0)) > 0.0:
		parts.append("MEAL ALIBI %ds" % int(ceil(float(hud.get("meal_alibi", 0.0)))))
	if bool(view.get("brawl", {}).get("active", false)):
		parts.append("CANTEEN BRAWL!")
	var power: Dictionary = view.get("power", {})
	if bool(power.get("blackout", false)):
		parts.append("BLACKOUT %ds" % int(ceil(float(power.get("remaining", 0.0)))))
	if int(view.get("captures", 0)) > 0:
		parts.append("Captures: %d" % int(view.get("captures", 0)))
	return "  ·  ".join(parts)


static func build_objective(
	view: Dictionary, hud: Dictionary, role: String, sector: Dictionary
) -> String:
	var cur_mode := str(view.get("mode", "play"))
	if cur_mode == "won":
		return "Escaped together! Press R to play again"
	if cur_mode == "paused":
		return "Game paused · press Esc to resume"
	var server_objective := str(hud.get("objective", ""))
	if not server_objective.is_empty():
		return server_objective
	var tunnel: Dictionary = view.get("tunnel", {})
	var boat: Dictionary = view.get("boat", {})
	var boat_boarded: Array = boat.get("boarded", [])
	var tun_ready: Array = tunnel.get("ready", [])
	if bool(boat.get("repaired", false)) and role in boat_boarded:
		return "On board the boat · wait for your partner (%d/2)" % boat_boarded.size()
	if bool(tunnel.get("open", false)) and role in tun_ready:
		return "Wait for your partner at the coastal tunnel exit (%d/2)" % tun_ready.size()
	if bool(boat.get("repaired", false)):
		return "Boat repaired! Both players board at the dock to escape"
	if bool(tunnel.get("open", false)):
		return "Tunnel open! Crawl through the cell hole to escape together"
	if bool(boat.get("timber_delivered", false)) and view.sector in ["dock", "coast"]:
		return "Align timber plank at the boat & test at the Dock Lever"
	if hud.in_cell and not view.reunited:
		return "Leave your cell"
	if int(tunnel.get("stage", 0)) > 0:
		return (
			"Finish digging the cell tunnel (%d/%d) with a digging tool"
			% [int(tunnel.get("stage", 0)), int(tunnel.get("stages", 3))]
		)
	if view.reunited:
		return sector.guide
	if view.sector == "corridor":
		return "Wait for your partner at the courtyard gate"
	if "A" in view.doors:
		return "Meet in the lower corridor"
	if bool(view.get("partner_in_sight", view.has("partner"))):
		return "Relay the 3 symbols to unlock the corridor"
	return "Find your partner at the gallery bars"


static func _append_panel_and_access_hints(
	hints: PackedStringArray,
	view: Dictionary,
	hud: Dictionary,
	navigator: bool,
	block: Node,
	phase: String
) -> void:
	var prompt := str(hud.get("prompt", ""))
	if not prompt.is_empty():
		hints.append(prompt)
	if not navigator and view.sector == "cell_block" and not view.reunited:
		var pstate := str(hud.get("panel", "idle"))
		var plen := maxi(1, int(hud.get("panel_length", 3)))
		var pprog := int(hud.get("panel_progress", 0))
		if (
			not bool(hud.get("panel_repaired", true))
			and bool(hud.get("near_panel", false))
			and prompt.is_empty()
		):
			hints.append("Panel wiring severed · needs Copper Wire from West Gallery")
		elif pstate == "active":
			hints.append(
				(
					"Panel  %s  (%d/%d)  ·  Enter 1 △   2 ○   3 □"
					% [format_panel_slots(hud), pprog, plen]
				)
			)
		elif pstate == "error":
			hints.append(
				(
					"Panel  %s  (%d/%d)  ·  Wrong symbol · sequence reset"
					% [format_panel_slots(hud), pprog, plen]
				)
			)
		elif pstate == "accepted":
			hints.append("Accepted · corridor gates open")
	var inspection := str(hud.get("inspection", ""))
	var access := str(hud.get("access", ""))
	if not inspection.is_empty():
		var point: Dictionary = block.points[inspection]
		hints.append(point.text if hud.reading else "E   Inspect " + point.label)
	elif not access.is_empty():
		var door: Dictionary = block.door_defs[access]
		if access in view.doors:
			hints.append("%s · Open both ways" % door.name)
		elif view.get("reunited", false) and phase in ["meal_time", "lockdown"]:
			hints.append(door.name + " / Locked by schedule")
		elif door.access == "restricted":
			if prompt.is_empty() or not prompt.contains(str(door.name)):
				hints.append("%s · Restricted" % door.name)
		else:
			hints.append("E   Open " + door.name)


static func build_hints(
	view: Dictionary, hud: Dictionary, navigator: bool, block: Node, phase: String
) -> Array:
	var hints := PackedStringArray()
	_append_panel_and_access_hints(hints, view, hud, navigator, block, phase)
	var action_hints := hints.duplicate()
	var bag_parts := PackedStringArray()
	for entry_var in hud.get("inventory", []):
		var entry: Dictionary = entry_var
		bag_parts.append(
			str(entry.name) + (" (hidden)" if bool(entry.get("concealed", false)) else "")
		)
	var bulky := str(hud.get("bulky", ""))
	if not bulky.is_empty():
		bag_parts.append(bulky + " [HEAVY]")
	if not bag_parts.is_empty():
		hints.append("Carry: " + ", ".join(bag_parts))
	if navigator and not view.reunited:
		var tattoo_txt := format_clue_sequence(hud)
		if not tattoo_txt.is_empty():
			hints.append("Tattoo  " + tattoo_txt)
			action_hints.append("Tattoo  " + tattoo_txt)
	if not hud.received.is_empty():
		var rec_txt := "Received  " + symbol_caption(hud.received)
		hints.append(rec_txt)
		action_hints.append(rec_txt)
	if hud.signal_menu:
		var sig_txt := (
			"Tubagem · 1 Agora   2 Espera   3 Guarda"
			if hud.get("pipe_connected", false)
			else "Enviar 1 △   2 ○   3 □   4 Agora"
		)
		hints.append(sig_txt)
		action_hints.append(sig_txt)
	elif not hud.feedback.is_empty():
		hints.append(hud.feedback)
		action_hints.append(hud.feedback)
	if hints.is_empty():
		var fallback := (
			"The crate stacks block line of sight"
			if view.sector == "courtyard"
			else (
				"Ringed tiles mark places to regroup and signal"
				if view.reunited
				else (
					"Both players must reach the lower corridor"
					if "A" in view.doors
					else (
						"Go to the cell door"
						if hud.in_cell
						else (
							"Use M to read your tattoo"
							if navigator
							else "Find the panel in your gallery"
						)
					)
				)
			)
		)
		hints.append(fallback)
		action_hints.append(fallback)
	return [
		"    ·    ".join(hints),
		"" if not view.get("minigame", {}).is_empty() else "   ·   ".join(action_hints)
	]


static func apply_atmosphere(
	mat: ShaderMaterial, hud: Dictionary, power: Dictionary, phase: String
) -> void:
	if not mat:
		return
	var pheat := float(hud.get("vitals", {}).get("personal_heat", 0))
	var is_frisk := bool(hud.get("frisked", false))
	var is_blackout := bool(power.get("blackout", false))
	mat.set_shader_parameter(
		"danger_pulse", 1.0 if is_frisk else clampf((pheat - 45.0) / 55.0, 0.0, 1.0)
	)
	mat.set_shader_parameter("blackout_amount", 1.0 if is_blackout else 0.0)
	var vig := (
		0.56
		if is_blackout
		else (0.46 if phase == "lockdown" else (0.34 if phase == "meal_time" else 0.28))
	)
	mat.set_shader_parameter("vignette_strength", vig)
	var mood := (
		Color(0.18, 0.10, 0.04, 0.08)
		if phase == "meal_time"
		else (
			Color(0.05, 0.09, 0.18, 0.14) if phase == "lockdown" else Color(0.04, 0.08, 0.12, 0.05)
		)
	)
	mat.set_shader_parameter("mood_tint", mood)
