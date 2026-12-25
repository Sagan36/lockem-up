# Lock’em Up

A two-player online stealth escape in development. The playable 2D Cell Block starts with two prisoners in separate cells. Finding each other and opening the shared corridor are the first steps towards escaping the prison.

See the [team's setup and play guide (Português)](docs/COMO_EXECUTAR.md) for cloning the project, starting the server and testing with two clients.

## Play the 2D cell block prototype

Start the room server and open one game instance per player. The game opens directly to the Cell Block lobby. Use `ws://127.0.0.1:8765` in both instances to test on the same computer, or use the same public server address from two computers. The Navigator creates a room and shares the six-character code. The Smuggler joins with that code.

1. Use **WASD** to move and **E** near adjoining cell inmates (or through the shared wall) to talk and get story hints (**G** closes dialogue without dropping items). Stay crouched (**Q**) to shrink guard vision cones.
2. **Act 1 — Leave your cells:** when the West Wing Officer moves away, the Navigator opens door **n** with **E**. The Smuggler picks the **2-pin lock** on door **s** (hold **E** to lift each pin, release in the green zone; slipping rattles the door).
3. **Act 2 — Rewire the panel:** the Gallery Panel (**P**) starts severed. The Navigator grabs the **Copper Wire** along the south wall of the West Gallery (using the **Laundry Cart** with **E** to distract the officer if needed) and places it in the **Gallery Bars** pass-through slot. The Smuggler collects it from the East side.
4. **Act 2 — Relay the 3-symbol code:** visual hand signals only carry across the bars (**5-tile range**), not from the panel. Meet at the marked tiles by the central bars until the HUD shows **Partner in sight · Signals clear**. The Navigator reads the 3-symbol tattoo (**M**) and signals each symbol in order (**C**, then **1 / 2 / 3**). The Smuggler repairs the panel with **E**, opens it with **E**, and enters all 3 symbols in order to open gates **A** and **B**.
5. **Act 3 — Unbolt the Courtyard Gate:** walk through **A** and **B** into the lower corridor. When both players stand near the Courtyard Gate (**Y**), **hold E together** until the progress bar reaches 100%. The gate unlocks and the cell block sweep ends.
6. Head into the **Courtyard** and explore the prison. Crate stacks block line of sight and signals. South of the Courtyard lie the **Library** (west), **Mess Hall** (centre), and **Security** (east); talk to inmates (**E**) for clues about the **Metal Spoon** tunnel, **Boat Timber**, **Yard Gym**, **Pool Table** favors, and **Power Station** sabotage.
7. Open the Maintenance door from the Mess Hall or the Storage door from Security with **E** (or pick the **Library shortcut** lock with the **Service Key**). Maintenance and Storage connect to the **Perimeter**, **Coast**, and **Dock**.
8. Return to the cell block outside scheduled lock-ins. Ringed tiles mark places to regroup and signal. See the full [Level 1, NPCs & Guards guide (Português)](docs/NIVEL1_PUZZLES_NPCS_GUARDAS.md) for details.

## Life after the courtyard gate

The [prison redesign](docs/REDESIGN_DA_PRISAO.md) and [floor plan](docs/planta_prisao.html) describe the original layout proposal. Map v11 realigns the pool table, kitchen, office, power station and quarry entrance. It includes a second reading-room entrance, a dock patrol, solid furnishings and directional signs. White arrows indicate public routes, amber marks service corridors and red marks controlled areas. The minimap uses the same arrows. During freight deliveries either the inspection gate or the loading corridor leads to the quarry. A day starts after the reunion and lasts at most 15 real minutes. Roll call lasts 45 seconds, morning 210, meal call 35, lunch 75, afternoon 240, recreation 90, night call 45 and lockdown 160.

Hold **E** for half a second during a call to follow the escort. Movement cancels following. Both players arriving early shortens the call. A missed call triggers a search. Both players can press **E** beside their own beds to rest until morning. Moving cancels your vote. Use **Q+E** to reach the mattress stash.

Choose a shift at the courtyard board for a $3 task bonus. **E** starts an activity and **G** cancels. **F3** toggles assistance for work, locks and boxing. Visit reception for permits and confiscated goods, the clinic or bench to recover and the visiting room to buy or spend favors.

| Station | Requirement | How to play |
| --- | --- | --- |
| Quarry | Pickaxe and 10 energy | Strike three seams with **E** or click. Cash out or risk an extra strike for $5. |
| Yard garden and greenhouse | Garden trowel and 6 energy | Hold to raise flow, release to lower it. In the greenhouse switch valves with **1 / 2**. |
| Workshop and kitchen | 7 and 5 energy respectively | Release in the target range. Cool the press between strokes or match the requested portions. |
| Library | 10 energy | Repeat three flashes with **1 / 2 / 3** and select a clue. |
| Gym and boxing | 12 energy | Hold **E** to raise, release to lower, **1** to confirm. For boxing use **1 / 2 / 3** to block, dodge or hit. |
| Pool | Optional $5 wager with **1** | Drag back and release or aim with **A/D**, fine tune with **Q**, set power with **W/S** and shoot with **E**. Before shooting, **2** challenges Milo to a five-ball duel and **3** challenges the more accurate Slick Eddie. Reach three points first. A scratch or no contact awards the opponent a point, and a clean pot keeps the turn. Leaving forfeits the wager. |

Borrow a pickaxe free at the rack southwest of the ore cart. Leaving before a delivery returns the loan. After delivering stone for $18, return the pickaxe at the rack or changing room, or leave with it for **+30 heat**. During calls **H** returns the loan and following the escort also hands it back. Outside calls use **H** with tape to repair tools.

Dig in the Navigator's cell, then press **E** to descend. The north gallery needs a brace made with tape or $8. A partner can send one through the maintenance chute. The south gallery needs a pickaxe and has a sensor. Use **C** then **1 / 2 / 3** to signal between connected sectors. Both players must reach the coast. For the boat, disguise timber in the laundry, deliver it to the hull and keep one player fitting the plank while the other reads pressure and tests the lever. After alignment hold **E** on the hull while the second player presses and releases **E** at the lever. Keep the pressure in green for two seconds. Overpressure makes noise and resets the seal. Both must board.

The Navigator can toggle guards with **Ctrl+Shift+X** and force doors open with **Ctrl+Shift+O**. The second switch suspends escort and confinement for both players. Turning it off before reunion returns the players to their cells. Restart clears both switches.

During meal call inmates form two queues. Evening patrols reverse direction. Guards investigate missing supplies and uncovered tunnels. Sector alerts last 45 to 90 seconds depending on repeat offences. Roll call removes one strike. Talk to inmates and practise their interests to earn trust. At 60 trust, speaking to them grants one favour per inmate per day.

Near your partner check both selected items and press **G** to hand yours over. At a tray, **G** deposits and **E** collects. In boxing, click a response or use **1–3** before the timer expires. Three hits against you end the bout. In the library, watch the three flashes and click the matching plan pieces in order.

## Run from Rider

If you have the local Rider run configurations, open the repository in Rider, run **Lockem Up Server**, then run **Lockem Up** once for each player. For a fresh clone, use the [setup and play guide](docs/COMO_EXECUTAR.md). To edit scenes in Godot, open `game/project.godot`.

For multiplayer, follow [Play with a friend over the internet](#play-with-a-friend-over-the-internet).

## Play

- **Windows x86_64 package** — extract the whole ZIP and start `LockemUp.exe`. Keep `LockemUp.pck` next to the executable. Online players only need the game. The person hosting the rooms runs the Python server separately.
- **Linux x86_64 package** — extract the whole ZIP and start `./LockemUp.x86_64` from the extracted folder. Leave `LockemUp.pck` and `demo/session.py` in place. If needed, run `chmod +x LockemUp.x86_64`.
- **Source project** — import `game/project.godot` in Godot 4.8 and press **F5**. From the repository root, you can also run `godot --headless --path game --import` once and start the game with `godot --path game`.

## Online rooms

### Play with a friend over the internet

1. **Get the game onto both computers.** If your friend uses Windows x64, send them `LockemUp-Windows-x64.zip`. They extract the entire ZIP and open `LockemUp.exe`. Only the host needs to run the room server and tunnel.
2. **Start the server and tunnel.** In Rider, select **Lockem Up Server** and click **Run**. Then select **Lockem Up Internet (ngrok)** and click **Run**. Keep both running. If those configurations are unavailable, follow [Start a room server](#start-a-room-server) to use the terminal.
3. **Copy the public URL.** In the ngrok Run panel, look for `started tunnel` and copy the `https://` address after `url=`. Send that address to your friend. The default `ws://127.0.0.1:8765` is for testing two clients on the host's computer.
4. **Create and join the room.** Both players paste the same public URL into the Cell Block lobby. The host chooses **Create room** and sends the six-character code. The friend enters the code and chooses **Join room**. The match starts as soon as they join. The invitation expires after ten minutes or when the host leaves.

The host plays as the Navigator and the guest plays as the Smuggler. The game accepts public `https://` or `wss://` addresses. If someone disconnects, create a fresh room and share its new code.

### Start a room server

Run one server for both players from the repository root with Python 3.10+ and the pinned dependency. Keep the process running during play.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r server/requirements.txt
.venv/bin/python server/server.py
```

On Windows, run `.venv\Scripts\python.exe server/server.py` from the repository root after installing the dependency with that interpreter.

By default the service listens on loopback. For internet play choose one of these options.

- **Cloudflare Quick Tunnel** — with [cloudflared](https://developers.cloudflare.com/tunnel/downloads/) installed, run `cloudflared tunnel --no-autoupdate --protocol http2 --url http://127.0.0.1:8765` in a second terminal. Paste the generated `https://…trycloudflare.com` address into both games. Keep the tunnel and server running while you play. The address changes when you start a new tunnel. [Quick Tunnel documentation](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/)
- **Temporary address** — with an authenticated [ngrok agent](https://ngrok.com/docs/gateway/endpoints/http#websockets), run `ngrok http http://127.0.0.1:8765 --inspect=false` in a second terminal. Paste its public HTTPS address into both games. This publishes the room service through ngrok until you stop the tunnel with Ctrl+C.
- **Your own domain** — use a TLS reverse proxy with WebSocket upgrades to `127.0.0.1:8765`, or start the Python server directly with a publicly trusted certificate as shown below. Make the chosen TCP port reachable and point both clients at `wss://your-domain:8765`. Keep both connections on a single server process because rooms live in memory.

```sh
.venv/bin/python server/server.py --host 0.0.0.0 --port 8765 \
  --cert /path/to/fullchain.pem --key /path/to/privkey.pem
```

Set `LOCKEM_SERVER` before launching a client to prefill the address. The game accepts plain WS only on loopback.

## Legacy 2.5D checkpoint

Run `game/scenes/main.tscn` directly from the Godot editor, or use `godot --path game res://scenes/main.tscn`. Press **Enter** for the historical local checkpoint, which needs Python 3.8+ on PATH. Press **O** for the legacy online rooms with push-to-talk. **Esc** pauses and resumes. **R** restarts from pause or after winning. **F11** toggles full screen, **F2** toggles sound effects, and **X** quits from a menu.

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

### Legacy local walkthrough

1. **Cell Block**. Press M on the left. The Navigator presses C and picks the matching symbol. The Smuggler opens the panel with Enter and copies the received symbol using J, K or L. If the code is wrong, the slots clear.
2. Walk down to A and B. One player sends NOW. Hold E and Enter together until the gates open. Walk through each doorway, then towards the middle of the green lift pad. Both players must enter.
3. **Service Gate**. Try a signal behind the concrete divider to see the blocked message. Move down to the bars and use the panel again. Relay the three symbols in order, waiting for each entry before sending the next. Crouch in the cells while the light passes.
4. Hold the levers together. Stay crouched until the patrol moves away from your gate. Stand, cross quickly, then walk below the guard towards the green exit. The game ends only once both players stand on the pad.
5. For a separate demonstration, press V or U when the HUD says **audible**. The patrol investigates the source. Being caught resets the active puzzle for both players. Cleared gates stay open. This build simulates noise and does not transmit audio.

## Verify and package

Run these commands from the repository root with the server dependency installed. Both online playthroughs need a running room server. To test another address append `-- wss://your-domain:8765` to either online playthrough command. The legacy audio checks substitute a tone for microphone input.

```sh
.venv/bin/python -m unittest discover -s server/tests -v
godot --headless --path game --import
godot --headless --path game --script res://tests/cell_block_playthrough.gd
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
| `game/` | Godot project and export settings, with `scenes/`, `maps/`, `scripts/`, `assets/` and `tests/`. |
| `server/` | 2D cell block simulation (`cell_block.py`), legacy simulation (`session.py`), room server (`server.py`), dependencies and tests. |
| `tools/` | Tools for packaging the game and writing license notices. |
| `docs/` | Release play instructions, the [demo tracker](docs/DEMO_TRACKER.md), the [multiplayer 2D development plan](docs/PLANO_DE_DESENVOLVIMENTO.md), and the [Level 1, NPCs & Guards guide (Português)](docs/NIVEL1_PUZZLES_NPCS_GUARDAS.md). |

Generated packages go in `build/`. [Credits](references.md) lists the assets and engine terms.
