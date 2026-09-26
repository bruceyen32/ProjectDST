# ProjectDST local development

## Godot

- Engine executable: `D:\GodotEngine\Godot_v4.6.1-stable_win64_console.exe`
- Use the console executable for automated checks so engine output is captured.

## Project-load check

Run this from the repository root after changing GDScript, scenes, or resources:

```powershell
& 'D:\GodotEngine\Godot_v4.6.1-stable_win64_console.exe' --headless --path . --editor --quit
```

The project may report errors when saving Godot editor settings under the user profile in sandboxed environments. Treat those as environment-level issues unless project parsing or script compilation also fails.

## Character art

Before generating, editing, packing, or integrating player-character art, read and follow [`docs/art/character-art-spec.md`](docs/art/character-art-spec.md). It is the canonical specification for the four protagonists across battle sprites, the departure camp, door-chamber back views, portraits, handedness, six-direction ordering, anchors, replaceability, and validation.

Do not infer a missing direction by mirroring another frame when equipment handedness or silhouette would change. Check the rendered direction itself, especially NW versus NE, and keep source art separate from packed runtime assets.
