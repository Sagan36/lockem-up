import unittest
from copy import deepcopy

from server.cell_block import CellBlockSession, load_map, validate_map
from server.session import NAV, SMUG


class CellBlockTests(unittest.TestCase):
    def test_cells_block_signals_even_with_top_down_visibility(self):
        game = CellBlockSession()
        game.open_doors.add("n")
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 3.5, 5.5
        s.x, s.z = 3.5, 7.5
        self.assertTrue(game.can_see(n.pos, s.pos))
        self.assertIn("partner", game.view(NAV))
        self.assertIn("partner", game.view(SMUG))
        game.tick({NAV: {"press": ["signal", game.clue]}})
        self.assertFalse(s.received)
        n.z = 7.1
        self.assertTrue(game.partner_visible())

    def test_gate_requires_correct_symbol_delivered_by_partner(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 17.5, 10.5
        s.x, s.z = 23.5, 10.5
        game.tick({SMUG: {"press": ["use", game.clue]}})
        self.assertEqual(game.panel, "idle")
        self.assertNotIn("A", game.open_doors)
        game.tick({NAV: {"press": ["signal", "NOW"]}, SMUG: {"press": ["use", game.clue]}})
        self.assertEqual(game.panel, "error")
        self.assertNotIn("A", game.open_doors)
        game.tick({NAV: {"press": ["signal", game.clue]}, SMUG: {"press": [game.clue]}})
        self.assertEqual(game.panel, "accepted")
        self.assertTrue({"A", "B"} <= game.open_doors)

    def test_courtyard_gate_stays_open_after_reunion(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 17.5, 16.5
        self.assertFalse(game.can_stand(17.5, 17.5))
        game.tick({})
        self.assertNotIn("Y", game.view(NAV)["doors"])

        s.x, s.z = 18.5, 15.5
        game.tick({})
        self.assertTrue(game.can_stand(17.5, 17.5))
        n.z = 19.5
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
            self.assertIn("partner", game.view(role))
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

        game.ticks = int(82 * 60)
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

        s.x, s.z = 22.5, 34.5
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
        self.assertEqual(game.items["metal_spoon"]["state"], "used")
        self.assertNotIn("metal_spoon", game.inventory[NAV])

        # First player crawls through to coast -> still waiting (1/2), not won yet.
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(n.pos, game.tunnel["exit"])
        self.assertEqual(game.mode, "play")
        self.assertEqual(game.tunnel_ready, [NAV])

        # First player can crawl back to cell -> ready drops to 0.
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(n.pos, game.tunnel["entry"])
        self.assertEqual(game.tunnel_ready, [])

        # Both crawl through -> joint victory freezes simulation.
        s.x, s.z = game.tunnel["entry"]
        game.tick({NAV: {"press": ["use"]}, SMUG: {"press": ["use"]}})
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
                game.tick({})
                if mg["zone_min"] <= mg["cursor"] <= mg["zone_max"]:
                    break
            game.tick({NAV: {"press": ["use"]}})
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

        # Sink 2 pool shots to earn +1 Favor Token.
        for _ in range(2):
            mg = game.minigames[NAV]
            for _ in range(180):
                game.tick({})
                if abs(mg["aim"] - mg["target_aim"]) <= 0.12:
                    break
            game.tick({NAV: {"press": ["use"]}})  # Lock aim
            for _ in range(120):
                game.tick({})
                if mg["power"] >= 0.65:
                    break
            game.tick({NAV: {"press": ["use"]}})  # Strike
            for _ in range(60):
                game.tick({})
                if game.minigames[NAV] is None or game.minigames[NAV]["stage"] == "aim":
                    break
        self.assertIsNone(game.minigames[NAV])
        self.assertEqual(game.favors[NAV], 1)

        # Hire Bruno to spark an on-demand Canteen Brawl pulling the Canteen Guard!
        bruno = game.npc_by_id["brawler_bruno"]
        n.x, n.z = bruno.x, bruno.z
        game.tick({NAV: {"press": ["use"]}})
        self.assertEqual(game.favors[NAV], 0)
        self.assertGreater(game.brawl_active_ticks, 0)
        self.assertEqual(bruno.state, "fighting")
        mess_guard = next(g for g in game.guards if g.id == "mess_patrol")
        self.assertEqual(mess_guard.state, "investigating")

    def test_cafeteria_tray_minigame_meal_alibi_and_18_npcs_routine(self):
        game = CellBlockSession()
        view = game.view(NAV)
        self.assertEqual(len(view["npcs"]), 18)

        # Advance into meal_time and confirm athletes start walking toward Canteen.
        athlete = game.npc_by_id["athlete_1"]
        start_pos = athlete.pos
        game.ticks = int(46 * 60)
        for _ in range(40):
            game.tick({})
        self.assertNotEqual(athlete.pos, start_pos)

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
