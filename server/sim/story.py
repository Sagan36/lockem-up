from .protocol import HZ, NAV, ROLES, SMUG
from .rules import CALLS, REUNION_DECAY, REUNION_HOLD_TICKS


class Story:
    def update_reunion(self, inputs):
        if self.reunited:
            return
        if self.reunion_ready() and all(
            "use" in inputs.get(role, {}).get("held", ()) and not self.is_being_frisked(role)
            for role in ROLES
        ):
            self.reunion_hold_ticks += 1
        else:
            self.reunion_hold_ticks = max(0, self.reunion_hold_ticks - REUNION_DECAY)
        if self.reunion_hold_ticks >= REUNION_HOLD_TICKS:
            self.reunited = True
            self.day_start = self.ticks
            self.open_doors.add("Y")
            text = "Courtyard Gate unbolted! Cell block sweep ended — explore the prison to plan your escape."
            self.push_event(text, "good")
            for player in self.players.values():
                player.feedback = text

    def objective(self, role):
        if self.mode == "won":
            return "Escaped together!"
        if self.underground(role):
            return "Norte · terra e escora / Sul · picareta e sensor. Saída a leste."
        if self.schedule in CALLS:
            key = self.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
            if key and self.items[key].get("loan"):
                return "H devolver · escolta recolhe · desviar após entrega +30 suspeita"
            if self.follow_hold[role] and role not in self.follow:
                return f"Acompanhar · {int(200 * self.follow_hold[role] / HZ)}%"
            dest = "refeitório" if self.schedule == "meal_call" else "cela"
            return (
                "Em escolta · movimento cancela"
                if role in self.follow
                else f"Segue para {dest} · mantém E para acompanhar"
            )
        if role in self.absent:
            return (
                "Regressa com o guarda · mantém E"
                if role in self.escorts
                else "Ausência registada · busca no setor"
            )
        if self.reunited and self.schedule == "roll_call":
            return "Contagem · consulta o quadro no centro da praça"
        if self.schedule == "recreation":
            return "Troca de turno · devolve ferramentas e evita os projetores"
        if self.schedule == "meal_time":
            return "Almoço · come ao balcão ou ajuda na cozinha"
        if self.schedule == "lockdown":
            return "Recolher · dorme na cela ou escava em silêncio"
        if self.doors_override:
            return "Debug - all doors open / East yard to shop and quarry"
        if not self.reunited:
            return self.level_one_objective(role)
        if role in self.boat_boarded:
            return f"On board the boat · wait for your partner ({len(self.boat_boarded)}/2)"
        if role in self.tunnel_ready:
            return f"Wait for your partner at the coastal tunnel exit ({len(self.tunnel_ready)}/2)"
        if self.boat_repaired:
            return "Boat repaired! Both board at the dock to escape"
        if self.tunnel_open:
            return "Entrada aberta · ambos descem na cela do Navigator"
        if self.boat_timber_delivered:
            return "Fit the timber plank at the boat and test it at the Dock Lever"
        if self.has_item(role, "boat_timber"):
            return "Carry the Boat Timber to the south dock"
        if self.tunnel_stage > 0:
            return f"Finish the tunnel in the Navigator's cell ({self.tunnel_stage}/{self.tunnel['stages']})"
        for key in self.inventory[role]:
            item = self.items[key]
            if item.get("loan"):
                return (
                    "Devolve a picareta ou desvia-a (+30 suspeita)"
                    if item["delivered"]
                    else "Leva a picareta ao carrinho a nordeste"
                )
        if self.active_dig_tool(role):
            return "Escava no canto da cela do Navigator"
        return "Pedreira e loja a leste · cais a sul · pistas na biblioteca"

    def level_one_objective(self, role):
        navigator = role == NAV
        if self.closed(self.starting_doors[role]):
            return (
                "Act 1 · Open your cell door when the West Officer walks away"
                if navigator
                else "Act 1 · Pick your cell lock: 2 pins, release E in the green zone"
            )
        if not self.panel_repaired:
            wire = self.items["copper_wire"]
            passed = wire["state"] == "pass_through"
            if navigator:
                if passed or wire["holder"] == SMUG:
                    return "Act 2 · Stay hidden while the Smuggler rewires the Gallery Panel"
                if wire["holder"] == NAV:
                    return "Act 2 · Pass the Copper Wire through the central bars"
                if wire["state"] == "stashed":
                    return "Act 2 · Take the Copper Wire from the mattress to the central bars"
                return "Act 2 · Find the Copper Wire in the West Gallery"
            if wire["holder"] == SMUG:
                return "Act 2 · Rewire the Gallery Panel with the Copper Wire"
            if passed:
                return "Act 2 · Take the Copper Wire from the central bars"
            return (
                "Act 2 · The Gallery Panel needs Copper Wire. Meet your partner at the central bars"
            )
        if self.panel != "accepted":
            sent, total = len(self.delivered_symbols), len(self.clue_sequence)
            if navigator:
                if sent < total:
                    return f"Act 2 · Signal your 3 tattoo symbols in order at the bars ({sent}/{total})"
                return "Act 2 · Stay hidden while the Smuggler enters the code"
            if sent < total:
                return f"Act 2 · Read your partner's signals at the central bars ({sent}/{total})"
            return (
                f"Act 2 · Enter the 3 symbols in order at the panel ({self.panel_progress}/{total})"
            )
        if self.reunion_ready():
            return "Act 3 · Both hold E to unbolt the Courtyard Gate"
        if self.near_reunion(role):
            return "Act 3 · Wait for your partner at the Courtyard Gate"
        return "Act 3 · Meet at the Courtyard Gate in the lower corridor"
