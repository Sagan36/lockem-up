"""Gameplay invariants and a complete run using only ordinary inputs."""

import itertools
import unittest

from server.session import (
    EXIT,
    HZ,
    LEVERS,
    NAV,
    PANEL,
    SIGNALS,
    SMUG,
    SYMBOLS,
    Player,
    Session,
    can_stand,
)


def keys(*held, press=()):
    return {"held": held, "press": press}


class EscapeTests(unittest.TestCase):
    def setUp(self):
        self.game = Session()
        self.game.tick({"menu": "play"})

    def advance(self, ticks, left=None, right=None):
        for _ in range(ticks):
            self.game.tick({NAV: left or {}, SMUG: right or {}})

    def test_solid_divider_and_gates(self):
        for x in (-3.5, 3.5):
            self.assertFalse(can_stand(x, 4.5))
            self.assertTrue(can_stand(x, 4.5, True))
        self.assertFalse(can_stand(0, 0, True))
        self.assertFalse(can_stand(5.85, -2.35))
        self.assertFalse(can_stand(7, 0))
        self.advance(195, keys("down"), keys("down"))
        self.assertTrue(all(p.z < 4.1 for p in self.game.players.values()))

    def test_sight_and_roles(self):
        g = self.game
        g.act(SMUG, "map")
        self.assertFalse(g.map)
        g.act(NAV, "map")
        self.assertEqual(g.snapshot()["hud"][NAV]["clue"], g.code)
        self.assertNotIn("clue", g.snapshot()["hud"][SMUG])
        g.act(SMUG, "use")
        g.act(NAV, g.code[0])
        self.assertFalse(g.armed)
        g.act(SMUG, "signal")
        g.act(SMUG, "NOW")
        self.assertEqual(g.players[NAV].received, "NOW")
        self.advance(25, keys("up"), keys("up"))
        g.act(SMUG, "signal")
        g.act(SMUG, SYMBOLS[0])
        self.assertIn("Blocked", g.players[SMUG].feedback)
        self.assertEqual(g.players[NAV].received, "NOW")
        self.advance(25, keys("down"), keys("down"))
        for symbol in SIGNALS:
            g.act(NAV, "signal")
            g.act(NAV, symbol)
            self.assertEqual(g.players[SMUG].received, symbol)
        self.assertEqual((g.sent, g.missed), (5, 1))

    def test_code_and_timing(self):
        g = self.game
        g.begin_stage(2)
        g.players[SMUG] = Player(*PANEL)
        g.act(SMUG, "use")
        for _ in range(3):
            g.act(SMUG, SYMBOLS[0])
        self.assertEqual(g.slots, [])
        self.assertFalse(g.armed)
        for symbol in g.code:
            g.act(SMUG, symbol)
        self.assertTrue(g.armed)
        for role, point in LEVERS.items():
            g.players[role] = Player(*point)
        hold, wait = keys("use", "crouch"), keys("crouch")
        for a, b in ((hold, wait), (wait, hold)):
            self.advance(HZ + 10, a, b)
            self.assertEqual(g.hold, 0)
            self.advance(HZ - 1, hold, hold)
            self.assertEqual(g.hold, HZ - 1)
            self.assertFalse(g.opened)
            self.advance(1, a, b)
            self.assertEqual(g.hold, 0)
        self.advance(HZ, hold, hold)
        self.assertTrue(g.opened)
        g.players[NAV] = Player(*EXIT[:2])
        self.advance(3, wait, wait)
        self.assertEqual(g.mode, "play")
        g.players[SMUG] = Player(*EXIT[:2])
        self.advance(1)
        self.assertEqual(g.mode, "won")
        g.tick({"menu": "restart"})
        self.assertEqual((g.stage, g.mode, g.sent, g.opened), (1, "play", 0, False))

    def test_guard_pause_and_recovery(self):
        g = self.game
        g.begin_stage(2)
        spawn = g.snapshot()["players"]
        g.players[NAV] = Player(-4.6, 0.1)
        g.players[SMUG] = Player(*PANEL)
        g.act(SMUG, "use")
        g.act(SMUG, g.code[0])
        self.advance(20)
        self.assertGreater(g.guard.suspicion, 0)
        g.tick({"menu": "pause"})
        old = g.snapshot()
        self.advance(100, keys("right"), keys("noise"))
        self.assertEqual(old, g.snapshot())
        g.tick({"menu": "play"})
        self.advance(40)
        self.assertTrue(g.recovery)
        self.advance(90)
        self.assertEqual((g.stage, g.captures, g.guard.x), (2, 1, -6.0))
        self.assertFalse(g.panel or g.slots or g.armed or g.map or g.opened)
        self.assertEqual(spawn, g.snapshot()["players"])
        g.opened = True
        g.players[NAV] = Player(-4.6, 0.1)
        self.advance(150)
        self.assertTrue(g.opened)
        self.assertEqual((g.stage, g.captures), (2, 2))

    def test_guard_both_sides(self):
        for role, side in ((NAV, -1), (SMUG, 1)):
            with self.subTest(role=role):
                g = Session()
                g.mode = "play"
                g.begin_stage(2)
                g.guard.x = 4 * side
                g.guard.direction = -side
                g.tick({role: keys("noise")})
                self.assertEqual(g.guard.investigate, 0)
                g.players[role] = Player(3.0 * side, 0.1)
                g.tick({role: keys("noise", "crouch")})
                self.assertGreater(g.guard.investigate, 0)
                self.assertEqual(g.guard.target, 3 * side)
                for _ in range(150):
                    g.tick({role: keys("crouch")})
                self.assertEqual(g.guard.suspicion, 0)
                self.assertFalse(g.captures)

    def test_silent_route_all_codes(self):
        # No teleporting, skipping stages or manipulating the patrol.
        for tutorial, sequence in itertools.product(SYMBOLS, itertools.permutations(SYMBOLS)):
            with self.subTest(tutorial=tutorial, sequence=sequence):
                self.setUp()
                g = self.game
                for stage, code in enumerate(([tutorial], list(sequence)), 1):
                    self.assertEqual(g.stage, stage)
                    g.code = code
                    if stage == 2:
                        self.advance(34, keys("down", "crouch"), keys("down", "crouch"))
                        self.advance(7, keys("down"), keys("down"))
                    self.advance(1, keys("crouch", press=["map"]), keys("crouch", press=["use"]))
                    self.assertTrue(g.panel)
                    for symbol in g.snapshot()["hud"][NAV]["clue"]:
                        self.advance(1, keys("crouch", press=["signal", symbol]), keys("crouch"))
                        received = g.snapshot()["hud"][SMUG]["received"]
                        self.assertEqual(received, symbol)
                        self.advance(1, keys("crouch"), keys("crouch", press=[received]))
                    self.assertTrue(g.armed)
                    self.advance(76, keys("down", "crouch"), keys("down", "crouch"))
                    self.advance(1, keys("crouch"), keys("crouch", press=["signal", "NOW"]))
                    self.assertEqual(g.players[NAV].received, "NOW")
                    self.advance(HZ, keys("use", "crouch"), keys("use", "crouch"))
                    self.assertTrue(g.opened)
                    self.advance(55, keys("down"), keys("down"))
                    self.advance(22, keys("right"), keys("left"))
                self.assertEqual(g.mode, "won")
                self.assertEqual((g.captures, g.missed, g.sent), (0, 0, 6))


if __name__ == "__main__":
    unittest.main()
