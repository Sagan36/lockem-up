"""Clock and circulation shared by routing, collision and client snapshots."""

import json
from pathlib import Path


def read_schedule(path):
    rows = json.loads(path.read_text(encoding="utf-8"))
    phases = tuple((row["phase"], row["seconds"]) for row in rows)
    hours = tuple(row["hour"] for row in rows)
    if tuple(k for k, _ in phases) != (
        "roll_call",
        "free_time",
        "meal_call",
        "meal_time",
        "afternoon",
        "recreation",
        "night_call",
        "lockdown",
    ):
        raise ValueError("Invalid prison phase order")
    if any(type(n) is not int or n <= 0 for _, n in phases) or not all(
        a < b for a, b in zip(hours, hours[1:] + (hours[0] + 24,), strict=True)
    ):
        raise ValueError("Invalid schedule duration or time")
    return phases, hours + (hours[0] + 24,)


PHASES, HOURS = read_schedule(Path(__file__).resolve().parents[2] / "game/data/schedule.json")
CYCLE = sum(n for _, n in PHASES)
CALLS = ("meal_call", "night_call")


def state(ticks, hz):
    offset = ticks % (CYCLE * hz)
    for i, (name, length) in enumerate(PHASES):
        if offset < length * hz:
            minutes = int(60 * (HOURS[i] + (HOURS[i + 1] - HOURS[i]) * offset / (length * hz)))
            return name, length - offset / hz, f"{minutes // 60 % 24:02d}:{minutes % 60:02d}"
        offset -= length * hz


def access(opened, phase, delivery, emergency):
    doors = set(opened)
    if phase in CALLS:
        doors.update("nsABY")
        doors.update(
            ("staff_gate", "mess_entry", "storage_door", "maintenance_door", "director_entry")
        )
    if phase == "meal_time":
        doors.difference_update(("mess_entry", "mess_side", "kitchen_gate", "maintenance_door"))
    if phase == "lockdown":
        doors.difference_update("nsABY")
        doors.difference_update(("residential", "dorm_entry"))
    if delivery and not emergency:
        doors.update(("freight", "linen_gate", "storage_link"))
    else:
        doors.discard("freight")
    if emergency and phase not in CALLS:
        doors.difference_update(("staff_gate", "kitchen_gate", "linen_gate", "library_shortcut"))
    return doors
