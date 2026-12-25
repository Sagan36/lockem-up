"""Room-local queues, shift handovers, relationships and evidence."""

from math import dist

INTERESTS = {
    "athlete": ("gym", "treino"),
    "bookworm": ("library", "plantas"),
    "hustler": ("pool", "sinuca"),
    "brawler": ("boxing", "boxe"),
    "cook": ("kitchen", "cozinha"),
    "inmate": ("mining", "pedreira"),
}
DUTIES = {
    "yard_walker_1": "gardening",
    "yard_walker_2": "mining",
    "athlete_3": "boxing",
    "hustler_1": "selling",
}


class PrisonLife:
    def __init__(self, roles, hz):
        self.hz = hz
        self.lanes = []
        self.evidence = {}
        self.strikes = dict.fromkeys(roles, 0)
        self.warnings = {}
        self.chats = set()
        self.rewards = set()
        self.shift = 0

    def phase(self, g, phase):
        self.lanes.clear()
        if phase == "meal_call":
            # The next inmate takes the vacated place when the head clears the gate.
            waiting = [n for n in g.npcs if not n.cell_bound and n.archetype != "cook"]
            for point in g.queue.values():
                self.lanes.append([point, []])
            for n in sorted(waiting, key=lambda a: dist(a.pos, g.queue[next(iter(g.queue))])):
                _, line = min(self.lanes, key=lambda lane: len(lane[1]))
                n.queued = False
                line.append(n)
        if phase == "roll_call":
            self.chats.clear()
            self.rewards.clear()
            for role in self.strikes:
                self.strikes[role] = max(0, self.strikes[role] - 1)
        if phase in ("recreation", "roll_call"):
            self.shift = int(phase == "recreation")
            for guard in g.guards:
                self.assign(guard)
            if self.shift:
                g.push_event("Turno da noite · patrulhas em sentido inverso", "warn")

    def assign(self, guard):
        if not hasattr(guard, "day_route"):
            guard.day_route = tuple(guard.waypoints)
        guard.waypoints = list(reversed(guard.day_route)) if self.shift else list(guard.day_route)
        guard.wp_index = min(
            range(len(guard.waypoints)), key=lambda i: dist(guard.pos, guard.waypoints[i])
        )
        guard.nav_key = None
        guard.pause_ticks = self.hz

    def queue_target(self, g, npc):
        for (x, z), line in self.lanes:
            if npc not in line:
                continue
            index = line.index(npc)
            if not index:
                if npc.z > 29 or g.tile_at(npc.pos) == "f":
                    line.pop(0)
                    return npc.canteen
                if dist(npc.pos, (x, z)) < 0.15:
                    npc.queued = True
                if getattr(npc, "queued", False):
                    return npc.canteen
            # Reserve the central aisle. Crates at the top split the tail into two lines.
            return (x, z - index) if index < 6 else (x + (-1 if x < 18 else 1), z - 5)
        return npc.canteen

    def bond(self, g, role, activity):
        for npc in g.npcs:
            if INTERESTS.get(npc.archetype, INTERESTS["inmate"])[0] == activity:
                g.economy_sys.adjust_opinion(role, npc.id, 8)

    def greet(self, g, role, npc):
        key = role, npc.id
        if key not in self.chats:
            g.economy_sys.adjust_opinion(role, npc.id, 4)
            self.chats.add(key)
        trust = g.economy_sys.get_opinion(role, npc.id)
        if trust >= 60 and key not in self.rewards:
            self.rewards.add(key)
            g.favors[role] += 1
            g.push_event(f"{npc.name} · confiança {trust} · +1 favor", "good")
        return trust, INTERESTS.get(npc.archetype, INTERESTS["inmate"])[1]

    def warn(self, g, role, source, pos, cause, seconds=2):
        p = g.players[role]
        dx, dz = pos[0] - p.x, pos[1] - p.z
        direction = ("E" if dx > 0 else "O") if abs(dx) > abs(dz) else ("S" if dz > 0 else "N")
        self.warnings[role] = (g.ticks + seconds * self.hz, f"{source} · {direction} · {cause}")

    def alert(self, g, role):
        deadline, text = self.warnings.get(role, (0, ""))
        return text if g.ticks < deadline else ""

    def report(self, g, key, point, cause):
        self.evidence[key] = (g.ticks + 5 * self.hz, point, cause)

    def investigate(self, g):
        if not g.reunited or not g.guards or g.ticks % self.hz:
            return
        for key, (when, point, cause) in list(self.evidence.items()):
            item = g.items.get(key, {})
            if item.get("state") == "world" and dist(item["position"], point) < 1:
                del self.evidence[key]
                continue
            if g.ticks < when:
                continue
            candidates = [
                guard
                for guard in g.guards
                if guard.state == "patrol"
                and dist(guard.pos, point) < 12
                and g._guard_route(guard.pos, point)[1]
            ]
            if not candidates:
                continue
            guard = min(candidates, key=lambda a: dist(a.pos, point))
            guard.target_role = ""
            guard.target = point
            guard.alert_ticks = 9 * self.hz
            guard.state = "investigating"
            guard.face(*point)
            g.push_event(f"{guard.name} · {cause}", "warn")
            del self.evidence[key]

    def caught(self, g, role, reason):
        self.strikes[role] += 1
        count = self.strikes[role]
        duration = min(90, 45 + 15 * (count - 1))
        self.warnings[role] = (
            g.ticks + 6 * self.hz,
            f"{reason} · infração {count} · alerta {duration}s",
        )
        if count > 1:
            g.permits[role] = 0
            g.economy_sys.adjust_opinion(role, "hustler_1", -5)
        return duration
