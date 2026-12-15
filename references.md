# Project references

This file records external assets and other sourced material used in Lock’em Up. Each entry includes the creator, source, license, project use, and any changes made for the game.

## Quaternius character models and animation

| Asset | Project use | Creator and source | License | Project changes |
| --- | --- | --- | --- | --- |
| Man | `assets/quaternius/man.glb` is the Navigator model. The game uses `Man_Idle` and `Man_Walk`. | Quaternius. [Asset page](https://poly.pizza/m/HMnuH5geEG) · [GLB download](https://static.poly.pizza/3746be88-6799-4817-929b-6bc067c47caa.glb) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Godot scales the model, gives it a teal shirt, and loops the two clips. The source GLB is unchanged. |
| Casual Character | `assets/quaternius/casual.glb` is the Smuggler model. The game uses `Idle` and `Walk`. | Quaternius. [Asset page](https://poly.pizza/m/kZ3DmIoGip) · [GLB download](https://static.poly.pizza/90a9e2d4-053f-42f1-99a2-8f5e1180ea7f.glb) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Godot scales the model, gives it an orange shirt, and loops the two clips. The source GLB is unchanged. |

## Prison Complex Builder

The publisher identifies these models as made with AI tools and releases them under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The GLBs under `assets/prison-complex-builder/` use floating-point mesh attributes for Godot compatibility. The concrete wall textures were converted from WebP to PNG and Godot extracted them as `concrete-wall_concrete.png` and `concrete-wall_painted.png`. [Pack page](https://3dassets.dev/packs/prison-complex-builder)

| Asset | Project use and changes | Creator and source |
| --- | --- | --- |
| Concrete wall straight | `concrete-wall.glb` tiles around the prison wing. The walls are lowered in game so the fixed cameras can see into the bays. | 3D Assets. [Asset page](https://3dassets.dev/assets/prison-complex-builder-concrete-wall-straight-2c9b8ebd) · [GLB download](https://cdn.3dassets.dev/assets/25583/v1/model.glb) |
| Cell wall with bars | `cell-bars.glb` forms the shared partition and both cell fronts. Godot scales sections to fit around the corridor doorways. | 3D Assets. [Asset page](https://3dassets.dev/assets/prison-complex-builder-cell-wall-with-bars-4b3bf102) · [GLB download](https://cdn.3dassets.dev/assets/25584/v1/model.glb) |
| Cell bunk | `cell-bunk.glb` furnishes both bays. The Python session supplies movement collision. | 3D Assets. [Asset page](https://3dassets.dev/assets/prison-complex-builder-cell-bunk-7838538a) · [GLB download](https://cdn.3dassets.dev/assets/25595/v1/model.glb) |
| Toilet sink combo | `toilet-sink.glb` furnishes both bays. The Python session supplies movement collision. | 3D Assets. [Asset page](https://3dassets.dev/assets/prison-complex-builder-toilet-sink-combo-446d20fd) · [GLB download](https://cdn.3dassets.dev/assets/25597/v1/model.glb) |

## Checkpoint demo

- **Quaternius characters**. The Navigator and Smuggler still use the original GLBs listed above. `demo/crouch.gd` layers a crouch pose over the walk and idle animations. The patrol reuses the Man model and its walk and idle animations with a dark uniform and a cap built in `demo/wing.gd`. The two source models are unchanged.
- **Prison Complex Builder**. The concrete wall also forms the opaque part of the central divider. The same source and CC0 terms apply.
- **Godot Engine 4.8**. The Linux package includes the unmodified portable x86_64 executable from the [Godot Engine contributors](https://godotengine.org/download/archive/4.8-stable/) ([direct Linux download](https://downloads.godotengine.org/?version=4.8&flavor=stable&slug=linux.x86_64.zip&platform=linux.64)). The file is renamed to `LockemUp.x86_64` and loads the adjacent PCK. [MIT license](https://godotengine.org/license/). `scripts/notices.gd` writes the engine's full license and bundled third-party notices to `Godot-LICENSE.txt` in the package.

The tally icon, station geometry, signal shapes, interface and synthesized sound cues were created for this demo.

## Online server

- **ngrok** by ngrok, Inc. The [server setup guide](README.md#start-a-room-server) describes its optional HTTP tunnel for a temporary public address. [Official agent and downloads](https://ngrok.com/download) · [WebSocket support](https://ngrok.com/docs/gateway/endpoints/http#websockets) · [Terms of service](https://ngrok.com/tos). Users install and run the agent separately. No ngrok code or binaries are modified or bundled.

- **websockets 16.0**, by Aymeric Augustin and contributors. The Python room server in `demo/server.py` and the network tests in `tests/test_server.py` use the unmodified asyncio WebSocket implementation installed via `requirements.txt`. [Release on PyPI](https://pypi.org/project/websockets/16.0/) · [Source](https://github.com/python-websockets/websockets/tree/16.0) · [BSD 3-Clause license and copyright notice](https://github.com/python-websockets/websockets/blob/16.0/LICENSE). The dependency is installed separately with its upstream license and is not included in the Godot client.
