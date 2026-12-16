"""Authoritative movement, sight and tutorial puzzle for the online cell block."""

import json
import math
import random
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
RADIUS = 0.30
REACH = 1.65
SIGHT_RANGE = 10
DOORS = "nsABY"
PUBLIC_FLOOR = ":+mABYcyfh"
OPAQUE_TILES = "#X "
SOLID_TILES = OPAQUE_TILES + "|=PTK"
SECTOR_BY_TILE = {
    "m": "corridor", "Y": "corridor",
    "c": "courtyard", "y": "courtyard",
    "f": "mess_hall", "h": "mess_hall",
}


class Point(NamedTuple):
    x: float
    z: float


@lru_cache(maxsize=1)
def load_map():
    with MAP_PATH.open(encoding="utf-8") as source:
        data = json.load(source)
    rows = data["layout"]
    if not rows or not rows[0] or any(len(row) != len(rows[0]) for row in rows):
        raise ValueError("Invalid cell block dimensions")
    return data


class CellBlockSession:
    def __init__(self):
        data = load_map()
        self.layout = data["layout"]
        self.map_version = data["version"]
        self.starting_doors = data["starting_doors"]
        self.prisoners = data["prisoners"]
        self.players = {role: Player(*data["spawns"][role]) for role in ROLES}
        self.door_cells = {door: [] for door in DOORS}
        for z, line in enumerate(self.layout):
            for x, tile in enumerate(line):
                if tile in DOORS:
                    self.door_cells[tile].append((x + 0.5, z + 0.5))
                elif tile == "P":
                    self.panel_position = (x + 0.5, z + 0.5)
        self.open_doors = set()
        self.mode = "play"
        self.clue = random.choice(SYMBOLS)
        self.tattoo_open = False
        self.clue_delivered = False
        self.panel = "idle"
        self.reunited = False
        self.ticks = 0

    def tile(self, x, z):
        if 0 <= z < len(self.layout) and 0 <= x < len(self.layout[z]):
            return self.layout[z][x]
        return "#"

    def tile_at(self, position):
        return self.tile(*(math.floor(value) for value in position))

    def can_stand(self, x, z):
        for row in range(math.floor(z - RADIUS), math.floor(z + RADIUS) + 1):
            for column in range(math.floor(x - RADIUS), math.floor(x + RADIUS) + 1):
                tile = self.tile(column, row)
                if tile in SOLID_TILES or (tile in DOORS and tile not in self.open_doors):
                    return False
        return True

    def can_see(self, start, end):
        if math.dist(start, end) > SIGHT_RANGE:
            return False
        a, b = Point(*start), Point(*end)
        for z in range(math.floor(min(a.z, b.z)), math.floor(max(a.z, b.z)) + 1):
            for x in range(math.floor(min(a.x, b.x)), math.floor(max(a.x, b.x)) + 1):
                tile = self.tile(x, z)
                opaque = tile in OPAQUE_TILES or (tile in DOORS and tile not in self.open_doors)
                if opaque and intersects(a, b, (x + 0.5, z + 0.5, 1, 1)):
                    return False
        return True

    def partner_visible(self):
        a, b = (self.players[role].pos for role in ROLES)
        return (self.tile_at(a) in PUBLIC_FLOOR and self.tile_at(b) in PUBLIC_FLOOR
                and self.can_see(a, b))

    def near_starting_door(self, role):
        player = self.players[role]
        door = self.starting_doors[role]
        return (door not in self.open_doors and self.tile_at(player.pos) == "."
                and any(math.dist(player.pos, cell) <= REACH for cell in self.door_cells[door]))

    def near_panel(self):
        pos = self.players[SMUG].pos
        return math.dist(pos, self.panel_position) <= REACH and self.can_see(pos, self.panel_position)

    def move(self, player, keys):
        dx = ("right" in keys) - ("left" in keys)
        dz = ("down" in keys) - ("up" in keys)
        if dx or dz:
            distance = SPEED / HZ / math.hypot(dx, dz)
            if self.can_stand(player.x + dx * distance, player.z):
                player.x += dx * distance
            if self.can_stand(player.x, player.z + dz * distance):
                player.z += dz * distance

    def act(self, role, action, sight):
        player = self.players[role]
        if action == "use" and self.near_starting_door(role):
            self.open_doors.add(self.starting_doors[role])
        elif action == "use" and role == SMUG and self.near_panel() and self.panel != "accepted":
            if not player.received:
                player.feedback = "Receive a signal before using the panel"
                return
            self.panel = "idle" if self.panel == "active" else "active"
            player.signal_menu = False
            player.feedback = ""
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

    def tick(self, inputs):
        self.ticks += 1
        for role, player in self.players.items():
            self.move(player, inputs.get(role, {}).get("held", ()))
        if self.panel in ("active", "error") and not self.near_panel():
            self.panel = "idle"
        sight = self.partner_visible()
        for role in ROLES:
            for action in inputs.get(role, {}).get("press", ()):
                self.act(role, action, sight)
        if not self.reunited and all(self.tile_at(p.pos) == "m" for p in self.players.values()):
            self.reunited = True
            self.open_doors.add("Y")

    def view(self, role):
        player = self.players[role]
        tile = self.tile_at(player.pos)
        hud = {
            "in_cell": tile == ".",
            "near_door": self.near_starting_door(role),
            "signal_menu": player.signal_menu,
            "received": player.received,
            "feedback": player.feedback,
        }
        if role == NAV:
            hud["clue"] = self.clue if self.tattoo_open else ""
        else:
            hud.update(panel=self.panel, near_panel=self.near_panel())
        visible_prisoners = {}
        for i, (name, (x, z)) in enumerate(self.prisoners.items()):
            pos = (x + 0.65 * math.sin(self.ticks / HZ * 0.9 + i * 1.2), z)
            if self.can_see(player.pos, pos):
                visible_prisoners[name] = pos
        result = {
            "game": GAME, "map_version": self.map_version, "role": role,
            "position": player.pos, "prisoners": visible_prisoners,
            "doors": sorted(self.open_doors), "reunited": self.reunited, "hud": hud,
            "sector": SECTOR_BY_TILE.get(tile, "cell_block"),
        }
        if self.partner_visible():
            result["partner"] = self.players[SMUG if role == NAV else NAV].pos
        return result
