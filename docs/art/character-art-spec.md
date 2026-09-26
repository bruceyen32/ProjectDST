# ProjectDST character art specification

This is the canonical guide for player-character art. Read it before generating, editing, packing, or integrating character assets. The current images are AI-generated provisional art and will eventually be replaced, so every implementation must remain data-driven and independently replaceable.

## Canonical party and identity

The fixed display order is warrior, mage, rogue, cleric.

| Runtime ID | Role / name | Required identity | Weapon handedness |
| --- | --- | --- | --- |
| `player_warrior` | Warrior / Eir | Young man, tousled chestnut hair, muted teal-green scarf/cape, brown leather with steel shoulder armor, round shield | Sword in anatomical right hand; shield in anatomical left hand |
| `player_mage` | Mage / Lena | Young woman, dark-brown high bun with long loose hair, navy robe with restrained gold constellations, blue-orb wooden staff; no pointed hat and no grey hair | Staff in anatomical left hand |
| `player_rogue` | Rogue / Kade | Adult man, short tousled dark-brown hair and short beard, rust-red scarf, dark brown/black leather armor, rope coil | Dagger in anatomical right hand |
| `player_cleric` | Cleric / Sister Lyra | Young woman, pale-blonde hair tied low, ivory robes, muted green short cape, travel and medical pouches, brass holy staff | Staff in anatomical left hand |

Project-local identity references are the `player_*_turnaround_source.png` files under each character's `assets/units/<unit_id>/battle/source/` directory. Use these instead of relying on files in Downloads or generated-image caches. The current approved battle sheets are also style references.

## Shared production rules

- Use transparent PNG with genuine alpha. Do not paint a checkerboard, floor, cast shadow, labels, grid, or scenery into a character cutout.
- Preserve the identity table above across every context. Class archetype shorthand must not replace the actual character: the mage is not an elderly pointed-hat wizard, and the rogue is not a generic hooded thief.
- Preserve anatomical handedness in every view. A left-facing view must be independently drawn when mirroring would swap hands, weapons, shield, clothing asymmetry, or hair asymmetry.
- Keep raw or high-resolution source art in a `source/` directory and pack runtime assets separately. Do not make runtime code depend on `$CODEX_HOME`, Downloads, or another machine-local path.
- Use versioned filenames for a new visual revision. Update the data/catalog reference only after inspection. Keep older source art until the replacement is accepted.
- Judge detail at the final in-game size and camera angle. Detail that disappears or becomes noise at runtime should be simplified in the source.
- AI-generated images are placeholders. Scene code must not hard-code artwork-specific silhouettes when a catalog entry, JSON field, atlas boundary, or per-frame anchor can carry the setting.

## Battle sprites

### Style and camera

- Chibi tactical-RPG sprite, approximately three heads tall.
- Oblique overhead camera around 35–40 degrees, matching the hex battlefield.
- Simplified clustered pixel-like shading, thick readable dark outline, clear hair/clothing/weapon masses.
- Avoid realistic adult proportions, thin limbs, small facial detail, painterly noise, photographic texture, or smooth high-frequency rendering.
- Idle pose only until an animation task explicitly adds more states.

### Runtime sheet layout

- One vertical PNG sheet per character.
- Frame size: `64 × 64` pixels.
- Sheet size: `64 × 384` pixels.
- Godot grid: `hframes = 1`, `vframes = 6`.
- Filtering: nearest-neighbour.
- Current scale: `0.75,0.75`.
- Current shared sprite offset: `0,-24`.
- Runtime data lives in `resources/visual/units/unit_visual_catalog.csv`.

The row order is mandatory because `HexGrid.DIRS` and `BattleUnit` use it directly:

| Row | Screen direction | Visual requirement |
| ---: | --- | --- |
| 0 | SE | Front-right / lower-right |
| 1 | S | Front / lower |
| 2 | SW | Front-left / lower-left |
| 3 | NW | Rear-left / upper-left |
| 4 | N | Rear / upper |
| 5 | NE | Rear-right / upper-right |

The grid is flat-top, so there are no E or W battle frames. Never substitute E/W for N/S. NW must visibly face the upper-left: the back of the head and torso lead toward the upper-left, and any visible nose/face edge belongs on the left-facing silhouette. NE must visibly face the upper-right. Do not accept a correctly indexed frame whose drawing faces the wrong way.

### Anchoring

The unit node is placed at the hex centre. The visible standing anchor is the midpoint between the two boot contact points, in both X and Y.

- Do not align by the full image bounds, lowest opaque pixel, head centre, weapon, staff, shield, cape, or backpack.
- Place the approximate boot-contact midpoint at frame `(32,64)` during packing.
- Use the six `frame_offsets` values in `unit_visual_catalog.csv` for remaining direction-specific correction. The order is SE, S, SW, NW, N, NE.
- Equipment and flowing cloth must not affect root calculation.
- Inspect all six frames over a visible hex-centre marker. Diagonal poses commonly need vertical correction because their two feet are at different screen heights.
- Verify the anchor again after Q/E projection rotation; rotation changes the selected frame but must not move the character off the cell centre.

### Current files and tools

- Runtime sheets: `assets/units/player_<class>/battle/player_<class>_idle_6dir_chibi_v1.png`.
- High-resolution inputs and corrected directions: each character's `battle/source/` directory.
- Packers: `tools/build_warrior_chibi_sheet.ps1` and `tools/build_other_party_chibi_sheets.ps1`.
- Preview builder: `tools/build_player_unit_preview.ps1`.
- Validation: `scripts/battle/tests/ValidatePlayerUnitVisuals.gd`.

Some older packer variables still record the original local ImageGen cache paths for reproducibility. Treat the project-local images under `battle/source/` as authoritative. Do not introduce new cache-path dependencies; update a packer to consume project-local source files when revising it.

## Departure camp resting art

The departure area uses the same chibi vocabulary as battle art: same identities, proportions, outline, clustered shading, and overhead camera. The pose may be contextual rather than an idle stance.

Current poses are warrior warming his hands, mage reading, rogue handling rope, and cleric sorting supplies. These activities may change, but the four characters must remain recognizable and similarly scaled.

- The hall background must remain character-free: `assets/ui/tower_base/lower_hall_clean.png`.
- The combined high-resolution source is `assets/ui/tower_base/party_rest_source_v1.png`.
- Runtime cutouts are independent `80 × 80` transparent sprites named `player_<class>_rest_v1.png`.
- Use nearest filtering.
- Pack with `tools/build_party_rest_sprites.ps1`.
- Position, size, and `rest_texture` are data in `resources/world/tower_base.json`.
- Each visible sprite stays inside its resident interaction button so the click area and art move together.
- Clicking a resident opens the shared `PrePostDialoguePresenter`. The first line presents the contextual description as portrait-free narration; advancing then shows the resident's semi-realistic portrait and spoken line. `dialogue_slot` and `dialogue_emotion` remain data fields in `tower_base.json`.
- Do not flatten the four heroes back into the hall background. Independent layers are required for future replacement and roster/UI changes.

## Door-chamber party backs

The door chamber deliberately uses a different rendering style from battle and camp:

- Normal adult proportions, approximately seven to eight heads tall.
- Detailed semi-realistic hand-painted dark fantasy illustration matching the established door-chamber art.
- Full-body rear view, upright, facing the portals; feet share a baseline.
- Retain muted materials, textured fabric and equipment, and the four canonical identities and handedness.
- Do not use chibi proportions, pixel shading, tactical miniatures, or generic class costumes.

The active four-character atlas is `assets/ui/tower_route/party_back_protagonists_v1.png`. Atlas cuts are defined explicitly in `scripts/roguelite/RogueliteRouteArt.gd`; do not assume equal-width cells unless a replacement is deliberately repacked that way. The older atlas remains available for the fifth shaman fallback.

## Portraits and cutscenes

Dialogue portraits and cutscene illustrations may use the realistic or semi-realistic style. They must preserve the same identity, palette, age, hair, equipment language, and handedness. Battle chibi proportions are not required outside battle and camp.

### Dialogue portrait runtime

- Runtime canvas: `640 × 720`, transparent PNG, linear filtering.
- High-resolution sources: `assets/units/<unit_id>/dialogue/source/`.
- Runtime files: `assets/units/<unit_id>/dialogue/<unit_id>_<emotion>_v#.png`.
- Neutral fallback is also recorded in `resources/visual/units/unit_visual_catalog.csv` under `dialogue_portrait_path`.
- Emotion and placement variants are registered in `resources/visual/units/dialogue_portrait_variants.csv` by `unit_id + emotion + slot`, with per-image `offset` and `scale` available for later replacements.
- Anatomical framing landmarks live in `resources/visual/units/dialogue_portrait_framing.json`, keyed by runtime filename. Record head centre X, crown Y (excluding a high bun), and crown-to-chin height in source pixels. The shared presenter normalizes these landmarks to the same head size and height without stretching or modifying the PNG. Departure and combat dialogue use identical slot bounds; do not shrink only combat portraits. Add calibration for both independently drawn orientations when replacing artwork.
- The `right` slot uses an independently drawn screen-left-facing portrait. Do not mirror the `any` portrait because hair, clothing, and equipment asymmetry must remain anatomical.
- If an exact emotion is absent, `BattleDialoguePortraitCatalog` resolves `neutral`; dialogue data keeps the requested emotion tag so a future asset can be added without rewriting the line.
- The panel presenter owns persistent `left`, `center`, and `right` slots. Left/right are the normal exchange positions. A third participant normally replaces one of those positions as directed by the dialogue row. Center is used only when a scene explicitly requires three simultaneous portraits.
- Dialogue line fields `portrait_slot` and `portrait_action` control placement and entry/replacement/exit. Existing slot state persists across lines until explicitly replaced, hidden, cleared, or the sequence ends.
- Use `tools/build_dialogue_portraits.ps1` to crop transparent source bounds and repack all runtime images to the shared canvas.

## Generation prompt checklist

Every character-generation prompt should state:

1. Intended context: battle sprite, camp rest sprite, door-chamber back, portrait, or cutscene.
2. The project-local identity/style reference images and the role of each reference.
3. Character identity, palette, signature equipment, and anatomical weapon hand.
4. Camera angle, body proportions, direction or pose, and final in-game scale.
5. Genuine transparent alpha, isolated full body, safe padding, and prohibited background/text/shadow.
6. For multiple cells: exact count, order, separation, baseline, and whether widths are equal.
7. For NW/SW views: explicitly say independently redraw, do not mirror, and describe which screen direction the face and toes point.

Inspect the generated pixels rather than trusting the prompt. In particular, compare NW and NE side by side and check staff/sword/shield hands.

## Replacement workflow

1. Read this document and inspect the current runtime asset at its actual in-game size.
2. Generate or edit a new version using project-local identity and style references.
3. Save the selected high-resolution source inside the relevant project `source/` folder.
4. Pack or crop into a versioned runtime PNG; preserve alpha and required frame/cell layout.
5. Inspect direction, identity, handedness, scale, boot midpoint, padding, and edge clipping.
6. Update the CSV, JSON, or atlas boundary in the relevant loader. Avoid embedding a new path directly in scene logic when data already owns it.
7. Run the appropriate validation and render a preview when visual layout is involved.
8. Report both source and runtime paths and record the final prompt or prompt set near the asset.

## Required validation

After GDScript, scene, resource, or catalog changes, run the project-load check from `AGENTS.md`.

Battle art:

```powershell
& 'D:\GodotEngine\Godot_v4.6.1-stable_win64_console.exe' --headless --path . --log-file .godot\validate_player_units.log --script res://scripts/battle/tests/ValidatePlayerUnitVisuals.gd
```

Camp and door-chamber art:

```powershell
& 'D:\GodotEngine\Godot_v4.6.1-stable_win64_console.exe' --headless --path . --log-file .godot\validate_party_scene_art.log --script res://scripts/roguelite/tests/ValidatePartySceneArt.gd
```

For a final visual judgement, use a graphical compatibility-renderer capture rather than relying only on headless assertions. Reference previews are `docs/design/player_unit_visuals_v1_preview.png`, `docs/design/tower-base-preview.png`, and `docs/design/party-door-backs-preview.png`.

Godot may report certificate-store, editor-settings, or dummy-renderer resource warnings in the sandbox. Treat these as environment warnings only when the project loads and the relevant validation explicitly reports success.
