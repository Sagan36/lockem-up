"""Security systems: guard AI, frisking, capture, cameras, spotlights, blackout & heat."""

import math

from .protocol import HZ, NAV, ROLES, SMUG
from .rules import (
    BLACKOUT_FOV_COS,
    CROUCH_VISION_FACTOR,
    FRISK_GRACE_TICKS,
    FRISK_TICKS,
    MASK_NOISE_FACTOR,
    RADIO_CALL_TICKS,
    RADIO_CD_TICKS,
    REACH,
    SWEEP_SUSPICION_RATE,
    VOICE_NOISE_RADIUS,
    VOICE_RANGE_2D,
)
from .vitals import MAX_ENERGY


class Security:
    def add_personal_heat(self, role, delta):
        self.vitals_sys.add_personal_heat(role, delta)

    def heat_level(self):
        return 1 + min(4, int(math.floor(self.heat)))

    def add_heat(self, delta):
        self.heat = max(0.0, min(4.99, self.heat + delta))

    def heat_speed_mult(self):
        return 1.0 + (self.heat_level() - 1) * 0.08

    def heat_suspicion_mult(self):
        return 1.0 + (self.heat_level() - 1) * 0.18

    def heat_camera_speed_mult(self):
        return 1.0 + max(0, self.heat_level() - 2) * 0.22

    def near_power_station(self, role):
        return (
            bool(self.power_station)
            and math.dist(self.players[role].pos, self.power_station["position"]) <= REACH
        )

    def push_event(self, text, level="info"):
        if not text:
            return
        if (
            self.events
            and self.events[-1]["text"] == text
            and self.ticks - self.events[-1]["tick"] < int(1.5 * HZ)
        ):
            return
        self.events.append({"text": text, "level": level, "tick": self.ticks})

    def voice_clarity(self, role_a, role_b):
        pos_a, pos_b = self.players[role_a].pos, self.players[role_b].pos
        dist = math.dist(pos_a, pos_b)
        if dist >= VOICE_RANGE_2D:
            return 0.0, dist
        falloff = 1.0 - (dist / VOICE_RANGE_2D) ** 2
        trans = max(0.24, self.acoustic_transmission(pos_a, pos_b))
        return max(0.0, min(1.0, falloff * trans)), dist

    def voice_guard_risk(self, role):
        pos = self.players[role].pos
        radius = VOICE_NOISE_RADIUS * (MASK_NOISE_FACTOR if self.is_masked(pos) else 1.0)
        return any(self.guard_hears(guard, pos, radius) for guard in self.guards)

    def guard_hears(self, guard, pos, radius):
        """Whether a noise of this radius, already masked, reaches the guard."""
        dist = math.dist(pos, guard.pos)
        if guard.state == "frisking" or dist > min(radius, guard.hearing_range):
            return False
        effective = radius * self.acoustic_transmission(pos, guard.pos)
        return effective > 0.5 and dist <= effective

    def dispatch_nearest_guard(self, pos, target_role, reason, exclude_id=""):
        best_guard = None
        best_dist = 999.0
        for g in self.guards:
            if g.id == exclude_id or g.state == "frisking":
                continue
            d = math.dist(g.pos, pos)
            if d < best_dist:
                best_guard = g
                best_dist = d
        if best_guard is not None:
            best_guard.state = "investigating"
            best_guard.target = pos
            best_guard.target_role = target_role
            best_guard.alert_ticks = int(6.0 * HZ)
            best_guard.suspicion = max(best_guard.suspicion, 0.72)
            best_guard.face(*pos)
            self.push_event(f"{reason} · {best_guard.name} responding", "danger")
            for p in self.players.values():
                p.feedback = f"{reason} · {best_guard.name} responding!"
        return best_guard

    def trigger_blackout(self, role):
        if not self.power_station:
            return
        self.blackout_ticks = self.power_station["blackout_ticks"]
        self.power_cd_ticks = (
            self.power_station["blackout_ticks"] + self.power_station["cooldown_ticks"]
        )
        self.add_heat(0.8)
        for cam in self.cameras:
            cam.alert = 0.0
            cam.spotted_role = ""
        self.emit_noise(self.power_station["position"], 7.2, "power_down", maskable=False)
        dur_s = int(self.blackout_ticks // HZ)
        self.push_event(f"BLACKOUT ({dur_s}s) by {role}! CCTV & Spotlight OFFLINE", "alert")
        for p in self.players.values():
            p.feedback = f"BLACKOUT ({dur_s}s) by {role}! CCTV & Watchtower Spotlight OFFLINE!"

    def _scan_camera_target(self, cam, phase):
        for role in ROLES:
            if self.frisk_grace[role] > 0:
                continue
            pos = self.players[role].pos
            dx, dz = pos[0] - cam.x, pos[1] - cam.z
            dist_sq = dx * dx + dz * dz
            if dist_sq > cam.range * cam.range:
                continue
            if dist_sq > 0.35 * 0.35:
                dist = math.sqrt(dist_sq)
                if (dx / dist) * cam.dir_x + (dz / dist) * cam.dir_z < cam.fov_cos:
                    continue
            if not self.can_see(cam.pos, pos, max_range=cam.range):
                continue
            access = self.sector_access(role, phase)
            suspicious = (
                cam.kind == "spotlight"
                or bool(self.bulky[role])
                or self.has_visible_contraband(role)
                or access in ("restricted", "tolerated")
            )
            if suspicious:
                cause = (
                    "projetor"
                    if cam.kind == "spotlight"
                    else ("acesso irregular" if access != "allowed" else "contrabando")
                )
                self.life.warn(self, role, cam.name, cam.pos, cause)
                return role
        return ""

    def _update_camera_alert(self, cam, spotted, susp_mult):
        cam.spotted_role = spotted
        if not spotted:
            cam.alert = max(0.0, cam.alert - 0.55 / HZ)
            return
        rate = (1.10 if cam.kind == "spotlight" else 0.85) * susp_mult
        cam.alert = min(1.0, cam.alert + rate / HZ)
        self.add_personal_heat(spotted, 22.0 / HZ)
        if cam.alert >= 1.0 and cam.alarm_cd <= 0:
            self.camera_alarms += 1
            cam.alarm_cd = int(4.5 * HZ)
            cam.alert = 0.65
            self.add_heat(1.0)
            self.add_personal_heat(spotted, 28.0)
            spos = self.players[spotted].pos
            self.emit_noise(spos, 10.0, "camera_alarm", maskable=False)
            self.dispatch_nearest_guard(spos, spotted, f"ALARM! {cam.name} spotted {spotted}")

    def update_cameras(self, phase):
        if self.blackout_ticks > 0:
            for cam in self.cameras:
                cam.alert = max(0.0, cam.alert - 1.5 / HZ)
                cam.spotted_role = ""
                if cam.alarm_cd > 0:
                    cam.alarm_cd -= 1
            return
        speed_mult = self.heat_camera_speed_mult()
        susp_mult = self.heat_suspicion_mult()
        for cam in self.cameras:
            if cam.alarm_cd > 0:
                cam.alarm_cd -= 1
            cam.angle_rad = cam.base_rad + math.sin(
                self.ticks / HZ * cam.speed * speed_mult + cam.phase_offset
            ) * (cam.sweep_rad * 0.5)
            cam.dir_x = math.cos(cam.angle_rad)
            cam.dir_z = math.sin(cam.angle_rad)
            spotted = self._scan_camera_target(cam, phase)
            self._update_camera_alert(cam, spotted, susp_mult)

    def ambient_mask_active(self, mask):
        return (self.ticks % mask["cycle_ticks"]) < mask["active_ticks"]

    def is_masked(self, pos):
        for mask in self.ambient_masks:
            if (
                self.ambient_mask_active(mask)
                and math.dist(pos, mask["position"]) <= mask["radius"]
            ):
                return True
        for dist in self.distractors.values():
            if dist["active_ticks"] > 0 and math.dist(pos, dist["position"]) <= dist["radius"]:
                return True
        return False

    def emit_noise(self, pos, base_radius, kind, maskable=True):
        masked = maskable and self.is_masked(pos)
        radius = base_radius * MASK_NOISE_FACTOR if masked else base_radius
        self.noises.append(
            {
                "pos": pos,
                "radius": radius,
                "kind": kind,
                "masked": masked,
                "ttl": int(0.85 * HZ),
                "max_ttl": int(0.85 * HZ),
            }
        )
        for guard in self.guards:
            if self.guard_hears(guard, pos, radius):
                guard.target = pos
                guard.target_role = ""
                guard.state = "investigating"
                guard.alert_ticks = max(guard.alert_ticks, int(4.5 * HZ))
                guard.suspicion = max(guard.suspicion, 0.7)
                guard.face(*pos)

    def guard_sees(self, guard, pos, role=""):
        blackout = self.blackout_ticks > 0
        v_range = guard.vision_range * (0.84 if blackout else 1.0)
        if role and self.crouching[role] and not self.bulky[role]:
            v_range *= CROUCH_VISION_FACTOR
        dx, dz = pos[0] - guard.x, pos[1] - guard.z
        dist_sq = dx * dx + dz * dz
        if dist_sq > v_range * v_range:
            return False
        if dist_sq > 0.16:
            fov_cos = BLACKOUT_FOV_COS if blackout else guard.fov_cos
            inv_dist = 1.0 / math.sqrt(dist_sq)
            if (dx * guard.dir_x + dz * guard.dir_z) * inv_dist < fov_cos:
                return False
        return self.can_see(guard.pos, pos, max_range=v_range)

    def navigate_guard(self, guard, tx, tz, speed_mult=1.0):
        """Walk to a target around obstacles. True once there, or as close as possible."""
        key = (math.floor(tx), math.floor(tz), self.effective_doors_key())
        if guard.nav_key != key:
            guard.nav_key = key
            guard.nav_path, guard.nav_exact = self._guard_route(guard.pos, (tx, tz))
        if guard.nav_path:
            if self.move_guard_toward(guard, *guard.nav_path[0], speed_mult):
                if math.dist(guard.pos, guard.nav_path[0]) <= 0.08:
                    guard.nav_path.pop(0)
                else:
                    guard.nav_key = None  # Pushed off the route: plan again next tick.
            return False
        return not guard.nav_exact or self.move_guard_toward(guard, tx, tz, speed_mult)

    def move_guard_toward(self, guard, tx, tz, speed_mult=1.0):
        dx, dz = tx - guard.x, tz - guard.z
        dist = math.hypot(dx, dz)
        if dist <= 0.08:
            return True
        guard.face(tx, tz)
        step = min(dist, (guard.speed * speed_mult * self.heat_speed_mult()) / HZ)
        nx, nz = guard.x + dx / dist * step, guard.z + dz / dist * step
        old = guard.pos
        if self.can_stand(nx, guard.z):
            guard.x = nx
        if self.can_stand(guard.x, nz):
            guard.z = nz
        return math.dist(old, guard.pos) <= 1e-6  # Blocked.

    def _capture_individual(self, reason, role):
        sector = self.sector_of(role)
        self.captures += 1
        duration = self.life.caught(self, role, reason)
        self.alert_until[sector] = self.ticks + duration * HZ
        if sector in ("perimeter", "dock", "coast", "underground") or "tunnel" in reason:
            self.emergency_until = self.ticks + 90 * HZ
        carried = list(self.inventory[role]) + ([self.bulky[role]] if self.bulky[role] else [])
        for key in carried:
            item = self.items[key]
            if not item.get("contraband") and not item.get("loan"):
                continue
            self.inv_sys.consume_item(role, key)
            if item.get("loan"):
                del self.items[key]
            else:
                item.update(state="impound", holder="")
                self.impound[role].append(key)
        player = self.players[role]
        player.x, player.z = self.seats[role] if self.schedule == "meal_time" else self.spawns[role]
        self._sync_carried_positions(role)
        self.absent.discard(role)
        self.boat_boarded.discard(role)
        self.tunnel_traversed.discard(role)
        self.cancel_minigame(role)
        self.reading.pop(role, None)
        self.frisk_grace[role] = FRISK_GRACE_TICKS
        self.personal_heat[role] = 0
        self.energy[role] = max(40, self.energy[role])
        player.feedback = "Revista · recupera os objetos na receção"
        self.push_event(f"{reason} · alerta {duration} s", "warn")
        for guard in self.guards:
            if guard.target_role == role or guard.frisk_role == role:
                guard.state = "patrol"
                guard.target_role = guard.frisk_role = ""
                guard.target = None
                guard.radio_ticks = guard.suspicion = 0

    def _reset_items_on_capture(self):
        self.reading.clear()
        for pt in self.pass_throughs.values():
            pt["item"] = ""
        for key, item in list(self.items.items()):
            if item.get("loan"):
                del self.items[key]
                continue
            if item["state"] not in ("stashed", "used"):
                item["state"] = "world"
                item["holder"] = ""
                item["position"] = item["origin"]
                if item["max_durability"] > 0:
                    item["durability"] = item["max_durability"]

    def _capture_full_reset(self, reason):
        self.captures += 1
        self.add_heat(0.75)
        self.push_event(f"Captured ({reason}) · recovered", "danger")
        if self.schedule == "meal_time":
            checkpoints = self.seats
        elif self.reunited and self.schedule != "lockdown":
            checkpoints = {NAV: (16.5, 15.5), SMUG: (19.5, 15.5)}
        else:
            checkpoints = self.spawns
        for role in ROLES:
            self.players[role].x, self.players[role].z = checkpoints[role]
            self.players[role].signal_menu = False
            self.players[role].feedback = f"Captured ({reason}) · recovered"
            self.crouching[role] = False
            self.focus_ticks[role] = 0
            self.inventory[role].clear()
            self.selected_slot[role] = 0
            self.bulky[role] = ""
            self.hp[role] = max(60.0, self.hp[role] - 15.0)
            self.energy[role] = MAX_ENERGY
            self.personal_heat[role] = 0.0
            self.frisk_grace[role] = FRISK_GRACE_TICKS
            self.minigames[role] = None
            self.active_dialogue[role] = {}
        self._reset_items_on_capture()
        self.tunnel_stage_progress = 0.0
        self.tunnel_digger = self.tunnel_mode = ""
        self.tunnel_noise_cd = 0
        self.tunnel_traversed.clear()
        self.tunnel_ready = []
        self.boat_boarded.clear()
        self.reunion_hold_ticks = 0
        for guard in self.guards:
            guard.reset()
        for cam in self.cameras:
            cam.alert = 0.0
            cam.spotted_role = ""
        self.noises.clear()

    def capture(self, reason, offender=None):
        if offender in ROLES and self.reunited:
            self._capture_individual(reason, offender)
        else:
            self._capture_full_reset(reason)

    def _tick_guard_radio(self, guard):
        if guard.radio_cd > 0:
            guard.radio_cd -= 1
        if guard.radio_ticks > 0:
            guard.radio_ticks -= 1
            if guard.radio_ticks == 0:
                guard.radio_cd = RADIO_CD_TICKS
                self.radio_dispatches += 1
                self.add_heat(0.55)
                self.dispatch_nearest_guard(
                    guard.target or guard.pos,
                    guard.target_role,
                    f"{guard.name} radioed backup",
                    exclude_id=guard.id,
                )

    def _tick_guard_frisk(self, guard):
        guard.frisk_ticks -= 1
        if guard.frisk_ticks > 0:
            return False
        role = guard.frisk_role
        guard.frisk_role = ""
        if self.has_frisk_contraband(role):
            self.capture(f"{role} · contrabando", role)
            return True
        self.players[role].feedback = "Frisk clean · move along"
        self.frisk_grace[role] = FRISK_GRACE_TICKS
        guard.suspicion = 0.0
        guard.state = "patrol"
        guard.target = None
        return False

    def _scan_guard_targets(self, guard, phase):
        spotted_role = ""
        highest_rate = 0.0
        immediate_capture = False
        for role in ROLES:
            if self.frisk_grace[role] > 0:
                continue
            pos = self.players[role].pos
            if not self.guard_sees(guard, pos, role):
                continue
            if (
                role in self.absent
                and not self.has_visible_contraband(role)
                and not self.bulky[role]
            ):
                if role not in self.escorts:
                    self.escorts[role] = guard
                    guard.state = "escort"
                    guard.target_role = ""
                    guard.target = None
                    self.cancel_minigame(role, "Ordem de regresso · acompanha o guarda")
                    self.follow.add(role)
                    return "", 0.0, False
                continue
            access = self.sector_access(role, phase)
            tile = self.tile_at(pos)
            in_canteen = self.sectors.get(tile, "") == "mess_hall"
            meal_alibi = in_canteen and self.tray_cover_ticks[role] > 0 and not self.bulky[role]
            if access == "restricted":
                sweep = not self.reunited and self.sectors.get(tile) == "cell_block"
                rate, immediate_capture = (SWEEP_SUSPICION_RATE if sweep else 2.0), True
            elif self.bulky[role] and self.linen[role] <= self.ticks:
                rate, immediate_capture = 1.6, True
            elif self.has_visible_contraband(role) and not meal_alibi:
                rate = 1.15
            elif access == "tolerated" and not meal_alibi:
                rate = 0.38
            else:
                rate = 0.0
            if rate > highest_rate:
                cause = {
                    2.0: "zona restrita",
                    1.6: "carga exposta",
                    1.15: "contrabando",
                    0.38: "fora do horário",
                }.get(rate, "ronda")
                self.life.warn(self, role, guard.name, guard.pos, cause)
                highest_rate = rate
                spotted_role = role
        return spotted_role, highest_rate, immediate_capture

    def _spot_uncovered_tunnel(self, guard):
        if not (
            self.tunnel
            and (self.tunnel_stage >= 1 or self.tunnel_open)
            and not self.tunnel_covered
            and self.guard_sees(guard, self.tunnel["entry"])
        ):
            return False
        if guard.state != "investigating":
            self.add_heat(0.6)
            if guard.radio_ticks == 0 and guard.radio_cd == 0:
                guard.radio_ticks = RADIO_CALL_TICKS
        guard.face(*self.tunnel["entry"])
        guard.target = self.tunnel["entry"]
        guard.target_role = ""
        guard.state = "investigating"
        guard.suspicion = max(guard.suspicion, 0.78)
        guard.alert_ticks = int(4.0 * HZ)
        for p in self.players.values():
            p.feedback = f"{guard.name} spotted the uncovered tunnel! Cover it with T!"
        return True

    def _update_guard_suspicion(self, guard, phase, susp_mult):
        spotted_role, highest_rate, immediate_capture = self._scan_guard_targets(guard, phase)
        if guard in self.escorts.values():
            return "skip"
        if spotted_role:
            guard.suspicion = min(1.0, guard.suspicion + highest_rate * susp_mult / HZ)
            self.add_personal_heat(spotted_role, (18.0 + highest_rate * 22.0) / HZ)
            pos = self.players[spotted_role].pos
            guard.face(*pos)
            guard.target = pos
            guard.target_role = spotted_role
            guard.alert_ticks = int(3.5 * HZ)
            if immediate_capture and guard.suspicion >= 0.95:
                reason = (
                    "restricted zone"
                    if self.sector_access(spotted_role, phase) == "restricted"
                    else "bulky contraband"
                )
                self.capture(f"{spotted_role} · {reason}", spotted_role)
                return "captured"
            if guard.suspicion >= 0.65:
                if (
                    guard.state != "investigating"
                    and guard.radio_ticks == 0
                    and guard.radio_cd == 0
                    and self.heat_level() >= 2
                ):
                    guard.radio_ticks = RADIO_CALL_TICKS
                guard.state = "investigating"
            elif guard.suspicion >= 0.35:
                guard.state = "curious"
            return "ok"
        if self._spot_uncovered_tunnel(guard):
            return "ok"
        guard.suspicion = max(0.0, guard.suspicion - 0.28 / HZ)
        if guard.alert_ticks > 0:
            guard.alert_ticks -= 1
        elif guard.state in ("curious", "investigating"):
            guard.state = "patrol"
            guard.target = None
            guard.target_role = ""
        return "ok"

    def _step_guard_investigation(self, guard, phase):
        reached = self.navigate_guard(guard, guard.target[0], guard.target[1], speed_mult=1.2)
        if (
            not guard.target_role
            and self.tunnel
            and (self.tunnel_stage >= 1 or self.tunnel_open)
            and not self.tunnel_covered
            and math.dist(guard.pos, self.tunnel["entry"]) <= 1.25
        ):
            self.tunnel_covered = True
            self.tunnel_stage_progress = 0
            self.tunnel_ready.clear()
            self.add_heat(1)
            self.push_event(f"{guard.name} · Túnel descoberto e coberto", "warn")
            for role, player in self.players.items():
                if math.dist(player.pos, guard.pos) <= 1.8 and self.guard_sees(guard, player.pos):
                    self.capture("exposed tunnel discovered", role)
                    break
            return True
        if guard.target_role:
            tpos = self.players[guard.target_role].pos
            if math.dist(guard.pos, tpos) <= 1.25:
                access = self.sector_access(guard.target_role, phase)
                if access == "restricted" or self.bulky[guard.target_role]:
                    self.capture(f"{guard.target_role} · {guard.name}", guard.target_role)
                    return True
                guard.state = "frisking"
                guard.frisk_role = guard.target_role
                guard.frisk_ticks = FRISK_TICKS
                self.players[guard.target_role].feedback = f"Being frisked by {guard.name}..."
                return False
        if reached and guard.alert_ticks <= 0:
            guard.state = "patrol"
            guard.target = None
            guard.target_role = ""
        return False

    def _step_guard_patrol(self, guard):
        if self.slow_until > self.ticks:
            return
        if guard.pause_ticks > 0:
            if self.reunited and guard.pause_ticks % 16 == 0:
                dx, dz = guard.dir_x, guard.dir_z
                angle = 0.36 if guard.pause_ticks > guard.pause_duration / 2 else -0.36
                guard.face(
                    guard.x + dx * math.cos(angle) - dz * math.sin(angle),
                    guard.z + dx * math.sin(angle) + dz * math.cos(angle),
                )
            guard.pause_ticks -= 1
            return
        tx, tz = guard.waypoints[guard.wp_index]
        if self.navigate_guard(guard, tx, tz):
            guard.wp_index = (guard.wp_index + 1) % len(guard.waypoints)
            guard.pause_ticks = guard.pause_duration

    def update_guards(self, phase):
        self.life.investigate(self)
        susp_mult = self.heat_suspicion_mult()
        for guard in self.guards:
            if guard in self.escorts.values():
                continue
            self._tick_guard_radio(guard)
            if guard.state == "frisking":
                if self._tick_guard_frisk(guard):
                    return
                continue
            status = self._update_guard_suspicion(guard, phase, susp_mult)
            if status == "captured":
                return
            if status == "skip" or guard.state == "curious":
                continue
            if guard.state == "investigating" and guard.target is not None:
                if self._step_guard_investigation(guard, phase):
                    return
            else:
                self._step_guard_patrol(guard)
