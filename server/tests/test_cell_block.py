import unittest

from server.cell_block import CellBlockSession
from server.session import NAV, SMUG


class CellBlockTests(unittest.TestCase):
    def test_cells_hide_partner_even_with_door_open(self):
        game = CellBlockSession()
        game.open_doors.add("n")
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 3.5, 5.5
        s.x, s.z = 3.5, 7.5
        self.assertTrue(game.can_see(n.pos, s.pos))
        self.assertNotIn("partner", game.view(NAV))
        self.assertNotIn("partner", game.view(SMUG))
        game.tick({NAV: {"press": ["signal", game.clue]}})
        self.assertFalse(s.received)
        n.z = 7.1
        self.assertIn("partner", game.view(SMUG))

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

    def test_courtyard_cover_hides_partner_and_blocks_signals(self):
        game = CellBlockSession()
        n, s = game.players[NAV], game.players[SMUG]
        n.x, n.z = 18.5, 19.5
        s.x, s.z = 18.5, 23.5
        self.assertFalse(game.can_stand(18.5, 21.5))
        for role in (NAV, SMUG):
            self.assertNotIn("partner", game.view(role))
        game.tick({NAV: {"press": ["signal", "NOW"]}})
        self.assertFalse(s.received)
        n.x, s.x = 16.5, 16.5
        self.assertIn("partner", game.view(SMUG))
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
        self.assertFalse(game.can_stand(9.5, 30.5))
