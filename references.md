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
