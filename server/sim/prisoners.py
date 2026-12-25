"""Living prison NPC population, daily schedules, canteen brawl, and dialogue system."""

import math

from . import prison_life
from .dialogue import DIALOGUE
from .protocol import HZ, ROLES
from .rules import (
    AMBIENT_CD_TICKS,
    AMBIENT_RANGE,
    COOK_TALK_RANGE,
    DIALOGUE_LEAVE_RANGE,
    DIALOGUE_TICKS,
    REACH,
    ROUTINE_CYCLE_TICKS,
    TALK_RANGE,
)


class Prisoners:
    def near_brawler(self, role):
        if not self.brawl_spec:
            return None
        pos = self.players[role].pos
        for bid in self.brawl_spec["brawlers"]:
            npc = self.npc_by_id.get(bid)
            if npc and math.dist(pos, npc.pos) <= REACH + 0.35:
                return npc
        return None

    def start_brawl(self, reason=""):
        if not self.brawl_spec or self.brawl_active_ticks > 0 or self.brawl_cd_ticks > 0:
            return False
        self.brawl_active_ticks = self.brawl_spec["duration_ticks"]
        self.brawl_cd_ticks = self.brawl_spec["cooldown_ticks"] + self.brawl_spec["duration_ticks"]
        self.brawl_noise_cd = 0
        bx, bz = self.brawl_spec["position"]
        for i, bid in enumerate(self.brawl_spec["brawlers"]):
            npc = self.npc_by_id.get(bid)
            if npc:
                npc.x = bx + (-0.42 if i == 0 else 0.42)
                npc.z = bz
                npc.dir_x = 1.0 if i == 0 else -1.0
                npc.dir_z = 0.0
                npc.state = "fighting"
                npc.path = []
                npc.say("That was MY dessert, Rico!" if i == 0 else "Say that again, Bruno!")
        self.emit_noise(
            self.brawl_spec["position"], self.brawl_spec["radius"], "brawl", maskable=False
        )
        msg = (
            f"Canteen brawl broke out! ({reason})"
            if reason
            else "Canteen brawl broke out! Guard rushing to intervene!"
        )
        self.push_event(msg, "warn")
        for p in self.players.values():
            p.feedback = msg
        return True

    def _tick_brawl(self, phase):
        if self.brawl_cd_ticks > 0:
            self.brawl_cd_ticks -= 1
        if self.brawl_active_ticks > 0:
            self.brawl_active_ticks -= 1
            if self.brawl_noise_cd <= 0 and self.brawl_spec:
                self.emit_noise(
                    self.brawl_spec["position"], self.brawl_spec["radius"], "brawl", maskable=False
                )
                self.brawl_noise_cd = int(2.2 * HZ)
            else:
                self.brawl_noise_cd -= 1
        elif self.brawl_spec and self.reunited and phase == "meal_time":
            cycle_num = (self.ticks - self.day_start) // ROUTINE_CYCLE_TICKS
            cycle_tick = (self.ticks - self.day_start) % ROUTINE_CYCLE_TICKS
            if self.brawl_cycle_triggered != cycle_num and cycle_tick >= self.brawl_seed_offset:
                self.brawl_cycle_triggered = cycle_num
                self.start_brawl("Bruno & Rico started fighting")

    def _step_cell_npc(self, npc):
        bars = (npc.home[0], npc.home[1] + 1.0)
        if any(
            self.tile_at(p.pos) != "." and math.dist(p.pos, bars) <= AMBIENT_RANGE
            for p in self.players.values()
        ):
            target = bars  # Lean on the bars to talk.
        else:
            target = (
                npc.home[0] + 0.65 * math.sin(self.ticks / HZ * 0.9 + npc.index * 1.2),
                npc.home[1],
            )
        dx, dz = target[0] - npc.x, target[1] - npc.z
        dist = math.hypot(dx, dz)
        if dist > 1e-4:
            step = min(dist, 2.0 / HZ)
            npc.x += dx / dist * step
            npc.z += dz / dist * step
            npc.dir_x, npc.dir_z = dx / dist, dz / dist
            npc.state = "walking"
        else:
            npc.dir_x, npc.dir_z = 0.0, 1.0
            npc.state = "idle"

    def _set_npc_idle_state(self, npc, phase, night):
        if night:
            npc.state = "sleeping"
        elif phase == "meal_call":
            npc.state = "waiting"
        elif phase == "meal_time":
            npc.state = "eating"
        elif phase == "afternoon" and npc.id in prison_life.DUTIES:
            npc.state = prison_life.DUTIES[npc.id]
        elif npc.archetype == "athlete":
            npc.state = "working_out"
            npc.dir_x, npc.dir_z = 0.0, 1.0
        elif phase == "afternoon" and npc.id == "hustler_1":
            npc.state = "selling"
        elif npc.archetype == "hustler":
            npc.state = "shooting_pool"
            npc.dir_x, npc.dir_z = -1.0, 0.0
        elif npc.archetype == "bookworm":
            npc.state = "reading"
        else:
            npc.state = "idle"

    def _step_roaming_npc(self, npc, phase):
        night = phase in ("night_call", "lockdown")
        target = npc.home if night else npc.yard
        if phase == "meal_call":
            target = self.life.queue_target(self, npc)
        elif phase == "meal_time":
            target = npc.canteen
        elif phase == "afternoon":
            target = npc.afternoon
        goal_cell = (math.floor(target[0]), math.floor(target[1]))
        cur_cell = (math.floor(npc.x), math.floor(npc.z))
        if npc.goal_cell != goal_cell or (npc.path and self.closed(self.tile_at(npc.path[0]))):
            npc.goal_cell = goal_cell
            npc.path = self._find_path(cur_cell, goal_cell)
        if not npc.path and cur_cell != goal_cell:
            npc.state = "idle"
            npc.dir_x = npc.dir_z = 0.0
            if self.ticks % HZ == npc.index % HZ:
                npc.goal_cell = None
            return
        if npc.path:
            wx, wz = npc.path[0]
            dx, dz = wx - npc.x, wz - npc.z
            dist = math.hypot(dx, dz)
            step = 2.15 / HZ
            if dist <= step:
                npc.x, npc.z = wx, wz
                npc.path.pop(0)
            else:
                npc.x += dx / dist * step
                npc.z += dz / dist * step
                npc.dir_x, npc.dir_z = dx / dist, dz / dist
            npc.state = "walking"
            return
        dx, dz = target[0] - npc.x, target[1] - npc.z
        dist = math.hypot(dx, dz)
        if dist > 0.08:
            step = min(dist, 2.0 / HZ)
            npc.x += dx / dist * step
            npc.z += dz / dist * step
            npc.dir_x, npc.dir_z = dx / dist, dz / dist
            npc.state = "walking"
        else:
            self._set_npc_idle_state(npc, phase, night)

    def update_npcs_and_brawl(self, phase):
        self._tick_brawl(phase)
        brawler_ids = self.brawl_spec["brawlers"] if self.brawl_spec else ()
        for npc in self.npcs:
            if self.brawl_active_ticks > 0 and npc.id in brawler_ids:
                bx, bz = self.brawl_spec["position"]
                side = -1.0 if npc.id == brawler_ids[0] else 1.0
                jiggle = 0.14 * math.sin(self.ticks / HZ * 14.0 + side)
                npc.x = bx + side * (0.40 + jiggle)
                npc.z = bz + 0.08 * math.cos(self.ticks / HZ * 11.0 + side)
                npc.dir_x, npc.dir_z, npc.state = -side, 0.0, "fighting"
            elif npc.cell_bound:
                self._step_cell_npc(npc)
            elif npc.archetype == "cook":
                nx = npc.canteen[0] + 1.1 * math.sin(self.ticks / HZ * 0.55)
                npc.dir_x, npc.dir_z = (1.0 if nx >= npc.x else -1.0), -1.0
                npc.x, npc.z, npc.state = nx, npc.canteen[1], "cooking"
            else:
                self._step_roaming_npc(npc, phase)

    def talk_anchor(self, role, npc):
        """The spot a player has to be close to in order to talk to this NPC."""
        if not npc.cell_bound:
            return npc.pos
        pos = self.players[role].pos
        if self.tile_at(pos) == ".":
            # Neighbours of the starting cells whisper through the shared wall.
            side = 3.0 if pos[0] > npc.home[0] else -3.0
            return (npc.home[0] + side, pos[1])
        return (npc.home[0], npc.home[1] + 1.0)

    def can_talk(self, role, npc, max_range=None):
        if npc.state == "fighting":
            return False
        if max_range is None:
            max_range = COOK_TALK_RANGE if npc.archetype == "cook" else TALK_RANGE
        px, pz = self.players[role].pos
        ax, az = self.talk_anchor(role, npc)
        dx, dz = px - ax, pz - az
        if abs(dx) > max_range or abs(dz) > max_range or dx * dx + dz * dz > max_range * max_range:
            return False
        if not npc.cell_bound:
            return self.can_see((px, pz), npc.pos)
        return self.tile_at((px, pz)) == "." or self.can_see(
            (px, pz), (npc.home[0], npc.home[1] + 2.0)
        )

    def talkable_npc(self, role):
        pos = self.players[role].pos
        return min(
            (npc for npc in self.npcs if self.can_talk(role, npc)),
            key=lambda npc: math.dist(pos, npc.pos),
            default=None,
        )

    def story_stages(self, role):
        """Dialogue stages that apply to this player, most recent first."""
        if self.reunited:
            stages = []
            if self.boat_timber_delivered:
                stages.append("boat")
            if self.tunnel_stage >= 1 or self.tunnel_open:
                stages.append("tunnel")
            return [*stages, "escape"]
        if self.closed(self.starting_doors[role]):
            return ["cells", "wire", "escape"]
        if not self.panel_repaired:
            return ["wire", "escape"]
        return ["gate" if self.panel == "accepted" else "code", "escape"]

    def npc_line(self, role, npc):
        """Return the NPC's (stage, line) for this player's progress."""
        script = DIALOGUE[npc.id]
        stage = next(stage for stage in self.story_stages(role) if stage in script)
        return stage, script[stage]

    def talk_to(self, role, npc):
        stage, line = self.npc_line(role, npc)
        trust, interest = self.life.greet(self, role, npc) if self.reunited else (0, "")
        self.active_dialogue[role] = {
            "npc_id": npc.id,
            "speaker": npc.name,
            **({"trust": trust, "interest": interest} if self.reunited else {}),
            "archetype": npc.archetype,
            "text": line.text,
            "hint": line.hint,
            "ticks": DIALOGUE_TICKS,
        }
        npc.say(line.bubble)
        if line.clue and (npc.id, stage) not in self.revealed_clues:
            self.revealed_clues.add((npc.id, stage))
            self.push_event(f"{npc.name}: {line.hint}", "info")

    def update_dialogue(self):
        for role, dialogue in self.active_dialogue.items():
            if not dialogue:
                continue
            dialogue["ticks"] -= 1
            npc = self.npc_by_id[dialogue["npc_id"]]
            if (
                dialogue["ticks"] <= 0
                or npc.state == "fighting"
                or math.dist(self.players[role].pos, self.talk_anchor(role, npc))
                > DIALOGUE_LEAVE_RANGE
            ):
                self.active_dialogue[role] = {}
        for npc in self.npcs:
            if npc.speech_ticks > 0:
                npc.speech_ticks -= 1
            if npc.ambient_cd > 0:
                npc.ambient_cd -= 1
            if self.reunited or not npc.cell_bound:
                continue
            near = next((role for role in ROLES if self.can_talk(role, npc, AMBIENT_RANGE)), "")
            if near and not npc.ambient_near and npc.ambient_cd <= 0 and npc.speech_ticks <= 0:
                npc.say(self.npc_line(near, npc)[1].bubble)
                npc.ambient_cd = AMBIENT_CD_TICKS
            npc.ambient_near = bool(near)
