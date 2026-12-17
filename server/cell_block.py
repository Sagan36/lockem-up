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

    @property
    def pos(self):
        return (self.x, self.z)

    def face(self, tx, tz):
        dx, dz = tx - self.x, tz - self.z
        length = math.hypot(dx, dz)
        if length > 1e-4:
            self.dir_x, self.dir_z = dx / length, dz / length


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

        # Tier 1 player state extensions.
        self.crouching = {role: False for role in ROLES}
        self.focus_ticks = {role: 0 for role in ROLES}
        self.inventory = {role: [] for role in ROLES}
        self.bulky = {role: "" for role in ROLES}
        self.frisk_grace = {role: 0 for role in ROLES}
        self.step_noise_cd = {role: 0 for role in ROLES}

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
            return "allowed"
        if phase == "meal_time":
            if (sector == "cell_block" and not in_cell) or sector == "security":
                return "tolerated"
            return "allowed"
        # Lockdown: only own cell is allowed.
        return "allowed" if in_cell else "restricted"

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
            factor = BULKY_FACTOR if self.bulky[role] else (CROUCH_FACTOR if want_crouch else 1.0)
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
        dist = math.dist(guard.pos, pos)
        if dist > guard.vision_range:
            return False
        if dist > 0.4:
            dx, dz = (pos[0] - guard.x) / dist, (pos[1] - guard.z) / dist
            if dx * guard.dir_x + dz * guard.dir_z < guard.fov_cos:
                return False
        return self.can_see(guard.pos, pos, max_range=guard.vision_range)

    def move_guard_toward(self, guard, tx, tz, speed_mult=1.0):
        dx, dz = tx - guard.x, tz - guard.z
        dist = math.hypot(dx, dz)
        if dist <= 0.08:
            return True
        guard.face(tx, tz)
        step = min(dist, (guard.speed * speed_mult) / HZ)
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
        self.noises.clear()

    def update_guards(self, phase):
        for guard in self.guards:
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
                if access == "restricted":
                    rate = 2.0
                    immediate_capture = True
                elif self.bulky[role]:
                    rate = 1.6
                    immediate_capture = True
                elif visible_illegal:
                    rate = 1.15
                elif access == "tolerated":
                    rate = 0.38
                else:
                    rate = 0.0
                if rate > highest_rate:
                    highest_rate = rate
                    spotted_role = role

            if spotted_role:
                guard.suspicion = min(1.0, guard.suspicion + highest_rate / HZ)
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
                    guard.state = "investigating"
                elif guard.suspicion >= 0.35:
                    guard.state = "curious"
            elif (self.tunnel and (self.tunnel_stage >= 1 or self.tunnel_open)
                    and not self.tunnel_covered and self.guard_sees(guard, self.tunnel["entry"])):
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
        self.tunnel_stage_progress += (1.0 / duration) / HZ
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
                for p in self.players.values():
                    p.feedback = "Tunnel complete! Press E at the hole to escape to the coast"
            else:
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

        for dist in self.distractors.values():
            if dist["active_ticks"] > 0:
                dist["active_ticks"] -= 1
            if dist["cd_ticks"] > 0:
                dist["cd_ticks"] -= 1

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

        visible_prisoners = {}
        for i, (name, (x, z)) in enumerate(self.prisoners.items()):
            pos = (x + 0.65 * math.sin(self.ticks / HZ * 0.9 + i * 1.2), z)
            visible_prisoners[name] = pos

        focus_ready = role == NAV and self.focus_ticks[role] >= FOCUS_READY_TICKS
        visible_guards = {}
        for guard in self.guards:
            gview = {
                "name": guard.name,
                "pos": guard.pos,
                "dir": (guard.dir_x, guard.dir_z),
                "state": guard.state,
                "suspicion": round(guard.suspicion, 2),
                "vision_range": guard.vision_range,
                "fov_deg": guard.fov_deg,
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
            "guards": visible_guards,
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
        result["partner"] = self.players[SMUG if role == NAV else NAV].pos
        return result
