# 12. 地形格設計規劃 (Terrain Tile Design)

本文件規劃 ProjectDST 地形系統的延伸設計，目的有二：

1. **增加地圖變化性** — 可通行地形提供不同的 AP 消耗、視線規則與位移物理效果。
2. **視覺合理化** — 隨機生成器產生的大塊不可通行區域，應自動轉換為視覺上有意義的地形（河流、山脈、深淵）而非顯示為裸高地。

> **現況說明：** 目前 `TileType.OBSTACLE` 在隨機生成器中並非主要不可通行手段。實際的不可通行大區域是由**無坡道連接的高地島嶼**構成——生成器以 `_inject_cliff_edges()` 製造高度斷崖，再以 `_place_ramps_core()` 刻意保留部分高地島無坡道接入，形成步行無法抵達的「飛行孤島」。`OBSTACLE` 格保留供手工關卡編輯器使用（例如：箱子、雕像等離散障礙物）。

---

## 12.1 地形分層架構

地形分為三個獨立層：

```
[ 底層地形 (Base Terrain)  ]  ← 本文件規劃
[ 動態地表 (Surface)        ]  ← 已實作（火、水、油等）
[ 高度層   (Elevation)      ]  ← 已實作（height 0–3）
```

底層地形決定格子的**通行能力、視線遮蔽、位移物理**三大基礎屬性。
動態地表疊加在底層地形之上，觸發化學反應（見 §3.3）。

---

## 12.2 地形類型總表

### ■ 分類原則

| 分類 | 走路通行 | 飛行通行 | 視線 |
|------|----------|----------|------|
| **可通行地形** | ✅ | ✅ | 依類型 |
| **半阻擋地形** | ❌ | ✅ | 開放 |
| **硬阻擋地形** | ❌ | ❌ | 完全遮蔽 |

---

### ■ A 類：可通行地形（Passable Terrain）

> 對應現有 `TileType.NORMAL`，以新增 `terrain_variant: String` 欄位區分。

| ID | 名稱 | AP消耗 | 視線 | 位移 | 特殊規則 |
|----|------|--------|------|------|----------|
| `plains` | 🟩 平原/石板 | 1 | 開放 | 正常 | 預設地形，推擊滑行最佳跑道 |
| `brush` | 🌲 茂林/草叢 | 1 | **軟遮蔽** | 正常 | 外部無法鎖定草叢內目標；草叢內可自由攻外；著火後延燒 |
| `sand` | 🏜️ 沙地/礫石 | 1 | 開放 | **擊退 -1 格** | 高摩擦，被強制位移時滑行距離強制-1 |
| `swamp` | 🤎 天然泥地/沼澤 | **2** | 開放 | **完全免疫** | 站在此格無法被推/拉；不受地表泥沼效果疊加 |

**注意：**
- `brush` 的軟遮蔽：外部 → 內部鎖定需走至相鄰格；內部 → 外部不受遮蔽。
- `swamp` 的免疫位移與地表`mud`的免疫位移來源不同，兩者可獨立生效。

---

### ■ B 類：半阻擋地形（Semi-Impassable Terrain）

> 步行不可通行，飛行單位可跨越，視線不受阻。
> 對應新增 `TileType` 值，或以 `terrain_variant` 搭配特定規則判定。

| ID | 名稱 | 能否承載地表 | 被推入效果 | 特殊反應 |
|----|------|------------|----------|---------|
| `deep_water` | 🌊 深水/河流 | 僅限電/冰 | 步行單位：巨額傷害 + 強制傳送回岸邊（或秒殺，依體型） | 冰系技能 → 冰橋（暫時可步行）；雷系技能 → 感電整段河流 |
| `chasm` | 🕳️ 深淵/裂隙 | ❌ 無法承載 | 步行單位：**絕對秒殺** | 無化學反應 |

**`deep_water` 化學反應細節（延伸 §3.4）：**

| 施放技能類型 | 效果 |
|------------|------|
| 冰系技能 + 河流格 | 相連河流結成**冰橋**，可步行（1 AP），持續 N 回合 |
| 雷系技能 + 河流格 | 相連河流變為**感電水域（死亡水域）**，對水中所有單位造成毀滅打擊 |
| 火系技能 + 河流格 | 轉為**蒸汽雲**（大範圍），短暫遮蔽視線 |

---

### ■ C 類：硬阻擋地形（Hard-Block Terrain）

> 步行與飛行皆不可通行，視線完全遮蔽。
> 分為兩種來源：
> - **高地孤島（主要）**：生成器產生的無坡道高地，`tile_type = NORMAL` 但高度差不可跨越，裝飾後賦予 `mountain` variant。
> - **手工障礙物（次要）**：編輯器手動放置的 `TileType.OBSTACLE` 格，賦予 `wall` variant。

| ID | 名稱 | 硬掩體 | 碰撞傷害 | 來源 | 視覺特徵 |
|----|------|--------|---------|------|----------|
| `wall` | ⛰️ 高牆/廢墟 | ✅ 最強掩體 | **最大值** | 手工 `OBSTACLE` 格 | 人造石牆、廢墟磚石，緊密排列 |
| `mountain` | 🗻 山脈/巨石 | ✅ 最強掩體 | **最大值** | 高地孤島（自動裝飾） | 自然岩石群、山脈輪廓，不規則形狀 |

- `wall`：手工關卡編輯器放置的離散障礙物（1–2 格），隨機生成器**不自動產生**。
- `mountain`：生成器在 `_decorate_terrain()` 步驟中，對「無坡道接入的高地孤島」自動賦予此語意，作為視覺標記。底層仍是 `TileType.NORMAL` 的高度格，不可通行性來自高度差。

---

## 12.3 地表 × 地形交互矩陣（擴充 §3.4）

在 §3.4「底層地形 × 元素地表交互」基礎上，補充新地形類型的交互規則：

| 底層地形 | 元素地表/技能 | 結果 |
|---------|-------------|------|
| `sand` | 水域地表 | → 轉為**泥沼地表（Mud surface）** [造泥反應，已定義於§3.4] |
| `brush` | 火焰地表 | → 火焰**持續回合數×2**，每回合向相鄰`brush`格蔓延1格 |
| `deep_water` | 冰系技能 | → **冰橋**（步行可通行，1 AP/格，N 回合後回復深水） |
| `deep_water` | 雷系技能 | → **感電死亡水域**（整段相連河流） |
| `deep_water` | 火系技能 | → **大範圍蒸汽雲**（視線遮蔽） |
| `chasm` | 任何地表/技能 | → **無效**（深淵無法承載地表） |
| `swamp` | 任何地表 | → 地表正常疊加，但位移免疫維持不變 |

---

## 12.4 資料結構設計

### LevelTileData 擴充方案

在現有 `LevelTileData.gd` 上新增一個欄位：

```gdscript
# 現有欄位（維持不變）
@export_enum("normal", "obstacle", "ramp") var tile_type: int = TileType.NORMAL
@export var height: int = 0
@export var surface_id: String = "none"
@export var ramp_uphill_dir: Vector2i = Vector2i(1, 0)

# 新增欄位
@export_enum("plains","brush","sand","swamp","deep_water","chasm","wall","mountain")
var terrain_variant: String = "plains"
```

**`tile_type` × `terrain_variant` 對應關係（修正後）：**

| tile_type | height | terrain_variant | 可通行？ | 來源 |
|-----------|--------|-----------------|---------|------|
| `NORMAL` | 0 | `plains/brush/sand/swamp` | ✅步行 | 生成器可通行格 |
| `NORMAL` | ≥ 1 | `plains/sand`（高地上） | ✅步行（有坡道連接） | 生成器高地 |
| `NORMAL` | ≥ 1 | `mountain` | ❌步行（靠高度差阻擋） | 生成器孤立高地，僅裝飾標記 |
| `OBSTACLE` | 0 | `wall` | ❌步行/飛行 | 手工關卡編輯器 |
| `RAMP` | 0–2 | `plains` | ✅步行（坡道） | 生成器/手工 |
| *(新)* `SEMI_BLOCK` | 0 | `deep_water/chasm` | ❌步行；✅飛行 | 生成器裝飾後處理（見§12.5） |

**設計考量：**
- 維持現有 `NORMAL / OBSTACLE / RAMP` 三分法，`OBSTACLE` 語意改為「手工離散障礙物」。
- `mountain` 作為**視覺語意標記**疊加在高地 `NORMAL` 格上，不影響現有通行判定邏輯（通行仍由高度差決定）。
- 半阻擋地形（`deep_water / chasm`）建議新增 `TileType.SEMI_BLOCK` 枚舉值，因其飛行可通行的性質無法由 `OBSTACLE`（飛行也不可通行）正確表達。

### IsoGrid 擴充功能

| 函數名 | 說明 |
|--------|------|
| `get_terrain_variant(cell)` | 回傳該格 `terrain_variant` 字串 |
| `is_fly_passable(cell)` | `deep_water` / `chasm` 對飛行單位返回 `true` |
| `blocks_line_of_sight(cell)` | `wall` / `mountain` 返回 `true`；`brush` 依距離返回軟遮蔽 |
| `get_terrain_ap_cost(cell)` | `swamp` 返回 2，其餘返回 1 |
| `get_knockback_reduction(cell)` | `sand` 返回 1 |
| `is_terrain_displacement_immune(cell)` | `swamp` 返回 `true` |
| `get_push_in_effect(cell)` | `deep_water` = 傷害+傳送，`chasm` = 秒殺 |
| `can_apply_surface(cell, surface_id)` | `chasm` 一律返回 `false` |

---

## 12.5 隨機生成器：地形裝飾化後處理（Beautification Pass）

**問題**：當前生成器以高度差製造不可通行區域，但這些飛行孤島（高地島嶼）目前沒有任何視覺語意標記——它們看起來只是「比較高的普通格子」，缺乏地圖真實感。

**架構釐清**：
- 隨機生成的不可通行區域 = **步行孤立的高地島**（高度差 ≥ 2 無坡道，或高度差 1 但未放坡道）
- `TileType.OBSTACLE` 在生成器中不是主要不可通行手段，保留供手工關卡編輯器使用
- 美化後處理只操作 `_terrain_variant_map`（新增的裝飾資料層），**不修改** `_tile_type_map` 或 `_height_map`

**解決方案**：在 `_ensure_spawn_zone_connectivity()` 結束後、`_assign_surfaces()` 開始前，新增 `_decorate_terrain()` 步驟。

### 演算法步驟

```gdscript
func _decorate_terrain() -> void:
    _classify_fly_only_islands()      # Step 1：標記高地孤島 → mountain
    _convert_slim_islands_to_river()  # Step 2：細長孤島 → deep_water（平坦化）
    _paint_passable_variants()        # Step 3：可通行格多樣化
```

---

### Step 1 — 飛行孤島分類（`_classify_fly_only_islands`）

掃描所有高度 ≥ 1 的格子，BFS 收集「步行無法從 height 0 地面抵達」的連通高地群組。

**判定「步行孤立」**：從所有 height 0 的可通行格出發，沿現有坡道規則做 `_can_traverse_sim` 洪泛搜索，未被標記為可達的高地格即為「步行孤立」。

對每個步行孤立群組，依形狀賦予裝飾語意：

| 規則 | 條件 | 賦予 variant | 說明 |
|------|------|------------|------|
| **主流程** | 任何孤立高地群組 | `mountain` | 標準山體視覺，群組越大越像山脈 |
| **高聳峰頂** | 面積 1–3 格，且高度 = max_elevation | `mountain`（孤峰） | 視覺上像突出的石柱 |
| **高地臺地** | 面積 ≥ 10 格，高度一致 | `mountain`（臺地） | 大面積平頂高地 |

同時，對孤立高地的**四鄰 height 0 格**（緊貼懸崖底部）賦予 `mountain`（崖腳）語意，強化山的「根部」輪廓感。

---

### Step 2 — 細長孤島轉河流（`_convert_slim_islands_to_river`）

**設計動機**：當高地孤島的形狀是細長走廊時，視覺上不像山脈。將其**替換為 height 0 的 `deep_water`**，更自然地解釋為「一條河流切割戰場」。

條件：孤立高地群組面積 ≥ 5 格，且邊界框長寬比 ≥ 2.5:1

轉換步驟：
1. 將群組所有格的 `_height_map` 設回 0（平坦化）
2. 同步清除這些格子上的坡道記錄
3. 賦予 `terrain_variant = deep_water`
4. **重新執行** `_prune_invalid_ramps()`，清除因平坦化而失效的相鄰坡道
5. 若此轉換導致玩家-敵人連通性斷線，**放棄轉換**（恢復高地，保留 `mountain` 標記）

**河流視覺連通保護**：
- 細長 `deep_water` 群組若兩端未連接地圖邊緣，嘗試沿最短路徑向最近邊緣延伸 1–2 格，強化「水從邊界流入」的視覺感。
- 延伸的格子同樣 height = 0 + `deep_water` variant。

---

### Step 3 — 可通行格地面繪製（`_paint_passable_variants`）

對所有可通行格（`TileType.NORMAL`）依區域規則賦予地面變體，增加多樣性：

| 區域 | 優先地形 | 次要地形 | 規則 |
|------|---------|---------|------|
| 玩家出生區（底部 35%） | `plains` | `sand`（少量） | 開放空間，便於走位 |
| 中段戰鬥區（35–65%） | `brush`（密集群生成） | `plains` / `sand` | 增加掩體趣味性；以 cluster_strength 控制草叢密度 |
| 敵方區域（頂部 35%） | `brush` | `plains` / `swamp`（沼澤陷阱） | 守方優勢地形 |
| 河流周邊（deep_water 相鄰格） | `swamp`（濕地邊緣）| `plains` | 過渡視覺，強化河流感 |
| 高地頂部（height ≥ 2） | `plains` / `sand` | — | 高地往往是平坦草地或岩石地 |

**可通行地形的密度參數（建議加入生成器 UI 控制）**：

| 新參數 | 預設 | 說明 |
|--------|------|------|
| `brush_coverage` | 0.20 | 中段地圖中草叢格佔可通行格比例 |
| `sand_coverage` | 0.10 | 沙地佔比 |
| `swamp_coverage` | 0.08 | 沼澤佔比（偏好河流旁與敵方區） |

---

## 12.6 生成器整合後的完整流程

```
generate()
 ├── _init_maps()                     ← 新增初始化 _terrain_variant_map
 ├── _generate_height_map()
 ├── _place_obstacles()               ← 可選，生成器 UI「Obstacles」核取框
 ├── [_fix_blocked_corridors()]       ← OBSTACLE 連通修復（若有 obstacle）
 ├── _place_ramps()
 ├── _ensure_spawn_zone_connectivity()
 ├── ★ _decorate_terrain()            ← 新增
 │    ├── _classify_fly_only_islands()     ← 飛行孤島 → mountain
 │    ├── _convert_slim_islands_to_river() ← 細長孤島 → deep_water（height=0）
 │    └── _paint_passable_variants()       ← 可通行格多樣化
 └── _assign_surfaces()               ← 已有，需跳過 deep_water/chasm 格
```

> **注意**：`_classify_fly_only_islands()` 必須在 `_convert_slim_islands_to_river()` 之前執行，因為後者可能改變高度圖。河流轉換後，若 `deep_water` 的相鄰格已被 `_paint_passable_variants()` 排隊塗裝，需優先賦予 `swamp`（濕地緩衝帶）語意。

---

## 12.7 視覺素材需求清單

以下為美術方向的參考描述（等距視角）：

| Variant | 地板圖片 | 填充物件 | 視覺重點 |
|---------|---------|---------|---------|
| `plains` | 灰/棕色石板、平整草地 | 無 | 乾淨、高對比度，主戰場地板 |
| `brush` | 深綠草地底 | 小灌木叢 Sprite（Y-sort） | 給玩家清楚的「遮蔽區」感 |
| `sand` | 黃棕沙土、礫石 | 偶有小石塊裝飾 | 低摩擦感，顏色明亮醒目 |
| `swamp` | 深暗色泥濘、黃綠泥水 | 枯枝、水草 | 「怪物老家」感，顏色深沉 |
| `deep_water` | 藍色水面（流動動畫） | 波紋效果 | 等距菱形水紋，邊緣有岸線 |
| `chasm` | 全黑虛空 | 細邊裂縫光暈 | 恐懼感，底部漸隱至黑暗 |
| `wall` | — | 石牆 Block（高 Y-sort） | 人工切割感，矩形輪廓 |
| `mountain` | — | 岩石山堆（高 Y-sort） | 不規則輪廓，多個高度層次 |

---

## 12.8 實作優先順序建議

| 優先度 | 項目 | 說明 |
|--------|------|------|
| ★★★ | `terrain_variant` 欄位加入 `LevelTileData` + 生成器 `_terrain_variant_map` | 基礎資料結構，其他功能的前提 |
| ★★★ | 生成器 `_classify_fly_only_islands()` | 解決「無坡道高地無語意」核心視覺問題；最短路徑見效 |
| ★★★ | 生成器 `_convert_slim_islands_to_river()` | 解決「大塊走不到區域」的視覺合理化；需修改 `_height_map` |
| ★★☆ | 生成器 `_paint_passable_variants()` | 增加地圖可通行格多樣性 |
| ★★☆ | `IsoGrid` 讀取 `terrain_variant`，實作 `get_terrain_ap_cost` / `is_terrain_displacement_immune` | `swamp`/`sand` 機制落地 |
| ★★☆ | `TileType.SEMI_BLOCK` 新枚舉 + `deep_water`/`chasm` 飛行通行邏輯 | `deep_water` 的機制完整性（河流攻防） |
| ★★☆ | `brush` 軟遮蔽 LoS 判定 | 豐富戰術深度 |
| ★☆☆ | 美術素材替換 | 視覺最終呈現 |
| ★☆☆ | 生成器 UI 新增 `brush/sand/swamp_coverage` 參數 | 設計師調控工具 |

---

## 相關文件

- [03-core-combat-system.md](03-core-combat-system.md) — §3.4 底層地形定義（本文件為其實作延伸）
- [11-random-map-generator.md](11-random-map-generator.md) — 生成器演算法說明
- [10-level-data-editing.md](10-level-data-editing.md) — `LevelConfigData` 欄位說明
