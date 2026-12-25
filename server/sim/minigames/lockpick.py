from ..protocol import HZ


def advance(game, role, mg, inputs):
    held = inputs.get(role, {}).get("held", ())
    if not game.closed(mg["door_mark"]):
        game.cancel_minigame(role)
        return
    if "use" not in held:
        if mg["pushing"]:
            game._attempt_lockpick_pin(role, mg)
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
        mg["sweet"] = abs(mg["height"] - target) <= game._lockpick_tolerance(role)


def press(game, role, mg, action):
    if not (action == "Triangle"):
        return False
    game._attempt_lockpick_pin(role, mg)
    return True


def view(game, role, mg):
    return {
        "tolerance": game._lockpick_tolerance(role),
        "kind": "lockpick",
        "title": f"LOCKPICK · {mg['door_name'].upper()}",
        "tool": game.lockpicks.get(mg["door_id"], {}).get("required_item", ""),
        "pins": len(mg["targets"]),
        "pin": mg["pin"],
        "targets": mg["targets"],
        "height": round(mg["height"], 3),
        "pushing": mg["pushing"],
        "sweet": mg["sweet"],
        "feedback": mg["feedback"],
        "hint": "Hold E to lift pin · Release E (or press 1) in GREEN zone · Move / G to cancel",
    }
