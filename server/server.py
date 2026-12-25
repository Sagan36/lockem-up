"""Two-player WebSocket rooms for the legacy demo and the 2D prison."""

import argparse
import asyncio
import json
import math
import secrets
import ssl
import struct
import time
from contextlib import suppress

from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed

if __package__:
    from .cell_block import GAME as CELL_BLOCK_GAME
    from .cell_block import CellBlockSession
    from .session import HZ, NAV, ROOM, SIGNALS, SMUG, VOICE_RANGE, Session
    from .sim import billiards
else:
    from cell_block import GAME as CELL_BLOCK_GAME
    from cell_block import CellBlockSession
    from session import HZ, NAV, ROOM, SIGNALS, SMUG, VOICE_RANGE, Session
    from sim import billiards


ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
MAX_ROOMS = 64
INVITE_TIMEOUT = 600
IDLE_TIMEOUT = 900
SEND_TIMEOUT = 3
HELD = ("left", "right", "up", "down", "crouch", "use", "focus")
PRESSED = (
    "assist",
    "map",
    "signal",
    "use",
    "drop",
    "cover",
    "repair",
    "cycle_slot",
    "slot_5",
    "slot_6",
    "toggle_guards",
    "toggle_doors",
    *SIGNALS,
)
PCM = struct.Struct("<320h")  # 20 ms of signed mono PCM at 16 kHz.
SILENCE_RMS = 0.003 * 32767  # Same threshold as the microphone in voice.gd.


def decode(message):
    if not isinstance(message, str):
        raise ValueError("Expected text")
    data = json.loads(message)
    if not isinstance(data, dict):
        raise ValueError("Expected an object")
    return data


async def error(socket, message):
    with suppress(ConnectionClosed, asyncio.TimeoutError):
        await asyncio.wait_for(socket.send(json.dumps({"type": "error", "message": message})), 1)
    # A client polling after the close handshake may only see the reason.
    await socket.close(code=4000, reason=message)


class Controls:
    """Keep the latest direction but consume button presses only once per tick."""

    def __init__(self):
        self.held = []
        self.presses = []
        self.last_input = self.speaking_until = 0

    def update(self, data, now):
        held = data.get("held", [])
        presses = data.get("press", [])
        if (
            data.get("type") != "input"
            or not isinstance(held, list)
            or not isinstance(presses, list)
            or len(held) > 16
            or len(presses) > 16
            or any(key not in HELD for key in held)
            or any(key not in PRESSED and not billiards.shot(key) for key in presses)
        ):
            raise ValueError("Invalid input")
        self.held = held
        self.presses.extend(presses)
        if len(self.presses) > 32:
            raise ValueError("Too many button presses")
        self.last_input = now

    def frame(self, now):
        # Don't leave a character walking or pulling a lever during a network stall.
        held = self.held.copy() if now - self.last_input < 0.5 else []
        if now < self.speaking_until:
            held.append("noise")
        presses, self.presses = self.presses, []
        return {"held": held, "press": presses}


class Match:
    session_type = Session

    def __init__(self, host, guest):
        self.sockets = {NAV: host, SMUG: guest}
        self.controls = {role: Controls() for role in self.sockets}
        self.session = self.session_type()
        self.session.tick({"menu": "play"})
        self.menu = ""
        self.last_activity = time.monotonic()

    async def publish(self, ready=False):
        snapshot = self.session.snapshot()
        if ready:
            snapshot.update(type="ready", room=ROOM)
        for role, socket in self.sockets.items():
            other = SMUG if role == NAV else NAV
            # Only the pose and shared objectives are public. The other player's
            # tattoo, panel, received signals and feedback never cross the wire.
            hud = snapshot["hud"]
            public = {key: hud[other][key] for key in ("crouch", "holding", "exit")}
            view = {**snapshot, "role": role, "hud": {role: hud[role], other: public}}
            # A stalled reader must not freeze its partner or keep a room forever.
            await asyncio.wait_for(
                socket.send(json.dumps(view, separators=(",", ":"))), SEND_TIMEOUT
            )

    async def voice(self, role, packet, now):
        if len(packet) != PCM.size:
            raise ValueError("Invalid audio frame")
        game = self.session
        if game.mode != "play" or game.recovery:
            return
        # Check actual energy, independent of the listener's location. A player
        # can attract the patrol even when their partner is too far away to hear.
        samples = PCM.unpack(packet)
        if sum(s * s for s in samples) >= len(samples) * SILENCE_RMS**2:
            self.controls[role].speaking_until = now + 0.12
            self.last_activity = now
        other = SMUG if role == NAV else NAV
        distance = math.dist(game.players[role].pos, game.players[other].pos)
        if distance >= VOICE_RANGE:
            return
        gain = 1 - (distance / VOICE_RANGE) ** 2
        if not game.visible():
            gain *= 0.35
        await self.sockets[other].send(bytes([max(1, round(255 * gain))]) + packet)

    async def receive(self, role):
        # Allow bursts from slow renderers, but bound work and audio bandwidth.
        window = time.monotonic()
        audio = messages = 0
        async for message in self.sockets[role]:
            now = time.monotonic()
            if now - window >= 1:
                window = now
                audio = messages = 0
            messages += 1
            if messages > 160:
                raise ValueError("Message rate exceeded")
            if isinstance(message, bytes):
                audio += 1
                if audio <= 65:
                    await self.voice(role, message, now)
                continue
            data = decode(message)
            menu = data.get("menu", "")
            if menu not in ("", "play", "pause", "restart"):
                raise ValueError("Invalid menu action")
            self.controls[role].update(data, now)
            if menu or data.get("held") or data.get("press"):
                self.last_activity = now
            if menu:
                self.menu = menu

    async def simulate(self):
        deadline = time.monotonic()
        tick = 0
        while True:
            # Cap catch-up after a stall. Neither client's send rate drives time.
            deadline = max(deadline + 1 / HZ, time.monotonic() - 0.1)
            await asyncio.sleep(max(0, deadline - time.monotonic()))
            now = time.monotonic()
            if now - self.last_activity > IDLE_TIMEOUT:
                return "Room closed after 15 minutes of inactivity."
            inputs = {role: controls.frame(now) for role, controls in self.controls.items()}
            inputs["menu"], self.menu = self.menu, ""
            previous = self.session.mode
            self.session.tick(inputs)
            if previous != self.session.mode:
                self.controls = {role: Controls() for role in self.sockets}
            tick += 1
            if tick % 2 == 0:
                await self.publish()

    async def run(self):
        tasks = []
        reason = "Your partner disconnected. Create a new room to play again."
        try:
            await self.publish(ready=True)
            tasks = [asyncio.create_task(self.receive(role)) for role in self.sockets]
            tasks.append(asyncio.create_task(self.simulate()))
            done, _ = await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
            for task in done:
                reason = task.result() or reason
        except TimeoutError:
            reason = "Room closed because a connection stalled."
        except ConnectionClosed:
            pass
        except (ValueError, RecursionError):
            reason = "Room closed because a client sent invalid data."
        finally:
            for task in tasks:
                task.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)
        return reason


class CellBlockMatch(Match):
    session_type = CellBlockSession

    async def publish(self, ready=False):
        for role, socket in self.sockets.items():
            view = self.session.view(role)
            view["type"] = "ready" if ready else "state"
            await asyncio.wait_for(
                socket.send(json.dumps(view, separators=(",", ":"))), SEND_TIMEOUT
            )

    async def voice(self, role, packet, now):
        if len(packet) != PCM.size:
            raise ValueError("Invalid audio frame")
        game = self.session
        if game.mode != "play":
            return
        samples = PCM.unpack(packet)
        if sum(s * s for s in samples) >= len(samples) * SILENCE_RMS**2:
            self.controls[role].speaking_until = now + 0.16
            self.last_activity = now
        other = SMUG if role == NAV else NAV
        clarity, _ = game.voice_clarity(role, other)
        if clarity <= 0.0:
            return
        await self.sockets[other].send(bytes([max(1, round(255 * clarity))]) + packet)


ROOM_TYPES = {"": Match, CELL_BLOCK_GAME: CellBlockMatch}


class Lobby:
    def __init__(self):
        self.rooms = {}

    async def handle(self, socket):
        try:
            message = decode(await asyncio.wait_for(socket.recv(), 10))
            game = message.get("game", "")
            if not isinstance(game, str) or game not in ROOM_TYPES:
                await error(socket, "This server does not support that game version.")
                return
            if message.get("type") == "create":
                await self.host(socket, game)
                return
            if message.get("type") == "join" and isinstance(message.get("code"), str):
                room = self.rooms.get(message["code"].strip().upper())
                if room is None or room[1].done():
                    await error(socket, "Room not found, expired or already full.")
                    return
                room_game, guest = room
                if game != room_game:
                    await error(socket, "Use the same game version as the host.")
                    return
                # Claim the seat before yielding. Only the host handler runs
                # the match and reads game messages from both sockets.
                guest.set_result(socket)
                await socket.wait_closed()
                return
            await error(socket, "Create a room or enter an invitation code.")
        except (TimeoutError, ValueError, RecursionError):
            await error(socket, "Invalid or missing room request.")
        except ConnectionClosed:
            pass

    async def host(self, socket, game):
        if len(self.rooms) >= MAX_ROOMS:
            await error(socket, "Server full. Try again later.")
            return
        while True:
            code = "".join(secrets.choice(ALPHABET) for _ in range(6))
            if code not in self.rooms:
                break
        guest = asyncio.get_running_loop().create_future()
        self.rooms[code] = game, guest
        closed = asyncio.create_task(socket.wait_closed())
        reason = "Invitation expired. Create a new room."
        try:
            await asyncio.wait_for(
                socket.send(json.dumps({"type": "waiting", "code": code})), SEND_TIMEOUT
            )
            await asyncio.wait(
                [closed, guest], timeout=INVITE_TIMEOUT, return_when=asyncio.FIRST_COMPLETED
            )
            if guest.done():
                reason = await ROOM_TYPES[game](socket, guest.result()).run()
        finally:
            del self.rooms[code]
            closed.cancel()
            peers = [socket, guest.result()] if guest.done() else [socket]
            await asyncio.gather(*(error(peer, reason) for peer in peers))


def listen(host, port, tls=None, lobby=None):
    lobby = lobby or Lobby()
    return serve(
        lobby.handle,
        host,
        port,
        ssl=tls,
        compression=None,
        max_size=2048,
        max_queue=16,
        ping_interval=10,
        ping_timeout=10,
        close_timeout=2,
    )


async def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--cert", help="TLS certificate chain in PEM format")
    parser.add_argument("--key", help="TLS private key in PEM format")
    args = parser.parse_args()
    tls = None
    if args.cert or args.key:
        if not (args.cert and args.key):
            parser.error("--cert and --key must be supplied together")
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(args.cert, args.key)
    async with listen(args.host, args.port, tls) as server:
        print(
            f"Lock’em Up listening on {'wss' if tls else 'ws'}://{args.host}:{args.port}",
            flush=True,
        )
        await server.serve_forever()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        pass
