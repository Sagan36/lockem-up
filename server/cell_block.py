"""Authoritative 2D prison simulation coordinator.

Coordinates match lifecycle and delegates simulation mechanics to focused
subsystems under ``server/sim``.
"""

import random
from collections import deque

if __package__:
    from .session import HZ, NAV, ROLES, SMUG, SYMBOLS
    from .sim import (
        CombatSystem,
        CraftingSystem,
        EconomySystem,
        InventorySystem,
        UndergroundSystem,
        VitalsSystem,
        foundations,
        load_catalog,
        prison_life,
    )
    from .sim.activities import Activities
    from .sim.actors import NPC, CameraUnit, Guard, PrisonPlayer
    from .sim.dialogue import DIALOGUE
    from .sim.escapes import Escapes
    from .sim.interactions import Interactions
    from .sim.map_validation import load_map, validate_map
    from .sim.movement import Movement
    from .sim.prisoners import Prisoners
    from .sim.rules import (
        CALLS,
        CROUCH_VISION_FACTOR,
        GAME,
        MEAL_START,
        ROUTINE_CYCLE_TICKS,
        ROUTINE_PHASES,
        SIGNAL_RANGE,
        VOICE_NOISE_CD_TICKS,
        VOICE_NOISE_RADIUS,
    )
    from .sim.security import Security
    from .sim.snapshot import Snapshot
    from .sim.story import Story
    from .sim.vitals import PERSONAL_HEAT_DECAY
    from .sim.world import World
else:
    from session import HZ, NAV, ROLES, SMUG, SYMBOLS
    from sim import (
        CombatSystem,
        CraftingSystem,
        EconomySystem,
        InventorySystem,
        UndergroundSystem,
        VitalsSystem,
        foundations,
        load_catalog,
        prison_life,
    )
    from sim.activities import Activities
    from sim.actors import NPC, CameraUnit, Guard, PrisonPlayer
    from sim.dialogue import DIALOGUE
    from sim.escapes import Escapes
    from sim.interactions import Interactions
    from sim.map_validation import load_map, validate_map
    from sim.movement import Movement
    from sim.prisoners import Prisoners
    from sim.rules import (
        CALLS,
        CROUCH_VISION_FACTOR,
        GAME,
        MEAL_START,
        ROUTINE_CYCLE_TICKS,
        ROUTINE_PHASES,
        SIGNAL_RANGE,
        VOICE_NOISE_CD_TICKS,
        VOICE_NOISE_RADIUS,
    )
    from sim.security import Security
    from sim.snapshot import Snapshot
    from sim.story import Story
    from sim.vitals import PERSONAL_HEAT_DECAY
    from sim.world import World

__all__ = [
    "CROUCH_VISION_FACTOR",
    "CellBlockSession",
    "DIALOGUE",
    "GAME",
    "ROUTINE_CYCLE_TICKS",
    "ROUTINE_PHASES",
    "SIGNAL_RANGE",
    "validate_map",
]


class CellBlockSession(
    World, Movement, Interactions, Activities, Security, Prisoners, Escapes, Story, Snapshot
):
    def __init__(self):
        self._map_data = load_map()
        self._load_map_geometry()
        self._load_map_escapes_and_locks()
        self._load_map_activities_and_events()
        self._path_cache = {}
        self._doors_cache_key = None
        self._doors_cache = frozenset()
        self._doors_src_open = set()
        self._doors_src_occ = set()
        self._doors_src_att = set()
        self.catalog = load_catalog()
        self.vitals_sys = VitalsSystem(ROLES)
        self.inv_sys = InventorySystem(ROLES, SMUG)
        self.crafting_sys = CraftingSystem()
        self.economy_sys = EconomySystem(ROLES)
        self.underground_sys = UndergroundSystem()
        self.combat_sys = CombatSystem()
        self.reset_match()

    def _load_map_geometry(self):
        data = self._map_data
        self.layout = data["layout"]
        self._map_h = len(self.layout)
        self.map_version = data["version"]
        self.seats = {r: tuple(data["flow"]["seats"][r]) for r in ROLES}
        self.queue = {r: tuple(data["flow"]["queue"][r]) for r in ROLES}
        self.spawns = {role: tuple(data["spawns"][role]) for role in ROLES}
        self.starting_doors = data["starting_doors"]
        self.prisoners = data["prisoners"]
        self.doors = data["doors"]
        self.acoustics = data["acoustics"]
        self.sectors = {
            tile: name for name, sector in data["sectors"].items() for tile in sector["tiles"]
        }
        self.inspections = {
            name: point["at"]
            for name, point in data["points"].items()
            if point["kind"] == "inspect"
        }
        self.door_cells = {mark: [] for mark in self.doors}
        for z, line in enumerate(self.layout):
            for x, tile in enumerate(line):
                if tile in self.doors:
                    self.door_cells[tile].append((x + 0.5, z + 0.5))
                elif tile == "P":
                    self.panel_position = (x + 0.5, z + 0.5)
        self._access_cells = tuple(
            (mark, cx, cz)
            for mark, door in self.doors.items()
            if door["access"] != "tutorial"
            for cx, cz in self.door_cells[mark]
        )
        self.blocks = [
            (x, z)
            for z, row in enumerate(self.layout)
            for x, tile in enumerate(row)
            if tile in foundations.BLOCKS
        ]
        self.reunion_point = tuple(float(v) for v in data["points"]["reunion"]["at"])

    def _load_map_escapes_and_locks(self):
        data = self._map_data
        tunnel_spec = data.get("tunnel")
        self.tunnel = (
            {
                "entry": tuple(float(v) for v in tunnel_spec["entry"]),
                "exit": tuple(float(v) for v in tunnel_spec["exit"]),
                "required_item": str(tunnel_spec["required_item"]),
                "stages": int(tunnel_spec.get("stages", 3)),
            }
            if tunnel_spec
            else None
        )
        self.lower = {k: tuple(tunnel_spec[k]) for k in ("lower_entry", "lower_exit", "chute")}
        boat_spec = data.get("boat")
        self.boat = (
            {
                "hull_station": tuple(float(v) for v in boat_spec["hull_station"]),
                "test_station": tuple(float(v) for v in boat_spec["test_station"]),
                "board_pos": tuple(float(v) for v in boat_spec["board_pos"]),
                "required_item": str(boat_spec["required_item"]),
                "positions": int(boat_spec.get("positions", 3)),
            }
            if boat_spec
            else None
        )
        self.lockpicks = {
            door_id: {
                "door_id": door_id,
                "door_mark": str(lp["door_mark"]),
                "name": str(lp.get("name") or self.doors[lp["door_mark"]]["name"]),
                "required_item": str(lp["required_item"]),
                "pins": int(lp.get("pins", 3)),
            }
            for door_id, lp in data.get("lockpicks", {}).items()
        }
        self.cell_locks = {
            lp["door_mark"]: lp
            for lp in self.lockpicks.values()
            if self.doors[lp["door_mark"]]["access"] == "tutorial"
        }

    def _load_map_activities_and_events(self):
        data = self._map_data
        self.activities = {
            act_id: {
                "id": act_id,
                "name": str(spec["name"]),
                "position": tuple(float(v) for v in spec["position"]),
            }
            for act_id, spec in data.get("activities", {}).items()
        }
        self._static_activities = [
            {"id": a["id"], "name": a["name"], "pos": a["position"]}
            for a in self.activities.values()
        ]
        brawl_spec = data.get("brawl")
        self.brawl_spec = (
            {
                "position": tuple(float(v) for v in brawl_spec["position"]),
                "brawlers": tuple(brawl_spec["brawlers"]),
                "radius": float(brawl_spec.get("radius", 9.5)),
                "duration_ticks": int(float(brawl_spec.get("duration", 14.0)) * HZ),
                "cooldown_ticks": int(float(brawl_spec.get("cooldown", 28.0)) * HZ),
            }
            if brawl_spec
            else None
        )
        ps_spec = data.get("power_station")
        self.power_station = (
            {
                "name": str(ps_spec["name"]),
                "position": tuple(float(v) for v in ps_spec["position"]),
                "blackout_ticks": int(float(ps_spec.get("blackout_duration", 25.0)) * HZ),
                "cooldown_ticks": int(float(ps_spec.get("cooldown", 42.0)) * HZ),
            }
            if ps_spec
            else None
        )

    def _reset_story_and_escapes(self):
        self.reading = {}
        self.players = {role: PrisonPlayer(*self.spawns[role]) for role in ROLES}
        self.open_doors = {d["id"] for d in self.doors.values() if d["access"] == "passage"}
        self.mode = "play"
        self.victory = {}
        self.tattoo_open = False
        self.clue_sequence = random.sample(SYMBOLS, 3)
        self.clue = self.clue_sequence[0]
        self.delivered_symbols = set()
        self.panel = "idle"
        self.panel_repaired = False
        self.panel_progress = 0
        self.panel_entered = []
        self.reunion_hold_ticks = 0
        self.reunited = False
        self.active_dialogue = {role: {} for role in ROLES}
        self.revealed_clues = set()
        self.ticks = 0
        self.captures = 0
        self.tunnel_stage = 0
        self.tunnel_stage_progress = 0.0
        self.tunnel_open = False
        self.tunnel_covered = False
        self.tunnel_digger = self.tunnel_mode = ""
        self.tunnel_noise_cd = 0
        self.tunnel_traversed = set()
        self.tunnel_ready = []
        self.boat_timber_delivered = False
        self.boat_target_slot = random.randint(1, self.boat["positions"]) if self.boat else 2
        self.boat_slot = 0
        self.boat_test_result = ""
        self.boat_repaired = False
        self.boat_boarded = set()

    def _reset_subsystems(self, data):
        self.minigames = {role: None for role in ROLES}
        self.lockpick_targets = {
            door_id: [round(random.uniform(0.28, 0.80), 2) for _ in range(spec["pins"])]
            for door_id, spec in self.lockpicks.items()
        }
        self.crouching = dict.fromkeys(ROLES, False)
        self.focus_ticks = dict.fromkeys(ROLES, 0)
        self.vitals_sys.reset()
        self.inv_sys.reset(data.get("items", ()))
        self.underground_sys.reset()
        self.inventory = self.inv_sys.inventory
        self.selected_slot = self.inv_sys.selected_slot
        self.bulky = self.inv_sys.bulky
        self.items = self.inv_sys.items
        self.hp = self.vitals_sys.hp
        self.energy = self.vitals_sys.energy
        self.personal_heat = self.vitals_sys.personal_heat
        self.money = self.vitals_sys.money
        self.stats = self.vitals_sys.stats
        self.frisk_grace = dict.fromkeys(ROLES, 0)
        self.step_noise_cd = dict.fromkeys(ROLES, 0)
        self.strength_ticks = dict.fromkeys(ROLES, 0)
        self.tray_cover_ticks = dict.fromkeys(ROLES, 0)
        self.favors = dict.fromkeys(ROLES, 0)
        self.assist = dict.fromkeys(ROLES, False)
        self.wet_until = dict.fromkeys(ROLES, 0)
        self.footprints = deque(maxlen=32)
        self.swing_until = dict.fromkeys(ROLES, 0)
        self.pool_cd = dict.fromkeys(ROLES, 0)
        self.speaking = dict.fromkeys(ROLES, False)
        self.voice_noise_cd = dict.fromkeys(ROLES, 0)
        self.events = deque(maxlen=5)

    def _reset_world_entities(self, data):
        self.npcs = [NPC(spec, i) for i, spec in enumerate(data.get("npcs", ()))]
        self.npc_by_id = {npc.id: npc for npc in self.npcs}
        self.economy_sys.reset([npc.id for npc in self.npcs])
        self.brawl_active_ticks = self.brawl_cd_ticks = self.brawl_noise_cd = 0
        self.brawl_cycle_triggered = -1
        self.brawl_seed_offset = (MEAL_START + random.randint(8, 24)) * HZ
        self.cameras = [CameraUnit(spec, i) for i, spec in enumerate(data.get("cameras", ()))]
        self.heat = 0.0
        self.blackout_ticks = self.power_cd_ticks = 0
        self.camera_alarms = self.radio_dispatches = 0
        self.guards_disabled = self.doors_override = False
        self.day_start = self.arrival_ticks = self.slow_until = self.emergency_until = 0
        self.schedule = ""
        self.sleeping, self.attended, self.follow, self.absent = set(), set(), set(), set()
        self.escort_paths, self.alert_until, self.dig_target, self.escorts = {}, {}, {}, {}
        self.follow_hold = dict.fromkeys(ROLES, 0)
        self.shift = dict.fromkeys(ROLES, "")
        self.permits = dict.fromkeys(ROLES, 0)
        self.rest_training = dict.fromkeys(ROLES, 0)
        self.life = prison_life.PrisonLife(ROLES, HZ)
        self.impound = {r: [] for r in ROLES}
        self.clues = {r: set() for r in ROLES}
        self.linen = dict.fromkeys(ROLES, 0)
        self.hatch = []
        self.signal_until = dict.fromkeys(ROLES, 0)
        self.pipe_message = dict.fromkeys(ROLES, "")
        self.soil = dict.fromkeys(ROLES, 0)
        self.training_assist = set()
        self.occupied_doors = set()
        self.last_open = set(self.open_doors)
        self.logbook = []
        self.items["service_key"]["state"] = "cabinet"
        self.guards = [Guard(spec) for spec in data.get("guards", ())]

    def _reset_world_props(self, data):
        self.stashes = {
            s["id"]: {
                "id": s["id"],
                "name": s["name"],
                "position": tuple(float(v) for v in s["position"]),
                "capacity": int(s.get("capacity", 2)),
                "items": [],
            }
            for s in data.get("stashes", ())
        }
        self.pass_throughs = {
            s["id"]: {
                "id": s["id"],
                "name": s["name"],
                "position": tuple(float(v) for v in s["position"]),
                "item": "",
            }
            for s in data.get("pass_throughs", ())
        }
        self.distractors = {
            s["id"]: {
                "id": s["id"],
                "name": s["name"],
                "position": tuple(float(v) for v in s["position"]),
                "radius": float(s["radius"]),
                "duration_ticks": int(float(s["duration"]) * HZ),
                "cooldown_ticks": int(float(s["cooldown"]) * HZ),
                "active_ticks": 0,
                "cd_ticks": 0,
            }
            for s in data.get("distractors", ())
        }
        self.ambient_masks = [
            {
                "id": s["id"],
                "name": s["name"],
                "position": tuple(float(v) for v in s["position"]),
                "radius": float(s["radius"]),
                "cycle_ticks": int(float(s["cycle"]) * HZ),
                "active_ticks": int(float(s["active"]) * HZ),
            }
            for s in data.get("ambient_masks", ())
        ]
        self.noises = []
        self._doors_cache_key = None

    def reset_match(self):
        data = self._map_data
        self._reset_story_and_escapes()
        self._reset_subsystems(data)
        self._reset_world_entities(data)
        self._reset_world_props(data)

    def _handle_debug_toggles(self, inputs):
        presses = inputs.get(NAV, {}).get("press", ())
        if "toggle_doors" in presses:
            self.doors_override = not self.doors_override
            if not self.doors_override:
                for role, player in self.players.items():
                    in_other_cell = (
                        self.tile_at(player.pos) == "." and abs(player.x - self.spawns[role][0]) > 3
                    )
                    if not self.reunited or in_other_cell or not self.can_stand(*player.pos):
                        player.x, player.z = self.spawns[role]
                        self.cancel_minigame(role)
                        self.reading.pop(role, None)
                        self._sync_carried_positions(role)
            self.push_event(
                "Debug: doors open" if self.doors_override else "Door rules restored", "warn"
            )
        if "toggle_guards" in presses:
            self.escorts.clear()
            self.guards_disabled = not self.guards_disabled
            self.guards = (
                [] if self.guards_disabled else [Guard(spec) for spec in self._map_data["guards"]]
            )
            if self.life.shift:
                for guard in self.guards:
                    self.life.assign(guard)
            self.push_event(
                "Debug: guards off" if self.guards_disabled else "Patrols restored", "warn"
            )

    def _tick_timers(self, inputs):
        for role in ROLES:
            player = self.players[role]
            if player.feedback_ticks > 0:
                player.feedback_ticks -= 1
                if player.feedback_ticks == 0:
                    player.feedback = ""
            for counter in (
                self.frisk_grace,
                self.step_noise_cd,
                self.strength_ticks,
                self.tray_cover_ticks,
                self.pool_cd,
                self.voice_noise_cd,
            ):
                if counter[role] > 0:
                    counter[role] -= 1
            is_speaking = "noise" in inputs.get(role, {}).get("held", ())
            self.speaking[role] = is_speaking
            if is_speaking and self.voice_noise_cd[role] <= 0:
                self.emit_noise(player.pos, VOICE_NOISE_RADIUS, "voice", maskable=True)
                self.voice_noise_cd[role] = VOICE_NOISE_CD_TICKS
        for dist in self.distractors.values():
            if dist["active_ticks"] > 0:
                dist["active_ticks"] -= 1
            if dist["cd_ticks"] > 0:
                dist["cd_ticks"] -= 1
        if self.blackout_ticks > 0:
            self.blackout_ticks -= 1
            if self.blackout_ticks == 0:
                for p in self.players.values():
                    p.feedback = "Backup power restored · CCTV & Watchtower Spotlight back ONLINE!"
        if self.power_cd_ticks > 0:
            self.power_cd_ticks -= 1
        for role in ROLES:
            chased = any(
                g.target_role == role and g.state in ("curious", "investigating", "frisking")
                for g in self.guards
            )
            if self.personal_heat[role] > 0.0 and not chased:
                self.add_personal_heat(role, -PERSONAL_HEAT_DECAY / HZ)
        if self.heat > 0.0 and not any(
            g.state in ("investigating", "frisking") for g in self.guards
        ):
            self.heat = max(0.0, self.heat - 0.012 / HZ)
        self.noises = [n for n in self.noises if n["ttl"] > 1]
        for noise in self.noises:
            noise["ttl"] -= 1

    def _tick_players(self, inputs):
        self.attended.clear()
        for role, player in self.players.items():
            held = inputs.get(role, {}).get("held", ())
            if self.schedule in CALLS or (role in self.absent and role in self.escorts):
                held = self._escort_move(role, held)
            previous = player.pos
            self.move(role, held)
            if (
                self.ticks < self.wet_until[role]
                and self.ticks % 16 == 0
                and previous != player.pos
            ):
                dx = 0.08 if self.ticks % 32 else -0.08
                self.footprints.append((player.x + dx, player.z, self.ticks))
            if role in self.absent and self._arrived(role):
                self.absent.discard(role)
                self.follow.discard(role)
                self.escort_paths.pop(role, None)
                if officer := self.escorts.pop(role, None):
                    officer.state = "patrol"
            self._check_loan(role)
            if role in self.reading and self.near_inspection(player.pos) != self.reading[role]:
                del self.reading[role]
        if self.panel in ("active", "error") and not self.near_panel():
            self.panel = "idle"
        sight = self.partner_visible()
        for role in ROLES:
            for action in inputs.get(role, {}).get("press", ()):
                near = self.near_activity(role)
                if (
                    action == "use"
                    and self.schedule in CALLS
                    and not self.underground(role)
                    and not self.minigames[role]
                    and near
                    and near["id"] not in ("locker", "tool_rack")
                ):
                    continue
                self.act(role, action, sight)

    def tick(self, inputs):
        menu = inputs.get("menu", "")
        self._handle_debug_toggles(inputs)
        if menu == "restart":
            self.reset_match()
            return
        if menu == "pause" and self.mode == "play":
            self.mode = "paused"
            return
        if menu == "play" and self.mode == "paused":
            self.mode = "play"
            return
        if self.mode in ("won", "paused"):
            return
        self.ticks += 1
        phase, _ = self.routine_state()
        self._schedule_change(phase if self.reunited and not self.doors_override else "")
        self._hold_thresholds()
        if self.schedule in CALLS:
            if all(self._arrived(r) for r in ROLES):
                self.arrival_ticks += 1
                if self.arrival_ticks >= 3 * HZ:
                    self.day_start -= round(self.routine_state()[1] * HZ)
                    phase, _ = self.routine_state()
                    self._schedule_change(phase)
            else:
                self.arrival_ticks = 0
        self._tick_timers(inputs)
        self._tick_players(inputs)
        self.update_minigames(inputs)
        self.update_reunion(inputs)
        self.update_dialogue()
        self.update_tunnel(inputs)
        if self.mode == "won":
            return
        phase, _ = self.routine_state()
        self.update_npcs_and_brawl(phase)
        self.update_cameras(phase)
        if self.schedule not in CALLS:
            self.update_guards(phase)
