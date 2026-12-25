"""Shared test helpers for Cell Block simulation test suites."""

from server.session import HZ, NAV, ROLES, SMUG


def ignore_players(game):
    """Let a test place players freely: guards and cameras never notice them."""
    game.frisk_grace = {role: 10**9 for role in ROLES}


def place(game, role, x, z):
    game.players[role].x, game.players[role].z = x, z


def guard_by_id(game, guard_id):
    return next(guard for guard in game.guards if guard.id == guard_id)


def npc_view(game, role, npc_id):
    return next(npc for npc in game.view(role)["npcs"] if npc["id"] == npc_id)


def pick_current_lock(game, role):
    """Set every remaining pin by holding E and releasing it in the green zone."""
    for _ in range(len(game.minigames[role]["targets"]) - game.minigames[role]["pin"]):
        for _ in range(200):
            game.tick({role: {"held": ["use"]}})
            if game.minigames[role]["sweet"]:
                break
        game.tick({})


def finish_work(game, role=NAV):
    """Complete an active workstation minigame and dismiss any post-task choice."""
    for _ in range(12 * HZ):
        mg = game.minigame_view(role)
        if not mg:
            return
        if mg["kind"] == "choice":
            game.tick({role: {"press": ["drop"]}})
            return
        frame = {}
        if mg["station"] == "harvest" and mg["bed"] != mg["valve"]:
            frame["press"] = ["Triangle" if not mg["bed"] else "Circle"]
        if mg["station"] == "workshop" and mg["cursor"] == 0 and mg["heat"] > 0.15:
            game.tick({})
            continue
        distance = abs(mg["cursor"] - mg["center"])
        if mg["mode"] == "strike":
            if min(distance, 1 - distance) < 0.02 and not mg["cooldown"]:
                frame["press"] = ["use"]
        elif mg["cursor"] < mg["center"] and not mg["cooldown"]:
            frame["held"] = ["use"]
        game.tick({role: frame})
    raise AssertionError("Work did not finish in time")


__all__ = [
    "HZ",
    "NAV",
    "ROLES",
    "SMUG",
    "finish_work",
    "guard_by_id",
    "ignore_players",
    "npc_view",
    "pick_current_lock",
    "place",
]
