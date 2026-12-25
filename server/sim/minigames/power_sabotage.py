from ..protocol import HZ, SYMBOLS


def advance(game, role, mg, inputs):
    if game.blackout_ticks > 0 or not game.near_power_station(role):
        game.cancel_minigame(role)
        return
    if mg["spark_ticks"] > 0:
        mg["spark_ticks"] -= 1


def press(game, role, mg, action):
    if action not in SYMBOLS:
        return False
    choice = SYMBOLS.index(action) + 1
    expected = mg["sequence"][mg["step"]]
    if choice == expected:
        mg["flipped"][choice - 1] = True
        mg["step"] += 1
        if mg["step"] >= len(mg["sequence"]):
            game.minigames[role] = None
            game.trigger_blackout(role)
        else:
            nxt = mg["sequence"][mg["step"]]
            mg["feedback"] = f"Breaker #{choice} cut! Next overloaded fuse: Breaker #{nxt}"
    else:
        mg["step"] = 0
        mg["flipped"] = [False, False, False]
        mg["spark_ticks"] = int(0.45 * HZ)
        mg["feedback"] = f"SPARK! Wrong breaker — flip glowing RED Breaker #{mg['sequence'][0]}!"
        game.emit_noise(game.power_station["position"], 6.8, "power_spark", maskable=True)
    return True


def view(game, role, mg):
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
