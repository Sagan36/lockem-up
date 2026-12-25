"""Network boundary checks for the two-player room service."""

import asyncio
import json
import time
import unittest
from unittest.mock import AsyncMock, patch

from websockets.asyncio.client import connect

from server.cell_block import GAME as CELL_BLOCK_GAME
from server.server import PCM, CellBlockMatch, Lobby, Match, listen
from server.session import NAV, SMUG, Player

VOICE = PCM.pack(*([2048, -2048] * 160))


async def receive(socket, predicate=lambda message: True):
    async def read():
        while True:
            packet = await socket.recv()
            message = packet if isinstance(packet, bytes) else json.loads(packet)
            if predicate(message):
                return message

    return await asyncio.wait_for(read(), 3)


class RoomTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.lobby = Lobby()
        self.server = await listen("127.0.0.1", 0, lobby=self.lobby)
        self.url = f"ws://127.0.0.1:{self.server.sockets[0].getsockname()[1]}"
        self.sockets = []

    async def asyncTearDown(self):
        self.server.close()
        await self.server.wait_closed()
        await asyncio.gather(*(s.close() for s in self.sockets))
        self.assertFalse(self.lobby.rooms)

    async def client(self, **hello):
        socket = await connect(self.url, proxy=None)
        self.sockets.append(socket)
        await socket.send(json.dumps(hello))
        return socket

    async def pair(self):
        host = await self.client(type="create")
        wait = await receive(host)
        self.assertEqual(wait["type"], "waiting")
        self.assertRegex(wait["code"], "^[A-HJ-NP-Z2-9]{6}$")
        guest = await self.client(type="join", code=wait["code"].lower())
        for socket, role in ((host, NAV), (guest, SMUG)):
            ready = await receive(socket)
            self.assertEqual((ready["type"], ready["role"], ready["mode"]), ("ready", role, "play"))
            self.assertIn("room", ready)
        return host, guest, wait["code"]

    async def test_full_room_bad_code_and_disconnect(self):
        host, guest, code = await self.pair()
        for invitation in (code, "000000"):
            third = await self.client(type="join", code=invitation)
            self.assertEqual((await receive(third))["type"], "error")
        await guest.close()
        error = await receive(host, lambda m: m["type"] == "error")
        self.assertIn("disconnected", error["message"])
        await asyncio.wait_for(host.wait_closed(), 2)
        self.assertNotIn(code, self.lobby.rooms)

    async def test_invite_expires(self):
        with patch("server.server.INVITE_TIMEOUT", 0.05):
            host = await self.client(type="create")
            code = (await receive(host))["code"]
            self.assertIn("expired", (await receive(host))["message"])
        guest = await self.client(type="join", code=code)
        self.assertEqual((await receive(guest))["type"], "error")

    async def test_host_disconnect_frees_both_seats(self):
        host, guest, _ = await self.pair()
        await host.close()
        error = await receive(guest, lambda m: m["type"] == "error")
        self.assertIn("disconnected", error["message"])
        await asyncio.wait_for(guest.wait_closed(), 2)
        self.assertFalse(self.lobby.rooms)

    async def test_private_views_and_fixed_inputs(self):
        host, guest, _ = await self.pair()
        await host.send(json.dumps({"type": "input", "press": ["map"]}))
        state = await receive(host, lambda m: m["hud"][NAV]["clue"])
        self.assertEqual(set(state["hud"][SMUG]), {"crouch", "holding", "exit"})
        # A claimed role and a forged position must not override socket ownership.
        await guest.send(
            json.dumps(
                {
                    "type": "input",
                    "held": ["down"],
                    "press": ["use"],
                    "role": NAV,
                    "players": {NAV: [10, 10]},
                }
            )
        )
        state = await receive(guest, lambda m: m["hud"][SMUG]["active"])
        self.assertEqual(set(state["hud"][NAV]), {"crouch", "holding", "exit"})
        self.assertEqual(state["players"][NAV], [-3.5, -0.6])
        self.assertGreater(state["players"][SMUG][1], -0.6)
        await guest.send(json.dumps({"type": "input", "menu": "pause"}))
        await receive(host, lambda m: m["mode"] == "paused")
        await host.send(json.dumps({"type": "input", "menu": "play"}))
        await receive(guest, lambda m: m["mode"] == "paused")
        await receive(guest, lambda m: m["mode"] == "play")

    async def test_binary_voice_and_room_isolation(self):
        host, guest, _ = await self.pair()
        other, _, _ = await self.pair()
        await host.send(VOICE)
        packet = await receive(guest, lambda m: isinstance(m, bytes))
        self.assertEqual(packet[1:], VOICE)
        self.assertTrue(0 < packet[0] < 255)
        await receive(host, lambda m: m["hud"][NAV]["noise"])
        for _ in range(3):
            self.assertFalse((await receive(other))["hud"][NAV]["noise"])
        await guest.send(json.dumps({"type": "input", "held": ["noise"]}))
        self.assertIn("invalid", (await receive(host, lambda m: m["type"] == "error"))["message"])

    async def test_cell_block_invite_requires_matching_game(self):
        host = await self.client(type="create", game=CELL_BLOCK_GAME)
        code = (await receive(host))["code"]
        legacy = await self.client(type="join", code=code)
        self.assertIn("same game version", (await receive(legacy))["message"])
        guest = await self.client(type="join", code=code, game=CELL_BLOCK_GAME)
        for socket in (host, guest):
            ready = await receive(socket)
            self.assertEqual((ready["type"], ready["game"]), ("ready", CELL_BLOCK_GAME))
            # Nobody sees the partner from the starting cells.
            self.assertNotIn("partner", ready)
            self.assertFalse(ready["partner_in_sight"])


class ProximityTests(unittest.IsolatedAsyncioTestCase):
    async def test_distance_wall_guard_and_pause(self):
        guest = AsyncMock()
        match = Match(AsyncMock(), guest)
        game = match.session
        game.begin_stage(2)
        now = time.monotonic()
        game.players = {NAV: Player(-1, 0), SMUG: Player(1, 0)}
        await match.voice(NAV, VOICE, now)
        near = guest.send.call_args.args[0][0]
        for player in game.players.values():
            player.z = -2
        await match.voice(NAV, VOICE, now)
        self.assertLess(guest.send.call_args.args[0][0], near)
        game.players = {NAV: Player(-3, 0), SMUG: Player(3, 0)}
        await match.voice(NAV, VOICE, now)
        self.assertLess(guest.send.call_args.args[0][0], near)
        game.players = {NAV: Player(-5, 0), SMUG: Player(5, 0)}
        guest.send.reset_mock()
        await match.voice(NAV, bytes(640), now + 1)
        game.tick({NAV: match.controls[NAV].frame(now + 1)})
        self.assertFalse(game.guard.investigate)
        await match.voice(NAV, VOICE, now + 2)
        game.tick({NAV: match.controls[NAV].frame(now + 2)})
        self.assertTrue(game.guard.investigate)
        game.mode = "paused"
        game.players[SMUG] = Player(1, 0)
        await match.voice(NAV, VOICE, now + 3)
        guest.send.assert_not_awaited()

    async def test_cell_block_proximity_voice_relay_and_range(self):
        guest = AsyncMock()
        match = CellBlockMatch(AsyncMock(), guest)
        game = match.session
        now = time.monotonic()

        # Default cell spawns are far apart (> 12 tiles) -> no audio relayed, still registers speech.
        game.players[NAV].x, game.players[NAV].z = 3.5, 3.5
        game.players[SMUG].x, game.players[SMUG].z = 33.5, 3.5
        await match.voice(NAV, VOICE, now)
        guest.send.assert_not_awaited()
        self.assertIn("noise", match.controls[NAV].frame(now)["held"])

        # Move Smuggler into open gallery next to Navigator -> loud clear relay!
        game.players[NAV].x, game.players[NAV].z = 10.5, 8.5
        game.players[SMUG].x, game.players[SMUG].z = 12.5, 8.5
        await match.voice(NAV, VOICE, now + 0.5)
        guest.send.assert_awaited_once()
        payload = guest.send.call_args.args[0]
        self.assertEqual(len(payload), 641)
        self.assertEqual(payload[1:], VOICE)
        near_gain = payload[0]
        self.assertGreater(near_gain, 200)

        # Separate by a solid wall -> still relayed when within range, but attenuated.
        guest.send.reset_mock()
        game.players[NAV].x, game.players[NAV].z = 3.5, 3.5
        game.players[SMUG].x, game.players[SMUG].z = 7.5, 3.5
        await match.voice(NAV, VOICE, now + 1.0)
        guest.send.assert_awaited_once()
        wall_gain = guest.send.call_args.args[0][0]
        self.assertGreater(wall_gain, 0)
        self.assertLess(wall_gain, near_gain)

        # Paused match -> no voice relayed.
        guest.send.reset_mock()
        game.mode = "paused"
        await match.voice(NAV, VOICE, now + 1.5)
        guest.send.assert_not_awaited()
