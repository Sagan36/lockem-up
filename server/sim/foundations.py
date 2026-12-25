"""Lower floor using the shared map coordinates and server-owned excavation."""

import math

BLOCKS = {"!": "dirt", "$": "dirt", "%": "rock", "&": "clay"}
NAMES = {
    "!": "Terra",
    "$": "Terra instável · escora",
    "%": "Rocha · picareta",
    "&": "Argila · sensor",
}


def target(g, role):
    p = g.players[role]
    x, z = math.floor(p.x), math.floor(p.z)
    candidates = [
        (a, b)
        for a, b in ((x + 1, z), (x - 1, z), (x, z - 1), (x, z + 1))
        if g.tile(a, b) in BLOCKS and (a, b) not in g.underground_sys.dug_tiles
    ]
    return min(
        candidates, key=lambda cell: math.dist(p.pos, (cell[0] + 0.5, cell[1] + 0.5)), default=None
    )


def move_to(g, role, coord):
    p = g.players[role]
    p.x, p.z = coord
    g._sync_carried_positions(role)
    g.follow.discard(role)
    g.escort_paths.pop(role, None)
    g.cancel_minigame(role)
    g.reading.pop(role, None)


def prompt(g, role):
    pos = g.players[role].pos
    if math.dist(pos, g.lower["lower_entry"]) <= 1:
        return "E   Voltar à cela"
    if math.dist(pos, g.lower["lower_exit"]) <= 1:
        return "E   Subir à costa"
    if math.dist(pos, g.lower["chute"]) <= 1 and g.hatch:
        return "E   Receber escora da oficina"
    cell = target(g, role)
    if cell:
        done = int(g.underground_sys.tile_progress.get(cell, 0) * 100)
        return f"Manter E   {NAMES[g.tile(*cell)]} · {done}%"
    return "Norte · escora   /   Sul · picareta    C + 1/2/3   Sinal"


def use(g, role):
    p = g.players[role]
    if math.dist(p.pos, g.lower["lower_entry"]) <= 1:
        move_to(g, role, g.tunnel["entry"])
    elif math.dist(p.pos, g.lower["lower_exit"]) <= 1:
        move_to(g, role, g.tunnel["exit"])
        g.tunnel_traversed.add(role)
    elif math.dist(p.pos, g.lower["chute"]) <= 1 and g.hatch:
        if g.inv_sys.spawn_crafted_item(role, "timber_brace", p.pos):
            g.hatch.pop()
        else:
            p.feedback = "Inventário cheio"
    elif not target(g, role):
        return False
    return True


def dig(g, role, hz):
    cell = target(g, role)
    if not cell or g.is_being_frisked(role) or g.bulky[role]:
        return
    p = g.players[role]
    system = g.underground_sys
    mark = g.tile(*cell)
    key = g.active_dig_tool(role)
    if not key:
        p.feedback = "Precisas de uma ferramenta de escavação"
        return
    if mark == "$" and cell not in system.braces:
        if not g.consume_item(role, "timber_brace"):
            p.feedback = "Falta uma escora · recua até à conduta"
            return
        system.braces.add(cell)
    dug, msg = system.mine_tile(
        cell, BLOCKS[mark], role, key, g.vitals_sys, g.inv_sys, p.pos, 1 / hz
    )
    if msg:
        p.feedback = msg
    if dug:
        g.emit_noise(g.tunnel["entry"], 3.2 if mark == "!" else 7.5, "underpass")
        if mark == "&" and not g.blackout_ticks:
            g.add_personal_heat(role, 25)
            g.alert_until["coast"] = g.ticks + 45 * hz
            g.push_event("Sensor do coletor · busca na costa", "warn")


def snapshot(g):
    system = g.underground_sys
    return dict(
        g.lower,
        tiles=[(x, z, g.tile(x, z)) for x, z in g.blocks if (x, z) not in system.dug_tiles],
        braces=list(system.braces),
        supplies=len(g.hatch),
    )
