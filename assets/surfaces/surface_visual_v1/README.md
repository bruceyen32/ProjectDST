# Surface visuals v1

AI-generated placeholder art for the first concrete surface rendering pass.
Gameplay rules remain in `resources/surfaces/*.tres`; replaceable presentation
settings live in `resources/visual/surfaces/surface_visual_catalog.csv`.

Processed runtime assets:

- `water_overlay.png`: continuous shallow-water film
- `ice_overlay.png`: continuous thin-ice glaze
- `oil_overlay.png`: continuous dark oil stain
- `fire_ground_overlay.png`: scorch and ember ground layer
- `fire_flame_strip.png`: four-frame sparse flame loop

The source images are kept under `source/`. Run
`tools/process_surface_visuals.ps1` after replacing them to rebuild the smaller,
less detailed runtime textures and the normalized flame strip.

