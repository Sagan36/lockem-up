import math
import unittest
from copy import deepcopy

from server.cell_block import MEAL_START, ROUTINE_PHASES, ROUTINE_CYCLE_TICKS, CROUCH_VISION_FACTOR, DIALOGUE, SIGNAL_RANGE, CellBlockSession, load_map, validate_map
from server.session import HZ, NAV, ROLES, SMUG, SYMBOLS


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


class CellBlockTests(unittest.TestCase):
    def test_host_can_toggle_patrols_for_both_roles(self):
        game = CellBlockSession()
        count = len(game.guards)
        toggle = {"press": ["toggle_guards"]}
        game.tick({SMUG: toggle})
        self.assertEqual(len(game.guards), count)
        game.tick({NAV: toggle})
        for role in ROLES:
            self.assertTrue(game.view(role)["guards_disabled"])
            self.assertFalse(game.view(role)["guards"])
            self.assertFalse(game.voice_guard_risk(role))
        game.tick({NAV: toggle})
        self.assertEqual(len(game.guards), count)
        self.assertFalse(game.guards_disabled)

    def test_debug_doors_are_reversible_and_independent(self):
        game = CellBlockSession()
        game.reunited = True
        game.open_doors.update("nsABY")
        game.ticks = MEAL_START * HZ - 1
        toggle = {"press": ["toggle_doors"]}
        game.tick({SMUG: toggle})
        self.assertTrue(game.closed("h"))
        game.tick({NAV: toggle})
        self.assertTrue(game.guards)
        self.assertFalse(any(game.closed(mark) for mark in game.doors))
        self.assertTrue(game.view(SMUG)["doors_override"])
        self.assertTrue(game.can_stand(9.5, 6.5))
        game.tick({NAV: toggle})
        self.assertTrue(game.closed("h"))
        self.assertTrue(game.closed("S"))
        self.assertFalse(game.can_stand(9.5, 6.5))
        self.assertFalse(game.closed("Y"))

    def test_quarry_pay_shop_theft_and_digging(self):
        game = CellBlockSession()
        game.reunited = True
        ignore_players(game)

        def visit(station):
            place(game, NAV, *game.activities[station]["position"])
            game.tick({NAV: {"press": ["use"]}})

        visit("mining")
        self.assertIsNone(game.minigames[NAV])
        visit("tool_rack")
        key = game.active_dig_tool(NAV)
        self.assertTrue(game.items[key]["loan"])
        self.assertFalse(game.has_frisk_contraband(NAV))
        visit("mining")
        game.tick({NAV: {"press": list(SYMBOLS)}})
        self.assertEqual(game.minigames[NAV]["step"], 0)
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.minigames[NAV]["misses"], 1)
        self.finish_work(game)
        self.assertEqual(game.items[key]["durability"], 80)
        self.assertEqual(game.money[NAV], 18)
        visit("shop")
        self.assertTrue(game.items[key]["contraband"])
        self.assertGreater(game.personal_heat[NAV], 0)
        self.assertEqual(len(game.minigame_view(NAV)["stock"]), 4)
        game.tick({NAV: {"press": ["NOW"]}})
        self.assertEqual(game.money[NAV], 18)
        game.tick({NAV: {"press": ["Triangle", "drop"]}})
        self.assertTrue(game.has_item(NAV, "duct_tape"))
        self.assertEqual(game.money[NAV], 0)
        visit("tool_rack")
        self.assertEqual(game.active_dig_tool(NAV), "flimsy_pickaxe")
        self.assertGreater(game.personal_heat[NAV], 0)
        visit("tool_rack")
        self.assertEqual(len(game.inventory[NAV]), 2)
        place(game, NAV, *game.tunnel["entry"])
        game.tick({NAV: {"held": ["use"]}})
        self.assertGreater(game.tunnel_stage_progress, 0)

    def test_tool_checked_during_work_and_reclaimed_by_escort(self):
        game = CellBlockSession()
        game.reunited = True
        game.open_doors.update("nsABY")
        ignore_players(game)
        place(game, NAV, *game.activities["tool_rack"]["position"])
        game.tick({NAV: {"press": ["use"]}})
        key = game.active_dig_tool(NAV)
        place(game, NAV, *game.activities["mining"]["position"])
        game.tick({NAV: {"press": ["use"]}})
        game.items[key]["durability"] = 4
        game.tick({})
        self.assertIsNone(game.minigames[NAV])
        self.assertEqual(game.money[NAV], 0)
        game.items[key]["durability"] = 85
        game.tick({NAV: {"press": ["use"]}})
        self.finish_work(game)
        self.assertTrue(game.items[key]["delivered"])
        game.ticks = (MEAL_START - 35) * HZ - 1
        game.tick({})
        self.assertTrue(game.active_dig_tool(NAV))
        game.tick({NAV: {"press": ["repair"]}})
        self.assertFalse(game.active_dig_tool(NAV))
        self.assertEqual(game.personal_heat[NAV], 0)

    def test_mining_failure_and_automatic_loan_recovery(self):
        game = CellBlockSession()
        game.reunited = True
        ignore_players(game)
        place(game, NAV, *game.activities["tool_rack"]["position"])
        game.tick({NAV: {"press": ["use"]}})
        place(game, NAV, *game.activities["mining"]["position"])
        game.tick({NAV: {"press": ["use"]}})
        for _ in range(3):
            game.tick({NAV: {"press": ["use", "use"]}})
            for _ in range(20):
                game.tick({})
        self.assertIsNone(game.minigames[NAV])
        self.assertEqual(game.money[NAV], 0)
        self.assertLess(game.energy[NAV], 100)
        place(game, NAV, *game.activities["shop"]["position"])
        game.tick({})
        self.assertFalse(game.active_dig_tool(NAV))
        self.assertEqual(game.personal_heat[NAV], 0)

    def test_escort_closure_and_sleep_vote(self):
        game = CellBlockSession()
        game.reunited = True
        game.open_doors.update("nsABY")
        place(game, NAV, *game.activities["mining"]["position"])
        game.ticks = (MEAL_START - 35) * HZ - 1
        game.tick({})
        self.assertEqual(len(game.escorts), 2)
        self.assertNotIn(NAV, game.follow)
        for _ in range(20 * HZ):
            game.tick({r: {"held": ["use"]} for r in ROLES})
        for role in ROLES:
            self.assertEqual(game.tile_at(game.players[role].pos), "f")
        self.assertEqual(game.schedule, "meal_time")
        self.assertTrue(all(game.closed(m) for m in "hM27"))
        game.ticks += 75 * HZ
        game.tick({})
        self.assertFalse(game.closed("h"))
        self.assertTrue(game.closed("M"))
        game.ticks = ROUTINE_CYCLE_TICKS - 160 * HZ - 1
        game.day_start = 0
        for role in ROLES:
            place(game, role, *game.spawns[role])
        game.tick({})
        self.assertTrue(game.closed("n") and game.closed("s"))
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.schedule, "lockdown")
        game.tick({SMUG: {"press": ["use"]}})
        self.assertEqual(game.schedule, "roll_call")
        self.assertFalse(game.closed("n") or game.closed("s"))
        self.assertEqual(game.prison_clock(), "07:00")

    def finish_work(self, game):
        for _ in range(12 * HZ):
            mg = game.minigame_view(NAV)
            if not mg:
                return
            if mg["kind"] == "choice":
                game.tick({NAV: {"press": ["drop"]}})
                return
            frame = {}
            if mg["station"] == "harvest" and mg["bed"] != mg["valve"]:
                frame["press"] = ["Triangle" if not mg["bed"] else "Circle"]
            if mg["station"] == "workshop" and mg["cursor"] == 0 and mg["heat"] > .15:
                game.tick({})
                continue
            distance = abs(mg["cursor"] - mg["center"])
            if mg["mode"] == "strike":
                if min(distance, 1 - distance) < 0.02 and not mg["cooldown"]:
                    frame["press"] = ["use"]
            elif mg["cursor"] < mg["center"] and not mg["cooldown"]:
                frame["held"] = ["use"]
            game.tick({NAV: frame})
        self.fail("Work did not finish in time")

    def test_loan_return_and_missing_tools(self):
        game = CellBlockSession()
        game.reunited = True
        ignore_players(game)
        for aid in ("mining", "gardening", "harvest"):
            place(game, NAV, *game.activities[aid]["position"])
            game.tick({NAV: {"press": ["use"]}})
            self.assertIsNone(game.minigames[NAV])
        place(game, NAV, *game.activities["tool_rack"]["position"])
        game.tick({NAV: {"press": ["use"]}})
        game.tick({NAV: {"press": ["drop"]}})
        self.assertTrue(game.active_dig_tool(NAV))
        game.tick({NAV: {"press": ["use"]}})
        self.assertFalse(game.inventory[NAV])
        self.assertEqual(game.personal_heat[NAV], 0)
        place(game, NAV, *game.activities["workshop"]["position"])
        game.energy[NAV] = 0
        game.tick({NAV: {"press": ["use"]}})
        self.assertIsNone(game.minigames[NAV])

    def test_workstations_pay_only_completed_tasks_and_quota(self):
        for job_id, job in CellBlockSession().catalog["jobs"].items():
            game = CellBlockSession()
            game.reunited = True
            ignore_players(game)
            place(game, NAV, *game.activities[job_id]["position"])
            if "tool" in job:
                game.inv_sys.spawn_crafted_item(NAV, job["tool"], game.players[NAV].pos)
            for _ in range(job["quota"]):
                game.tick({NAV: {"press": ["use"]}})
                self.finish_work(game)
                self.assertIsNone(game.minigames[NAV])
            self.assertEqual(game.vitals_sys.money[NAV], job["quota"] * job["pay_per_task"] + job["bonus"])
            self.assertEqual(game.vitals_sys.money[SMUG], 0)
            game.tick({NAV: {"press": ["use"]}})
            game.tick({NAV: {"held": ["left"]}})
            self.assertIsNone(game.minigames[NAV])


    def test_cells_block_signals_even_with_top_down_visibility(self):
        game = CellBlockSession()
        game.open_doors.add("n")
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 3.5, 5.5
        s.x, s.z = 3.5, 7.5
        self.assertTrue(game.can_see(n.pos, s.pos))
        for role in ROLES:
            self.assertNotIn("partner", game.view(role))
            self.assertFalse(game.view(role)["partner_in_sight"])
        game.tick({NAV: {"press": ["signal", game.clue]}})
        self.assertFalse(s.received)
        self.assertFalse(game.delivered_symbols)
        n.z = 7.4
        self.assertTrue(game.partner_visible())
        self.assertEqual(game.view(NAV)["partner"], s.pos)

    def test_signals_reach_across_the_bars_but_not_to_the_panel(self):
        game = CellBlockSession()
        ignore_players(game)
        n, s = game.players[NAV], game.players[SMUG]
        place(game, NAV, 17.5, 10.5)
        place(game, SMUG, 23.5, 10.5)
        self.assertTrue(game.can_see(n.pos, s.pos))
        self.assertGreater(math.dist(n.pos, s.pos), SIGNAL_RANGE)
        game.tick({NAV: {"press": ["signal", game.clue]}})
        self.assertEqual(s.received, "")
        self.assertEqual(n.feedback, "Signal blocked")
        self.assertFalse(game.view(NAV)["partner_in_sight"])
        self.assertNotIn("partner", game.view(NAV))

        place(game, SMUG, 19.5, 10.5)
        game.tick({NAV: {"press": ["signal", game.clue]}})
        self.assertEqual(s.received, game.clue)
        self.assertEqual(game.delivered_symbols, {game.clue})
        self.assertTrue(game.view(SMUG)["partner_in_sight"])
        self.assertIn("partner", game.view(SMUG))

    def test_partner_stays_visible_at_distance_only_after_reunion(self):
        game = CellBlockSession()
        place(game, NAV, 4.5, 16.0)
        place(game, SMUG, 12.5, 16.0)
        self.assertNotIn("partner", game.view(NAV))
        game.reunited = True
        self.assertIn("partner", game.view(NAV))
        self.assertFalse(game.view(NAV)["partner_in_sight"])
        place(game, SMUG, 12.5, 19.5)
        self.assertNotIn("partner", game.view(NAV))

    def test_panel_rejects_a_correct_symbol_that_was_never_signalled(self):
        game = CellBlockSession()
        ignore_players(game)
        game.panel_repaired = True
        place(game, SMUG, 23.5, 10.5)
        game.players[SMUG].received = "NOW"
        game.tick({SMUG: {"press": ["use", game.clue]}})
        self.assertEqual(game.panel, "error")
        self.assertEqual(game.panel_progress, 0)
        self.assertNotIn("A", game.open_doors)

    def test_courtyard_gate_needs_both_players_holding_and_stays_open(self):
        game = CellBlockSession()
        ignore_players(game)
        both = {role: {"held": ["use"]} for role in ROLES}
        place(game, NAV, 17.5, 16.5)
        place(game, SMUG, 10.5, 15.5)
        self.assertFalse(game.can_stand(17.5, 17.5))

        # Being in the corridor is not enough, and neither is holding from afar.
        for _ in range(100):
            game.tick(both)
        self.assertFalse(game.view(NAV)["hud"]["reunion_ready"])
        self.assertNotIn("Y", game.view(NAV)["doors"])

        # Side by side, one player alone cannot move the bolt.
        place(game, SMUG, 18.5, 15.5)
        for _ in range(100):
            game.tick({NAV: {"held": ["use"]}})
        self.assertTrue(game.view(NAV)["hud"]["reunion_ready"])
        self.assertEqual(game.view(NAV)["hud"]["reunion_hold"], 0.0)

        # Letting go early loses the progress.
        for _ in range(60):
            game.tick(both)
        self.assertAlmostEqual(game.view(SMUG)["hud"]["reunion_hold"], 60 / 72, places=2)
        for _ in range(12):
            game.tick({SMUG: {"held": ["use"]}})
        self.assertEqual(game.view(SMUG)["hud"]["reunion_hold"], 0.0)

        for _ in range(71):
            game.tick(both)
        self.assertFalse(game.reunited)
        game.tick(both)
        self.assertTrue(game.reunited)
        self.assertTrue(game.can_stand(17.5, 17.5))
        self.assertTrue(any("Courtyard Gate unbolted" in event["text"] for event in game.view(NAV)["events"]))
        place(game, NAV, 17.5, 19.5)
        game.tick({})
        self.assertEqual(game.view(NAV)["sector"], "courtyard")
        self.assertEqual(game.view(SMUG)["sector"], "corridor")
        self.assertIn("Y", game.view(SMUG)["doors"])

    def test_courtyard_cover_blocks_signals_with_top_down_visibility(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 18.5, 19.5
        s.x, s.z = 18.5, 23.5
        self.assertFalse(game.can_stand(18.5, 21.5))
        for role in (NAV, SMUG):
            self.assertFalse(game.view(role)["partner_in_sight"])
            self.assertNotIn("partner", game.view(role))
        game.tick({NAV: {"press": ["signal", "NOW"]}})
        self.assertFalse(s.received)
        n.x, s.x = 16.5, 16.5
        game.tick({NAV: {"press": ["signal", "NOW"]}})
        self.assertEqual(s.received, "NOW")

    def test_mess_hall_doorway_connects_both_sectors(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 17.5, 28.5
        s.x, s.z = 18.5, 28.5

        for _ in range(25):
            game.tick({NAV: {"held": ["down"]}})
        self.assertEqual(game.view(NAV)["sector"], "mess_hall")
        self.assertEqual(game.view(SMUG)["sector"], "courtyard")
        game.tick({NAV: {"press": ["signal", "NOW"]}})
        self.assertEqual(s.received, "NOW")

        for _ in range(25):
            game.tick({NAV: {"held": ["up"]}})
        self.assertEqual(game.view(NAV)["sector"], "courtyard")

    def test_mess_hall_furniture_blocks_movement_but_allows_sight(self):
        game = CellBlockSession()
        self.assertFalse(game.can_stand(12.5, 32.5))
        self.assertFalse(game.can_stand(18.5, 36.5))
        self.assertTrue(game.can_stand(18.5, 32.5))
        self.assertTrue(game.can_see((11.5, 32.5), (16.5, 32.5)))
        self.assertFalse(game.can_stand(10.5, 30.5))

    def test_manual_door_opens_both_ways_and_only_in_its_room(self):
        game, other_room = CellBlockSession(), CellBlockSession()
        game.reunited = True
        game.players[NAV].x, game.players[NAV].z = 17.5, 37.5
        game.players[SMUG].x, game.players[SMUG].z = 17.5, 39.5
        self.assertFalse(game.can_stand(17.5, 38.5))
        self.assertFalse(game.partner_visible())
        self.assertEqual(game.view(NAV)["hud"]["access"], "maintenance_door")
        game.tick({NAV: {"press": ["use"]}, SMUG: {"press": ["use"]}})
        self.assertTrue(game.can_stand(17.5, 38.5))
        self.assertTrue(game.partner_visible())
        self.assertFalse(other_room.can_stand(17.5, 38.5))
        game.tick({SMUG: {"press": ["use"]}})
        self.assertIn("maintenance_door", game.view(SMUG)["doors"])

    def test_restricted_shortcut_and_coastal_water_block_passage(self):
        game = CellBlockSession()
        game.reunited = True
        game.players[NAV].x, game.players[NAV].z = 9.5, 39.5
        self.assertEqual(game.view(NAV)["hud"]["access"], "library_shortcut")
        game.tick({NAV: {"press": ["use"]}})
        self.assertNotIn("library_shortcut", game.view(NAV)["doors"])
        self.assertFalse(game.can_stand(10.5, 39.5))
        self.assertFalse(game.can_see((9.5, 39.5), (11.5, 39.5)))
        self.assertFalse(game.can_stand(20.5, 62.5))
        self.assertTrue(game.can_stand(22.5, 62.5))

    def test_map_validation_detects_disconnected_dock(self):
        data = deepcopy(load_map())
        data["layout"][60] = data["layout"][60].replace("w", "#")
        with self.assertRaisesRegex(ValueError, "disconnected sector dock"):
            validate_map(data)

    def test_reading_is_private_and_closes_out_of_reach(self):
        game = CellBlockSession()
        game.reunited = True
        for player in game.players.values():
            player.x, player.z = 5.5, 36.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.view(NAV)["hud"]["inspection"], "library_note")
        self.assertTrue(game.view(NAV)["hud"]["reading"])
        self.assertFalse(game.view(SMUG)["hud"]["reading"])
        for _ in range(25):
            game.tick({NAV: {"held": ["up"]}})
        self.assertNotIn("inspection", game.view(NAV)["hud"])
        self.assertNotIn(NAV, game.reading)

    def test_asymmetric_roles_false_pocket_and_patrol_read(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        s.x, s.z = 14.5, 33.5
        game.tick({SMUG: {"press": ["use"]}})
        self.assertIn("metal_spoon", game.inventory[SMUG])
        self.assertEqual(game.concealed_item_id(SMUG), "metal_spoon")
        self.assertFalse(game.has_visible_contraband(SMUG))
        self.assertTrue(game.has_frisk_contraband(SMUG))

        n.x, n.z = 15.2, 33.5
        game.tick({SMUG: {"press": ["drop"]}})
        self.assertIn("metal_spoon", game.inventory[NAV])
        self.assertTrue(game.has_visible_contraband(NAV))

        n.x, n.z = 14.5, 20.5
        s.x, s.z = 15.5, 20.5
        for _ in range(40):
            game.tick({NAV: {"held": ["focus"]}, SMUG: {"held": ["focus"]}})
        nav_guards = game.view(NAV)["guards"]
        smug_guards = game.view(SMUG)["guards"]
        self.assertIn("courtyard_patrol", nav_guards)
        self.assertIn("patrol_preview", nav_guards["courtyard_patrol"])
        self.assertNotIn("patrol_preview", smug_guards["courtyard_patrol"])

    def test_bulky_speed_penalty_and_pass_through_hatch(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 31.0, 43.5
        start_x = n.x
        for _ in range(10):
            game.tick({NAV: {"held": ["right"]}})
        normal_dx = n.x - start_x

        n.x, n.z = 32.5, 43.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.bulky[NAV], "boat_timber")
        bulky_start = n.x
        for _ in range(10):
            game.tick({NAV: {"held": ["left"]}})
        bulky_dx = bulky_start - n.x
        self.assertLess(bulky_dx, normal_dx * 0.75)

        s.x, s.z = 14.5, 33.5
        game.tick({SMUG: {"press": ["use"]}})
        s.x, s.z = 19.5, 10.5
        game.tick({SMUG: {"press": ["use"]}})
        self.assertEqual(game.pass_throughs["gallery_bars"]["item"], "metal_spoon")
        n.x, n.z = 17.5, 10.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertIn("metal_spoon", game.inventory[NAV])
        self.assertEqual(game.pass_throughs["gallery_bars"]["item"], "")

    def test_routine_phases_and_sector_access(self):
        game = CellBlockSession()
        n = game.players[NAV]
        n.x, n.z = 13.5, 33.5
        self.assertEqual(game.routine_state()[0], "free_time")
        self.assertEqual(game.sector_access(NAV), "allowed")

        game.reunited = True
        game.ticks = ROUTINE_CYCLE_TICKS - ROUTINE_PHASES[-1][1] * HZ
        self.assertEqual(game.routine_state()[0], "lockdown")
        self.assertEqual(game.sector_access(NAV), "restricted")
        n.x, n.z = 3.5, 3.5
        self.assertEqual(game.sector_access(NAV), "allowed")

    def test_guard_frisk_and_stash_preserved_after_capture(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        game.reunited = True
        game.open_doors.update("nsABY")

        n.x, n.z = 14.5, 33.5
        game.tick({NAV: {"press": ["use"]}})
        n.x, n.z = 3.5, 3.3
        game.tick({NAV: {"press": ["use"]}})
        self.assertIn("metal_spoon", game.stashes["nav_mattress"]["items"])

        guard = game.guards[0]
        s.x, s.z = guard.x + 0.5, guard.z
        guard.state = "frisking"
        guard.frisk_role = SMUG
        guard.frisk_ticks = 2
        game.tick({})
        game.tick({})
        self.assertEqual(game.captures, 0)
        self.assertIn("clean", s.feedback.lower())

        s.x, s.z = 32.5, 43.5
        game.tick({SMUG: {"press": ["use"]}})
        self.assertEqual(game.bulky[SMUG], "boat_timber")
        game.capture("bulky contraband")
        self.assertEqual(game.captures, 1)
        self.assertEqual(game.bulky[SMUG], "")
        self.assertEqual(game.items["boat_timber"]["state"], "world")
        self.assertEqual(game.items["boat_timber"]["position"], game.items["boat_timber"]["origin"])
        self.assertEqual(game.items["metal_spoon"]["state"], "stashed")
        self.assertIn("metal_spoon", game.stashes["nav_mattress"]["items"])

    def test_acoustics_distractor_and_sound_masking(self):
        game = CellBlockSession()
        s = game.players[SMUG]
        game.ticks = int(10 * 60)
        game.emit_noise((13.5, 31.5), 6.0, "test_loud")
        self.assertFalse(game.noises[-1]["masked"])
        self.assertAlmostEqual(game.noises[-1]["radius"], 6.0)

        s.x, s.z = game.distractors["tray_rack"]["position"]
        game.tick({SMUG: {"press": ["use"]}})
        self.assertGreater(game.distractors["tray_rack"]["active_ticks"], 0)
        mess_guard = next(g for g in game.guards if g.id == "mess_patrol")
        self.assertEqual(mess_guard.state, "investigating")

        game.emit_noise((22.5, 34.5), 6.0, "test_masked")
        self.assertTrue(game.noises[-1]["masked"])
        self.assertLess(game.noises[-1]["radius"], 3.0)

    def test_tunnel_digging_paces_pause_and_capture_preservation(self):
        game = CellBlockSession()
        n = game.players[NAV]
        n.x, n.z = game.tunnel["entry"]

        # Without the spoon, holding use makes zero digging progress.
        for _ in range(20):
            game.tick({NAV: {"held": ["use"]}})
        self.assertEqual(game.tunnel_stage, 0)
        self.assertEqual(game.tunnel_stage_progress, 0.0)

        # Pick up Metal Spoon and return to dig spot.
        n.x, n.z = 14.5, 33.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertIn("metal_spoon", game.inventory[NAV])
        n.x, n.z = game.tunnel["entry"]

        # Quiet dig (Q+E) emits small noise and advances slower than fast dig (E).
        for _ in range(30):
            game.tick({NAV: {"held": ["use", "crouch"]}})
        quiet_progress = game.tunnel_stage_progress
        self.assertGreater(quiet_progress, 0.0)
        self.assertTrue(any(noise["kind"] == "dig_quiet" and noise["radius"] <= 2.25 for noise in game.noises))

        # Releasing use preserves partial progress.
        game.tick({})
        self.assertAlmostEqual(game.tunnel_stage_progress, quiet_progress)

        # Fast dig (E standing) advances faster and emits louder noise.
        game.noises.clear()
        game.tunnel_noise_cd = 0
        for _ in range(30):
            game.tick({NAV: {"held": ["use"]}})
        fast_delta = game.tunnel_stage_progress - quiet_progress
        self.assertGreater(fast_delta, quiet_progress * 1.5)
        self.assertTrue(any(noise["kind"] == "dig_fast" and noise["radius"] >= 6.0 for noise in game.noises))

        # Complete stage 1, start stage 2, then suffer capture: stage 1 stays saved, partial stage 2 resets.
        for _ in range(180):
            game.tick({NAV: {"held": ["use"]}})
            if game.tunnel_stage >= 1:
                break
        self.assertEqual(game.tunnel_stage, 1)
        for _ in range(25):
            game.tick({NAV: {"held": ["use"]}})
        self.assertGreater(game.tunnel_stage_progress, 0.0)
        game.capture("test")
        self.assertEqual(game.tunnel_stage, 1)
        self.assertEqual(game.tunnel_stage_progress, 0.0)

    def test_tunnel_completion_joint_escape_and_restart(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        game.reunited = True
        game.open_doors.update("nsABY")

        # Give spoon to Navigator and dig all 3 stages to open the tunnel.
        n.x, n.z = 14.5, 33.5
        game.tick({NAV: {"press": ["use"]}})
        n.x, n.z = game.tunnel["entry"]
        for _ in range(700):
            game.tick({NAV: {"held": ["use"]}})
            if game.tunnel_open:
                break
        self.assertTrue(game.tunnel_open)
        self.assertIn("metal_spoon", game.inventory[NAV])
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(n.pos, game.lower["lower_entry"])
        self.assertEqual(game.view(NAV)["layer"], -1)
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(n.pos, game.tunnel["entry"])
        game.inv_sys.spawn_crafted_item(NAV, "timber_brace", n.pos)
        for x in (45,48,50,53):
            place(game, NAV, x-.5, 53.5)
            self.assertFalse(game.can_stand(x+.5,53.5))
            for _ in range(2*HZ):
                game.tick({NAV: {"held": ["use"]}})
            self.assertTrue(game.can_stand(x+.5,53.5))
        self.assertIn((50,53), game.underground_sys.braces)
        place(game, NAV, *game.lower["lower_exit"])
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(n.pos, game.tunnel["exit"])
        self.assertEqual(game.tunnel_ready, [NAV])
        place(game, SMUG, *game.lower["lower_exit"])
        game.tick({SMUG: {"press": ["use"]}})
        self.assertEqual(game.mode, "won")
        self.assertEqual(game.victory["route"], "tunnel")
        self.assertEqual(game.view(NAV)["mode"], "won")

        # Shared restart resets everything cleanly.
        game.tick({"menu": "restart"})
        self.assertEqual(game.mode, "play")
        self.assertEqual(game.victory, {})
        self.assertEqual(game.tunnel_stage, 0)
        self.assertFalse(game.tunnel_open)
        self.assertEqual(game.items["metal_spoon"]["state"], "world")

    def test_lockpicking_pin_pressure_cancel_slip_and_unlock(self):
        game = CellBlockSession()
        n = game.players[NAV]
        game.reunited = True

        # Without Service Key, cannot open lockpick minigame on Library Shortcut (J).
        n.x, n.z = 9.5, 39.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertIsNone(game.minigames[NAV])
        self.assertNotIn("library_shortcut", game.open_doors)

        # Pick up Service Key in Security and open lockpick minigame.
        n.x, n.z = 31.5, 33.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertIn("service_key", game.inventory[NAV])
        n.x, n.z = 9.5, 39.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertIsNotNone(game.minigames[NAV])
        self.assertEqual(game.minigames[NAV]["kind"], "lockpick")

        # Moving cancels cleanly and keeps the Service Key.
        game.tick({NAV: {"held": ["left"]}})
        self.assertIsNone(game.minigames[NAV])
        self.assertIn("service_key", game.inventory[NAV])

        # Re-open, slip once (noise emitted), then set all 3 pins via hold+release E.
        n.x, n.z = 9.5, 39.5
        game.tick({NAV: {"press": ["use"]}})
        game.tick({NAV: {"press": ["Triangle"]}})  # height 0.0 -> guaranteed slip
        self.assertTrue(any(noise["kind"] == "lockpick_slip" for noise in game.noises))
        for _ in range(3):
            mg = game.minigames[NAV]
            target = mg["targets"][mg["pin"]]
            for _ in range(120):
                game.tick({NAV: {"held": ["use"]}})
                if abs(mg["height"] - target) <= 0.08:
                    break
            game.tick({})  # Release E inside green sweet spot!
        self.assertIsNone(game.minigames[NAV])
        self.assertIn("library_shortcut", game.open_doors)
        self.assertIn("service_key", game.inventory[NAV])

    def test_boat_route_delivery_coop_repair_and_joint_boarding(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        game.reunited = True
        game.open_doors.update("nsABY")

        # Deliver Boat Timber to dock hull station (safe checkpoint across captures).
        n.x, n.z = 32.5, 43.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.bulky[NAV], "boat_timber")
        n.x, n.z = game.boat["hull_station"]
        game.tick({NAV: {"press": ["use"]}})
        self.assertTrue(game.boat_timber_delivered)
        self.assertEqual(game.items["boat_timber"]["state"], "used")
        game.capture("test")
        self.assertTrue(game.boat_timber_delivered)

        # Cooperative repair: Navigator aligns plank in wrong slot, Smuggler pulls Dock Test Lever.
        n.x, n.z = game.boat["hull_station"]
        s.x, s.z = game.boat["test_station"]
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.minigames[NAV]["kind"], "boat_hull")
        wrong_slot = 1 if game.boat_target_slot != 1 else 2
        slot_keys = ["Triangle", "Circle", "Square"]
        game.tick({NAV: {"press": [slot_keys[wrong_slot - 1]]}})
        game.tick({SMUG: {"press": ["use"]}})
        self.assertFalse(game.boat_repaired)
        self.assertIn(game.boat_test_result, ("too_bow", "too_stern"))

        # Adjust to target slot and test -> repaired!
        game.tick({NAV: {"press": [slot_keys[game.boat_target_slot - 1]]}})
        game.tick({SMUG: {"press": ["use"]}})
        self.assertFalse(game.boat_repaired)
        for _ in range(4 * HZ):
            pressure = game.minigames[SMUG]["pressure"]
            game.tick({NAV: {"held":["use"]}, SMUG: {"held":["use"] if pressure < .6 else []}})
            if game.boat_repaired:
                break
        self.assertTrue(game.boat_repaired)
        self.assertIsNone(game.minigames[NAV])

        # Joint boarding: 1st player waits (can disembark), 2nd player triggers boat victory!
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.boat_boarded, {NAV})
        self.assertEqual(game.mode, "play")
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.boat_boarded, set())
        s.x, s.z = game.boat["hull_station"]
        game.tick({NAV: {"press": ["use"]}, SMUG: {"press": ["use"]}})
        self.assertEqual(game.mode, "won")
        self.assertEqual(game.victory["route"], "boat")

    def test_tunnel_rug_cover_hides_from_guard_and_shared_pause(self):
        game = CellBlockSession()
        n = game.players[NAV]
        game.tunnel_stage = 1
        n.x, n.z = game.tunnel["entry"]
        guard = game.guards[0]
        guard.x, guard.z = 3.8, 4.8
        guard.face(*game.tunnel["entry"])

        # Uncovered tunnel alerts the guard!
        game.tick({})
        self.assertEqual(guard.state, "investigating")

        # Cover tunnel with rug (T) -> hidden from guard & blocks digging.
        guard.reset()
        guard.x, guard.z = 3.8, 4.8
        guard.face(*game.tunnel["entry"])
        game.tick({NAV: {"press": ["cover"]}})
        self.assertTrue(game.tunnel_covered)
        game.tick({NAV: {"held": ["use"]}})
        self.assertEqual(game.tunnel_stage_progress, 0.0)
        self.assertEqual(guard.state, "patrol")

        # Shared pause freezes simulation ticks until resumed.
        ticks_before = game.ticks
        game.tick({"menu": "pause"})
        self.assertEqual(game.mode, "paused")
        game.tick({NAV: {"held": ["right"]}})
        self.assertEqual(game.ticks, ticks_before)
        game.tick({"menu": "play"})
        self.assertEqual(game.mode, "play")
        game.tick({})
        self.assertEqual(game.ticks, ticks_before + 1)

    def test_yard_gym_minigame_grants_strength_for_bulky_and_digging(self):
        game = CellBlockSession()
        n = game.players[NAV]
        n.x, n.z = 32.5, 43.5
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.bulky[NAV], "boat_timber")
        x0 = n.x
        for _ in range(10):
            game.tick({NAV: {"held": ["left"]}})
        base_bulky_dx = x0 - n.x

        # Drop timber, go to Yard Gym, hit 3 clean reps in the green zone.
        game.tick({NAV: {"press": ["drop"]}})
        n.x, n.z = game.activities["gym"]["position"]
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.minigames[NAV]["kind"], "gym")
        for _ in range(3):
            mg = game.minigames[NAV]
            for _ in range(120):
                game.tick({NAV: {"held": ["use"] if mg["reps"] % 2 == 0 else []}})
                if mg["zone_min"] <= mg["cursor"] <= mg["zone_max"]:
                    break
            game.tick({NAV: {"press": ["Triangle"]}})
        self.assertIsNone(game.minigames[NAV])
        self.assertGreater(game.strength_ticks[NAV], 0)

        # Pick timber back up -> +STRENGTH makes bulky carry noticeably faster!
        n.x, n.z = game.items["boat_timber"]["position"]
        game.tick({NAV: {"press": ["use"]}})
        x1 = n.x
        for _ in range(10):
            game.tick({NAV: {"held": ["left"]}})
        strong_bulky_dx = x1 - n.x
        self.assertGreater(strong_bulky_dx, base_bulky_dx * 1.25)

    def test_pool_minigame_favors_and_hired_canteen_brawl(self):
        game = CellBlockSession()
        n = game.players[NAV]
        n.x, n.z = game.activities["pool"]["position"]
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.minigames[NAV]["kind"], "pool")

        for angle in (3441, 159):
            game.tick({NAV: {"press": [f"cue:{angle}:78"]}})
            for _ in range(120):
                game.tick({})
                if not game.minigames[NAV] or game.minigames[NAV]["stage"] == "aim":
                    break
        self.assertIsNone(game.minigames[NAV])
        self.assertEqual(game.favors[NAV], 1)

        # Hire Bruno to spark an on-demand Canteen Brawl pulling the Canteen Guard!
        bruno = game.npc_by_id["brawler_bruno"]
        n.x, n.z = bruno.x, bruno.z
        game.tick({NAV: {"press": ["use"]}})
        self.assertTrue(npc_view(game, NAV, "brawler_bruno")["speech"])
        self.assertEqual(game.view(NAV)["hud"]["dialogue"], {})
        self.assertEqual(game.favors[NAV], 0)
        self.assertGreater(game.brawl_active_ticks, 0)
        self.assertEqual(bruno.state, "fighting")
        mess_guard = next(g for g in game.guards if g.id == "mess_patrol")
        self.assertEqual(mess_guard.state, "investigating")

    def test_cafeteria_tray_minigame_meal_alibi_and_18_npcs_routine(self):
        game = CellBlockSession()
        view = game.view(NAV)
        self.assertEqual(len(view["npcs"]), 18)

        # During meal call the canteen doors are open for the athletes.
        athlete = game.npc_by_id["athlete_1"]
        start_pos = athlete.pos
        game.reunited = True
        game.ticks = (MEAL_START - 30) * HZ
        for _ in range(40):
            game.tick({})
        self.assertNotEqual(athlete.pos, start_pos)
        game.ticks = (MEAL_START + 1) * HZ

        # Open Cafeteria Tray minigame, pick 1 portion, cancel cleanly -> no alibi granted.
        s = game.players[SMUG]
        s.x, s.z = game.activities["cafeteria"]["position"]
        game.tick({SMUG: {"press": ["use"]}})
        self.assertEqual(game.minigames[SMUG]["kind"], "cafeteria")
        game.tick({SMUG: {"press": ["Triangle"]}})
        game.tick({SMUG: {"held": ["left"]}})
        self.assertIsNone(game.minigames[SMUG])
        self.assertEqual(game.tray_cover_ticks[SMUG], 0)

        # Re-open and pick 2 portions -> grants MEAL ALIBI!
        s.x, s.z = game.activities["cafeteria"]["position"]
        game.tick({SMUG: {"press": ["use"]}})
        game.tick({SMUG: {"press": ["Triangle"]}})
        game.tick({SMUG: {"press": ["Circle"]}})
        self.assertIsNone(game.minigames[SMUG])
        self.assertGreater(game.tray_cover_ticks[SMUG], 0)

    def test_power_sabotage_triggers_blackout_disables_cameras_and_activates_flashlights(self):
        game = CellBlockSession()
        n = game.players[NAV]
        n.x, n.z = game.power_station["position"]
        game.tick({NAV: {"press": ["use"]}})
        mg = game.minigames[NAV]
        self.assertEqual(mg["kind"], "power_sabotage")

        # Flip wrong breaker -> spark noise & step stays 0.
        keys = ["Triangle", "Circle", "Square"]
        wrong = 1 if mg["sequence"][0] != 1 else 2
        game.tick({NAV: {"press": [keys[wrong - 1]]}})
        self.assertEqual(mg["step"], 0)
        self.assertTrue(any(noise["kind"] == "power_spark" for noise in game.noises))

        # Flip all 3 overloaded breakers in sequence -> 25s Blackout!
        for b in list(mg["sequence"]):
            game.tick({NAV: {"press": [keys[b - 1]]}})
        self.assertIsNone(game.minigames[NAV])
        self.assertGreater(game.blackout_ticks, 0)
        view = game.view(NAV)
        self.assertTrue(view["power"]["blackout"])
        self.assertTrue(all(not c["powered"] for c in view["cameras"]))
        self.assertTrue(all(g["flashlight"] and g["fov_deg"] == 52.0 for g in view["guards"].values()))

        # Standing right in front of the watchtower spotlight during blackout triggers zero alert!
        spot = next(c for c in game.cameras if c.id == "tower_dock")
        n.x, n.z = spot.x + spot.dir_x * 2.0, spot.z + spot.dir_z * 2.0
        for _ in range(90):
            game.tick({})
        self.assertEqual(game.camera_alarms, 0)

    def test_cctv_and_coastal_spotlight_alarm_raises_heat_and_dispatches_guard(self):
        game = CellBlockSession()
        n = game.players[NAV]
        spot = next(c for c in game.cameras if c.id == "tower_dock")
        # Place Navigator along the spotlight's sweep center on open coast sand.
        for _ in range(110):
            n.x = spot.x + spot.dir_x * 2.5
            n.z = spot.z + spot.dir_z * 2.5
            game.tick({})
            if game.camera_alarms >= 1:
                break
        self.assertGreaterEqual(game.camera_alarms, 1)
        self.assertGreaterEqual(game.heat_level(), 2)
        self.assertTrue(any(g.state == "investigating" for g in game.guards))

    def test_prison_heat_escalation_and_guard_radio_backup(self):
        game = CellBlockSession()
        n = game.players[NAV]
        n.x, n.z = 31.5, 34.5  # Security
        self.assertEqual(game.sector_access(NAV, "free_time"), "allowed")
        game.add_heat(4.5)
        self.assertEqual(game.heat_level(), 5)
        self.assertEqual(game.sector_access(NAV, "free_time"), "restricted")
        self.assertGreater(game.heat_speed_mult(), 1.25)

        # Trigger guard radio backup -> dispatches a second guard!
        g0 = game.guards[0]
        g0.state = "investigating"
        g0.target = (18.5, 33.5)
        g0.target_role = NAV
        g0.radio_ticks = 2
        game.tick({})
        game.tick({})
        self.assertEqual(game.radio_dispatches, 1)
        self.assertTrue(any(g.id != g0.id and g.state == "investigating" for g in game.guards))

    def test_proximity_voice_clarity_guard_hearing_partner_info_and_events(self):
        game = CellBlockSession()
        n = game.players[NAV]
        s = game.players[SMUG]

        # 1. Adjacent in open gallery -> high voice clarity & in_range True.
        n.x, n.z = 10.5, 8.5
        s.x, s.z = 12.5, 8.5
        open_clarity, open_dist = game.voice_clarity(NAV, SMUG)
        self.assertAlmostEqual(open_dist, 2.0, places=2)
        self.assertGreater(open_clarity, 0.85)

        # 2. Separated by a solid cell wall -> attenuated clarity.
        n.x, n.z = 3.5, 3.5
        s.x, s.z = 7.5, 3.5
        wall_clarity, _ = game.voice_clarity(NAV, SMUG)
        self.assertGreater(wall_clarity, 0.0)
        self.assertLess(wall_clarity, open_clarity)

        # 3. Beyond 12-tile proximity voice range -> clarity 0.0 and in_range False.
        n.x, n.z = 3.5, 3.5
        s.x, s.z = 33.5, 3.5
        far_clarity, far_dist = game.voice_clarity(NAV, SMUG)
        self.assertEqual(far_clarity, 0.0)
        self.assertGreater(far_dist, 12.0)
        far_view = game.view(NAV)
        self.assertFalse(far_view["voice"]["in_range"])

        # 4. Speaking near a guard emits a "voice" noise pulse and alerts the guard.
        g = game.guards[0]
        n.x, n.z = g.x - 2.5, g.z
        self.assertTrue(game.voice_guard_risk(NAV))
        self.assertFalse(game.voice_guard_risk(SMUG))
        game.tick({NAV: {"held": ["noise"]}})
        self.assertTrue(game.speaking[NAV])
        self.assertTrue(any(noise["kind"] == "voice" for noise in game.noises))
        self.assertIn(g.state, ("curious", "investigating"))

        # 5. Partner inventory, crouch status, and live prison events appear in view().
        spoon = game.items["metal_spoon"]
        s.x, s.z = spoon["position"]
        game.tick({SMUG: {"press": ["use"], "held": ["crouch"]}})
        v = game.view(NAV)
        pinfo = v["partner_info"]
        self.assertEqual(pinfo["role"], SMUG)
        self.assertTrue(any(it["id"] == "metal_spoon" for it in pinfo["inventory"]))
        self.assertTrue(pinfo["crouching"])
        self.assertTrue(any("Metal Spoon" in ev["text"] for ev in v["events"]))

    # --- Guard AI ---

    def test_all_guards_complete_full_patrol_loops(self):
        game = CellBlockSession()
        ignore_players(game)
        visited = {guard.id: [0] for guard in game.guards}
        for _ in range(60 * HZ):
            heading = {guard.id: guard.wp_index for guard in game.guards}
            game.tick({})
            for guard in game.guards:
                index = heading[guard.id]
                if guard.wp_index != index:
                    # Guards only move on once they really stand on the waypoint.
                    self.assertLessEqual(math.dist(guard.pos, guard.waypoints[index]), 0.1, guard.id)
                    visited[guard.id].append(index)
        self.assertIn("dock_patrol", visited)
        self.assertEqual(len(visited), 7)
        for guard in game.guards:
            count = len(guard.waypoints)
            expected = [i % count for i in range(len(visited[guard.id]))]
            self.assertEqual(visited[guard.id], expected, guard.id)
            self.assertGreater(len(expected), count, f"{guard.id} did not finish a full loop")

    def test_map_validation_rejects_a_patrol_through_furniture(self):
        data = deepcopy(load_map())
        guard = next(g for g in data["guards"] if g["id"] == "courtyard_patrol")
        guard["waypoints"] = [[17.5, 19.5], [17.5, 26.5]]
        with self.assertRaisesRegex(ValueError, "Blocked patrol leg for guard courtyard_patrol"):
            validate_map(data)

    def test_blocked_guard_reports_it_instead_of_pretending_to_move(self):
        game = CellBlockSession()
        guard = guard_by_id(game, "courtyard_patrol")
        guard.x, guard.z = 17.5, 20.69  # Right above the crate stack, moving straight down.
        self.assertTrue(game.move_guard_toward(guard, 17.5, 26.5))
        self.assertEqual(guard.pos, (17.5, 20.69))

    def test_guard_investigates_around_obstacles_and_resumes_patrol(self):
        game = CellBlockSession()
        ignore_players(game)
        guard = guard_by_id(game, "courtyard_patrol")
        # Straight line blocked by crates (courtyard), then by walls and tables (mess hall).
        for start, target in (((18.5, 19.5), (18.5, 24.5)), ((17.5, 26.5), (13.5, 33.5))):
            guard.reset()
            guard.x, guard.z = start
            guard.state = "investigating"
            guard.target = target
            guard.alert_ticks = 30 * HZ
            for _ in range(20 * HZ):
                game.tick({})
                if math.dist(guard.pos, target) <= 0.1:
                    break
            self.assertLessEqual(math.dist(guard.pos, target), 0.1)
            guard.alert_ticks = 0
            waypoint = guard.waypoints[guard.wp_index]
            for _ in range(20 * HZ):
                game.tick({})
                if math.dist(guard.pos, waypoint) <= 0.1:
                    break
            self.assertEqual(guard.state, "patrol")
            self.assertLessEqual(math.dist(guard.pos, waypoint), 0.1)

    def test_guard_gives_up_on_an_unreachable_target(self):
        game = CellBlockSession()
        ignore_players(game)
        guard = guard_by_id(game, "gallery_west")
        guard.state = "investigating"
        guard.target = (19.5, 10.5)  # Other side of the gallery bars.
        guard.alert_ticks = 8 * HZ
        for _ in range(7 * HZ):
            game.tick({})
        self.assertLess(math.dist(guard.pos, guard.target), 2.1)
        for _ in range(3 * HZ):
            game.tick({})
        self.assertEqual(guard.state, "patrol")

    def test_crouching_shortens_guard_vision(self):
        game = CellBlockSession()
        guard = guard_by_id(game, "gallery_west")
        crouched_range = guard.vision_range * CROUCH_VISION_FACTOR
        for distance, standing, crouching in ((crouched_range - 0.1, True, True),
                                              (crouched_range + 0.1, True, False),
                                              (guard.vision_range + 0.1, False, False)):
            pos = (guard.x + distance, guard.z)
            game.crouching[NAV] = False
            self.assertEqual(game.guard_sees(guard, pos, NAV), standing)
            game.crouching[NAV] = True
            self.assertEqual(game.guard_sees(guard, pos, NAV), crouching)
        game.bulky[NAV] = "boat_timber"
        self.assertTrue(game.guard_sees(guard, (guard.x + crouched_range + 0.1, guard.z), NAV))

    def test_patrol_preview_follows_the_active_target(self):
        game = CellBlockSession()
        ignore_players(game)
        guard = guard_by_id(game, "gallery_west")
        for _ in range(40):
            game.tick({NAV: {"held": ["focus"]}})
        preview = game.view(NAV)["guards"]["gallery_west"]["patrol_preview"]
        self.assertFalse(preview["chasing"])
        self.assertEqual(preview["next"], guard.waypoints[guard.wp_index])
        guard.state = "investigating"
        guard.target = (12.5, 12.5)
        preview = game.view(NAV)["guards"]["gallery_west"]["patrol_preview"]
        self.assertTrue(preview["chasing"])
        self.assertEqual(preview["next"], (12.5, 12.5))

    def test_voice_risk_warning_matches_what_guards_hear(self):
        game = CellBlockSession()
        guard = guard_by_id(game, "gallery_west")
        outcomes = set()
        for x in range(1, 18):
            for z in (3.5, 7.5, 10.5, 15.5):
                guard.reset()
                game.players[NAV].x, game.players[NAV].z = x + 0.5, z
                others = [g for g in game.guards if g is not guard]
                game.guards = [guard]
                risk = game.voice_guard_risk(NAV)
                game.emit_noise(game.players[NAV].pos, 7.2, "voice")
                self.assertEqual(guard.state == "investigating", risk, (x, z))
                game.guards = [guard, *others]
                outcomes.add(risk)
        self.assertEqual(outcomes, {True, False})

    # --- Level 1 ---

    def test_gallery_sweep_captures_until_reunion_but_cells_are_safe(self):
        game = CellBlockSession()
        place(game, NAV, 3.5, 5.5)
        game.open_doors.add("n")
        self.assertEqual(game.sector_access(NAV), "allowed")
        place(game, NAV, 10.5, 8.5)
        self.assertEqual(game.sector_access(NAV), "restricted")
        game.tick({})
        guard = guard_by_id(game, "gallery_west")
        states = set()
        for _ in range(2 * HZ):
            game.tick({})
            states.add(guard.state)
            if game.captures:
                break
        self.assertIn("curious", states)
        self.assertEqual(game.captures, 1)
        self.assertEqual(game.players[NAV].pos, game.spawns[NAV])
        self.assertIn("n", game.open_doors)  # Act 1 is never repeated.

        game.reunited = True
        place(game, NAV, 10.5, 8.5)
        self.assertEqual(game.sector_access(NAV), "allowed")

    def test_cell_lock_slip_is_loud_and_tapping_e_never_slips(self):
        game = CellBlockSession()
        ignore_players(game)
        place(game, SMUG, 33.5, 5.5)
        # The opening tap keeps E held for a few frames, as a real key press does.
        game.tick({SMUG: {"press": ["use"], "held": ["use"]}})
        for _ in range(5):
            game.tick({SMUG: {"held": ["use"]}})
        game.tick({})
        self.assertEqual(game.view(SMUG)["minigame"]["pins"], 2)
        self.assertFalse(game.noises)

        guard = guard_by_id(game, "gallery_east")
        self.assertEqual(guard.state, "patrol")
        guard.reset()
        game.tick({SMUG: {"press": ["Triangle"]}})
        self.assertTrue(any(noise["kind"] == "lockpick_slip" for noise in game.noises))
        self.assertEqual(guard.state, "investigating")

    def test_full_level_one_walkthrough(self):
        game = CellBlockSession()
        ignore_players(game)
        n, s = game.players[NAV], game.players[SMUG]
        objectives = {role: [] for role in ROLES}

        def check_objectives():
            for role in ROLES:
                text = game.view(role)["hud"]["objective"]
                if text not in objectives[role]:
                    objectives[role].append(text)

        # Act 1: the Navigator just opens the door, the Smuggler picks 2 pins without a key.
        check_objectives()
        place(game, NAV, 3.5, 5.5)
        place(game, SMUG, 33.5, 5.5)
        game.tick({role: {"press": ["use"]} for role in ROLES})
        self.assertIn("n", game.open_doors)
        self.assertNotIn("s", game.open_doors)
        mg = game.minigames[SMUG]
        self.assertEqual((mg["kind"], mg["door_id"], mg["door_mark"], len(mg["targets"])),
                         ("lockpick", "smuggler_cell", "s", 2))
        pick_current_lock(game, SMUG)
        self.assertIn("s", game.open_doors)
        self.assertIsNone(game.minigames[SMUG])
        game.capture("test")
        self.assertTrue({"n", "s"} <= game.open_doors)
        ignore_players(game)

        # Act 2A: the panel is dead until the copper wire crosses the bars.
        place(game, SMUG, 23.5, 10.5)
        game.tick({SMUG: {"press": ["use"]}})
        self.assertIn("severed", s.feedback)
        self.assertFalse(game.view(SMUG)["hud"]["panel_repaired"])
        check_objectives()
        place(game, NAV, 6.5, 11.9)
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.inventory[NAV], ["copper_wire"])
        self.assertTrue(game.has_visible_contraband(NAV))
        check_objectives()
        place(game, NAV, 17.5, 10.5)
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.pass_throughs["gallery_bars"]["item"], "copper_wire")
        check_objectives()
        place(game, SMUG, 19.5, 10.5)
        game.tick({SMUG: {"press": ["use"]}})
        self.assertEqual(game.inventory[SMUG], ["copper_wire"])
        self.assertFalse(game.has_visible_contraband(SMUG))
        check_objectives()
        place(game, SMUG, 23.5, 10.5)
        game.tick({SMUG: {"press": ["use"]}})
        self.assertTrue(game.view(SMUG)["hud"]["panel_repaired"])
        self.assertEqual(game.items["copper_wire"]["state"], "used")
        self.assertEqual(game.inventory[SMUG], [])

        # Act 2B: only the Navigator can read the sequence, and only while the tattoo is open.
        sequence = game.clue_sequence
        self.assertEqual(sorted(sequence), sorted(SYMBOLS))
        self.assertEqual(game.view(NAV)["hud"]["clue_sequence"], [])
        self.assertEqual(game.view(NAV)["hud"]["clue"], "")
        game.tick({NAV: {"press": ["map"]}})
        self.assertEqual(game.view(NAV)["hud"]["clue_sequence"], sequence)
        self.assertEqual(game.view(NAV)["hud"]["clue"], " → ".join(sequence))
        self.assertEqual(game.view(SMUG)["hud"]["clue_sequence"], [])
        self.assertNotIn("clue", game.view(SMUG)["hud"])

        game.tick({NAV: {"press": ["signal", sequence[0]]}})
        self.assertEqual(s.received, "")  # Too far away at the panel.
        check_objectives()
        place(game, SMUG, 19.5, 10.5)
        for symbol in sequence:
            game.tick({NAV: {"press": ["signal", symbol]}})
            self.assertEqual(s.received, symbol)
        check_objectives()

        # A wrong symbol resets the sequence and buzzes loud enough to bring the East Officer.
        place(game, SMUG, 23.5, 10.5)
        guard = guard_by_id(game, "gallery_east")
        guard.reset()
        guard.x, guard.z = 26.5, 10.5
        game.tick({SMUG: {"press": ["use", sequence[0]]}})
        self.assertEqual(game.view(SMUG)["hud"]["panel_progress"], 1)
        self.assertEqual(game.view(SMUG)["hud"]["panel_entered"], sequence[:1])
        self.assertEqual(game.view(SMUG)["hud"]["panel"], "active")
        game.tick({SMUG: {"press": [sequence[2]]}})
        hud = game.view(SMUG)["hud"]
        self.assertEqual((hud["panel"], hud["panel_progress"], hud["panel_entered"], hud["panel_length"]),
                         ("error", 0, [], 3))
        self.assertTrue(any(noise["kind"] == "panel_error" for noise in game.noises))
        self.assertEqual(guard.state, "investigating")
        self.assertNotIn("A", game.open_doors)

        for symbol in sequence:
            game.tick({SMUG: {"press": [symbol]}})
        self.assertEqual(game.view(SMUG)["hud"]["panel"], "accepted")
        self.assertEqual(game.view(SMUG)["hud"]["panel_progress"], 3)
        self.assertTrue({"A", "B"} <= game.open_doors)
        check_objectives()

        # Act 3: nobody opens the courtyard alone.
        place(game, NAV, 16.5, 15.5)
        place(game, SMUG, 18.5, 15.5)
        check_objectives()
        for _ in range(2 * HZ):
            game.tick({SMUG: {"held": ["use"]}})
        self.assertNotIn("Y", game.open_doors)
        for _ in range(72):
            game.tick({role: {"held": ["use"]} for role in ROLES})
        self.assertTrue(game.reunited)
        self.assertIn("Y", game.open_doors)
        check_objectives()
        for role in ROLES:
            self.assertEqual(objectives[role][0][:5], "Act 1")
            self.assertTrue(objectives[role][-1].startswith("Pedreira e loja"))
            self.assertGreaterEqual(len(objectives[role]), 6)
        place(game, NAV, 10.5, 8.5)
        self.assertEqual(game.sector_access(NAV), "allowed")  # The sweep is over.

    # --- NPC dialogue & feedback ---

    def test_dialogue_script_covers_every_npc(self):
        game = CellBlockSession()
        self.assertEqual(set(DIALOGUE), set(game.npc_by_id))
        self.assertEqual(len(game.view(NAV)["npcs"]), 18)
        for script in DIALOGUE.values():
            self.assertIn("escape", script)
            for line in script.values():
                self.assertTrue(line.text and line.bubble)
                self.assertTrue(line.hint or not line.clue)

    def test_cell_block_inmates_talk_through_the_bars_and_react_to_progress(self):
        game = CellBlockSession()
        ignore_players(game)
        game.open_doors.update("ns")
        for npc_id, x, role in (("left_inner", 9.5, NAV), ("left_outer", 15.5, NAV),
                                ("right_inner", 21.5, SMUG), ("right_outer", 27.5, SMUG)):
            place(game, role, x, 7.5)
            self.assertTrue(npc_view(game, role, npc_id)["can_talk"])
            name = game.npc_by_id[npc_id].name
            self.assertEqual(game.view(role)["hud"]["prompt"], f"E   Talk to {name}")
            game.tick({role: {"press": ["use"]}})
            dialogue = game.view(role)["hud"]["dialogue"]
            self.assertEqual(set(dialogue), {"npc_id", "speaker", "archetype", "text", "hint", "ttl"})
            self.assertEqual((dialogue["npc_id"], dialogue["speaker"]), (npc_id, name))
            npc = npc_view(game, role, npc_id)
            self.assertTrue(npc["speech"])
            self.assertGreater(npc["speech_ttl"], 5.0)
        self.assertEqual(len(game.view(NAV)["npcs"]), 18)

        # The same inmate moves the story along with every act.
        place(game, NAV, 9.5, 7.5)
        lines = []
        for advance in (lambda: None,
                        lambda: setattr(game, "panel_repaired", True),
                        lambda: setattr(game, "panel", "accepted"),
                        lambda: setattr(game, "reunited", True)):
            advance()
            game.tick({NAV: {"press": ["use"]}})
            lines.append(game.view(NAV)["hud"]["dialogue"]["text"])
        self.assertIn("Copper Wire", lines[0])
        self.assertEqual(len(set(lines)), 4)

    def test_key_clue_is_announced_once(self):
        game = CellBlockSession()
        ignore_players(game)
        game.open_doors.add("n")
        place(game, NAV, 9.5, 7.5)
        for _ in range(2):
            game.tick({NAV: {"press": ["use"]}})
            for _ in range(2 * HZ):
                game.tick({})
        clues = [event for event in game.view(NAV)["events"] if "Copper Wire" in event["text"]]
        self.assertEqual([event["level"] for event in clues], ["info"])

    def test_neighbour_whispers_lock_tips_through_the_cell_wall(self):
        game = CellBlockSession()
        game.tick({})
        self.assertIn("Two pins", npc_view(game, SMUG, "right_outer")["speech"])
        place(game, SMUG, 31.5, 5.0)
        game.tick({SMUG: {"press": ["use"]}})
        self.assertIn("lock", game.view(SMUG)["hud"]["dialogue"]["text"])

    def test_dialogue_closes_by_distance_drop_key_and_time(self):
        game = CellBlockSession()
        ignore_players(game)
        game.open_doors.add("n")

        def talk():
            place(game, NAV, 9.5, 7.5)
            game.tick({NAV: {"press": ["use"]}})
            self.assertTrue(game.view(NAV)["hud"]["dialogue"])

        talk()
        self.assertEqual(game.view(SMUG)["hud"]["dialogue"], {})
        place(game, NAV, 9.5, 9.6)
        game.tick({})
        self.assertEqual(game.view(NAV)["hud"]["dialogue"], {})

        game.give_item(NAV, game.items["copper_wire"])
        talk()
        game.tick({NAV: {"press": ["drop"]}})
        self.assertEqual(game.view(NAV)["hud"]["dialogue"], {})
        self.assertEqual(game.inventory[NAV], ["copper_wire"])  # Closing it drops nothing.

        talk()
        for _ in range(8 * HZ):
            game.tick({})
        self.assertEqual(game.view(NAV)["hud"]["dialogue"], {})
        self.assertEqual(npc_view(game, NAV, "left_inner")["speech"], "")

    def test_ambient_bubble_has_a_long_cooldown(self):
        game = CellBlockSession()
        ignore_players(game)
        game.open_doors.add("n")
        inmate = game.npc_by_id["left_outer"]

        def bubble_after_approach():
            place(game, NAV, 15.5, 12.5)
            game.tick({})
            place(game, NAV, 15.5, 8.0)
            game.tick({})
            return inmate.speech_ticks > 0

        self.assertTrue(bubble_after_approach())
        self.assertEqual(game.view(NAV)["hud"]["dialogue"], {})
        for _ in range(6 * HZ):
            game.tick({})
        self.assertFalse(bubble_after_approach())
        for _ in range(15 * HZ):
            game.tick({})
        self.assertTrue(bubble_after_approach())

    def test_brawler_without_favors_talks_instead_of_fighting(self):
        game = CellBlockSession()
        ignore_players(game)
        game.reunited = True
        bruno = game.npc_by_id["brawler_bruno"]
        place(game, NAV, bruno.x - 0.5, bruno.z)
        self.assertEqual(game.view(NAV)["hud"]["prompt"], "E   Talk to Bruno")
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.view(NAV)["hud"]["dialogue"]["npc_id"], "brawler_bruno")
        self.assertEqual(game.brawl_active_ticks, 0)

    def test_chef_can_be_reached_beside_the_serving_counter(self):
        game = CellBlockSession()
        ignore_players(game)
        game.reunited = True
        place(game, NAV, 18.5, 35.5)
        self.assertIn("Serving Counter", game.view(NAV)["hud"]["prompt"])
        place(game, NAV, 20.4, 35.5)
        self.assertEqual(game.view(NAV)["hud"]["prompt"], "E   Talk to Chef Sal")
        game.tick({NAV: {"press": ["use"]}})
        self.assertIn("Metal Spoon", game.view(NAV)["hud"]["dialogue"]["text"])

    def test_feedback_expires_after_a_few_seconds(self):
        game = CellBlockSession()
        game.players[NAV].feedback = "Hello"
        for _ in range(4 * HZ):
            game.tick({})
        self.assertEqual(game.view(NAV)["hud"]["feedback"], "Hello")
        for _ in range(HZ):
            game.tick({})
        self.assertEqual(game.view(NAV)["hud"]["feedback"], "")

    def test_vitals_energy_clock_and_personal_heat(self):
        game = CellBlockSession()
        ignore_players(game)
        v0 = game.view(NAV)
        self.assertEqual(v0["hud"]["vitals"]["hp"], 100)
        self.assertEqual(v0["hud"]["vitals"]["energy"], 100)
        self.assertEqual(v0["hud"]["vitals"]["personal_heat"], 0)
        self.assertEqual(v0["layer"], 1)
        self.assertRegex(v0["routine"]["clock"], r"^\d\d:\d\d$")

        # Digging drains energy and tool durability; resting in cell recovers energy.
        spoon = game.items["metal_spoon"]
        place(game, NAV, *spoon["position"])
        game.tick({NAV: {"press": ["use"]}})
        place(game, NAV, *game.tunnel["entry"])
        for _ in range(HZ):
            game.tick({NAV: {"held": ["use"]}})
        self.assertLess(game.energy[NAV], 100.0)
        self.assertLess(game.items["metal_spoon"]["durability"], 100.0)

        # Personal heat rises when spotted and decays out of sight.
        game.add_personal_heat(NAV, 50.0)
        self.assertEqual(game.view(NAV)["hud"]["vitals"]["personal_heat"], 50)
        for _ in range(2 * HZ):
            game.tick({})
        self.assertLess(game.personal_heat[NAV], 50.0)

    def test_six_slot_hotbar_selection_durability_break_and_duct_tape_repair(self):
        game = CellBlockSession()
        ignore_players(game)
        game.reunited = True

        # Pick up 4 distinct non-bulky items into the 6-slot hotbar.
        for iid in ("copper_wire", "metal_spoon", "garden_trowel", "duct_tape"):
            place(game, NAV, *game.items[iid]["position"])
            game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(len(game.inventory[NAV]), 4)
        hotbar = game.view(NAV)["hud"]["hotbar"]
        self.assertEqual(len(hotbar["slots"]), 6)

        # Select slot 2 (metal_spoon) via key action, damage it, then repair with duct tape (H).
        game.tick({NAV: {"press": ["Circle"]}})
        self.assertEqual(game.selected_slot[NAV], 1)
        self.assertEqual(game.view(NAV)["hud"]["hotbar"]["equipped"]["id"], "metal_spoon")
        game.items["metal_spoon"]["durability"] = 40.0
        self.assertEqual(game.view(NAV)["hud"]["hotbar"]["equipped"]["durability_pct"], 40)

        game.tick({NAV: {"press": ["repair"]}})
        self.assertEqual(int(round(game.items["metal_spoon"]["durability"])), 85)
        self.assertEqual(game.items["duct_tape"]["state"], "used")

        # Cycling slots wraps cleanly around 6 slots; breaking a tool resets replacement to origin.
        game.tick({NAV: {"press": ["cycle_slot"]}})
        self.assertEqual(game.selected_slot[NAV], 2)
        broken = game.damage_item(NAV, "garden_trowel", 150.0)
        self.assertTrue(broken)
        self.assertNotIn("garden_trowel", game.inventory[NAV])
        self.assertEqual(game.items["garden_trowel"]["state"], "world")
        self.assertEqual(game.items["garden_trowel"]["durability"], 100.0)

    def test_library_study_minigame_grants_intellect_and_widens_lockpick(self):
        game = CellBlockSession()
        ignore_players(game)
        game.reunited = True
        base_tol = game._lockpick_tolerance(NAV)
        place(game, NAV, *game.activities["library"]["position"])
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.minigames[NAV]["kind"], "library")
        sequence = []
        for _ in range(3):
            for _ in range(HZ // 2):
                game.tick({})
            sequence.append(game.minigame_view(NAV)["target"])
            for _ in range(HZ - HZ // 2):
                game.tick({})
        self.assertEqual(game.minigame_view(NAV)["target"], 0)
        for target in sequence:
            self.assertIn(target, (1, 2, 3))
            game.tick({NAV: {"press": [SYMBOLS[target - 1]]}})
        self.assertEqual(game.minigames[NAV]["station_id"], "clue")
        game.tick({NAV: {"press": ["Triangle"]}})
        self.assertIn(0, game.clues[NAV])
        self.assertIsNone(game.minigames[NAV])
        self.assertEqual(game.stats[NAV]["intellect"], 33)
        self.assertGreater(game._lockpick_tolerance(NAV), base_tol)
