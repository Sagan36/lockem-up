# Lock’em Up playable demo tracker

- **Checkpoint** — 17 December 2026
- **Last updated** — 13 December 2026
- **Current state** — Two animated players can move between furnished cells through a shared corridor. The window switches between split and shared views as the players move.
- **Next task** — D02, add role interactions and silent signals.

Based on *GameDesignDocument_DDJ.pdf*, pp. 1–3. The checkpoint date and gameplay requirements come from the design document. The demo uses local split-screen as requested. The task order, tutorial layout, and treatment of lockpicking below are implementation choices for the demo.

## What exists today

| Area | Status | Evidence |
| --- | --- | --- |
| Godot project | Present | `project.godot` declares Godot 4.8 and Forward Plus. The project icon is present. |
| Game entry point and input | Verified | `project.godot` starts `demo/main.tscn`. `demo/main.gd` switches between split and shared 2.5D cameras. The Navigator uses WASD and the Smuggler uses the numpad. |
| Session and movement | Verified locally | `demo/session.py` starts both roles and owns spawn points, movement, collision, and shared player positions. Godot communicates with Python through a local process pipe. |
| Animated characters | Verified locally | Both Quaternius models turn with movement, walk while their position changes, and return to idle when it stops. Sources and licenses are in [references.md](references.md). |
| Prison walls and furniture | Verified locally | Two furnished cells have barred fronts and doorways onto a walkable corridor. The Python session blocks movement through the bars and fixtures. Sources and conversion details are in [references.md](references.md). |
| Puzzle gameplay and export | Pending | Clues, signals, guard, puzzles, and exit are listed in the checklist. The current build runs from the Godot editor. |

## Run the current build

1. Open `project.godot` in Godot 4.8 and press **F5**. The project opens directly into local co-op and starts Python 3 from the system `PATH`.
2. The **Navigator** plays on the left with **WASD**. The **Smuggler** plays on the right with **numpad 8** (up), **4** (left), **5** (down), and **6** (right). Both can move at the same time.
3. Walk out through the gap in the cell front and across the corridor to enter the other cell. The cameras merge as the players approach and split again when they separate.

## What the demo should play like

Two players share a greybox prison wing, each with a fixed 2.5D view of their bay. The Navigator reads a private clue using their tattoo map, and the Smuggler enters the symbols on a panel. A safe tutorial teaches one symbol and then a paired lever hold. In the Service Gate, the barred partition divides the players but lets them see and signal to each other. The Navigator reads a three-symbol sequence, the Smuggler enters it, and both hold their levers for one overlapping second after coordinating with `NOW`. Both gates open and the team wins when both players reach the shared exit.

The guard adds a choice in the Service Gate. Players can pass symbols one at a time through the bars, wait for the patrol to move away, or, once voice is ready, relay the whole sequence quickly at the risk of being heard. The full route must work with microphones off.

## Implementation checklist

Work down the checklist in order unless a task can be picked up without its predecessor. `Core` gets the escape playable. `Checkpoint` adds the patrol, feedback and verification for the walkthrough. Voice is tracked separately because the GDD allows a fallback for the checkpoint.

- [x] **D01 · Session and movement** (Core). Start both roles in one window with separate spawns, fixed 2.5D split-screen cameras, and collision. Verify each keyboard layout controls its own character and that both layouts work at the same time.
  - Evidence / handoff — Ran the visible split-screen scene on Godot 4.8 and verified separate WASD and numpad movement, all four numpad directions, and simultaneous input. The Python simulation check verified collision against the center partition and outer walls and clean process shutdown.
- [ ] **D02 · Role interactions and signals** (Core). Add `M` for the Navigator’s private map and role-gated `E` interactions. Use `C` to pick and send one of three symbols or `NOW`. Confirm symbols reach the other player through the bars with line of sight, fail with clear sender feedback when sight is blocked, and appear as the recipient’s last signal on success.
  - Evidence / handoff — —
- [ ] **D03 · Safe tutorial** (Core). Build a one-symbol exchange followed by two levers, with no patrol in the tutorial. Confirm that two players can learn and complete it with signals alone and that either player alone cannot complete the hold.
  - Evidence / handoff — —
- [ ] **D04 · Service Gate and exit** (Core). Build the two bays, private three-symbol clue, Smuggler panel, two levers, two gates and shared exit. Wrong code clears the slots, correct code arms the levers, and releasing either lever before one overlapping second clears progress. Confirm both gates open together, holding alone cannot open them, and one player in the exit cannot trigger the win.
  - Evidence / handoff — —
- [ ] **D05 · Guard patrol and shared reset** (Checkpoint). Add one predictable guard in the Service Gate area, player detection, and a shared capture reset. Confirm a capture restores both players to the current checkpoint, resets the patrol and active puzzle state, and preserves cleared puzzles. Repeat after clearing the tutorial.
  - Evidence / handoff — —
- [ ] **D06 · HUD and demo controls** (Checkpoint). Show role-specific prompts, last signal, failed signal, puzzle feedback and shared lever progress. Use text or icons alongside color. Add crouch and an `Esc` menu. Confirm both players can tell what state the gate and guard are in and can restart a run. Add voice range and hearing risk alongside the voice or noise work.
  - Evidence / handoff — —
- [ ] **D07 · Proximity voice and noise** (Voice). Add push-to-talk on `V`, proximity audio, a hearing-risk cue, and guard investigation of speaking. Check safe and risky voice from both sides of the bars and confirm the guard reaction is shared. If voice slips, use a temporary developer noise-test input to exercise investigation. Keep D07 open until actual voice works.
  - Evidence / handoff — —
- [ ] **D08 · Two-player checkpoint walkthrough** (Checkpoint). Verify the launch steps and run fresh split-screen playthroughs using the checklist below. Record the build or revision and results. Prepare a short live walkthrough that shows the two roles, a silent solution and, if ready, one voice-triggered investigation.
  - Evidence / handoff — —
- [ ] **D09 · First-time playtests** (Validation). Playtest with at least three new pairs, including one signals-only pair. Record completion, time to first successful exchange, missed signals, captures, and requests for help. Aim for two pairs to finish without facilitator help, the signals-only pair to finish both puzzles, and each player to explain their role and when voice is risky. Tune cues or patrol timing if pairs stall.
  - Evidence / handoff — —

### Implementation notes

- Use the Python session to validate role permissions and own code entry, lever timing, guard state, checkpoint resets, gates, and the shared win. Show each player their own HUD and keep the Navigator’s clue in the left pane.
- Use WASD for the Navigator and numpad 8/4/5/6 for the Smuggler. Bind each player’s interactions and signals separately when implementing them so both can act at the same time. Keep `M` for the Navigator map and `Esc` for the shared menu.
- The GDD describes paper-clip lockpicking. For the checkpoint, the Smuggler’s panel and lever give that role its required contribution. Revisit the paper-clip minigame after the two puzzles and shared exit work reliably.
- Leave additional classes, walkie-talkies, general inventory, extra items, day/night, alternate routes and endings, and combat outside the checkpoint scope. Use simple greybox geometry so time goes into the two-player run.

## Split-screen release checks

- [ ] With microphones off, finish the tutorial, relay all three Service Gate symbols through the bars, open both gates, and win together.
- [ ] Block line of sight and verify the signal fails visibly. Restore sight and verify the recipient sees the next signal.
- [ ] Enter a wrong code, then a correct one. Try one lever, then an early release with both levers. Complete a full one-second overlap and check progress and gate state in both panes.
- [ ] Reach the exit with one player first. Check that the win appears for both players once the second arrives.
- [ ] Trigger a guard capture during the Service Gate. Check that both players recover at the checkpoint, the active puzzle and patrol reset, and the tutorial remains cleared.
- [ ] If showing voice, check that communicating outside the guard’s hearing range is safe and speaking nearby triggers an investigation. Record whether the test used real voice or the temporary noise input.
- [ ] Restart and run the escape again from a fresh session.

## Handoff for the next agent

1. Read the current state and take the next unfinished task whose dependencies are ready. If work starts or hits a blocker, note it in that task’s evidence line and keep the checkbox open.
2. Before checking off a task, run its acceptance check. Add the changed files or revision, how it was verified, and any remaining gap. Update `Last updated`, `Current state`, and `Next task`. Mark release checks only after they run on the current demo build.
3. Keep the latest useful handoff below. Include the latest verified run, any blockers, and the next concrete action so another agent can resume without the original chat.

**Latest handoff · 13 December 2026** — Tested the Navigator’s route through both doorways and verified the camera merges, frames both players, and splits again as they separate. Start D02 with a Navigator-only map and role-checked interactions. Keep private clues on a player-specific overlay so the shared camera can show both players without displaying the Navigator’s clue to the other player.
