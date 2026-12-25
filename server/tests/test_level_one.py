import math
import unittest
from copy import deepcopy

from server.cell_block import (
    MEAL_START,
    SIGNAL_RANGE,
    CellBlockSession,
    load_map,
    validate_map,
)
from server.session import HZ, NAV, ROLES, SMUG, SYMBOLS
from server.tests.helpers import (
    guard_by_id,
    ignore_players,
    pick_current_lock,
    place,
)


class LevelOneTests(unittest.TestCase):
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
        self.assertTrue(
            any("Courtyard Gate unbolted" in event["text"] for event in game.view(NAV)["events"])
        )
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
        _n, s = game.players[NAV], game.players[SMUG]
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
        self.assertEqual(
            (mg["kind"], mg["door_id"], mg["door_mark"], len(mg["targets"])),
            ("lockpick", "smuggler_cell", "s", 2),
        )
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
        self.assertEqual(
            (hud["panel"], hud["panel_progress"], hud["panel_entered"], hud["panel_length"]),
            ("error", 0, [], 3),
        )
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
