"""Player movement, item transfer/drop, schedule transitions, and guard escort."""

import math

from .protocol import HZ, NAV, ROLES, SMUG
from .rules import (
    BULKY_FACTOR,
    CALLS,
    CROUCH_FACTOR,
    FOCUS_READY_TICKS,
    REACH,
    SPEED,
    STRENGTH_BULKY_FACTOR,
)
from .vitals import (
    BASE_STAT,
    ENERGY_BULKY_RATE,
    ENERGY_REGEN_CELL,
    HP_REGEN_CELL,
    MAX_ENERGY,
    MAX_HP,
)


class Movement:
    def active_dig_tool(self, role):
        return self.inv_sys.active_dig_tool(role)

    def damage_item(self, role, item_id, amount):
        item = self.items.get(item_id)
        broke = self.inv_sys.damage_item(role, item_id, amount)
        if broke and item:
            self.push_event(f"{role}'s {item['name']} broke! (replacement back at origin)", "warn")
            self.players[role].feedback = f"{item['name']} broke!"
        return broke

    def repair_tool(self, role):
        ok, msg = self.inv_sys.repair_tool(role)
        self.players[role].feedback = msg
        if ok:
            self.push_event(f"{role}: {msg}", "good")
        return ok

    def concealed_item_id(self, role):
        return self.inv_sys.concealed_item_id(role)

    def has_visible_contraband(self, role):
        return self.inv_sys.has_visible_contraband(role) and self.linen[role] <= self.ticks

    def has_frisk_contraband(self, role):
        return self.inv_sys.has_frisk_contraband(role)

    def can_carry(self, role, category):
        return self.inv_sys.can_carry(role, category)

    def give_item(self, role, item):
        self.inv_sys.give_item(role, item, self.players[role].pos)
        if item["category"] == "bulky":
            self.crouching[role] = False

    def take_carried_item(self, role, allow_bulky=True):
        return self.inv_sys.take_carried_item(role, allow_bulky=allow_bulky)

    def has_item(self, role, item_id):
        return self.inv_sys.has_item(role, item_id)

    def consume_item(self, role, item_id):
        return self.inv_sys.consume_item(role, item_id)

    def _sync_carried_positions(self, role):
        pos = self.players[role].pos
        for item_id in self.inventory[role]:
            self.items[item_id]["position"] = pos
        if self.bulky[role]:
            self.items[self.bulky[role]]["position"] = pos

    def is_being_frisked(self, role):
        return any(g.state == "frisking" and g.frisk_role == role for g in self.guards)

    def _step_walking(self, role, dx, dz, want_crouch):
        player = self.players[role]
        self.sleeping.discard(role)
        if self.minigames[role] is not None:
            self.cancel_minigame(role, "Stepped away from station")
        if role in self.boat_boarded and self.boat:
            self.boat_boarded.discard(role)
            player.x, player.z = self.boat["hull_station"]
            self._sync_carried_positions(role)
            player.feedback = "Disembarked from boat"
        self.focus_ticks[role] = 0
        bulky_factor = STRENGTH_BULKY_FACTOR if self.strength_ticks[role] > 0 else BULKY_FACTOR
        str_bonus = max(0, self.stats[role]["strength"] - BASE_STAT) * 0.002
        spd_bonus = 1.0 + max(0, self.stats[role]["speed"] - BASE_STAT) * 0.0022
        factor = (
            min(0.98, bulky_factor + str_bonus)
            if self.bulky[role]
            else (CROUCH_FACTOR if want_crouch else 1.0)
        ) * spd_bonus
        distance = (SPEED * factor) / HZ / math.hypot(dx, dz)
        if self.can_stand(player.x + dx * distance, player.z):
            player.x += dx * distance
        if self.can_stand(player.x, player.z + dz * distance):
            player.z += dz * distance
        self._sync_carried_positions(role)
        if self.bulky[role]:
            self.energy[role] = max(0.0, self.energy[role] - ENERGY_BULKY_RATE / HZ)
            if self.step_noise_cd[role] <= 0:
                self.emit_noise(player.pos, 3.6, "bulky_step")
                self.step_noise_cd[role] = int(0.95 * HZ)
        elif self.energy[role] < 40:
            self.energy[role] = min(40, self.energy[role] + 1 / HZ)

    def _step_idle(self, role, keys):
        player = self.players[role]
        in_cell = self.tile_at(player.pos) == "."
        regen = 0 if self.minigames[role] is not None else (ENERGY_REGEN_CELL if in_cell else 1.0)
        if in_cell or self.energy[role] < 40:
            self.energy[role] = min(MAX_ENERGY if in_cell else 40, self.energy[role] + regen / HZ)
        if in_cell:
            self.hp[role] = min(MAX_HP, self.hp[role] + HP_REGEN_CELL / HZ)
        if role == NAV and "focus" in keys:
            self.focus_ticks[role] = min(self.focus_ticks[role] + 1, FOCUS_READY_TICKS + 10)
        else:
            self.focus_ticks[role] = 0

    def move(self, role, keys):
        if self.is_being_frisked(role):
            self.focus_ticks[role] = 0
            return
        if (self.minigames[role] or {}).get("kind") == "pool":
            return
        dx = ("right" in keys) - ("left" in keys)
        dz = ("down" in keys) - ("up" in keys)
        want_crouch = "crouch" in keys and not self.bulky[role]
        self.crouching[role] = want_crouch
        if dx or dz:
            self._step_walking(role, dx, dz, want_crouch)
        else:
            self._step_idle(role, keys)

    def exchange_view(self, role, other, sight):
        direct = sight and math.dist(self.players[role].pos, self.players[other].pos) <= REACH
        tray = self.nearest_pass_through(role)
        if not direct and (not tray or (not tray["item"] and self.nearest_stash(role))):
            return {}

        def offer(sender, receiver, item_id=None):
            if item_id is None:
                pocket, slot = self.inventory[sender], self.selected_slot[sender]
                item_id = self.bulky[sender] or (
                    pocket[slot] if 0 <= slot < len(pocket) else (pocket[-1] if pocket else "")
                )
            if not item_id:
                return {}
            item = self.items[item_id]
            return {
                "id": item.get("item_id", item_id),
                "name": item["name"],
                "loan": bool(item.get("loan")),
                "full": not self.can_carry(receiver, item["category"]),
            }

        return {
            "direct": direct,
            "outgoing": offer(role, other) if direct or not self.bulky[role] else {},
            "incoming": offer(other, role) if direct else offer(other, role, tray["item"] or ""),
        }

    def _handoff_to_partner(self, role, other, selected):
        player = self.players[role]
        candidate_id = self.bulky[role] or selected
        if not candidate_id:
            return False
        candidate = self.items[candidate_id]
        if self.can_carry(other, candidate["category"]):
            item = self.take_carried_item(role, allow_bulky=True)
            self.give_item(other, item)
            player.feedback = f"Passed {item['name']} to {other}"
            self.players[other].feedback = f"Received {item['name']} from {role}"
        else:
            player.feedback = f"{other}'s inventory is full"
        return True

    def act_drop(self, role, sight):
        player = self.players[role]
        other = SMUG if role == NAV else NAV
        pocket = self.inventory[role]
        slot = self.selected_slot[role]
        selected = pocket[slot] if 0 <= slot < len(pocket) else (pocket[-1] if pocket else "")
        if not self.bulky[role] and selected and self.items[selected].get("loan"):
            player.feedback = "Return the loan at the pickaxe rack"
            return
        if sight and math.dist(player.pos, self.players[other].pos) <= REACH:
            if self._handoff_to_partner(role, other, selected):
                return
        stash = self.nearest_stash(role)
        if stash and self.inventory[role] and len(stash["items"]) < stash["capacity"]:
            self._stash_item(role, stash)
            return
        pt = self.nearest_pass_through(role)
        if pt and pt["item"] and self.inventory[role] and not self.bulky[role]:
            player.feedback = "Tabuleiro ocupado · E para recolher"
            return
        if pt and not pt["item"] and self.inventory[role]:
            self._deposit_pass_through(role, pt)
            return
        item = self.take_carried_item(role, allow_bulky=True)
        if item:
            item["state"] = "world"
            item["holder"] = ""
            item["position"] = player.pos
            if item["category"] == "bulky":
                self.emit_noise(player.pos, 4.8, "drop_bulky")
            player.feedback = f"Dropped {item['name']}"

    def _schedule_change(self, phase):
        if self.schedule == phase:
            return
        self.schedule = phase
        self.life.phase(self, phase)
        self.arrival_ticks = 0
        self.absent.clear()
        self.follow.clear()
        self.follow_hold = dict.fromkeys(ROLES, 0)
        if phase == "roll_call":
            self.rest_training = dict.fromkeys(ROLES, 0)
            self.shift = dict.fromkeys(ROLES, "")
        if phase in ("recreation", "lockdown"):
            self.open_doors.difference_update(
                ("staff_gate", "director_entry", "kitchen_gate", "linen_gate")
            )
        self.sleeping.clear()
        self.attended.clear()
        self.escort_paths.clear()
        self.escorts.clear()
        for guard in self.guards:
            if guard.state == "escort" or (phase in CALLS and guard.state == "frisking"):
                guard.state = "patrol"
                guard.frisk_role = ""
        if phase in CALLS:
            msg = (
                "Meal call - follow the escort"
                if phase == "meal_call"
                else "Lights out soon - return to your cell"
            )
            self.push_event(msg, "warn")
        if phase in ("meal_time", "lockdown"):
            for role in ROLES:
                if not self._arrived(role):
                    self.absent.add(role)
                    self.push_event(f"{role} em falta · busca no setor", "warn")
                    if not self.underground(role):
                        self.dispatch_nearest_guard(self.players[role].pos, role, "Busca local")

    def _arrived(self, role):
        if self.schedule in ("meal_call", "meal_time"):
            return self.tile_at(self.players[role].pos) == "f"
        return (
            self.tile_at(self.players[role].pos) == "."
            and abs(self.players[role].x - self.spawns[role][0]) < 3
        )

    def _update_escort_guard(self, role, dest):
        player = self.players[role]
        if self.guards and role not in self.escorts:
            available = [g for g in self.guards if g not in self.escorts.values()]
            if available:
                guard = min(available, key=lambda g: math.dist(g.pos, player.pos))
                guard.frisk_role = guard.target_role = ""
                guard.suspicion = guard.radio_ticks = 0
                guard.target = None
                self.escorts[role] = guard
        guard = self.escorts.get(role)
        if not guard:
            return
        guard.state = "escort"
        if math.dist(player.pos, dest) < 2:
            post = (dest[0], 7.5 if self.schedule in ("night_call", "lockdown") else 30.5)
            if self.navigate_guard(guard, *post, 1.6):
                guard.face(*player.pos)
        elif role in self.follow and math.dist(guard.pos, player.pos) < 3.5:
            self.navigate_guard(guard, *dest, 2.45)
        elif math.dist(guard.pos, player.pos) > 1.3:
            self.navigate_guard(guard, *player.pos, 2.4)
        else:
            guard.face(*player.pos)

    def _follow_escort_path(self, role, dest):
        player = self.players[role]
        if role not in self.escort_paths:
            queue = self.queue[role] if self.schedule == "meal_call" and player.z < 29 else dest
            path, exact = self._guard_route(player.pos, queue, escorted=True)
            if exact and queue != dest:
                tail, exact = self._guard_route(queue, dest, escorted=True)
                path.extend([queue, *tail])
            self.escort_paths[role] = [*path, dest] if exact else path
        path = self.escort_paths[role]
        while path and math.dist(player.pos, path[0]) < 0.09:
            path.pop(0)
        if not path:
            return None
        for point in path[:2]:
            tile = self.tile_at(point)
            if tile in self.doors and math.dist(point, player.pos) < 1.7:
                self.attended.add(self.doors[tile]["id"])
        dx, dz = path[0][0] - player.x, path[0][1] - player.z
        keys = []
        if abs(dx) > 0.055:
            keys.append("right" if dx > 0 else "left")
        if abs(dz) > 0.055:
            keys.append("down" if dz > 0 else "up")
        return keys

    def _escort_move(self, role, held):
        if self.underground(role) or role in self.tunnel_ready or role in self.boat_boarded:
            return held
        dest = (
            self.seats[role] if self.schedule in ("meal_call", "meal_time") else self.spawns[role]
        )
        if set(held) & {"up", "down", "left", "right"}:
            self.follow.discard(role)
            self.escort_paths.pop(role, None)
            self.follow_hold[role] = 0
        elif "use" in held and not self.minigames[role]:
            self.follow_hold[role] += 1
            if self.follow_hold[role] >= HZ // 2:
                self.follow.add(role)
        else:
            self.follow_hold[role] = 0
        self._update_escort_guard(role, dest)
        if role not in self.follow or self.minigames[role]:
            return held
        auto_keys = self._follow_escort_path(role, dest)
        return held if auto_keys is None else auto_keys
