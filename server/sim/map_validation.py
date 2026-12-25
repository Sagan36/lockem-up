"""Map JSON loading and structural validation."""

import json
import math
from collections import deque
from functools import lru_cache

from .protocol import ROLES
from .rules import MAP_PATH, RADIUS, SOLID_TILES


@lru_cache(maxsize=1)
def load_map():
    with MAP_PATH.open(encoding="utf-8") as source:
        data = json.load(source)
    validate_map(data)
    return data


def _floor_cell(position):
    return tuple(math.floor(value) for value in position)


def _cell_free(position, tiles, doors):
    for z in range(math.floor(position[1] - RADIUS), math.floor(position[1] + RADIUS) + 1):
        for x in range(math.floor(position[0] - RADIUS), math.floor(position[0] + RADIUS) + 1):
            mark = tiles.get((x, z), "#")
            if mark in SOLID_TILES or doors.get(mark, {}).get("access") == "restricted":
                return False
    return True


def _reachable(start, blocked, tiles):
    seen = {start}
    queue = deque([start])
    while queue:
        x, z = queue.popleft()
        for neighbor in ((x - 1, z), (x + 1, z), (x, z - 1), (x, z + 1)):
            if neighbor not in seen and tiles.get(neighbor, "#") not in blocked:
                seen.add(neighbor)
                queue.append(neighbor)
    return seen


def _validate_flow_and_doors(data, tiles):
    for group in ("seats", "queue"):
        points = data.get("flow", {}).get(group, {})
        if set(points) != set(ROLES) or len(set(map(tuple, points.values()))) != len(ROLES):
            raise ValueError(f"Invalid {group} layout")
        allowed = {"f"} if group == "seats" else {"c", "y"}
        for point in points.values():
            if tiles.get(_floor_cell(point)) not in allowed:
                raise ValueError(f"Invalid {group} destination")
    fixtures = data["flow"].get("fixtures", [])
    occupied = {(x, z) for x, z, _ in fixtures}
    if len(occupied) != len(fixtures) or any(tiles.get(cell) != "X" for cell in occupied):
        raise ValueError("Furniture needs a unique solid footprint")
    for x, z, _, direction, category in data["flow"].get("signs", []):
        if (
            tiles.get((int(x), int(z)), "#") in SOLID_TILES
            or direction not in range(4)
            or category not in range(3)
        ):
            raise ValueError(f"Invalid floor sign at {x},{z}")
    used = set(tiles.values())
    doors = data["doors"]
    declared = [mark for sector in data["sectors"].values() for mark in sector["tiles"]]
    if len(set(declared)) != len(declared) or used - set(declared) - set(SOLID_TILES):
        raise ValueError("Prison map has unknown or ambiguous tiles")
    if not {"n", "s", "A", "B", "Y"} <= doors.keys() or set(data["starting_doors"]) != set(ROLES):
        raise ValueError("Prison map is missing tutorial doors")
    door_ids = set()
    for mark, door in doors.items():
        if (
            mark not in used
            or mark not in declared
            or mark in SOLID_TILES
            or door["id"] in door_ids
            or door["access"] not in {"tutorial", "passage", "manual", "restricted"}
        ):
            raise ValueError(f"Invalid prison door {mark}")
        door_ids.add(door["id"])
        cells = {(x, z) for (x, z), tile in tiles.items() if tile == mark}
        x, z = min(cells)
        if not any(
            cells == {(x + i * dx, z + i * dz) for i in range(len(cells))}
            for dx, dz in ((1, 0), (0, 1))
        ):
            raise ValueError(f"Prison door {mark} must occupy one contiguous threshold")
    for role, mark in data["starting_doors"].items():
        if mark not in doors or doors[mark]["access"] != "tutorial":
            raise ValueError(f"Invalid starting door for {role}")
    if sum(mark == "P" for mark in tiles.values()) != 1:
        raise ValueError("Prison map needs one tutorial panel")


def _validate_connectivity(data, tiles):
    doors = data["doors"]
    blocked = set(SOLID_TILES) | {m for m, d in doors.items() if d["access"] == "restricted"}
    checkpoint = data["points"]["reunion"]
    if checkpoint["kind"] != "checkpoint" or tiles.get(_floor_cell(checkpoint["at"])) != "m":
        raise ValueError("The reunion checkpoint must be in the lower corridor")
    connected = _reachable(_floor_cell(checkpoint["at"]), blocked, tiles)
    for role in ROLES:
        spawn = data["spawns"][role]
        start = _floor_cell(spawn)
        if not _cell_free(spawn, tiles, doors) or tiles.get(start) != "." or start not in connected:
            raise ValueError(f"Invalid or disconnected spawn for {role}")
        closed = _reachable(start, blocked | set(doors), tiles)
        opened = _reachable(start, blocked | (set(doors) - {data["starting_doors"][role]}), tiles)
        if any(tiles[cell] != "." for cell in closed) or not any(
            tiles[cell] == ":" for cell in opened
        ):
            raise ValueError(f"Starting door does not connect the cell and gallery for {role}")
    lower = data.get("tunnel", {}).get("lower_entry")
    if lower:
        mine = _reachable(_floor_cell(lower), blocked, tiles)
        if mine & connected or _floor_cell(data["tunnel"]["lower_exit"]) not in mine:
            raise ValueError("Invalid underground route or surface bypass")
        connected.update(mine)
    for sector_id, sector in data["sectors"].items():
        anchor = sector["anchor"]
        cell = _floor_cell(anchor)
        if (
            not _cell_free(anchor, tiles, doors)
            or cell not in connected
            or tiles[cell] not in sector["tiles"]
        ):
            raise ValueError(f"Invalid or disconnected sector {sector_id}")
    for name, point in data["points"].items():
        if (
            point["kind"] not in {"checkpoint", "sign", "contact", "inspect"}
            or not _cell_free(point["at"], tiles, doors)
            or _floor_cell(point["at"]) not in connected
        ):
            raise ValueError(f"Invalid or disconnected map point {name}")
    return connected


def _validate_patrols(data, tiles, connected):
    doors = data["doors"]
    for name, position in data["prisoners"].items():
        if not all(
            _cell_free((position[0] + offset, position[1]), tiles, doors)
            for offset in (-0.65, 0.65)
        ):
            raise ValueError(f"Invalid prisoner spawn {name}")
    for name, waypoints in data["patrols"].items():
        if len(waypoints) < 2 or any(
            not _cell_free(p, tiles, doors) or _floor_cell(p) not in connected for p in waypoints
        ):
            raise ValueError(f"Invalid or disconnected patrol {name}")
    closed_doors = {mark for mark, door in doors.items() if door["access"] != "passage"}

    def guard_free(x, z):
        return all(
            tiles.get((col, row), "#") not in SOLID_TILES
            and tiles.get((col, row)) not in closed_doors
            for row in range(math.floor(z - RADIUS), math.floor(z + RADIUS) + 1)
            for col in range(math.floor(x - RADIUS), math.floor(x + RADIUS) + 1)
        )

    for guard in data.get("guards", ()):
        waypoints = guard["waypoints"]
        for a, b in zip(waypoints, waypoints[1:] + waypoints[:1], strict=True):
            steps = max(1, math.ceil(math.dist(a, b) / 0.2))
            if len(waypoints) < 2 or not all(
                guard_free(a[0] + (b[0] - a[0]) * i / steps, a[1] + (b[1] - a[1]) * i / steps)
                for i in range(steps + 1)
            ):
                raise ValueError(f"Blocked patrol leg for guard {guard['id']}")


def _validate_features(data, tiles, connected):
    doors = data["doors"]
    acoustics = data["acoustics"]
    if set(acoustics) != {"wall", "bars", "closed_door", "open_door", "cover"} or any(
        not 0 <= value <= 1 for value in acoustics.values()
    ):
        raise ValueError("Invalid prison acoustics")
    if (tunnel := data.get("tunnel")) is not None:
        for key in ("entry", "exit"):
            if (
                not _cell_free(tunnel[key], tiles, doors)
                or _floor_cell(tunnel[key]) not in connected
            ):
                raise ValueError(f"Invalid or disconnected tunnel {key}")
    if (boat := data.get("boat")) is not None:
        for key in ("hull_station", "test_station"):
            if not _cell_free(boat[key], tiles, doors) or _floor_cell(boat[key]) not in connected:
                raise ValueError(f"Invalid or disconnected boat {key}")
    for door_id, lp in data.get("lockpicks", {}).items():
        door = doors.get(lp.get("door_mark"))
        if door is None or (door["id"] != door_id and door["access"] != "tutorial"):
            raise ValueError(f"Invalid lockpick door {door_id}")
    for act_id, spec in data.get("activities", {}).items():
        pos = spec["position"]
        if not _cell_free(pos, tiles, doors) or _floor_cell(pos) not in connected:
            raise ValueError(f"Invalid or disconnected activity {act_id}")
    if (brawl := data.get("brawl")) is not None:
        if (
            not _cell_free(brawl["position"], tiles, doors)
            or _floor_cell(brawl["position"]) not in connected
        ):
            raise ValueError("Invalid or disconnected brawl position")
    for npc in data.get("npcs", ()):
        for key in ("home", "yard", "canteen", "afternoon"):
            pos = npc.get("afternoon", npc["yard"]) if key == "afternoon" else npc[key]
            if not _cell_free(pos, tiles, doors):
                raise ValueError(f"Invalid NPC {npc['id']} {key} position")
    if (ps := data.get("power_station")) is not None:
        if (
            not _cell_free(ps["position"], tiles, doors)
            or _floor_cell(ps["position"]) not in connected
        ):
            raise ValueError("Invalid or disconnected power_station")
    for cam in data.get("cameras", ()):
        if not _cell_free(cam["position"], tiles, doors):
            raise ValueError(f"Invalid camera {cam['id']} position")


def validate_map(data):
    rows = data["layout"]
    if not rows or not rows[0] or any(len(row) != len(rows[0]) for row in rows):
        raise ValueError("Invalid prison map dimensions")
    tiles = {(x, z): mark for z, row in enumerate(rows) for x, mark in enumerate(row)}
    _validate_flow_and_doors(data, tiles)
    connected = _validate_connectivity(data, tiles)
    _validate_patrols(data, tiles, connected)
    _validate_features(data, tiles, connected)
