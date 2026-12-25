"""Station challenges. Time and hit detection are owned by the room server."""

import random

from .catalog import load_catalog

RULES = load_catalog()["work_rules"]
MODE_FEEDBACK = {
    "strike": "Strike when the needle crosses the copper seam",
    "balance": "Keep the flow inside the green band",
    "press": "Build pressure and release inside the brass band",
}


def start(job_id):
    job = load_catalog()["jobs"][job_id]
    mode = job.get("mode", "press")
    return {
        "job": job_id,
        "heat": 0.0,
        "bed": 0,
        "valve": 0,
        "mode": mode,
        "step": 0,
        "cursor": 0.0,
        "center": random.uniform(0.38, 0.72),
        "width": job.get("width", RULES["width"]),
        "speed": RULES["speed"],
        "progress": 0.0,
        "armed": False,
        "holding": False,
        "cooldown": 0.0,
        "misses": 0,
        "result": "",
        "feedback": MODE_FEEDBACK[mode],
    }


def _tick_workshop_heat(mg, held, dt):
    if mg.get("job") != "workshop":
        return False
    mg["heat"] = max(0, mg["heat"] + dt * (0.55 if held and mg["armed"] else -0.48))
    if mg["heat"] < 1:
        return False
    mg.update(
        misses=mg["misses"] + 1,
        cursor=0.0,
        holding=False,
        armed=False,
        feedback="Sobreaquecimento · deixa arrefecer",
        cooldown=0.8,
        result="miss",
        heat=0.85,
    )
    return True


def _sample_mode(mg, held, tapped, dt):
    mode = mg["mode"]
    if mode == "strike":
        if not tapped:
            mg["cursor"] = (mg["cursor"] + dt * mg["speed"]) % 1
            return None
        return abs((mg["cursor"] - mg["center"] + 0.5) % 1 - 0.5)
    if mode == "balance":
        mg["cursor"] = min(1.0, max(0.0, mg["cursor"] + dt * (0.53 if held else -0.37)))
        distance = abs(mg["cursor"] - mg["center"])
        if distance <= mg["width"] / 2 and mg.get("bed") == mg.get("valve"):
            mg["progress"] += dt / 0.85
        elif mg["cursor"] < 1:
            mg["progress"] = max(0, mg["progress"] - dt * 0.25)
        return None if mg["progress"] < 1 and mg["cursor"] < 1 else distance
    if held:
        mg["holding"] = True
        mg["cursor"] = min(1.0, mg["cursor"] + dt * (0.52 + mg["step"] * 0.10))
        if mg["cursor"] < 1:
            return None
    elif not mg["holding"]:
        return None
    mg["holding"] = False
    return abs(mg["cursor"] - mg["center"])


def _score_attempt(mg, distance):
    mode = mg["mode"]
    mg["cooldown"] = 0.32
    mg["progress"] = 0.0
    if mode != "strike":
        mg["cursor"] = 0.0
        mg["armed"] = False
    if distance > mg["width"] / 2:
        mg["misses"] += 1
        mg["feedback"] = (
            f"Missed!  -{RULES['miss_energy']} energy   /   "
            f"{mg['misses']} of {RULES['max_misses']} mistakes"
        )
        mg["result"] = "miss"
        return "miss"
    mg["step"] += 1
    if mg.get("job") == "harvest":
        mg["bed"] = 1 - mg["bed"]
    mg["result"] = "hit"
    if mg["step"] == 3:
        return "complete"
    mg["feedback"] = (
        ("Clean strike", "Seam splitting")[mg["step"] - 1] if mode == "strike" else "Good control"
    )
    if mode == "strike":
        mg["speed"] = -mg["speed"] * 1.13
        mg["center"] = (mg["cursor"] + random.uniform(0.35, 0.65)) % 1
    else:
        mg["center"] = (
            random.uniform(0.31, 0.46) if mg["center"] > 0.5 else random.uniform(0.61, 0.79)
        )
    if mg.get("job") == "kitchen":
        mg["center"] = (0.36, 0.68, 0.49)[mg["step"]]
    mg["width"] *= RULES["shrink"]
    return "hit"


def tick(mg, held, tapped, dt):
    """Return hit, miss, complete or None. One input edge can score at most once."""
    if _tick_workshop_heat(mg, held, dt):
        return "miss"
    if not mg["armed"]:
        mg["armed"] = not held
        return None
    if mg["cooldown"] > 0:
        mg["cooldown"] = max(0, mg["cooldown"] - dt)
        return None
    distance = _sample_mode(mg, held, tapped, dt)
    if distance is None:
        return None
    return _score_attempt(mg, distance)
