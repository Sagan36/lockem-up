"""Boat escape route: timber delivery, cooperative hull alignment, pressure seal, and boarding."""

from ..protocol import HZ, NAV, ROLES, SMUG


class BoatEscape:
    def _pump(self, role, mg, inputs):
        other = SMUG if role == NAV else NAV
        if (
            not self.near_boat_test(role)
            or not self.near_boat_hull(other)
            or (self.minigames[other] or {}).get("kind") != "boat_hull"
            or self.boat_slot != self.boat_target_slot
        ):
            self.cancel_minigame(role, "Reposicionem a prancha e repitam o teste")
            return
        mg["braced"] = "use" in inputs.get(other, {}).get("held", ())
        pumping = "use" in inputs.get(role, {}).get("held", ())
        mg["pressure"] = max(0.0, mg["pressure"] + (0.48 if pumping else -0.28) / HZ)
        if mg["pressure"] >= 1:
            self.emit_noise(self.boat["test_station"], 6, "boat_test", maskable=True)
            mg.update(pressure=0.1, sealed=0)
        stable = mg["braced"] and 0.42 <= mg["pressure"] <= 0.76
        mg["sealed"] = max(0, mg["sealed"] + (1 if stable else -1))
        if mg["sealed"] >= HZ * 2:
            self.boat_repaired = True
            self.boat_test_result = "ok"
            self.push_event("Boat repaired! Board together at the dock!", "good")
            for r in ROLES:
                self.cancel_minigame(
                    r, "Boat repaired! Both players press E at the boat to board and escape!"
                )

    def _board_boat(self, role, other):
        player = self.players[role]
        self.boat_boarded.add(role)
        seat_dx = -0.35 if role == NAV else 0.45
        player.x = self.boat["board_pos"][0] + seat_dx
        player.z = self.boat["board_pos"][1]
        self._sync_carried_positions(role)
        if len(self.boat_boarded) == len(ROLES):
            self.mode = "won"
            self.victory = {
                "route": "boat",
                "route_name": "Abandoned Boat",
                "elapsed": round(self.ticks / HZ, 1),
                "captures": self.captures,
                "stages": 1,
            }
        else:
            player.feedback = "On board the boat · waiting for your partner (1/2) · E to disembark"
            self.players[other].feedback = f"{role} boarded the repaired boat!"

    def _use_boat_hull(self, role, other):
        if self.boat_repaired:
            self._board_boat(role, other)
            return True
        if not self.boat_timber_delivered and self.has_item(role, self.boat["required_item"]):
            self.consume_item(role, self.boat["required_item"])
            self.boat_timber_delivered = True
            self.push_event(f"{role} delivered Boat Timber to the dock!", "good")
            for p in self.players.values():
                p.feedback = (
                    "Boat Timber delivered (saved)! Press E at boat to align plank & "
                    "partner test at Dock Lever"
                )
            return True
        if self.boat_timber_delivered:
            self.open_minigame(
                role,
                "boat_hull",
                "boat",
                {
                    "positions": self.boat["positions"],
                    "selected": self.boat_slot,
                    "last_test": self.boat_test_result,
                    "feedback": "Choose slot 1, 2 or 3 for the timber plank",
                },
            )
            return True
        return False

    def _use_boat_test(self, role, other):
        player = self.players[role]
        other_mg = self.minigames[other]
        if not other_mg or other_mg["kind"] != "boat_hull" or not self.near_boat_hull(other):
            player.feedback = "O parceiro tem de estar a ajustar o casco"
            return True
        self.emit_noise(player.pos, 8, "motor_test", maskable=True)
        if self.boat_slot == 0:
            self.boat_test_result = "no_plank"
            player.feedback = "No plank fitted yet · partner must align plank (1-3) at the boat"
        elif self.boat_slot == self.boat_target_slot:
            self.open_minigame(
                role, "boat_pressure", "boat", {"pressure": 0.0, "sealed": 0, "braced": False}
            )
        elif self.boat_slot < self.boat_target_slot:
            self.boat_test_result = "too_bow"
            self.emit_noise(self.boat["test_station"], 5.2, "boat_test", maskable=True)
            for p in self.players.values():
                p.feedback = "Test failed: leak aft — shift plank STERN (higher slot #)"
        else:
            self.boat_test_result = "too_stern"
            self.emit_noise(self.boat["test_station"], 5.2, "boat_test", maskable=True)
            for p in self.players.values():
                p.feedback = "Test failed: leak forward — shift plank BOW (lower slot #)"
        return True

    def _use_boat(self, role):
        if not self.boat:
            return False
        other = SMUG if role == NAV else NAV
        if self.near_boat_hull(role):
            return self._use_boat_hull(role, other)
        if self.near_boat_test(role) and self.boat_timber_delivered and not self.boat_repaired:
            return self._use_boat_test(role, other)
        return False
