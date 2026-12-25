import unittest

from server.cell_block import (
    DIALOGUE,
    ROUTINE_CYCLE_TICKS,
    ROUTINE_PHASES,
    CellBlockSession,
)
from server.session import HZ, NAV, SMUG
from server.tests.helpers import (
    ignore_players,
    npc_view,
    place,
)


class DialogueAndInventoryTests(unittest.TestCase):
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
        for npc_id, x, role in (
            ("left_inner", 9.5, NAV),
            ("left_outer", 15.5, NAV),
            ("right_inner", 21.5, SMUG),
            ("right_outer", 27.5, SMUG),
        ):
            place(game, role, x, 7.5)
            self.assertTrue(npc_view(game, role, npc_id)["can_talk"])
            name = game.npc_by_id[npc_id].name
            self.assertEqual(game.view(role)["hud"]["prompt"], f"E   Talk to {name}")
            game.tick({role: {"press": ["use"]}})
            dialogue = game.view(role)["hud"]["dialogue"]
            self.assertEqual(
                set(dialogue), {"npc_id", "speaker", "archetype", "text", "hint", "ttl"}
            )
            self.assertEqual((dialogue["npc_id"], dialogue["speaker"]), (npc_id, name))
            npc = npc_view(game, role, npc_id)
            self.assertTrue(npc["speech"])
            self.assertGreater(npc["speech_ttl"], 5.0)
        self.assertEqual(len(game.view(NAV)["npcs"]), 18)

        # The same inmate moves the story along with every act.
        place(game, NAV, 9.5, 7.5)
        lines = []
        for advance in (
            lambda: None,
            lambda: setattr(game, "panel_repaired", True),
            lambda: setattr(game, "panel", "accepted"),
            lambda: setattr(game, "reunited", True),
        ):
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
