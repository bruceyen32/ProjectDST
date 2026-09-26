# Party scene assets

Canonical cross-scene character requirements are in [`docs/art/character-art-spec.md`](../../../docs/art/character-art-spec.md). This file only records the current party-scene asset revision.

Generated with built-in ImageGen. Sources remain separate from runtime art.

- `lower_hall_clean.png`: edit the original hall to remove only the four resting heroes, retain campfire, architecture and elderly NPC, fill the floor naturally.
- `party_rest_source_v1.png`: four separate resting heroes, warrior/mage/rogue/cleric, matching the approved battle chibi proportions and overhead camera; teal warrior, dark-haired bun mage in navy, red-scarf male rogue, blonde green-caped cleric. Transparent background, warming hands/reading/handling rope/sorting supplies poses.
- `player_*_rest_v1.png`: packed as 80x80 sprites using `tools/build_party_rest_sprites.ps1`, nearest filtering at runtime. Position, size and texture are independently replaceable in `resources/world/tower_base.json`.
- `../tower_route/party_back_protagonists_v1.png`: four rear-facing adult-proportioned heroes using DST_concept02 as identity reference and the former back atlas as painterly style reference. Transparent background, full bodies, same baseline. Explicit atlas gutters are defined in `RogueliteRouteArt.gd`; original shaman remains the fallback fifth character.

Original hall and back atlas are retained. Camp characters are children of their interaction buttons, keeping image and click area together.
