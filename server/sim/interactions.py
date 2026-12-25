"""Generic interaction dispatch and modular context prompt providers."""

import math
import random

from . import foundations, minigames, services, stations
from .inventory import MAX_POCKET_ITEMS
from .protocol import HZ, NAV, ROLES, SIGNALS, SMUG, SYMBOLS
from .rules import CALLS, REUNION_HOLD_TICKS, ROUTINE_CYCLE_TICKS, SLOT_ACTIONS
from .vitals import MAX_ENERGY


class Interactions:
    def _act_signal(self, role, action, sight):
        player = self.players[role]
        player.signal_menu = False
        other = SMUG if role == NAV else NAV
        if self.pipe_connected():
            self.pipe_message[other] = ("AGORA", "ESPERA", "GUARDA", "AGORA")[SIGNALS.index(action)]
            self.signal_until[other] = self.ticks + 4 * HZ
            player.feedback = "Sinal enviado pela tubagem"
        elif sight:
            self.players[other].received = action
            if role == NAV and action in SYMBOLS:
                self.delivered_symbols.add(action)
            player.feedback = "Sent " + action
        else:
            player.feedback = "Signal blocked"

    def _act_toggle_signal_menu(self, role):
        player = self.players[role]
        player.signal_menu = not player.signal_menu
        player.feedback = ""
        if role == SMUG and self.panel in ("active", "error"):
            self.panel = "idle"

    def _act_dispatch_table(self, role, action, sight):
        if action == "use":
            self.act_use(role)
        elif action == "drop":
            self.act_drop(role, sight)
        elif action == "cover":
            self.act_cover(role)
        elif action == "map" and role == NAV:
            self.tattoo_open = not self.tattoo_open
        elif action == "signal":
            self._act_toggle_signal_menu(role)
        elif action in SIGNALS and self.players[role].signal_menu:
            self._act_signal(role, action, sight)
        elif action in SYMBOLS and role == SMUG and self.panel in ("active", "error"):
            self.enter_panel_symbol(action)
        elif action == "cycle_slot":
            self.selected_slot[role] = (self.selected_slot[role] + 1) % MAX_POCKET_ITEMS
        elif action == "repair":
            self.repair_tool(role)
        elif action in SLOT_ACTIONS:
            self.selected_slot[role] = SLOT_ACTIONS[action]

    def act(self, role, action, sight):
        if self.schedule in CALLS and action == "repair":
            key = self.inv_sys.find_carried_by_kind(role, "flimsy_pickaxe")
            if key and self.items[key].get("loan"):
                self._rack(role)
                return
        if action == "assist":
            self.assist[role] = not self.assist[role]
            self.players[role].feedback = (
                "F3 · Ajuda ativa" if self.assist[role] else "F3 · Ajuda desligada"
            )
            return
        if self.is_being_frisked(role):
            return
        mg = self.minigames[role]
        if mg is not None:
            if action == "drop":
                self.cancel_minigame(role, "Cancelled")
                return
            if minigames.press(self, role, mg, action) or action == "use":
                return
        if action == "drop" and self.active_dialogue[role]:
            self.active_dialogue[role] = {}
            return
        self._act_dispatch_table(role, action, sight)

    def enter_panel_symbol(self, symbol):
        player = self.players[SMUG]
        total = len(self.clue_sequence)
        if (
            symbol != self.clue_sequence[self.panel_progress]
            or symbol not in self.delivered_symbols
        ):
            self.panel = "error"
            self.panel_progress = 0
            self.panel_entered = []
            player.feedback = (
                "Panel rejected the code · sequence reset! Check the order with your partner"
            )
            self.emit_noise(self.panel_position, 5.5, "panel_error", maskable=True)
            return
        self.panel_progress += 1
        self.panel_entered.append(symbol)
        if self.panel_progress < total:
            self.panel = "active"
            player.feedback = f"Symbol {self.panel_progress}/{total} accepted"
            return
        self.panel = "accepted"
        self.open_doors.update("AB")
        player.feedback = "Code accepted · meet your partner in the lower corridor"
        self.push_event("Gallery gates open! Meet in the lower corridor", "good")

    def act_use(self, role):
        station = self.near_activity(role)
        if station and station["id"] in services.SERVICES:
            services.use(self, role, station["id"], HZ)
            return
        # First matching interaction wins, including refusals (locked door, full bag).
        for attempt in (
            self._use_residence,
            self._use_escape,
            self._use_access,
            self._use_items,
            self._use_storage,
            self._use_distraction,
        ):
            if attempt(role):
                return
        if station and stations.start(self, role, station["id"]):
            return
        # Talk to a nearby inmate. Every other interaction takes priority.
        npc = self.talkable_npc(role)
        if npc:
            self.talk_to(role, npc)

    def _use_residence(self, role):
        player = self.players[role]
        if self.near_bed(role):
            self.sleeping.add(role)
            if self.sleeping == set(ROLES):
                self.day_start -= (
                    ROUTINE_CYCLE_TICKS - (self.ticks - self.day_start) % ROUTINE_CYCLE_TICKS
                )
                for inmate in ROLES:
                    self.energy[inmate] = MAX_ENERGY
                self._schedule_change("roll_call")
                self.push_event("Morning roll call - cells open", "good")
            return True
        if role in self.boat_boarded and self.boat:
            self.boat_boarded.discard(role)
            player.x, player.z = self.boat["hull_station"]
            self._sync_carried_positions(role)
            player.feedback = "Disembarked from boat"
            return True
        if self.near_starting_door(role):
            mark = self.starting_doors[role]
            lp = self.cell_locks.get(mark)
            if lp:
                # The lock rattles on the gallery side of the door, where a guard can hear it.
                x, z = min(self.door_cells[mark], key=lambda cell: math.dist(player.pos, cell))
                self.open_lockpick(role, lp, noise_pos=(x, z + 0.8))
            else:
                self.open_doors.add(self.doors[mark]["id"])
            return True
        return False

    def _use_panel(self, role):
        player = self.players[role]
        other = SMUG if role == NAV else NAV
        if not self.panel_repaired:
            if self.has_item(role, "copper_wire"):
                self.consume_item(role, "copper_wire")
                self.panel_repaired = True
                self.push_event("Smuggler rewired the Gallery Panel with copper wire!", "good")
                player.feedback = (
                    "Panel powered! Get the 3 symbols from your partner at the central bars"
                )
                self.players[
                    other
                ].feedback = "Gallery Panel powered! Signal your 3 tattoo symbols at the bars"
            else:
                player.feedback = (
                    "Panel wiring is severed — needs Copper Wire from West Gallery "
                    "via the central bars"
                )
            return True
        if not player.received:
            player.feedback = "Receive a signal before using the panel"
            return True
        self.panel = "idle" if self.panel == "active" else "active"
        player.signal_menu = False
        player.feedback = ""
        return True

    def _use_manual_door(self, role, mark):
        player = self.players[role]
        if mark == "5":
            player.feedback = "Expedição fechada · saída pelo vestiário"
            return True
        if (
            mark in "8r"
            and self.permits[role] <= self.ticks
            and not self.has_item(role, "service_key")
            and not self.blackout_ticks
            and self.sector_of(role) not in ("security", "director")
        ):
            player.feedback = "Pede autorização na receção"
            return True
        service_ok = (
            self.shift[role] in ("kitchen", "workshop")
            or self.has_item(role, "service_key")
            or self.delivery()
        )
        if mark in "24" and (self.schedule == "meal_time" or not service_ok):
            player.feedback = "Acesso de serviço · cozinha ou oficina"
            return True
        self.open_doors.add(self.doors[mark]["id"])
        player.feedback = ""
        return True

    def _use_access(self, role):
        player = self.players[role]
        if role == SMUG and self.near_panel() and self.panel != "accepted":
            return self._use_panel(role)
        if not self.reunited:
            return False
        lp = self.near_lockpick_door(role)
        if lp:
            if self.has_item(role, lp["required_item"]):
                self.open_lockpick(role, lp)
            else:
                player.feedback = "Locked · bring the Service Key from Security"
            return True
        mark = self.near_access(player.pos)
        if mark == "M" and self.schedule == "meal_time":
            player.feedback = "Mess hall sealed until afternoon"
            return True
        if mark and self.doors[mark]["access"] == "manual" and self.closed(mark):
            return self._use_manual_door(role, mark)
        if name := self.near_inspection(player.pos):
            self.reading[role] = name
            player.feedback = ""
            return True
        return False

    def _use_items(self, role):
        player = self.players[role]
        pt = self.nearest_pass_through(role)
        if pt and pt["item"]:
            item = self.items[pt["item"]]
            if self.can_carry(role, item["category"]):
                pt["item"] = ""
                self.give_item(role, item)
                player.feedback = f"Took {item['name']} from {pt['name']}"
            else:
                player.feedback = "Inventory full"
            return True
        item = self.nearest_world_item(role)
        if item:
            if self.can_carry(role, item["category"]):
                if (
                    self.reunited
                    and item["id"] in ("metal_spoon", "boat_timber")
                    and item["position"] == item["origin"]
                ):
                    self.life.report(self, item["id"], item["origin"], "Falta " + item["name"])
                self.give_item(role, item)
                if item["category"] == "bulky":
                    self.emit_noise(player.pos, 4.2, "pickup_bulky")
                tag = " (concealed)" if self.concealed_item_id(role) == item["id"] else ""
                player.feedback = f"Picked up {item['name']}{tag}"
                self.push_event(f"{role} picked up {item['name']}", "good")
            else:
                player.feedback = "Inventory full"
            return True
        dist = self.nearest_distractor(role)
        if dist:
            if dist["cd_ticks"] > 0:
                player.feedback = f"{dist['name']} cooling down"
                return True
            dist["active_ticks"] = dist["duration_ticks"]
            dist["cd_ticks"] = dist["cooldown_ticks"]
            self.emit_noise(dist["position"], dist["radius"], "distractor", maskable=False)
            player.feedback = f"Triggered {dist['name']} (noise mask active)"
            return True
        return False

    def _stash_item(self, role, stash):
        stashed = self.take_carried_item(role, allow_bulky=False)
        stashed["state"] = "stashed"
        stashed["holder"] = stash["id"]
        stashed["position"] = stash["position"]
        stash["items"].append(stashed["id"])
        self.players[role].feedback = f"Hid {stashed['name']} in {stash['name']} (safe)"

    def _deposit_pass_through(self, role, pt):
        passed = self.take_carried_item(role, allow_bulky=False)
        passed["state"] = "pass_through"
        passed["holder"] = pt["id"]
        passed["position"] = pt["position"]
        pt["item"] = passed["id"]
        self.players[role].feedback = f"Placed {passed['name']} in {pt['name']}"

    def _use_storage(self, role):
        player = self.players[role]
        pt = self.nearest_pass_through(role)
        stash = self.nearest_stash(role)
        if stash and (stash["items"] or self.inventory[role] or not self.talkable_npc(role)):
            if self.inventory[role] and len(stash["items"]) < stash["capacity"]:
                self._stash_item(role, stash)
            elif stash["items"]:
                stashed = self.items[stash["items"][-1]]
                if self.can_carry(role, stashed["category"]):
                    stash["items"].pop()
                    self.give_item(role, stashed)
                    player.feedback = f"Retrieved {stashed['name']}"
                else:
                    player.feedback = "Inventory full"
            else:
                player.feedback = f"{stash['name']} is empty"
            return True
        if pt and not pt["item"] and self.inventory[role]:
            self._deposit_pass_through(role, pt)
            return True
        return False

    def _use_distraction(self, role):
        player = self.players[role]
        brawler = self.near_brawler(role)
        if brawler and self.brawl_active_ticks <= 0 and self.favors[role] >= 1:
            if self.brawl_cd_ticks > 0:
                secs = math.ceil(self.brawl_cd_ticks / HZ)
                player.feedback = f"{brawler.name} is laying low ({secs}s)"
                return True
            self.favors[role] -= 1
            self.start_brawl(f"{role} hired {brawler.name}")
            return True
        if self.near_power_station(role):
            if self.blackout_ticks > 0:
                secs = math.ceil(self.blackout_ticks / HZ)
                player.feedback = f"Power already cut ({secs}s left)"
                return True
            if self.power_cd_ticks > 0:
                secs = math.ceil(self.power_cd_ticks / HZ)
                player.feedback = f"Breakers resetting ({secs}s)"
                return True
            seq = [1, 2, 3]
            random.shuffle(seq)
            self.open_minigame(
                role,
                "power_sabotage",
                "power_station",
                {
                    "sequence": seq,
                    "step": 0,
                    "flipped": [False, False, False],
                    "spark_ticks": 0,
                    "feedback": f"Overload detected! Flip Breaker #{seq[0]} first (keys 1-3)",
                },
            )
            return True
        return False

    def _prompt_priority(self, role):
        if self.underground(role):
            return foundations.prompt(self, role)
        if self.near_bed(role):
            return (
                "Waiting for partner - move to cancel"
                if role in self.sleeping
                else "E   Sleep together  /  Q+E   Mattress"
            )
        if self.is_being_frisked(role):
            return "Hold still · guard frisking"
        if self.minigames[role] is not None:
            return ""
        station = self.near_activity(role)
        if station and station["id"] in services.SERVICES:
            return "E   " + station["name"]
        if role in self.boat_boarded:
            return f"On board boat ({len(self.boat_boarded)}/2) · E or move to disembark"
        if self.near_starting_door(role):
            if self.starting_doors[role] in self.cell_locks:
                return "E   Pick your cell lock (2 pins)"
            return "E   Open cell door"
        if self.near_reunion(role):
            if self.reunion_ready():
                pct = int(100 * self.reunion_hold_ticks / REUNION_HOLD_TICKS)
                return f"Hold E together   Unbolt Courtyard Gate ({pct}%)"
            return "Courtyard Gate · needs both players to unbolt"
        return None

    def _prompt_tunnel(self, role):
        if not self.tunnel:
            return None
        if self.tunnel_open:
            if self.near_tunnel_entry(role):
                if self.tunnel_covered:
                    return "T   Pull rug back to use tunnel"
                return "E   Descer às fundações  ·  T   Cobrir com o tapete"
            if self.near_tunnel_exit(role):
                return (
                    f"E   Voltar às fundações  ·  Saída para a costa ({len(self.tunnel_ready)}/2)"
                )
            return None
        if not self.near_tunnel_entry(role):
            return None
        stages = f"{self.tunnel_stage}/{self.tunnel['stages']}"
        if self.tunnel_covered:
            return f"T   Pull rug back ({stages} hidden)"
        if self.tunnel_digger == role:
            pct = int(self.tunnel_stage_progress * 100)
            pace = "QUIET" if self.tunnel_mode == "quiet" else "FAST · LOUD"
            return f"Digging tunnel ({stages} · {pct}% · {pace})"
        cover_hint = "  ·  T   Cover with rug" if self.tunnel_stage >= 1 else ""
        if self.active_dig_tool(role):
            return f"Hold E   Dig fast  ·  Q+E   Dig quiet ({stages}){cover_hint}"
        return f"Tunnel spot ({stages}) · bring spoon, trowel or pickaxe{cover_hint}"

    def _prompt_boat_and_locks(self, role):
        if self.boat:
            if self.near_boat_hull(role):
                if self.boat_repaired:
                    return f"E   Board repaired boat ({len(self.boat_boarded)}/2)"
                if not self.boat_timber_delivered:
                    if self.has_item(role, self.boat["required_item"]):
                        return "E   Deliver Boat Timber to dock (safe checkpoint)"
                    return "Boat damaged · bring Boat Timber from Storage"
                return f"E   Align timber plank (Slot {self.boat_slot or '-'})"
            if self.near_boat_test(role) and self.boat_timber_delivered and not self.boat_repaired:
                return f"Pressão {self.boat_target_slot} · avisa o parceiro e testa com E"
        if self.reunited:
            lp = self.near_lockpick_door(role)
            if lp:
                name = self.doors[lp["door_mark"]]["name"]
                if self.has_item(role, lp["required_item"]):
                    return f"E   Pick lock on {name} (Service Key)"
                return f"{name} · Locked (needs Service Key)"
        if role == SMUG and self.near_panel() and self.panel != "accepted":
            if not self.panel_repaired:
                if self.has_item(role, "copper_wire"):
                    return "E   Rewire panel with Copper Wire"
                return "Panel wiring severed · needs Copper Wire from West Gallery"
            step = f"{self.panel_progress}/{len(self.clue_sequence)}"
            if self.panel in ("active", "error"):
                return f"Enter symbol 1 / 2 / 3 ({step})"
            return f"E   Open panel ({step})"
        return None

    def _prompt_items_and_storage(self, role):
        pt = self.nearest_pass_through(role)
        if pt and pt["item"]:
            return f"E   Take {self.items[pt['item']]['name']} ({pt['name']})"
        item = self.nearest_world_item(role)
        if item:
            return f"E   Pick up {item['name']} ({item['category']})"
        dist = self.nearest_distractor(role)
        if dist:
            if dist["cd_ticks"] > 0:
                return f"{dist['name']} cooling ({math.ceil(dist['cd_ticks'] / HZ)}s)"
            return f"E   Trigger {dist['name']} (noise mask)"
        stash = self.nearest_stash(role)
        if stash:
            if self.inventory[role] and len(stash["items"]) < stash["capacity"]:
                return f"E   Hide item in {stash['name']}"
            if stash["items"]:
                return f"E   Retrieve from {stash['name']}"
        if pt and not pt["item"] and self.inventory[role]:
            other = SMUG if role == NAV else NAV
            idx = min(self.selected_slot[role], len(self.inventory[role]) - 1)
            item = self.items[self.inventory[role][idx]]
            status = "livre" if self.can_carry(other, item["category"]) else "cheio"
            return f"E   {item['name']} → {pt['name']} · {other} {status}"
        return None

    def _prompt_stations_and_fallback(self, role):
        if self.near_power_station(role):
            if self.blackout_ticks > 0:
                return f"BLACKOUT ACTIVE ({math.ceil(self.blackout_ticks / HZ)}s)"
            if self.power_cd_ticks > 0:
                return f"Power breakers resetting ({math.ceil(self.power_cd_ticks / HZ)}s)"
            return "E   Sabotage Power Station (25s Blackout · 2.5D)"
        brawler = self.near_brawler(role)
        if brawler and self.brawl_active_ticks <= 0 and self.favors[role] >= 1:
            if self.brawl_cd_ticks > 0:
                return f"{brawler.name} laying low ({math.ceil(self.brawl_cd_ticks / HZ)}s)"
            return f"E   Hire {brawler.name} to start Canteen Brawl (1 Favor)"
        act_station = self.near_activity(role)
        if act_station:
            return stations.prompt(self, role, act_station)
        if self.reunited:
            pos = self.players[role].pos
            mark = self.near_access(pos)
            if self.near_inspection(pos) or (
                self.closed(mark) and self.doors[mark]["access"] == "manual"
            ):
                return ""
        for key in self.inventory[role]:
            item = self.items[key]
            if item.get("loan"):
                return (
                    "Leaving with the pickaxe counts as theft (+30 heat)"
                    if item["delivered"]
                    else "Deliver a load of stone before leaving"
                )
        npc = self.talkable_npc(role)
        return f"E   Talk to {npc.name}" if npc else ""

    def context_prompt(self, role, _phase):
        for provider in (
            self._prompt_priority,
            self._prompt_tunnel,
            self._prompt_boat_and_locks,
            self._prompt_items_and_storage,
            self._prompt_stations_and_fallback,
        ):
            result = provider(role)
            if result is not None:
                return result
        return ""
