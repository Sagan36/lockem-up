"""Tunnel escape route: cell digging, rug disguise, underground descent, and coastal exit."""

import math

from .. import foundations
from ..catalog import item_spec
from ..protocol import HZ, ROLES
from ..rules import DIG_FAST_SECONDS, DIG_QUIET_SECONDS, STRENGTH_DIG_MULT, TUNNEL_EXIT_RADIUS
from ..vitals import ENERGY_DIG_FAST_RATE, ENERGY_DIG_QUIET_RATE, MIN_DIG_ENERGY


class TunnelEscape:
    def act_cover(self, role):
        player = self.players[role]
        if (
            self.tunnel
            and self.near_tunnel_entry(role)
            and (self.tunnel_stage >= 1 or self.tunnel_open)
        ):
            self.tunnel_covered = not self.tunnel_covered
            if self.tunnel_covered:
                self.tunnel_digger = ""
                self.tunnel_mode = ""
                player.feedback = "Covered tunnel with cell rug (hidden from guards)"
            else:
                player.feedback = "Pulled rug back from tunnel"

    def _update_open_tunnel(self, inputs):
        self.tunnel_digger = ""
        self.tunnel_mode = ""
        for role in ROLES:
            if self.underground(role) and "use" in inputs.get(role, {}).get("held", ()):
                if foundations.target(self, role) and self.active_dig_tool(role):
                    self.swing_until[role] = self.ticks + HZ // 4
                foundations.dig(self, role, HZ)
        ready = [
            role
            for role in ROLES
            if role in self.tunnel_traversed
            and math.dist(self.players[role].pos, self.tunnel["exit"]) <= TUNNEL_EXIT_RADIUS
        ]
        self.tunnel_ready = ready
        if len(ready) == len(ROLES):
            self.mode = "won"
            self.victory = {
                "route": "tunnel",
                "route_name": "Spoon & Tunnel",
                "elapsed": round(self.ticks / HZ, 1),
                "captures": self.captures,
                "stages": self.tunnel["stages"],
            }

    def _pick_tunnel_digger(self, inputs):
        order = (
            [self.tunnel_digger] + [r for r in ROLES if r != self.tunnel_digger]
            if self.tunnel_digger
            else list(ROLES)
        )
        for role in order:
            held = inputs.get(role, {}).get("held", ())
            tool_id = self.active_dig_tool(role)
            if (
                "use" in held
                and not self.is_being_frisked(role)
                and self.minigames[role] is None
                and not self.bulky[role]
                and self.near_tunnel_entry(role)
                and tool_id
            ):
                if self.energy[role] < MIN_DIG_ENERGY:
                    self.players[
                        role
                    ].feedback = "Exhausted! Rest in cell or eat in Canteen to recover Energy"
                    continue
                return role, "quiet" if "crouch" in held else "fast", tool_id
        return None

    def _advance_tunnel_dig(self, digger, mode, tool_id):
        self.tunnel_digger = digger
        self.tunnel_mode = mode
        duration = DIG_QUIET_SECONDS if mode == "quiet" else DIG_FAST_SECONDS
        tool_spec = item_spec(self.items[tool_id].get("item_id", tool_id))
        strength_mult = (
            STRENGTH_DIG_MULT if self.strength_ticks[digger] > 0 else 1.0
        ) * self.vitals_sys.dig_strength_multiplier(digger)
        delta_prog = ((strength_mult * float(tool_spec.get("dig_mult", 1.0))) / duration) / HZ
        self.tunnel_stage_progress += delta_prog
        energy_rate = ENERGY_DIG_QUIET_RATE if mode == "quiet" else ENERGY_DIG_FAST_RATE
        self.energy[digger] = max(0.0, self.energy[digger] - energy_rate / HZ)
        dur_cost = float(tool_spec.get("dig_wear_per_stage", 24.0)) * delta_prog
        if self.damage_item(digger, tool_id, dur_cost):
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            return
        if self.tunnel_noise_cd <= 0:
            radius = 2.2 if mode == "quiet" else 6.5
            kind = "dig_quiet" if mode == "quiet" else "dig_fast"
            self.emit_noise(self.tunnel["entry"], radius, kind, maskable=True)
            self.tunnel_noise_cd = int((1.4 if mode == "quiet" else 0.85) * HZ)
        if self.tunnel_stage_progress >= 1.0:
            self._complete_tunnel_stage()

    def _complete_tunnel_stage(self):
        self.tunnel_stage += 1
        self.tunnel_stage_progress = 0.0
        if self.tunnel_stage >= self.tunnel["stages"]:
            self.tunnel_open = True
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            # Preserve the remaining tool durability for the lower floor.
            self.push_event("Entrada aberta · desçam às fundações", "good")
            for p in self.players.values():
                p.feedback = "Entrada aberta · E para descer às fundações"
        else:
            stage = f"{self.tunnel_stage}/{self.tunnel['stages']}"
            self.push_event(f"Tunnel stage {stage} complete", "good")
            for p in self.players.values():
                p.feedback = f"Tunnel stage {stage} complete (saved)"

    def update_tunnel(self, inputs):
        if not self.tunnel:
            return
        if self.tunnel_noise_cd > 0:
            self.tunnel_noise_cd -= 1
        if self.tunnel_open:
            self._update_open_tunnel(inputs)
            return
        if self.tunnel_covered:
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            return
        candidate = self._pick_tunnel_digger(inputs)
        if not candidate:
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            return
        self._advance_tunnel_dig(*candidate)

    def _use_tunnel(self, role):
        player = self.players[role]
        if self.underground(role) and foundations.use(self, role):
            return True
        if not (self.tunnel and self.tunnel_open):
            return False
        if self.near_tunnel_entry(role):
            if self.tunnel_covered:
                player.feedback = "Press T to pull the rug back first"
                return True
            foundations.move_to(self, role, self.lower["lower_entry"])
            player.feedback = "Fundações · procura a bifurcação a leste"
            return True
        if self.near_tunnel_exit(role):
            foundations.move_to(self, role, self.lower["lower_exit"])
            self.tunnel_traversed.discard(role)
            return True
        return False
