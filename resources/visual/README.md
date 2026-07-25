# resources/visual

視覺設定與 catalog（與 gameplay 數值分離）。

| 子目錄 | 用途 |
|--------|------|
| `units/` | `unit_visual_catalog.csv` → `UnitVisualData` |
| `terrain/` | `terrain_visual_catalog.csv` → `TerrainVisualData` |
| `props/` | `prop_visual_catalog.csv` → `PropVisualData` |
| `surfaces/` | 預留；地表仍以 `resources/surfaces/*.tres` 為主，可在此放額外 visual-only 覆寫 |

實際 PNG 放在專案根目錄 `assets/`，此處 CSV 只存 `res://` 路徑字串。  
路徑為空時，執行期使用程式色塊／膠囊 fallback。

詳見：`docs/implementation/unit-and-hex-art-asset-plan.md`
