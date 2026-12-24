import unittest

from server.cell_block import CellBlockSession
from server.session import NAV, SMUG


class SimModulesTests(unittest.TestCase):
    def test_data_driven_crafting_respects_intellect_and_ingredients(self):
        game = CellBlockSession()
        # Craft Flimsy Shovel requires INT 30 + metal_spoon + metal_sheet + duct_tape.
        ok, msg = game.crafting_sys.craft(NAV, "craft_flimsy_shovel", game.vitals_sys, game.inv_sys, (3.5, 3.5))
        self.assertFalse(ok)
        self.assertIn("INT 30", msg)

        game.vitals_sys.add_stat(NAV, "intellect", 10)  # 25 -> 35
        ok, msg = game.crafting_sys.craft(NAV, "craft_flimsy_shovel", game.vitals_sys, game.inv_sys, (3.5, 3.5))
        self.assertFalse(ok)
        self.assertIn("Missing ingredient", msg)

        for iid in ("metal_spoon", "metal_sheet", "duct_tape"):
            game.inv_sys.spawn_crafted_item(NAV, iid, (3.5, 3.5))
        ok, msg = game.crafting_sys.craft(NAV, "craft_flimsy_shovel", game.vitals_sys, game.inv_sys, (3.5, 3.5))
        self.assertTrue(ok, msg)
        self.assertTrue(game.inv_sys.has_item(NAV, "flimsy_shovel"))
        self.assertFalse(game.inv_sys.has_item(NAV, "metal_sheet"))

    def test_economy_jobs_opinion_gate_and_black_market_shop(self):
        game = CellBlockSession()
        # Work 4 gardening tasks -> 4*10 + 20 bonus = $60.
        for _ in range(4):
            ok, _ = game.economy_sys.complete_job_task(SMUG, "gardening", game.vitals_sys)
            self.assertTrue(ok)
        self.assertEqual(game.vitals_sys.money[SMUG], 60)

        # Low opinion blocks Slick Eddie's shop (Escapists 2 rule).
        game.economy_sys.adjust_opinion(SMUG, "hustler_1", -25)  # 50 -> 25 < 40
        ok, msg = game.economy_sys.buy(SMUG, "hustler_1", "duct_tape", game.vitals_sys, game.inv_sys, (3.5, 3.5))
        self.assertFalse(ok)
        self.assertIn("Low opinion", msg)

        # Raising opinion unlocks purchase and deducts money.
        game.economy_sys.adjust_opinion(SMUG, "hustler_1", 30)  # 25 -> 55
        ok, msg = game.economy_sys.buy(SMUG, "hustler_1", "duct_tape", game.vitals_sys, game.inv_sys, (3.5, 3.5))
        self.assertTrue(ok, msg)
        self.assertEqual(game.vitals_sys.money[SMUG], 42)
        self.assertTrue(game.inv_sys.has_item(SMUG, "duct_tape"))

    def test_underground_mining_tier_check_soil_drop_and_timber_brace(self):
        game = CellBlockSession()
        spoon = game.inv_sys.spawn_crafted_item(NAV, "metal_spoon", (2.5, 4.5))
        # Metal spoon (tier 1) cannot mine bedrock (tier 3).
        dug, msg = game.underground_sys.mine_tile(
            (2, 5), "rock", NAV, spoon["id"], game.vitals_sys, game.inv_sys, (2.5, 4.5), 1.0
        )
        self.assertFalse(dug)
        self.assertIn("too weak", msg.lower())

        # Metal spoon can mine soft dirt and drops a Soil Bag.
        dug, msg = game.underground_sys.mine_tile(
            (2, 5), "dirt", NAV, spoon["id"], game.vitals_sys, game.inv_sys, (2.5, 4.5), 1.2
        )
        self.assertTrue(dug, msg)
        self.assertIn((2, 5), game.underground_sys.dug_tiles)
        self.assertTrue(game.inv_sys.has_item(NAV, "soil_bag"))

        # Install a crafted Timber Brace inside the dug tile.
        game.inv_sys.spawn_crafted_item(NAV, "timber_brace", (2.5, 4.5))
        ok, _ = game.underground_sys.place_brace((2, 5), NAV, game.inv_sys)
        self.assertTrue(ok)
        self.assertIn((2, 5), game.underground_sys.braces)

    def test_combat_strike_scales_with_weapon_and_wears_durability(self):
        game = CellBlockSession()
        crowbar = game.inv_sys.spawn_crafted_item(NAV, "crowbar", (3.5, 3.5))
        start_dur = crowbar["durability"]
        ok, dmg, rem_hp = game.combat_sys.strike(NAV, 100.0, game.vitals_sys, game.inv_sys)
        self.assertTrue(ok)
        self.assertGreaterEqual(dmg, 24.0)
        self.assertAlmostEqual(rem_hp, 100.0 - dmg, places=1)
        self.assertLess(crowbar["durability"], start_dur)
