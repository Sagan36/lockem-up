from ..protocol import HZ, SYMBOLS


def advance(game, role, mg, inputs):
    held = inputs.get(role, {}).get("held", ())
    if mg["station_id"] == "boxing":
        if mg.get("recovery", 0):
            mg["recovery"] -= 1
            if not mg["recovery"]:
                game._boxing_move(role, mg)
            return
        mg["pulse_ticks"] -= 1
        if mg["pulse_ticks"] <= 0:
            game._boxing_reply(role, mg, -1)
        mg["cursor"] = mg["pulse_ticks"] / mg["duration"]
    else:
        mg["cursor"] = max(0, min(1, mg["cursor"] + (0.65 if "use" in held else -0.52) / HZ))
        mg["pulse_ticks"] = max(0, mg["pulse_ticks"] - 1)


def press(game, role, mg, action):
    if mg["station_id"] == "boxing" and action in SYMBOLS:
        game._boxing_reply(role, mg, SYMBOLS.index(action))
    elif mg["station_id"] == "gym" and action == "Triangle":
        game._trigger_gym_lift(role, mg)
    return True


def view(game, role, mg):
    return {
        "kind": "boxing" if mg["station_id"] == "boxing" else "gym",
        "move": mg.get("move", 0),
        "reply": mg.get("reply", -1),
        "hits": mg.get("hits", 0),
        "recovery": mg.get("recovery", 0) / (HZ // 2),
        "title": "BOXE" if mg["station_id"] == "boxing" else "GINÁSIO · SUPINO",
        "reps": mg["reps"],
        "target_reps": mg["target_reps"],
        "cursor": round(mg["cursor"], 3),
        "zone_min": mg["zone_min"],
        "zone_max": mg["zone_max"],
        "last_result": mg["last_result"],
        "pulse": mg["pulse_ticks"] > 0,
        "feedback": mg["feedback"],
        "hint": "1 Bloquear · 2 Esquivar · 3 Golpear · G Sair"
        if mg["station_id"] == "boxing"
        else "E subir · larga para descer · 1 confirmar na faixa · G sair",
    }
