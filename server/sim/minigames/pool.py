from .. import billiards
from ..protocol import HZ
from ..rules import POOL_FAVOR_CD_TICKS
from ..vitals import MAX_STAT


def advance(game, role, mg, inputs):
    held = inputs.get(role, {}).get("held", ())
    result = billiards.tick(mg, held, 1 / HZ)
    if result:
        score = mg["score"] + int(result == "sink")
        shots = mg["shots"] + 1
        won = result == "won" if mg.get("duel") else score == 2
        if mg.get("duel") or won or shots == 4:
            game.minigames[role] = None
            message = "Fim da série"
            if won:
                game.money[role] += 2 * mg["bet"]
                message = "Vitória" + (" · +$5" if mg["bet"] else "")
                if game.pool_cd[role] <= 0:
                    game.favors[role] += 1
                    game.life.bond(game, role, "pool")
                    game.pool_cd[role] = POOL_FAVOR_CD_TICKS
                    game.stats[role]["speed"] = min(MAX_STAT, game.stats[role]["speed"] + 4)
                    message += " · +1 favor · +4 velocidade"
            game.players[role].feedback = message
        else:
            mg.update(billiards.rack(score, shots))
            mg["feedback"] = {
                "sink": "Encaçapada!",
                "scratch": "Branca na bolsa",
                "miss": "Falhou",
            }[result]


def press(game, role, mg, action):
    if (
        action in ("Circle", "Square")
        and not mg["shots"]
        and mg["stage"] == "aim"
        and not mg.get("duel")
    ):
        billiards.duel(mg, "Milo" if action == "Circle" else "Slick Eddie")
        return True
    if action == "Triangle" and not mg["shots"] and not mg["bet"] and mg["stage"] == "aim":
        if game.money[role] >= 5:
            game.money[role] -= 5
            mg.update(bet=5, feedback="Aposta $5 · vitória paga $10 · desistir perde a aposta")
        else:
            mg["feedback"] = "Saldo insuficiente"
    billiards.strike(mg, action)
    return True


def view(game, role, mg):
    return {**mg, "hint": "Puxa e larga o rato ou A/D mira · W/S força · E tacada · G sair"}
