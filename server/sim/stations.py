"""Declarative registry of interactive prison activity stations."""

import random

from . import billiards, work
from .catalog import load_balance
from .protocol import HZ

_ACT = load_balance()["activities"]


def shop(game, role, aid):
    game.open_minigame(role, "shop", aid, {"feedback": "Ganha moedas na pedreira ou na estufa"})


def tools(game, role, _aid):
    game._rack(role)


def job(game, role, aid):
    player = game.players[role]
    closed_schedule = game.schedule in ("recreation", "lockdown", "night_call", "meal_call")
    if closed_schedule or (game.schedule == "meal_time" and aid != "kitchen"):
        player.feedback = "Turnos encerrados até amanhã"
        return
    if reason := game._work_requirement(role, aid):
        player.feedback = reason
        return
    task = work.start(aid)
    if game.assist[role]:
        task["width"] *= work.RULES["assist_width"]
        task["speed"] *= work.RULES["assist_speed"]
    game.open_minigame(role, "job", aid, task)


def gym(game, role, aid):
    player = game.players[role]
    if game.bulky[role]:
        player.feedback = "Drop bulky cargo before using the gym bench"
        return
    game.open_minigame(
        role,
        "gym",
        aid,
        {
            "reps": 0,
            "target_reps": _ACT["gym_target_reps"],
            "cursor": 0.1,
            "vel_dir": 1,
            "zone_min": 0.65,
            "zone_max": 0.85,
            "last_result": "",
            "pulse_ticks": 0,
            "feedback": "Sobe até à marca",
        },
    )
    if aid == "boxing":
        game._boxing_move(role, game.minigames[role])


def pool(game, role, _aid):
    game.open_minigame(role, "pool", "pool", dict(billiards.rack(), bet=0))


def cafeteria(game, role, _aid):
    game.open_minigame(
        role,
        "cafeteria",
        "cafeteria",
        {
            "portions": [],
            "feedback": "Chef Sal: Pick 2 portions (1 Salad · 2 Stew · 3 Mash)",
        },
    )


def library(game, role, _aid):
    seq_len = _ACT["library_sequence_length"]
    seq = [random.randint(1, 3) for _ in range(seq_len)]
    game.open_minigame(
        role,
        "library",
        "library",
        {
            "sequence": seq,
            "step": 0,
            "total": len(seq),
            "pulse_ticks": 0,
            "preview": _ACT["library_preview_seconds"] * HZ,
            "feedback": "Recall all three chapters for +8 INT",
        },
    )


INTERACTIONS = {
    "shop": shop,
    "tool_rack": tools,
    "gym": gym,
    "boxing": gym,
    "pool": pool,
    "cafeteria": cafeteria,
    "library": library,
}
STATIONS = INTERACTIONS


def start(game, role, aid):
    handler = job if aid in game.catalog["jobs"] else INTERACTIONS.get(aid)
    if not handler:
        return False
    cost = game.catalog["training"].get(aid, 0)
    if game.energy[role] < cost:
        game.players[role].feedback = f"Rest first - need {cost} energy"
    else:
        handler(game, role, aid)
    return True


def prompt(game, role, station):
    aid = station["id"]
    if aid == "tool_rack":
        key = game.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
        if key:
            return "E   Return pickaxe" if game.items[key].get("loan") else "Pickaxe equipped"
        return "E   Borrow pickaxe"
    job_spec = game.catalog["jobs"].get(aid)
    if job_spec:
        if reason := game._work_requirement(role, aid):
            return reason
        return f"E   {job_spec['name']}  +${job_spec['pay_per_task']} / task"
    return f"E   Use {station['name']}"
