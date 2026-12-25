"""Prison counters, signed shifts and shared resources."""

from .catalog import load_balance

_SVC = load_balance()["services"]
BOARD_JOBS = (
    ("mining", "Pedreira", "picareta no suporte"),
    ("kitchen", "Cozinha", "passe de serviço"),
    ("workshop", "Oficina", "passe de carga"),
    ("harvest", "Estufa", "pá na loja"),
)


def _use_board(g, role, _hz):
    options = []
    for job, name, hint in BOARD_JOBS:
        spec = g.catalog["jobs"][job]
        cost = spec["energy_cost"]
        if g.energy[role] < cost:
            hint = "descansa no banco"
        elif spec.get("tool") and g.has_item(role, spec["tool"]):
            hint = "equipado"
        options.append(f"{name} · ${spec['pay_per_task']} · −{cost} EN · {hint}")
    bonus = _SVC["shift_task_bonus"]
    g.open_minigame(
        role,
        "choice",
        "board",
        {
            "title": "QUADRO DE TURNOS",
            "options": options,
            "feedback": f"Bónus de ${bonus} por tarefa do turno escolhido",
        },
    )


def _use_visit(g, role, _hz):
    price = _SVC["favor_price"]
    g.open_minigame(
        role,
        "choice",
        "visit",
        {
            "title": "VISITAS",
            "options": [
                f"Comprar favor · ${price}",
                "Atrasar patrulhas · 1 favor",
                "Consultar próxima entrega",
            ],
            "feedback": f"Favores {g.favors[role]}   /   Saldo ${g.money[role]}",
        },
    )


def _use_rest(g, role, _hz, clinic=False):
    target_energy = _SVC["rest_energy_target"]
    g.energy[role] = max(g.energy[role], target_energy)
    if clinic:
        g.hp[role] = _SVC["clinic_hp_target"]
    g.players[role].feedback = f"Descanso concluído · energia até {target_energy}"


def _use_permit(g, role, hz):
    p = g.players[role]
    if not g.shift[role] and not g.favors[role]:
        p.feedback = "Inscreve-te no quadro da praça ou traz um favor"
        return
    if not g.shift[role]:
        g.favors[role] -= 1
    duration = _SVC["permit_seconds"]
    g.permits[role] = g.ticks + duration * hz
    p.feedback = f"Autorização de arquivo · {duration} s"


def _use_cabinet(g, role, _hz):
    p = g.players[role]
    key = g.items["service_key"]
    if key["state"] != "cabinet":
        p.feedback = "Armário vazio · verifica o depósito"
    elif not g.can_carry(role, key["category"]):
        p.feedback = "Inventário cheio"
    else:
        g.give_item(role, key)
        g.logbook.append((g.ticks, role))
        g.life.report(g, "service_key", p.pos, "Armário aberto")
        g.push_event(f"Chave retirada por {role}", "warn")


def _use_depot(g, role, _hz):
    p = g.players[role]
    if not g.impound[role]:
        p.feedback = "Sem apreensões"
        return
    key = g.impound[role][-1]
    item = g.items[key]
    if not g.can_carry(role, item["category"]):
        p.feedback = "Liberta espaço para recuperar " + item["name"]
    else:
        g.impound[role].pop()
        g.give_item(role, item)
        p.feedback = "Recuperado · " + item["name"]


def _use_linen(g, role, hz):
    duration = _SVC["linen_seconds"]
    g.linen[role] = g.ticks + duration * hz
    g.players[role].feedback = f"Carrinho de roupa · carga disfarçada por {duration} s"


def _use_craft(g, role, _hz):
    p = g.players[role]
    cost = _SVC["brace_craft_cost"]
    if not g.can_carry(role, "discreet"):
        p.feedback = "Inventário cheio"
    elif g.money[role] < cost and not g.has_item(role, "duct_tape"):
        p.feedback = f"Escora · traz fita ou ${cost} para unir as sobras"
    else:
        if not g.consume_item(role, "duct_tape"):
            g.money[role] -= cost
        g.inv_sys.spawn_crafted_item(role, "timber_brace", p.pos)
        p.feedback = "Escora pronta · entrega na conduta ou leva ao túnel"


def _use_chute(g, role, _hz):
    if g.consume_item(role, "timber_brace"):
        g.hatch.append(role)
        g.push_event("Escora entregue nas fundações", "good")
    else:
        g.players[role].feedback = "Fabrica uma escora na bancada a sudoeste"


def _use_locker(g, role, _hz):
    key = g.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
    if key and g.items[key].get("loan"):
        g._rack(role)
    else:
        g.players[role].feedback = "Devolve a ferramenta antes da revista"


def _use_dump(g, role, _hz):
    if g.consume_item(role, "soil_bag"):
        g.add_personal_heat(role, _SVC["soil_dump_heat_delta"])
        g.players[role].feedback = "Terra misturada no composto"
    else:
        g.players[role].feedback = "Entrega aqui os sacos de terra"


SERVICE_HANDLERS = {
    "board": _use_board,
    "visit": _use_visit,
    "bench": lambda g, role, hz: _use_rest(g, role, hz, clinic=False),
    "clinic": lambda g, role, hz: _use_rest(g, role, hz, clinic=True),
    "permit": _use_permit,
    "cabinet": _use_cabinet,
    "depot": _use_depot,
    "linen": _use_linen,
    "craft": _use_craft,
    "chute": _use_chute,
    "locker": _use_locker,
    "dump": _use_dump,
}
SERVICES = set(SERVICE_HANDLERS)


def use(g, role, aid, hz):
    handler = SERVICE_HANDLERS.get(aid)
    if handler:
        handler(g, role, hz)


def _choose_board(g, role, mg, i, _hz):
    g.shift[role] = ("mining", "kitchen", "workshop", "harvest")[i]
    g.cancel_minigame(role, "Turno escolhido · " + mg["options"][i])


def _choose_visit(g, role, mg, i, hz):
    price = _SVC["favor_price"]
    slow_seconds = _SVC["patrol_slow_seconds"]
    if i == 0:
        if g.money[role] < price:
            mg["feedback"] = "Saldo insuficiente"
            return
        g.money[role] -= price
        g.favors[role] += 1
        result = "Favor adquirido"
    elif i == 1:
        if not g.favors[role]:
            mg["feedback"] = "Precisas de um favor"
            return
        g.favors[role] -= 1
        g.slow_until = g.ticks + slow_seconds * hz
        result = f"Patrulhas atrasadas · {slow_seconds} s"
    else:
        result = "Expedição · 135 a 60 s antes do almoço ou 170 a 50 s antes do recreio"
    g.cancel_minigame(role, result)


def _choose_clue(g, role, _mg, i, _hz):
    g.clues[role].add(i)
    clues = (
        "Norte · leva uma escora pela conduta da oficina",
        "Cais · usa a roupa para ocultar a madeira",
    )
    g.cancel_minigame(role, clues[i])


def _choose_ore(g, role, mg, i, _hz):
    if i == 1:
        extra = dict(
            mg["extra"],
            step=2,
            width=_SVC["mining_extra_width"],
            speed=_SVC["mining_extra_speed"],
            bonus_round=True,
            misses=g.catalog["work_rules"]["max_misses"] - 1,
            feedback="Um golpe · salário já garantido",
        )
        g.open_minigame(role, "job", "mining", extra)
        return
    g.cancel_minigame(role, "Carga entregue")


def _choose_material(g, role, _mg, i, hz):
    g.cancel_minigame(role)
    if i == 0:
        g.repair_tool(role)
    else:
        use(g, role, "craft", hz)


CHOICE_HANDLERS = {
    "board": _choose_board,
    "visit": _choose_visit,
    "clue": _choose_clue,
    "ore": _choose_ore,
    "material": _choose_material,
}


def choose(g, role, mg, i, hz):
    if i >= len(mg["options"]):
        return
    handler = CHOICE_HANDLERS.get(mg["station_id"])
    if handler:
        handler(g, role, mg, i, hz)
