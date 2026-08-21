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
