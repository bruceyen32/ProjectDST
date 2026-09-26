# Forest boundary v1

AI-generated placeholder art for visual-only forest cells outside the playable
hex radius. Each PNG is a bottom-center anchored tree cluster. `HexGrid.gd`
selects a variant deterministically from the cell coordinate and seed, then
scales it to `forest_tree_height`.

Runtime assets:

- `forest_cluster_01.png`: single evergreen
- `forest_cluster_02.png`: slender mixed pair
- `forest_cluster_03.png`: broadleaf tree and sapling
- `forest_cluster_04.png`: leaning deadwood and young evergreen

The generated source sheet and prompt live under `source/`. That directory is
ignored by Godot so source material is not imported into the game build.

To replace the placeholder art, keep transparent PNGs with a clear ground
contact at bottom-center. Different pixel dimensions are supported because the
renderer normalizes every variant by image height.

