"""Grid geometry, DDA line-of-sight, acoustics, sector access, and pathfinding."""

import math
from collections import deque

from . import foundations, routine
from .actors import Point
from .protocol import HZ, ROLES, SMUG, intersects
from .rules import (
    CALLS,
    OPAQUE_TILES,
    RADIUS,
    REACH,
    REUNION_RADIUS,
    SIGHT_RANGE,
    SIGNAL_RANGE,
    SOLID_TILES,
)

_REACH_SQ = REACH * REACH


def _axis_dda(start, delta, cell):
    if delta > 0:
        inv = 1.0 / delta
        return 1, inv, (cell + 1.0 - start) * inv
    if delta < 0:
        inv = -1.0 / delta
        return -1, inv, (start - cell) * inv
    return 0, math.inf, math.inf


class World:
    def tile(self, x, z):
        if 0 <= z < self._map_h:
            row = self.layout[z]
            if 0 <= x < len(row):
                return row[x]
        return "#"

    def tile_at(self, position):
        return self.tile(math.floor(position[0]), math.floor(position[1]))

    def delivery(self):
        phase, left = self.routine_state()
        return (phase == "free_time" and 60 < left <= 135) or (
            phase == "afternoon" and 50 < left <= 170
        )

    def effective_doors_key(self):
        return self.effective_doors()

    def effective_doors(self):
        if self.doors_override:
            if self._doors_cache_key != "override":
                self._doors_cache_key = "override"
                self._doors_cache = frozenset(door["id"] for door in self.doors.values())
            return self._doors_cache
        delivery = self.delivery()
        emergency = self.ticks < self.emergency_until
        sig = (
            self.schedule,
            delivery,
            emergency,
            len(self.open_doors),
            len(self.occupied_doors),
            len(self.attended),
        )
        if self._doors_cache_key == sig and (
            self._doors_src_open == self.open_doors
            and self._doors_src_occ == self.occupied_doors
            and self._doors_src_att == self.attended
        ):
            return self._doors_cache
        self._doors_cache_key = sig
        self._doors_src_open = self.open_doors.copy()
        self._doors_src_occ = self.occupied_doors.copy()
        self._doors_src_att = self.attended.copy()
        self._doors_cache = frozenset(
            routine.access(self.open_doors, self.schedule, delivery, emergency)
            | self.occupied_doors
            | self.attended
        )
        return self._doors_cache

    def _hold_thresholds(self):
        self.occupied_doors.clear()
        doors = self.doors
        last_open = self.last_open
        layout = self.layout
        map_h = self._map_h
        for entity in (*self.players.values(), *self.guards, *self.npcs):
            ex, ez = entity.x, entity.z
            x0, x1 = math.floor(ex - RADIUS), math.floor(ex + RADIUS)
            z0, z1 = math.floor(ez - RADIUS), math.floor(ez + RADIUS)
            for z in (z0,) if z0 == z1 else (z0, z1):
                if 0 <= z < map_h:
                    row = layout[z]
                    row_len = len(row)
                    for x in (x0,) if x0 == x1 else (x0, x1):
                        if 0 <= x < row_len:
                            tile = row[x]
                            if tile in doors and doors[tile]["id"] in last_open:
                                self.occupied_doors.add(doors[tile]["id"])
        self.last_open = self.effective_doors()

    def closed(self, tile):
        return tile in self.doors and self.doors[tile]["id"] not in self.effective_doors()

    def can_stand(self, x, z):
        open_doors = self.effective_doors()
        doors = self.doors
        dug = self.underground_sys.dug_tiles
        layout = self.layout
        map_h = self._map_h
        override = self.doors_override
        for row_idx in range(math.floor(z - RADIUS), math.floor(z + RADIUS) + 1):
            if not (0 <= row_idx < map_h):
                return False
            row = layout[row_idx]
            row_len = len(row)
            for col in range(math.floor(x - RADIUS), math.floor(x + RADIUS) + 1):
                if not (0 <= col < row_len):
                    return False
                tile = row[col]
                if tile in foundations.BLOCKS and (col, row_idx) not in dug:
                    return False
                if tile == "=" and override:
                    continue
                if tile in SOLID_TILES or (tile in doors and doors[tile]["id"] not in open_doors):
                    return False
        return True

    @staticmethod
    def _ray_cells(start, end):
        """Yield every grid cell (x, z) touched by the closed segment [start, end] via 2D DDA."""
        x0, z0 = start
        x1, z1 = end
        ix, iz = math.floor(x0), math.floor(z0)
        ex, ez = math.floor(x1), math.floor(z1)
        dx, dz = x1 - x0, z1 - z0
        yield ix, iz
        if dx == 0.0 and dz == 0.0:
            if x0 == ix:
                yield ix - 1, iz
            if z0 == iz:
                yield ix, iz - 1
            if x0 == ix and z0 == iz:
                yield ix - 1, iz - 1
            return
        step_x, t_delta_x, t_max_x = _axis_dda(x0, dx, ix)
        step_z, t_delta_z, t_max_z = _axis_dda(z0, dz, iz)
        extra_x = dx == 0.0 and x0 == ix
        extra_z = dz == 0.0 and z0 == iz
        if extra_x:
            yield ix - 1, iz
        if extra_z:
            yield ix, iz - 1
        for _ in range(abs(ex - ix) + abs(ez - iz) + 2):
            if ix == ex and iz == ez:
                break
            if abs(t_max_x - t_max_z) <= 1e-9:
                yield ix + step_x, iz
                yield ix, iz + step_z
                ix += step_x
                iz += step_z
                t_max_x += t_delta_x
                t_max_z += t_delta_z
                yield ix, iz
            elif t_max_x < t_max_z:
                ix += step_x
                t_max_x += t_delta_x
                yield ix, iz
                if extra_z:
                    yield ix, iz - 1
            else:
                iz += step_z
                t_max_z += t_delta_z
                yield ix, iz
                if extra_x:
                    yield ix - 1, iz

    def can_see(self, start, end, through_door=None, max_range=SIGHT_RANGE):
        x0, z0 = start
        x1, z1 = end
        dx, dz = x1 - x0, z1 - z0
        if dx * dx + dz * dz > max_range * max_range:
            return False
        open_doors = self.effective_doors()
        doors = self.doors
        layout = self.layout
        map_h = self._map_h
        a, b = None, None
        for x, z in self._ray_cells(start, end):
            tile = layout[z][x] if 0 <= z < map_h and 0 <= x < len(layout[z]) else "#"
            if tile in OPAQUE_TILES or (
                tile != through_door and tile in doors and doors[tile]["id"] not in open_doors
            ):
                if a is None:
                    a, b = Point(x0, z0), Point(x1, z1)
                if intersects(a, b, (x + 0.5, z + 0.5, 1, 1)):
                    return False
        return True

    def partner_visible(self):
        """Both players are out of the cells, within hand-signal range and in plain view."""
        a, b = (self.players[role].pos for role in ROLES)
        return all(
            self.tile_at(pos) in self.sectors and self.tile_at(pos) != "." for pos in (a, b)
        ) and self.can_see(a, b, max_range=SIGNAL_RANGE)

    def acoustic_transmission(self, start, end):
        """Return transmission factor in [0, 1] using map acoustics along the line."""
        a, b = Point(*start), Point(*end)
        open_doors = self.effective_doors()
        doors = self.doors
        acoustics = self.acoustics
        factor = 1.0
        seen = set()
        for cell in self._ray_cells(start, end):
            if cell in seen:
                continue
            seen.add(cell)
            x, z = cell
            tile = self.tile(x, z)
            if tile == "#":
                mult = acoustics["wall"]
            elif tile in "|=":
                mult = acoustics["bars"]
            elif tile in "XFU":
                mult = acoustics["cover"]
            elif tile in doors:
                mult = (
                    acoustics["closed_door"]
                    if doors[tile]["id"] not in open_doors
                    else acoustics["open_door"]
                )
            else:
                continue
            if mult < 1.0 and intersects(a, b, (x + 0.5, z + 0.5, 1, 1)):
                factor *= mult
        return factor

    def routine_state(self):
        return (
            routine.state(self.ticks - self.day_start, HZ)[:2]
            if self.reunited
            else ("free_time", 210)
        )

    def prison_clock(self):
        return routine.state(self.ticks - self.day_start, HZ)[2] if self.reunited else "06:55"

    def sector_of(self, role):
        return self.sectors.get(self.tile_at(self.players[role].pos), "cell_block")

    def pipe_connected(self):
        return self.reunited and all(
            self.sector_of(r) in ("underground", "cell_block", "maintenance") for r in ROLES
        )

    def underground(self, role):
        return self.sector_of(role) == "underground"

    def sector_access(self, role, phase=None):
        if phase is None:
            phase, _ = self.routine_state()
        pos = self.players[role].pos
        in_cell = self.tile_at(pos) == "."
        sector = self.sectors.get(self.tile_at(pos), "cell_block")
        if self.doors_override or phase in CALLS or sector == "underground":
            return "allowed"
        if role in self.absent or self.alert_until.get(sector, 0) > self.ticks:
            return "restricted"
        if (
            self.reunited
            and sector in ("security", "director")
            and self.permits[role] <= self.ticks
            and not self.has_item(role, "service_key")
        ):
            return "restricted"
        if not self.reunited and sector == "cell_block":
            return "allowed" if in_cell else "restricted"
        if phase not in ("meal_time", "lockdown"):
            if self.heat_level() >= 5 and sector in (
                "security",
                "maintenance",
                "storage",
                "perimeter",
            ):
                return "restricted"
            return "allowed"
        if phase == "meal_time":
            if (sector == "cell_block" and not in_cell) or sector == "security":
                return "restricted" if self.heat_level() >= 5 else "tolerated"
            return "allowed"
        return "allowed" if in_cell else "restricted"

    def near_starting_door(self, role):
        player = self.players[role]
        mark = self.starting_doors[role]
        return (
            self.schedule != "lockdown"
            and self.closed(mark)
            and self.tile_at(player.pos) == "."
            and any(math.dist(player.pos, cell) <= REACH for cell in self.door_cells[mark])
        )

    def near_panel(self):
        pos = self.players[SMUG].pos
        dx, dz = pos[0] - self.panel_position[0], pos[1] - self.panel_position[1]
        return dx * dx + dz * dz <= _REACH_SQ and self.can_see(pos, self.panel_position)

    def near_access(self, pos):
        px, pz = pos
        best_sq = _REACH_SQ + 1e-9
        best_mark = ""
        for mark, cx, cz in self._access_cells:
            dx, dz = px - cx, pz - cz
            if abs(dx) > REACH or abs(dz) > REACH:
                continue
            d_sq = dx * dx + dz * dz
            if d_sq < best_sq and self.can_see(pos, (cx, cz), through_door=mark):
                best_sq = d_sq
                best_mark = mark
        return best_mark

    def near_inspection(self, pos):
        px, pz = pos
        best_sq = _REACH_SQ + 1e-9
        best_name = ""
        for name, at in self.inspections.items():
            dx, dz = px - at[0], pz - at[1]
            if abs(dx) > REACH or abs(dz) > REACH:
                continue
            d_sq = dx * dx + dz * dz
            if d_sq < best_sq and self.can_see(pos, at):
                best_sq = d_sq
                best_name = name
        return best_name

    def nearest_world_item(self, role):
        px, pz = self.players[role].pos
        best, best_sq = None, _REACH_SQ + 1e-6
        for item in self.items.values():
            if item["state"] != "world":
                continue
            ix, iz = item["position"]
            dx, dz = px - ix, pz - iz
            if abs(dx) > REACH or abs(dz) > REACH:
                continue
            d_sq = dx * dx + dz * dz
            if d_sq <= best_sq and self.can_see((px, pz), (ix, iz)):
                best, best_sq = item, d_sq
        return best

    def nearest_stash(self, role):
        px, pz = self.players[role].pos
        for stash in self.stashes.values():
            sx, sz = stash["position"]
            if (px - sx) ** 2 + (pz - sz) ** 2 <= _REACH_SQ:
                return stash
        return None

    def nearest_pass_through(self, role):
        px, pz = self.players[role].pos
        for pt in self.pass_throughs.values():
            sx, sz = pt["position"]
            if (px - sx) ** 2 + (pz - sz) ** 2 <= _REACH_SQ:
                return pt
        return None

    def nearest_distractor(self, role):
        px, pz = self.players[role].pos
        for dist in self.distractors.values():
            sx, sz = dist["position"]
            if (px - sx) ** 2 + (pz - sz) ** 2 <= _REACH_SQ:
                return dist
        return None

    def near_tunnel_entry(self, role):
        if not self.tunnel:
            return False
        px, pz = self.players[role].pos
        tx, tz = self.tunnel["entry"]
        return (px - tx) ** 2 + (pz - tz) ** 2 <= _REACH_SQ

    def near_tunnel_exit(self, role):
        if not self.tunnel:
            return False
        px, pz = self.players[role].pos
        tx, tz = self.tunnel["exit"]
        return (px - tx) ** 2 + (pz - tz) ** 2 <= _REACH_SQ

    def near_boat_hull(self, role):
        if not self.boat:
            return False
        px, pz = self.players[role].pos
        tx, tz = self.boat["hull_station"]
        return (px - tx) ** 2 + (pz - tz) ** 2 <= _REACH_SQ

    def near_boat_test(self, role):
        if not self.boat:
            return False
        px, pz = self.players[role].pos
        tx, tz = self.boat["test_station"]
        return (px - tx) ** 2 + (pz - tz) ** 2 <= _REACH_SQ

    def near_activity(self, role):
        px, pz = self.players[role].pos
        best, best_sq = None, _REACH_SQ
        for spec in self.activities.values():
            sx, sz = spec["position"]
            d_sq = (px - sx) ** 2 + (pz - sz) ** 2
            if d_sq <= best_sq:
                best, best_sq = spec, d_sq
        return best

    def _find_path(self, start_cell, goal_cell):
        if start_cell == goal_cell:
            return []
        open_doors = self.effective_doors()
        key = (start_cell, goal_cell, open_doors)
        if key in self._path_cache:
            return list(self._path_cache[key])
        queue = deque([start_cell])
        came_from = {start_cell: None}
        doors = self.doors
        while queue:
            cx, cz = queue.popleft()
            if (cx, cz) == goal_cell:
                break
            for nx, nz in ((cx - 1, cz), (cx + 1, cz), (cx, cz - 1), (cx, cz + 1)):
                if (nx, nz) in came_from:
                    continue
                tile = self.tile(nx, nz)
                if tile in SOLID_TILES or (tile in doors and doors[tile]["id"] not in open_doors):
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

    def _guard_route(self, start, target, escorted=False):
        """Return (cell centres to walk through, whether the target itself is reachable)."""
        steps = max(1, math.ceil(math.dist(start, target) / 0.15))
        if all(
            self.can_stand(
                start[0] + (target[0] - start[0]) * i / steps,
                start[1] + (target[1] - start[1]) * i / steps,
            )
            for i in range(1, steps + 1)
        ):
            return [], True
        open_doors = self.effective_doors()
        supervised = (
            routine.access(self.open_doors, "meal_call", False, False) if escorted else set()
        )
        start_cell = (math.floor(start[0]), math.floor(start[1]))
        goal_cell = (math.floor(target[0]), math.floor(target[1]))
        came_from = {start_cell: None}
        queue = deque([start_cell])
        best, best_dist = start_cell, math.inf
        doors = self.doors
        while queue:
            cell = queue.popleft()
            distance = math.dist((cell[0] + 0.5, cell[1] + 0.5), target)
            if distance < best_dist:
                best, best_dist = cell, distance
            if cell == goal_cell:
                best = cell
                break
            cx, cz = cell
            for neighbor in ((cx - 1, cz), (cx + 1, cz), (cx, cz - 1), (cx, cz + 1)):
                if neighbor in came_from:
                    continue
                tile = self.tile(*neighbor)
                passable = tile not in SOLID_TILES or (tile == "=" and self.doors_override)
                closed_door = tile in doors and doors[tile]["id"] not in open_doors
                if passable and (not closed_door or doors[tile]["id"] in supervised):
                    came_from[neighbor] = cell
                    queue.append(neighbor)
        path = []
        cell = best
        while cell is not None:
            path.append((cell[0] + 0.5, cell[1] + 0.5))
            cell = came_from[cell]
        path.reverse()
        return path[1:] or path, best == goal_cell

    def near_bed(self, role):
        return (
            self.schedule == "lockdown"
            and not self.crouching[role]
            and math.dist(self.players[role].pos, self.spawns[role]) < 0.9
        )

    def near_reunion(self, role):
        pos = self.players[role].pos
        return (
            not self.reunited
            and self.tile_at(pos) == "m"
            and math.dist(pos, self.reunion_point) <= REUNION_RADIUS
        )

    def reunion_ready(self):
        return all(self.near_reunion(role) for role in ROLES)
