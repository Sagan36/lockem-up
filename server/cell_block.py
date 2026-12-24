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
    from .sim import (
        CombatSystem,
        CraftingSystem,
        EconomySystem,
        InventorySystem,
        UndergroundSystem,
        VitalsSystem,
        load_catalog,
    )
    from .sim import work, routine, services, foundations, billiards, prison_life
    from .sim.catalog import item_spec
    from .sim.inventory import MAX_POCKET_ITEMS
    from .sim.vitals import (
        BASE_STAT,
        ENERGY_BULKY_RATE,
        ENERGY_DIG_FAST_RATE,
        ENERGY_DIG_QUIET_RATE,
        ENERGY_REGEN_CELL,
        ENERGY_REGEN_IDLE,
        ENERGY_REGEN_WALK,
        HP_REGEN_CELL,
        MAX_ENERGY,
        MAX_HP,
        MAX_PERSONAL_HEAT,
        MAX_STAT,
        MIN_DIG_ENERGY,
        PERSONAL_HEAT_DECAY,
    )
else:
    from session import HZ, NAV, ROLES, SIGNALS, SMUG, SYMBOLS, Player, intersects
    from sim import (
        CombatSystem,
        CraftingSystem,
        EconomySystem,
        InventorySystem,
        UndergroundSystem,
        VitalsSystem,
        load_catalog,
    )
    from sim import work, routine, services, foundations, billiards, prison_life
    from sim.catalog import item_spec
    from sim.inventory import MAX_POCKET_ITEMS
    from sim.vitals import (
        BASE_STAT,
        ENERGY_BULKY_RATE,
        ENERGY_DIG_FAST_RATE,
        ENERGY_DIG_QUIET_RATE,
        ENERGY_REGEN_CELL,
        ENERGY_REGEN_IDLE,
        ENERGY_REGEN_WALK,
        HP_REGEN_CELL,
        MAX_ENERGY,
        MAX_HP,
        MAX_PERSONAL_HEAT,
        MAX_STAT,
        MIN_DIG_ENERGY,
        PERSONAL_HEAT_DECAY,
    )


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

ROUTINE_PHASES = routine.PHASES
CALLS = routine.CALLS

MEAL_START = sum(duration for _, duration in ROUTINE_PHASES[:3])
ROUTINE_CYCLE_TICKS = sum(int(duration * HZ) for _, duration in ROUTINE_PHASES)
FOCUS_READY_TICKS = int(0.6 * HZ)
FRISK_TICKS = int(1.4 * HZ)
FRISK_GRACE_TICKS = int(4.0 * HZ)
MASK_NOISE_FACTOR = 0.45
SLOT_ACTIONS = {
    "Triangle": 0, "Circle": 1, "Square": 2, "NOW": 3, "slot_5": 4, "slot_6": 5,
}
STUDY_TOPICS = ("Blueprints", "Locksmithing", "Tunneling")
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
CROUCH_VISION_FACTOR = 0.72
SIGNAL_RANGE = 5.0  # Hand signals only read across the gallery bars, not from the panel.
SWEEP_SUSPICION_RATE = 1.2  # Galleries before reunion: about 0.8 s in view until capture.
REUNION_RADIUS = 2.4
REUNION_HOLD_TICKS = int(1.2 * HZ)
REUNION_DECAY = 6  # Hold ticks lost per tick once either player lets go.
FEEDBACK_TICKS = int(4.5 * HZ)
TALK_RANGE = REACH + 0.5
COOK_TALK_RANGE = 2.9  # Chef Sal is always behind the serving counter.
DIALOGUE_TICKS = int(8.0 * HZ)
DIALOGUE_LEAVE_RANGE = 3.8
SPEECH_TICKS = int(5.5 * HZ)
AMBIENT_RANGE = 3.2
AMBIENT_CD_TICKS = int(20.0 * HZ)


class Line(NamedTuple):
    text: str
    bubble: str
    hint: str = ""
    clue: bool = False  # Announce the hint once in the event feed.


# Lines per NPC and story stage. A stage without its own line falls back to the
# next one listed by CellBlockSession.story_stages().
DIALOGUE = {
    "left_inner": {
        "cells": Line("Lockdown sweep tonight. The West Officer walks a loop past our doors. "
                      "Wait for the boots to move away, then go, and stay low.",
                      "Sweep tonight. Wait for the boots to pass.",
                      "Crouch (Q) so guards need to be closer to spot you"),
        "wire": Line("Maintenance dropped a coil of Copper Wire by the south wall, just west of the laundry cart. "
                     "The West Officer passes right over it, so grab it when they turn the corner.",
                     "Copper Wire. South wall, by the laundry cart.",
                     "Copper Wire is on the south wall of the West Gallery, near the Laundry Cart", True),
        "code": Line("Hear that hum? The East Panel has power again. Those marks on your arm are the code, "
                     "and the order matters.",
                     "Panel's humming. Check your tattoo.",
                     "Read the tattoo (M), then signal all 3 symbols in order"),
        "gate": Line("Both gallery gates are open! The courtyard bolt is too heavy for one person. Pull it together.",
                     "Gates are open. Pull that bolt together!",
                     "Both hold E at the Courtyard Gate"),
        "escape": Line("The sweep is over, so walk easy. The corner of the Navigator's cell sounds hollow. "
                       "Someone with a Metal Spoon could dig there.",
                       "That cell corner sounds hollow...",
                       "Bring the Metal Spoon to the Navigator's cell to dig a tunnel", True),
        "tunnel": Line("I can hear you digging through the wall. Go slow, and throw the rug over it when boots come by.",
                       "Cover that hole when boots come by.",
                       "Q+E digs quietly · T covers the tunnel"),
    },
    "left_outer": {
        "cells": Line("Keep your voice down. Shouting (V) near an officer brings them straight to you. "
                      "The two wings talk with their hands, through the central bars.",
                      "Don't shout. Use your hands.",
                      "Signal with C, then 1 / 2 / 3, at the central bars", True),
        "wire": Line("Officer in your way? Shove the Laundry Cart. They will come to check the racket, "
                     "and you slip around the other side. And no shouting (V): use your hands (C) at the central bars.",
                     "Shove the laundry cart. They'll come running.",
                     "E at the Laundry Cart pulls the West Officer away · signal with C at the bars", True),
        "code": Line("Your partner can't see your hands from the panel. Make them come to the bars, "
                     "then show one symbol at a time.",
                     "They have to come to the bars to see you.",
                     "Hand signals need a clear view within about 5 tiles"),
        "gate": Line("Corridor is clear. Meet them in the middle and stop whispering to me!",
                     "Corridor's clear. Go!",
                     "Meet at the Courtyard Gate"),
        "escape": Line("Out there it is the same rule: hands before voices. And shelves hide you better than luck does.",
                       "Hands before voices. Always.",
                       "Guards hear your voice chat"),
    },
    "right_inner": {
        "wire": Line("The East Panel wiring is severed. Copper from the West side would fix it, and small things "
                     "fit through the slot in the central bars.",
                     "Panel's dead. Pass copper through the bars.",
                     "The panel needs Copper Wire · small items fit through the central bars", True),
        "code": Line("Nice wiring. Now it wants three symbols in order. Get one wrong and it buzzes "
                     "loud enough to bring the East Officer.",
                     "Three symbols. A wrong one buzzes loud.",
                     "Read your partner's signals at the bars, then enter all 3"),
        "gate": Line("You did it, the gates are open. The lower corridor leads to the courtyard.",
                     "Gates are open. Head down!",
                     "Meet your partner in the lower corridor"),
        "escape": Line("They never fixed that panel properly. If the power station goes down too, "
                       "every camera in this place goes blind.",
                       "Cut the power and the cameras go blind.",
                       "Sabotage the Power Station in Maintenance for a 25s blackout", True),
    },
    "right_outer": {
        "cells": Line("Work that lock with your clip. Two pins. Lift slowly, let go when it feels right, "
                      "and only while the East Officer is far off. A slip rattles the whole door.",
                      "Two pins. Lift slow, release in the green.",
                      "Hold E to lift a pin, release it in the green zone", True),
        "wire": Line("Wait for the East Officer to turn before you move. Your false pocket hides one small thing "
                     "from their eyes, but never from a frisk.",
                     "Wait for the officer to turn around.",
                     "Your false pocket hides 1 small item from sight, not from frisks", True),
        "code": Line("Watch your partner's hands at the bars and remember the order. Then back to the panel "
                     "while the officer walks the far side.",
                     "Remember the order. Then back to the panel.",
                     "All 3 symbols must be signalled before they work"),
        "gate": Line("Go on, your partner will be waiting downstairs. That bolt needs four hands.",
                     "That bolt needs four hands.",
                     "Both hold E at the Courtyard Gate"),
        "escape": Line("Picked your own cell open, eh? The library shortcut has a nastier lock. "
                       "Three pins, and it needs the Service Key.",
                       "Nice lockwork. Try the library next.",
                       "The Service Key is kept in Security"),
    },
    "brawler_bruno": {
        "escape": Line("Rico owes me a dessert. I would settle it right here, but not for free. "
                       "Win a favor at the Yard Pool Table, then come and see me.",
                       "Bring me a favor and I'll start something.",
                       "Win at the Pool Table, then spend 1 Favor here to start a Canteen Brawl", True),
    },
    "brawler_rico": {
        "escape": Line("Bruno talks big. One favor from the pool table and I will shut that mouth, "
                       "loud enough to drag the Canteen Guard over.",
                       "One favor and Bruno goes down.",
                       "A Canteen Brawl pulls the Canteen Guard away", True),
    },
    "canteen_cook": {
        "escape": Line("Take a tray and you belong here, nobody asks questions. And, quietly: somebody left a "
                       "sturdy Metal Spoon on the west mess table. I never saw it.",
                       "Psst... Metal Spoon, west table.",
                       "Metal Spoon on the west mess table · a full tray gives a 45s Meal Alibi", True),
        "tunnel": Line("My spoon went missing, and now there is dirt on somebody's sleeves. "
                       "Grab a tray and look hungry.",
                       "Grab a tray and look hungry.",
                       "A full tray gives a 45s Meal Alibi in the Mess Hall"),
    },
    "bookworm_1": {
        "escape": Line("There is an island blueprint in the Director's Office, south of here. It marks an old guard "
                       "boat at the south dock. Damaged, but it still floats.",
                       "The Director's blueprint shows a boat.",
                       "Inspect the island plan in the Director's Office, south of the Library", True),
        "boat": Line("You found timber for the boat! One of you fits the plank while the other tests it "
                     "from the dock lever.",
                     "One fits the plank, one pulls the lever.",
                     "Fit the plank at the hull, test at the Dock Lever"),
    },
    "bookworm_2": {
        "escape": Line("That locked door on the east wall goes straight into Maintenance. The Service Key "
                       "and a steady hand would open it.",
                       "That east door is a shortcut.",
                       "Library shortcut: Service Key from Security, then 3 pins", True),
        "boat": Line("The old dock is on the east coast path. Two seats, two oars. Nobody rows out of here alone.",
                     "Two seats, two oars.",
                     "Both players must board the repaired boat"),
    },
    "hustler_1": {
        "escape": Line("Name's Eddie. Two clean shots on my table and I owe you a Favor. "
                       "Around here, a favor buys a very loud distraction.",
                       "Two clean shots and I owe you one.",
                       "Win at the Pool Table for 1 Favor Token", True),
    },
    "hustler_2": {
        "escape": Line("Line up with the green mark and don't baby the shot. Bruno and Rico both take favors, "
                       "if you need a guard looking elsewhere.",
                       "Don't baby the shot.",
                       "Spend Favors on Bruno or Rico in the Mess Hall"),
    },
    "athlete_1": {
        "escape": Line("Three clean reps and you will feel it for a minute and a half. Heavy stuff stops feeling heavy.",
                       "Three clean reps. Come on!",
                       "Yard Gym: +STRENGTH for 90s, faster with heavy cargo"),
    },
    "athlete_2": {
        "escape": Line("You want to haul Boat Timber across this place? Lift first. It slows you to a crawl otherwise.",
                       "Lift first, haul later.",
                       "Boat Timber is in Storage · strength makes it faster to carry"),
        "boat": Line("You hauled that timber? Respect. Now sit down before you pull something.",
                     "You hauled that? Respect."),
    },
    "athlete_3": {
        "escape": Line("Strong arms dig faster, too. Not that anyone here would be digging.",
                       "Strong arms dig faster...",
                       "Strength also speeds up tunnel digging"),
    },
    "athlete_4": {
        "escape": Line("Don't drop the bar. The Yard Warden hears that clang from across the court.",
                       "Don't drop the bar!",
                       "Missed reps make noise"),
    },
    "yard_walker_1": {
        "escape": Line("The tower light on the coast never stops sweeping. Count its rhythm, or put it out.",
                       "Count the tower light's rhythm.",
                       "The Watchtower Spotlight covers the coast path", True),
    },
    "yard_walker_2": {
        "escape": Line("The whole island runs off one Power Station down in Maintenance. Three breakers. Just saying.",
                       "One power station. Three breakers.",
                       "Flip 3 breakers in Maintenance for a 25s blackout", True),
    },
    "yard_walker_3": {
        "escape": Line("When the bell rings for lockdown, be in a cell. Anywhere else and they don't ask, they grab.",
                       "Bell rings, be in a cell.",
                       "During lockdown only the cells are safe"),
    },
}


class Point(NamedTuple):
    x: float
    z: float


@lru_cache(maxsize=1)
def load_map():
    with MAP_PATH.open(encoding="utf-8") as source:
        data = json.load(source)
    validate_map(data)
    return data


class PrisonPlayer(Player):
    """Player whose feedback expires a few seconds after it was last written."""

    @property
    def feedback(self):
        return self._feedback

    @feedback.setter
    def feedback(self, text):
        self._feedback = text
        self.feedback_ticks = FEEDBACK_TICKS if text else 0


def validate_map(data):
    rows = data["layout"]
    if not rows or not rows[0] or any(len(row) != len(rows[0]) for row in rows):
        raise ValueError("Invalid prison map dimensions")
    tiles = {(x, z): mark for z, row in enumerate(rows) for x, mark in enumerate(row)}
    for group in ("seats", "queue"):
        points = data.get("flow", {}).get(group, {})
        if set(points) != set(ROLES) or len(set(map(tuple, points.values()))) != len(ROLES):
            raise ValueError(f"Invalid {group} layout")
        for point in points.values():
            if tiles.get(tuple(map(math.floor, point))) not in ({"f"} if group == "seats" else {"c", "y"}):
                raise ValueError(f"Invalid {group} destination")
    fixtures = data["flow"].get("fixtures", [])
    occupied = {(x, z) for x, z, _ in fixtures}
    if len(occupied) != len(fixtures) or any(tiles.get(cell) != "X" for cell in occupied):
        raise ValueError("Furniture needs a unique solid footprint")
    for x, z, _, direction, category in data["flow"].get("signs", []):
        if tiles.get((int(x), int(z)), "#") in SOLID_TILES or direction not in range(4) or category not in range(3):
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
    lower = data.get("tunnel", {}).get("lower_entry")
    if lower:
        mine = reachable(floor_cell(lower), blocked)
        if mine & connected or floor_cell(data["tunnel"]["lower_exit"]) not in mine:
            raise ValueError("Invalid underground route or surface bypass")
        connected.update(mine)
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
    # Guards cannot open doors, so every leg must be walkable with all but the passages closed.
    closed_doors = {mark for mark, door in doors.items() if door["access"] != "passage"}

    def guard_free(x, z):
        return all(tiles.get((column, row), "#") not in SOLID_TILES
                   and tiles.get((column, row)) not in closed_doors
                   for row in range(math.floor(z - RADIUS), math.floor(z + RADIUS) + 1)
                   for column in range(math.floor(x - RADIUS), math.floor(x + RADIUS) + 1))

    for guard in data.get("guards", ()):
        waypoints = guard["waypoints"]
        for a, b in zip(waypoints, waypoints[1:] + waypoints[:1]):
            steps = max(1, math.ceil(math.dist(a, b) / 0.2))
            if len(waypoints) < 2 or not all(
                guard_free(a[0] + (b[0] - a[0]) * i / steps, a[1] + (b[1] - a[1]) * i / steps)
                for i in range(steps + 1)
            ):
                raise ValueError(f"Blocked patrol leg for guard {guard['id']}")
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
        door = doors.get(lp.get("door_mark"))
        # A starting cell lock has its own id; its door keeps the short tutorial id.
        if door is None or (door["id"] != door_id and door["access"] != "tutorial"):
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
        for key in ("home", "yard", "canteen", "afternoon"):
            pos = npc.get("afternoon", npc["yard"]) if key == "afternoon" else npc[key]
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
        self.nav_key = None
        self.nav_path = []
        self.nav_exact = True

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
        self.afternoon = tuple(spec.get("afternoon", self.yard))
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
        self.speech = ""
        self.speech_ticks = 0
        self.ambient_cd = 0
        self.ambient_near = False

    def say(self, text):
        self.speech = text
        self.speech_ticks = SPEECH_TICKS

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
        self.seats = {r: tuple(self._map_data["flow"]["seats"][r]) for r in ROLES}
        self.queue = {r: tuple(self._map_data["flow"]["queue"][r]) for r in ROLES}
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
        self.lower = {k: tuple(tunnel_spec[k]) for k in ("lower_entry", "lower_exit", "chute")}
        self.blocks = [(x,z) for z,row in enumerate(self.layout) for x,tile in enumerate(row)
                       if tile in foundations.BLOCKS]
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
                "name": str(lp.get("name") or self.doors[lp["door_mark"]]["name"]),
                "required_item": str(lp["required_item"]),
                "pins": int(lp.get("pins", 3)),
            }
        self.cell_locks = {lp["door_mark"]: lp for lp in self.lockpicks.values()
                           if self.doors[lp["door_mark"]]["access"] == "tutorial"}
        self.reunion_point = tuple(float(v) for v in self._map_data["points"]["reunion"]["at"])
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
        self.catalog = load_catalog()
        self.vitals_sys = VitalsSystem(ROLES)
        self.inv_sys = InventorySystem(ROLES, SMUG)
        self.crafting_sys = CraftingSystem()
        self.economy_sys = EconomySystem(ROLES)
        self.underground_sys = UndergroundSystem()
        self.combat_sys = CombatSystem()
        self.reset_match()

    def reset_match(self):
        data = self._map_data
        self.reading = {}
        self.players = {role: PrisonPlayer(*self.spawns[role]) for role in ROLES}
        self.open_doors = {door["id"] for door in self.doors.values() if door["access"] == "passage"}
        self.mode = "play"
        self.victory = {}
        self.tattoo_open = False

        # Level 1: wire repair, 3-symbol panel and the two-player courtyard bolt.
        self.clue_sequence = random.sample(SYMBOLS, 3)
        self.clue = self.clue_sequence[0]
        self.delivered_symbols = set()
        self.panel = "idle"
        self.panel_repaired = False
        self.panel_progress = 0
        self.panel_entered = []
        self.reunion_hold_ticks = 0
        self.reunited = False

        # NPC dialogue shown to each player and story clues already announced.
        self.active_dialogue = {role: {} for role in ROLES}
        self.revealed_clues = set()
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

        # Modular data-driven subsystems (server/sim) aliased for full backward compatibility.
        self.crouching = {role: False for role in ROLES}
        self.focus_ticks = {role: 0 for role in ROLES}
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
        self.frisk_grace = {role: 0 for role in ROLES}
        self.step_noise_cd = {role: 0 for role in ROLES}
        self.strength_ticks = {role: 0 for role in ROLES}
        self.tray_cover_ticks = {role: 0 for role in ROLES}
        self.favors = {role: 0 for role in ROLES}
        self.assist = dict.fromkeys(ROLES, False)
        self.wet_until = dict.fromkeys(ROLES, 0)
        self.footprints = deque(maxlen=32)
        self.swing_until = dict.fromkeys(ROLES, 0)
        self.pool_cd = {role: 0 for role in ROLES}
        self.speaking = {role: False for role in ROLES}
        self.voice_noise_cd = {role: 0 for role in ROLES}
        self.events = deque(maxlen=5)

        # Living Prison: 18 NPCs & Canteen Brawl event state.
        self.npcs = [NPC(spec, i) for i, spec in enumerate(data.get("npcs", ()))]
        self.npc_by_id = {npc.id: npc for npc in self.npcs}
        self.economy_sys.reset([npc.id for npc in self.npcs])
        self.brawl_active_ticks = 0
        self.brawl_cd_ticks = 0
        self.brawl_noise_cd = 0
        self.brawl_cycle_triggered = -1
        self.brawl_seed_offset = (MEAL_START + random.randint(8, 24)) * HZ

        # Systemic Security: CCTV, Coastal Spotlight, Blackout, Prison Heat (1-5) & Radio.
        self.cameras = [CameraUnit(spec, i) for i, spec in enumerate(data.get("cameras", ()))]
        self.heat = 0.0
        self.blackout_ticks = 0
        self.power_cd_ticks = 0
        self.camera_alarms = 0
        self.radio_dispatches = 0

        # Tier 1 world entities.
        self.guards_disabled = False
        self.doors_override = False
        self.day_start = 0
        self.schedule = ""
        self.sleeping = set()
        self.escort_paths = {}
        self.attended = set()
        self.follow = set()
        self.absent = set()
        self.follow_hold = dict.fromkeys(ROLES, 0)
        self.arrival_ticks = 0
        self.shift = dict.fromkeys(ROLES, "")
        self.permits = dict.fromkeys(ROLES, 0)
        self.rest_training = dict.fromkeys(ROLES, 0)
        self.slow_until = 0
        self.emergency_until = 0
        self.life = prison_life.PrisonLife(ROLES, HZ)
        self.alert_until = {}
        self.impound = {r: [] for r in ROLES}
        self.clues = {r: set() for r in ROLES}
        self.linen = dict.fromkeys(ROLES, 0)
        self.hatch = []
        self.signal_until = dict.fromkeys(ROLES, 0)
        self.pipe_message = dict.fromkeys(ROLES, "")
        self.soil = dict.fromkeys(ROLES, 0)
        self.dig_target = {}
        self.training_assist = set()
        self.occupied_doors = set()
        self.last_open = set(self.open_doors)
        self.logbook = []
        self.items["service_key"]["state"] = "cabinet"
        self.escorts = {}
        self.guards = [Guard(spec) for spec in data.get("guards", ())]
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

    def delivery(self):
        phase, left = self.routine_state()
        return (phase == "free_time" and 60 < left <= 135) or (phase == "afternoon" and 50 < left <= 170)

    def effective_doors(self):
        if self.doors_override:
            return {door["id"] for door in self.doors.values()}
        return routine.access(self.open_doors, self.schedule, self.delivery(),
                              self.ticks < self.emergency_until) | self.occupied_doors | self.attended

    def _hold_thresholds(self):
        self.occupied_doors.clear()
        for entity in (*self.players.values(), *self.guards, *self.npcs):
            for x in {math.floor(entity.x - RADIUS), math.floor(entity.x + RADIUS)}:
                for z in {math.floor(entity.z - RADIUS), math.floor(entity.z + RADIUS)}:
                    tile = self.tile(x, z)
                    if tile in self.doors and self.doors[tile]["id"] in self.last_open:
                        self.occupied_doors.add(self.doors[tile]["id"])
        self.last_open = self.effective_doors()

    def closed(self, tile):
        return tile in self.doors and self.doors[tile]["id"] not in self.effective_doors()

    def can_stand(self, x, z):
        for row in range(math.floor(z - RADIUS), math.floor(z + RADIUS) + 1):
            for column in range(math.floor(x - RADIUS), math.floor(x + RADIUS) + 1):
                tile = self.tile(column, row)
                if tile in foundations.BLOCKS and (column,row) not in self.underground_sys.dug_tiles:
                    return False
                if tile == "=" and self.doors_override:
                    continue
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
        """Both players are out of the cells, within hand-signal range and in plain view."""
        a, b = (self.players[role].pos for role in ROLES)
        return (all(self.tile_at(pos) in self.sectors and self.tile_at(pos) != "." for pos in (a, b))
                and self.can_see(a, b, max_range=SIGNAL_RANGE))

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
        return routine.state(self.ticks - self.day_start, HZ)[:2] if self.reunited else ("free_time", 210)

    def prison_clock(self):
        return routine.state(self.ticks - self.day_start, HZ)[2] if self.reunited else "06:55"

    def sector_of(self, role):
        return self.sectors.get(self.tile_at(self.players[role].pos), "cell_block")

    def pipe_connected(self):
        return self.reunited and all(self.sector_of(r) in ("underground", "cell_block", "maintenance") for r in ROLES)

    def underground(self, role):
        return self.sector_of(role) == "underground"

    def add_personal_heat(self, role, delta):
        self.vitals_sys.add_personal_heat(role, delta)

    def active_dig_tool(self, role):
        return self.inv_sys.active_dig_tool(role)

    def damage_item(self, role, item_id, amount):
        item = self.items.get(item_id)
        broke = self.inv_sys.damage_item(role, item_id, amount)
        if broke and item:
            self.push_event(f"{role}'s {item['name']} broke! (replacement back at origin)", "warn")
            self.players[role].feedback = f"{item['name']} broke!"
        return broke

    def repair_tool(self, role):
        ok, msg = self.inv_sys.repair_tool(role)
        self.players[role].feedback = msg
        if ok:
            self.push_event(f"{role}: {msg}", "good")
        return ok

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
        if self.reunited and sector in ("security", "director") and self.permits[role] <= self.ticks and not self.has_item(role, "service_key"):
            return "restricted"
        if not self.reunited and sector == "cell_block":
            # Lockdown sweep: only the cells are safe until both players unbolt the gate.
            return "allowed" if in_cell else "restricted"
        if phase != "meal_time" and phase != "lockdown":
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
        radius = VOICE_NOISE_RADIUS * (MASK_NOISE_FACTOR if self.is_masked(pos) else 1.0)
        return any(self.guard_hears(guard, pos, radius) for guard in self.guards)

    def guard_hears(self, guard, pos, radius):
        """Whether a noise of this radius, already masked, reaches the guard."""
        dist = math.dist(pos, guard.pos)
        if guard.state == "frisking" or dist > min(radius, guard.hearing_range):
            return False
        effective = radius * self.acoustic_transmission(pos, guard.pos)
        return effective > 0.5 and dist <= effective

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
                    cause = "projetor" if cam.kind == "spotlight" else ("acesso irregular" if access != "allowed" else "contrabando")
                    self.life.warn(self,role,cam.name,cam.pos,cause)
                    spotted = role
                    break

            cam.spotted_role = spotted
            if spotted:
                rate = (1.10 if cam.kind == "spotlight" else 0.85) * susp_mult
                cam.alert = min(1.0, cam.alert + rate / HZ)
                self.add_personal_heat(spotted, 22.0 / HZ)
                if cam.alert >= 1.0 and cam.alarm_cd <= 0:
                    self.camera_alarms += 1
                    cam.alarm_cd = int(4.5 * HZ)
                    cam.alert = 0.65
                    self.add_heat(1.0)
                    self.add_personal_heat(spotted, 28.0)
                    spos = self.players[spotted].pos
                    self.emit_noise(spos, 10.0, "camera_alarm", maskable=False)
                    self.dispatch_nearest_guard(spos, spotted, f"ALARM! {cam.name} spotted {spotted}")
            else:
                cam.alert = max(0.0, cam.alert - 0.55 / HZ)

    def concealed_item_id(self, role):
        return self.inv_sys.concealed_item_id(role)

    def has_visible_contraband(self, role):
        return self.inv_sys.has_visible_contraband(role) and self.linen[role] <= self.ticks

    def has_frisk_contraband(self, role):
        return self.inv_sys.has_frisk_contraband(role)

    # --- Proximity Helpers ---

    def near_starting_door(self, role):
        player = self.players[role]
        mark = self.starting_doors[role]
        return (self.schedule != "lockdown" and self.closed(mark) and self.tile_at(player.pos) == "."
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
            if self.guard_hears(guard, pos, radius):
                guard.target = pos
                guard.target_role = ""
                guard.state = "investigating"
                guard.alert_ticks = max(guard.alert_ticks, int(4.5 * HZ))
                guard.suspicion = max(guard.suspicion, 0.7)
                guard.face(*pos)

    # --- Inventory Operations ---

    def can_carry(self, role, category):
        return self.inv_sys.can_carry(role, category)

    def give_item(self, role, item):
        self.inv_sys.give_item(role, item, self.players[role].pos)
        if item["category"] == "bulky":
            self.crouching[role] = False

    def take_carried_item(self, role, allow_bulky=True):
        return self.inv_sys.take_carried_item(role, allow_bulky=allow_bulky)

    def has_item(self, role, item_id):
        return self.inv_sys.has_item(role, item_id)

    def consume_item(self, role, item_id):
        return self.inv_sys.consume_item(role, item_id)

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
                npc.say("That was MY dessert, Rico!" if i == 0 else "Say that again, Bruno!")
        self.emit_noise(self.brawl_spec["position"], self.brawl_spec["radius"], "brawl", maskable=False)
        msg = f"Canteen brawl broke out! ({reason})" if reason else "Canteen brawl broke out! Guard rushing to intervene!"
        self.push_event(msg, "warn")
        for p in self.players.values():
            p.feedback = msg
        return True

    def _find_path(self, start_cell, goal_cell):
        if start_cell == goal_cell:
            return []
        key = (start_cell, goal_cell, frozenset(self.effective_doors()))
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
                if self.closed(tile):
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
        """Return (cell centres to walk through, whether the target itself is reachable).

        Guards use every door that is currently open. If the target cannot be
        reached, the route ends at the closest spot they can walk to.
        """
        steps = max(1, math.ceil(math.dist(start, target) / 0.15))
        if all(self.can_stand(start[0] + (target[0] - start[0]) * i / steps,
                              start[1] + (target[1] - start[1]) * i / steps)
               for i in range(1, steps + 1)):
            return [], True
        supervised = routine.access(self.open_doors, "meal_call", False, False) if escorted else set()
        start_cell = tuple(math.floor(v) for v in start)
        goal_cell = tuple(math.floor(v) for v in target)
        came_from = {start_cell: None}
        queue = deque([start_cell])
        best, best_dist = start_cell, math.inf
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
                tile = self.tile(*neighbor)
                passable = tile not in SOLID_TILES or (tile == "=" and self.doors_override)
                if neighbor not in came_from and passable and (
                        not self.closed(tile) or self.doors[tile]["id"] in supervised):
                    came_from[neighbor] = cell
                    queue.append(neighbor)
        path = []
        cell = best
        while cell is not None:
            path.append((cell[0] + 0.5, cell[1] + 0.5))
            cell = came_from[cell]
        path.reverse()
        return path[1:] or path, best == goal_cell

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
            cycle_num = (self.ticks - self.day_start) // ROUTINE_CYCLE_TICKS
            cycle_tick = (self.ticks - self.day_start) % ROUTINE_CYCLE_TICKS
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
                bars = (npc.home[0], npc.home[1] + 1.0)
                if any(self.tile_at(p.pos) != "." and math.dist(p.pos, bars) <= AMBIENT_RANGE
                       for p in self.players.values()):
                    target = bars  # Lean on the bars to talk.
                else:
                    target = (npc.home[0] + 0.65 * math.sin(self.ticks / HZ * 0.9 + npc.index * 1.2),
                              npc.home[1])
                dx, dz = target[0] - npc.x, target[1] - npc.z
                dist = math.hypot(dx, dz)
                if dist > 1e-4:
                    step = min(dist, 2.0 / HZ)
                    npc.x += dx / dist * step
                    npc.z += dz / dist * step
                    npc.dir_x, npc.dir_z = dx / dist, dz / dist
                    npc.state = "walking"
                else:
                    npc.dir_x, npc.dir_z = 0.0, 1.0
                    npc.state = "idle"
                continue

            if npc.archetype == "cook":
                nx = npc.canteen[0] + 1.1 * math.sin(self.ticks / HZ * 0.55)
                npc.dir_x = 1.0 if nx >= npc.x else -1.0
                npc.dir_z = -1.0
                npc.x, npc.z = nx, npc.canteen[1]
                npc.state = "cooking"
                continue

            night = phase in ("night_call", "lockdown")
            target = npc.home if night else npc.yard
            if phase == "meal_call":
                target = self.life.queue_target(self, npc)
            elif phase == "meal_time":
                target = npc.canteen
            elif phase == "afternoon":
                target = npc.afternoon
            goal_cell = (math.floor(target[0]), math.floor(target[1]))
            cur_cell = (math.floor(npc.x), math.floor(npc.z))
            if npc.goal_cell != goal_cell or (npc.path and self.closed(self.tile_at(npc.path[0]))):
                npc.goal_cell = goal_cell
                npc.path = self._find_path(cur_cell, goal_cell)

            if not npc.path and cur_cell != goal_cell:
                npc.state = "idle"
                npc.dir_x = npc.dir_z = 0.
                if self.ticks % HZ == npc.index % HZ:
                    npc.goal_cell = None
                continue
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
                    if night:
                        npc.state = "sleeping"
                    elif phase == "meal_call":
                        npc.state = "waiting"
                    elif phase == "meal_time":
                        npc.state = "eating"
                    elif phase == "afternoon" and npc.id in prison_life.DUTIES:
                        npc.state = prison_life.DUTIES[npc.id]
                    elif npc.archetype == "athlete":
                        npc.state = "working_out"
                        npc.dir_x, npc.dir_z = 0.0, 1.0
                    elif phase == "afternoon" and npc.id == "hustler_1":
                        npc.state = "selling"
                    elif npc.archetype == "hustler":
                        npc.state = "shooting_pool"
                        npc.dir_x, npc.dir_z = -1.0, 0.0
                    elif npc.archetype == "bookworm":
                        npc.state = "reading"
                    else:
                        npc.state = "idle"

    def open_lockpick(self, role, lp, noise_pos=None):
        self.open_minigame(role, "lockpick", lp["door_id"], {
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
        })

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
        return self.vitals_sys.lockpick_tolerance(role) + (.05 if self.assist[role] else 0)

    def _attempt_lockpick_pin(self, role, mg):
        idx = mg["pin"]
        target = mg["targets"][idx]
        # Wait for a fresh E press, so a key still held down cannot slip the next pin.
        mg["pushing"] = mg["armed"] = False
        if abs(mg["height"] - target) <= self._lockpick_tolerance(role):
            mg["pin"] += 1
            mg["height"] = 0.0
            mg["vel_dir"] = 1
            mg["sweet"] = False
            if mg["pin"] >= len(mg["targets"]):
                self.open_doors.add(self.doors[mg["door_mark"]]["id"])
                req = self.lockpicks.get(mg["door_id"], {}).get("required_item", "")
                if req and self.has_item(role, req):
                    self.damage_item(role, req, 18.0)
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
            req = self.lockpicks.get(mg["door_id"], {}).get("required_item", "")
            if req and self.has_item(role, req):
                self.damage_item(role, req, 6.0)
            self.add_personal_heat(role, 8.0)
            mg["feedback"] = "Slip! Too loud — hold E and release in the green zone"
            self.emit_noise(mg["noise_pos"] or self.players[role].pos, 4.8, "lockpick_slip", maskable=True)

    def _pump(self, role, mg, inputs):
        other = SMUG if role == NAV else NAV
        if (not self.near_boat_test(role) or not self.near_boat_hull(other)
                or (self.minigames[other] or {}).get("kind") != "boat_hull"
                or self.boat_slot != self.boat_target_slot):
            self.cancel_minigame(role, "Reposicionem a prancha e repitam o teste")
            return
        mg["braced"] = "use" in inputs.get(other, {}).get("held", ())
        pumping = "use" in inputs.get(role, {}).get("held", ())
        mg["pressure"] = max(0., mg["pressure"] + (.48 if pumping else -.28) / HZ)
        if mg["pressure"] >= 1:
            self.emit_noise(self.boat["test_station"], 6, "boat_test", maskable=True)
            mg.update(pressure=.1, sealed=0)
        stable = mg["braced"] and .42 <= mg["pressure"] <= .76
        mg["sealed"] = max(0, mg["sealed"] + (1 if stable else -1))
        if mg["sealed"] >= HZ * 2:
            self.boat_repaired = True
            self.boat_test_result = "ok"
            self.push_event("Boat repaired! Board together at the dock!", "good")
            for r in ROLES:
                self.cancel_minigame(r, "Boat repaired! Both players press E at the boat to board and escape!")

    def update_minigames(self, inputs):
        for role in ROLES:
            mg = self.minigames[role]
            if not mg:
                continue
            if self.is_being_frisked(role):
                self.cancel_minigame(role, "Interrupted by guard")
                continue
            held = inputs.get(role, {}).get("held", ())
            if mg["kind"] == "job":
                self._work_tick(role, mg, "use" in held, "use" in inputs.get(role, {}).get("press", ()))
            elif mg["kind"] == "lockpick":
                if not self.closed(mg["door_mark"]):
                    self.cancel_minigame(role)
                    continue
                if "use" not in held:
                    if mg["pushing"]:
                        self._attempt_lockpick_pin(role, mg)
                    mg["armed"] = True
                elif mg["armed"]:
                    mg["pushing"] = True
                    mg["height"] += mg["vel_dir"] * 0.78 / HZ
                    if mg["height"] >= 0.96:
                        mg["height"] = 0.96
                        mg["vel_dir"] = -1
                    elif mg["height"] <= 0.04:
                        mg["height"] = 0.04
                        mg["vel_dir"] = 1
                    target = mg["targets"][mg["pin"]]
                    mg["sweet"] = abs(mg["height"] - target) <= self._lockpick_tolerance(role)
            elif mg["kind"] == "boat_pressure":
                self._pump(role, mg, inputs)
            elif mg["kind"] == "boat_hull":
                if self.boat_repaired or not self.near_boat_hull(role):
                    self.cancel_minigame(role)
                    continue
                mg["selected"] = self.boat_slot
                mg["last_test"] = self.boat_test_result
            elif mg["kind"] == "gym":
                if mg["station_id"] == "boxing":
                    if mg.get("recovery", 0):
                        mg["recovery"] -= 1
                        if not mg["recovery"]:
                            self._boxing_move(role, mg)
                        continue
                    mg["pulse_ticks"] -= 1
                    if mg["pulse_ticks"] <= 0:
                        self._boxing_reply(role, mg, -1)
                    mg["cursor"] = mg["pulse_ticks"] / mg["duration"]
                else:
                    mg["cursor"] = max(0, min(1, mg["cursor"] + (.65 if "use" in held else -.52) / HZ))
                    mg["pulse_ticks"] = max(0, mg["pulse_ticks"] - 1)
            elif mg["kind"] == "library":
                mg["preview"] = max(0, mg["preview"] - 1)
                if mg["pulse_ticks"] > 0:
                    mg["pulse_ticks"] -= 1
            elif mg["kind"] == "power_sabotage":
                if self.blackout_ticks > 0 or not self.near_power_station(role):
                    self.cancel_minigame(role)
                    continue
                if mg["spark_ticks"] > 0:
                    mg["spark_ticks"] -= 1
            elif mg["kind"] == "pool":
                result = billiards.tick(mg, held, 1 / HZ)
                if result:
                    score = mg["score"] + int(result == "sink")
                    shots = mg["shots"] + 1
                    won = result == "won" if mg.get("duel") else score == 2
                    if mg.get("duel") or won or shots == 4:
                        self.minigames[role] = None
                        message = "Fim da série"
                        if won:
                            self.money[role] += 2 * mg["bet"]
                            message = "Vitória" + (" · +$5" if mg["bet"] else "")
                            if self.pool_cd[role] <= 0:
                                self.favors[role] += 1
                                self.life.bond(self,role,"pool")
                                self.pool_cd[role] = POOL_FAVOR_CD_TICKS
                                self.stats[role]["speed"] = min(MAX_STAT, self.stats[role]["speed"] + 4)
                                message += " · +1 favor · +4 velocidade"
                        self.players[role].feedback = message
                    else:
                        mg.update(billiards.rack(score, shots))
                        mg["feedback"] = {"sink": "Encaçapada!", "scratch": "Branca na bolsa", "miss": "Falhou"}[result]

    def _boxing_reply(self, role, mg, response):
        if mg.get("recovery"):
            return
        mg.update(reply=response, recovery=HZ//2, cursor=0.)
        if response == mg["move"]:
            self._trigger_gym_lift(role, mg)
            mg["feedback"] = ["Bloqueado", "Esquiva", "Contra-ataque"][response]
        else:
            mg["hits"] = mg.get("hits", 0) + 1
            mg["feedback"] = "Golpe recebido"
            if mg["hits"] >= 3:
                self.cancel_minigame(role, "KO · Recupera a guarda e tenta de novo")

    def _boxing_move(self, role, mg):
        move = random.choice([i for i in range(3) if i != mg.get("move")])
        duration = int(HZ * (3 if self.assist[role] else 1.8))
        mg.update(move=move, duration=duration, pulse_ticks=duration, cursor=1.,
                  feedback=["Direto ao queixo", "Gancho lateral", "Guarda aberta"][move])

    def _trigger_gym_lift(self, role, mg):
        if mg["station_id"] == "boxing" or mg["zone_min"] <= mg["cursor"] <= mg["zone_max"]:
            mg["reps"] += 1
            mg["last_result"] = "lift"
            mg["pulse_ticks"] = int(0.45 * HZ)
            mg["zone_min"] = min(0.41, mg["zone_min"] + 0.025)
            mg["zone_max"] = max(0.59, mg["zone_max"] - 0.025)
            if mg["reps"] >= mg["target_reps"]:
                self.minigames[role] = None
                self.strength_ticks[role] = STRENGTH_DURATION_TICKS
                gain = max(1, 8 >> min(3, self.rest_training[role]))
                self.life.bond(self,role,mg["station_id"])
                self.rest_training[role] += 1
                self.stats[role]["strength"] = min(MAX_STAT, self.stats[role]["strength"] + gain)
                self.energy[role] = max(0.0, self.energy[role] - 12.0)
                self.players[role].feedback = f"Treino concluído! +{gain} STR ({self.stats[role]['strength']}) & +STRENGTH (90s)!"
                self.push_event(f"{role} trained at Gym (STR {self.stats[role]['strength']})", "good")
            else:
                if mg["station_id"] == "gym":
                    mg["zone_min"], mg["zone_max"] = (.1,.3) if mg["reps"] == 1 else (.7,.9)
                    mg["feedback"] = "Desce devagar" if mg["reps"] == 1 else "Última subida"
        else:
            mg["last_result"] = "miss"
            mg["pulse_ticks"] = int(0.35 * HZ)
            mg["feedback"] = "Clang! Hit E or 1 inside the green sweet spot"
            self.emit_noise(self.players[role].pos, 4.2, "gym_clang", maskable=True)

    def _work_requirement(self, role, job_id):
        job = self.catalog["jobs"][job_id]
        if self.bulky[role]:
            return "Drop cargo before working"
        if self.energy[role] < job["energy_cost"]:
            return "Rest or eat first - need %d energy" % job["energy_cost"]
        if tool := job.get("tool"):
            key = self.inv_sys.find_carried_by_kind(role, tool)
            if not key:
                return ("Borrow a pickaxe at the rack southwest of the cart" if job_id == "mining"
                        else "Need a garden trowel - yard or commissary")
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
        if self.sectors.get(self.tile_at(player.pos)) in ("quarry", "changing") and role not in self.follow:
            return
        for key in list(self.inventory[role]):
            item = self.items[key]
            if not item.get("loan"):
                continue
            if not item["delivered"] or role in self.follow:
                self.inv_sys.consume_item(role, key)
                del self.items[key]
                player.feedback = "Loan collected - complete a load before smuggling a pickaxe" if not item["delivered"] else "Pickaxe collected at roll call"
                continue
            item.update(loan=False, contraband=True, name="Stolen pickaxe")
            self.life.report(self,key,self.activities["tool_rack"]["position"],"Picareta em falta")
            self.add_personal_heat(role, 30)
            self.emit_noise(player.pos, 6.0, "tool_theft")
            self.push_event(f"{role}: stolen pickaxe (+30 heat)", "warn")
            player.feedback = "Stolen pickaxe! Dig in the Navigator's cell"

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
            if outcome in ("complete", "miss"):
                key = self.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
                self.damage_item(role, key, 3)
                if outcome == "complete":
                    self.money[role] += 5
                    self.cancel_minigame(role, "Extração extra · +$5")
                else:
                    self.emit_noise(self.players[role].pos, 7, "work_miss")
                    self.cancel_minigame(role, "Falhaste o extra · salário preservado")
            return
        if outcome == "miss":
            self.energy[role] = max(0, self.energy[role] - 2)
            if job_id in ("harvest", "gardening"):
                self.add_personal_heat(role, 5)
                self.wet_until[role] = self.ticks + 8 * HZ
                mg["feedback"] = "Água derramada · pegadas visíveis · +5 suspeita"
            self.emit_noise(self.players[role].pos, 5.0, "work_miss")
            if mg["misses"] >= 3:
                self.cancel_minigame(role, "Shift failed - three mistakes")
        elif outcome == "complete":
            ok, message = self.economy_sys.complete_job_task(role, job_id, self.vitals_sys)
            self.cancel_minigame(role, message)
            if ok:
                if tool := self.catalog["jobs"][job_id].get("tool"):
                    key = self.inv_sys.find_carried_by_kind(role, tool)
                    if self.items[key].get("loan"):
                        self.items[key]["delivered"] = True
                    self.damage_item(role, key, 5)
                if self.shift[role] == job_id:
                    self.money[role] += 3
                    message += " (+$3)"
                self.life.bond(self,role,job_id)
                self.economy_sys.adjust_opinion(role, "hustler_1", 3)
                self.push_event(f"{role}: {message}", "good")
                if job_id == "mining":
                    self.open_minigame(role, "choice", "ore", dict(title="CARGA ENTREGUE",
                        options=["Guardar salário", "Arriscar +$5 · ruído e desgaste"], feedback=message, extra=work.start("mining")))
                if job_id == "workshop":
                    self.open_minigame(role, "choice", "material", dict(title="BANCADA",
                        options=["Reparar com fita", "Escora · fita ou $8"], feedback=message))
                if job_id == "kitchen":
                    self.open_doors.add("linen_gate")

    def minigame_view(self, role):
        mg = self.minigames[role]
        if not mg:
            return {}
        if mg["kind"] == "choice":
            view = {k: mg[k] for k in ("kind", "title", "options", "feedback", "station_id")}
            if mg["station_id"] == "clue":
                view["solved"] = mg.get("solved", [])
            if mg["station_id"] == "material":
                view["repair"] = self.inv_sys.repair_preview(role)
                view["tape"] = self.has_item(role,"duct_tape")
                view["cash"] = self.money[role]
            return view | {"hint": "1–4   Escolher     G   Sair"}
        if mg["kind"] == "shop":
            stock = self.economy_sys.shop_view(role, "hustler_1")["stock"]
            return {"kind": "shop", "title": "LOJA    /    $" + str(self.money[role]),
                    "stock": [dict(row, name=spec["name"], after=self.money[role]-row["price"],
                                   wear=spec.get("max_durability", 0), risk=spec.get("contraband", False),
                                   full=not self.can_carry(role, spec["category"]))
                              for row in stock for spec in (item_spec(row["item_id"]),)],
                    "feedback": mg["feedback"], "hint": "Clique ou 1–4   Comprar      G   Sair"}
        if mg["kind"] == "job":
            job_id = mg["station_id"]
            job = self.catalog["jobs"][job_id]
            progress = self.economy_sys.job_progress[role]
            return {
                "kind": "job", "assist": self.assist[role], "title": job["name"].upper(), "step": mg["step"],
                "station": job_id, "bed": mg["bed"], "valve": mg["valve"], "heat": mg["heat"], "tool": job.get("tool", ""),
                **{k: mg[k] for k in ("mode", "cursor", "center", "width", "speed", "progress",
                                       "cooldown", "result", "misses")},
                "done": progress["done"] if progress["job_id"] == job_id else 0,
                "quota": job["quota"], "pay": job["pay_per_task"], "bonus": job["bonus"],
                "cost": job["energy_cost"], "feedback": mg["feedback"],
                "hint": ("1/2 válvula · E caudal" if job_id == "harvest" else
                         {"strike": "E ou clique para golpear", "press": "Manter E ou rato e largar na faixa",
                          "balance": "E ou rato para regular o caudal"}[mg["mode"]]) + "   F3 Ajuda   G Sair",
            }
        if mg["kind"] == "lockpick":
            return {
                "tolerance": self._lockpick_tolerance(role),
                "kind": "lockpick",
                "title": f"LOCKPICK · {mg['door_name'].upper()}",
                "tool": self.lockpicks.get(mg["door_id"], {}).get("required_item", ""),
                "pins": len(mg["targets"]),
                "pin": mg["pin"],
                "targets": mg["targets"],
                "height": round(mg["height"], 3),
                "pushing": mg["pushing"],
                "sweet": mg["sweet"],
                "feedback": mg["feedback"],
                "hint": "Hold E to lift pin · Release E (or press 1) in GREEN zone · Move / G to cancel",
            }
        pump = next((m for m in self.minigames.values() if m and m["kind"] == "boat_pressure"), None)
        if pump and mg["kind"] in ("boat_pressure","boat_hull"):
            return {**pump, "title": "DOCA   /   TESTE DE PRESSÃO",
                    "seal": pump["sealed"] / (2*HZ),
                    "hint": ("E bombear · larga para aliviar · mantém na faixa 2s · G sair"
                             if mg is pump else "Mantém E para segurar a prancha · G sair"),
                    "feedback": "Prancha firme" if pump["braced"] else "Prancha solta"}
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
                "kind": "boxing" if mg["station_id"] == "boxing" else "gym",
                "move": mg.get("move", 0),
                "reply": mg.get("reply", -1), "hits": mg.get("hits", 0),
                "recovery": mg.get("recovery", 0) / (HZ//2),
                "title": "BOXE" if mg["station_id"] == "boxing" else "GINÁSIO · SUPINO",
                "reps": mg["reps"],
                "target_reps": mg["target_reps"],
                "cursor": round(mg["cursor"], 3),
                "zone_min": mg["zone_min"],
                "zone_max": mg["zone_max"],
                "last_result": mg["last_result"],
                "pulse": mg["pulse_ticks"] > 0,
                "feedback": mg["feedback"],
                "hint": "1 Bloquear · 2 Esquivar · 3 Golpear · G Sair" if mg["station_id"] == "boxing" else "E subir · larga para descer · 1 confirmar na faixa · G sair",
            }
        if mg["kind"] == "pool":
            return {**mg, "hint": "Puxa e larga o rato ou A/D mira · W/S força · E tacada · G sair"}
        if mg["kind"] == "cafeteria":
            return {
                "kind": "cafeteria",
                "title": "CANTEEN COUNTER · 2.5D MEAL TRAY",
                "portions": list(mg["portions"]),
                "options": list(CAFETERIA_OPTIONS),
                "feedback": mg["feedback"],
                "hint": "Choose 2 portions: 1 Salad · 2 Hearty Stew · 3 Mash (grants MEAL ALIBI 45s) · Move / G to cancel",
            }
        if mg["kind"] == "library":
            return {
                "kind": "library",
                "title": "LIBRARY · INTELLECT STUDY",
                "step": mg["step"],
                "total": mg["total"],
                "target": mg["sequence"][(3 * HZ - mg["preview"]) // HZ]
                          if mg["preview"] and mg["preview"] % HZ > HZ // 5 else 0,
                "preview": bool(mg["preview"]),
                "solved": mg["sequence"][:mg["step"]],
                "topics": list(STUDY_TOPICS),
                "pulse": mg["pulse_ticks"] > 0,
                "feedback": mg["feedback"],
                "hint": "Memorize the three flashes" if mg["preview"] else "Repeat the order with 1 / 2 / 3     G   Leave",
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
        if (self.minigames[role] or {}).get("kind") == "pool":
            return
        dx = ("right" in keys) - ("left" in keys)
        dz = ("down" in keys) - ("up" in keys)
        want_crouch = "crouch" in keys and not self.bulky[role]
        self.crouching[role] = want_crouch
        if dx or dz:
            self.sleeping.discard(role)
            if self.minigames[role] is not None:
                self.cancel_minigame(role, "Stepped away from station")
            if role in self.boat_boarded and self.boat:
                self.boat_boarded.discard(role)
                player.x, player.z = self.boat["hull_station"]
                self._sync_carried_positions(role)
                player.feedback = "Disembarked from boat"
            self.focus_ticks[role] = 0
            bulky_factor = STRENGTH_BULKY_FACTOR if self.strength_ticks[role] > 0 else BULKY_FACTOR
            str_carry_bonus = max(0, self.stats[role]["strength"] - BASE_STAT) * 0.002
            spd_bonus = 1.0 + max(0, self.stats[role]["speed"] - BASE_STAT) * 0.0022
            factor = (min(0.98, bulky_factor + str_carry_bonus) if self.bulky[role]
                      else (CROUCH_FACTOR if want_crouch else 1.0)) * spd_bonus
            distance = (SPEED * factor) / HZ / math.hypot(dx, dz)
            if self.can_stand(player.x + dx * distance, player.z):
                player.x += dx * distance
            if self.can_stand(player.x, player.z + dz * distance):
                player.z += dz * distance
            for item_id in self.inventory[role]:
                self.items[item_id]["position"] = player.pos
            if self.bulky[role]:
                self.items[self.bulky[role]]["position"] = player.pos
                self.energy[role] = max(0.0, self.energy[role] - ENERGY_BULKY_RATE / HZ)
                if self.step_noise_cd[role] <= 0:
                    self.emit_noise(player.pos, 3.6, "bulky_step")
                    self.step_noise_cd[role] = int(0.95 * HZ)
            else:
                if self.energy[role] < 40:
                    self.energy[role] = min(40, self.energy[role] + 1 / HZ)
        else:
            in_cell = self.tile_at(player.pos) == "."
            regen = ENERGY_REGEN_CELL if in_cell else 1.0
            if self.minigames[role] is not None:
                regen = 0
            if in_cell or self.energy[role] < 40:
                self.energy[role] = min(MAX_ENERGY if in_cell else 40, self.energy[role] + regen / HZ)
            if in_cell:
                self.hp[role] = min(MAX_HP, self.hp[role] + HP_REGEN_CELL / HZ)
            if role == NAV and "focus" in keys:
                self.focus_ticks[role] = min(self.focus_ticks[role] + 1, FOCUS_READY_TICKS + 10)
            else:
                self.focus_ticks[role] = 0

    def act(self, role, action, sight):
        if self.schedule in CALLS and action == "repair":
            key = self.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
            if key and self.items[key].get("loan"):
                self._rack(role)
                return
        if action == "assist":
            self.assist[role] = not self.assist[role]
            self.players[role].feedback = "F3 · Ajuda ativa" if self.assist[role] else "F3 · Ajuda desligada"
            return
        player = self.players[role]
        if self.is_being_frisked(role):
            return
        mg = self.minigames[role]
        if mg is not None:
            if action == "drop":
                self.cancel_minigame(role, "Cancelled")
                return
            if mg["kind"] == "choice":
                if action in SLOT_ACTIONS:
                    services.choose(self, role, mg, SLOT_ACTIONS[action], HZ)
                return
            if mg["kind"] == "shop":
                slot = SLOT_ACTIONS.get(action, -1)
                station = self.near_activity(role)
                if not station or station["id"] != "shop":
                    self.cancel_minigame(role)
                    return
                stock = self.economy_sys.shop_view(role, "hustler_1")["stock"]
                if 0 <= slot < len(stock):
                    _, mg["feedback"] = self.economy_sys.buy(
                        role, "hustler_1", stock[slot]["item_id"], self.vitals_sys, self.inv_sys, player.pos)
                return
            if mg["kind"] == "job":
                if mg["station_id"] == "harvest" and action in ("Triangle", "Circle"):
                    mg["valve"] = int(action == "Circle")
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
            if mg["kind"] == "gym":
                if mg["station_id"] == "boxing" and action in SYMBOLS:
                    self._boxing_reply(role, mg, SYMBOLS.index(action))
                elif mg["station_id"] == "gym" and action == "Triangle":
                    self._trigger_gym_lift(role, mg)
                return
            if mg["kind"] == "pool":
                if action in ("Circle","Square") and not mg["shots"] and mg["stage"] == "aim" and not mg.get("duel"):
                    billiards.duel(mg, "Milo" if action=="Circle" else "Slick Eddie")
                    return
                if action == "Triangle" and not mg["shots"] and not mg["bet"] and mg["stage"] == "aim":
                    if self.money[role] >= 5:
                        self.money[role] -= 5
                        mg.update(bet=5, feedback="Aposta $5 · vitória paga $10 · desistir perde a aposta")
                    else:
                        mg["feedback"] = "Saldo insuficiente"
                billiards.strike(mg, action)
                return
            if mg["kind"] == "cafeteria" and action in SYMBOLS:
                idx = SYMBOLS.index(action)
                if idx < len(CAFETERIA_OPTIONS) and len(mg["portions"]) < 2:
                    choice = CAFETERIA_OPTIONS[idx]
                    mg["portions"].append(choice)
                    if len(mg["portions"]) >= 2:
                        self.minigames[role] = None
                        self.tray_cover_ticks[role] = TRAY_ALIBI_TICKS
                        self.energy[role] = min(MAX_ENERGY, self.energy[role] + 35.0)
                        self.hp[role] = min(MAX_HP, self.hp[role] + 20.0)
                        combo = " + ".join(mg["portions"])
                        player.feedback = f"Tray ready ({combo}) · +35 Energy, +20 HP & MEAL ALIBI (45s)!"
                    else:
                        mg["feedback"] = f"Added {choice} · pick 1 more portion (1/2/3)"
                return
            if mg["kind"] == "library" and action in SYMBOLS:
                if mg["preview"]:
                    return
                choice = SYMBOLS.index(action) + 1
                expected = mg["sequence"][mg["step"]]
                if choice == expected:
                    mg["step"] += 1
                    mg["pulse_ticks"] = int(0.35 * HZ)
                    if mg["step"] >= mg["total"]:
                        self.minigames[role] = None
                        self.stats[role]["intellect"] = min(MAX_STAT, self.stats[role]["intellect"] + 8)
                        self.energy[role] = max(0.0, self.energy[role] - 10.0)
                        player.feedback = f"Study complete! +8 INT ({self.stats[role]['intellect']}) · wider lockpick zone!"
                        self.life.bond(self,role,"library")
                        self.push_event(f"{role} · estudo concluído", "good")
                        self.open_minigame(role, "choice", "clue", dict(title="PLANTAS DA ILHA", solved=mg["sequence"],
                            options=["Fundações", "Percurso do cais"], feedback="Escolhe uma pista"))
                    else:
                        mg["feedback"] = f"Recalled {mg['step']} of 3"
                else:
                    mg["step"] = 0
                    mg["preview"] = 3 * HZ
                    mg["feedback"] = "Lost focus - watch again"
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

        if action == "drop" and self.active_dialogue[role]:
            self.active_dialogue[role] = {}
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
            other = SMUG if role == NAV else NAV
            if self.pipe_connected():
                self.pipe_message[other] = ("AGORA", "ESPERA", "GUARDA", "AGORA")[SIGNALS.index(action)]
                self.signal_until[other] = self.ticks + 4 * HZ
                player.feedback = "Sinal enviado pela tubagem"
            elif sight:
                self.players[other].received = action
                if role == NAV and action in SYMBOLS:
                    self.delivered_symbols.add(action)
                player.feedback = "Sent " + action
            else:
                player.feedback = "Signal blocked"
        elif action in SYMBOLS and role == SMUG and self.panel in ("active", "error"):
            self.enter_panel_symbol(action)
        elif action == "cycle_slot":
            self.selected_slot[role] = (self.selected_slot[role] + 1) % MAX_POCKET_ITEMS
        elif action == "repair":
            self.repair_tool(role)
        elif action in SLOT_ACTIONS:
            self.selected_slot[role] = SLOT_ACTIONS[action]

    def enter_panel_symbol(self, symbol):
        player = self.players[SMUG]
        total = len(self.clue_sequence)
        if symbol != self.clue_sequence[self.panel_progress] or symbol not in self.delivered_symbols:
            self.panel = "error"
            self.panel_progress = 0
            self.panel_entered = []
            player.feedback = "Panel rejected the code · sequence reset! Check the order with your partner"
            self.emit_noise(self.panel_position, 5.5, "panel_error", maskable=True)
            return
        self.panel_progress += 1
        self.panel_entered.append(symbol)
        if self.panel_progress < total:
            self.panel = "active"
            player.feedback = f"Symbol {self.panel_progress}/{total} accepted"
            return
        self.panel = "accepted"
        self.open_doors.update("AB")
        player.feedback = "Code accepted · meet your partner in the lower corridor"
        self.push_event("Gallery gates open! Meet in the lower corridor", "good")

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

    def near_bed(self, role):
        return (self.schedule == "lockdown" and not self.crouching[role]
                and math.dist(self.players[role].pos, self.spawns[role]) < 0.9)

    def act_use(self, role):
        player = self.players[role]
        other = SMUG if role == NAV else NAV
        station = self.near_activity(role)
        if station and station["id"] in services.SERVICES:
            services.use(self, role, station["id"], HZ)
            return
        if self.near_bed(role):
            self.sleeping.add(role)
            if self.sleeping == set(ROLES):
                self.day_start -= ROUTINE_CYCLE_TICKS - (self.ticks - self.day_start) % ROUTINE_CYCLE_TICKS
                for inmate in ROLES:
                    self.energy[inmate] = MAX_ENERGY
                self._schedule_change("roll_call")
                self.push_event("Morning roll call - cells open", "good")
            return
        if role in self.boat_boarded and self.boat:
            self.boat_boarded.discard(role)
            player.x, player.z = self.boat["hull_station"]
            self._sync_carried_positions(role)
            player.feedback = "Disembarked from boat"
            return
        if self.near_starting_door(role):
            mark = self.starting_doors[role]
            lp = self.cell_locks.get(mark)
            if lp:
                # The lock rattles on the gallery side of the door, where a guard can hear it.
                x, z = min(self.door_cells[mark], key=lambda cell: math.dist(player.pos, cell))
                self.open_lockpick(role, lp, noise_pos=(x, z + 0.8))
            else:
                self.open_doors.add(self.doors[mark]["id"])
            return
        if self.underground(role) and foundations.use(self, role):
            return
        if self.tunnel and self.tunnel_open:
            if self.near_tunnel_entry(role):
                if self.tunnel_covered:
                    player.feedback = "Press T to pull the rug back first"
                    return
                foundations.move_to(self, role, self.lower["lower_entry"])
                player.feedback = "Fundações · procura a bifurcação a leste"
                return
            if self.near_tunnel_exit(role):
                foundations.move_to(self, role, self.lower["lower_exit"])
                self.tunnel_traversed.discard(role)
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
                other_mg = self.minigames[other]
                if not other_mg or other_mg["kind"] != "boat_hull" or not self.near_boat_hull(other):
                    player.feedback = "O parceiro tem de estar a ajustar o casco"
                    return
                self.emit_noise(player.pos, 8, "motor_test", maskable=True)
                if self.boat_slot == 0:
                    self.boat_test_result = "no_plank"
                    player.feedback = "No plank fitted yet · partner must align plank (1-3) at the boat"
                elif self.boat_slot == self.boat_target_slot:
                    self.open_minigame(role, "boat_pressure", "boat", {
                        "pressure": 0., "sealed": 0, "braced": False})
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
            if not self.panel_repaired:
                if self.has_item(role, "copper_wire"):
                    self.consume_item(role, "copper_wire")
                    self.panel_repaired = True
                    self.push_event("Smuggler rewired the Gallery Panel with copper wire!", "good")
                    player.feedback = "Panel powered! Get the 3 symbols from your partner at the central bars"
                    self.players[other].feedback = "Gallery Panel powered! Signal your 3 tattoo symbols at the bars"
                else:
                    player.feedback = ("Panel wiring is severed — needs Copper Wire from West Gallery "
                                       "via the central bars")
                return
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
                    self.open_lockpick(role, lp)
                else:
                    player.feedback = "Locked · bring the Service Key from Security"
                return
            mark = self.near_access(player.pos)
            if mark == "M" and self.schedule == "meal_time":
                player.feedback = "Mess hall sealed until afternoon"
                return
            if mark and self.doors[mark]["access"] == "manual" and self.closed(mark):
                if mark == "5":
                    player.feedback = "Expedição fechada · saída pelo vestiário"
                    return
                if mark in "8r" and self.permits[role] <= self.ticks and not self.has_item(role, "service_key") and not self.blackout_ticks and self.sector_of(role) not in ("security","director"):
                    player.feedback = "Pede autorização na receção"
                    return
                if mark in "24" and (self.schedule == "meal_time" or not (self.shift[role] in ("kitchen", "workshop") or self.has_item(role, "service_key") or self.delivery())):
                    player.feedback = "Acesso de serviço · cozinha ou oficina"
                    return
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
                if self.reunited and item["id"] in ("metal_spoon","boat_timber") and item["position"] == item["origin"]:
                    self.life.report(self,item["id"],item["origin"],"Falta " + item["name"])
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
        if stash and (stash["items"] or self.inventory[role] or not self.talkable_npc(role)):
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
        if brawler and self.brawl_active_ticks <= 0 and self.favors[role] >= 1:
            if self.brawl_cd_ticks > 0:
                player.feedback = f"{brawler.name} is laying low ({math.ceil(self.brawl_cd_ticks / HZ)}s)"
                return
            self.favors[role] -= 1
            self.start_brawl(f"{role} hired {brawler.name}")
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
            if aid == "shop":
                self.open_minigame(role, "shop", aid, {"feedback": "Ganha moedas na pedreira ou na estufa"})
                return
            if aid == "tool_rack":
                self._rack(role)
                return
            if aid in self.catalog["jobs"]:
                if self.schedule in ("recreation", "lockdown", "night_call", "meal_call") or (self.schedule == "meal_time" and aid != "kitchen"):
                    player.feedback = "Turnos encerrados até amanhã"
                    return
                if reason := self._work_requirement(role, aid):
                    player.feedback = reason
                    return
                task = work.start(aid)
                if self.assist[role]:
                    task["width"] *= 1.45
                    task["speed"] *= .8
                self.open_minigame(role, "job", aid, task)
                return
            required_energy = {"gym": 12, "boxing": 12, "library": 10}.get(aid, 0)
            if self.energy[role] < required_energy:
                player.feedback = f"Rest first - need {required_energy} energy"
                return
            if aid in ("gym", "boxing"):
                if self.bulky[role]:
                    player.feedback = "Drop bulky cargo before using the gym bench"
                    return
                self.open_minigame(role, "gym", aid, {
                    "reps": 0, "target_reps": 3, "cursor": 0.1, "vel_dir": 1,
                    "zone_min": 0.65, "zone_max": 0.85, "last_result": "", "pulse_ticks": 0,
                    "feedback": "Sobe até à marca",
                })
                if aid == "boxing":
                    self._boxing_move(role, self.minigames[role])
                return
            if aid == "pool":
                self.open_minigame(role, "pool", "pool", dict(billiards.rack(), bet=0))
                return
            if aid == "cafeteria":
                self.open_minigame(role, "cafeteria", "cafeteria", {
                    "portions": [],
                    "feedback": "Chef Sal: Pick 2 portions (1 Salad · 2 Stew · 3 Mash)",
                })
                return
            if aid == "library":
                seq = [random.randint(1, 3) for _ in range(3)]
                self.open_minigame(role, "library", "library", {
                    "sequence": seq,
                    "step": 0,
                    "total": len(seq),
                    "pulse_ticks": 0,
                    "preview": 3 * HZ,
                    "feedback": "Recall all three chapters for +8 INT",
                })
                return

        # 9. Talk to a nearby inmate. Every other interaction takes priority.
        npc = self.talkable_npc(role)
        if npc:
            self.talk_to(role, npc)

    # --- NPC Dialogue ---

    def talk_anchor(self, role, npc):
        """The spot a player has to be close to in order to talk to this NPC."""
        if not npc.cell_bound:
            return npc.pos
        pos = self.players[role].pos
        if self.tile_at(pos) == ".":
            # Neighbours of the starting cells whisper through the shared wall.
            side = 3.0 if pos[0] > npc.home[0] else -3.0
            return (npc.home[0] + side, pos[1])
        return (npc.home[0], npc.home[1] + 1.0)

    def can_talk(self, role, npc, max_range=None):
        if npc.state == "fighting":
            return False
        if max_range is None:
            max_range = COOK_TALK_RANGE if npc.archetype == "cook" else TALK_RANGE
        pos = self.players[role].pos
        if math.dist(pos, self.talk_anchor(role, npc)) > max_range:
            return False
        if not npc.cell_bound:
            return self.can_see(pos, npc.pos)
        # Through the cell bars, or through the wall between two neighbouring cells.
        return self.tile_at(pos) == "." or self.can_see(pos, (npc.home[0], npc.home[1] + 2.0))

    def talkable_npc(self, role):
        pos = self.players[role].pos
        return min((npc for npc in self.npcs if self.can_talk(role, npc)),
                   key=lambda npc: math.dist(pos, npc.pos), default=None)

    def story_stages(self, role):
        """Dialogue stages that apply to this player, most recent first."""
        if self.reunited:
            stages = []
            if self.boat_timber_delivered:
                stages.append("boat")
            if self.tunnel_stage >= 1 or self.tunnel_open:
                stages.append("tunnel")
            return [*stages, "escape"]
        if self.closed(self.starting_doors[role]):
            return ["cells", "wire", "escape"]
        if not self.panel_repaired:
            return ["wire", "escape"]
        return ["gate" if self.panel == "accepted" else "code", "escape"]

    def npc_line(self, role, npc):
        """Return the NPC's (stage, line) for this player's progress."""
        script = DIALOGUE[npc.id]
        stage = next(stage for stage in self.story_stages(role) if stage in script)
        return stage, script[stage]

    def talk_to(self, role, npc):
        stage, line = self.npc_line(role, npc)
        trust, interest = self.life.greet(self,role,npc) if self.reunited else (0,"")
        self.active_dialogue[role] = {
            "npc_id": npc.id,
            "speaker": npc.name,
            **({"trust": trust, "interest": interest} if self.reunited else {}),
            "archetype": npc.archetype,
            "text": line.text,
            "hint": line.hint,
            "ticks": DIALOGUE_TICKS,
        }
        npc.say(line.bubble)
        if line.clue and (npc.id, stage) not in self.revealed_clues:
            self.revealed_clues.add((npc.id, stage))
            self.push_event(f"{npc.name}: {line.hint}", "info")

    def update_dialogue(self):
        for role, dialogue in self.active_dialogue.items():
            if not dialogue:
                continue
            dialogue["ticks"] -= 1
            npc = self.npc_by_id[dialogue["npc_id"]]
            if (dialogue["ticks"] <= 0 or npc.state == "fighting"
                    or math.dist(self.players[role].pos, self.talk_anchor(role, npc)) > DIALOGUE_LEAVE_RANGE):
                self.active_dialogue[role] = {}
        for npc in self.npcs:
            if npc.speech_ticks > 0:
                npc.speech_ticks -= 1
            if npc.ambient_cd > 0:
                npc.ambient_cd -= 1
            if self.reunited or not npc.cell_bound:
                continue
            # Cell Block inmates call out on their own when someone walks up.
            near = next((role for role in ROLES if self.can_talk(role, npc, AMBIENT_RANGE)), "")
            if near and not npc.ambient_near and npc.ambient_cd <= 0 and npc.speech_ticks <= 0:
                npc.say(self.npc_line(near, npc)[1].bubble)
                npc.ambient_cd = AMBIENT_CD_TICKS
            npc.ambient_near = bool(near)

    # --- Level 1 Reunion & Objectives ---

    def near_reunion(self, role):
        pos = self.players[role].pos
        return (not self.reunited and self.tile_at(pos) == "m"
                and math.dist(pos, self.reunion_point) <= REUNION_RADIUS)

    def reunion_ready(self):
        return all(self.near_reunion(role) for role in ROLES)

    def update_reunion(self, inputs):
        if self.reunited:
            return
        if self.reunion_ready() and all(
            "use" in inputs.get(role, {}).get("held", ()) and not self.is_being_frisked(role)
            for role in ROLES
        ):
            self.reunion_hold_ticks += 1
        else:
            self.reunion_hold_ticks = max(0, self.reunion_hold_ticks - REUNION_DECAY)
        if self.reunion_hold_ticks >= REUNION_HOLD_TICKS:
            self.reunited = True
            self.day_start = self.ticks
            self.open_doors.add("Y")
            text = "Courtyard Gate unbolted! Cell block sweep ended — explore the prison to plan your escape."
            self.push_event(text, "good")
            for player in self.players.values():
                player.feedback = text

    def objective(self, role):
        if self.mode == "won":
            return "Escaped together!"
        if self.underground(role):
            return "Norte · terra e escora / Sul · picareta e sensor. Saída a leste."
        if self.schedule in CALLS:
            key = self.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
            if key and self.items[key].get("loan"):
                return "H devolver · escolta recolhe · desviar após entrega +30 suspeita"
            if self.follow_hold[role] and role not in self.follow:
                return f"Acompanhar · {int(200*self.follow_hold[role]/HZ)}%"
            dest = "refeitório" if self.schedule == "meal_call" else "cela"
            return ("Em escolta · movimento cancela" if role in self.follow else f"Segue para {dest} · mantém E para acompanhar")
        if role in self.absent:
            return "Regressa com o guarda · mantém E" if role in self.escorts else "Ausência registada · busca no setor"
        if self.reunited and self.schedule == "roll_call":
            return "Contagem · consulta o quadro no centro da praça"
        if self.schedule == "recreation":
            return "Troca de turno · devolve ferramentas e evita os projetores"
        if self.schedule == "meal_time":
            return "Almoço · come ao balcão ou ajuda na cozinha"
        if self.schedule == "lockdown":
            return "Recolher · dorme na cela ou escava em silêncio"
        if self.doors_override:
            return "Debug - all doors open / East yard to shop and quarry"
        if not self.reunited:
            return self.level_one_objective(role)
        if role in self.boat_boarded:
            return f"On board the boat · wait for your partner ({len(self.boat_boarded)}/2)"
        if role in self.tunnel_ready:
            return f"Wait for your partner at the coastal tunnel exit ({len(self.tunnel_ready)}/2)"
        if self.boat_repaired:
            return "Boat repaired! Both board at the dock to escape"
        if self.tunnel_open:
            return "Entrada aberta · ambos descem na cela do Navigator"
        if self.boat_timber_delivered:
            return "Fit the timber plank at the boat and test it at the Dock Lever"
        if self.has_item(role, "boat_timber"):
            return "Carry the Boat Timber to the south dock"
        if self.tunnel_stage > 0:
            return f"Finish the tunnel in the Navigator's cell ({self.tunnel_stage}/{self.tunnel['stages']})"
        for key in self.inventory[role]:
            item = self.items[key]
            if item.get("loan"):
                return ("Devolve a picareta ou desvia-a (+30 suspeita)" if item["delivered"]
                        else "Leva a picareta ao carrinho a nordeste")
        if self.active_dig_tool(role):
            return "Escava no canto da cela do Navigator"
        return "Pedreira e loja a leste · cais a sul · pistas na biblioteca"

    def level_one_objective(self, role):
        navigator = role == NAV
        if self.closed(self.starting_doors[role]):
            return ("Act 1 · Open your cell door when the West Officer walks away" if navigator
                    else "Act 1 · Pick your cell lock: 2 pins, release E in the green zone")
        if not self.panel_repaired:
            wire = self.items["copper_wire"]
            passed = wire["state"] == "pass_through"
            if navigator:
                if passed or wire["holder"] == SMUG:
                    return "Act 2 · Stay hidden while the Smuggler rewires the Gallery Panel"
                if wire["holder"] == NAV:
                    return "Act 2 · Pass the Copper Wire through the central bars"
                if wire["state"] == "stashed":
                    return "Act 2 · Take the Copper Wire from the mattress to the central bars"
                return "Act 2 · Find the Copper Wire in the West Gallery"
            if wire["holder"] == SMUG:
                return "Act 2 · Rewire the Gallery Panel with the Copper Wire"
            if passed:
                return "Act 2 · Take the Copper Wire from the central bars"
            return "Act 2 · The Gallery Panel needs Copper Wire. Meet your partner at the central bars"
        if self.panel != "accepted":
            sent, total = len(self.delivered_symbols), len(self.clue_sequence)
            if navigator:
                if sent < total:
                    return f"Act 2 · Signal your 3 tattoo symbols in order at the bars ({sent}/{total})"
                return "Act 2 · Stay hidden while the Smuggler enters the code"
            if sent < total:
                return f"Act 2 · Read your partner's signals at the central bars ({sent}/{total})"
            return f"Act 2 · Enter the 3 symbols in order at the panel ({self.panel_progress}/{total})"
        if self.reunion_ready():
            return "Act 3 · Both hold E to unbolt the Courtyard Gate"
        if self.near_reunion(role):
            return "Act 3 · Wait for your partner at the Courtyard Gate"
        return "Act 3 · Meet at the Courtyard Gate in the lower corridor"

    def exchange_view(self, role, other, sight):
        direct = sight and math.dist(self.players[role].pos, self.players[other].pos) <= REACH
        tray = self.nearest_pass_through(role)
        if not direct and (not tray or (not tray["item"] and self.nearest_stash(role))):
            return {}
        def offer(sender, receiver, item_id=None):
            if item_id is None:
                pocket, slot = self.inventory[sender], self.selected_slot[sender]
                item_id = self.bulky[sender] or (pocket[slot] if 0 <= slot < len(pocket) else (pocket[-1] if pocket else ""))
            if not item_id:
                return {}
            item = self.items[item_id]
            return dict(id=item.get("item_id",item_id), name=item["name"], loan=bool(item.get("loan")),
                        full=not self.can_carry(receiver,item["category"]))
        return dict(direct=direct, outgoing=offer(role,other) if direct or not self.bulky[role] else {},
                    incoming=offer(other,role) if direct else offer(other,role,tray["item"] or ""))

    def act_drop(self, role, sight):
        player = self.players[role]
        other = SMUG if role == NAV else NAV
        slot = self.selected_slot[role]
        pocket = self.inventory[role]
        selected = pocket[slot] if 0 <= slot < len(pocket) else (pocket[-1] if pocket else "")
        if not self.bulky[role] and selected:
            if self.items[selected].get("loan"):
                player.feedback = "Return the loan at the pickaxe rack"
                return
        # 1. Direct hand-off if partner is right next to us and visible.
        if sight and math.dist(player.pos, self.players[other].pos) <= REACH:
            peek_bulky = bool(self.bulky[role])
            candidate_id = self.bulky[role] if peek_bulky else selected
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
        if pt and pt["item"] and self.inventory[role] and not self.bulky[role]:
            player.feedback = "Tabuleiro ocupado · E para recolher"
            return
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

    def guard_sees(self, guard, pos, role=""):
        blackout = self.blackout_ticks > 0
        v_range = guard.vision_range * (0.84 if blackout else 1.0)
        if role and self.crouching[role] and not self.bulky[role]:
            v_range *= CROUCH_VISION_FACTOR
        fov_cos = BLACKOUT_FOV_COS if blackout else guard.fov_cos
        dist = math.dist(guard.pos, pos)
        if dist > v_range:
            return False
        if dist > 0.4:
            dx, dz = (pos[0] - guard.x) / dist, (pos[1] - guard.z) / dist
            if dx * guard.dir_x + dz * guard.dir_z < fov_cos:
                return False
        return self.can_see(guard.pos, pos, max_range=v_range)

    def navigate_guard(self, guard, tx, tz, speed_mult=1.0):
        """Walk to a target around obstacles. True once there, or as close as possible."""
        key = (math.floor(tx), math.floor(tz), frozenset(self.effective_doors()))
        if guard.nav_key != key:
            guard.nav_key = key
            guard.nav_path, guard.nav_exact = self._guard_route(guard.pos, (tx, tz))
        if guard.nav_path:
            if self.move_guard_toward(guard, *guard.nav_path[0], speed_mult):
                if math.dist(guard.pos, guard.nav_path[0]) <= 0.08:
                    guard.nav_path.pop(0)
                else:
                    guard.nav_key = None  # Pushed off the route: plan again next tick.
            return False
        return not guard.nav_exact or self.move_guard_toward(guard, tx, tz, speed_mult)

    def move_guard_toward(self, guard, tx, tz, speed_mult=1.0):
        dx, dz = tx - guard.x, tz - guard.z
        dist = math.hypot(dx, dz)
        if dist <= 0.08:
            return True
        guard.face(tx, tz)
        step = min(dist, (guard.speed * speed_mult * self.heat_speed_mult()) / HZ)
        nx, nz = guard.x + dx / dist * step, guard.z + dz / dist * step
        old = guard.pos
        if self.can_stand(nx, guard.z):
            guard.x = nx
        if self.can_stand(guard.x, nz):
            guard.z = nz
        return math.dist(old, guard.pos) <= 1e-6  # Blocked.

    def capture(self, reason, offender=None):
        if offender in ROLES and self.reunited:
            role = offender
            sector = self.sector_of(role)
            self.captures += 1
            duration = self.life.caught(self,role,reason)
            self.alert_until[sector] = self.ticks + duration * HZ
            if sector in ("perimeter", "dock", "coast", "underground") or "tunnel" in reason:
                self.emergency_until = self.ticks + 90 * HZ
            for key in list(self.inventory[role]) + ([self.bulky[role]] if self.bulky[role] else []):
                item = self.items[key]
                if not item.get("contraband") and not item.get("loan"):
                    continue
                self.inv_sys.consume_item(role, key)
                if item.get("loan"):
                    del self.items[key]
                else:
                    item.update(state="impound", holder="")
                    self.impound[role].append(key)
            player = self.players[role]
            destination = self.seats[role] if self.schedule == "meal_time" else self.spawns[role]
            player.x, player.z = destination
            self._sync_carried_positions(role)
            self.absent.discard(role)
            self.boat_boarded.discard(role)
            self.tunnel_traversed.discard(role)
            self.cancel_minigame(role)
            self.reading.pop(role, None)
            self.frisk_grace[role] = FRISK_GRACE_TICKS
            self.personal_heat[role] = 0
            self.energy[role] = max(40, self.energy[role])
            player.feedback = "Revista · recupera os objetos na receção"
            self.push_event(f"{reason} · alerta {duration} s", "warn")
            for guard in self.guards:
                if guard.target_role == role or guard.frisk_role == role:
                    guard.state = "patrol"
                    guard.target_role = guard.frisk_role = ""
                    guard.target = None
                    guard.radio_ticks = guard.suspicion = 0
            return
        self.captures += 1
        self.add_heat(0.75)
        self.push_event(f"Captured ({reason}) · recovered", "danger")
        if self.schedule == "meal_time":
            checkpoints = self.seats
        elif self.reunited and self.schedule != "lockdown":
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
            self.selected_slot[role] = 0
            self.bulky[role] = ""
            self.hp[role] = max(60.0, self.hp[role] - 15.0)
            self.energy[role] = MAX_ENERGY
            self.personal_heat[role] = 0.0
            self.frisk_grace[role] = FRISK_GRACE_TICKS
        self.reading.clear()
        for pt in self.pass_throughs.values():
            pt["item"] = ""
        for key, item in list(self.items.items()):
            if item.get("loan"):
                del self.items[key]
                continue
            if item["state"] not in ("stashed", "used"):
                item["state"] = "world"
                item["holder"] = ""
                item["position"] = item["origin"]
                if item["max_durability"] > 0:
                    item["durability"] = item["max_durability"]
        self.tunnel_stage_progress = 0.0
        self.tunnel_digger = ""
        self.tunnel_mode = ""
        self.tunnel_noise_cd = 0
        self.tunnel_traversed.clear()
        self.tunnel_ready = []
        self.boat_boarded.clear()
        self.reunion_hold_ticks = 0
        for role in ROLES:
            self.minigames[role] = None
            self.active_dialogue[role] = {}
        for guard in self.guards:
            guard.reset()
        for cam in self.cameras:
            cam.alert = 0.0
            cam.spotted_role = ""
        self.noises.clear()

    def update_guards(self, phase):
        self.life.investigate(self)
        susp_mult = self.heat_suspicion_mult()
        for guard in self.guards:
            if guard in self.escorts.values():
                continue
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
                        self.capture(f"{role} · contrabando", role)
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
                if not self.guard_sees(guard, pos, role):
                    continue
                if role in self.absent and not self.has_visible_contraband(role) and not self.bulky[role]:
                    if role not in self.escorts:
                        self.escorts[role] = guard
                        guard.state = "escort"
                        guard.target_role = ""
                        guard.target = None
                        self.cancel_minigame(role, "Ordem de regresso · acompanha o guarda")
                        self.follow.add(role)
                        break
                    continue
                access = self.sector_access(role, phase)
                visible_illegal = self.has_visible_contraband(role)
                tile = self.tile_at(pos)
                in_canteen = self.sectors.get(tile, "") == "mess_hall"
                meal_alibi = in_canteen and self.tray_cover_ticks[role] > 0 and not self.bulky[role]
                if access == "restricted":
                    sweep = not self.reunited and self.sectors.get(tile) == "cell_block"
                    rate = SWEEP_SUSPICION_RATE if sweep else 2.0
                    immediate_capture = True
                elif self.bulky[role] and self.linen[role] <= self.ticks:
                    rate = 1.6
                    immediate_capture = True
                elif visible_illegal and not meal_alibi:
                    rate = 1.15
                elif access == "tolerated" and not meal_alibi:
                    rate = 0.38
                else:
                    rate = 0.0
                if rate > highest_rate:
                    cause = {2.0:"zona restrita",1.6:"carga exposta",1.15:"contrabando",.38:"fora do horário"}.get(rate,"ronda")
                    self.life.warn(self,role,guard.name,guard.pos,cause)
                    highest_rate = rate
                    spotted_role = role

            if guard in self.escorts.values():
                continue
            if spotted_role:
                guard.suspicion = min(1.0, guard.suspicion + highest_rate * susp_mult / HZ)
                self.add_personal_heat(spotted_role, (18.0 + highest_rate * 22.0) / HZ)
                pos = self.players[spotted_role].pos
                guard.face(*pos)
                guard.target = pos
                guard.target_role = spotted_role
                guard.alert_ticks = int(3.5 * HZ)
                if immediate_capture and guard.suspicion >= 0.95:
                    reason = "restricted zone" if self.sector_access(spotted_role, phase) == "restricted" else "bulky contraband"
                    self.capture(f"{spotted_role} · {reason}", spotted_role)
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
                reached = self.navigate_guard(guard, guard.target[0], guard.target[1], speed_mult=1.2)
                if (not guard.target_role and self.tunnel and (self.tunnel_stage >= 1 or self.tunnel_open)
                        and not self.tunnel_covered and math.dist(guard.pos, self.tunnel["entry"]) <= 1.25):
                    self.tunnel_covered = True
                    self.tunnel_stage_progress = 0
                    self.tunnel_ready.clear()
                    self.add_heat(1)
                    self.push_event(f"{guard.name} · Túnel descoberto e coberto", "warn")
                    for role, player in self.players.items():
                        if math.dist(player.pos, guard.pos) <= 1.8 and self.guard_sees(guard, player.pos):
                            self.capture("exposed tunnel discovered", role)
                            break
                    return
                if guard.target_role:
                    tpos = self.players[guard.target_role].pos
                    if math.dist(guard.pos, tpos) <= 1.25:
                        access = self.sector_access(guard.target_role, phase)
                        if access == "restricted" or self.bulky[guard.target_role]:
                            self.capture(f"{guard.target_role} · {guard.name}", guard.target_role)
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
                if self.slow_until > self.ticks:
                    continue
                if guard.pause_ticks > 0:
                    if self.reunited and guard.pause_ticks % 16 == 0:
                        dx,dz = guard.dir_x, guard.dir_z
                        angle = .36 if guard.pause_ticks > guard.pause_duration/2 else -.36
                        guard.face(guard.x + dx*math.cos(angle)-dz*math.sin(angle),
                                   guard.z + dx*math.sin(angle)+dz*math.cos(angle))
                    guard.pause_ticks -= 1
                else:
                    tx, tz = guard.waypoints[guard.wp_index]
                    if self.navigate_guard(guard, tx, tz):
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
            for role in ROLES:
                if self.underground(role) and "use" in inputs.get(role, {}).get("held", ()):
                    if foundations.target(self, role) and self.active_dig_tool(role):
                        self.swing_until[role] = self.ticks + HZ // 4
                    foundations.dig(self, role, HZ)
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

        candidates = []
        order = [self.tunnel_digger] + [r for r in ROLES if r != self.tunnel_digger] if self.tunnel_digger else list(ROLES)
        for role in order:
            held = inputs.get(role, {}).get("held", ())
            tool_id = self.active_dig_tool(role)
            if ("use" in held and not self.is_being_frisked(role)
                    and self.minigames[role] is None
                    and not self.bulky[role] and self.near_tunnel_entry(role)
                    and tool_id):
                if self.energy[role] < MIN_DIG_ENERGY:
                    self.players[role].feedback = "Exhausted! Rest in cell or eat in Canteen to recover Energy"
                    continue
                candidates.append((role, "quiet" if "crouch" in held else "fast", tool_id))
        if not candidates:
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            return

        digger, mode, tool_id = candidates[0]
        self.tunnel_digger = digger
        self.tunnel_mode = mode
        duration = DIG_QUIET_SECONDS if mode == "quiet" else DIG_FAST_SECONDS
        tool_spec = item_spec(self.items[tool_id].get("item_id", tool_id))
        strength_mult = (STRENGTH_DIG_MULT if self.strength_ticks[digger] > 0 else 1.0) * self.vitals_sys.dig_strength_multiplier(digger)
        tool_mult = float(tool_spec.get("dig_mult", 1.0))
        delta_prog = ((strength_mult * tool_mult) / duration) / HZ
        self.tunnel_stage_progress += delta_prog
        energy_rate = ENERGY_DIG_QUIET_RATE if mode == "quiet" else ENERGY_DIG_FAST_RATE
        self.energy[digger] = max(0.0, self.energy[digger] - energy_rate / HZ)
        dur_cost = float(tool_spec.get("dig_wear_per_stage", 24.0)) * delta_prog
        if self.damage_item(digger, tool_id, dur_cost):
            self.tunnel_digger = ""
            self.tunnel_mode = ""
            return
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
                # Preserve the remaining tool durability for the lower floor.
                self.push_event("Entrada aberta · desçam às fundações", "good")
                for p in self.players.values():
                    p.feedback = "Entrada aberta · E para descer às fundações"
            else:
                self.push_event(f"Tunnel stage {self.tunnel_stage}/{self.tunnel['stages']} complete", "good")
                for p in self.players.values():
                    p.feedback = f"Tunnel stage {self.tunnel_stage}/{self.tunnel['stages']} complete (saved)"

    # --- Main Simulation Tick ---

    def _schedule_change(self, phase):
        if self.schedule == phase:
            return
        self.schedule = phase
        self.life.phase(self,phase)
        self.arrival_ticks = 0
        self.absent.clear()
        self.follow.clear()
        self.follow_hold = dict.fromkeys(ROLES, 0)
        if phase == "roll_call":
            self.rest_training = dict.fromkeys(ROLES, 0)
            self.shift = dict.fromkeys(ROLES, "")
        if phase in ("recreation", "lockdown"):
            self.open_doors.difference_update(("staff_gate", "director_entry", "kitchen_gate", "linen_gate"))
        self.sleeping.clear()
        if phase in CALLS:
            for guard in self.guards:
                if guard.state == "frisking":
                    guard.state = "patrol"
                    guard.frisk_role = ""
        self.attended.clear()
        self.escort_paths.clear()
        self.escorts.clear()
        for guard in self.guards:
            if guard.state == "escort":
                guard.state = "patrol"
        if phase in CALLS:
            self.push_event("Meal call - follow the escort" if phase == "meal_call"
                            else "Lights out soon - return to your cell", "warn")
        if phase in ("meal_time", "lockdown"):
            for role in ROLES:
                if not self._arrived(role):
                    self.absent.add(role)
                    self.push_event(f"{role} em falta · busca no setor", "warn")
                    if not self.underground(role):
                        self.dispatch_nearest_guard(self.players[role].pos, role, "Busca local")

    def _arrived(self, role):
        if self.schedule in ("meal_call", "meal_time"):
            return self.tile_at(self.players[role].pos) == "f"
        return self.tile_at(self.players[role].pos) == "." and abs(self.players[role].x - self.spawns[role][0]) < 3

    def _escort_move(self, role, held):
        player = self.players[role]
        if self.underground(role) or role in self.tunnel_ready or role in self.boat_boarded:
            return held
        dest = self.seats[role] if self.schedule in ("meal_call", "meal_time") else self.spawns[role]
        if set(held) & {"up", "down", "left", "right"}:
            self.follow.discard(role)
            self.escort_paths.pop(role, None)
            self.follow_hold[role] = 0
        elif "use" in held and not self.minigames[role]:
            self.follow_hold[role] += 1
            if self.follow_hold[role] >= HZ // 2:
                self.follow.add(role)
        else:
            self.follow_hold[role] = 0
        if self.guards and role not in self.escorts:
            available = [g for g in self.guards if g not in self.escorts.values()]
            if available:
                guard = min(available, key=lambda g: math.dist(g.pos, player.pos))
                guard.frisk_role = guard.target_role = ""
                guard.suspicion = guard.radio_ticks = 0
                guard.target = None
                self.escorts[role] = guard
        guard = self.escorts.get(role)
        if guard:
            guard.state = "escort"
            if math.dist(player.pos, dest) < 2:
                post = (dest[0], 7.5 if self.schedule in ("night_call", "lockdown") else 30.5)
                if self.navigate_guard(guard, *post, 1.6):
                    guard.face(*player.pos)
            elif role in self.follow and math.dist(guard.pos, player.pos) < 3.5:
                self.navigate_guard(guard, *dest, 2.45)
            elif math.dist(guard.pos, player.pos) > 1.3:
                self.navigate_guard(guard, *player.pos, 2.4)
            else:
                guard.face(*player.pos)
        if role not in self.follow or self.minigames[role]:
            return held
        if role not in self.escort_paths:
            queue = self.queue[role] if self.schedule == "meal_call" and player.z < 29 else dest
            path, exact = self._guard_route(player.pos, queue, escorted=True)
            if exact and queue != dest:
                tail, exact = self._guard_route(queue, dest, escorted=True)
                path.extend([queue, *tail])
            self.escort_paths[role] = [*path, dest] if exact else path
        path = self.escort_paths[role]
        while path and math.dist(player.pos, path[0]) < 0.09:
            path.pop(0)
        if not path:
            return held
        for point in path[:2]:
            tile = self.tile_at(point)
            if tile in self.doors and math.dist(point, player.pos) < 1.7:
                self.attended.add(self.doors[tile]["id"])
        dx, dz = path[0][0] - player.x, path[0][1] - player.z
        keys = []
        if abs(dx) > 0.055:
            keys.append("right" if dx > 0 else "left")
        if abs(dz) > 0.055:
            keys.append("down" if dz > 0 else "up")
        return keys

    def tick(self, inputs):
        menu = inputs.get("menu", "")
        if "toggle_doors" in inputs.get(NAV, {}).get("press", ()):
            self.doors_override = not self.doors_override
            if not self.doors_override:
                for role, player in self.players.items():
                    in_other_cell = self.tile_at(player.pos) == "." and abs(player.x - self.spawns[role][0]) > 3
                    if not self.reunited or in_other_cell or not self.can_stand(*player.pos):
                        player.x, player.z = self.spawns[role]
                        self.cancel_minigame(role)
                        self.reading.pop(role, None)
                        self._sync_carried_positions(role)
            self.push_event("Debug: doors open" if self.doors_override else "Door rules restored", "warn")
        if "toggle_guards" in inputs.get(NAV, {}).get("press", ()):
            self.escorts.clear()
            self.guards_disabled = not self.guards_disabled
            self.guards = [] if self.guards_disabled else [Guard(spec) for spec in self._map_data["guards"]]
            if self.life.shift:
                for guard in self.guards:
                    self.life.assign(guard)
            self.push_event("Debug: guards off" if self.guards_disabled else "Patrols restored", "warn")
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

        for role in ROLES:
            player = self.players[role]
            if player.feedback_ticks > 0:
                player.feedback_ticks -= 1
                if player.feedback_ticks == 0:
                    player.feedback = ""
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
        for role in ROLES:
            if self.personal_heat[role] > 0.0 and not any(g.target_role == role and g.state in ("curious", "investigating", "frisking") for g in self.guards):
                self.add_personal_heat(role, -PERSONAL_HEAT_DECAY / HZ)
        if self.heat > 0.0 and not any(g.state in ("investigating", "frisking") for g in self.guards):
            self.heat = max(0.0, self.heat - 0.012 / HZ)

        self.noises = [n for n in self.noises if n["ttl"] > 1]
        for noise in self.noises:
            noise["ttl"] -= 1

        self.attended.clear()
        for role, player in self.players.items():
            held = inputs.get(role, {}).get("held", ())
            if self.schedule in CALLS or (role in self.absent and role in self.escorts):
                held = self._escort_move(role, held)
            previous = player.pos
            self.move(role, held)
            if self.ticks < self.wet_until[role] and self.ticks % 16 == 0 and previous != player.pos:
                self.footprints.append((player.x + (.08 if self.ticks % 32 else -.08), player.z, self.ticks))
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
                if action == "use" and self.schedule in CALLS and not self.underground(role) and not self.minigames[role] and self.near_activity(role) and self.near_activity(role)["id"] not in ("locker", "tool_rack"):
                    continue
                self.act(role, action, sight)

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

    # --- Contextual Prompt & Per-Role View ---

    def context_prompt(self, role, phase):
        if self.underground(role):
            return foundations.prompt(self, role)
        if self.near_bed(role):
            return "Waiting for partner - move to cancel" if role in self.sleeping else "E   Sleep together  /  Q+E   Mattress"
        if self.is_being_frisked(role):
            return "Hold still · guard frisking"
        if self.minigames[role] is not None:
            return ""
        station = self.near_activity(role)
        if station and station["id"] in services.SERVICES:
            return "E   " + station["name"]
        if role in self.boat_boarded:
            return f"On board boat ({len(self.boat_boarded)}/2) · E or move to disembark"
        if self.near_starting_door(role):
            if self.starting_doors[role] in self.cell_locks:
                return "E   Pick your cell lock (2 pins)"
            return "E   Open cell door"
        if self.near_reunion(role):
            if self.reunion_ready():
                percent = int(100 * self.reunion_hold_ticks / REUNION_HOLD_TICKS)
                return f"Hold E together   Unbolt Courtyard Gate ({percent}%)"
            return "Courtyard Gate · needs both players to unbolt"
        if self.tunnel:
            if self.tunnel_open:
                if self.near_tunnel_entry(role):
                    if self.tunnel_covered:
                        return "T   Pull rug back to use tunnel"
                    return "E   Descer às fundações  ·  T   Cobrir com o tapete"
                if self.near_tunnel_exit(role):
                    return f"E   Voltar às fundações  ·  Saída para a costa ({len(self.tunnel_ready)}/2)"
            elif self.near_tunnel_entry(role):
                if self.tunnel_covered:
                    return f"T   Pull rug back ({self.tunnel_stage}/{self.tunnel['stages']} hidden)"
                if self.tunnel_digger == role:
                    pct = int(self.tunnel_stage_progress * 100)
                    pace = "QUIET" if self.tunnel_mode == "quiet" else "FAST · LOUD"
                    return f"Digging tunnel ({self.tunnel_stage}/{self.tunnel['stages']} · {pct}% · {pace})"
                cover_hint = "  ·  T   Cover with rug" if self.tunnel_stage >= 1 else ""
                if self.active_dig_tool(role):
                    return f"Hold E   Dig fast  ·  Q+E   Dig quiet ({self.tunnel_stage}/{self.tunnel['stages']}){cover_hint}"
                return f"Tunnel spot ({self.tunnel_stage}/{self.tunnel['stages']}) · bring spoon, trowel or pickaxe{cover_hint}"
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
                return f"Pressão {self.boat_target_slot} · avisa o parceiro e testa com E"
        if self.reunited:
            lp = self.near_lockpick_door(role)
            if lp:
                if self.has_item(role, lp["required_item"]):
                    return f"E   Pick lock on {self.doors[lp['door_mark']]['name']} (Service Key)"
                return f"{self.doors[lp['door_mark']]['name']} · Locked (needs Service Key)"
        if role == SMUG and self.near_panel() and self.panel != "accepted":
            if not self.panel_repaired:
                if self.has_item(role, "copper_wire"):
                    return "E   Rewire panel with Copper Wire"
                return "Panel wiring severed · needs Copper Wire from West Gallery"
            step = f"{self.panel_progress}/{len(self.clue_sequence)}"
            if self.panel in ("active", "error"):
                return f"Enter symbol 1 / 2 / 3 ({step})"
            return f"E   Open panel ({step})"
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
            other = SMUG if role == NAV else NAV
            item = self.items[self.inventory[role][min(self.selected_slot[role], len(self.inventory[role])-1)]]
            status = "livre" if self.can_carry(other, item["category"]) else "cheio"
            return f"E   {item['name']} → {pt['name']} · {other} {status}"
        if self.near_power_station(role):
            if self.blackout_ticks > 0:
                return f"BLACKOUT ACTIVE ({math.ceil(self.blackout_ticks / HZ)}s)"
            if self.power_cd_ticks > 0:
                return f"Power breakers resetting ({math.ceil(self.power_cd_ticks / HZ)}s)"
            return "E   Sabotage Power Station (25s Blackout · 2.5D)"
        brawler = self.near_brawler(role)
        if brawler and self.brawl_active_ticks <= 0 and self.favors[role] >= 1:
            if self.brawl_cd_ticks > 0:
                return f"{brawler.name} laying low ({math.ceil(self.brawl_cd_ticks / HZ)}s)"
            return f"E   Hire {brawler.name} to start Canteen Brawl (1 Favor)"
        act_station = self.near_activity(role)
        if act_station:
            if act_station["id"] == "tool_rack":
                key = self.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
                if key:
                    return "E   Return pickaxe" if self.items[key].get("loan") else "Pickaxe equipped"
                return "E   Borrow pickaxe"
            job = self.catalog["jobs"].get(act_station["id"])
            if job:
                if reason := self._work_requirement(role, act_station["id"]):
                    return reason
                return f"E   {job['name']}  +${job['pay_per_task']} / task"
            return f"E   Use {act_station['name']}"
        if self.reunited:
            # Doors and notes show their own hint and take the E press first.
            pos = self.players[role].pos
            mark = self.near_access(pos)
            if self.near_inspection(pos) or (self.closed(mark) and self.doors[mark]["access"] == "manual"):
                return ""
        for key in self.inventory[role]:
            item = self.items[key]
            if item.get("loan"):
                return ("Leaving with the pickaxe counts as theft (+30 heat)" if item["delivered"]
                        else "Deliver a load of stone before leaving")
        npc = self.talkable_npc(role)
        return f"E   Talk to {npc.name}" if npc else ""

    def effort(self, role):
        mg = self.minigames[role] or {}
        if mg.get("station_id") in ("gym", "kitchen", "workshop") and "cursor" in mg:
            return round(mg["cursor"], 3)
        if mg.get("station_id") == "mining":
            return round(math.sin(min(1., mg["cooldown"]/.32)*math.pi), 3)
        if mg.get("kind") == "boat_pressure":
            return round(mg["pressure"], 3)
        return -1

    def activity_pose(self, role):
        if self.bulky[role]:
            return "carry"
        if role in self.sleeping:
            return "sleeping"
        if self.tunnel_digger == role or self.ticks < self.swing_until[role]:
            return "mining"
        activity = self.minigames[role] or {}
        if activity.get("kind") in ("job", "gym"):
            return activity["station_id"]
        if self.tray_cover_ticks[role] > TRAY_ALIBI_TICKS - 2 * HZ:
            return "eating"
        return activity.get("kind", "")

    def view(self, role):
        player = self.players[role]
        tile = self.tile_at(player.pos)
        phase, remaining = self.routine_state()
        access = self.sector_access(role, phase)
        hidden_id = self.concealed_item_id(role)
        inv_view, hotbar_view = self.inv_sys.build_view(role)
        vitals_view, stats_view = self.vitals_sys.view(role)
        hud = {
            "in_cell": tile == ".",
            "near_door": self.near_starting_door(role),
            "signal_menu": player.signal_menu, "pipe_connected": self.pipe_connected(),
            "received": player.received,
            "feedback": player.feedback,
            "crouching": self.crouching[role],
            "focusing": role == NAV and self.focus_ticks[role] >= FOCUS_READY_TICKS,
            "inventory": inv_view,
            "selected_slot": hotbar_view["selected"],
            "hotbar": hotbar_view,
            "bulky": self.items[self.bulky[role]]["name"] if self.bulky[role] else "",
            "masked": self.is_masked(player.pos),
            "frisked": self.is_being_frisked(role),
            "strength": round(self.strength_ticks[role] / HZ, 1),
            "meal_alibi": round(self.tray_cover_ticks[role] / HZ, 1),
            "favors": self.favors[role],
            "vitals": vitals_view,
            "stats": stats_view,
            "prompt": self.context_prompt(role, phase),
            "objective": self.objective(role),
            "panel_repaired": self.panel_repaired,
            "panel_progress": self.panel_progress,
            "panel_length": len(self.clue_sequence),
            "panel_entered": list(self.panel_entered),
            "clue_sequence": list(self.clue_sequence) if role == NAV and self.tattoo_open else [],
            "reunion_ready": self.reunion_ready(),
            "reunion_hold": round(min(1.0, self.reunion_hold_ticks / REUNION_HOLD_TICKS), 3),
        }
        dialogue = self.active_dialogue[role]
        hud["dialogue"] = {
            **{key: value for key, value in dialogue.items() if key != "ticks"},
            "ttl": round(dialogue["ticks"] / HZ, 2),
        } if dialogue else {}
        if role == NAV:
            hud["clue"] = " → ".join(self.clue_sequence) if self.tattoo_open else ""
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
                "speech": npc.speech if npc.speech_ticks > 0 else "",
                "speech_ttl": round(npc.speech_ticks / HZ, 2),
                "can_talk": self.can_talk(role, npc),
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
                chasing = guard.state in ("curious", "investigating") and guard.target is not None
                gview["patrol_preview"] = {
                    "next": guard.target if chasing else guard.waypoints[guard.wp_index],
                    "chasing": chasing,
                    "pause_left": round(guard.pause_ticks / HZ, 1),
                }
            visible_guards[guard.id] = gview

        world_items = [
            {
                "id": item["id"],
                "item_id": item.get("item_id", item["id"]),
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
                "item_id": pt["item"],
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
            "guards_disabled": self.guards_disabled,
            "doors_override": self.doors_override,
            "game": GAME,
            "map_version": self.map_version, "pose": self.activity_pose(role), "effort": self.effort(role),
            "footprints": [(x,z,1-(self.ticks-t)/(5*HZ)) for x,z,t in self.footprints
                           if self.ticks-t < 5*HZ and math.dist(player.pos, (x,z)) < 12],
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
            "doors": sorted(self.effective_doors()),
            "reunited": self.reunited,
            "captures": self.captures,
            "routine": {
                "phase": phase,
                "remaining": round(remaining, 1),
                "access": access,
                "clock": self.prison_clock(),
                "following": role in self.follow, "absent": role in self.absent,
                "delivery": self.delivery(), "shift": self.shift[role],
                "emergency": max(0, (self.emergency_until - self.ticks) // HZ),
                "alert": max(0, (self.alert_until.get(self.sector_of(role), 0) - self.ticks) // HZ),
                "permit": max(0, (self.permits[role] - self.ticks) // HZ),
            },
            "life": {"warning": self.life.alert(self,role), "strikes": self.life.strikes[role],
                     "shift": self.life.shift, "impound": len(self.impound[role]), "linen": max(0, (self.linen[role]-self.ticks)//HZ),
                     "reputation": self.economy_sys.get_opinion(role, "hustler_1"),
                     "clues": sorted(self.clues[role]), "logbook": self.logbook[-1:]},
            "foundations": foundations.snapshot(self) if self.underground(role) else {},
            "pipe": self.pipe_message[role] if self.signal_until[role] > self.ticks else "",
            "layer": -1 if self.underground(role) else 1,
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
        result["partner_in_sight"] = self.partner_visible()
        if result["partner_in_sight"] or (self.reunited and self.can_see(player.pos, other_player.pos)):
            result["partner"] = other_player.pos
            result["partner_pose"] = self.activity_pose(other)
            result["partner_effort"] = self.effort(other)
        result["exchange"] = self.exchange_view(role, other, result["partner_in_sight"])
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
            for e in self.events if self.ticks - e["tick"] < 8 * HZ
        ]
        return result
