extends Node

# Juicy procedural 16-bit PCM SFX for the Cell Block prison.
# Synthesizes footsteps, heavy prison doors, pickups, drops, stashes,
# distractors, keypad feedback, signals, guard alerts, and routine bells.

const RATE := 22050
var muted := false
var players := {}
var rng := RandomNumberGenerator.new()
var step_timer := 0.0
var dig_timer := 0.0
var prev_pos := Vector2.ZERO
var has_prev_pos := false


func _ready() -> void:
	rng.randomize()
	_register("step_normal", _synth_step(135.0, 0.065, 0.45), -14.0)
	_register("step_crouch", _synth_step(95.0, 0.055, 0.25), -20.0)
	_register("step_heavy", _synth_step(78.0, 0.105, 0.65), -10.0)
	_register("door_open", _synth_door(), -9.0)
	_register("pickup", _synth_chime([523.25, 659.25, 783.99], 0.055), -10.0)
	_register("drop", _synth_thud(185.0, 72.0, 0.11), -11.0)
	_register("stash", _synth_rustle(0.16), -12.0)
	_register("distract", _synth_clatter(), -8.0)
	_register("panel_click", _synth_chime([620.0], 0.04), -13.0)
	_register("panel_accept", _synth_chime([440.0, 554.37, 659.25, 880.0], 0.075), -9.0)
	_register("panel_error", _synth_buzz(190.0, 138.0, 0.22), -11.0)
	_register("signal", _synth_chime([720.0, 980.0], 0.055), -12.0)
	_register("guard_curious", _synth_chime([330.0, 440.0], 0.085), -11.0)
	_register("guard_alert", _synth_chime([587.33, 880.0], 0.095), -8.0)
	_register("capture", _synth_siren(0.45), -9.0)
	_register("phase_bell", _synth_bell(0.55), -11.0)
	_register("dig_quiet", _synth_dig(0.11, 0.35), -16.0)
	_register("dig_fast", _synth_dig(0.14, 0.80), -9.0)
	_register("stage_done", _synth_chime([440.0, 659.25, 880.0], 0.085), -8.0)
	_register("tunnel_crawl", _synth_thud(145.0, 52.0, 0.28), -9.0)
	_register("victory", _synth_chime([440.0, 554.37, 659.25, 880.0, 1108.73, 1318.51], 0.095), -7.0)
	_register("pin_click", _synth_chime([1180.0, 1560.0], 0.032), -9.0)
	_register("pin_slip", _synth_clatter(), -10.0)
	_register("rug_slide", _synth_rustle(0.18), -11.0)
	_register("boat_fit", _synth_thud(220.0, 110.0, 0.12), -10.0)
	_register("pool_hit", _synth_thud(920.0, 280.0, 0.055), -9.0)
	_register("pool_sink", _synth_chime([392.0, 587.33, 783.99], 0.065), -9.0)
	_register("gym_rep", _synth_chime([293.66, 440.0], 0.075), -9.0)
	_register("tray_scoop", _synth_chime([520.0, 680.0], 0.045), -11.0)
	_register("brawl_start", _synth_clatter(), -7.0)
	_register("blackout_down", _synth_power_sweep(340.0, 44.0, 0.55), -6.0)
	_register("power_up", _synth_power_sweep(60.0, 290.0, 0.42), -9.0)
	_register("breaker_flip", _synth_thud(540.0, 140.0, 0.09), -8.0)
	_register("power_spark", _synth_spark(0.24), -8.0)
	_register("radio_squelch", _synth_radio(0.20), -9.0)
	_register("camera_alarm", _synth_chime([940.0, 680.0, 940.0, 680.0], 0.07), -7.0)


func _register(sfx_name: String, stream: AudioStreamWAV, vol_db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = vol_db
	add_child(p)
	players[sfx_name] = p


func play(sfx_name: String, pitch_jitter := 0.0) -> void:
	if muted or not players.has(sfx_name):
		return
	var p: AudioStreamPlayer = players[sfx_name]
	p.pitch_scale = 1.0 + rng.randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 1.0
	p.play()


func reset_steps() -> void:
	has_prev_pos = false
	step_timer = 0.0
	dig_timer = 0.0


func update_digging(delta: float, is_digging: bool, mode: String) -> void:
	if not is_digging:
		dig_timer = 0.0
		return
	dig_timer -= delta
	if dig_timer <= 0.0:
		if mode == "quiet":
			play("dig_quiet", 0.14)
			dig_timer = 0.62
		else:
			play("dig_fast", 0.12)
			dig_timer = 0.40


func update_footsteps(pos: Vector2, delta: float, is_crouched: bool, is_heavy: bool) -> void:
	if not has_prev_pos:
		prev_pos = pos
		has_prev_pos = true
		return
	var dist := pos.distance_to(prev_pos)
	prev_pos = pos
	var speed := dist / maxf(delta, 0.001)
	if speed > 0.45:
		step_timer -= delta
		if step_timer <= 0.0:
			if is_heavy:
				play("step_heavy", 0.08)
				step_timer = 0.46
			elif is_crouched:
				play("step_crouch", 0.10)
				step_timer = 0.44
			else:
				play("step_normal", 0.12)
				step_timer = 0.33
	else:
		step_timer = minf(step_timer, 0.06)


func compare_views(old: Dictionary, now: Dictionary) -> void:
	if muted or old.is_empty() or now.is_empty():
		return

	# Victory fanfare
	if str(now.get("mode", "play")) == "won" and str(old.get("mode", "play")) != "won":
		play("victory")
		return

	# Door opened
	var old_doors: Array = old.get("doors", [])
	var now_doors: Array = now.get("doors", [])
	if now_doors.size() > old_doors.size():
		play("door_open", 0.05)

	# Tunnel stage complete, opened, or rug cover toggled
	var old_tun: Dictionary = old.get("tunnel", {})
	var now_tun: Dictionary = now.get("tunnel", {})
	if int(now_tun.get("stage", 0)) > int(old_tun.get("stage", 0)) or (bool(now_tun.get("open", false)) and not bool(old_tun.get("open", false))):
		play("stage_done")
	elif bool(now_tun.get("covered", false)) != bool(old_tun.get("covered", false)):
		play("rug_slide", 0.06)

	# Boat repair & delivery cues
	var old_boat: Dictionary = old.get("boat", {})
	var now_boat: Dictionary = now.get("boat", {})
	if bool(now_boat.get("repaired", false)) and not bool(old_boat.get("repaired", false)):
		play("panel_accept")
	elif bool(now_boat.get("timber_delivered", false)) and not bool(old_boat.get("timber_delivered", false)):
		play("stage_done")
	elif int(now_boat.get("slot", 0)) != int(old_boat.get("slot", 0)) and int(now_boat.get("slot", 0)) > 0:
		play("boat_fit", 0.06)
	elif str(now_boat.get("test_result", "")) != str(old_boat.get("test_result", "")) and str(now_boat.get("test_result", "")) in ["too_bow", "too_stern", "no_plank"]:
		play("panel_error")

	var old_hud: Dictionary = old.get("hud", {})
	var now_hud: Dictionary = now.get("hud", {})

	# Canteen Brawl erupted
	var old_brawl: Dictionary = old.get("brawl", {})
	var now_brawl: Dictionary = now.get("brawl", {})
	if bool(now_brawl.get("active", false)) and not bool(old_brawl.get("active", false)):
		play("brawl_start")

	# Blackout cut / power restore / camera alarm / guard radio squelch
	var old_pow: Dictionary = old.get("power", {})
	var now_pow: Dictionary = now.get("power", {})
	if bool(now_pow.get("blackout", false)) and not bool(old_pow.get("blackout", false)):
		play("blackout_down")
	elif not bool(now_pow.get("blackout", false)) and bool(old_pow.get("blackout", false)):
		play("power_up")

	if int(now.get("camera_alarms", 0)) > int(old.get("camera_alarms", 0)):
		play("camera_alarm")
	if int(now.get("radio_dispatches", 0)) > int(old.get("radio_dispatches", 0)):
		play("radio_squelch", 0.05)

	# Lockpick, Gym, Pool & Cafeteria minigame cues
	var old_mg: Dictionary = old.get("minigame", {})
	var now_mg: Dictionary = now.get("minigame", {})
	var now_kind := str(now_mg.get("kind", ""))
	var old_kind := str(old_mg.get("kind", ""))
	if now_kind == "lockpick" and old_kind == "lockpick":
		if int(now_mg.get("pin", 0)) > int(old_mg.get("pin", 0)):
			play("pin_click", 0.05)
		elif str(now_mg.get("feedback", "")).begins_with("Slip!") and str(now_mg.get("feedback", "")) != str(old_mg.get("feedback", "")):
			play("pin_slip", 0.08)
	elif now_kind == "gym" and old_kind == "gym":
		if int(now_mg.get("reps", 0)) > int(old_mg.get("reps", 0)):
			play("gym_rep", 0.05)
		elif str(now_mg.get("last_result", "")) == "miss" and str(now_mg.get("feedback", "")) != str(old_mg.get("feedback", "")):
			play("pin_slip", 0.08)
	elif now_kind == "pool" and old_kind == "pool":
		if str(now_mg.get("stage", "")) == "roll" and str(old_mg.get("stage", "")) != "roll":
			play("pool_hit", 0.06)
		elif int(now_mg.get("score", 0)) > int(old_mg.get("score", 0)):
			play("pool_sink", 0.04)
	elif now_kind == "cafeteria" and old_kind == "cafeteria":
		if (now_mg.get("portions", []) as Array).size() > (old_mg.get("portions", []) as Array).size():
			play("tray_scoop", 0.06)
	elif now_kind == "power_sabotage" and old_kind == "power_sabotage":
		if int(now_mg.get("step", 0)) > int(old_mg.get("step", 0)):
			play("breaker_flip", 0.06)
		elif bool(now_mg.get("spark", false)) and not bool(old_mg.get("spark", false)):
			play("power_spark", 0.08)
	elif not old_kind.is_empty() and now_kind.is_empty():
		if float(now_hud.get("strength", 0.0)) > float(old_hud.get("strength", 0.0)) + 10.0:
			play("panel_accept")
		elif int(now_hud.get("favors", 0)) > int(old_hud.get("favors", 0)):
			play("pool_sink")
		elif float(now_hud.get("meal_alibi", 0.0)) > float(old_hud.get("meal_alibi", 0.0)) + 10.0:
			play("tray_scoop")

	# Capture
	if int(now.get("captures", 0)) > int(old.get("captures", 0)):
		play("capture")
		return

	# Routine phase transition bell
	var old_phase := str(old.get("routine", {}).get("phase", ""))
	var now_phase := str(now.get("routine", {}).get("phase", ""))
	if not old_phase.is_empty() and old_phase != now_phase:
		play("phase_bell")

	# Panel state changes
	var old_panel := str(old_hud.get("panel", ""))
	var now_panel := str(now_hud.get("panel", ""))
	if now_panel != old_panel:
		if now_panel == "accepted":
			play("panel_accept")
		elif now_panel == "error":
			play("panel_error")
		elif now_panel == "active":
			play("panel_click", 0.05)

	# Inventory / bulky / stash changes
	var old_inv: Array = old_hud.get("inventory", [])
	var now_inv: Array = now_hud.get("inventory", [])
	var old_bulky := str(old_hud.get("bulky", ""))
	var now_bulky := str(now_hud.get("bulky", ""))
	var now_fb := str(now_hud.get("feedback", ""))
	var old_fb := str(old_hud.get("feedback", ""))

	if now_inv.size() > old_inv.size() or (old_bulky.is_empty() and not now_bulky.is_empty()):
		if now_fb.begins_with("Retrieved"):
			play("stash", 0.06)
		else:
			play("pickup", 0.05)
	elif now_inv.size() < old_inv.size() or (not old_bulky.is_empty() and now_bulky.is_empty()):
		if now_fb.begins_with("Hid"):
			play("stash", 0.06)
		else:
			play("drop", 0.07)

	# Signal received or sent
	if str(now_hud.get("received", "")) != str(old_hud.get("received", "")) and not str(now_hud.get("received", "")).is_empty():
		play("signal", 0.04)
	elif now_fb != old_fb:
		if now_fb.begins_with("Sent "):
			play("signal", 0.04)
		elif now_fb.begins_with("Triggered "):
			play("distract", 0.06)
		elif now_fb.begins_with("Emerged at") or now_fb.begins_with("Returned to the cell"):
			play("tunnel_crawl", 0.05)
		elif now_fb.begins_with("No line") or now_fb.begins_with("Wrong") or now_fb.begins_with("Pocket"):
			play("panel_error")

	# Guard state escalation
	var old_guards: Dictionary = old.get("guards", {})
	var now_guards: Dictionary = now.get("guards", {})
	for gid_var in now_guards:
		var gid := str(gid_var)
		var ns := str(now_guards[gid].get("state", "patrol"))
		var os := str(old_guards.get(gid, {}).get("state", "patrol"))
		if ns != os:
			if ns in ["investigating", "frisking"] and os in ["patrol", "curious"]:
				play("guard_alert", 0.04)
			elif ns == "curious" and os == "patrol":
				play("guard_curious", 0.05)
		if bool(now_guards[gid].get("radioing", false)) and not bool(old_guards.get(gid, {}).get("radioing", false)):
			play("radio_squelch", 0.04)


# --- Waveform Synthesizers ---

func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	wav.data = data
	return wav


func _synth_step(freq: float, dur: float, noise_mix: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := pow(1.0 - float(i) / float(n), 2.4)
		var f := lerpf(freq * 1.4, freq * 0.55, float(i) / float(n))
		var thump := sin(TAU * f * t)
		var wn := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, wn, 0.25)
		buf[i] = (thump * (1.0 - noise_mix) + lp * noise_mix) * env
	return _make_wav(buf)


func _synth_door() -> AudioStreamWAV:
	var dur := 0.34
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var p := float(i) / float(n)
		# Initial metallic latch clank (first 0.07s) + heavy sliding grate rumble
		var clank := 0.0
		if t < 0.07:
			var ce := pow(1.0 - t / 0.07, 2.0)
			clank = (sin(TAU * 420.0 * t) + 0.6 * sin(TAU * 710.0 * t)) * ce * 0.75
		var slide_env := sin(PI * p) * 0.65
		var wn := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, wn, 0.14)
		var rumble := sin(TAU * lerpf(110.0, 68.0, p) * t) * 0.35 + lp * 0.65
		buf[i] = clank + rumble * slide_env
	return _make_wav(buf)


func _synth_chime(notes: Array, note_dur: float) -> AudioStreamWAV:
	var per := int(RATE * note_dur)
	var buf := PackedFloat32Array()
	buf.resize(per * notes.size())
	for ni in notes.size():
		var freq: float = float(notes[ni])
		for j in per:
			var t := float(j) / RATE
			var p := float(j) / float(per)
			var env := sin(PI * p) * (1.0 - 0.35 * p)
			var tone := sin(TAU * freq * t) * 0.75 + sin(TAU * freq * 2.0 * t) * 0.25
			buf[ni * per + j] = tone * env
	return _make_wav(buf)


func _synth_thud(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var p := float(i) / float(n)
		var env := pow(1.0 - p, 2.0)
		var f := lerpf(f0, f1, p)
		buf[i] = (sin(TAU * f * t) * 0.75 + rng.randf_range(-0.25, 0.25)) * env
	return _make_wav(buf)


func _synth_rustle(dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var p := float(i) / float(n)
		var env := sin(PI * p) * (0.6 + 0.4 * sin(p * TAU * 3.0))
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
		buf[i] = lp * env * 0.85
	return _make_wav(buf)


func _synth_clatter() -> AudioStreamWAV:
	var dur := 0.38
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var hits := [0.0, 0.09, 0.20]
	var freqs := [540.0, 410.0, 620.0]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for h in hits.size():
			var dt: float = t - float(hits[h])
			if dt >= 0.0 and dt < 0.14:
				var e := pow(1.0 - dt / 0.14, 2.2)
				s += (sin(TAU * float(freqs[h]) * dt) * 0.5 + sin(TAU * float(freqs[h]) * 1.47 * dt) * 0.3 + rng.randf_range(-0.2, 0.2)) * e
		buf[i] = s * 0.7
	return _make_wav(buf)


func _synth_buzz(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var p := float(i) / float(n)
		var f := f0 if p < 0.5 else f1
		var env := sin(PI * p)
		var sq := 1.0 if sin(TAU * f * t) >= 0.0 else -1.0
		buf[i] = (sq * 0.35 + sin(TAU * f * t) * 0.45) * env
	return _make_wav(buf)


func _synth_siren(dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var p := float(i) / float(n)
		var f := lerpf(520.0, 210.0, p)
		var env := sin(PI * p)
		buf[i] = (sin(TAU * f * t) * 0.65 + sin(TAU * f * 1.5 * t) * 0.25) * env
	return _make_wav(buf)


func _synth_bell(dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var p := float(i) / float(n)
		var env := pow(1.0 - p, 1.8)
		var s := sin(TAU * 494.0 * t) * 0.55 + sin(TAU * 988.0 * t) * 0.28 + sin(TAU * 1480.0 * t) * 0.14
		buf[i] = s * env
	return _make_wav(buf)


func _synth_dig(dur: float, grit: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var p := float(i) / float(n)
		var env := sin(PI * p) * pow(1.0 - p, 0.9)
		var wn := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, wn, 0.22)
		var scrape := sin(TAU * lerpf(240.0, 110.0, p) * t) * 0.45 + (wn * 0.55 + lp * 0.45) * grit
		buf[i] = scrape * env * 0.85
	return _make_wav(buf)


func _synth_power_sweep(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in n:
		var p := float(i) / float(n)
		var f := lerpf(f0, f1, p)
		phase += TAU * f / RATE
		var env := sin(PI * p) * (1.0 - 0.25 * p)
		var hum := sin(phase) * 0.65 + sin(phase * 2.0) * 0.25 + rng.randf_range(-0.12, 0.12)
		buf[i] = hum * env
	return _make_wav(buf)


func _synth_spark(dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var p := float(i) / float(n)
		var env := pow(1.0 - p, 1.5) * (0.5 + 0.5 * absf(sin(p * TAU * 9.0)))
		var buzz := (1.0 if sin(TAU * 180.0 * t) >= 0.0 else -1.0) * 0.35 + rng.randf_range(-0.65, 0.65)
		buf[i] = buzz * env
	return _make_wav(buf)


func _synth_radio(dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var p := float(i) / float(n)
		var env := sin(PI * p)
		if p < 0.35:
			buf[i] = sin(TAU * 1320.0 * t) * env * 0.7
		else:
			buf[i] = rng.randf_range(-0.45, 0.45) * env
	return _make_wav(buf)
