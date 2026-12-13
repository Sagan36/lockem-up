# Lock’em Up

A local stealth escape for two people sharing a keyboard. The Navigator sees a code. The Smuggler enters it. Both have to hold their levers for one second and reach the same exit.

## Play

- **Linux x86_64 package** — extract the whole ZIP and start `./LockemUp.x86_64` from the extracted folder. Leave `LockemUp.pck` and `demo/session.py` in place. If needed, run `chmod +x LockemUp.x86_64`.
- **Source project** — import `project.godot` in Godot 4.8 and press **F5**. Alternatively, run `godot --headless --import` once and then `godot --path .` at the repository root.
- **Both** — use Python 3.8+ on PATH (`python3` on Linux, `python` on Windows). The simulation uses only the standard library. The Linux package includes the engine. No server, connection or microphone is required.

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

## Short walkthrough

1. **Cell Block**. Press M on the left. The Navigator presses C and picks the matching symbol. The Smuggler opens the panel with Enter and copies the received symbol using J, K or L. If the code is wrong, the slots clear.
2. Walk down to A and B. One player sends NOW. Hold E and Enter together until the gates open. Walk through each doorway, then towards the middle of the green lift pad. Both players must enter.
3. **Service Gate**. Try a signal behind the concrete divider to see the blocked message. Move down to the bars and use the panel again. Relay the three symbols in order, waiting for each entry before sending the next. Crouch in the cells while the light passes.
4. Hold the levers together. Stay crouched until the patrol moves away from your gate. Stand, cross quickly, then walk below the guard towards the green exit. The game ends only once both players stand on the pad.
5. For a separate demonstration, press V or U when the HUD says **audible**. The patrol investigates the source. Being caught resets the active puzzle for both players. Cleared gates stay open. This build simulates noise and does not transmit audio.

## Verify and package

Run these commands from the repository root. The Godot test drives keyboard events through the main scene, including the Python process.

```sh
python3 -m unittest discover -s tests -v
godot --headless --import
godot --headless --script res://tests/playthrough.gd
```

To build the Linux ZIP, point `GODOT` at the official standalone Godot 4.8 Linux x86_64 executable. Use the actual binary because the packager copies it into the output alongside the exported PCK and its licenses. This packaging path works without export templates.

```sh
GODOT=/absolute/path/to/godot sh scripts/package_linux.sh
unzip build/LockemUp-Linux.zip -d build/check
build/check/LockemUp/LockemUp.x86_64 --headless --script "$PWD/tests/playthrough.gd"
```

See [the tracker](DEMO_TRACKER.md) for the scope of the checks and open playtests. [Credits](references.md) lists the assets and engine terms.
