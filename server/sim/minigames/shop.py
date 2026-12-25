from ..catalog import item_spec
from ..rules import SLOT_ACTIONS


def press(game, role, mg, action):
    player = game.players[role]
    slot = SLOT_ACTIONS.get(action, -1)
    station = game.near_activity(role)
    if not station or station["id"] != "shop":
        game.cancel_minigame(role)
        return True
    stock = game.economy_sys.shop_view(role, "hustler_1")["stock"]
    if 0 <= slot < len(stock):
        _, mg["feedback"] = game.economy_sys.buy(
            role, "hustler_1", stock[slot]["item_id"], game.vitals_sys, game.inv_sys, player.pos
        )
    return True


def view(game, role, mg):
    stock = game.economy_sys.shop_view(role, "hustler_1")["stock"]
    return {
        "kind": "shop",
        "title": "LOJA    /    $" + str(game.money[role]),
        "stock": [
            dict(
                row,
                name=spec["name"],
                after=game.money[role] - row["price"],
                wear=spec.get("max_durability", 0),
                risk=spec.get("contraband", False),
                full=not game.can_carry(role, spec["category"]),
            )
            for row in stock
            for spec in (item_spec(row["item_id"]),)
        ],
        "feedback": mg["feedback"],
        "hint": "Clique ou 1–4   Comprar      G   Sair",
    }
