# 戰鬥地形暫代美術 v1

本目錄為內建 imagegen 生成的 AI 暫代素材，正式美術尚未定案。
完整生成提示見 `generation_prompts.json`。原始 PNG 保留完整解析度；Godot 匯入設定限制地形貼圖為 512 px 並產生 mipmaps。

## 素材與替換

- `plains.png` 平原、`brush.png` 草叢、`sand.png` 沙地、`swamp.png` 沼澤。
- `deep_water.png` 深水、`chasm.png` 深淵、`wall.png` 石牆、`mountain.png` 山地。
- `background.png` 為底層霧谷背景。
- `preview.png` 是引擎輸出的地形檢視圖，不是執行期素材。

地形引用集中於 `resources/visual/terrain/terrain_visual_catalog.csv`。
正式美術可放入新資料夾並修改 CSV，不需要改動地形 ID、關卡、移動或戰鬥規則。
頂面支援以 `|` 分隔多張變體，依地格座標固定選圖。
`edge_texture_path` 為高低差崖壁，`obstacle_top_path` / `obstacle_side_path` 為障礙物頂面與側面。
本版共用山岩材質作崖壁，正式版可個別替換。
貼圖欄位留空時保留程式色塊 fallback。

頂面請提供正方形、俯視、不透明、滿版材質，不要把六角外框或立體側面畫入圖片。
引擎以六角 polygon 裁切，中心對齊，Y 軸依既有 0.6 投影壓縮；貼圖尺寸可不同。
側面使用四角 UV，左上、右上、右下、左下對應完整圖片，隨高度拉伸。
背景透過 HexGrid 的 `background_texture` 更換，`show_background` 可關閉。
背景等比填滿螢幕並裁切溢出部分，不攔截滑鼠操作。

本次範圍為基礎地形與背景；角色、美術動畫與火水油等動態地表素材仍沿用既有表現。
技能染色與範圍高亮維持獨立，避免日後更換底圖影響規則或操作。

## 驗證

`scripts/battle/tests/ValidateTerrainArt.gd` 檢查八種素材、貼圖接入、六向旋轉後點選；使用圖形模式執行會輸出 preview.png。
