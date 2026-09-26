"""Split the temporary forest sprite sheet into replaceable transparent props."""

from __future__ import annotations

import argparse
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter


def _extract_foreground(image: Image.Image) -> Image.Image:
    rgb = np.asarray(image.convert("RGB"), dtype=np.int16)
    maximum = rgb.max(axis=2)
    minimum = rgb.min(axis=2)
    chroma = maximum - minimum

    # ImageGen occasionally paints a checkerboard instead of returning alpha.
    # Its background is neutral grey and connected to the crop boundary. Keep
    # neutral bark highlights inside the silhouette by removing only pixels
    # reachable from the outside.
    background_candidate = chroma <= 20
    height, width = background_candidate.shape
    outside = np.zeros((height, width), dtype=bool)
    queue: deque[tuple[int, int]] = deque()

    def seed(y: int, x: int) -> None:
        if background_candidate[y, x] and not outside[y, x]:
            outside[y, x] = True
            queue.append((y, x))

    for x in range(width):
        seed(0, x)
        seed(height - 1, x)
    for y in range(height):
        seed(y, 0)
        seed(y, width - 1)

    while queue:
        y, x = queue.popleft()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                ny, nx = y + dy, x + dx
                if 0 <= ny < height and 0 <= nx < width:
                    if background_candidate[ny, nx] and not outside[ny, nx]:
                        outside[ny, nx] = True
                        queue.append((ny, nx))

    # Neutral checker pixels can also be enclosed by branches. Remove those
    # directly; warm bark and green foliage remain because they carry chroma.
    enclosed_checker = (chroma <= 12) & (maximum >= 72)
    transparent = outside | enclosed_checker
    mask = Image.fromarray(np.where(transparent, 0, 255).astype(np.uint8), "L")
    # Contract one source pixel to discard the pale generated fringe, then
    # lightly soften the edge for clean downscaling in Godot.
    mask = mask.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.4))
    rgba = image.convert("RGBA")
    rgba.putalpha(mask)
    return rgba


def _trim_and_pad(image: Image.Image, padding: int = 16) -> Image.Image:
    alpha = image.getchannel("A")
    bbox = alpha.getbbox()
    if bbox is None:
        raise ValueError("No foreground found in sprite quadrant")
    trimmed = image.crop(bbox)
    canvas = Image.new(
        "RGBA",
        (trimmed.width + padding * 2, trimmed.height + padding * 2),
        (0, 0, 0, 0),
    )
    canvas.alpha_composite(trimmed, (padding, padding))
    return canvas


def _limit_height(image: Image.Image, max_height: int = 384) -> Image.Image:
    if image.height <= max_height:
        return image
    ratio = max_height / float(image.height)
    size = (max(1, round(image.width * ratio)), max_height)
    return image.resize(size, Image.Resampling.LANCZOS)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    parser.add_argument("output_dir", type=Path)
    args = parser.parse_args()

    source = Image.open(args.source).convert("RGB")
    width, height = source.size
    boxes = [
        (0, 0, width // 2, height // 2),
        (width // 2, 0, width, height // 2),
        (0, height // 2, width // 2, height),
        (width // 2, height // 2, width, height),
    ]
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for index, box in enumerate(boxes, start=1):
        sprite = _limit_height(_trim_and_pad(_extract_foreground(source.crop(box))))
        sprite.save(args.output_dir / f"forest_cluster_{index:02d}.png")


if __name__ == "__main__":
    main()
