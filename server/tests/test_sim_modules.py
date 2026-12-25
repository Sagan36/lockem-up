import math
import random
import unittest

from server.cell_block import CellBlockSession
from server.session import NAV, SMUG
from server.sim import minigames, services, stations
from server.sim.actors import Point
from server.sim.catalog import load_balance, load_catalog
from server.sim.protocol import intersects
from server.sim.rules import OPAQUE_TILES, SIGHT_RANGE


class SimModulesTests(unittest.TestCase):
    def test_data_driven_crafting_respects_intellect_and_ingredients(self):
        game = CellBlockSession()
        # Craft Flimsy Shovel requires INT 30 + metal_spoon + metal_sheet + duct_tape.
        ok, msg = game.crafting_sys.craft(
            NAV, "craft_flimsy_shovel", game.vitals_sys, game.inv_sys, (3.5, 3.5)
        )
        self.assertFalse(ok)
        self.assertIn("INT 30", msg)

        game.vitals_sys.add_stat(NAV, "intellect", 10)  # 25 -> 35
        ok, msg = game.crafting_sys.craft(
            NAV, "craft_flimsy_shovel", game.vitals_sys, game.inv_sys, (3.5, 3.5)
        )
        self.assertFalse(ok)
        self.assertIn("Missing ingredient", msg)

        for iid in ("metal_spoon", "metal_sheet", "duct_tape"):
            game.inv_sys.spawn_crafted_item(NAV, iid, (3.5, 3.5))
        ok, msg = game.crafting_sys.craft(
            NAV, "craft_flimsy_shovel", game.vitals_sys, game.inv_sys, (3.5, 3.5)
        )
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
        ok, msg = game.economy_sys.buy(
            SMUG, "hustler_1", "duct_tape", game.vitals_sys, game.inv_sys, (3.5, 3.5)
        )
        self.assertFalse(ok)
        self.assertIn("Low opinion", msg)

        # Raising opinion unlocks purchase and deducts money.
        game.economy_sys.adjust_opinion(SMUG, "hustler_1", 30)  # 25 -> 55
        ok, msg = game.economy_sys.buy(
            SMUG, "hustler_1", "duct_tape", game.vitals_sys, game.inv_sys, (3.5, 3.5)
        )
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

    def test_external_configs_and_interaction_registries(self):
        balance = load_balance()
        catalog = load_catalog()
        for section in ("movement", "stealth", "tunnel", "services", "activities"):
            self.assertIn(section, balance)
        self.assertIn("mining", catalog["jobs"])
        self.assertIn("pool", stations.INTERACTIONS)
        self.assertIn("boxing", stations.INTERACTIONS)
        self.assertIn("shop", stations.INTERACTIONS)
        self.assertEqual(set(services.SERVICE_HANDLERS), services.SERVICES)
        self.assertIn("lockpick", minigames.HANDLERS)
        self.assertIn("pool", minigames.HANDLERS)

    def test_dda_line_of_sight_matches_reference_grid_scan(self):
        game = CellBlockSession()
        game.reunited = True
        game.open_doors.update("nsABY")
        rng = random.Random(123)
        for _ in range(400):
            x0, z0 = rng.uniform(2, 54), rng.uniform(2, 44)
            ang = rng.uniform(0, math.tau)
            dist = rng.uniform(0.5, SIGHT_RANGE - 0.1)
            start = (x0, z0)
            end = (x0 + math.cos(ang) * dist, z0 + math.sin(ang) * dist)
            a, b = Point(*start), Point(*end)
            ref = True
            for z in range(math.floor(min(a.z, b.z)), math.floor(max(a.z, b.z)) + 1):
                for x in range(math.floor(min(a.x, b.x)), math.floor(max(a.x, b.x)) + 1):
                    tile = game.tile(x, z)
                    if (tile in OPAQUE_TILES or game.closed(tile)) and intersects(
                        a, b, (x + 0.5, z + 0.5, 1, 1)
                    ):
                        ref = False
                        break
                if not ref:
                    break
            self.assertEqual(game.can_see(start, end), ref)
