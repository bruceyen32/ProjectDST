# Tower route art — 2026-09-13

Canonical character identity and cross-scene art requirements are in [`docs/art/character-art-spec.md`](../../../docs/art/character-art-spec.md). This file records the route-view implementation and generation history.

Generated using the built-in imagegen tool (not CLI). These are production layers, not a flattened UI screenshot. Original PNG alpha is retained; Godot AtlasTexture regions select the sprites without modifying the source images.

## Assets

- `void.png`: interdimensional backdrop and standing platform.
- `parchment.png`: full-screen route UI paper.
- `figures_portal.png`: active atlas: magical portal, warrior, mage, rogue, cleric, shaman. Rear elevated camera (~35 degrees) matches the platform top plane; feet are positioned on the platform surface. Actual alpha verified. Party sprites follow actual unit class, not initial character identity.
- `figures.png`: retained previous wooden-door atlas, no longer referenced.
- `icons.png`: five horizontal cells: battle, elite, supply, event, boss. Used both on doors and route nodes.

Atlas definitions: `scripts/roguelite/RogueliteRouteArt.gd`.

## Final prompt set

### party_back_illustrations.png — foreground replacement (built-in imagegen)

Current door-chamber party art uses this separate normal-proportion rear illustration atlas, not the elevated tactical characters in figures_portal.png. That older atlas still supplies the magical portal. Lower legs are intentionally cropped at the viewport bottom; party composition and reversible map transition remain dynamic.

Prompt: Production transparent PNG character illustration atlas. Reference image is STYLE AND REAR CAMERA reference only. Generate exactly FIVE isolated full-length BACK VIEW fantasy character illustrations in one evenly spaced horizontal row, generous transparent padding between each figure, no overlaps. Left to right: tall warrior dark armor long muted red cape sword on back; wizard long indigo robe broad pointed hat long silver hair staff; slim rogue dark leather short dark red mantle tied black hair daggers; cleric long ivory robe hood lowered short brown hair brass staff; shaman muted purple long cloak branch staff. NORMAL adult 7-8 head tall anatomical proportions, rear EYE LEVEL camera, upright elongated silhouettes, NO top-down angle, NO chibi, NO miniature tactical sprites. Painterly angular brushwork and restrained detail like reference, dark desaturated Japanese/Korean indie fantasy, subtle cool rim light, no glossy finish. Full heads hats and staff tops inside each cell, feet aligned near bottom. GENUINELY TRANSPARENT ALPHA outside subjects. No checkerboard painted, no scenery, no doors, no platform, no text or UI. These illustrations will be enlarged and lower legs cropped at screen bottom to form close foreground backs.

### figures_portal.png (current replacement, built-in imagegen)

Game production sprite atlas PNG with transparent background. Six separate sprites equally spaced in a single horizontal row with generous padding. 1 upright ethereal blue green magic portal oval, glowing ivory wisps with dark navy center, NO physical frame NO wooden door. 2 red cape warrior shield. 3 blue wizard pointed hat staff. 4 green hood rogue. 5 ivory cleric staff. 6 purple shaman branch staff. Characters full body all face away from viewer and are seen from elevated rear camera looking down 35 degrees, visible tops of heads shoulders and boots, foreshortened legs, upright standing posture, chunky tactical RPG proportions. Rough painterly indie fantasy, muted matte gouache broad shapes not glossy. All subjects in separate equal-width cells with no overlaps and same feet baseline. No ground no scenery no UI no letters. Background must be transparent alpha, DO NOT PAINT A CHECKERBOARD. Clean isolated cutouts, no grid of any kind.

Two earlier checkerboard-backed variants were rejected, not integrated. Existing map and reversible transition logic are preserved.

### void.png

Game production background asset, 16:9 landscape. Rough matte gouache indie Japanese fantasy. Abstract interdimensional charcoal navy ink-wash void, subtle mist. Only a small broken stone standing platform at bottom quarter fading into darkness, upper 75 percent spacious very dark fog. NO characters NO doors NO architecture NO symbols NO text. Low detail broad painterly shapes. Matches dark fantasy floating door chamber concept.

### parchment.png

Production game texture, landscape 16:9, blank warm light tan parchment fills entire rectangle edge to edge. Subtle paper fibers watercolor washed edges, very low contrast clean center for legible dark ink UI. Rough handmade indie fantasy style. Absolutely NO icons NO lines NO words NO decorations NO objects NO map. Flat orthographic texture.

### figures.png

Production game sprite sheet transparent background alpha. Exactly SIX equally sized cells in ONE horizontal row, each completely separated with generous transparent padding. Cell 1 freestanding tall dark wooden rectangular fantasy door faint amber edge, no symbol. Cell 2 back-facing warrior full body red cape shield. Cell 3 back-facing wizard full body blue cloak pointed hat staff. Cell 4 back-facing rogue full body green hood daggers. Cell 5 back-facing cleric full body ivory robe staff. Cell 6 back-facing shaman full body purple earth robes branch staff. All viewed slightly from above, handmade rough matte gouache fantasy indie game, simplified broad shapes, low detail. Each sprite centered within exactly one sixth of total image width, feet or door base aligned to same baseline near bottom; no overlap between cells, no cast shadows outside cells. NO text NO labels NO scenery, genuinely transparent background. Wide landscape sprite atlas.

### icons.png

Transparent alpha game UI icon sprite atlas, exactly five equally spaced cells in one horizontal row. Dark brown near black hand drawn ink pictograms. Left to right: crossed swords, horned skull, supply satchel, question mark, ominous crown. Each enclosed by imperfect rough ink circular ring, generous transparent padding each cell, no overlap, equal icon size. Simple thick expressive dry pen strokes readable at 60px, flat monochrome warm dark ink, no shading no scenery no text except question mark. Truly transparent background, wide 5:1 layout.

## Transition

One reversible progress value animates door rectangles toward their actual route-node positions. Shared symbols remain visible until the matching map icons take over; party and void fade out before the paper view completes. Opening focuses the current node. Extra upward wheel input during opening is retained and scrolls forward after opening. Downward input can immediately reverse an unfinished opening. Selection state is shared and map/door clicks are ignored during transition. Party overlay blocks wheel switching.

## Verification

- Project-load check: no project parse or compilation errors.
- `RogueliteTowerViewPrototypeSmokeTest.gd`: existing selection/focus behavior.
- `RogueliteTowerArtSmokeTest.gd`: resources, reversal without snapping, exact symbol-to-node alignment, 2–5 door layout, queued scroll.
- Render test writes screenshots to `.godot/tower_doors.png`, `.godot/tower_transition.png`, `.godot/tower_map.png` when run with a graphical renderer; headless mode skips capture.

The local sandbox reports certificate/editor-settings and OpenGL shader-cache initialization warnings, plus existing shutdown resource warnings. Render captures and assertions completed successfully.
