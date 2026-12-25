"""Core simulation rules and tuning constants loaded from external data files."""

import math
from pathlib import Path

from . import routine
from .catalog import load_balance
from .protocol import HZ

_BALANCE = load_balance()
_MOVE = _BALANCE["movement"]
_STEALTH = _BALANCE["stealth"]
_TUNNEL = _BALANCE["tunnel"]
_ACT = _BALANCE["activities"]

GAME = "cell-block-1"
MAP_PATH = Path(__file__).resolve().parents[2] / "game" / "maps" / "cell_block.json"
SPEED = float(_MOVE["speed"])  # Cells per second.
CROUCH_FACTOR = float(_MOVE["crouch_factor"])
BULKY_FACTOR = float(_MOVE["bulky_factor"])
RADIUS = float(_MOVE["radius"])
REACH = float(_MOVE["reach"])
SIGHT_RANGE = float(_STEALTH["sight_range"])
OPAQUE_TILES = "#XFU "
SOLID_TILES = OPAQUE_TILES + "|=PTKLOQ~"

ROUTINE_PHASES = routine.PHASES
CALLS = routine.CALLS

MEAL_START = sum(duration for _, duration in ROUTINE_PHASES[:3])
ROUTINE_CYCLE_TICKS = sum(int(duration * HZ) for _, duration in ROUTINE_PHASES)
FOCUS_READY_TICKS = int(float(_STEALTH["focus_ready_seconds"]) * HZ)
FRISK_TICKS = int(float(_STEALTH["frisk_seconds"]) * HZ)
FRISK_GRACE_TICKS = int(float(_STEALTH["frisk_grace_seconds"]) * HZ)
MASK_NOISE_FACTOR = float(_STEALTH["mask_noise_factor"])
SLOT_ACTIONS = {
    "Triangle": 0,
    "Circle": 1,
    "Square": 2,
    "NOW": 3,
    "slot_5": 4,
    "slot_6": 5,
}
STUDY_TOPICS = ("Blueprints", "Locksmithing", "Tunneling")
DIG_FAST_SECONDS = float(_TUNNEL["dig_fast_seconds"])
DIG_QUIET_SECONDS = float(_TUNNEL["dig_quiet_seconds"])
TUNNEL_EXIT_RADIUS = float(_TUNNEL["exit_radius"])
STRENGTH_DURATION_TICKS = int(float(_ACT["strength_duration_seconds"]) * HZ)
STRENGTH_BULKY_FACTOR = float(_MOVE["strength_bulky_factor"])
STRENGTH_DIG_MULT = float(_TUNNEL["strength_dig_mult"])
TRAY_ALIBI_TICKS = int(float(_ACT["tray_alibi_seconds"]) * HZ)
POOL_FAVOR_CD_TICKS = int(float(_ACT["pool_favor_cd_seconds"]) * HZ)
CAFETERIA_OPTIONS = ("Green Salad", "Hearty Stew", "Mashed Potatoes")
HEAT_LABELS = {1: "CALM", 2: "SUSPICIOUS", 3: "ALERT", 4: "HIGH ALERT", 5: "SHAKEDOWN"}
RADIO_CALL_TICKS = int(float(_STEALTH["radio_call_seconds"]) * HZ)
RADIO_CD_TICKS = int(float(_STEALTH["radio_cd_seconds"]) * HZ)
BLACKOUT_FOV_DEG = float(_STEALTH["blackout_fov_deg"])
BLACKOUT_FOV_COS = math.cos(math.radians(BLACKOUT_FOV_DEG * 0.5))
VOICE_RANGE_2D = float(_STEALTH["voice_range_2d"])
VOICE_NOISE_RADIUS = float(_STEALTH["voice_noise_radius"])
VOICE_NOISE_CD_TICKS = int(float(_STEALTH["voice_noise_cd_seconds"]) * HZ)
CROUCH_VISION_FACTOR = float(_STEALTH["crouch_vision_factor"])
SIGNAL_RANGE = float(_STEALTH["signal_range"])
SWEEP_SUSPICION_RATE = float(_STEALTH["sweep_suspicion_rate"])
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
