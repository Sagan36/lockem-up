"""Clock and circulation shared by routing, collision and client snapshots."""
PHASES = (
    ("roll_call", 45), ("free_time", 210), ("meal_call", 35), ("meal_time", 75),
    ("afternoon", 240), ("recreation", 90), ("night_call", 45), ("lockdown", 160),
)
HOURS = (7, 8, 12, 13, 14, 18, 20, 21, 31)
CALLS = ("meal_call", "night_call")


def state(ticks, hz):
    offset = ticks % (sum(n for _, n in PHASES) * hz)
    for i, (name, length) in enumerate(PHASES):
        if offset < length * hz:
            minutes = int(60 * (HOURS[i] + (HOURS[i+1] - HOURS[i]) * offset / (length * hz)))
            return name, length - offset / hz, f"{minutes // 60 % 24:02d}:{minutes % 60:02d}"
        offset -= length * hz


def access(opened, phase, delivery, emergency):
    doors = set(opened)
    if phase in CALLS:
        doors.update("nsABY")
        doors.update(("staff_gate", "mess_entry", "storage_door", "maintenance_door", "director_entry"))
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
