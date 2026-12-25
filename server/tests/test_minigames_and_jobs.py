import unittest

from server.cell_block import (
    MEAL_START,
    ROUTINE_CYCLE_TICKS,
    CellBlockSession,
)
from server.session import HZ, NAV, ROLES, SMUG, SYMBOLS
from server.tests.helpers import (
    finish_work,
    ignore_players,
    npc_view,
    place,
)


class MinigamesAndJobsTests(unittest.TestCase):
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
        finish_work(game)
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
        finish_work(game)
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
                finish_work(game)
                self.assertIsNone(game.minigames[NAV])
            self.assertEqual(
                game.vitals_sys.money[NAV], job["quota"] * job["pay_per_task"] + job["bonus"]
            )
            self.assertEqual(game.vitals_sys.money[SMUG], 0)
            game.tick({NAV: {"press": ["use"]}})
            game.tick({NAV: {"held": ["left"]}})
            self.assertIsNone(game.minigames[NAV])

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
