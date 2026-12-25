"""Regression tests for the prison routine and shared activity states."""

import unittest

from server.cell_block import HZ, NAV, SMUG, CellBlockSession
from server.sim import billiards


class PrisonLifeTests(unittest.TestCase):
    def setUp(self):
        self.g = CellBlockSession()
        self.g.reunited = True
        self.g.open_doors.update("nsABY")

    def test_queue_and_shift(self):
        g = self.g
        g._schedule_change("meal_call")
        a, b = g.life.lanes
        self.assertLessEqual(abs(len(a[1]) - len(b[1])), 1)
        waiting = a[1][1]
        head = a[1][0]
        self.assertNotEqual(g.life.queue_target(g, waiting), a[0])
        head.x, head.z = head.canteen
        g.life.queue_target(g, head)
        self.assertEqual(g.life.queue_target(g, waiting), a[0])
        route = g.guards[0].waypoints[:]
        g._schedule_change("recreation")
        self.assertEqual(g.guards[0].waypoints, route[::-1])
        g._schedule_change("roll_call")
        self.assertEqual(g.guards[0].waypoints, route)

    def test_trust_rewards_once_per_day(self):
        g = self.g
        npc = next(n for n in g.npcs if n.archetype == "athlete")
        for _ in range(8):
            g.life.bond(g, NAV, "gym")
        before = g.favors[NAV]
        first = g.life.greet(g, NAV, npc)
        self.assertEqual(first, g.life.greet(g, NAV, npc))
        self.assertEqual(g.favors[NAV], before + 1)
        g.life.phase(g, "roll_call")
        g.life.greet(g, NAV, npc)
        self.assertEqual(g.favors[NAV], before + 2)

    def test_missing_and_returned_evidence(self):
        g = self.g
        point = g.guards[0].pos
        spoon = g.items["metal_spoon"]
        g.life.report(g, "metal_spoon", spoon["position"], "spoon")
        g.life.investigate(g)
        self.assertFalse(g.life.evidence)
        g.life.report(g, "service_key", point, "key")
        g.life.investigate(g)
        self.assertTrue(g.life.evidence)
        g.ticks += 5 * HZ
        g.life.investigate(g)
        self.assertEqual(g.guards[0].state, "investigating")
        self.assertFalse(g.guards[0].target_role)
        self.assertFalse(g.life.evidence)

    def test_strikes(self):
        g = self.g
        g.permits[NAV] = 900
        self.assertEqual([g.life.caught(g, NAV, "test") for _ in range(5)], [45, 60, 75, 90, 90])
        self.assertFalse(g.permits[NAV])
        self.assertEqual(g.life.strikes[SMUG], 0)
        g.life.phase(g, "roll_call")
        self.assertEqual(g.life.strikes[NAV], 4)

    def test_duel_foul_and_opponent(self):
        m = billiards.rack()
        billiards.duel(m)
        billiards.strike(m, "cue:0:1")
        for _ in range(2 * HZ):
            billiards.tick(m, [], 1 / HZ)
            if m["stage"] == "roll" and m["cpu"]:
                break
        self.assertTrue(m["cpu"])
        self.assertEqual(m["rival"], 1)
        self.assertEqual(m["stage"], "roll")
        m.update(rival=2, touched=True, potted=1)
        self.assertEqual(billiards._turn(m), "lost")

    def test_both_exchange_views_match_and_full_bag_blocks(self):
        g = self.g
        for role in (NAV, SMUG):
            g.players[role].x, g.players[role].z = 17.5, 23.5
        for role in [NAV] + [SMUG] * 6:
            g.inv_sys.spawn_crafted_item(role, "duct_tape", g.players[role].pos)
        offer = g.view(NAV)["exchange"]["outgoing"]
        self.assertEqual(offer, g.view(SMUG)["exchange"]["incoming"])
        self.assertEqual(offer["id"], "duct_tape")
        self.assertTrue(offer["full"])
        g.act_drop(NAV, True)
        self.assertEqual(len(g.inventory[NAV]), 1)

    def test_boxing_knockout(self):
        g = self.g
        g.players[NAV].x, g.players[NAV].z = g.activities["boxing"]["position"]
        g.tick({NAV: {"press": ["use"]}})
        self.assertEqual(g.minigame_view(NAV)["kind"], "boxing")
        for _ in range(HZ * 8):
            g.tick({})
        self.assertIsNone(g.minigames[NAV])
        self.assertEqual(g.rest_training[NAV], 0)

    def test_duel_payout_requires_three_points(self):
        g = self.g
        g.money[NAV] = 5
        g.open_minigame(NAV, "pool", "pool", dict(billiards.rack(), bet=0))
        g.act(NAV, "Triangle", False)
        g.act(NAV, "Square", False)
        m = g.minigames[NAV]
        self.assertEqual(m["opponent"], "Slick Eddie")
        self.assertEqual(g.money[NAV], 0)
        m["score"] = 2
        billiards.strike(m, "use")
        m.update(touched=True, potted=1, velocity=[[0.0, 0.0] for _ in m["balls"]])
        g.update_minigames({})
        self.assertEqual(g.money[NAV], 10)
        self.assertIsNone(g.minigames[NAV])

    def test_unbraced_and_interrupted_repair(self):
        g = self.g
        g.boat_timber_delivered = True
        g.players[NAV].x, g.players[NAV].z = g.boat["hull_station"]
        g.players[SMUG].x, g.players[SMUG].z = g.boat["test_station"]
        g.act(NAV, "use", False)
        g.act(NAV, ("Triangle", "Circle", "Square")[g.boat_target_slot - 1], False)
        g.act(SMUG, "use", False)
        for _ in range(3 * HZ):
            g.update_minigames({SMUG: {"held": ["use"]}})
        self.assertEqual(g.minigame_view(NAV)["seal"], 0)
        self.assertEqual(g.minigame_view(SMUG)["pressure"], g.minigame_view(NAV)["pressure"])
        g.act(NAV, "drop", False)
        g.update_minigames({})
        self.assertIsNone(g.minigames[SMUG])
        self.assertFalse(g.boat_repaired)
        self.assertTrue(g.boat_timber_delivered)
