import math
import unittest
from copy import deepcopy

from server.cell_block import (
    CROUCH_VISION_FACTOR,
    CellBlockSession,
    load_map,
    validate_map,
)
from server.session import HZ, NAV, SMUG
from server.tests.helpers import (
    guard_by_id,
    ignore_players,
    place,
)


class GuardsAndStealthTests(unittest.TestCase):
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
        self.assertTrue(
            all(g["flashlight"] and g["fov_deg"] == 52.0 for g in view["guards"].values())
        )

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
                    self.assertLessEqual(
                        math.dist(guard.pos, guard.waypoints[index]), 0.1, guard.id
                    )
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
        for distance, standing, crouching in (
            (crouched_range - 0.1, True, True),
            (crouched_range + 0.1, True, False),
            (guard.vision_range + 0.1, False, False),
        ):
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
