# Skill Implementation Status

> 技能實作完成度追蹤表。此文件隨重構階段更新，作為企劃與開發的共用參考。
> 狀態定義見 `scripts/units/SkillData.gd` 中的 `ImplementationStatus` 枚舉。

## Status Legend

| Status | 含義 | 模組管線行為 |
|--------|------|-------------|
| `COMPLETE` | 完整實裝，已通過模組管線遷移並驗證 | 走模組管線（SkillRuntimeBuilder） |
| `COMPLETE (legacy)` | 完整實裝並已驗證，但尚未遷移至模組管線 | 走職業 Logic 備援 |
| `RETIRED (compat)` | 不再出現在玩家技能池，僅保留舊存檔／舊關卡相容 | 不新增內容；僅維護既有執行路徑 |
| `PARTIAL` | 部分實裝，缺功能或邊界處理不完整 | 強制沿用職業 Logic |
| `STUB` | 佔位定義，無實際可執行內容 | 強制沿用職業 Logic（若無則報錯） |
| `DEPRECATED` | 已棄用，保留定義僅供向後相容 | 不執行 |

---

## 當前狀態總覽

最後更新：2026-08-08（戰士核心迭代 I0–I6 功能與測試驗收完成；模組化遷移待排程）

### 概覽

| | 總計 | COMPLETE (modular) | COMPLETE (legacy) | PARTIAL | STUB | DEPRECATED |
|---|------|--------------------|--------------------|---------|------|------------|
| **玩家技能** | 32 | 11 | 16 | 5 | 0 | 0 |
| **敵方技能** | 10 | 0 | 0 | 0 | 10 | 0 |

---

## 已遷移至模組管線（COMPLETE modular）

| 技能 ID | 使用模組 | 遷移日期 |
|---------|---------|---------|
| `warrior_push` | DamageModule (damage + knockback) | 2026-07-31 |
| `cleric_holy_mend` | HealModule (heal + guard + death_ward) | 2026-07-31 |
| `mage_steam_veil` | SurfacePaintModule (steam surface, 2 rounds) | 2026-07-31 |
| `warrior_wall_raise` | SpawnWallModule (hp=2, duration=3) | 2026-07-31 |
| `mage_ice_bridge` | SurfacePaintModule (ice, line) | 2026-07-31 |
| `mage_phase_mortar` | DamageModule + ApplyStatusModule (armor_break=2) | 2026-07-31 |
| `cleric_ap_tithe` | ApCooldownModule (ADD_AP=1, single ally) | 2026-07-31 |
| `cleric_consecrated_lane` | SurfacePaintModule (holy, line, owner=cast) | 2026-07-31 |
| `cleric_clockwork_benediction` | HealModule + ApCooldownModule (CD-1, max 2 allies) | 2026-07-31 |
| `cleric_sanctify_rain` | HealModule + SurfacePaintModule (water, AoE) | 2026-07-31 |

---

## 玩家技能逐項狀態

### ⚔️ Warrior（戰士）

| 技能 ID | 狀態 | 缺漏項目 | 預計補齊階段 |
|---------|------|---------|-------------|
| `warrior_shoulder_charge` | COMPLETE (legacy) | 已驗收；待突進／撞擊模組化 | 模組化遷移 |
| `warrior_heavy_suppression` | COMPLETE (legacy) | 已驗收；待失衡條件、消耗與事件期限模組化 | 模組化遷移 |
| `warrior_challenge_roar` | COMPLETE (legacy) | 已驗收；待挑釁 AI 政策與事件期限模組化 | 模組化遷移 |
| `warrior_shield_stance` | COMPLETE (legacy) | 已驗收；待事件期限狀態模組化 | 模組化遷移 |
| `warrior_guard_oath` | COMPLETE (legacy) | 已驗收；待一次性護衛模組化 | 模組化遷移 |
| `warrior_line_counter` | COMPLETE (legacy) | 已驗收；待移動事件反應模組化 | 模組化遷移 |
| `warrior_indomitable_counterattack` | COMPLETE (legacy) | 已驗收；待受傷事件被動模組化 | 模組化遷移 |
| `warrior_push` | RETIRED (compat) | 保留作敵方推擊測試與舊內容相容；不再出現在玩家池 | — |
| `warrior_sweep` | COMPLETE (legacy) | 已驗收；待失衡條件與 AP 修正模組化 | 模組化遷移 |
| `warrior_formation_execution` | COMPLETE (legacy) | 已驗收；待失衡條件與消耗模組化 | 模組化遷移 |
| `warrior_cliff_crash` | COMPLETE (legacy) | 已驗收；待跳下事件被動模組化 | 模組化遷移 |
| `warrior_cliff_execution` | COMPLETE (legacy) | 已驗收；待高差條件與跳斬模組化 | 模組化遷移 |
| `warrior_anchor_roar` | COMPLETE (legacy) | 已驗收；待範圍錨定與事件期限模組化 | 模組化遷移 |
| `warrior_iron_pin` | RETIRED (compat) | 不再出現在玩家池 | — |
| `warrior_shield_step` | RETIRED (compat) | 不再出現在玩家池 | — |
| `warrior_wall_raise` | RETIRED (compat) | 不再出現在玩家池 | — |
| `warrior_wall_sentence` | RETIRED (compat) | 不再出現在玩家池 | — |
| `warrior_seismic_guard` | RETIRED (compat) | 不再出現在玩家池 | — |
| `warrior_breach_hook` | RETIRED (compat) | 不再出現在玩家池 | — |

### 🔥 Mage（法師）

| 技能 ID | 狀態 | 缺漏項目 | 預計補齊階段 |
|---------|------|---------|-------------|
| `mage_fireball` | COMPLETE | — | — |
| `mage_thunder_lance` | COMPLETE | — | — |
| `mage_teleport` | PARTIAL | 有兩階段 hook（is_two_phase / begin_phase2 / execute_two_phase），但 execute() 未處理。需確認 phase2 是否覆蓋所有邊界 | B |
| `mage_steam_veil` | COMPLETE | — | — |
| `mage_ice_bridge` | COMPLETE | — | — |
| `mage_delayed_detonation` | COMPLETE | — | — |
| `mage_tempest_drop` | COMPLETE | — | — |
| `mage_phase_mortar` | COMPLETE | — | — |

### 🗡️ Rogue（盜賊）

| 技能 ID | 狀態 | 缺漏項目 | 預計補齊階段 |
|---------|------|---------|-------------|
| `rogue_hook_pull` | COMPLETE | — | — |
| `rogue_shadow_stab` | PARTIAL | 僅在 process_post_hit 處理背刺/處決，無獨立 execute。確認是否應作為獨立主動技 | B |
| `rogue_poison_edge` | COMPLETE | — | — |
| `rogue_oil_skate` | COMPLETE | — | — |
| `rogue_chain_drag` | COMPLETE | — | — |
| `rogue_wire_trip` | COMPLETE | — | — |
| `rogue_shadow_exchange` | COMPLETE | — | — |
| `rogue_predator_arc` | PARTIAL | 僅 post_hit 處理；CSV 標記 `front_sweep_3` 但無範圍過濾 | B |
| `rogue_night_harvest` | PARTIAL | filter 要求目標具特定狀態，`_has_night_harvest_status` 實作需確認狀態來源與疊加規則 | B |

### ✨ Cleric（聖職者）

| 技能 ID | 狀態 | 缺漏項目 | 預計補齊階段 |
|---------|------|---------|-------------|
| `cleric_holy_mend` | COMPLETE | — | — |
| `cleric_sanctify_rain` | COMPLETE | — | — |
| `cleric_ap_tithe` | COMPLETE | — | — |
| `cleric_guiding_lift` | COMPLETE | — | — |
| `cleric_consecrated_lane` | COMPLETE | — | — |
| `cleric_vow_of_intercept` | COMPLETE | — | — |
| `cleric_clockwork_benediction` | COMPLETE | — | — |
| `cleric_last_light` | COMPLETE | — | — |

---

## 敵方技能（全部 STUB）

定義於 `resources/units/skills/enemy_skill_data.csv`，共 10 個技能無對應 Logic 或模組實作。
敵方技能管線尚未接入主戰鬥流程。

| 敵方 ID | 技能 ID | 用途 |
|---------|---------|------|
| `enemy_warrior` | `enemy_warrior_heavy_charge` | 前2回合主動壓迫用 |
| `enemy_warrior` | `enemy_warrior_guard` | 壓迫後冷卻回合防守 |
| `enemy_archer_scout` | `enemy_scout_suppressing_shot` | 鎖定高機動角色 |
| `enemy_archer_scout` | `enemy_scout_retreat_step` | 近戰貼身時拉開距離 |
| `enemy_goblin_shaman` | `enemy_shaman_ap_tax` | 對高AP目標施加行動稅 |
| `enemy_goblin_shaman` | `enemy_shaman_hex` | 削弱玩家增益節奏 |
| `enemy_trap_thrower` | `enemy_trap_push` | 先推向邊界 |
| `enemy_trap_thrower` | `enemy_trap_heavy_throw` | 第二段投擲處刑 |
| `enemy_resonance_core` | `enemy_resonance_mark` | 低反應時鋪標記 |
| `enemy_resonance_core` | `enemy_resonance_retaliate` | 高反應時反噬收束 |

---

## 維護規則

1. 每次重構階段結束時更新此表。
2. 技能從 `PARTIAL` → `COMPLETE` 需搭配測試場景驗證。
3. `STUB` 技能若超過兩個階段未補齊，應轉為設計文件或移除定義。
4. 本表與 `skill_data.csv` 的 `implementation_status` 欄位保持同步；CSV 為權威來源。
