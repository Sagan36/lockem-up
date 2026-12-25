from . import (
    boat_hull,
    boat_pressure,
    cafeteria,
    choice,
    gym,
    job,
    library,
    lockpick,
    pool,
    power_sabotage,
    shop,
)

HANDLERS = {
    "job": job,
    "lockpick": lockpick,
    "boat_pressure": boat_pressure,
    "boat_hull": boat_hull,
    "gym": gym,
    "library": library,
    "power_sabotage": power_sabotage,
    "pool": pool,
    "choice": choice,
    "shop": shop,
    "cafeteria": cafeteria,
}


def press(game, role, mg, action):
    handle = getattr(HANDLERS[mg["kind"]], "press", None)
    return handle and handle(game, role, mg, action)


def advance(game, role, mg, inputs):
    handle = getattr(HANDLERS[mg["kind"]], "advance", None)
    if handle:
        handle(game, role, mg, inputs)


def view(game, role, mg):
    return HANDLERS[mg["kind"]].view(game, role, mg)
