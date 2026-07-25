# 角色與 Hex 地格美術／資料結構規劃

> 狀態：資料骨架已架設（Resource + CSV catalog + assets placeholder）  
> 相關程式：`scripts/units/UnitVisualData.gd`、`scripts/battle/TerrainVisualData.gd`、`scripts/battle/PropVisualData.gd`、`SurfaceData.gd`  
> 資產根目錄：`assets/`  
> 視覺設定根目錄：`resources/visual/`

本文整合「角色資料結構缺口」與「Hex 地格程式繪圖現況 → 美術資產規格」，供企劃／程式／美術隨時查閱。

---

## 1. 專案現況摘要

| 面向 | 現況 |
|------|------|
| 戰鬥單位外觀 | `BattleUnit` 隱藏 `Sprite2D`，以膠囊 `Polygon2D` 暫代 |
| 角色資料 | `UnitData` + `unit_data.csv` 數值完整；**無視覺引用欄位（已補骨架）** |
| Hex 地格 | `HexGrid.draw_base_map()` 全程式繪製（頂面色、崖壁、障礙柱、高亮） |
| 地形邏輯 | `LevelTileData.terrain_variant` + `height` + `tile_type` + `surface_id` 已有 |
| 地表邏輯 | `SurfaceData` 有 tint／規則；**無貼圖欄位（已補骨架）** |
| 裝飾物 | `LevelObjectData` tree/rock/building；**Hex 幾乎未貼圖渲染** |
| 現有點陣圖 | 幾乎只有 `icon.svg`、`world_map_bg.png` |

### 1.1 引擎幾何（美術必須對齊）

| 參數 | 值 | 含義 |
|------|-----|------|
| `hex_size` | **20** | 頂點到中心 |
| 頂面寬 | **≈ 40 px** | `2 × hex_size` |
| 頂面高（壓扁後） | **≈ 21 px** | pointy-top × `ISO_SQUISH` |
| `ISO_SQUISH` | **0.6** | Y 軸壓扁 |
| `elevation_step` | **14 px** | 每層高度側面 |
| Hex 形狀 | **pointy-top** 扁平六角 | 非經典 2:1 菱形 iso tile |
| 單位錨點 | 腳底 ≈ 世界座標原點 | 舊 sprite offset `(0, -16)` |
| 暫代單位體 | 寬 ~14px、高 ~28–36px | 第一版角色可對齊此佔屏比 |
| 面向 | 六向 `HexGrid.DIRS` | E, SE, SW, W, NW, NE |

> 決策：第一波可維持邏輯 `hex_size=20`，單位／地磚貼圖用較大畫布再縮放顯示；若全面放大地圖需另開 scale 專案，勿與首批資產混改。

---

## 2. 角色資料結構

### 2.1 已有（邏輯層）

- **識別**：`unit_name` / `unit_name_key` / `team`
- **戰鬥**：HP、ATK、DEF、移動、射程、軌跡、跳躍、飛行
- **AP**：`max_ap`、`ap_per_turn`、`move_rate`
- **先手**：`speed`
- **技能／職業**：`skills`、`class_id`
- **敵人標籤**：`enemy_family`、`core_question_rel`、`level_band`、`ai_behavior_tag`
- **屬性**：目前六維 STR/DEX/CON/INT/WIS/CHA（GDD 已收斂三軸，待產品決策）
- **裝備**：`Inventory` 十槽 + `EquipmentData`

關聯：`ClassData`、`SkillData`、Roguelite 遺物／共享被動（不在 `UnitData` 本體）。

### 2.2 缺口（戰棋常見／GDD 未落地）

| 優先 | 項目 | 說明 |
|------|------|------|
| P0 | 戰場 sprite / SpriteFrames | 取代膠囊 |
| P0 | portrait / ui_icon | 戰鬥左欄、回合條、對話 |
| P0 | facing 模式與錨點 | 6dir / 3dir+flip、腳底、body_height |
| P1 | 技能／狀態／職業 icon 路徑 | 欄位多已有，缺資產與綁定 |
| P1 | 基礎普攻 skill id | 與攻擊動畫事件對齊 |
| P1 | 技能 tags / combo_side | GDD §4.5 |
| P2 | innate_trait_ids | GDD 角色專屬特質 |
| P2 | relic 3 槽 | GDD 遺物構築 |
| P2 | 主動技能槽上限 2→3~4 | 資料驅動 cap |
| P2 | size_class / footprint | Boss、深水／深淵體型規則 |
| P2 | 抗性／免疫位移 | 資料驅動 |
| P3 | 六維→三維、裝備 vs 遺物主軸 | 減少雙重養成 |

### 2.3 已架設：`UnitVisualData` + `UnitData` 引用

- Resource：`scripts/units/UnitVisualData.gd`
- Catalog CSV：`resources/visual/units/unit_visual_catalog.csv`
- Loader：`scripts/units/UnitVisualDataLoader.gd`
- `UnitData.visual_id` → 查表取得視覺資源（貼圖路徑可先空）

建議欄位（已在 Resource 內）：

- `visual_id`, `battle_sprite_frames` / sheet 路徑, `portrait`, `dialogue_portrait`, `ui_icon`
- `facing_mode`（six_dir / three_dir_flip / flip_x）
- `sprite_offset`, `body_height_px`, `shadow_offset`
- `team_outline_color`（可選）

### 2.4 角色美術規格（2D 斜向 Hex SLG）

#### 戰場單位

| 項目 | 規格 |
|------|------|
| 畫布 | 64×64 或 96×96（單幀） |
| 錨點 | 腳底中心（略上 2–4px） |
| 顯示高度 | 一般 32–48px；Boss 56–80px |
| 面向 | 首選 6 向；省預算 3 向 + flip |
| 動畫優先 | idle → move → attack/cast → hit → death |
| 匯出 | PNG；像素 Filter Off／手繪可 Light |

六向與 `HexGrid.DIRS` 對照：

| 名稱 | axial `(q,r)` |
|------|----------------|
| E | `(1, 0)` |
| SE | `(0, 1)` |
| SW | `(-1, 1)` |
| W | `(-1, 0)` |
| NW | `(0, -1)` |
| NE | `(1, -1)` |

#### UI

| 類型 | 尺寸 |
|------|------|
| icon | 64×64 |
| portrait bust | 256×256 或 256×320（HUD 約 162×240） |
| dialogue | 512×512 或更高 |

#### 第一批交付

- 主角：`player_eir`, `player_lena`, `player_kade`, `player_sister_lyra`
- 敵人：Goblin 家族共用骨架 + 配件差分
- 每人最低：idle+move（≥3 向）、attack/cast、icon、portrait、色票

#### 目錄

```text
assets/units/<unit_id>/{battle,portrait,icon}/
assets/units/_shared/{shadows,vfx}/
assets/ui/icons/{skills,classes,status,relics}/
```

---

## 3. Hex 地格資料與美術

### 3.1 現有繪圖管線（程式）

1. 每格頂面 `Polygon2D`：terrain 色 + surface tint + 高度提亮  
2. 邊線 `Line2D`  
3. 鄰格高度差 → 崖壁 quad（`elevation_step`）  
4. 地圖外緣 perimeter wall  
5. obstacle → 灰階六角柱  
6. `HighlightLayer`：移動／攻擊／游標  

**沒有** terrain atlas、surface overlay 貼圖、prop sprite、真實 ramp mesh。

### 3.2 邏輯分層（維持，勿合併）

```text
[0] Base Terrain   terrain_variant
[1] Elevation      height
[2] TileType       normal / obstacle / ramp
[3] Surface        surface_id（動態）
[4] Props          tree / rock / building
[5] Overlay UI     move / attack / cursor
[6] Units / VFX
```

### 3.3 `terrain_variant` 一覽

| ID | 邏輯重點 | 視覺重點 |
|----|----------|----------|
| `plains` | 基準通行 | 乾淨草地／石板 |
| `brush` | 軟遮蔽 | 深綠 + 灌木 prop |
| `sand` | 擊退 -1 | 亮沙礫 |
| `swamp` | AP×2、免疫位移 | 暗泥 |
| `deep_water` | 步行不可 | 水面／岸線 |
| `chasm` | 秒殺、不承載地表 | 黑裂隙 |
| `wall` | 硬障礙 | 人造石牆 |
| `mountain` | 高地語意 | 岩層／峰 |

### 3.4 已架設視覺資料

| 類型 | Resource | Catalog | 資產夾 |
|------|----------|---------|--------|
| 地形 | `TerrainVisualData` | `resources/visual/terrain/terrain_visual_catalog.csv` | `assets/terrain/{tops,edges,ramps,obstacles}/` |
| 地表 | `SurfaceData` 擴充貼圖欄 | 既有 `resources/surfaces/*.tres` | `assets/surfaces/` |
| 裝飾 | `PropVisualData` | `resources/visual/props/prop_visual_catalog.csv` | `assets/props/{tree,rock,building}/` |

#### `TerrainVisualData` 建議欄位

- `terrain_id`
- `top_textures[]`（2–4 變體防重複）
- `edge_texture` / `edge_color_fallback`（崖壁可先色塊）
- `obstacle_top` / `obstacle_side`（wall／mountain）
- `ramp_texture`（六向或可旋轉）
- `auto_tile_mode`（none / edge_blend 預留）
- `modulate`、`use_checker_tint`

#### `SurfaceData` 美術擴充欄位

- `overlay_texture` / `overlay_frames`（火、水動畫）
- `edge_mask`（可選）
- `particle_scene`（可選）
- 保留既有 `tint` 作無圖 fallback

#### `PropVisualData`

- `prop_id`, `object_type`, `variant`
- `texture`, `offset`, `y_sort_offset`
- `blocks_los`, `footprint`（預設 1 格）

### 3.5 地格美術規格

#### 頂面 tile

| 項目 | 規格 |
|------|------|
| 邏輯頂面 | ≈ 40×21 px（hex_size=20） |
| 建議繪製畫布 | **64×64** 或 **80×48**（含透明邊） |
| 形狀 | 扁平 **pointy-top hex** mask；或矩形 + 執行期 hex mask |
| 變體 | 每 terrain **2–4** 張 |
| 風格 | 清晰材質讀性 > 細緻雜訊；縮小後仍可辨 brush/sand/swamp |

#### 崖壁／高度

| 項目 | 規格 |
|------|------|
| 單層高度 | 14 px 可無縫垂直 tile |
| 方案 A | 1px 寬色條／小 strip 拉伸（接近現況） |
| 方案 B | 預繪 side strip，依 edge 方向 mirror |
| 明暗 | 南／東南面較亮，北面較暗（程式可調 modulate） |

#### 地表 overlay

| surface_id | 建議 |
|------------|------|
| water / ice / oil / mud / holy | 半透明頂面 overlay，可 2 幀 |
| fire / electrified_water / steam / explosion | 2–4 幀循環或粒子 |
| 畫布 | 與頂面同 mask；alpha 為主，勿完全蓋死地形可讀性 |

#### 障礙與 prop

| 類型 | 畫布 | 錨點 |
|------|------|------|
| wall 塊 | 64×64～96×96 | 底邊對 hex 中心 |
| mountain 岩 | 96×96 | 可略出格 |
| tree | 64×96 | 樹幹底 |
| rock | 48×48 | 底中 |
| building | 依佔格 | 多格後做 |

#### 高亮（可暫緩美術）

移動／攻擊／技能範圍第一版可維持程式半透明 hex；之後再換 corner-safe overlay。

### 3.6 目錄

```text
assets/terrain/tops/           # plains_01.png ...
assets/terrain/edges/          # cliff_strip.png
assets/terrain/ramps/
assets/terrain/obstacles/
assets/surfaces/               # fire_overlay.png ...
assets/props/tree|rock|building/
resources/visual/terrain/
resources/visual/surfaces/
resources/visual/props/
resources/surfaces/            # 既有 SurfaceData.tres
```

---

## 4. 資料流（目標架構）

```mermaid
flowchart TB
  subgraph logic [Logic Data]
    UD[UnitData / unit_data.csv]
    LTD[LevelTileData]
    SD[SurfaceData.tres]
    LOD[LevelObjectData]
  end
  subgraph visual [Visual Data]
    UVD[UnitVisualData]
    TVD[TerrainVisualData]
    PVD[PropVisualData]
  end
  subgraph assets [assets/ PNG]
    UA[units/...]
    TA[terrain/...]
    SA[surfaces/...]
    PA[props/...]
  end
  UD -->|visual_id| UVD
  UVD --> UA
  LTD -->|terrain_variant| TVD
  TVD --> TA
  SD --> SA
  LOD -->|type+variant| PVD
  PVD --> PA
  UVD --> BU[BattleUnit Sprite]
  TVD --> HG[HexGrid draw_base_map]
  SD --> HG
  PVD --> HG
```

**規則：**

- 邏輯 CSV／關卡 `.tres` 不直連 PNG 路徑（單位用 `visual_id`；地形用 `terrain_id` 對 catalog）。
- 無貼圖時 **fallback 現有程式色塊／膠囊**，保證可玩。
- 非本地化 CSV 必須附 `importer="keep"` 的 `.import`。

---

## 5. 實作步驟規劃

### Phase A — 資料骨架（本文件提交範圍）✅

1. 撰寫本規劃文件  
2. 新增 `UnitVisualData` / `TerrainVisualData` / `PropVisualData`  
3. 擴充 `UnitData.visual_id`、`SurfaceData` 貼圖欄、`LevelObjectData` 可選 visual 引用  
4. Catalog CSV + Loader（路徑空則 fallback）  
5. `assets/**` 與 `resources/visual/**` 目錄 + README placeholder  

### Phase B — 單位換皮（優先可演示）

1. 放入 1 名主角最小包（icon + portrait + 單向 idle）  
2. `UnitVisualDataLoader` 填路徑；`BattleUnit`：有圖顯示 Sprite，無圖膠囊  
3. 依 `facing_dir` 切 frame 或 `flip_h`  
4. 血條／名字 Y 改讀 `body_height_px`  
5. `BattleUI` portrait 綁定  
6. 擴到 4 主角 + 1 敵族；再補 move/attack 動畫  

### Phase C — 地磚換皮（取代純色頂面）

1. 出 `plains` 2 變體頂面，驗證 hex mask 與錨點  
2. `HexGrid.draw_base_map`：有 `TerrainVisualData.top` 則貼圖，否則舊色  
3. 補 brush/sand/swamp/deep_water/chasm  
4. 崖壁：先保留程式 quad + edge tint；再換 strip  
5. obstacle／mountain 改 sprite 或混合  
6. Surface overlay 節點（tint fallback 保留）  
7. Props：tree/rock 讀 `PropVisualData` 並 Y-sort  

### Phase D — 表現打磨

1. 地表 2–4 幀動畫、火／蒸汽粒子  
2. Ramp 視覺（Hex ramp API 若仍 stub 需先補邏輯）  
3. 技能／狀態 icon 全面進 UI  
4. Auto-tile／邊緣融合（可選）  
5. 統一相機／`hex_size` 顯示倍率（若需要）  

### Phase E — 構築資料對齊 GDD（可與美術平行）

1. 技能 tags、basic_attack_id  
2. innate traits、relic slots、技能槽 cap  
3. 屬性三軸 vs 六維定案  
4. size_class、抗性表  

### 建議里程碑

| 里程碑 | 完成定義 |
|--------|----------|
| M1 | 資料骨架合入，遊戲行為與現況一致（全 fallback） |
| M2 | 至少 1 角色 + plains 地磚在戰鬥中可見貼圖 |
| M3 | 4 主角視覺 + 全 terrain_variant 頂面 + 主要 surface overlay |
| M4 | 動畫、props、障礙、icon 齊備可進垂直切片 |

### 驗收檢查清單

- [ ] 無任何 PNG 時戰鬥與編輯器不報錯  
- [ ] 有圖單位腳底對齊 hex 中心  
- [ ] 高度層單位 z-order 正確（`GridDepth`）  
- [ ] surface 變更只換 overlay，不毀 terrain 邏輯  
- [ ] 新 CSV 皆有 keep `.import`  
- [ ] 玩家可見文字不進資產檔名（用 unit_id）  
- [ ] 本地化字串仍走 `game_strings.csv`  

---

## 6. 相關檔案索引

| 路徑 | 用途 |
|------|------|
| `docs/implementation/unit-and-hex-art-asset-plan.md` | 本文件 |
| `scripts/units/UnitVisualData.gd` | 單位視覺 Resource |
| `scripts/units/UnitVisualDataLoader.gd` | 單位視覺 catalog |
| `scripts/units/UnitData.gd` | `visual_id` |
| `scripts/battle/TerrainVisualData.gd` | 地形視覺 Resource |
| `scripts/battle/TerrainVisualDataLoader.gd` | 地形視覺 catalog |
| `scripts/battle/PropVisualData.gd` | 裝飾視覺 Resource |
| `scripts/battle/PropVisualDataLoader.gd` | 裝飾視覺 catalog |
| `scripts/battle/SurfaceData.gd` | 地表邏輯 + 貼圖欄 |
| `resources/visual/units/unit_visual_catalog.csv` | 單位 visual_id 表 |
| `resources/visual/terrain/terrain_visual_catalog.csv` | 地形 visual 表 |
| `resources/visual/props/prop_visual_catalog.csv` | prop visual 表 |
| `assets/` | 美術 PNG 根目錄（placeholder README） |

---

## 7. 修訂紀錄

| 日期 | 說明 |
|------|------|
| 2026-07-25 | 初版：分析入庫、資料骨架、assets placeholder |
