from .. import services
from ..protocol import HZ
from ..rules import SLOT_ACTIONS


def press(game, role, mg, action):
    if action in SLOT_ACTIONS:
        services.choose(game, role, mg, SLOT_ACTIONS[action], HZ)
    return True


def view(game, role, mg):
    view = {k: mg[k] for k in ("kind", "title", "options", "feedback", "station_id")}
    if mg["station_id"] == "clue":
        view["solved"] = mg.get("solved", [])
    if mg["station_id"] == "material":
        view["repair"] = game.inv_sys.repair_preview(role)
        view["tape"] = game.has_item(role, "duct_tape")
        view["cash"] = game.money[role]
    return view | {"hint": "1–4   Escolher     G   Sair"}
