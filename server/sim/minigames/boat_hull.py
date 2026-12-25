from ..protocol import HZ, NAV, SMUG, SYMBOLS


def advance(game, role, mg, inputs):
    if game.boat_repaired or not game.near_boat_hull(role):
        game.cancel_minigame(role)
        return
    mg["selected"] = game.boat_slot
    mg["last_test"] = game.boat_test_result


def press(game, role, mg, action):
    if action not in SYMBOLS:
        return False
    slot = SYMBOLS.index(action) + 1
    if slot <= game.boat["positions"]:
        game.boat_slot = slot
        game.boat_test_result = "pending"
        mg["selected"] = slot
        mg["feedback"] = f"Plank fitted in Slot {slot} · partner test at Dock Lever!"
        other = SMUG if role == NAV else NAV
        game.players[
            other
        ].feedback = f"{role} fitted plank in Slot {slot} · press E at Dock Test Lever"
    return True


def view(game, role, mg):
    pump = next((m for m in game.minigames.values() if m and m["kind"] == "boat_pressure"), None)
    if pump and mg["kind"] in ("boat_pressure", "boat_hull"):
        return {
            **pump,
            "title": "DOCA   /   TESTE DE PRESSÃO",
            "seal": pump["sealed"] / (2 * HZ),
            "hint": (
                "E bombear · larga para aliviar · mantém na faixa 2s · G sair"
                if mg is pump
                else "Mantém E para segurar a prancha · G sair"
            ),
            "feedback": "Prancha firme" if pump["braced"] else "Prancha solta",
        }
    return {
        "kind": "boat_hull",
        "title": "BOAT REPAIR · HULL ALIGNMENT",
        "positions": mg["positions"],
        "selected": game.boat_slot,
        "last_test": game.boat_test_result,
        "feedback": mg.get("feedback", ""),
        "hint": "Press 1 (Bow) · 2 (Midship) · 3 (Stern) · Partner triggers Dock Test Lever · Move / G to close",
    }
