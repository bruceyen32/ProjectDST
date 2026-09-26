"""Pack six-view enemy turnaround sources into Godot's vertical battle sheets.

Source panels are 3 columns x 2 rows in SE, S, SW, NW, N, NE order.
Each panel is cropped by alpha before fitting into an independent 64 px frame.
"""

from pathlib import Path
import sys

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
FRAME = 64
PANEL_COLUMNS = 3
PANEL_ROWS = 2
ALPHA_CUTOFF = 24
TARGET_HEIGHTS = {
    "enemy_goblin_minion": 49,
    "enemy_warrior": 55,
    "enemy_goblin_shieldbearer": 54,
    "enemy_trap_thrower": 54,
    "enemy_boar": 47,
    "enemy_archer_fast": 54,
    "enemy_archer_scout": 54,
    "enemy_goblin_raider": 51,
}
DIRECTIONS = ("se", "s", "sw", "nw", "n", "ne")


def pack(unit_id: str, version: str = "v1") -> Path:
    battle_dir = ROOT / "assets" / "units" / unit_id / "battle"
    source_path = battle_dir / "source" / f"{unit_id}_turnaround_source_v1.png"
    source = Image.open(source_path).convert("RGBA")
    if source.width % PANEL_COLUMNS or source.height % PANEL_ROWS:
        raise ValueError(f"{source_path}: expected a 3 x 2 grid")
    panel_w = source.width // PANEL_COLUMNS
    panel_h = source.height // PANEL_ROWS
    sheet = Image.new("RGBA", (FRAME, FRAME * 6))
    if version == "v2":
        # Keep approved S, SW and N pixels exactly as packed in v1.
        sheet = Image.open(battle_dir / f"{unit_id}_idle_6dir_chibi_v1.png").convert("RGBA")
    for direction in range(6):
        if version == "v2" and direction in (1, 2, 4):
            continue
        col, row = direction % PANEL_COLUMNS, direction // PANEL_COLUMNS
        panel = source.crop((col * panel_w, row * panel_h, (col + 1) * panel_w, (row + 1) * panel_h))
        override = battle_dir / "source" / f"{unit_id}_{DIRECTIONS[direction]}_corrected_{version}.png"
        if override.exists():
            panel = Image.open(override).convert("RGBA")
        if version == "v2":
            if direction == 3:
                panel = Image.open(battle_dir / "source" / f"{unit_id}_nw_corrected_v2.png").convert("RGBA")
            else:
                right = Image.open(battle_dir / "source" / f"{unit_id}_right_corrected_v2.png").convert("RGBA")
                half = right.width // 2
                index = 0 if direction == 0 else 1
                panel = right.crop((index * half, 0, (index + 1) * half, right.height))
        alpha = panel.getchannel("A")
        mask = alpha.point(lambda a: 255 if a >= ALPHA_CUTOFF else 0)
        bounds = mask.getbbox()
        if bounds is None:
            raise ValueError(f"{source_path}: direction {direction} is empty")
        figure = panel.crop(bounds)
        target_h = TARGET_HEIGHTS.get(unit_id, 53)
        scale = min(58 / figure.width, target_h / figure.height)
        size = (round(figure.width * scale), round(figure.height * scale))
        figure = figure.resize(size, Image.Resampling.LANCZOS)
        # Find the supporting feet in the lower band. Equipment can be much
        # wider than the body, so centering on the full silhouette drifts.
        foot_band = figure.getchannel("A").crop((0, max(0, size[1] - 8), size[0], size[1]))
        foot_pixels = [x for y in range(foot_band.height) for x in range(foot_band.width)
                       if foot_band.getpixel((x, y)) > 140]
        foot_x = sum(foot_pixels) / len(foot_pixels) if foot_pixels else size[0] / 2
        if unit_id == "enemy_boar":
            # Mean of visible hoof contacts in each 512 px source cell;
            # the lowest band alone incorrectly anchors on one fore/hind leg.
            contact_x = (265, 256, 266, 272, 256, 248)[direction]
            foot_x = (contact_x - bounds[0]) * size[0] / (bounds[2] - bounds[0])
        x = round(FRAME / 2 - foot_x)
        x = max(0, min(FRAME - size[0], x))
        y = direction * FRAME + FRAME - size[1]
        sheet.paste((0, 0, 0, 0), (0, direction * FRAME, FRAME, (direction + 1) * FRAME))
        sheet.alpha_composite(figure, (x, y))
    output = battle_dir / f"{unit_id}_idle_6dir_chibi_{version}.png"
    sheet.save(output)
    return output


if __name__ == "__main__":
    version = "v2" if "--v2" in sys.argv else "v1"
    for name in (arg for arg in sys.argv[1:] if arg != "--v2"):
        print(pack(name, version))
