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
