"""Fixed-step co-op simulation shared by the local stdio runner and online rooms."""

import json
import math
import random
import sys
from dataclasses import dataclass

HZ = 60
SPEED = 4.2
RADIUS = 0.30
WIDTH, DEPTH, CORRIDOR_DEPTH = 14.0, 9.0, 3.0
CELL_WIDTH = WIDTH / 2
DOOR_WIDTH = 2.0
FRONT_BAR_WIDTH = (CELL_WIDTH - DOOR_WIDTH) / 2
NAV, SMUG = ROLES = ("Navigator", "Smuggler")
SYMBOLS = ("Triangle", "Circle", "Square")
SIGNALS = (*SYMBOLS, "NOW")

# Geometry is shared by the collision, sight and rendering code. Bounds are
# (centre x, centre z, width, depth). The screen is the solid part of the divider.
PARTITION = (0.0, 0.0, 0.20, DEPTH)
SCREEN = (0.0, -2.95, 0.26, 3.1)
CELL_FRONTS = [
    (
        bay * CELL_WIDTH / 2 + side * (DOOR_WIDTH + FRONT_BAR_WIDTH) / 2,
        DEPTH / 2,
        FRONT_BAR_WIDTH,
        0.20,
    )
    for bay in (-1, 1)
    for side in (-1, 1)
]
FURNITURE = [{"model": "bunk", "bounds": (side * 5.85, -2.35, 1.00, 2.10)} for side in (-1, 1)] + [
    {"model": "toilet", "bounds": (side * 1.55, -3.85, 0.54, 0.92)} for side in (-1, 1)
]
GATES = [(side * 3.5, 4.5, DOOR_WIDTH, 0.22) for side in (-1, 1)]
SOLID = [SCREEN, *(p["bounds"] for p in FURNITURE if p["model"] == "bunk")]
OBSTACLES = [PARTITION, SCREEN, *CELL_FRONTS, *(p["bounds"] for p in FURNITURE)]
LEVERS = {NAV: (-3.5, 2.65), SMUG: (3.5, 2.65)}
PANEL = (2.65, 0.10)
EXIT = (0.0, 6.35, 4.5, 1.95)
REACH = 1.24
GUARD_Z = 5.20
BEAM_END = -0.32
HEARING = 6.5
VOICE_RANGE = 8.5
ROOM = {
    "width": WIDTH,
    "depth": DEPTH,
    "corridor_depth": CORRIDOR_DEPTH,
    "partition": PARTITION,
    "screen": SCREEN,
    "cell_fronts": CELL_FRONTS,
    "furniture": FURNITURE,
    "gates": GATES,
    "levers": LEVERS,
    "panel": PANEL,
    "exit": EXIT,
    "reach": REACH,
    "guard_z": GUARD_Z,
    "beam_end": BEAM_END,
}


def contains(rect, x, z, margin=0.0):
    cx, cz, w, d = rect
    return abs(x - cx) <= w / 2 + margin and abs(z - cz) <= d / 2 + margin


def can_stand(x, z, opened=False):
    if (
        abs(x) > WIDTH / 2 - RADIUS
        or not -DEPTH / 2 + RADIUS <= z <= DEPTH / 2 + CORRIDOR_DEPTH - RADIUS
    ):
        return False
    if not opened and any(contains(g, x, z, RADIUS) for g in GATES):
        return False
    return not any(contains(o, x, z, RADIUS) for o in OBSTACLES)


def intersects(a, b, rect):
    """Clip the sight segment against each axis of a solid rectangle."""
    cx, cz, w, d = rect
    lo, hi = 0.0, 1.0
    for start, end, mid, half in ((a.x, b.x, cx, w / 2), (a.z, b.z, cz, d / 2)):
        if abs(end - start) < 1e-8:
            if abs(start - mid) > half:
                return False
            continue
        t1 = (mid - half - start) / (end - start)
        t2 = (mid + half - start) / (end - start)
        lo, hi = max(lo, min(t1, t2)), min(hi, max(t1, t2))
        if lo > hi:
            return False
    return True


@dataclass
class Player:
    x: float
    z: float
    crouch: bool = False
    holding: bool = False
    signal_menu: bool = False
    received: str = ""
    count: int = 0
    feedback: str = ""
    feedback_time: int = 0

    @property
    def pos(self):
        return self.x, self.z

    def near(self, point):
        return math.dist(self.pos, point) <= REACH

    def say(self, text):
        self.feedback = text
        self.feedback_time = 95

    def move(self, keys, opened):
        if self.feedback_time:
            self.feedback_time -= 1
            if not self.feedback_time:
                self.feedback = ""
        self.crouch = "crouch" in keys
        dx = ("right" in keys) - ("left" in keys)
        dz = ("down" in keys) - ("up" in keys)
        if dx or dz:
            distance = SPEED * (0.56 if self.crouch else 1) / HZ / math.hypot(dx, dz)
            if can_stand(self.x + dx * distance, self.z, opened):
                self.x += dx * distance
            if can_stand(self.x, self.z + dz * distance, opened):
                self.z += dz * distance


@dataclass
class Guard:
    x: float = -6.0
    direction: int = 1
    target: float = 0.0
    investigate: int = 0
    suspicion: int = 0

    @property
    def spread(self):
        return 3.0 if self.investigate else 2.25

    def hears(self, player):
        return math.dist(player.pos, (self.x, GUARD_Z)) <= HEARING

    def sees(self, player):
        # The cone drawn on the floor uses the same slope and base as this test.
        if math.dist(player.pos, (self.x, GUARD_Z)) < 0.78:
            return True
        depth = GUARD_Z - player.z
        if not 0 <= depth <= GUARD_Z - BEAM_END:
            return False
        if player.crouch and player.z < 4.5:
            return False
        return abs(self.x - player.x) <= 0.34 + self.spread * depth / (GUARD_Z - BEAM_END)

    def advance(self, players, noise):
        for role in noise:
            if self.hears(players[role]):
                self.investigate = 3 * HZ
                self.target = players[role].x
                break
        if self.investigate:
            self.investigate -= 1
            self.x += max(-4 / HZ, min(4 / HZ, self.target - self.x))
        else:
            self.x += self.direction * 1.75 / HZ
            if abs(self.x) >= 6.0:
                self.direction = -1 if self.x > 0 else 1
        self.x = max(-6.0, min(6.0, self.x))
        seen = any(self.sees(p) for p in players.values())
        self.suspicion = max(0, self.suspicion + (1 if seen else -2))
        return self.suspicion >= HZ


class Session:
    def __init__(self):
        self.mode = "start"
        self.elapsed = self.captures = self.sent = self.missed = 0
        self.first_signal = None
        self.begin_stage(1)

    def begin_stage(self, stage):
        self.stage = stage
        self.code = [random.choice(SYMBOLS)] if stage == 1 else random.sample(SYMBOLS, 3)
        self.opened = False
        self.reset_checkpoint()

    def reset_checkpoint(self):
        z = -0.60 if self.stage == 1 else -2.45
        self.players = {NAV: Player(-3.5, z), SMUG: Player(3.5, z)}
        self.guard = Guard()
        self.slots = list(self.code) if self.opened else []
        self.armed = self.opened
        self.panel = self.map = False
        self.hold = self.recovery = 0
        self.noise = []

    def visible(self):
        return not any(intersects(self.players[NAV], self.players[SMUG], wall) for wall in SOLID)

    def signal(self, role, symbol):
        sender = self.players[role]
        sender.signal_menu = False
        if not self.visible():
            self.missed += 1
            sender.say("Blocked · move past the solid wall")
            return
        other = self.players[SMUG if role == NAV else NAV]
        other.received = symbol
        other.count += 1
        sender.say("Sent · " + symbol)
        self.sent += 1
        if self.first_signal is None:
            self.first_signal = self.elapsed

    def enter(self, symbol):
        self.slots.append(symbol)
        if len(self.slots) < len(self.code):
            return
        if self.slots == self.code:
            self.armed = True
            self.panel = self.map = False
            for player in self.players.values():
                player.signal_menu = False
                player.say("Accepted · find your lever")
        else:
            self.slots.clear()
            for player in self.players.values():
                player.say("Wrong code · try again")

    def act(self, role, action):
        player = self.players[role]
        if action == "signal":
            player.signal_menu = not player.signal_menu
        elif action in SIGNALS and player.signal_menu:
            self.signal(role, action)
        elif (
            action in SYMBOLS
            and role == SMUG
            and self.panel
            and player.near(PANEL)
            and not self.armed
        ):
            self.enter(action)
        elif action == "map" and role == NAV:
            self.map = not self.map
        elif action == "use" and not self.opened:
            if player.near(LEVERS[role]):
                if not self.armed:
                    player.say("Locked · solve the panel first")
            elif role == NAV:
                self.map = not self.map
            elif not self.armed and player.near(PANEL):
                self.panel = not self.panel
                player.signal_menu = False
            else:
                player.say("Move closer to the lever" if self.armed else "Move closer to the panel")

    def tick(self, inputs):
        menu = inputs.get("menu")
        if menu == "restart" and self.mode in ("paused", "won"):
            self.__init__()
            self.mode = "play"
            return
        if menu == "play" and self.mode in ("start", "paused"):
            self.mode = "play"
            return
        if menu == "pause" and self.mode == "play":
            self.mode = "paused"
            return
        if self.mode != "play":
            return
        self.elapsed += 1
        if self.recovery:
            self.recovery -= 1
            if not self.recovery:
                self.reset_checkpoint()
            return

        self.noise = []
        for role, player in self.players.items():
            keys = inputs.get(role, {}).get("held", ())
            player.move(keys, self.opened)
            if "noise" in keys:
                self.noise.append(role)
        if not self.players[SMUG].near(PANEL):
            self.panel = False
        for role, player in self.players.items():
            for action in inputs.get(role, {}).get("press", ()):
                self.act(role, action)
            player.holding = (
                self.armed
                and not self.opened
                and player.near(LEVERS[role])
                and "use" in inputs.get(role, {}).get("held", ())
            )

        if self.stage == 2 and self.guard.advance(self.players, self.noise):
            self.captures += 1
            self.recovery = 90
            return
        if all(p.holding for p in self.players.values()):
            self.hold += 1
            if self.hold == HZ:
                self.opened = True
                self.map = False
                for p in self.players.values():
                    p.holding = False
                    p.signal_menu = False
                    p.say("Gates open")
        elif not self.opened:
            if self.hold:
                for p in self.players.values():
                    p.say("Released · hold together for 1 s")
            self.hold = 0
        if self.opened and all(contains(EXIT, *p.pos) for p in self.players.values()):
            if self.stage == 1:
                self.begin_stage(2)
            else:
                self.mode = "won"

    def snapshot(self):
        guard = self.guard
        hud = {}
        for role, p in self.players.items():
            hud[role] = {
                "crouch": p.crouch,
                "holding": p.holding,
                "lever": p.near(LEVERS[role]),
                "panel": role == SMUG and p.near(PANEL),
                "exit": contains(EXIT, *p.pos),
                "select": p.signal_menu,
                "received": p.received,
                "count": p.count,
                "feedback": p.feedback,
                "risk": self.stage == 2 and guard.hears(p),
                "seen": self.stage == 2 and guard.sees(p),
                "noise": role in self.noise,
                "corridor": p.z >= 4.5,
                "clear": abs(guard.x - LEVERS[role][0]) > (4.1 if guard.investigate else 2.85),
            }
        hud[NAV]["clue"] = self.code if self.map else []
        hud[SMUG]["active"] = self.panel
        hud[SMUG]["slots"] = self.slots.copy()
        return {
            "type": "state",
            "mode": self.mode,
            "stage": self.stage,
            "players": {role: p.pos for role, p in self.players.items()},
            "hud": hud,
            "sight": self.visible(),
            "range": math.dist(*(p.pos for p in self.players.values())) <= VOICE_RANGE,
            "length": len(self.code),
            "armed": self.armed,
            "hold": self.hold / HZ,
            "open": self.opened,
            "guard": {
                "x": guard.x,
                "spread": guard.spread,
                "alert": guard.suspicion / HZ,
                "investigating": bool(guard.investigate),
            },
            "caught": self.recovery > 0,
            "time": self.elapsed // HZ,
            "captures": self.captures,
            "sent": self.sent,
            "missed": self.missed,
            "first": round(self.first_signal / HZ, 1) if self.first_signal is not None else None,
        }


def send(message):
    print(json.dumps(message, separators=(",", ":"), ensure_ascii=True), flush=True)


def run():
    session = Session()
    send({**session.snapshot(), "type": "ready", "room": ROOM})
    for line in sys.stdin:
        # A slow renderer may submit several fixed physics ticks in one batch.
        for inputs in json.loads(line):
            session.tick(inputs)
        send(session.snapshot())


if __name__ == "__main__":
    try:
        run()
    except BrokenPipeError:
        pass
