"""Prison counters, signed shifts and shared resources."""
SERVICES = {"board", "visit", "clinic", "bench", "depot", "permit", "linen",
            "craft", "chute", "dump", "cabinet", "locker"}


def use(g, role, aid, hz):
    p = g.players[role]
    if aid == "board":
        options = []
        for job, name, hint in (("mining", "Pedreira", "picareta no suporte"),
                                ("kitchen", "Cozinha", "passe de serviço"),
                                ("workshop", "Oficina", "passe de carga"),
                                ("harvest", "Estufa", "pá na loja")):
            spec = g.catalog["jobs"][job]
            cost = spec["energy_cost"]
            if g.energy[role] < cost:
                hint = "descansa no banco"
            elif spec.get("tool") and g.has_item(role, spec["tool"]):
                hint = "equipado"
            options.append(f"{name} · ${spec['pay_per_task']} · −{cost} EN · {hint}")
        g.open_minigame(role, "choice", aid, dict(title="QUADRO DE TURNOS", options=options,
            feedback="Bónus de $3 por tarefa do turno escolhido"))
        return
    if aid == "visit":
        g.open_minigame(role, "choice", aid, dict(title="VISITAS", options=[
            "Comprar favor · $25", "Atrasar patrulhas · 1 favor", "Consultar próxima entrega"],
            feedback=f"Favores {g.favors[role]}   /   Saldo ${g.money[role]}"))
        return
    if aid in ("bench", "clinic"):
        g.energy[role] = max(g.energy[role], 65)
        if aid == "clinic":
            g.hp[role] = 100
        p.feedback = "Descanso concluído · energia até 65"
    elif aid == "permit":
        if not g.shift[role] and not g.favors[role]:
            p.feedback = "Inscreve-te no quadro da praça ou traz um favor"
        else:
            if not g.shift[role]:
                g.favors[role] -= 1
            g.permits[role] = g.ticks + 75 * hz
            p.feedback = "Autorização de arquivo · 75 s"
    elif aid == "cabinet":
        key = g.items["service_key"]
        if key["state"] != "cabinet":
            p.feedback = "Armário vazio · verifica o depósito"
        elif not g.can_carry(role, key["category"]):
            p.feedback = "Inventário cheio"
        else:
            g.give_item(role, key)
            g.logbook.append((g.ticks, role))
            g.life.report(g,"service_key",p.pos,"Armário aberto")
            g.push_event(f"Chave retirada por {role}", "warn")
    elif aid == "depot":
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
    elif aid == "linen":
        g.linen[role] = g.ticks + 60 * hz
        p.feedback = "Carrinho de roupa · carga disfarçada por 60 s"
    elif aid == "craft":
        if not g.can_carry(role, "discreet"):
            p.feedback = "Inventário cheio"
        elif g.money[role] < 8 and not g.has_item(role, "duct_tape"):
            p.feedback = "Escora · traz fita ou $8 para unir as sobras"
        else:
            if not g.consume_item(role, "duct_tape"):
                g.money[role] -= 8
            g.inv_sys.spawn_crafted_item(role, "timber_brace", p.pos)
            p.feedback = "Escora pronta · entrega na conduta ou leva ao túnel"
    elif aid == "chute":
        if g.consume_item(role, "timber_brace"):
            g.hatch.append(role)
            g.push_event("Escora entregue nas fundações", "good")
        else:
            p.feedback = "Fabrica uma escora na bancada a sudoeste"
    elif aid == "locker":
        key = g.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
        if key and g.items[key].get("loan"):
            g._rack(role)
        else:
            p.feedback = "Devolve a ferramenta antes da revista"
    elif aid == "dump":
        if g.consume_item(role, "soil_bag"):
            g.add_personal_heat(role, -5)
            p.feedback = "Terra misturada no composto"
        else:
            p.feedback = "Entrega aqui os sacos de terra"


def choose(g, role, mg, i, hz):
    if i >= len(mg["options"]):
        return
    aid = mg["station_id"]
    if aid == "board":
        g.shift[role] = ("mining", "kitchen", "workshop", "harvest")[i]
        result = "Turno escolhido · " + mg["options"][i]
    elif aid == "visit":
        if i == 0:
            if g.money[role] < 25:
                mg["feedback"] = "Saldo insuficiente"
                return
            g.money[role] -= 25
            g.favors[role] += 1
            result = "Favor adquirido"
        elif i == 1:
            if not g.favors[role]:
                mg["feedback"] = "Precisas de um favor"
                return
            g.favors[role] -= 1
            g.slow_until = g.ticks + 12 * hz
            result = "Patrulhas atrasadas · 12 s"
        else:
            result = "Expedição · 135 a 60 s antes do almoço ou 170 a 50 s antes do recreio"
    elif aid == "clue":
        g.clues[role].add(i)
        result = ("Norte · leva uma escora pela conduta da oficina", "Cais · usa a roupa para ocultar a madeira")[i]
    elif aid == "ore":
        if i == 1:
            g.open_minigame(role, "job", "mining", dict(mg["extra"], step=2, width=0.085,
                            speed=0.59, bonus_round=True, misses=2, feedback="Um golpe · salário já garantido"))
            return
        result = "Carga entregue"
    elif aid == "material":
        if i == 0:
            g.cancel_minigame(role)
            g.repair_tool(role)
            return
        g.cancel_minigame(role)
        use(g, role, "craft", hz)
        return
    else:
        return
    g.cancel_minigame(role, result)
