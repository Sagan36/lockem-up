import unittest

from server.cell_block import (
    CellBlockSession,
)
from server.session import HZ, NAV, SMUG
from server.tests.helpers import (
    place,
)


class EscapeRouteTests(unittest.TestCase):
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
        self.assertTrue(
            any(noise["kind"] == "dig_quiet" and noise["radius"] <= 2.25 for noise in game.noises)
        )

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
        self.assertTrue(
            any(noise["kind"] == "dig_fast" and noise["radius"] >= 6.0 for noise in game.noises)
        )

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
        n, _s = game.players[NAV], game.players[SMUG]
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
        for x in (45, 48, 50, 53):
            place(game, NAV, x - 0.5, 53.5)
            self.assertFalse(game.can_stand(x + 0.5, 53.5))
            for _ in range(2 * HZ):
                game.tick({NAV: {"held": ["use"]}})
            self.assertTrue(game.can_stand(x + 0.5, 53.5))
        self.assertIn((50, 53), game.underground_sys.braces)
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
            game.tick({NAV: {"held": ["use"]}, SMUG: {"held": ["use"] if pressure < 0.6 else []}})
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
