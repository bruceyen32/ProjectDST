# resources/visual/units

`unit_visual_catalog.csv`：visual_id → 貼圖路徑與 facing／錨點。
Loader：`scripts/units/UnitVisualDataLoader.gd`

`dialogue_portrait_variants.csv` 以 `unit_id + emotion + slot` 指向對話半身立繪，並可逐張調整 offset 與 scale。`right` 使用獨立繪製、面朝左的版本；其他位置會回退 `any`。找不到指定情緒時會回退至 `neutral`，再回退至 `unit_visual_catalog.csv` 的 `dialogue_portrait_path`。
