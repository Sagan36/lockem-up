"""Authoritative 2D prison simulation (Tier 1): movement, sight, accesses, routine,
guards with 4-level suspicion & frisking, social camouflage, 3-weight inventory,
asymmetric roles, and acoustics.
"""

import json
import math
import random
from collections import deque
from functools import lru_cache
from pathlib import Path
from typing import NamedTuple

if __package__:
    from .session import HZ, NAV, ROLES, SIGNALS, SMUG, SYMBOLS, Player, intersects
else:
    from session import HZ, NAV, ROLES, SIGNALS, SMUG, SYMBOLS, Player, intersects


GAME = "cell-block-1"
MAP_PATH = Path(__file__).resolve().parents[1] / "game" / "maps" / "cell_block.json"
SPEED = 4.8  # Cells per second.
CROUCH_FACTOR = 0.58
BULKY_FACTOR = 0.65
RADIUS = 0.30
REACH = 1.65
SIGHT_RANGE = 10.0
OPAQUE_TILES = "#XFU "
SOLID_TILES = OPAQUE_TILES + "|=PTKLOQ~"

ROUTINE_PHASES = (
    ("free_time", 45.0),
    ("meal_time", 35.0),
    ("lockdown", 25.0),
)
ROUTINE_CYCLE_TICKS = sum(int(duration * HZ) for _, duration in ROUTINE_PHASES)
FOCUS_READY_TICKS = int(0.6 * HZ)
FRISK_TICKS = int(1.4 * HZ)
FRISK_GRACE_TICKS = int(4.0 * HZ)
MASK_NOISE_FACTOR = 0.45
MAX_POCKET_ITEMS = 2
DIG_FAST_SECONDS = 3.0
DIG_QUIET_SECONDS = 6.0
TUNNEL_EXIT_RADIUS = 2.4
STRENGTH_DURATION_TICKS = int(90.0 * HZ)
STRENGTH_BULKY_FACTOR = 0.92
STRENGTH_DIG_MULT = 1.40
TRAY_ALIBI_TICKS = int(45.0 * HZ)
POOL_FAVOR_CD_TICKS = int(20.0 * HZ)
CAFETERIA_OPTIONS = ("Green Salad", "Hearty Stew", "Mashed Potatoes")
HEAT_LABELS = {1: "CALM", 2: "SUSPICIOUS", 3: "ALERT", 4: "HIGH ALERT", 5: "SHAKEDOWN"}
RADIO_CALL_TICKS = int(2.0 * HZ)
RADIO_CD_TICKS = int(16.0 * HZ)
BLACKOUT_FOV_DEG = 52.0
BLACKOUT_FOV_COS = math.cos(math.radians(BLACKOUT_FOV_DEG * 0.5))
VOICE_RANGE_2D = 12.0
VOICE_NOISE_RADIUS = 7.2
VOICE_NOISE_CD_TICKS = int(0.65 * HZ)


class Point(NamedTuple):
    x: float
    z: float


@lru_cache(maxsize=1)
def load_map():
    with MAP_PATH.open(encoding="utf-8") as source:
        data = json.load(source)
    validate_map(data)
    return data


def validate_map(data):
    rows = data["layout"]
    if not rows or not rows[0] or any(len(row) != len(rows[0]) for row in rows):
        raise ValueError("Invalid prison map dimensions")
    tiles = {(x, z): mark for z, row in enumerate(rows) for x, mark in enumerate(row)}
    used = set(tiles.values())
    doors = data["doors"]
    declared = [mark for sector in data["sectors"].values() for mark in sector["tiles"]]
    if len(set(declared)) != len(declared) or used - set(declared) - set(SOLID_TILES):
        raise ValueError("Prison map has unknown or ambiguous tiles")
    if not {"n", "s", "A", "B", "Y"} <= doors.keys() or set(data["starting_doors"]) != set(ROLES):
        raise ValueError("Prison map is missing tutorial doors")
    door_ids = set()
    for mark, door in doors.items():
        if (mark not in used or mark not in declared or mark in SOLID_TILES
                or door["id"] in door_ids
                or door["access"] not in {"tutorial", "passage", "manual", "restricted"}):
            raise ValueError(f"Invalid prison door {mark}")
        door_ids.add(door["id"])
        cells = {(x, z) for (x, z), tile in tiles.items() if tile == mark}
        x, z = min(cells)
        if not any(cells == {(x + i * dx, z + i * dz) for i in range(len(cells))}
                   for dx, dz in ((1, 0), (0, 1))):
            raise ValueError(f"Prison door {mark} must occupy one contiguous threshold")
    for role, mark in data["starting_doors"].items():
        if mark not in doors or doors[mark]["access"] != "tutorial":
            raise ValueError(f"Invalid starting door for {role}")
    if sum(mark == "P" for mark in tiles.values()) != 1:
        raise ValueError("Prison map needs one tutorial panel")

    def floor_cell(position):
        return tuple(math.floor(value) for value in position)

    def free(position):
        for z in range(math.floor(position[1] - RADIUS), math.floor(position[1] + RADIUS) + 1):
            for x in range(math.floor(position[0] - RADIUS), math.floor(position[0] + RADIUS) + 1):
                mark = tiles.get((x, z), "#")
                if mark in SOLID_TILES or doors.get(mark, {}).get("access") == "restricted":
                    return False
        return True

    def reachable(start, blocked):
        seen = {start}
        queue = deque([start])
        while queue:
            x, z = queue.popleft()
            for neighbor in ((x - 1, z), (x + 1, z), (x, z - 1), (x, z + 1)):
                if neighbor not in seen and tiles.get(neighbor, "#") not in blocked:
                    seen.add(neighbor)
                    queue.append(neighbor)
        return seen

    blocked = set(SOLID_TILES) | {mark for mark, door in doors.items() if door["access"] == "restricted"}
    checkpoint = data["points"]["reunion"]
    if checkpoint["kind"] != "checkpoint" or tiles.get(floor_cell(checkpoint["at"])) != "m":
        raise ValueError("The reunion checkpoint must be in the lower corridor")
    connected = reachable(floor_cell(checkpoint["at"]), blocked)
    for role in ROLES:
        spawn = data["spawns"][role]
        start = floor_cell(spawn)
        if not free(spawn) or tiles.get(start) != "." or start not in connected:
            raise ValueError(f"Invalid or disconnected spawn for {role}")
        closed = reachable(start, blocked | set(doors))
        opened = reachable(start, blocked | (set(doors) - {data["starting_doors"][role]}))
        if any(tiles[cell] != "." for cell in closed) or not any(tiles[cell] == ":" for cell in opened):
            raise ValueError(f"Starting door does not connect the cell and gallery for {role}")
    for sector_id, sector in data["sectors"].items():
        anchor = sector["anchor"]
        cell = floor_cell(anchor)
        if not free(anchor) or cell not in connected or tiles[cell] not in sector["tiles"]:
            raise ValueError(f"Invalid or disconnected sector {sector_id}")
    for name, point in data["points"].items():
        if (point["kind"] not in {"checkpoint", "sign", "contact", "inspect"}
                or not free(point["at"]) or floor_cell(point["at"]) not in connected):
            raise ValueError(f"Invalid or disconnected map point {name}")
    for name, position in data["prisoners"].items():
        if not all(free((position[0] + offset, position[1])) for offset in (-0.65, 0.65)):
            raise ValueError(f"Invalid prisoner spawn {name}")
    for name, waypoints in data["patrols"].items():
        if len(waypoints) < 2 or any(not free(p) or floor_cell(p) not in connected for p in waypoints):
            raise ValueError(f"Invalid or disconnected patrol {name}")
    acoustics = data["acoustics"]
    if set(acoustics) != {"wall", "bars", "closed_door", "open_door", "cover"} or any(
        not 0 <= value <= 1 for value in acoustics.values()
    ):
        raise ValueError("Invalid prison acoustics")
    tunnel = data.get("tunnel")
    if tunnel is not None:
        for key in ("entry", "exit"):
            pos = tunnel[key]
            if not free(pos) or floor_cell(pos) not in connected:
                raise ValueError(f"Invalid or disconnected tunnel {key}")
    boat = data.get("boat")
    if boat is not None:
        for key in ("hull_station", "test_station"):
            pos = boat[key]
            if not free(pos) or floor_cell(pos) not in connected:
                raise ValueError(f"Invalid or disconnected boat {key}")
    for door_id, lp in data.get("lockpicks", {}).items():
        if lp.get("door_mark") not in doors or doors[lp["door_mark"]]["id"] != door_id:
            raise ValueError(f"Invalid lockpick door {door_id}")
    for act_id, spec in data.get("activities", {}).items():
        pos = spec["position"]
        if not free(pos) or floor_cell(pos) not in connected:
            raise ValueError(f"Invalid or disconnected activity {act_id}")
    brawl = data.get("brawl")
    if brawl is not None:
        pos = brawl["position"]
        if not free(pos) or floor_cell(pos) not in connected:
            raise ValueError("Invalid or disconnected brawl position")
    for npc in data.get("npcs", ()):
        for key in ("home", "yard", "canteen"):
            pos = npc[key]
            if not free(pos):
                raise ValueError(f"Invalid NPC {npc['id']} {key} position")
    ps = data.get("power_station")
    if ps is not None:
        if not free(ps["position"]) or floor_cell(ps["position"]) not in connected:
            raise ValueError("Invalid or disconnected power_station")
    for cam in data.get("cameras", ()):
        if not free(cam["position"]):
            raise ValueError(f"Invalid camera {cam['id']} position")


class Guard:
    def __init__(self, spec):
        self.id = spec["id"]
        self.name = spec["name"]
        self.sector = spec["sector"]
        self.speed = float(spec["speed"])
        self.vision_range = float(spec["vision_range"])
        self.fov_cos = math.cos(math.radians(float(spec["fov_deg"]) * 0.5))
        self.fov_deg = float(spec["fov_deg"])
        self.hearing_range = float(spec["hearing_range"])
        self.pause_duration = int(float(spec["pause"]) * HZ)
        self.waypoints = [tuple(float(v) for v in wp) for wp in spec["waypoints"]]
        self.reset()

    def reset(self):
        self.x, self.z = self.waypoints[0]
        self.wp_index = 1 % len(self.waypoints)
        nxt = self.waypoints[self.wp_index]
        dx, dz = nxt[0] - self.x, nxt[1] - self.z
        length = math.hypot(dx, dz) or 1.0
        self.dir_x, self.dir_z = dx / length, dz / length
        self.pause_ticks = 0
        self.state = "patrol"
        self.suspicion = 0.0
        self.target = None
        self.target_role = ""
        self.alert_ticks = 0
        self.frisk_role = ""
        self.frisk_ticks = 0
        self.radio_ticks = 0
        self.radio_cd = 0

    @property
    def pos(self):
        return (self.x, self.z)

    def face(self, tx, tz):
        dx, dz = tx - self.x, tz - self.z
        length = math.hypot(dx, dz)
        if length > 1e-4:
            self.dir_x, self.dir_z = dx / length, dz / length


class NPC:
    def __init__(self, spec, index):
        self.id = spec["id"]
        self.name = spec["name"]
        self.archetype = spec["archetype"]
        self.home = tuple(float(v) for v in spec["home"])
        self.yard = tuple(float(v) for v in spec["yard"])
        self.canteen = tuple(float(v) for v in spec["canteen"])
        self.cell_bound = self.id in ("left_inner", "left_outer", "right_inner", "right_outer")
        self.index = index
        self.reset()

    def reset(self):
        start = self.home if self.cell_bound else self.yard
        self.x, self.z = start
        self.dir_x, self.dir_z = 0.0, 1.0
        self.state = "idle"
        self.path = []
        self.goal_cell = None

    @property
    def pos(self):
        return (self.x, self.z)


class CameraUnit:
    def __init__(self, spec, index):
        self.id = spec["id"]
        self.name = spec["name"]
        self.kind = spec.get("kind", "cctv")
        self.x, self.z = float(spec["position"][0]), float(spec["position"][1])
        self.base_rad = math.radians(float(spec["base_angle"]))
        self.sweep_rad = math.radians(float(spec["sweep_deg"]))
        self.range = float(spec["range"])
        self.fov_deg = float(spec["fov_deg"])
        self.fov_cos = math.cos(math.radians(self.fov_deg * 0.5))
        self.speed = float(spec["speed"])
        self.phase_offset = index * 1.7
        self.reset()

    def reset(self):
        self.angle_rad = self.base_rad
        self.dir_x = math.cos(self.angle_rad)
        self.dir_z = math.sin(self.angle_rad)
        self.alert = 0.0
        self.alarm_cd = 0
        self.spotted_role = ""

    @property
    def pos(self):
        return (self.x, self.z)


class CellBlockSession:
    def __init__(self):
        self._map_data = load_map()
        self.layout = self._map_data["layout"]
        self.map_version = self._map_data["version"]
        self.spawns = {role: tuple(self._map_data["spawns"][role]) for role in ROLES}
        self.starting_doors = self._map_data["starting_doors"]
        self.prisoners = self._map_data["prisoners"]
        self.doors = self._map_data["doors"]
        self.acoustics = self._map_data["acoustics"]
        self.sectors = {tile: name for name, sector in self._map_data["sectors"].items() for tile in sector["tiles"]}
        self.inspections = {name: point["at"] for name, point in self._map_data["points"].items()
                            if point["kind"] == "inspect"}
        self.door_cells = {mark: [] for mark in self.doors}
        for z, line in enumerate(self.layout):
            for x, tile in enumerate(line):
                if tile in self.doors:
                    self.door_cells[tile].append((x + 0.5, z + 0.5))
                elif tile == "P":
                    self.panel_position = (x + 0.5, z + 0.5)
        tunnel_spec = self._map_data.get("tunnel")
        self.tunnel = {
            "entry": tuple(float(v) for v in tunnel_spec["entry"]),
            "exit": tuple(float(v) for v in tunnel_spec["exit"]),
            "required_item": str(tunnel_spec["required_item"]),
            "stages": int(tunnel_spec.get("stages", 3)),
        } if tunnel_spec else None
        boat_spec = self._map_data.get("boat")
        self.boat = {
            "hull_station": tuple(float(v) for v in boat_spec["hull_station"]),
            "test_station": tuple(float(v) for v in boat_spec["test_station"]),
            "board_pos": tuple(float(v) for v in boat_spec["board_pos"]),
            "required_item": str(boat_spec["required_item"]),
            "positions": int(boat_spec.get("positions", 3)),
        } if boat_spec else None
        self.lockpicks = {}
        for door_id, lp in self._map_data.get("lockpicks", {}).items():
            self.lockpicks[door_id] = {
                "door_id": door_id,
                "door_mark": str(lp["door_mark"]),
                "required_item": str(lp["required_item"]),
                "pins": int(lp.get("pins", 3)),
            }
        self.activities = {}
        for act_id, spec in self._map_data.get("activities", {}).items():
            self.activities[act_id] = {
                "id": act_id,
                "name": str(spec["name"]),
                "position": tuple(float(v) for v in spec["position"]),
            }
        brawl_spec = self._map_data.get("brawl")
        self.brawl_spec = {
            "position": tuple(float(v) for v in brawl_spec["position"]),
            "brawlers": tuple(brawl_spec["brawlers"]),
            "radius": float(brawl_spec.get("radius", 9.5)),
            "duration_ticks": int(float(brawl_spec.get("duration", 14.0)) * HZ),
            "cooldown_ticks": int(float(brawl_spec.get("cooldown", 28.0)) * HZ),
        } if brawl_spec else None
        ps_spec = self._map_data.get("power_station")
        self.power_station = {
            "name": str(ps_spec["name"]),
            "position": tuple(float(v) for v in ps_spec["position"]),
            "blackout_ticks": int(float(ps_spec.get("blackout_duration", 25.0)) * HZ),
            "cooldown_ticks": int(float(ps_spec.get("cooldown", 42.0)) * HZ),
        } if ps_spec else None
        self._path_cache = {}
        self.reset_match()

    def reset_match(self):
        data = self._map_data
        self.reading = {}
        self.players = {role: Player(*self.spawns[role]) for role in ROLES}
        self.open_doors = {door["id"] for door in self.doors.values() if door["access"] == "passage"}
        self.mode = "play"
        self.victory = {}
        self.clue = random.choice(SYMBOLS)
        self.tattoo_open = False
        self.clue_delivered = False
        self.panel = "idle"
        self.reunited = False
        self.ticks = 0
        self.captures = 0

        # Tunnel escape route state.
        self.tunnel_stage = 0
        self.tunnel_stage_progress = 0.0
        self.tunnel_open = False
        self.tunnel_covered = False
        self.tunnel_digger = ""
        self.tunnel_mode = ""
        self.tunnel_noise_cd = 0
        self.tunnel_traversed = set()
        self.tunnel_ready = []

        # Boat escape route state.
        self.boat_timber_delivered = False
        self.boat_target_slot = random.randint(1, self.boat["positions"]) if self.boat else 2
        self.boat_slot = 0
        self.boat_test_result = ""
        self.boat_repaired = False
        self.boat_boarded = set()

        # Unified real-time minigame state per player + lockpick pin targets.
        self.minigames = {role: None for role in ROLES}
        self.lockpick_targets = {
            door_id: [round(random.uniform(0.28, 0.80), 2) for _ in range(spec["pins"])]
            for door_id, spec in self.lockpicks.items()
        }

        # Tier 1 player state extensions + Phase 2 Buffs & Favors Economy.
        self.crouching = {role: False for role in ROLES}
        self.focus_ticks = {role: 0 for role in ROLES}
        self.inventory = {role: [] for role in ROLES}
        self.bulky = {role: "" for role in ROLES}
        self.frisk_grace = {role: 0 for role in ROLES}
        self.step_noise_cd = {role: 0 for role in ROLES}
        self.strength_ticks = {role: 0 for role in ROLES}
        self.tray_cover_ticks = {role: 0 for role in ROLES}
        self.favors = {role: 0 for role in ROLES}
        self.pool_cd = {role: 0 for role in ROLES}
        self.speaking = {role: False for role in ROLES}
        self.voice_noise_cd = {role: 0 for role in ROLES}
        self.events = deque(maxlen=5)

        # Living Prison: 18 NPCs & Canteen Brawl event state.
        self.npcs = [NPC(spec, i) for i, spec in enumerate(data.get("npcs", ()))]
        self.npc_by_id = {npc.id: npc for npc in self.npcs}
        self.brawl_active_ticks = 0
        self.brawl_cd_ticks = 0
        self.brawl_noise_cd = 0
        self.brawl_cycle_triggered = -1
        self.brawl_seed_offset = random.randint(int(48 * HZ), int(58 * HZ))

        # Systemic Security: CCTV, Coastal Spotlight, Blackout, Prison Heat (1-5) & Radio.
        self.cameras = [CameraUnit(spec, i) for i, spec in enumerate(data.get("cameras", ()))]
        self.heat = 0.0
        self.blackout_ticks = 0
        self.power_cd_ticks = 0
        self.camera_alarms = 0
        self.radio_dispatches = 0

        # Tier 1 world entities.
        self.guards = [Guard(spec) for spec in data.get("guards", ())]
        self.items = {}
        for spec in data.get("items", ()):
            pos = tuple(float(v) for v in spec["position"])
            self.items[spec["id"]] = {
                "id": spec["id"],
                "name": spec["name"],
                "category": spec["category"],
                "origin": pos,
                "position": pos,
                "state": "world",
                "holder": "",
            }
        self.stashes = {}
        for spec in data.get("stashes", ()):
            self.stashes[spec["id"]] = {
                "id": spec["id"],
                "name": spec["name"],
                "position": tuple(float(v) for v in spec["position"]),
                "capacity": int(spec.get("capacity", 2)),
                "items": [],
            }
        self.pass_throughs = {}
        for spec in data.get("pass_throughs", ()):
            self.pass_throughs[spec["id"]] = {
                "id": spec["id"],
                "name": spec["name"],
                "position": tuple(float(v) for v in spec["position"]),
                "item": "",
            }
        self.distractors = {}
        for spec in data.get("distractors", ()):
            self.distractors[spec["id"]] = {
                "id": spec["id"],
                "name": spec["name"],
                "position": tuple(float(v) for v in spec["position"]),
                "radius": float(spec["radius"]),
                "duration_ticks": int(float(spec["duration"]) * HZ),
                "cooldown_ticks": int(float(spec["cooldown"]) * HZ),
                "active_ticks": 0,
                "cd_ticks": 0,
            }
        self.ambient_masks = []
        for spec in data.get("ambient_masks", ()):
            self.ambient_masks.append({
                "id": spec["id"],
                "name": spec["name"],
                "position": tuple(float(v) for v in spec["position"]),
                "radius": float(spec["radius"]),
                "cycle_ticks": int(float(spec["cycle"]) * HZ),
                "active_ticks": int(float(spec["active"]) * HZ),
            })
        self.noises = []

    # --- Geometry & Visibility ---

    def tile(self, x, z):
        if 0 <= z < len(self.layout) and 0 <= x < len(self.layout[z]):
            return self.layout[z][x]
        return "#"

    def tile_at(self, position):
        return self.tile(*(math.floor(value) for value in position))

    def closed(self, tile):
        return tile in self.doors and self.doors[tile]["id"] not in self.open_doors

    def can_stand(self, x, z):
        for row in range(math.floor(z - RADIUS), math.floor(z + RADIUS) + 1):
            for column in range(math.floor(x - RADIUS), math.floor(x + RADIUS) + 1):
                tile = self.tile(column, row)
                if tile in SOLID_TILES or self.closed(tile):
                    return False
        return True

    def can_see(self, start, end, through_door=None, max_range=SIGHT_RANGE):
        if math.dist(start, end) > max_range:
            return False
        a, b = Point(*start), Point(*end)
        for z in range(math.floor(min(a.z, b.z)), math.floor(max(a.z, b.z)) + 1):
            for x in range(math.floor(min(a.x, b.x)), math.floor(max(a.x, b.x)) + 1):
                tile = self.tile(x, z)
                opaque = tile in OPAQUE_TILES or (tile != through_door and self.closed(tile))
                if opaque and intersects(a, b, (x + 0.5, z + 0.5, 1, 1)):
                    return False
        return True

    def partner_visible(self):
        a, b = (self.players[role].pos for role in ROLES)
        return (all(self.tile_at(pos) in self.sectors and self.tile_at(pos) != "." for pos in (a, b))
                and self.can_see(a, b))

    def acoustic_transmission(self, start, end):
        """Return transmission factor in [0, 1] using map acoustics along the line."""
        a, b = Point(*start), Point(*end)
        factor = 1.0
        for z in range(math.floor(min(a.z, b.z)), math.floor(max(a.z, b.z)) + 1):
            for x in range(math.floor(min(a.x, b.x)), math.floor(max(a.x, b.x)) + 1):
                tile = self.tile(x, z)
                if tile == "#":
                    mult = self.acoustics["wall"]
                elif tile in "|=":
                    mult = self.acoustics["bars"]
                elif tile in "XFU":
                    mult = self.acoustics["cover"]
                elif tile in self.doors:
                    mult = self.acoustics["closed_door"] if self.closed(tile) else self.acoustics["open_door"]
                else:
                    continue
                if mult < 1.0 and intersects(a, b, (x + 0.5, z + 0.5, 1, 1)):
                    factor *= mult
        return factor

    # --- Routine & Social Stealth ---

    def routine_state(self):
        offset = self.ticks % ROUTINE_CYCLE_TICKS
        for name, duration in ROUTINE_PHASES:
            span = int(duration * HZ)
            if offset < span:
                return name, (span - offset) / HZ
            offset -= span
        return ROUTINE_PHASES[0][0], ROUTINE_PHASES[0][1]

    def sector_access(self, role, phase=None):
        if phase is None:
            phase, _ = self.routine_state()
        pos = self.players[role].pos
        in_cell = self.tile_at(pos) == "."
        sector = self.sectors.get(self.tile_at(pos), "cell_block")
        if phase == "free_time":
            if self.heat_level() >= 5 and sector in ("security", "maintenance", "storage", "perimeter"):
                return "restricted"
            return "allowed"
        if phase == "meal_time":
            if (sector == "cell_block" and not in_cell) or sector == "security":
                return "restricted" if self.heat_level() >= 5 else "tolerated"
            return "allowed"
        # Lockdown: only own cell is allowed.
        return "allowed" if in_cell else "restricted"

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
        return bool(self.power_station) and math.dist(self.players[role].pos, self.power_station["position"]) <= REACH

    def push_event(self, text, level="info"):
        if not text:
            return
        if self.events and self.events[-1]["text"] == text and self.ticks - self.events[-1]["tick"] < int(1.5 * HZ):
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
        eff_r = VOICE_NOISE_RADIUS * (MASK_NOISE_FACTOR if self.is_masked(pos) else 1.0)
        for guard in self.guards:
            dist = math.dist(guard.pos, pos)
            if dist <= min(eff_r, guard.hearing_range) * max(0.35, self.acoustic_transmission(pos, guard.pos)):
                return True
        return False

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
        self.power_cd_ticks = self.power_station["blackout_ticks"] + self.power_station["cooldown_ticks"]
        self.add_heat(0.8)
        for cam in self.cameras:
            cam.alert = 0.0
            cam.spotted_role = ""
        self.emit_noise(self.power_station["position"], 7.2, "power_down", maskable=False)
        dur_s = int(self.blackout_ticks // HZ)
        self.push_event(f"BLACKOUT ({dur_s}s) by {role}! CCTV & Spotlight OFFLINE", "alert")
        for p in self.players.values():
            p.feedback = f"BLACKOUT ({dur_s}s) by {role}! CCTV & Watchtower Spotlight OFFLINE!"

    def update_cameras(self, phase):
        powered = self.blackout_ticks <= 0
        if not powered:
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
            cam.angle_rad = cam.base_rad + math.sin(self.ticks / HZ * cam.speed * speed_mult + cam.phase_offset) * (cam.sweep_rad * 0.5)
            cam.dir_x = math.cos(cam.angle_rad)
            cam.dir_z = math.sin(cam.angle_rad)

            spotted = ""
            for role in ROLES:
                if self.frisk_grace[role] > 0:
                    continue
                pos = self.players[role].pos
                dist = math.dist(cam.pos, pos)
                if dist > cam.range:
                    continue
                if dist > 0.35:
                    dx, dz = (pos[0] - cam.x) / dist, (pos[1] - cam.z) / dist
                    if dx * cam.dir_x + dz * cam.dir_z < cam.fov_cos:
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
                    spotted = role
                    break

            cam.spotted_role = spotted
            if spotted:
                rate = (1.10 if cam.kind == "spotlight" else 0.85) * susp_mult
                cam.alert = min(1.0, cam.alert + rate / HZ)
                if cam.alert >= 1.0 and cam.alarm_cd <= 0:
                    self.camera_alarms += 1
                    cam.alarm_cd = int(4.5 * HZ)
                    cam.alert = 0.65
                    self.add_heat(1.0)
                    spos = self.players[spotted].pos
                    self.emit_noise(spos, 10.0, "camera_alarm", maskable=False)
                    self.dispatch_nearest_guard(spos, spotted, f"ALARM! {cam.name} spotted {spotted}")
            else:
                cam.alert = max(0.0, cam.alert - 0.55 / HZ)

    def concealed_item_id(self, role):
        """Smuggler automatically hides their first concealable item in the false pocket."""
        if role != SMUG:
            return ""
        for item_id in self.inventory[role]:
            if self.items[item_id]["category"] == "concealable":
                return item_id
        return ""

    def has_visible_contraband(self, role):
        if self.bulky[role]:
            return True
        hidden = self.concealed_item_id(role)
        for item_id in self.inventory[role]:
            if self.items[item_id]["category"] == "concealable" and item_id != hidden:
                return True
        return False

    def has_frisk_contraband(self, role):
        return bool(self.bulky[role] or self.inventory[role])

    # --- Proximity Helpers ---

    def near_starting_door(self, role):
        player = self.players[role]
        mark = self.starting_doors[role]
        return (self.closed(mark) and self.tile_at(player.pos) == "."
                and any(math.dist(player.pos, cell) <= REACH for cell in self.door_cells[mark]))

    def near_panel(self):
        pos = self.players[SMUG].pos
        return math.dist(pos, self.panel_position) <= REACH and self.can_see(pos, self.panel_position)

    def near_access(self, pos):
        candidates = ((math.dist(pos, cell), mark, cell)
                      for mark, door in self.doors.items() if door["access"] != "tutorial"
                      for cell in self.door_cells[mark])
        return min(((distance, mark) for distance, mark, cell in candidates
                    if distance <= REACH and self.can_see(pos, cell, through_door=mark)),
                   default=(0, ""))[1]

    def near_inspection(self, pos):
        return min(((math.dist(pos, at), name) for name, at in self.inspections.items()
                    if math.dist(pos, at) <= REACH and self.can_see(pos, at)),
                   default=(0, ""))[1]

    def nearest_world_item(self, role):
        pos = self.players[role].pos
        best = None
        best_dist = REACH + 1e-6
        for item in self.items.values():
            if item["state"] != "world":
                continue
            d = math.dist(pos, item["position"])
            if d <= best_dist and self.can_see(pos, item["position"]):
                best, best_dist = item, d
        return best

    def nearest_stash(self, role):
        pos = self.players[role].pos
        for stash in self.stashes.values():
            if math.dist(pos, stash["position"]) <= REACH:
                return stash
        return None

    def nearest_pass_through(self, role):
        pos = self.players[role].pos
        for pt in self.pass_throughs.values():
            if math.dist(pos, pt["position"]) <= REACH:
                return pt
        return None

    def nearest_distractor(self, role):
        pos = self.players[role].pos
        for dist in self.distractors.values():
            if math.dist(pos, dist["position"]) <= REACH:
                return dist
        return None

    def nearest_blend_spot(self, role, phase=None):
        if phase is None:
            phase, _ = self.routine_state()
        pos = self.players[role].pos
        for spot in self.blend_spots.values():
            if phase in spot["phases"] and math.dist(pos, spot["position"]) <= REACH:
                return spot
        return None

    # --- Acoustics & Sound Masking ---

    def ambient_mask_active(self, mask):
        return (self.ticks % mask["cycle_ticks"]) < mask["active_ticks"]

    def is_masked(self, pos):
        for mask in self.ambient_masks:
            if self.ambient_mask_active(mask) and math.dist(pos, mask["position"]) <= mask["radius"]:
                return True
        for dist in self.distractors.values():
            if dist["active_ticks"] > 0 and math.dist(pos, dist["position"]) <= dist["radius"]:
                return True
        return False

    def emit_noise(self, pos, base_radius, kind, maskable=True):
        masked = maskable and self.is_masked(pos)
        radius = base_radius * MASK_NOISE_FACTOR if masked else base_radius
        self.noises.append({
            "pos": pos,
            "radius": radius,
            "kind": kind,
            "masked": masked,
            "ttl": int(0.85 * HZ),
            "max_ttl": int(0.85 * HZ),
        })
        for guard in self.guards:
            if guard.state == "frisking":
                continue
            trans = self.acoustic_transmission(pos, guard.pos)
            effective = radius * trans
            if effective > 0.5 and math.dist(pos, guard.pos) <= min(effective, guard.hearing_range):
                guard.target = pos
                guard.target_role = ""
                guard.state = "investigating"
                guard.alert_ticks = max(guard.alert_ticks, int(4.5 * HZ))
                guard.suspicion = max(guard.suspicion, 0.7)
                guard.face(*pos)

    # --- Inventory Operations ---

    def can_carry(self, role, category):
        if category == "bulky":
            return not self.bulky[role]
        return len(self.inventory[role]) < MAX_POCKET_ITEMS

    def give_item(self, role, item):
        item["state"] = "carried"
        item["holder"] = role
        item["position"] = self.players[role].pos
        if item["category"] == "bulky":
            self.bulky[role] = item["id"]
            self.crouching[role] = False
        else:
            self.inventory[role].append(item["id"])

    def take_carried_item(self, role, allow_bulky=True):
        if allow_bulky and self.bulky[role]:
            item_id = self.bulky[role]
            self.bulky[role] = ""
            return self.items[item_id]
        if self.inventory[role]:
            item_id = self.inventory[role].pop()
            return self.items[item_id]
        return None

    def has_item(self, role, item_id):
        return item_id in self.inventory[role] or self.bulky[role] == item_id

    def consume_item(self, role, item_id):
        if item_id in self.inventory[role]:
            self.inventory[role].remove(item_id)
        elif self.bulky[role] == item_id:
            self.bulky[role] = ""
        if item_id in self.items:
            self.items[item_id]["state"] = "used"
            self.items[item_id]["holder"] = ""

    def near_tunnel_entry(self, role):
        return bool(self.tunnel) and math.dist(self.players[role].pos, self.tunnel["entry"]) <= REACH

    def near_tunnel_exit(self, role):
        return bool(self.tunnel) and math.dist(self.players[role].pos, self.tunnel["exit"]) <= REACH

    def near_boat_hull(self, role):
        return bool(self.boat) and math.dist(self.players[role].pos, self.boat["hull_station"]) <= REACH

    def near_boat_test(self, role):
        return bool(self.boat) and math.dist(self.players[role].pos, self.boat["test_station"]) <= REACH

    def near_activity(self, role):
        pos = self.players[role].pos
        best, best_dist = None, REACH
        for spec in self.activities.values():
            d = math.dist(pos, spec["position"])
            if d <= best_dist:
                best, best_dist = spec, d
        return best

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
        self.emit_noise(self.brawl_spec["position"], self.brawl_spec["radius"], "brawl", maskable=False)
        msg = f"Canteen brawl broke out! ({reason})" if reason else "Canteen brawl broke out! Guard rushing to intervene!"
        self.push_event(msg, "warn")
        for p in self.players.values():
            p.feedback = msg
        return True

    def _find_path(self, start_cell, goal_cell):
        if start_cell == goal_cell:
            return []
        key = (start_cell, goal_cell)
        if key in self._path_cache:
            return list(self._path_cache[key])
        queue = deque([start_cell])
        came_from = {start_cell: None}
        while queue:
            cx, cz = queue.popleft()
            if (cx, cz) == goal_cell:
                break
            for nx, nz in ((cx - 1, cz), (cx + 1, cz), (cx, cz - 1), (cx, cz + 1)):
                if (nx, nz) in came_from:
                    continue
                tile = self.tile(nx, nz)
                if tile in SOLID_TILES:
                    continue
                if tile in self.doors and self.doors[tile]["access"] != "passage":
                    continue
                came_from[(nx, nz)] = (cx, cz)
                queue.append((nx, nz))
        if goal_cell not in came_from:
            self._path_cache[key] = ()
            return []
        path = []
        cur = goal_cell
        while cur != start_cell:
            path.append((cur[0] + 0.5, cur[1] + 0.5))
            cur = came_from[cur]
        path.reverse()
        self._path_cache[key] = tuple(path)
        return path

    def update_npcs_and_brawl(self, phase):
        if self.brawl_cd_ticks > 0:
            self.brawl_cd_ticks -= 1
        if self.brawl_active_ticks > 0:
            self.brawl_active_ticks -= 1
            if self.brawl_noise_cd <= 0 and self.brawl_spec:
                self.emit_noise(self.brawl_spec["position"], self.brawl_spec["radius"], "brawl", maskable=False)
                self.brawl_noise_cd = int(2.2 * HZ)
            else:
                self.brawl_noise_cd -= 1
        elif self.brawl_spec and self.reunited and phase == "meal_time":
            cycle_num = self.ticks // ROUTINE_CYCLE_TICKS
            cycle_tick = self.ticks % ROUTINE_CYCLE_TICKS
            if self.brawl_cycle_triggered != cycle_num and cycle_tick >= self.brawl_seed_offset:
                self.brawl_cycle_triggered = cycle_num
                self.start_brawl("Bruno & Rico started fighting")

        brawler_ids = self.brawl_spec["brawlers"] if self.brawl_spec else ()
        for npc in self.npcs:
            if self.brawl_active_ticks > 0 and npc.id in brawler_ids:
                bx, bz = self.brawl_spec["position"]
                side = -1.0 if npc.id == brawler_ids[0] else 1.0
                jiggle = 0.14 * math.sin(self.ticks / HZ * 14.0 + side)
                npc.x = bx + side * (0.40 + jiggle)
                npc.z = bz + 0.08 * math.cos(self.ticks / HZ * 11.0 + side)
                npc.dir_x = -side
                npc.dir_z = 0.0
                npc.state = "fighting"
                continue

            if npc.cell_bound:
                nx = npc.home[0] + 0.65 * math.sin(self.ticks / HZ * 0.9 + npc.index * 1.2)
                npc.dir_x = 1.0 if nx >= npc.x else -1.0
                npc.dir_z = 0.0
                npc.x, npc.z = nx, npc.home[1]
                npc.state = "walking"
                continue

            if npc.archetype == "cook":
                nx = npc.canteen[0] + 1.1 * math.sin(self.ticks / HZ * 0.55)
                npc.dir_x = 1.0 if nx >= npc.x else -1.0
                npc.dir_z = -1.0
                npc.x, npc.z = nx, npc.canteen[1]
                npc.state = "cooking"
                continue

            target = npc.canteen if phase == "meal_time" else npc.yard
            goal_cell = (math.floor(target[0]), math.floor(target[1]))
            cur_cell = (math.floor(npc.x), math.floor(npc.z))
            if npc.goal_cell != goal_cell:
                npc.goal_cell = goal_cell
                npc.path = self._find_path(cur_cell, goal_cell)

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
            else:
                dx, dz = target[0] - npc.x, target[1] - npc.z
                dist = math.hypot(dx, dz)
                if dist > 0.08:
                    step = min(dist, 2.0 / HZ)
                    npc.x += dx / dist * step
                    npc.z += dz / dist * step
                    npc.dir_x, npc.dir_z = dx / dist, dz / dist
                    npc.state = "walking"
                else:
                    if phase == "meal_time":
                        npc.state = "eating"
                    elif npc.archetype == "athlete":
                        npc.state = "working_out"
                        npc.dir_x, npc.dir_z = 0.0, 1.0
                    elif npc.archetype == "hustler":
                        npc.state = "shooting_pool"
                        npc.dir_x, npc.dir_z = -1.0, 0.0
                    elif npc.archetype == "bookworm":
                        npc.state = "reading"
                    else:
                        npc.state = "idle"

    def near_lockpick_door(self, role):
        mark = self.near_access(self.players[role].pos)
        if not mark:
            return None
        door_id = self.doors[mark]["id"]
        if door_id in self.lockpicks and door_id not in self.open_doors:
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

    def _attempt_lockpick_pin(self, role, mg):
        idx = mg["pin"]
        target = mg["targets"][idx]
        if abs(mg["height"] - target) <= 0.11:
            mg["pin"] += 1
            mg["height"] = 0.0
            mg["vel_dir"] = 1
            mg["sweet"] = False
            if mg["pin"] >= len(mg["targets"]):
                door_id = mg["door_id"]
                self.open_doors.add(door_id)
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
            mg["feedback"] = "Slip! Too loud — hold E and release in the green zone"
            self.emit_noise(self.players[role].pos, 4.8, "lockpick_slip", maskable=True)

    def update_minigames(self, inputs):
        for role in ROLES:
            mg = self.minigames[role]
            if not mg:
                continue
            if self.is_being_frisked(role):
                self.cancel_minigame(role, "Interrupted by guard")
                continue
            held = inputs.get(role, {}).get("held", ())
            if mg["kind"] == "lockpick":
                if mg["door_id"] in self.open_doors:
                    self.cancel_minigame(role)
                    continue
                if "use" in held:
                    mg["pushing"] = True
                    mg["height"] += mg["vel_dir"] * 0.78 / HZ
                    if mg["height"] >= 0.96:
                        mg["height"] = 0.96
                        mg["vel_dir"] = -1
                    elif mg["height"] <= 0.04:
                        mg["height"] = 0.04
                        mg["vel_dir"] = 1
                    target = mg["targets"][mg["pin"]]
                    mg["sweet"] = abs(mg["height"] - target) <= 0.11
                elif mg["pushing"]:
                    mg["pushing"] = False
                    self._attempt_lockpick_pin(role, mg)
            elif mg["kind"] == "boat_hull":
                if self.boat_repaired or not self.near_boat_hull(role):
                    self.cancel_minigame(role)
                    continue
                mg["selected"] = self.boat_slot
                mg["last_test"] = self.boat_test_result
            elif mg["kind"] == "gym":
                speed = 1.05 + mg["reps"] * 0.24
                mg["cursor"] += mg["vel_dir"] * speed / HZ
                if mg["cursor"] >= 1.0:
                    mg["cursor"] = 1.0
                    mg["vel_dir"] = -1
                elif mg["cursor"] <= 0.0:
                    mg["cursor"] = 0.0
                    mg["vel_dir"] = 1
                if mg["pulse_ticks"] > 0:
                    mg["pulse_ticks"] -= 1
            elif mg["kind"] == "power_sabotage":
                if self.blackout_ticks > 0 or not self.near_power_station(role):
                    self.cancel_minigame(role)
                    continue
                if mg["spark_ticks"] > 0:
                    mg["spark_ticks"] -= 1
            elif mg["kind"] == "pool":
                if mg["stage"] == "aim":
                    mg["aim"] += mg["aim_dir"] * 1.15 / HZ
                    if mg["aim"] >= 0.92:
                        mg["aim"] = 0.92
                        mg["aim_dir"] = -1
                    elif mg["aim"] <= -0.92:
                        mg["aim"] = -0.92
                        mg["aim_dir"] = 1
                elif mg["stage"] == "power":
                    mg["power"] += mg["power_dir"] * 1.35 / HZ
                    if mg["power"] >= 1.0:
                        mg["power"] = 1.0
                        mg["power_dir"] = -1
                    elif mg["power"] <= 0.08:
                        mg["power"] = 0.08
                        mg["power_dir"] = 1
                elif mg["stage"] == "roll":
                    mg["roll_ticks"] -= 1
                    if mg["roll_ticks"] <= 0:
                        if mg["shot_hit"]:
                            mg["score"] += 1
                            if mg["score"] >= mg["target_score"]:
                                self.minigames[role] = None
                                if self.pool_cd[role] <= 0:
                                    self.favors[role] += 1
                                    self.pool_cd[role] = POOL_FAVOR_CD_TICKS
                                    self.players[role].feedback = "Won Pool! +1 Favor Token (hire a Brawler in Canteen!)"
                                else:
                                    self.players[role].feedback = "Won Pool! (Favor reward recharging)"
                                continue
                            mg["stage"] = "aim"
                            mg["power"] = 0.15
                            mg["target_aim"] = round(random.uniform(-0.62, 0.62), 2)
                            mg["feedback"] = f"Pocketed! ({mg['score']}/{mg['target_score']}) · line up the next shot"
                        else:
                            mg["stage"] = "aim"
                            mg["power"] = 0.15
                            mg["feedback"] = "Missed pocket · align near the green line with medium+ power"

    def _trigger_gym_lift(self, role, mg):
        if mg["zone_min"] <= mg["cursor"] <= mg["zone_max"]:
            mg["reps"] += 1
            mg["last_result"] = "lift"
            mg["pulse_ticks"] = int(0.45 * HZ)
            mg["zone_min"] = min(0.41, mg["zone_min"] + 0.025)
            mg["zone_max"] = max(0.59, mg["zone_max"] - 0.025)
            if mg["reps"] >= mg["target_reps"]:
                self.minigames[role] = None
                self.strength_ticks[role] = STRENGTH_DURATION_TICKS
                self.players[role].feedback = "Workout complete! +STRENGTH (90s): faster heavy carry & digging!"
            else:
                mg["feedback"] = f"Clean rep {mg['reps']}/{mg['target_reps']}! Keep pumping!"
        else:
            mg["last_result"] = "miss"
            mg["pulse_ticks"] = int(0.35 * HZ)
            mg["feedback"] = "Clang! Hit E or 1 inside the green sweet spot"
            self.emit_noise(self.players[role].pos, 4.2, "gym_clang", maskable=True)

    def _trigger_pool_action(self, role, mg):
        if mg["stage"] == "aim":
            mg["stage"] = "power"
            mg["power"] = 0.12
            mg["power_dir"] = 1
            mg["feedback"] = "Aim locked! Press E or 1 to strike with medium+ power"
        elif mg["stage"] == "power":
            mg["stage"] = "roll"
            mg["roll_ticks"] = int(0.85 * HZ)
            mg["shot_hit"] = abs(mg["aim"] - mg["target_aim"]) <= 0.23 and mg["power"] >= 0.42
            mg["feedback"] = "Smooth shot! Rolling to the pocket..." if mg["shot_hit"] else "Wide shot..."

    def minigame_view(self, role):
        mg = self.minigames[role]
        if not mg:
            return {}
        if mg["kind"] == "lockpick":
            return {
                "kind": "lockpick",
                "title": f"LOCKPICK · {mg['door_name'].upper()}",
                "pins": len(mg["targets"]),
                "pin": mg["pin"],
                "targets": mg["targets"],
                "height": round(mg["height"], 3),
                "pushing": mg["pushing"],
                "sweet": mg["sweet"],
                "feedback": mg["feedback"],
                "hint": "Hold E to lift pin · Release E (or press 1) in GREEN zone · Move / G to cancel",
            }
        if mg["kind"] == "boat_hull":
            return {
                "kind": "boat_hull",
                "title": "BOAT REPAIR · HULL ALIGNMENT",
                "positions": mg["positions"],
                "selected": self.boat_slot,
                "last_test": self.boat_test_result,
                "feedback": mg.get("feedback", ""),
                "hint": "Press 1 (Bow) · 2 (Midship) · 3 (Stern) · Partner triggers Dock Test Lever · Move / G to close",
            }
        if mg["kind"] == "gym":
            return {
                "kind": "gym",
                "title": "YARD GYM · 2.5D BENCH PRESS",
                "reps": mg["reps"],
                "target_reps": mg["target_reps"],
                "cursor": round(mg["cursor"], 3),
                "zone_min": mg["zone_min"],
                "zone_max": mg["zone_max"],
                "last_result": mg["last_result"],
                "pulse": mg["pulse_ticks"] > 0,
                "feedback": mg["feedback"],
                "hint": "Press E or 1 inside the GREEN zone (3 reps -> +STRENGTH 90s) · Move / G to stop",
            }
        if mg["kind"] == "pool":
            return {
                "kind": "pool",
                "title": "YARD BILLIARDS · 2.5D POOL TABLE",
                "score": mg["score"],
                "target_score": mg["target_score"],
                "stage": mg["stage"],
                "aim": round(mg["aim"], 3),
                "target_aim": mg["target_aim"],
                "power": round(mg["power"], 3),
                "roll_progress": round(1.0 - mg["roll_ticks"] / (0.85 * HZ), 3) if mg["stage"] == "roll" else 0.0,
                "shot_hit": mg["shot_hit"],
                "feedback": mg["feedback"],
                "hint": "Press E or 1 to lock aim, then E or 1 to strike (2 balls -> +1 Favor) · Move / G to leave",
            }
        if mg["kind"] == "cafeteria":
            return {
                "kind": "cafeteria",
                "title": "CANTEEN COUNTER · 2.5D MEAL TRAY",
                "portions": list(mg["portions"]),
                "options": list(CAFETERIA_OPTIONS),
                "feedback": mg["feedback"],
                "hint": "Choose 2 portions: 1 Salad · 2 Hearty Stew · 3 Mash (grants MEAL ALIBI 45s) · Move / G to cancel",
            }
        if mg["kind"] == "power_sabotage":
            target_b = mg["sequence"][mg["step"]] if mg["step"] < len(mg["sequence"]) else 0
            return {
                "kind": "power_sabotage",
                "title": "UTILITIES · 2.5D POWER SABOTAGE",
                "step": mg["step"],
                "total": len(mg["sequence"]),
                "target": target_b,
                "flipped": list(mg["flipped"]),
                "spark": mg["spark_ticks"] > 0,
                "feedback": mg["feedback"],
                "hint": "Flip the glowing RED breaker (1, 2 or 3) 3 times to trigger a 25s BLACKOUT · Move / G to cancel",
            }
        return {}

    def _sync_carried_positions(self, role):
        pos = self.players[role].pos
        for item_id in self.inventory[role]:
            self.items[item_id]["position"] = pos
        if self.bulky[role]:
            self.items[self.bulky[role]]["position"] = pos

    # --- Movement & Actions ---

    def is_being_frisked(self, role):
        return any(g.state == "frisking" and g.frisk_role == role for g in self.guards)

    def move(self, role, keys):
        player = self.players[role]
        if self.is_being_frisked(role):
            self.focus_ticks[role] = 0
            return
        dx = ("right" in keys) - ("left" in keys)
        dz = ("down" in keys) - ("up" in keys)
        want_crouch = "crouch" in keys and not self.bulky[role]
        self.crouching[role] = want_crouch
        if dx or dz:
            if self.minigames[role] is not None:
                self.cancel_minigame(role, "Stepped away from station")
            if role in self.boat_boarded and self.boat:
                self.boat_boarded.discard(role)
                player.x, player.z = self.boat["hull_station"]
                self._sync_carried_positions(role)
                player.feedback = "Disembarked from boat"
            self.focus_ticks[role] = 0
            bulky_factor = STRENGTH_BULKY_FACTOR if self.strength_ticks[role] > 0 else BULKY_FACTOR
            factor = bulky_factor if self.bulky[role] else (CROUCH_FACTOR if want_crouch else 1.0)
            distance = (SPEED * factor) / HZ / math.hypot(dx, dz)
            if self.can_stand(player.x + dx * distance, player.z):
                player.x += dx * distance
            if self.can_stand(player.x, player.z + dz * distance):
                player.z += dz * distance
            for item_id in self.inventory[role]:
                self.items[item_id]["position"] = player.pos
            if self.bulky[role]:
                self.items[self.bulky[role]]["position"] = player.pos
                if self.step_noise_cd[role] <= 0:
                    self.emit_noise(player.pos, 3.6, "bulky_step")
                    self.step_noise_cd[role] = int(0.95 * HZ)
        else:
            if role == NAV and "focus" in keys:
                self.focus_ticks[role] = min(self.focus_ticks[role] + 1, FOCUS_READY_TICKS + 10)
            else:
                self.focus_ticks[role] = 0

    def act(self, role, action, sight):
        player = self.players[role]
        if self.is_being_frisked(role):
            return
        mg = self.minigames[role]
        if mg is not None:
            if action == "drop":
                self.cancel_minigame(role, "Cancelled")
                return
            if mg["kind"] == "lockpick" and action == "Triangle":
                self._attempt_lockpick_pin(role, mg)
                return
            if mg["kind"] == "boat_hull" and action in SYMBOLS:
                slot = SYMBOLS.index(action) + 1
                if slot <= self.boat["positions"]:
                    self.boat_slot = slot
                    self.boat_test_result = "pending"
                    mg["selected"] = slot
                    mg["feedback"] = f"Plank fitted in Slot {slot} · partner test at Dock Lever!"
                    other = SMUG if role == NAV else NAV
                    self.players[other].feedback = f"{role} fitted plank in Slot {slot} · press E at Dock Test Lever"
                return
            if mg["kind"] == "gym" and action in ("use", "Triangle"):
                self._trigger_gym_lift(role, mg)
                return
            if mg["kind"] == "pool" and action in ("use", "Triangle", "Circle", "Square"):
                self._trigger_pool_action(role, mg)
                return
            if mg["kind"] == "cafeteria" and action in SYMBOLS:
                idx = SYMBOLS.index(action)
                if idx < len(CAFETERIA_OPTIONS) and len(mg["portions"]) < 2:
                    choice = CAFETERIA_OPTIONS[idx]
                    mg["portions"].append(choice)
                    if len(mg["portions"]) >= 2:
                        self.minigames[role] = None
                        self.tray_cover_ticks[role] = TRAY_ALIBI_TICKS
                        combo = " + ".join(mg["portions"])
                        player.feedback = f"Tray ready ({combo}) · MEAL ALIBI active in Canteen (45s)!"
                    else:
                        mg["feedback"] = f"Added {choice} · pick 1 more portion (1/2/3)"
                return
            if mg["kind"] == "power_sabotage" and action in SYMBOLS:
                choice = SYMBOLS.index(action) + 1
                expected = mg["sequence"][mg["step"]]
                if choice == expected:
                    mg["flipped"][choice - 1] = True
                    mg["step"] += 1
                    if mg["step"] >= len(mg["sequence"]):
                        self.minigames[role] = None
                        self.trigger_blackout(role)
                    else:
                        nxt = mg["sequence"][mg["step"]]
                        mg["feedback"] = f"Breaker #{choice} cut! Next overloaded fuse: Breaker #{nxt}"
                else:
                    mg["step"] = 0
                    mg["flipped"] = [False, False, False]
                    mg["spark_ticks"] = int(0.45 * HZ)
                    mg["feedback"] = f"SPARK! Wrong breaker — flip glowing RED Breaker #{mg['sequence'][0]}!"
                    self.emit_noise(self.power_station["position"], 6.8, "power_spark", maskable=True)
                return
            if action == "use":
                return

        if action == "use":
            self.act_use(role)
        elif action == "drop":
            self.act_drop(role, sight)
        elif action == "cover":
            self.act_cover(role)
        elif action == "map" and role == NAV:
            self.tattoo_open = not self.tattoo_open
        elif action == "signal":
            player.signal_menu = not player.signal_menu
            player.feedback = ""
            if role == SMUG and self.panel in ("active", "error"):
                self.panel = "idle"
        elif action in SIGNALS and player.signal_menu:
            player.signal_menu = False
            if sight:
                self.players[SMUG if role == NAV else NAV].received = action
                if role == NAV and action == self.clue:
                    self.clue_delivered = True
                player.feedback = "Sent " + action
            else:
                player.feedback = "Signal blocked"
        elif action in SYMBOLS and role == SMUG and self.panel in ("active", "error"):
            if action == self.clue and self.clue_delivered:
                self.panel = "accepted"
                self.open_doors.update("AB")
            else:
                self.panel = "error"

    def act_cover(self, role):
        player = self.players[role]
        if self.tunnel and self.near_tunnel_entry(role) and (self.tunnel_stage >= 1 or self.tunnel_open):
            self.tunnel_covered = not self.tunnel_covered
            if self.tunnel_covered:
                self.tunnel_digger = ""
                self.tunnel_mode = ""
                player.feedback = "Covered tunnel with cell rug (hidden from guards)"
            else:
                player.feedback = "Pulled rug back from tunnel"

    def act_use(self, role):
        player = self.players[role]
        other = SMUG if role == NAV else NAV
        if role in self.boat_boarded and self.boat:
            self.boat_boarded.discard(role)
            player.x, player.z = self.boat["hull_station"]
            self._sync_carried_positions(role)
            player.feedback = "Disembarked from boat"
            return
        if self.near_starting_door(role):
            self.open_doors.add(self.doors[self.starting_doors[role]]["id"])
            return
        if self.tunnel and self.tunnel_open:
            if self.near_tunnel_entry(role):
                if self.tunnel_covered:
                    player.feedback = "Press T to pull the rug back first"
                    return
                player.x, player.z = self.tunnel["exit"]
                self._sync_carried_positions(role)
                self.tunnel_traversed.add(role)
                player.feedback = "Emerged at the coast · wait for your partner"
                self.players[other].feedback = f"{role} reached the coastal exit!"
                return
            if self.near_tunnel_exit(role):
                player.x, player.z = self.tunnel["entry"]
                self._sync_carried_positions(role)
                self.tunnel_traversed.discard(role)
                player.feedback = "Returned to the cell via tunnel"
                return
        if self.boat:
            if self.near_boat_hull(role):
                if self.boat_repaired:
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
                    return
                if not self.boat_timber_delivered and self.has_item(role, self.boat["required_item"]):
                    self.consume_item(role, self.boat["required_item"])
                    self.boat_timber_delivered = True
                    self.push_event(f"{role} delivered Boat Timber to the dock!", "good")
                    for p in self.players.values():
                        p.feedback = "Boat Timber delivered (saved)! Press E at boat to align plank & partner test at Dock Lever"
                    return
                if self.boat_timber_delivered:
                    self.open_minigame(role, "boat_hull", "boat", {
                        "positions": self.boat["positions"],
                        "selected": self.boat_slot,
                        "last_test": self.boat_test_result,
                        "feedback": "Choose slot 1, 2 or 3 for the timber plank",
                    })
                    return
            if self.near_boat_test(role) and self.boat_timber_delivered and not self.boat_repaired:
                if self.boat_slot == 0:
                    self.boat_test_result = "no_plank"
                    player.feedback = "No plank fitted yet · partner must align plank (1-3) at the boat"
                elif self.boat_slot == self.boat_target_slot:
                    self.boat_repaired = True
                    self.boat_test_result = "ok"
                    self.push_event("Boat repaired! Board together at the dock!", "good")
                    for r in ROLES:
                        if self.minigames[r] and self.minigames[r]["kind"] == "boat_hull":
                            self.minigames[r] = None
                    for p in self.players.values():
                        p.feedback = "Boat repaired! Both players press E at the boat to board and escape!"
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
                return
        if role == SMUG and self.near_panel() and self.panel != "accepted":
            if not player.received:
                player.feedback = "Receive a signal before using the panel"
                return
            self.panel = "idle" if self.panel == "active" else "active"
            player.signal_menu = False
            player.feedback = ""
            return
        if self.reunited:
            lp = self.near_lockpick_door(role)
            if lp:
                if self.has_item(role, lp["required_item"]):
                    door_name = self.doors[lp["door_mark"]]["name"]
                    self.open_minigame(role, "lockpick", lp["door_id"], {
                        "door_id": lp["door_id"],
                        "door_name": door_name,
                        "targets": list(self.lockpick_targets[lp["door_id"]]),
                        "pin": 0,
                        "height": 0.0,
                        "vel_dir": 1,
                        "pushing": False,
                        "sweet": False,
                        "feedback": "Hold E to lift pin into the green sweet spot, then release",
                    })
                else:
                    player.feedback = "Locked · bring the Service Key from Security"
                return
            mark = self.near_access(player.pos)
            if mark and self.doors[mark]["access"] == "manual" and self.closed(mark):
                self.open_doors.add(self.doors[mark]["id"])
                player.feedback = ""
                return
            if name := self.near_inspection(player.pos):
                self.reading[role] = name
                player.feedback = ""
                return

        # 1. Pick up item waiting in a pass-through.
        pt = self.nearest_pass_through(role)
        if pt and pt["item"]:
            item = self.items[pt["item"]]
            if self.can_carry(role, item["category"]):
                pt["item"] = ""
                self.give_item(role, item)
                player.feedback = f"Took {item['name']} from {pt['name']}"
            else:
                player.feedback = "Inventory full"
            return

        # 2. Pick up world item.
        item = self.nearest_world_item(role)
        if item:
            if self.can_carry(role, item["category"]):
                self.give_item(role, item)
                if item["category"] == "bulky":
                    self.emit_noise(player.pos, 4.2, "pickup_bulky")
                tag = " (concealed)" if self.concealed_item_id(role) == item["id"] else ""
                player.feedback = f"Picked up {item['name']}{tag}"
                self.push_event(f"{role} picked up {item['name']}", "good")
            else:
                player.feedback = "Inventory full"
            return

        # 3. Trigger active acoustic distractor.
        dist = self.nearest_distractor(role)
        if dist:
            if dist["cd_ticks"] > 0:
                player.feedback = f"{dist['name']} cooling down"
                return
            dist["active_ticks"] = dist["duration_ticks"]
            dist["cd_ticks"] = dist["cooldown_ticks"]
            self.emit_noise(dist["position"], dist["radius"], "distractor", maskable=False)
            player.feedback = f"Triggered {dist['name']} (noise mask active)"
            return

        # 4. Stash or retrieve at mattress.
        stash = self.nearest_stash(role)
        if stash:
            if self.inventory[role] and len(stash["items"]) < stash["capacity"]:
                stashed = self.take_carried_item(role, allow_bulky=False)
                stashed["state"] = "stashed"
                stashed["holder"] = stash["id"]
                stashed["position"] = stash["position"]
                stash["items"].append(stashed["id"])
                player.feedback = f"Hid {stashed['name']} in {stash['name']} (safe)"
            elif stash["items"]:
                item_id = stash["items"][-1]
                stashed = self.items[item_id]
                if self.can_carry(role, stashed["category"]):
                    stash["items"].pop()
                    self.give_item(role, stashed)
                    player.feedback = f"Retrieved {stashed['name']}"
                else:
                    player.feedback = "Inventory full"
            else:
                player.feedback = f"{stash['name']} is empty"
            return

        # 5. Deposit non-bulky item into empty pass-through.
        if pt and not pt["item"] and self.inventory[role]:
            passed = self.take_carried_item(role, allow_bulky=False)
            passed["state"] = "pass_through"
            passed["holder"] = pt["id"]
            passed["position"] = pt["position"]
            pt["item"] = passed["id"]
            player.feedback = f"Placed {passed['name']} in {pt['name']}"
            return

        # 6. Hire a Canteen Brawler (costs 1 Favor Token earned at Pool).
        brawler = self.near_brawler(role)
        if brawler and self.brawl_active_ticks <= 0:
            if self.brawl_cd_ticks > 0:
                player.feedback = f"{brawler.name} is laying low ({math.ceil(self.brawl_cd_ticks / HZ)}s)"
                return
            if self.favors[role] >= 1:
                self.favors[role] -= 1
                self.start_brawl(f"{role} hired {brawler.name}")
                return
            player.feedback = f"{brawler.name}: Win at the Pool Table for a Favor Token first!"
            return

        # 7. Open 2.5D Power Sabotage Minigame at Utilities Power Station.
        if self.near_power_station(role):
            if self.blackout_ticks > 0:
                player.feedback = f"Power already cut ({math.ceil(self.blackout_ticks / HZ)}s left)"
                return
            if self.power_cd_ticks > 0:
                player.feedback = f"Breakers resetting ({math.ceil(self.power_cd_ticks / HZ)}s)"
                return
            seq = [1, 2, 3]
            random.shuffle(seq)
            self.open_minigame(role, "power_sabotage", "power_station", {
                "sequence": seq,
                "step": 0,
                "flipped": [False, False, False],
                "spark_ticks": 0,
                "feedback": f"Overload detected! Flip Breaker #{seq[0]} first (keys 1-3)",
            })
            return

        # 8. Open 2.5D Activity Minigames (Yard Gym, Pool Table, Cafeteria Counter).
        act_station = self.near_activity(role)
        if act_station:
            aid = act_station["id"]
            if aid == "gym":
                if self.bulky[role]:
                    player.feedback = "Drop bulky cargo before using the gym bench"
                    return
                self.open_minigame(role, "gym", "gym", {
                    "reps": 0, "target_reps": 3, "cursor": 0.1, "vel_dir": 1,
                    "zone_min": 0.36, "zone_max": 0.64, "last_result": "", "pulse_ticks": 0,
                    "feedback": "Hit E or 1 when the bar crosses the GREEN zone!",
                })
                return
            if aid == "pool":
                self.open_minigame(role, "pool", "pool", {
                    "score": 0, "target_score": 2, "stage": "aim",
                    "aim": 0.0, "aim_dir": 1, "target_aim": round(random.uniform(-0.55, 0.55), 2),
                    "power": 0.15, "power_dir": 1, "roll_ticks": 0, "shot_hit": False,
                    "feedback": "Lock your aim near the green guide line (press E or 1)",
                })
                return
            if aid == "cafeteria":
                self.open_minigame(role, "cafeteria", "cafeteria", {
                    "portions": [],
                    "feedback": "Chef Sal: Pick 2 portions (1 Salad · 2 Stew · 3 Mash)",
                })
                return

    def act_drop(self, role, sight):
        player = self.players[role]
        other = SMUG if role == NAV else NAV
        # 1. Direct hand-off if partner is right next to us and visible.
        if sight and math.dist(player.pos, self.players[other].pos) <= REACH:
            peek_bulky = bool(self.bulky[role])
            candidate_id = self.bulky[role] if peek_bulky else (self.inventory[role][-1] if self.inventory[role] else "")
            if candidate_id:
                candidate = self.items[candidate_id]
                if self.can_carry(other, candidate["category"]):
                    item = self.take_carried_item(role, allow_bulky=True)
                    self.give_item(other, item)
                    player.feedback = f"Passed {item['name']} to {other}"
                    self.players[other].feedback = f"Received {item['name']} from {role}"
                    return
                player.feedback = f"{other}'s inventory is full"
                return

        # 2. Stash if near mattress with non-bulky item.
        stash = self.nearest_stash(role)
        if stash and self.inventory[role] and len(stash["items"]) < stash["capacity"]:
            stashed = self.take_carried_item(role, allow_bulky=False)
            stashed["state"] = "stashed"
            stashed["holder"] = stash["id"]
            stashed["position"] = stash["position"]
            stash["items"].append(stashed["id"])
            player.feedback = f"Hid {stashed['name']} in {stash['name']} (safe)"
            return

        # 3. Deposit into empty pass-through if near one.
        pt = self.nearest_pass_through(role)
        if pt and not pt["item"] and self.inventory[role]:
            passed = self.take_carried_item(role, allow_bulky=False)
            passed["state"] = "pass_through"
            passed["holder"] = pt["id"]
            passed["position"] = pt["position"]
            pt["item"] = passed["id"]
            player.feedback = f"Placed {passed['name']} in {pt['name']}"
            return

        # 4. Drop on floor (supports relay transport for bulky items).
        item = self.take_carried_item(role, allow_bulky=True)
        if item:
            item["state"] = "world"
            item["holder"] = ""
            item["position"] = player.pos
            if item["category"] == "bulky":
                self.emit_noise(player.pos, 4.8, "drop_bulky")
            player.feedback = f"Dropped {item['name']}"

    # --- Guard AI, Frisking & Capture ---

    def guard_sees(self, guard, pos):
        blackout = self.blackout_ticks > 0
        v_range = guard.vision_range * (0.84 if blackout else 1.0)
        fov_cos = BLACKOUT_FOV_COS if blackout else guard.fov_cos
        dist = math.dist(guard.pos, pos)
        if dist > v_range:
            return False
        if dist > 0.4:
            dx, dz = (pos[0] - guard.x) / dist, (pos[1] - guard.z) / dist
            if dx * guard.dir_x + dz * guard.dir_z < fov_cos:
                return False
        return self.can_see(guard.pos, pos, max_range=v_range)

    def move_guard_toward(self, guard, tx, tz, speed_mult=1.0):
        dx, dz = tx - guard.x, tz - guard.z
        dist = math.hypot(dx, dz)
        if dist <= 0.08:
            return True
        guard.face(tx, tz)
        step = min(dist, (guard.speed * speed_mult * self.heat_speed_mult()) / HZ)
        nx, nz = guard.x + dx / dist * step, guard.z + dz / dist * step
        moved = False
        if self.can_stand(nx, guard.z):
            guard.x = nx
            moved = True
        if self.can_stand(guard.x, nz):
            guard.z = nz
            moved = True
        return not moved

    def capture(self, reason):
        self.captures += 1
        self.add_heat(0.75)
        self.push_event(f"Captured ({reason}) · recovered", "danger")
        if self.reunited:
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
            self.bulky[role] = ""
            self.frisk_grace[role] = FRISK_GRACE_TICKS
        self.reading.clear()
        for pt in self.pass_throughs.values():
            pt["item"] = ""
        for item in self.items.values():
            if item["state"] not in ("stashed", "used"):
                item["state"] = "world"
                item["holder"] = ""
                item["position"] = item["origin"]
        self.tunnel_stage_progress = 0.0
        self.tunnel_digger = ""
        self.tunnel_mode = ""
        self.tunnel_noise_cd = 0
        self.tunnel_traversed.clear()
        self.tunnel_ready = []
        self.boat_boarded.clear()
        for role in ROLES:
            self.minigames[role] = None
        for guard in self.guards:
            guard.reset()
        for cam in self.cameras:
            cam.alert = 0.0
            cam.spotted_role = ""
        self.noises.clear()

    def update_guards(self, phase):
        susp_mult = self.heat_suspicion_mult()
        for guard in self.guards:
            if guard.radio_cd > 0:
                guard.radio_cd -= 1
            if guard.radio_ticks > 0:
                guard.radio_ticks -= 1
                if guard.radio_ticks == 0:
                    guard.radio_cd = RADIO_CD_TICKS
                    self.radio_dispatches += 1
                    self.add_heat(0.55)
                    self.dispatch_nearest_guard(
                        guard.target or guard.pos, guard.target_role,
                        f"{guard.name} radioed backup", exclude_id=guard.id,
                    )
            if guard.state == "frisking":
                guard.frisk_ticks -= 1
                if guard.frisk_ticks <= 0:
                    role = guard.frisk_role
                    guard.frisk_role = ""
                    if self.has_frisk_contraband(role):
                        self.capture(f"{role} caught with contraband")
                        return
                    self.players[role].feedback = "Frisk clean · move along"
                    self.frisk_grace[role] = FRISK_GRACE_TICKS
                    guard.suspicion = 0.0
                    guard.state = "patrol"
                    guard.target = None
                continue

            spotted_role = ""
            highest_rate = 0.0
            immediate_capture = False
            for role in ROLES:
                if self.frisk_grace[role] > 0:
                    continue
                pos = self.players[role].pos
                if not self.guard_sees(guard, pos):
                    continue
                access = self.sector_access(role, phase)
                visible_illegal = self.has_visible_contraband(role)
                tile = self.tile_at(pos)
                in_canteen = self.sectors.get(tile, "") == "mess_hall"
                meal_alibi = in_canteen and self.tray_cover_ticks[role] > 0 and not self.bulky[role]
                if access == "restricted":
                    rate = 2.0
                    immediate_capture = True
                elif self.bulky[role]:
                    rate = 1.6
                    immediate_capture = True
                elif visible_illegal and not meal_alibi:
                    rate = 1.15
                elif access == "tolerated" and not meal_alibi:
                    rate = 0.38
                else:
                    rate = 0.0
                if rate > highest_rate:
                    highest_rate = rate
                    spotted_role = role

            if spotted_role:
                guard.suspicion = min(1.0, guard.suspicion + highest_rate * susp_mult / HZ)
                pos = self.players[spotted_role].pos
                guard.face(*pos)
                guard.target = pos
                guard.target_role = spotted_role
                guard.alert_ticks = int(3.5 * HZ)
                if immediate_capture and guard.suspicion >= 0.95:
                    reason = "restricted zone" if self.sector_access(spotted_role, phase) == "restricted" else "bulky contraband"
                    self.capture(f"{spotted_role} spotted ({reason})")
                    return
                if guard.suspicion >= 0.65:
                    if guard.state != "investigating" and guard.radio_ticks == 0 and guard.radio_cd == 0 and self.heat_level() >= 2:
                        guard.radio_ticks = RADIO_CALL_TICKS
                    guard.state = "investigating"
                elif guard.suspicion >= 0.35:
                    guard.state = "curious"
            elif (self.tunnel and (self.tunnel_stage >= 1 or self.tunnel_open)
                    and not self.tunnel_covered and self.guard_sees(guard, self.tunnel["entry"])):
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
            else:
                guard.suspicion = max(0.0, guard.suspicion - 0.28 / HZ)
                if guard.alert_ticks > 0:
                    guard.alert_ticks -= 1
                elif guard.state in ("curious", "investigating"):
                    guard.state = "patrol"
                    guard.target = None
                    guard.target_role = ""

            if guard.state == "curious":
                continue
            if guard.state == "investigating" and guard.target is not None:
                reached = self.move_guard_toward(guard, guard.target[0], guard.target[1], speed_mult=1.2)
                if (not guard.target_role and self.tunnel and (self.tunnel_stage >= 1 or self.tunnel_open)
                        and not self.tunnel_covered and math.dist(guard.pos, self.tunnel["entry"]) <= 1.25):
                    self.capture("exposed tunnel discovered")
                    return
                if guard.target_role:
                    tpos = self.players[guard.target_role].pos
                    if math.dist(guard.pos, tpos) <= 1.25:
                        access = self.sector_access(guard.target_role, phase)
                        if access == "restricted" or self.bulky[guard.target_role]:
                            self.capture(f"{guard.target_role} caught by {guard.name}")
                            return
                        guard.state = "frisking"
                        guard.frisk_role = guard.target_role
                        guard.frisk_ticks = FRISK_TICKS
                        self.players[guard.target_role].feedback = f"Being frisked by {guard.name}..."
                        continue
                if reached and guard.alert_ticks <= 0:
                    guard.state = "patrol"
                    guard.target = None
                    guard.target_role = ""
            else:
                if guard.pause_ticks > 0:
                    guard.pause_ticks -= 1
                else:
                    tx, tz = guard.waypoints[guard.wp_index]
                    if self.move_guard_toward(guard, tx, tz):
                        guard.wp_index = (guard.wp_index + 1) % len(guard.waypoints)
                        guard.pause_ticks = guard.pause_duration

    # --- Tunnel Digging & Joint Escape ---

    def update_tunnel(self, inputs):
        if not self.tunnel:
            return
        if self.tunnel_noise_cd > 0:
            self.tunnel_noise_cd -= 1
        if self.tunnel_open:
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            ready = [
                role for role in ROLES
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
            return

        if self.tunnel_covered:
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            return

        req = self.tunnel["required_item"]
        candidates = []
        order = [self.tunnel_digger] + [r for r in ROLES if r != self.tunnel_digger] if self.tunnel_digger else list(ROLES)
        for role in order:
            held = inputs.get(role, {}).get("held", ())
            if ("use" in held and not self.is_being_frisked(role)
                    and self.minigames[role] is None
                    and not self.bulky[role] and self.near_tunnel_entry(role)
                    and self.has_item(role, req)):
                candidates.append((role, "quiet" if "crouch" in held else "fast"))
        if not candidates:
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            return

        digger, mode = candidates[0]
        self.tunnel_digger = digger
        self.tunnel_mode = mode
        duration = DIG_QUIET_SECONDS if mode == "quiet" else DIG_FAST_SECONDS
        strength_mult = STRENGTH_DIG_MULT if self.strength_ticks[digger] > 0 else 1.0
        self.tunnel_stage_progress += (strength_mult / duration) / HZ
        if self.tunnel_noise_cd <= 0:
            if mode == "quiet":
                self.emit_noise(self.tunnel["entry"], 2.2, "dig_quiet", maskable=True)
                self.tunnel_noise_cd = int(1.4 * HZ)
            else:
                self.emit_noise(self.tunnel["entry"], 6.5, "dig_fast", maskable=True)
                self.tunnel_noise_cd = int(0.85 * HZ)

        if self.tunnel_stage_progress >= 1.0:
            self.tunnel_stage += 1
            self.tunnel_stage_progress = 0.0
            if self.tunnel_stage >= self.tunnel["stages"]:
                self.tunnel_open = True
                self.tunnel_digger = ""
                self.tunnel_mode = ""
                self.consume_item(digger, req)
                self.push_event("Tunnel OPEN! Crawl to the coast together", "good")
                for p in self.players.values():
                    p.feedback = "Tunnel complete! Press E at the hole to escape to the coast"
            else:
                self.push_event(f"Tunnel stage {self.tunnel_stage}/{self.tunnel['stages']} complete", "good")
                for p in self.players.values():
                    p.feedback = f"Tunnel stage {self.tunnel_stage}/{self.tunnel['stages']} complete (saved)"

    # --- Main Simulation Tick ---

    def tick(self, inputs):
        menu = inputs.get("menu", "")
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

        for role in ROLES:
            if self.frisk_grace[role] > 0:
                self.frisk_grace[role] -= 1
            if self.step_noise_cd[role] > 0:
                self.step_noise_cd[role] -= 1
            if self.strength_ticks[role] > 0:
                self.strength_ticks[role] -= 1
            if self.tray_cover_ticks[role] > 0:
                self.tray_cover_ticks[role] -= 1
            if self.pool_cd[role] > 0:
                self.pool_cd[role] -= 1
            if self.voice_noise_cd[role] > 0:
                self.voice_noise_cd[role] -= 1
            held = inputs.get(role, {}).get("held", ())
            is_speaking = "noise" in held
            self.speaking[role] = is_speaking
            if is_speaking and self.voice_noise_cd[role] <= 0:
                self.emit_noise(self.players[role].pos, VOICE_NOISE_RADIUS, "voice", maskable=True)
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
        if self.heat > 0.0 and not any(g.state in ("investigating", "frisking") for g in self.guards):
            self.heat = max(0.0, self.heat - 0.012 / HZ)

        self.noises = [n for n in self.noises if n["ttl"] > 1]
        for noise in self.noises:
            noise["ttl"] -= 1

        for role, player in self.players.items():
            self.move(role, inputs.get(role, {}).get("held", ()))
            if role in self.reading and self.near_inspection(player.pos) != self.reading[role]:
                del self.reading[role]
        if self.panel in ("active", "error") and not self.near_panel():
            self.panel = "idle"

        sight = self.partner_visible()
        for role in ROLES:
            for action in inputs.get(role, {}).get("press", ()):
                self.act(role, action, sight)

        self.update_minigames(inputs)

        if not self.reunited and all(self.tile_at(p.pos) == "m" for p in self.players.values()):
            self.reunited = True
            self.open_doors.add("Y")

        self.update_tunnel(inputs)
        if self.mode == "won":
            return
        self.update_npcs_and_brawl(phase)
        self.update_cameras(phase)
        self.update_guards(phase)

    # --- Contextual Prompt & Per-Role View ---

    def context_prompt(self, role, phase):
        if self.is_being_frisked(role):
            return "Hold still · guard frisking"
        if self.minigames[role] is not None:
            return ""
        if role in self.boat_boarded:
            return f"On board boat ({len(self.boat_boarded)}/2) · E or move to disembark"
        if self.near_starting_door(role):
            return "E   Open cell door"
        if self.tunnel:
            if self.tunnel_open:
                if self.near_tunnel_entry(role):
                    if self.tunnel_covered:
                        return "T   Pull rug back to use tunnel"
                    return "E   Crawl to coast  ·  T   Cover hole with rug"
                if self.near_tunnel_exit(role):
                    return f"E   Crawl back to cell  ·  Coastal exit ({len(self.tunnel_ready)}/2)"
            elif self.near_tunnel_entry(role):
                if self.tunnel_covered:
                    return f"T   Pull rug back ({self.tunnel_stage}/{self.tunnel['stages']} hidden)"
                if self.tunnel_digger == role:
                    pct = int(self.tunnel_stage_progress * 100)
                    pace = "QUIET" if self.tunnel_mode == "quiet" else "FAST · LOUD"
                    return f"Digging tunnel ({self.tunnel_stage}/{self.tunnel['stages']} · {pct}% · {pace})"
                cover_hint = "  ·  T   Cover with rug" if self.tunnel_stage >= 1 else ""
                if self.has_item(role, self.tunnel["required_item"]):
                    return f"Hold E   Dig fast  ·  Q+E   Dig quiet ({self.tunnel_stage}/{self.tunnel['stages']}){cover_hint}"
                return f"Tunnel spot ({self.tunnel_stage}/{self.tunnel['stages']}) · bring Metal Spoon{cover_hint}"
        if self.boat:
            if self.near_boat_hull(role):
                if self.boat_repaired:
                    return f"E   Board repaired boat ({len(self.boat_boarded)}/2)"
                if not self.boat_timber_delivered:
                    if self.has_item(role, self.boat["required_item"]):
                        return "E   Deliver Boat Timber to dock (safe checkpoint)"
                    return "Boat damaged · bring Boat Timber from Storage"
                return f"E   Align timber plank (Slot {self.boat_slot or '-'})"
            if self.near_boat_test(role) and self.boat_timber_delivered and not self.boat_repaired:
                return "E   Pull Dock Support Test Lever"
        if self.reunited:
            lp = self.near_lockpick_door(role)
            if lp:
                if self.has_item(role, lp["required_item"]):
                    return f"E   Pick lock on {self.doors[lp['door_mark']]['name']} (Service Key)"
                return f"{self.doors[lp['door_mark']]['name']} · Locked (needs Service Key)"
        if role == SMUG and self.near_panel() and self.panel != "accepted":
            return "E   Open panel"
        pt = self.nearest_pass_through(role)
        if pt and pt["item"]:
            return f"E   Take {self.items[pt['item']]['name']} ({pt['name']})"
        item = self.nearest_world_item(role)
        if item:
            return f"E   Pick up {item['name']} ({item['category']})"
        dist = self.nearest_distractor(role)
        if dist:
            if dist["cd_ticks"] > 0:
                return f"{dist['name']} cooling ({math.ceil(dist['cd_ticks'] / HZ)}s)"
            return f"E   Trigger {dist['name']} (noise mask)"
        stash = self.nearest_stash(role)
        if stash:
            if self.inventory[role] and len(stash["items"]) < stash["capacity"]:
                return f"E   Hide item in {stash['name']}"
            if stash["items"]:
                return f"E   Retrieve from {stash['name']}"
        if pt and not pt["item"] and self.inventory[role]:
            return f"E   Pass item through {pt['name']}"
        if self.near_power_station(role):
            if self.blackout_ticks > 0:
                return f"BLACKOUT ACTIVE ({math.ceil(self.blackout_ticks / HZ)}s)"
            if self.power_cd_ticks > 0:
                return f"Power breakers resetting ({math.ceil(self.power_cd_ticks / HZ)}s)"
            return "E   Sabotage Power Station (25s Blackout · 2.5D)"
        brawler = self.near_brawler(role)
        if brawler and self.brawl_active_ticks <= 0:
            if self.brawl_cd_ticks > 0:
                return f"{brawler.name} laying low ({math.ceil(self.brawl_cd_ticks / HZ)}s)"
            if self.favors[role] >= 1:
                return f"E   Hire {brawler.name} to start Canteen Brawl (1 Favor)"
            return f"{brawler.name} · Earn 1 Favor at Pool Table to hire a brawl"
        act_station = self.near_activity(role)
        if act_station:
            return f"E   Use {act_station['name']} (2.5D)"
        return ""

    def view(self, role):
        player = self.players[role]
        tile = self.tile_at(player.pos)
        phase, remaining = self.routine_state()
        access = self.sector_access(role, phase)
        hidden_id = self.concealed_item_id(role)
        inv_view = [
            {
                "id": item_id,
                "name": self.items[item_id]["name"],
                "category": self.items[item_id]["category"],
                "concealed": item_id == hidden_id,
            }
            for item_id in self.inventory[role]
        ]
        hud = {
            "in_cell": tile == ".",
            "near_door": self.near_starting_door(role),
            "signal_menu": player.signal_menu,
            "received": player.received,
            "feedback": player.feedback,
            "crouching": self.crouching[role],
            "focusing": role == NAV and self.focus_ticks[role] >= FOCUS_READY_TICKS,
            "inventory": inv_view,
            "bulky": self.items[self.bulky[role]]["name"] if self.bulky[role] else "",
            "masked": self.is_masked(player.pos),
            "frisked": self.is_being_frisked(role),
            "strength": round(self.strength_ticks[role] / HZ, 1),
            "meal_alibi": round(self.tray_cover_ticks[role] / HZ, 1),
            "favors": self.favors[role],
            "prompt": self.context_prompt(role, phase),
        }
        if role == NAV:
            hud["clue"] = self.clue if self.tattoo_open else ""
        else:
            hud.update(panel=self.panel, near_panel=self.near_panel())
        if self.reunited:
            mark = self.near_access(player.pos)
            if mark:
                hud["access"] = self.doors[mark]["id"]
            inspection = self.near_inspection(player.pos)
            if inspection:
                hud["inspection"] = inspection
                hud["reading"] = self.reading.get(role) == inspection

        visible_prisoners = {
            npc.id: npc.pos for npc in self.npcs if npc.cell_bound
        }
        npc_list = [
            {
                "id": npc.id,
                "name": npc.name,
                "archetype": npc.archetype,
                "pos": npc.pos,
                "dir": (npc.dir_x, npc.dir_z),
                "state": npc.state,
            }
            for npc in self.npcs
        ]

        blackout_on = self.blackout_ticks > 0
        focus_ready = role == NAV and self.focus_ticks[role] >= FOCUS_READY_TICKS
        visible_guards = {}
        for guard in self.guards:
            gview = {
                "name": guard.name,
                "pos": guard.pos,
                "dir": (guard.dir_x, guard.dir_z),
                "state": guard.state,
                "suspicion": round(guard.suspicion, 2),
                "vision_range": round(guard.vision_range * (0.84 if blackout_on else 1.0), 2),
                "fov_deg": BLACKOUT_FOV_DEG if blackout_on else guard.fov_deg,
                "flashlight": blackout_on,
                "radioing": guard.radio_ticks > 0,
            }
            if focus_ready:
                gview["patrol_preview"] = {
                    "next": guard.waypoints[guard.wp_index],
                    "pause_left": round(guard.pause_ticks / HZ, 1),
                }
            visible_guards[guard.id] = gview

        world_items = [
            {
                "id": item["id"],
                "name": item["name"],
                "category": item["category"],
                "pos": item["position"],
            }
            for item in self.items.values()
            if item["state"] == "world"
        ]

        stashes = [
            {
                "id": s["id"],
                "name": s["name"],
                "pos": s["position"],
                "items": [self.items[iid]["name"] for iid in s["items"]],
            }
            for s in self.stashes.values()
        ]
        pass_throughs = [
            {
                "id": pt["id"],
                "name": pt["name"],
                "pos": pt["position"],
                "item": self.items[pt["item"]]["name"] if pt["item"] else "",
            }
            for pt in self.pass_throughs.values()
        ]
        distractors = [
            {
                "id": d["id"],
                "name": d["name"],
                "pos": d["position"],
                "radius": d["radius"],
                "active": d["active_ticks"] > 0,
                "cooldown": round(d["cd_ticks"] / HZ, 1),
            }
            for d in self.distractors.values()
        ]
        ambient_masks = [
            {
                "id": m["id"],
                "name": m["name"],
                "pos": m["position"],
                "radius": m["radius"],
                "active": self.ambient_mask_active(m),
            }
            for m in self.ambient_masks
        ]
        noises = [
            {
                "pos": n["pos"],
                "radius": round(n["radius"], 2),
                "kind": n["kind"],
                "masked": n["masked"],
                "alpha": round(n["ttl"] / n["max_ttl"], 2),
            }
            for n in self.noises
        ]

        result = {
            "game": GAME,
            "map_version": self.map_version,
            "mode": self.mode,
            "victory": self.victory,
            "role": role,
            "position": player.pos,
            "prisoners": visible_prisoners,
            "npcs": npc_list,
            "brawl": {
                "active": self.brawl_active_ticks > 0,
                "remaining": round(self.brawl_active_ticks / HZ, 1),
                "pos": self.brawl_spec["position"],
            } if self.brawl_spec else {},
            "activities": [
                {"id": a["id"], "name": a["name"], "pos": a["position"]}
                for a in self.activities.values()
            ],
            "guards": visible_guards,
            "cameras": [
                {
                    "id": cam.id,
                    "name": cam.name,
                    "kind": cam.kind,
                    "pos": cam.pos,
                    "dir": (round(cam.dir_x, 3), round(cam.dir_z, 3)),
                    "range": cam.range,
                    "fov_deg": cam.fov_deg,
                    "powered": not blackout_on,
                    "alert": round(cam.alert, 2),
                }
                for cam in self.cameras
            ],
            "power": {
                "pos": self.power_station["position"],
                "blackout": blackout_on,
                "remaining": round(self.blackout_ticks / HZ, 1),
                "cooldown": round(self.power_cd_ticks / HZ, 1),
            } if self.power_station else {},
            "heat": {
                "level": self.heat_level(),
                "value": round(self.heat, 2),
                "label": HEAT_LABELS[self.heat_level()],
            },
            "camera_alarms": self.camera_alarms,
            "radio_dispatches": self.radio_dispatches,
            "items": world_items,
            "stashes": stashes,
            "pass_throughs": pass_throughs,
            "distractors": distractors,
            "ambient_masks": ambient_masks,
            "noises": noises,
            "doors": sorted(self.open_doors),
            "reunited": self.reunited,
            "captures": self.captures,
            "routine": {
                "phase": phase,
                "remaining": round(remaining, 1),
                "access": access,
            },
            "hud": hud,
            "sector": self.sectors.get(tile, "cell_block"),
        }
        if self.tunnel:
            result["tunnel"] = {
                "entry": self.tunnel["entry"],
                "exit": self.tunnel["exit"],
                "stage": self.tunnel_stage,
                "stages": self.tunnel["stages"],
                "progress": round(self.tunnel_stage_progress, 3),
                "open": self.tunnel_open,
                "covered": self.tunnel_covered,
                "digging": bool(self.tunnel_digger),
                "digger": self.tunnel_digger,
                "mode": self.tunnel_mode,
                "ready": list(self.tunnel_ready),
            }
        if self.boat:
            result["boat"] = {
                "hull_station": self.boat["hull_station"],
                "test_station": self.boat["test_station"],
                "board_pos": self.boat["board_pos"],
                "timber_delivered": self.boat_timber_delivered,
                "slot": self.boat_slot,
                "positions": self.boat["positions"],
                "test_result": self.boat_test_result,
                "repaired": self.boat_repaired,
                "boarded": sorted(self.boat_boarded),
            }
        mg_view = self.minigame_view(role)
        if mg_view:
            result["minigame"] = mg_view
        other = SMUG if role == NAV else NAV
        other_player = self.players[other]
        clarity, p_dist = self.voice_clarity(role, other)
        result["partner"] = other_player.pos
        result["partner_info"] = {
            "role": other,
            "sector": self.sectors.get(self.tile_at(other_player.pos), "cell_block"),
            "inventory": [
                {
                    "id": iid,
                    "name": self.items[iid]["name"],
                    "category": self.items[iid]["category"],
                }
                for iid in self.inventory[other]
            ],
            "bulky": self.items[self.bulky[other]]["name"] if self.bulky[other] else "",
            "crouching": self.crouching[other],
            "talking": self.speaking[other],
            "strength": round(self.strength_ticks[other] / HZ, 1),
            "favors": self.favors[other],
        }
        result["voice"] = {
            "range": VOICE_RANGE_2D,
            "distance": round(p_dist, 1),
            "in_range": p_dist < VOICE_RANGE_2D,
            "clarity": round(clarity, 2),
            "talking": self.speaking[role],
            "partner_talking": self.speaking[other],
            "guard_risk": self.voice_guard_risk(role),
        }
        result["events"] = [
            {"text": e["text"], "level": e["level"]}
            for e in self.events
        ]
        return result
