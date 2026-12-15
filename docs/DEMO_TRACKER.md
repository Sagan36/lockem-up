# Lock’em Up playable demo tracker

- **Checkpoint** — 17 December 2026
- **Last updated** — 15 December 2026
- **Current state** — Local and online co-op both support the complete escape. Online rooms have invite codes, separate views and push-to-talk voice. Local co-op retains simulated noise.
- **Next task** — Verify microphone quality and guard reactions with a pair on separate networks, then run D09 with fresh pairs.

Based on *GameDesignDocument_DDJ.pdf*, pp. 1–3. The checkpoint date and gameplay requirements come from the design document. The demo uses local split-screen as requested. The task order, tutorial layout, and treatment of lockpicking below are implementation choices for the demo.

## What exists today

| Area | Status | Evidence |
| --- | --- | --- |
| Godot project | Present | `game/project.godot` targets Godot 4.8 with the Compatibility renderer for classroom hardware. The project icon is present. |
| Game entry point and input | Verified | `game/project.godot` starts `game/scenes/main.tscn`. `game/scripts/main.gd` switches between split and shared 2.5D cameras. The Navigator uses WASD and the Smuggler uses the numpad. |
| Session and movement | Verified locally | `server/session.py` starts both roles and owns spawn points, movement, collision, and shared player positions. Godot communicates with Python through a local process pipe. |
| Animated characters | Verified locally | Both Quaternius models turn with movement, walk while their position changes, and return to idle when it stops. Sources and licenses are in [references.md](../references.md). |
| Prison walls and furniture | Verified locally | Two furnished cells have barred fronts and doorways onto a walkable corridor. The Python session blocks movement through the bars and fixtures. Sources and conversion details are in [references.md](../references.md). |
| Puzzle gameplay and export | Verified headlessly | Both stages, pause, recovery and replay passed with the Linux PCK, bundled Godot binary and adjacent Python script. See [the launch guide](../README.md). |

## Run the current build

1. Extract the entire Linux package and run `./LockemUp.x86_64`, or import `game/project.godot` in Godot 4.8 and press **F5**.
2. Press **O** for [online rooms and voice](../README.md#online-rooms). Both players use WASD. Press **Enter** for local co-op with Python 3.8+ on PATH. Local P1 uses WASD and P2 uses arrows or the numeric keypad.
3. Complete the safe exchange, open the lift gates and enter together. At the Service Gate, move beyond the solid screen before sending signals. Stay crouched inside the cells while the light passes, then cross separately as each route clears.

## What the demo should play like

Two players share a greybox prison wing, each with a fixed 2.5D view of their bay. The Navigator reads a private clue using their tattoo map, and the Smuggler enters the symbols on a panel. A safe tutorial teaches one symbol and then a paired lever hold. In the Service Gate, the barred partition divides the players but lets them see and signal to each other. The Navigator reads a three-symbol sequence, the Smuggler enters it, and both hold their levers for one overlapping second after coordinating with `NOW`. Both gates open and the team wins when both players reach the shared exit.

The guard adds a choice in the Service Gate. Players can pass symbols one at a time through the bars, wait for the patrol to move away, or, once voice is ready, relay the whole sequence quickly at the risk of being heard. The full route must work with microphones off.

## Implementation checklist

Work down the checklist in order unless a task can be picked up without its predecessor. `Core` gets the escape playable. `Checkpoint` adds the patrol, feedback and verification for the walkthrough. Voice is tracked separately because the GDD allows a fallback for the checkpoint.

- [x] **D01 · Session and movement** (Core). Start both roles in one window with separate spawns, fixed 2.5D split-screen cameras, and collision. Verify each keyboard layout controls its own character and that both layouts work at the same time.
  - Evidence / handoff — Ran the visible split-screen scene on Godot 4.8 and verified separate WASD and numpad movement, all four numpad directions, and simultaneous input. The Python simulation check verified collision against the center partition and outer walls and clean process shutdown.
- [x] **D02 · Role interactions and signals** (Core). Add `M` for the Navigator’s private map and role-gated `E` interactions. Use `C` to pick and send one of three symbols or `NOW`. Confirm symbols reach the other player through the bars with line of sight, fail with clear sender feedback when sight is blocked, and appear as the recipient’s last signal on success.
  - Evidence / handoff — `game/scripts/controls.gd`, `server/session.py`, `game/scripts/ui/overlay.gd`. Unit tests verify role checks, including absence of the clue from the Smuggler HUD. The Godot test blocks a signal, restores sight, then checks the received shapes and NOW.
- [x] **D03 · Safe tutorial** (Core). Build a one-symbol exchange followed by two levers, with no patrol in the tutorial. Confirm that two players can learn and complete it with signals alone and that either player alone cannot complete the hold.
  - Evidence / handoff — `server/tests/test_session.py` runs all three tutorial symbols with all six Service Gate permutations. The Godot walkthrough also holds A alone and checks the locked state before continuing.
- [x] **D04 · Service Gate and exit** (Core). Build the two bays, private three-symbol clue, Smuggler panel, two levers, two gates and shared exit. Wrong code clears the slots, correct code arms the levers, and releasing either lever before one overlapping second clears progress. Confirm both gates open together, holding alone cannot open them, and one player in the exit cannot trigger the win.
  - Evidence / handoff — `game/tests/playthrough.gd` sends wrong and correct codes via both keyboard layouts, checks early release, both gate transforms, the first arrival and final win. The Python timing test releases on tick 59, then succeeds on tick 60.
- [x] **D05 · Guard patrol and shared reset** (Checkpoint). Add one predictable guard in the Service Gate area, player detection, and a shared capture reset. Confirm a capture restores both players to the current checkpoint, resets the patrol and active puzzle state, and preserves cleared puzzles. Repeat after clearing the tutorial.
  - Evidence / handoff — `server/session.py` and `game/scripts/world/wing.gd`. An induced capture in the Godot test returns the pair to stage two. Unit tests check the exact spawn points, slots, patrol and gate state, including capture after unlocking.
- [x] **D06 · HUD and demo controls** (Checkpoint). Show role-specific prompts, last signal, failed signal, puzzle feedback and shared lever progress. Use text or icons alongside color. Add crouch and an `Esc` menu. Confirm both players can tell what state the gate and guard are in and can restart a run. Add voice range and hearing risk alongside the voice or noise work.
  - Evidence / handoff — `game/scripts/ui/overlay.gd`, `game/scripts/world/crouch.gd`, `game/scripts/audio/cues.gd`. Checked menu input, HUD state, projection coordinates and stance changes in headless Godot. Feedback includes words and shapes. Visual and audio review on the presentation machine remains.
- [ ] **D07 · Proximity voice and noise** (Voice). Add push-to-talk on `V`, proximity audio, a hearing-risk cue, and guard investigation of speaking. Check safe and risky voice from both sides of the bars and confirm the guard reaction is shared. If voice slips, use a temporary developer noise-test input to exercise investigation. Keep D07 open until actual voice works.
  - Evidence / handoff — Online clients capture and relay audio while V is held. The server applies range, cover and guard hearing. A generated tone passed through the Godot audio bus, WSS loopback and partner playback. Tests cover silence, distance, occlusion, investigation and room isolation. Confirm with physical microphones before closing the live voice check.
- [x] **D08 · Two-player checkpoint walkthrough** (Checkpoint). Verify the launch steps and run fresh split-screen playthroughs using the checklist below. Record the build or revision and results. Prepare a short live walkthrough that shows the two roles, a silent solution and, if ready, one voice-triggered investigation.
  - Evidence / handoff — [Live walkthrough](../README.md). `game/tests/playthrough.gd` drove two complete headless co-op runs, including restart, using the extracted Linux package. One used simulated noise and one capture, the other used signals only and zero captures. No human playtest is implied.
- [ ] **D09 · First-time playtests** (Validation). Playtest with at least three new pairs, including one signals-only pair. Record completion, time to first successful exchange, missed signals, captures, and requests for help. Aim for two pairs to finish without facilitator help, the signals-only pair to finish both puzzles, and each player to explain their role and when voice is risky. Tune cues or patrol timing if pairs stall.
  - Evidence / handoff — Pending human playtests. The victory screen records elapsed time, first signal, successful and blocked signals, and captures. Record help requests and the debrief separately.

### Implementation notes

- Use the Python session to validate role permissions and own code entry, lever timing, guard state, checkpoint resets, gates, and the shared win. Show each player their own HUD and keep the Navigator’s clue in the left pane.
- Use WASD for the Navigator and numpad 8/4/5/6 for the Smuggler. Bind each player’s interactions and signals separately when implementing them so both can act at the same time. Keep `M` for the Navigator map and `Esc` for the shared menu.
- The GDD describes paper-clip lockpicking. For the checkpoint, the Smuggler’s panel and lever give that role its required contribution. Revisit the paper-clip minigame after the two puzzles and shared exit work reliably.
- Leave additional classes, walkie-talkies, general inventory, extra items, day/night, alternate routes and endings, and combat outside the checkpoint scope. Use simple greybox geometry so time goes into the two-player run.

## Split-screen release checks

The checks below ran against build `59a52323be56` (Linux PCK SHA-256 prefix, Godot 4.8 stable). The automated route uses the main scene, keyboard events and Python child process. The display server was unavailable. The tests verify game and HUD state and do not assess final GPU output, physical keyboard rollover or sound quality.

- [x] Solve both puzzles and win with only in-game signals.
- [x] Reject a blocked signal, restore sight and confirm receipt of the next signal.
- [x] Check wrong and correct codes, a solo lever, early release and full overlap.
- [x] Wait for the second player before leaving each stage.
- [x] Recover both players at the Service Gate after capture without repeating the tutorial.
- [x] Check safe and risky simulated noise. Live voice remains open in D07.
- [x] Restart from victory, finish again and check mouse controls and focus pause.
- [ ] Visually inspect both panes, patrol light, shadows and menus on the presentation machine. Listen to the cues and check the physical keyboard with both players.

## Handoff for the next agent

1. Read the current state and take the next unfinished task whose dependencies are ready. If work starts or hits a blocker, note it in that task’s evidence line and keep the checkbox open.
2. Before checking off a task, run its acceptance check. Add the changed files or revision, how it was verified, and any remaining gap. Update `Last updated`, `Current state`, and `Next task`. Mark release checks only after they run on the current demo build.
3. Keep the latest useful handoff below. Include the latest verified run, any blockers, and the next concrete action so another agent can resume without the original chat.

**Latest handoff · 15 December 2026** — Branch `codex/online-coop`. Two Godot clients completed the tutorial and Service Gate over local WSS with synthesized voice. The local walkthrough passed with both keyboard layouts. See the [README](../README.md) for server, test and package commands. The server is a separate process shared by both online clients.
