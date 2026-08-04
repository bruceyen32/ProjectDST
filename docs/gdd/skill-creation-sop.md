# Skill Creation SOP (Standard Operating Procedure)

> 本文件說明如何在 ProjectDST 中從頭建立一個新技能，使用模組化效果系統。
> 最後更新：2026-07-31（階段 D）

---

## 決策流程

```mermaid
flowchart TD
    A[新技能需求] --> B{現有模組可組裝?}
    B -->|是| C[撰寫 CSV + .tres + 組裝模組]
    B -->|否| D[實作新 SkillEffectModule]
    D --> E[測試模組獨立行為]
    E --> C
    C --> F[加入 localization key]
    F --> G[測試關卡驗證]
    G --> H[標記 COMPLETE]
```

---

## Step 1: CSV 資料列

在 `resources/units/skills/skill_data.csv` 新增一行：

| 欄位 | 說明 | 範例 |
|------|------|------|
| `id` | 唯一識別名（`{class}_{name}`） | `warrior_push` |
| `ap_cost` | AP 消耗 | `2` |
| `cooldown_turns` | 冷卻回合數 | `2` |
| `range` | 施放距離（曼哈頓） | `1` |
| `area_radius` | AoE 半徑（0=單格） | `0` |
| `target_type` | `single_enemy` / `single_ally` / `area` / `self` / `line` | `single_enemy` |
| `effect_pattern` | `single` / `front_sweep_3` | `single` |
| `damage_type` | `physical` / `fire` / `ice` / `lightning` / `heal` | `physical` |
| `base_damage` | 基礎傷害/治療值 | `10` |
| `damage_multiplier` | 攻擊力倍率 | `0.5` |
| `knockback_force` | 正=推遠，負=拉近，0=無 | `2` |
| `can_target_empty_cell` | TRUE/FALSE | `FALSE` |
| `ignore_line_of_sight` | TRUE/FALSE | 留空 |
| `surface_effect` | 地表 ID（空=無） | `fire` |
| `surface_effect_when_hit` | 擊中後地表轉換 | 留空 |
| `implementation_status` | `complete` / `partial` / `stub` | `complete` |

---

## Step 2: .tres 技能資源

在 `resources/units/skills/` 建立 `skill_{id}.tres`，從既有模板複製並修改。

**若使用模組**：需在 .tres 中引用模組腳本並建立 inline SubResource 或外部 .tres 模組實例。

**最小範例**（純 DamageModule）：
```tres
[gd_resource type="Resource" script_class="SkillData" load_steps=4 format=3]
[ext_resource type="Script" path="res://scripts/units/SkillData.gd" id="1"]
[ext_resource type="Script" path="res://scripts/battle/skills/modules/DamageModule.gd" id="2"]

[sub_resource type="Resource" id="sub_damage"]
script = ExtResource("2")
module_id = "damage_example"
enabled = true
execution_order = 0
use_skill_values = true
auto_knockback = true

[resource]
script = ExtResource("1")
skill_name_key = "skill.example.name"
description_key = "skill.example.desc"
ap_cost = 2
# ...（其他欄位直接貼 CSV 值）...
effects = Array[ExtResource("2")]([SubResource("sub_damage")])
```

**多模組範例**（Damage + Status）：
```tres
[sub_resource type="Resource" id="sub_damage"]
script = ExtResource("2")
# ...

[sub_resource type="Resource" id="sub_status"]
script = ExtResource("3")
module_id = "status_armor_break"
rounds = 2
target_selector = 2
# ...

effects = Array[ExtResource("2")]([SubResource("sub_damage"), SubResource("sub_status")])
```

**load_steps 計算**：`2 + (模組腳本數) + (sub_resource 數)`

---

## Step 3: 註冊到 SKILL_PATHS

在 `scripts/units/SkillDataCsvLoader.gd` 的 `SKILL_PATHS` 字典中加入映射：
```gdscript
"example_skill_id": "res://resources/units/skills/skill_example.tres",
```

---

## Step 4: Localization

在 `resources/text/game_strings.csv` 加入至少兩個 key：
- `skill.{id}.name` — 技能顯示名稱
- `skill.{id}.desc` — 技能描述

---

## Step 5: 測試驗證

在 `scenes/battle/SkillTestBattleScene.tscn` 中測試技能。驗證項目：
- [ ] 目標選擇範圍正確
- [ ] 傷害/治療數值符合公式
- [ ] 狀態效果正確施加與清除
- [ ] 位移方向與距離正確
- [ ] 地表效果正確施加與化學反應
- [ ] AP/CD 操作正確
- [ ] 冷卻回合計算正確

---

## 可用模組一覽

| 模組 | 腳本 | 典型用途 |
|------|------|---------|
| **DamageModule** | `modules/DamageModule.gd` | 傷害 + 擊退 + 擊中地表 |
| **HealModule** | `modules/HealModule.gd` | 治療 + Guard + Death Ward |
| **ApplyStatusModule** | `modules/ApplyStatusModule.gd` | 萬用狀態施加（4 種 TargetSelector） |
| **KnockbackModule** | `modules/KnockbackModule.gd` | 推/拉/拉至正前方 |
| **SurfacePaintModule** | `modules/SurfacePaintModule.gd` | 地表塗抹（單格/線/AoE） |
| **ProjectileModule** | `modules/ProjectileModule.gd` | 投射物動畫（前置模組） |
| **SpawnWallModule** | `modules/SpawnWallModule.gd` | 生成牆體 |
| **ApCooldownModule** | `modules/ApCooldownModule.gd` | AP 操作 / CD 縮減 |
| **LinkGuardModule** | `modules/LinkGuardModule.gd` | 傷害轉移連結 |
| **DelayedMarkerModule** | `modules/DelayedMarkerModule.gd` | 延遲爆炸標記 |

---

## 何時實作新模組

若需求**無法**透過組合既有模組達成（例如特殊的兩階段選取、條件觸發、複雜 AI 行為），則在 `scripts/battle/skills/modules/` 下新建一個繼承 `SkillEffectModule` 的腳本。

新模組需實作的生命週期方法：
- `can_execute(context)` — 判斷是否執行（必要）
- `execute(context)` — 主邏輯
- `execute_pre_damage(context)` — 傷害前處理
- `filter_targetable_cells(context, cells)` — 目標過濾
- `advance_round(manager)` — 回合更新（如延遲效果）
