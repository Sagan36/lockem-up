from ..protocol import HZ, SYMBOLS
from ..rules import STUDY_TOPICS
from ..vitals import MAX_STAT


def advance(game, role, mg, inputs):
    mg["preview"] = max(0, mg["preview"] - 1)
    if mg["pulse_ticks"] > 0:
        mg["pulse_ticks"] -= 1


def press(game, role, mg, action):
    if action not in SYMBOLS:
        return False
    player = game.players[role]
    if mg["preview"]:
        return True
    choice = SYMBOLS.index(action) + 1
    expected = mg["sequence"][mg["step"]]
    if choice == expected:
        mg["step"] += 1
        mg["pulse_ticks"] = int(0.35 * HZ)
        if mg["step"] >= mg["total"]:
            game.minigames[role] = None
            game.stats[role]["intellect"] = min(MAX_STAT, game.stats[role]["intellect"] + 8)
            game.energy[role] = max(0.0, game.energy[role] - game.catalog["training"]["library"])
            player.feedback = (
                f"Study complete! +8 INT ({game.stats[role]['intellect']}) · wider lockpick zone!"
            )
            game.life.bond(game, role, "library")
            game.push_event(f"{role} · estudo concluído", "good")
            game.open_minigame(
                role,
                "choice",
                "clue",
                dict(
                    title="PLANTAS DA ILHA",
                    solved=mg["sequence"],
                    options=["Fundações", "Percurso do cais"],
                    feedback="Escolhe uma pista",
                ),
            )
        else:
            mg["feedback"] = f"Recalled {mg['step']} of 3"
    else:
        mg["step"] = 0
        mg["preview"] = 3 * HZ
        mg["feedback"] = "Lost focus - watch again"
    return True


def view(game, role, mg):
    return {
        "kind": "library",
        "title": "LIBRARY · INTELLECT STUDY",
        "step": mg["step"],
        "total": mg["total"],
        "target": mg["sequence"][(3 * HZ - mg["preview"]) // HZ]
        if mg["preview"] and mg["preview"] % HZ > HZ // 5
        else 0,
        "preview": bool(mg["preview"]),
        "solved": mg["sequence"][: mg["step"]],
        "topics": list(STUDY_TOPICS),
        "pulse": mg["pulse_ticks"] > 0,
        "feedback": mg["feedback"],
        "hint": "Memorize the three flashes"
        if mg["preview"]
        else "Repeat the order with 1 / 2 / 3     G   Leave",
    }
