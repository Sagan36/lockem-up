"""Integrated checks for v10 circulation, tools, services and alternative routes."""

import unittest

from server.cell_block import HZ, MEAL_START, NAV, ROLES, SMUG, CellBlockSession
from server.sim import billiards, routine


class PrisonDay(unittest.TestCase):
    def setUp(self):
        self.g = CellBlockSession()
        self.g.reunited = True
        self.g.open_doors.update("nsABY")
        self.g.frisk_grace = dict.fromkeys(ROLES, 10**8)
        self.n = self.g.players[NAV]

    def visit(self, station):
        self.n.x, self.n.z = self.g.activities[station]["position"]
        self.press("use")

    def press(self, *buttons):
        self.g.tick({NAV: {"press": buttons}})

    def test_schedule_and_routes(self):
        g = self.g
        self.assertEqual(sum(seconds for _, seconds in routine.PHASES), 900)
        for phase in routine.CALLS:
            g._schedule_change(phase)
            for role in ROLES:
                dest = g.seats[role] if phase == "meal_call" else g.spawns[role]
                for station in g.activities.values():
                    self.assertTrue(g._guard_route(station["position"], dest)[1], station)
        g._schedule_change("meal_time")
        self.assertTrue(all(g.closed(d) for d in "h7M2"))
        self.assertFalse(g._guard_route(g.seats[NAV], g.queue[NAV])[1])
        self.assertFalse(g._find_path((17, 28), (17, 30)))

    def test_gate_waits_for_threshold(self):
        g = self.g
        self.n.x, self.n.z = 17.5, 29.5
        g.ticks = MEAL_START * HZ - 2
        g.tick({})
        g.tick({})
        self.assertFalse(g.closed("h"))
        self.n.z = 30.5
        g.tick({})
        self.assertTrue(g.closed("h"))

    def test_late_escort_walks_through_and_gate_relocks(self):
        g = self.g
        self.n.x, self.n.z = 17.5, 26.5
        g.ticks = MEAL_START * HZ - 1
        g.tick({})
        self.assertIn(NAV, g.absent)
        self.assertEqual(self.n.pos, (17.5, 26.5))
        g.escorts[NAV] = g.guards[0]
        g.follow.add(NAV)
        for _ in range(3 * HZ):
            g.tick({})
        self.assertNotIn(NAV, g.absent)
        self.assertTrue(g.closed("h"))
        self.assertEqual(g.sector_of(NAV), "mess_hall")

    def test_board_visit_permit_and_rest(self):
        g = self.g
        self.visit("board")
        self.press("Square")
        self.assertEqual(g.shift[NAV], "workshop")
        self.visit("permit")
        self.assertEqual(g.permits[NAV], g.ticks + 75 * HZ)
        g.money[NAV] = 25
        self.visit("visit")
        self.press("Triangle")
        self.assertEqual(g.money[NAV], 0)
        self.visit("visit")
        self.press("Circle")
        self.assertEqual(g.slow_until, g.ticks + 12 * HZ)
        g.energy[NAV] = 0
        self.visit("bench")
        self.assertEqual(g.energy[NAV], 65)
        g.hp[NAV] = 1
        self.visit("clinic")
        self.assertEqual(g.hp[NAV], 100)

    def test_freight_and_laundry(self):
        g = self.g
        self.assertTrue(g.closed("5"))
        g.ticks = 130 * HZ
        self.visit("linen")
        self.assertTrue(g.delivery())
        self.assertFalse(g.closed("5"))
        self.assertEqual(g.linen[NAV], g.ticks + 60 * HZ)
        g.ticks = 210 * HZ
        g.tick({})
        self.assertTrue(g.closed("5"))

    def test_confiscation_and_recovery(self):
        g = self.g
        self.visit("cabinet")
        self.assertTrue(g.has_item(NAV, "service_key"))
        g.inv_sys.spawn_crafted_item(SMUG, "duct_tape", g.players[SMUG].pos)
        g.capture("revista", NAV)
        self.assertTrue(g.has_item(SMUG, "duct_tape"))
        self.assertFalse(g.has_item(NAV, "service_key"))
        self.assertEqual(g.impound[NAV], ["service_key"])
        self.visit("depot")
        self.assertTrue(g.has_item(NAV, "service_key"))
        self.assertFalse(g.impound[NAV])

    def test_delivery_to_partner_and_south_sensor(self):
        g = self.g
        g.tunnel_open = True
        g.money[NAV] = 8
        self.visit("craft")
        self.visit("chute")
        self.assertEqual(g.money[NAV], 0)
        s = g.players[SMUG]
        s.x, s.z = g.lower["chute"]
        g.tick({SMUG: {"press": ["use"]}})
        self.assertTrue(g.has_item(SMUG, "timber_brace"))
        self.assertFalse(g.hatch)
        self.n.x, self.n.z = 44.5, 60.5
        g.inv_sys.spawn_crafted_item(NAV, "garden_trowel", self.n.pos)
        g.tick({NAV: {"held": ["use"]}})
        self.assertFalse(g.underground_sys.tile_progress)
        g.consume_item(NAV, "garden_trowel")
        g.inv_sys.spawn_crafted_item(NAV, "flimsy_pickaxe", self.n.pos)
        for x in (45, 51):
            self.n.x = x - 0.5
            for _ in range(3 * HZ):
                g.tick({NAV: {"held": ["use"]}})
            self.assertIn((x, 60), g.underground_sys.dug_tiles)
        self.assertGreater(g.alert_until["coast"], g.ticks)
        self.assertTrue(g._guard_route(g.lower["lower_entry"], g.lower["lower_exit"])[1])

    def test_wager_and_invalid_shots(self):
        g = self.g
        for bad in ["cue:3600:5", "cue:5:0", "cue:1:101", "cue:-1:5", "cue:0:1:2", None]:
            self.assertFalse(billiards.shot(bad))
        g.money[NAV] = 5
        self.visit("pool")
        self.press("Triangle", "Triangle")
        self.assertEqual(g.money[NAV], 0)
        self.press("drop")
        self.assertEqual(g.money[NAV], 0)

    def test_boxing_and_assist(self):
        g = self.g
        self.press("assist")
        self.visit("boxing")
        self.assertEqual(g.minigames[NAV]["duration"], 3 * HZ)
        for _ in range(3):
            self.press(("Triangle", "Circle", "Square")[g.minigames[NAV]["move"]])
            for _ in range(HZ // 2):
                g.tick({})
        self.assertIsNone(g.minigames[NAV])
        self.assertEqual(g.rest_training[NAV], 1)

    def test_full_cart_cannot_buy(self):
        g = self.g
        for _ in range(6):
            g.inv_sys.spawn_crafted_item(NAV, "duct_tape", self.n.pos)
        g.money[NAV] = 100
        self.visit("shop")
        stock = g.minigame_view(NAV)["stock"]
        self.assertTrue(stock[0]["full"])
        self.assertEqual(stock[0]["after"], 82)
        self.press("Triangle")
        self.assertEqual(g.money[NAV], 100)

    def test_delivery_with_each_gate_blocked_individually(self):
        # A permitted crew can open manual doors. Do not assume possession
        # of a key to either of the restricted shortcuts.
        g = self.g
        g.ticks = 130 * HZ
        g._schedule_change("free_time")
        g.open_doors.update(d["id"] for d in g.doors.values() if d["access"] == "manual")
        self.assertTrue(g.delivery())
        destinations = {name: tuple(map(int, a["position"])) for name, a in g.activities.items()}
        for name in ("test_station", "hull_station"):
            destinations[name] = tuple(map(int, g.boat[name]))
        destinations["tunnel_exit"] = tuple(map(int, g.tunnel["exit"]))
        walkable = {
            (x, z)
            for z, row in enumerate(g.layout)
            for x in range(len(row))
            if g.can_stand(x + 0.5, z + 0.5)
        }
        for gate in g.doors:
            if g.closed(gate):
                continue
            with self.subTest(gate=gate):
                todo = [(18, 23)]
                seen = set(todo)
                while todo:
                    x, z = todo.pop()
                    for cell in ((x + 1, z), (x - 1, z), (x, z - 1), (x, z + 1)):
                        if cell in walkable and cell not in seen and g.tile(*cell) != gate:
                            seen.add(cell)
                            todo.append(cell)
                self.assertEqual([k for k, cell in destinations.items() if cell not in seen], [])

    def test_calls_reach_each_station_even_under_alert(self):
        g = self.g
        g.emergency_until = 90 * HZ
        for phase in routine.CALLS:
            g._schedule_change(phase)
            for role in ROLES:
                goal = g.seats[role] if phase == "meal_call" else g.spawns[role]
                for name, station in g.activities.items():
                    path, exact = g._guard_route(station["position"], goal)
                    self.assertTrue(exact, name)
                    self.assertTrue(all(g.can_stand(*pt) for pt in path), name)
        g._schedule_change("lockdown")
        self.assertTrue(all(g.closed(mark) for mark in "nsABYZ8"))

    def test_partner_action_pose_respects_visibility(self):
        g = self.g
        self.visit("kitchen")
        self.assertEqual(g.view(NAV)["pose"], "kitchen")
        self.assertNotIn("partner_pose", g.view(SMUG))
        g.players[SMUG].x, g.players[SMUG].z = self.n.x + 0.4, self.n.z
        self.assertEqual(g.view(SMUG)["partner_pose"], "kitchen")
        self.press("drop")
        self.assertEqual(g.view(SMUG)["partner_pose"], "")
