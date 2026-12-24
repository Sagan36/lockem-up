# Project references

This file records external assets and other sourced material used in Lock’em Up. Each entry includes the creator, source, license, project use, and any changes made for the game.

## Industrial visual identity

| Material | Project use | Creator and source | Usage and changes |
| --- | --- | --- | --- |
| Prison furniture and work areas | [Original transparent atlas](game/assets/industrial/shift-props.png) for the mine, gym, kitchen, workshop, crates, bunks and lockers in `cell_block_map.gd` | OpenAI ImageGen, generated for this project in this session, output `exec-51887624-e7dc-4965-84be-56d51d1271c4.png`. No public source URL. | Original generated artwork for project use. Stored unchanged. Godot selects nine atlas regions, scales and mirrors scenery at runtime. |
| Inmate kit | [Original 20-icon PNG](https://github.com/Sagan36/lockem-up/blob/feat/prison-redesign-and-new-mechanics/game/assets/industrial/inmate-kit.png), mapped in `pa_assets.gd` for the inventory, shop, world items, mining and lockpicking | Created and supplied by the project owner as `AIR_Screenshot_2026-12-24_21-10-39.png` in the project conversation. No separate public source URL. | The creator explicitly authorized use in this project and publication on GitHub on 2026-12-24. No separate redistribution license was granted. PNG stored unchanged. Godot selects and scales regions at runtime. |
| Shift tools and workstations | [Original transparent atlas](game/assets/industrial/shift-tools.png) used in world props, item drops, HUD, shop and work challenges via `pa_assets.gd` | OpenAI ImageGen, generated for this project in this session, output `exec-91789ece-988b-4153-8b8b-e4e021fec373.png`. No public source URL. | Original generated artwork for project use. Stored unchanged. Godot selects complementary items and workstation regions and scales them at runtime. |
| Lobby gallery illustration | `game/assets/industrial/lobby-gallery.png`, shown as the lobby background in `game/scripts/online/lobby.gd` | OpenAI ImageGen, generated for Lock'em Up in this project session. The source is the generation result in the conversation. | Original generated illustration. The game applies a contrast gradient and crops to the viewport. |
| Visual direction supplied by the requester | Cell architecture, prison uniforms, materials, lighting and HUD shapes | Four concept screenshots attached in the project conversation. Creator and public URL were not supplied. | Consulted as visual references. Pixel art, textures, models and UI from the attachments were not incorporated into the project. |

The ImageGen brief requested a wide, original, hand-inked prison gallery from a high three-quarter viewpoint. Solid cell partitions, one sliding barred doorway per cell, bunk beds, sinks and caged amber lamps establish the setting. The left third is dark for the interactive lobby. The lit right side uses worn concrete, charcoal steel and copper pipes. The illustration contains no text, people or UI.

## Quaternius character models and animation

| Asset | Project use | Creator and source | License | Project changes |
| --- | --- | --- | --- | --- |
| Man | `game/assets/quaternius/man.glb` is the Navigator and guard base in the 3D demo (`wing.gd`) and the lifter in the gym minigame (`minigame_3d.gd`). The game uses `Man_Idle` and `Man_Walk`. | Quaternius. [Asset page](https://poly.pizza/m/HMnuH5geEG) · [GLB download](https://static.poly.pizza/3746be88-6799-4817-929b-6bc067c47caa.glb) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Godot scales the model, applies role/uniform material overrides, adds a procedural guard cap and `crouch.gd` modifier, and loops the two clips. The source GLB is unchanged. |
| Casual Character | `game/assets/quaternius/casual.glb` is the Smuggler model in the 3D demo (`wing.gd`). The game uses `Idle` and `Walk`. | Quaternius. [Asset page](https://poly.pizza/m/kZ3DmIoGip) · [GLB download](https://static.poly.pizza/90a9e2d4-053f-42f1-99a2-8f5e1180ea7f.glb) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Godot scales the model, applies role material overrides and `crouch.gd` modifier, and loops the two clips. The source GLB is unchanged. |

## Prison Complex Builder

The publisher identifies these models as made with AI tools and releases them under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The GLBs under `game/assets/prison-complex-builder/` use floating-point mesh attributes for Godot compatibility. The concrete wall textures were converted from WebP to PNG and Godot extracted them as `concrete-wall_concrete.png` and `concrete-wall_painted.png`. [Pack page](https://3dassets.dev/packs/prison-complex-builder)

| Asset | Project use and changes | Creator and source |
| --- | --- | --- |
| Concrete wall straight | `concrete-wall.glb` tiles around the prison wing. The walls are lowered in game so the fixed cameras can see into the bays. | 3D Assets. [Asset page](https://3dassets.dev/assets/prison-complex-builder-concrete-wall-straight-2c9b8ebd) · [GLB download](https://cdn.3dassets.dev/assets/25583/v1/model.glb) |
| Cell wall with bars | `cell-bars.glb` forms the shared partition and both cell fronts. Godot scales sections to fit around the corridor doorways. | 3D Assets. [Asset page](https://3dassets.dev/assets/prison-complex-builder-cell-wall-with-bars-4b3bf102) · [GLB download](https://cdn.3dassets.dev/assets/25584/v1/model.glb) |
| Cell bunk | `cell-bunk.glb` furnishes both bays. The Python session supplies movement collision. | 3D Assets. [Asset page](https://3dassets.dev/assets/prison-complex-builder-cell-bunk-7838538a) · [GLB download](https://cdn.3dassets.dev/assets/25595/v1/model.glb) |
| Toilet sink combo | `toilet-sink.glb` furnishes both bays. The Python session supplies movement collision. | 3D Assets. [Asset page](https://3dassets.dev/assets/prison-complex-builder-toilet-sink-combo-446d20fd) · [GLB download](https://cdn.3dassets.dev/assets/25597/v1/model.glb) |

## Checkpoint demo

- **Quaternius characters**. The Navigator and Smuggler still use the original GLBs listed above. `game/scripts/world/crouch.gd` layers a crouch pose over the walk and idle animations. The patrol reuses the Man model and its walk and idle animations with a dark uniform and a cap built in `game/scripts/world/wing.gd`. The two source models are unchanged.
- **Prison Complex Builder**. The concrete wall also forms the opaque part of the central divider. The same source and CC0 terms apply.
- **Godot Engine 4.8**. The Linux package includes the unmodified portable x86_64 executable from the [Godot Engine contributors](https://godotengine.org/download/archive/4.8-stable/) ([direct Linux download](https://downloads.godotengine.org/?version=4.8&flavor=stable&slug=linux.x86_64.zip&platform=linux.64)). The file is renamed to `LockemUp.x86_64` and loads the adjacent PCK. [MIT license](https://godotengine.org/license/). `tools/notices.gd` writes the engine's full license and bundled third-party notices to `Godot-LICENSE.txt` in the package.
- **Godot Engine 4.8 for Windows**. The Windows x86_64 package uses the unmodified Standard executable from the [Godot Engine contributors](https://godotengine.org/download/archive/4.8-stable/) ([direct Windows download](https://downloads.godotengine.org/?flavor=stable&platform=windows.64&slug=win64.exe.zip&version=4.8)). It is renamed to `LockemUp.exe` and loads the adjacent `LockemUp.pck`. The package includes `Godot-LICENSE.txt`, with the [MIT license](https://godotengine.org/license/) and third-party notices generated by `tools/notices.gd`.

The tally icon, station geometry, signal shapes, interface and synthesized sound cues were created for this demo.

## Online server

- **Cloudflare Quick Tunnels** by Cloudflare, Inc. The [server setup guide](README.md#start-a-room-server) describes its optional temporary public address. The unmodified [`cloudflared` 2026.12.0 Windows executable](https://github.com/cloudflare/cloudflared/releases/download/2026.12.0/cloudflared-windows-amd64.exe) is installed separately for hosting or testing. It is not bundled with the game. [Apache 2.0 license](https://github.com/cloudflare/cloudflared/blob/2026.12.0/LICENSE) · [Service terms](https://www.cloudflare.com/terms-update/).
- **ngrok** by ngrok, Inc. The [server setup guide](README.md#start-a-room-server) describes its optional HTTP tunnel for a temporary public address. [Official agent and downloads](https://ngrok.com/download) · [Direct Windows x86_64 download](https://bin.ngrok.com/c/bNyj1mQVY4c/ngrok-v3-stable-windows-amd64.zip) · [WebSocket support](https://ngrok.com/docs/gateway/endpoints/http#websockets) · [Terms of service](https://ngrok.com/tos). Users install and run the agent separately. No ngrok code or binaries are modified or bundled.

- **websockets 16.0**, by Aymeric Augustin and contributors. The Python room server in `server/server.py` and the network tests in `server/tests/test_server.py` use the unmodified asyncio WebSocket implementation installed via `server/requirements.txt`. [Release on PyPI](https://pypi.org/project/websockets/16.0/) · [Source](https://github.com/python-websockets/websockets/tree/16.0) · [BSD 3-Clause license and copyright notice](https://github.com/python-websockets/websockets/blob/16.0/LICENSE). The dependency is installed separately with its upstream license and is not included in the Godot client.

## References for the multiplayer 2D plan

These sources inform the [development plan](docs/PLANO_DE_DESENVOLVIMENTO.md). The Kenney packs were reviewed as unmodified ZIPs outside the repository. The entries below record candidates for the 2D prototype.

| Source | Creator or publisher | Project use | License or usage |
| --- | --- | --- | --- |
| [Roguelike Modern City](https://kenney.nl/assets/roguelike-modern-city) · [Reviewed ZIP](https://lpc.opengameart.org/sites/default/files/Roguelike%20Modern%20City%20pack.zip) | Kenney | Candidate tileset for the new prison prototype. | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [Roguelike Characters](https://kenney.nl/assets/roguelike-characters) · [Reviewed ZIP](https://lpc.opengameart.org/sites/default/files/Roguelike%20Characters%20pack.zip) | Kenney | Candidate sprite bases for the Navigator, Smuggler and guard. | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| [The Escapists](https://www.team17.com/games/the-escapists) | Mouldy Toof Studios and Team17 | Reference for the overhead prison setting and patrol pacing. | Public product page cited for design research. The game's artwork, audio, levels and characters are proprietary. |
| [Godot 4.8 TileMapLayer](https://docs.godotengine.org/en/4.8/classes/class_tilemaplayer.html) | Juan Linietsky, Ariel Manzur and the Godot Engine community | Technical reference for the planned 2D scenes. | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| [A Way Out](https://hazelight.se/games/a-way-out) | Hazelight Studios, published by Electronic Arts | The development plan paraphrases the public overview when discussing two-player coordination. | Proprietary game. Use limited to citation and paraphrase of the public product page in the development plan. |
| [The Escapists 2](https://store.steampowered.com/app/641990/The_Escapists_2/) | Mouldy Toof Studios and Team17 Digital Ltd, published by Team17 Digital Ltd | Design research reference for prison routines, crafting, shops, underground digging, tool durability, and HUD ergonomics in [PLANO_DE_DESENVOLVIMENTO.md](docs/PLANO_DE_DESENVOLVIMENTO.md) and [MECANICAS.md](docs/MECANICAS.md). | Proprietary game. Use limited to design research citation; all artwork, UI, audio, maps and code in Lock’em Up are created independently. |
| [Prison Architect](https://www.paradoxinteractive.com/games/prison-architect/about) | Introversion Software, official product overview by Paradox Interactive | The development plan paraphrases the overview when discussing inmate circulation, incidents and Escape Mode. | Proprietary game. Use limited to citation and paraphrase of the public product page in the development plan. |
