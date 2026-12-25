"""Activity, lockpick, training, tool loan, and workstation challenge logic."""

import random

from . import minigames, work
from .catalog import load_balance
from .protocol import HZ, ROLES
from .rules import STRENGTH_DURATION_TICKS
from .vitals import MAX_STAT

_ACT = load_balance()["activities"]
_SVC = load_balance()["services"]


class Activities:
    def open_lockpick(self, role, lp, noise_pos=None):
        self.open_minigame(
            role,
            "lockpick",
            lp["door_id"],
            {
                "door_id": lp["door_id"],
                "door_mark": lp["door_mark"],
                "door_name": lp["name"],
                "targets": list(self.lockpick_targets[lp["door_id"]]),
                "pin": 0,
                "height": 0.0,
                "vel_dir": 1,
                "pushing": False,
                "armed": False,
                "sweet": False,
                "noise_pos": noise_pos,
                "feedback": "Hold E to lift pin into the green sweet spot, then release",
            },
        )

    def near_lockpick_door(self, role):
        mark = self.near_access(self.players[role].pos)
        if not mark:
            return None
        door_id = self.doors[mark]["id"]
        if door_id in self.lockpicks and door_id not in self.effective_doors():
            return self.lockpicks[door_id]
        return None

    def open_minigame(self, role, kind, station_id, payload):
        self.players[role].signal_menu = False
        self.reading.pop(role, None)
        self.minigames[role] = {"kind": kind, "station_id": station_id, **payload}

    def cancel_minigame(self, role, feedback=""):
        if self.minigames[role] is not None:
            self.minigames[role] = None
            if feedback:
                self.players[role].feedback = feedback

    def _lockpick_tolerance(self, role):
        assist_bonus = _ACT["lockpick_assist_tolerance"] if self.assist[role] else 0.0
        return self.vitals_sys.lockpick_tolerance(role) + assist_bonus

    def _attempt_lockpick_pin(self, role, mg):
        idx = mg["pin"]
        target = mg["targets"][idx]
        # Wait for a fresh E press, so a key still held down cannot slip the next pin.
        mg["pushing"] = mg["armed"] = False
        req = self.lockpicks.get(mg["door_id"], {}).get("required_item", "")
        if abs(mg["height"] - target) <= self._lockpick_tolerance(role):
            mg["pin"] += 1
            mg["height"] = 0.0
            mg["vel_dir"] = 1
            mg["sweet"] = False
            if mg["pin"] >= len(mg["targets"]):
                self.open_doors.add(self.doors[mg["door_mark"]]["id"])
                if req and self.has_item(role, req):
                    self.damage_item(role, req, _ACT["lockpick_unlock_wear"])
                self.minigames[role] = None
                self.push_event(f"{role} lockpicked {mg['door_name']}!", "good")
                for p in self.players.values():
                    p.feedback = f"Unlocked {mg['door_name']}!"
            else:
                mg["feedback"] = f"Click! Pin {mg['pin']}/{len(mg['targets'])} set"
        else:
            mg["height"] = 0.0
            mg["vel_dir"] = 1
            mg["sweet"] = False
            if req and self.has_item(role, req):
                self.damage_item(role, req, _ACT["lockpick_slip_wear"])
            self.add_personal_heat(role, _ACT["lockpick_slip_heat"])
            mg["feedback"] = "Slip! Too loud — hold E and release in the green zone"
            self.emit_noise(
                mg["noise_pos"] or self.players[role].pos,
                _ACT["lockpick_slip_noise"],
                "lockpick_slip",
                maskable=True,
            )

    def update_minigames(self, inputs):
        for role in ROLES:
            mg = self.minigames[role]
            if not mg:
                continue
            if self.is_being_frisked(role):
                self.cancel_minigame(role, "Interrupted by guard")
                continue
            minigames.advance(self, role, mg, inputs)

    def _boxing_reply(self, role, mg, response):
        if mg.get("recovery"):
            return
        mg.update(reply=response, recovery=HZ // 2, cursor=0.0)
        if response == mg["move"]:
            self._trigger_gym_lift(role, mg)
            mg["feedback"] = ["Bloqueado", "Esquiva", "Contra-ataque"][response]
        else:
            mg["hits"] = mg.get("hits", 0) + 1
            mg["feedback"] = "Golpe recebido"
            if mg["hits"] >= _ACT["boxing_ko_hits"]:
                self.cancel_minigame(role, "KO · Recupera a guarda e tenta de novo")

    def _boxing_move(self, role, mg):
        move = random.choice([i for i in range(3) if i != mg.get("move")])
        secs = (
            _ACT["boxing_duration_assist"] if self.assist[role] else _ACT["boxing_duration_normal"]
        )
        duration = int(HZ * secs)
        mg.update(
            move=move,
            duration=duration,
            pulse_ticks=duration,
            cursor=1.0,
            feedback=["Direto ao queixo", "Gancho lateral", "Guarda aberta"][move],
        )

    def _trigger_gym_lift(self, role, mg):
        if mg["station_id"] == "boxing" or mg["zone_min"] <= mg["cursor"] <= mg["zone_max"]:
            mg["reps"] += 1
            mg["last_result"] = "lift"
            mg["pulse_ticks"] = int(0.45 * HZ)
            mg["zone_min"] = min(0.41, mg["zone_min"] + 0.025)
            mg["zone_max"] = max(0.59, mg["zone_max"] - 0.025)
            if mg["reps"] >= mg["target_reps"]:
                self._complete_training(role, mg)
            elif mg["station_id"] == "gym":
                mg["zone_min"], mg["zone_max"] = (0.1, 0.3) if mg["reps"] == 1 else (0.7, 0.9)
                mg["feedback"] = "Desce devagar" if mg["reps"] == 1 else "Última subida"
        else:
            mg["last_result"] = "miss"
            mg["pulse_ticks"] = int(0.35 * HZ)
            mg["feedback"] = "Clang! Hit E or 1 inside the green sweet spot"
            self.emit_noise(
                self.players[role].pos, _ACT["gym_clang_noise"], "gym_clang", maskable=True
            )

    def _complete_training(self, role, mg):
        self.minigames[role] = None
        self.strength_ticks[role] = STRENGTH_DURATION_TICKS
        gain = max(1, 8 >> min(3, self.rest_training[role]))
        self.life.bond(self, role, mg["station_id"])
        self.rest_training[role] += 1
        self.stats[role]["strength"] = min(MAX_STAT, self.stats[role]["strength"] + gain)
        self.energy[role] = max(0.0, self.energy[role] - self.catalog["training"][mg["station_id"]])
        strength = self.stats[role]["strength"]
        self.players[
            role
        ].feedback = f"Treino concluído! +{gain} STR ({strength}) & +STRENGTH (90s)!"
        self.push_event(f"{role} trained at Gym (STR {strength})", "good")

    def _work_requirement(self, role, job_id):
        job = self.catalog["jobs"][job_id]
        if self.bulky[role]:
            return "Drop cargo before working"
        if self.energy[role] < job["energy_cost"]:
            return f"Rest or eat first - need {job['energy_cost']} energy"
        if tool := job.get("tool"):
            key = self.inv_sys.find_carried_by_kind(role, tool)
            if not key:
                return (
                    "Borrow a pickaxe at the rack southwest of the cart"
                    if job_id == "mining"
                    else "Need a garden trowel - yard or commissary"
                )
            if self.items[key]["durability"] < 6:
                return "Repair tool with tape first (H)"
        return ""

    def _rack(self, role):
        player = self.players[role]
        key = self.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
        if key:
            if self.items[key].get("loan"):
                self.inv_sys.consume_item(role, key)
                del self.items[key]
                player.feedback = "Pickaxe returned"
            else:
                player.feedback = "You already have a pickaxe"
            return
        item = self.inv_sys.spawn_crafted_item(role, "flimsy_pickaxe", player.pos)
        if not item:
            player.feedback = "Inventory full"
            return
        item.update(loan=True, delivered=False, contraband=False, name="Loan pickaxe")
        player.feedback = "Take the pickaxe to the ore cart northeast"

    def _check_loan(self, role):
        player = self.players[role]
        if (
            self.sectors.get(self.tile_at(player.pos)) in ("quarry", "changing")
            and role not in self.follow
        ):
            return
        for key in list(self.inventory[role]):
            item = self.items[key]
            if not item.get("loan"):
                continue
            if not item["delivered"] or role in self.follow:
                self.inv_sys.consume_item(role, key)
                del self.items[key]
                player.feedback = (
                    "Loan collected - complete a load before smuggling a pickaxe"
                    if not item["delivered"]
                    else "Pickaxe collected at roll call"
                )
                continue
            heat = _ACT["stolen_pickaxe_heat"]
            item.update(loan=False, contraband=True, name="Stolen pickaxe")
            self.life.report(
                self, key, self.activities["tool_rack"]["position"], "Picareta em falta"
            )
            self.add_personal_heat(role, heat)
            self.emit_noise(player.pos, _ACT["stolen_pickaxe_noise"], "tool_theft")
            self.push_event(f"{role}: stolen pickaxe (+{heat} heat)", "warn")
            player.feedback = "Stolen pickaxe! Dig in the Navigator's cell"

    def _handle_work_bonus(self, role, outcome):
        if outcome not in ("complete", "miss"):
            return
        key = self.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
        self.damage_item(role, key, _SVC["mining_extra_wear"])
        if outcome == "complete":
            extra = _SVC["mining_extra_pay"]
            self.money[role] += extra
            self.cancel_minigame(role, f"Extração extra · +${extra}")
        else:
            self.emit_noise(self.players[role].pos, _SVC["mining_extra_noise"], "work_miss")
            self.cancel_minigame(role, "Falhaste o extra · salário preservado")

    def _handle_work_miss(self, role, job_id, mg):
        self.energy[role] = max(0, self.energy[role] - work.RULES["miss_energy"])
        if job_id in ("harvest", "gardening"):
            self.add_personal_heat(role, _ACT["work_spill_heat"])
            self.wet_until[role] = self.ticks + _ACT["work_spill_wet_seconds"] * HZ
            mg["feedback"] = "Água derramada · pegadas visíveis · +5 suspeita"
        self.emit_noise(self.players[role].pos, _ACT["work_miss_noise"], "work_miss")
        if mg["misses"] >= work.RULES["max_misses"]:
            self.cancel_minigame(role, "Shift failed - too many mistakes")

    def _handle_work_complete(self, role, job_id):
        ok, message = self.economy_sys.complete_job_task(role, job_id, self.vitals_sys)
        self.cancel_minigame(role, message)
        if not ok:
            return
        if tool := self.catalog["jobs"][job_id].get("tool"):
            key = self.inv_sys.find_carried_by_kind(role, tool)
            if self.items[key].get("loan"):
                self.items[key]["delivered"] = True
            self.damage_item(role, key, _ACT["work_tool_wear"])
        if self.shift[role] == job_id:
            bonus = _SVC["shift_task_bonus"]
            self.money[role] += bonus
            message += f" (+${bonus})"
        self.life.bond(self, role, job_id)
        self.economy_sys.adjust_opinion(role, "hustler_1", 3)
        self.push_event(f"{role}: {message}", "good")
        if job_id == "mining":
            extra = _SVC["mining_extra_pay"]
            self.open_minigame(
                role,
                "choice",
                "ore",
                {
                    "title": "CARGA ENTREGUE",
                    "options": ["Guardar salário", f"Arriscar +${extra} · ruído e desgaste"],
                    "feedback": message,
                    "extra": work.start("mining"),
                },
            )
        elif job_id == "workshop":
            cost = _SVC["brace_craft_cost"]
            self.open_minigame(
                role,
                "choice",
                "material",
                {
                    "title": "BANCADA",
                    "options": ["Reparar com fita", f"Escora · fita ou ${cost}"],
                    "feedback": message,
                },
            )
        elif job_id == "kitchen":
            self.open_doors.add("linen_gate")

    def _work_tick(self, role, mg, held, tapped):
        job_id = mg["station_id"]
        station = self.near_activity(role)
        if not station or station["id"] != job_id:
            self.cancel_minigame(role, "Stepped away from station")
            return
        if reason := self._work_requirement(role, job_id):
            self.cancel_minigame(role, reason)
            return
        outcome = work.tick(mg, held, tapped, 1 / HZ)
        if mg.get("bonus_round"):
            self._handle_work_bonus(role, outcome)
        elif outcome == "miss":
            self._handle_work_miss(role, job_id, mg)
        elif outcome == "complete":
            self._handle_work_complete(role, job_id)

    def minigame_view(self, role):
        mg = self.minigames[role]
        if not mg:
            return {}
        return minigames.view(self, role, mg)
