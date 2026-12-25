import math
from typing import NamedTuple

from .protocol import HZ, Player
from .rules import FEEDBACK_TICKS, SPEECH_TICKS


class Point(NamedTuple):
    x: float
    z: float


class PrisonPlayer(Player):
    """Player whose feedback expires a few seconds after it was last written."""

    @property
    def feedback(self):
        return self._feedback

    @feedback.setter
    def feedback(self, text):
        self._feedback = text
        self.feedback_ticks = FEEDBACK_TICKS if text else 0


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
