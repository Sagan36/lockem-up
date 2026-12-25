from ..protocol import SYMBOLS
from ..rules import CAFETERIA_OPTIONS, TRAY_ALIBI_TICKS
from ..vitals import MAX_ENERGY, MAX_HP


def press(game, role, mg, action):
    if action not in SYMBOLS:
        return False
    player = game.players[role]
    idx = SYMBOLS.index(action)
    if idx < len(CAFETERIA_OPTIONS) and len(mg["portions"]) < 2:
        choice = CAFETERIA_OPTIONS[idx]
        mg["portions"].append(choice)
        if len(mg["portions"]) >= 2:
            game.minigames[role] = None
            game.tray_cover_ticks[role] = TRAY_ALIBI_TICKS
            game.energy[role] = min(MAX_ENERGY, game.energy[role] + 35.0)
            game.hp[role] = min(MAX_HP, game.hp[role] + 20.0)
            combo = " + ".join(mg["portions"])
            player.feedback = f"Tray ready ({combo}) · +35 Energy, +20 HP & MEAL ALIBI (45s)!"
        else:
            mg["feedback"] = f"Added {choice} · pick 1 more portion (1/2/3)"
    return True


def view(game, role, mg):
    return {
        "kind": "cafeteria",
        "title": "CANTEEN COUNTER · 2.5D MEAL TRAY",
        "portions": list(mg["portions"]),
        "options": list(CAFETERIA_OPTIONS),
        "feedback": mg["feedback"],
        "hint": "Choose 2 portions: 1 Salad · 2 Hearty Stew · 3 Mash (grants MEAL ALIBI 45s) · Move / G to cancel",
    }
