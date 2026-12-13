"""Simulate the local two-player session over a private Godot child-process pipe."""

import json
import math
import sys
from dataclasses import dataclass

TICK = 1 / 60
SPEED = 4.0
RADIUS = 0.30
WIDTH, DEPTH = 14.0, 9.0
CORRIDOR_DEPTH = 3.0
CELL_WIDTH = WIDTH / 2
DOOR_WIDTH = 1.6
FRONT_BAR_WIDTH = (CELL_WIDTH - DOOR_WIDTH) / 2
# Center X, center Z, width, depth in world units.
PARTITION = (0.0, 0.0, 0.20, DEPTH)
CELL_FRONTS = [
    (bay * CELL_WIDTH / 2 + side * (DOOR_WIDTH + FRONT_BAR_WIDTH) / 2,
     DEPTH / 2, FRONT_BAR_WIDTH, 0.20)
    for bay in (-1, 1)
    for side in (-1, 1)
]
FURNITURE = [
    {"model": "bunk", "bounds": (side * 5.85, -2.35, 1.00, 2.10)}
    for side in (-1, 1)
] + [
    {"model": "toilet", "bounds": (side * 1.55, -3.85, 0.54, 0.92)}
    for side in (-1, 1)
]
OBSTACLES = [PARTITION, *CELL_FRONTS, *(piece["bounds"] for piece in FURNITURE)]
SPAWNS = {"Navigator": (-3.5, 2.7), "Smuggler": (3.5, 2.7)}
ROOM = {
    "width": WIDTH,
    "depth": DEPTH,
    "corridor_depth": CORRIDOR_DEPTH,
    "partition": PARTITION,
    "cell_fronts": CELL_FRONTS,
    "furniture": FURNITURE,
}


@dataclass
class Player:
    x: float
    z: float

    def move(self, dx, dz):
        length = math.hypot(dx, dz)
        if not length:
            return
        distance = SPEED * TICK / length
        x = self.x + dx * distance
        z = self.z + dz * distance
        if can_stand(x, self.z):
            self.x = x
        if can_stand(self.x, z):
            self.z = z


def can_stand(x, z):
    front_limit = DEPTH / 2 + CORRIDOR_DEPTH - RADIUS
    back_limit = -DEPTH / 2 + RADIUS
    if abs(x) > WIDTH / 2 - RADIUS or not back_limit <= z <= front_limit:
        return False
    return all(
        abs(x - cx) >= width / 2 + RADIUS or abs(z - cz) >= depth / 2 + RADIUS
        for cx, cz, width, depth in OBSTACLES
    )


def send(message):
    print(json.dumps(message, separators=(",", ":")), flush=True)


def positions(players):
    return {role: [player.x, player.z] for role, player in players.items()}


def run():
    players = {role: Player(*point) for role, point in SPAWNS.items()}
    send({"type": "ready", "room": ROOM, "players": positions(players)})
    for line in sys.stdin:
        directions = json.loads(line)
        for role, player in players.items():
            dx, dz = directions[role]
            player.move(dx, dz)
        send({"type": "state", "players": positions(players)})


if __name__ == "__main__":
    try:
        run()
    except BrokenPipeError:
        pass
