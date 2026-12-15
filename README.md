# Lock’em Up

A stealth escape for two people, online or sharing a keyboard. The Navigator sees a code. The Smuggler enters it. Both have to hold their levers for one second and reach the same exit.

## Run from Rider

Open the repository folder in Rider. If the local run configurations are set up, select **Lockem Up** and click **Run** to open the game. Press **Enter** for local co-op. To edit scenes in Godot, open `game/project.godot`.

For multiplayer, follow [Play with a friend over the internet](#play-with-a-friend-over-the-internet).

## Play

- **Windows x86_64 package** — extract the whole ZIP and start `LockemUp.exe`. Keep `LockemUp.pck` next to the executable. Online players only need the game. The person hosting the rooms runs the Python server separately.
- **Linux x86_64 package** — extract the whole ZIP and start `./LockemUp.x86_64` from the extracted folder. Leave `LockemUp.pck` and `demo/session.py` in place. If needed, run `chmod +x LockemUp.x86_64`.
- **Source project** — import `game/project.godot` in Godot 4.8 and press **F5**. From the repository root, you can also run `godot --headless --path game --import` once and start the game with `godot --path game`.
- **Online** — press **O**. Each client needs the game and a connection to the same room server. The server runs the simulation. Voice is optional.
- **Local** — press **Enter**. This mode needs Python 3.8+ on PATH (`python3` on Linux, `python` on Windows) and uses the standard library. It works offline.

## Online rooms

### Play with a friend over the internet

1. **Get the game onto both computers.** If your friend uses Windows x64, send them `LockemUp-Windows-x64.zip`. They extract the entire ZIP and open `LockemUp.exe`. Only the host needs to run the room server and tunnel.
2. **Start the server and tunnel.** In Rider, select **Lockem Up Server** and click **Run**. Then select **Lockem Up Internet (ngrok)** and click **Run**. Keep both running. If those configurations are unavailable, follow [Start a room server](#start-a-room-server) to use the terminal.
3. **Copy the public URL.** In the ngrok Run panel, look for `started tunnel` and copy the `https://` address after `url=`. Send that address to your friend. The default `ws://127.0.0.1:8765` is for testing two clients on the host's computer.
4. **Create and join the room.** Open **Lockem Up** in Rider. Both players press **O** and paste the same public URL into the server field. The host chooses **Create room** and sends the six-character code. The friend enters the code and chooses **Join room**. The match starts as soon as they join. The invitation expires after ten minutes or when the host leaves.

The host plays as the Navigator and the guest plays as the Smuggler. The game accepts public `https://` or `wss://` addresses. If someone disconnects, create a fresh room and share its new code.

### During the match

- Each player gets a full-width camera and their own HUD. The server only sends the tattoo to the Navigator. Both players use **WASD** to move, **Q** to crouch, **E** to interact or hold a lever, **C** then **1 / 2 / 3 / 4** for triangle, circle, square or NOW. Use **M** for the tattoo. At the orange panel, press **E** then **1 / 2 / 3** to enter symbols.
- Hold **V** to talk into the default microphone. Releasing V, losing focus, pausing or getting caught stops transmission. Volume drops with distance. Solid cover muffles speech and at 8.5 game units the server stops forwarding it. A guard within 6.5 units can still investigate. The HUD shows microphone status and risk. Both stages work with signals alone.
- **Esc** pauses for both players. **R** restarts from pause or victory. **X** from those menus leaves the room for both players. Idle rooms close after 15 minutes.

### Start a room server

Run one server for both players from the repository root with Python 3.10+ and the pinned dependency. Keep the process running during play.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r server/requirements.txt
.venv/bin/python server/server.py
```

By default the service listens on loopback. For internet play choose one of these options.

- **Cloudflare Quick Tunnel** — with [cloudflared](https://developers.cloudflare.com/tunnel/downloads/) installed, run `cloudflared tunnel --no-autoupdate --protocol http2 --url http://127.0.0.1:8765` in a second terminal. Paste the generated `https://…trycloudflare.com` address into both games. Keep the tunnel and server running while you play. The address changes when you start a new tunnel. [Quick Tunnel documentation](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/)
- **Temporary address** — with an authenticated [ngrok agent](https://ngrok.com/docs/gateway/endpoints/http#websockets), run `ngrok http http://127.0.0.1:8765 --inspect=false` in a second terminal. Paste its public HTTPS address into both games. This publishes the room service through ngrok until you stop the tunnel with Ctrl+C.
- **Your own domain** — use a TLS reverse proxy with WebSocket upgrades to `127.0.0.1:8765`, or start the Python server directly with a publicly trusted certificate as shown below. Make the chosen TCP port reachable and point both clients at `wss://your-domain:8765`. Keep both connections on a single server process because rooms live in memory.

```sh
.venv/bin/python server/server.py --host 0.0.0.0 --port 8765 \
  --cert /path/to/fullchain.pem --key /path/to/privkey.pem
```

Set `LOCKEM_SERVER` before launching a client to prefill the address. The game accepts plain WS only on loopback. Use a server you trust. TLS terminates at the server or proxy, which can read the audio. The room server relays 20 ms frames of 16 kHz mono PCM in memory and does not record them.

## Local controls

Press **Enter** to start. **Esc** pauses and resumes. **R** restarts from pause or after winning. **F11** toggles full screen, **F2** toggles sound effects, and **X** quits from a menu.

| Action | P1 · Navigator | P2 · Smuggler |
| --- | --- | --- |
| Move | W A S D | Arrow keys or Num 8 / 4 / 5 / 6 |
| Crouch | Hold Q or Ctrl | Hold Shift or Num decimal |
| Read tattoo / use panel | M | Enter or Num 0 near the orange panel |
| Choose a signal | C | P or Num + |
| Triangle / circle / square | 1 / 2 / 3 | J / K / L or Num 1 / 2 / 3 |
| NOW after opening signals | 4 | I or Num 9 |
| Hold lever | E | Enter or Num 0 |
| Simulate noise | V | U or Num minus |

Use Num Lock for the keypad. You can also click a symbol in an open menu. Each role has a separate HUD, even when the cameras merge. The tattoo is only drawn on the left. Both people can see the same physical screen.

## Local walkthrough

1. **Cell Block**. Press M on the left. The Navigator presses C and picks the matching symbol. The Smuggler opens the panel with Enter and copies the received symbol using J, K or L. If the code is wrong, the slots clear.
2. Walk down to A and B. One player sends NOW. Hold E and Enter together until the gates open. Walk through each doorway, then towards the middle of the green lift pad. Both players must enter.
3. **Service Gate**. Try a signal behind the concrete divider to see the blocked message. Move down to the bars and use the panel again. Relay the three symbols in order, waiting for each entry before sending the next. Crouch in the cells while the light passes.
4. Hold the levers together. Stay crouched until the patrol moves away from your gate. Stand, cross quickly, then walk below the guard towards the green exit. The game ends only once both players stand on the pad.
5. For a separate demonstration, press V or U when the HUD says **audible**. The patrol investigates the source. Being caught resets the active puzzle for both players. Cleared gates stay open. This build simulates noise and does not transmit audio.

## Verify and package

Run these commands from the repository root with the server dependency installed. The last test starts two game clients against a running server. To test another address append `-- wss://your-domain:8765` to that command. The audio checks substitute a tone for microphone input.

```sh
.venv/bin/python -m unittest discover -s server/tests -v
godot --headless --path game --import
godot --headless --path game --script res://tests/playthrough.gd
godot --headless --path game --script res://tests/voice_test.gd
godot --headless --path game --script res://tests/online_playthrough.gd
```

To build the Linux ZIP, point `GODOT` at the official standalone Godot 4.8 Linux x86_64 executable. Use the actual binary because the packager copies it into the output alongside the exported PCK and its licenses. This packaging path works without export templates.

```sh
GODOT=/absolute/path/to/godot sh tools/package_linux.sh
unzip build/LockemUp-Linux.zip -d build/check
build/check/LockemUp/LockemUp.x86_64 --headless --script "$PWD/game/tests/playthrough.gd"
```

## Project layout

| Folder | Contents |
| --- | --- |
| `game/` | Godot project and export settings, with `scenes/`, `scripts/`, `assets/` and `tests/`. |
| `server/` | Shared Python simulation (`session.py`), room server (`server.py`), dependencies and tests. |
| `tools/` | Tools for packaging the game and writing license notices. |
| `docs/` | Release play instructions, the [demo tracker](docs/DEMO_TRACKER.md) and the [multiplayer 2D development plan](docs/PLANO_DE_DESENVOLVIMENTO.md). |

Generated packages go in `build/`. [Credits](references.md) lists the assets and engine terms.
