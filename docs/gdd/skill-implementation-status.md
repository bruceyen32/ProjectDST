# Skill Implementation Status

> 技能實作完成度追蹤表。此文件隨重構階段更新，作為企劃與開發的共用參考。
> 狀態定義見 `scripts/units/SkillData.gd` 中的 `ImplementationStatus` 枚舉。

## Status Legend

| Status | 含義 | 模組管線行為 |
|--------|------|-------------|
| `COMPLETE` | 完整實裝並驗證；可由通用配方與／或專屬能力模組組成 | 走正式技能管線（SkillRuntimeBuilder） |
| `COMPLETE (legacy)` | 完整實裝並已驗證，但尚未遷移至模組管線 | 走職業 Logic 備援 |
| `RETIRED (compat)` | 不再出現在玩家技能池，僅保留舊存檔／舊關卡相容 | 不新增內容；僅維護既有執行路徑 |
| `PARTIAL` | 部分實裝，缺功能或邊界處理不完整 | 強制沿用職業 Logic |
| `STUB` | 佔位定義，無實際可執行內容 | 強制沿用職業 Logic（若無則報錯） |
| `DEPRECATED` | 已棄用，保留定義僅供向後相容 | 不執行 |

---

## 當前狀態總覽

最後更新：2026-08-20（牧師新版九招已接入模組管線；時序祝禱退出正式池並僅保留相容）

### 概覽

| | 總計 | COMPLETE (modular) | COMPLETE (legacy) | PARTIAL | STUB | DEPRECATED |
|---|------|--------------------|--------------------|---------|------|------------|
| **玩家技能** | 68 | 38 | 20 | 1 | 0 | 9 |
| **敵方技能** | 10 | 0 | 0 | 0 | 10 | 0 |

---

## 已遷移至模組管線（COMPLETE modular）

| 技能 ID | 使用模組 | 遷移日期 |
|---------|---------|---------|
| `warrior_push` | DamageModule (damage + knockback) | 2026-07-31 |
| `cleric_holy_mend` | HealModule（單體治療 + death_ward） | 2026-08-20 |
| `mage_steam_veil` | SurfacePaintModule (steam surface, 2 rounds) | 2026-07-31 |
| `warrior_wall_raise` | SpawnWallModule (hp=2, duration=3) | 2026-07-31 |
| `mage_ice_bridge` | SurfacePaintModule (ice, line) | 2026-07-31 |
| `mage_phase_mortar` | DamageModule + ApplyStatusModule (armor_break=2) | 2026-07-31 |
| `cleric_ap_tithe` | ApCooldownModule (ADD_AP=1, single ally) | 2026-07-31 |
| `cleric_consecrated_lane` | SurfacePaintModule（2 回合 holy 直線、隊伍歸屬） | 2026-08-20 |
| `cleric_sanctify_rain` | HealModule + BlessedWaterModule（群療、2 回合祝福水域） | 2026-08-20 |
| `cleric_guiding_lift` | HealModule + RescuePullModule（治療、祝福水域優先落點、原格封鎖） | 2026-08-20 |
| `cleric_vow_of_intercept` | FirstHitWardModule（下一次敵方攻擊傷害 -70%） | 2026-08-20 |
| `cleric_last_light` | HealModule + RescuePullModule（35% HP 門檻、命途守護、安全牽引） | 2026-08-20 |
| `cleric_order_reset` | CleanseSupportModule（分類淨化、下一技能 AP -1） | 2026-08-20 |
| `cleric_tidal_benediction` | TidalBenedictionModule（同隊相連祝福水域群補、1 回合 Guard） | 2026-08-20 |
| `rogue_tar_flask` | SurfacePaintModule（半徑 1、油污 2 回合） | 2026-08-20 |
| `rogue_ambush_stab` | RogueSingleTargetModule（潛行背刺） | 2026-08-20 |
| `rogue_shadow_feint` | RogueDashModule（短衝刺、潛行） | 2026-08-20 |
| `rogue_veil_reserve` | ReserveApModule（剩餘 AP 儲存、最高 10 AP） | 2026-08-20 |
| `rogue_mist_step` | RogueDashModule（蒸氣強化衝刺） | 2026-08-20 |
| `rogue_hunter_mark` | RogueHunterMarkModule | 2026-08-20 |
| `rogue_silent_cut` | RogueSingleTargetModule（刺殺破綻） | 2026-08-20 |
| `rogue_mist_barrage` | RogueSingleTargetModule（單體多段） | 2026-08-20 |
| `rogue_throat_execution` | RogueSingleTargetModule（單體處刑、AP 回收） | 2026-08-20 |
| `rogue_night_return` | RogueNightReturnModule | 2026-08-20 |
| `warrior_indomitable_counterattack` | IndomitableCounterattackModule（受傷累積、下回合 CD 重置、暫時 +2 AP 上限） | 2026-08-09 |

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
| `warrior_indomitable_counterattack` | COMPLETE | — | — |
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
| `mage_fireball` | COMPLETE | `ProjectileModule`、範圍傷害與火地表反應模組配方；油火、水火與冰火由共用 SurfaceSystem 處理 | 法師 M3 |
| `mage_thunder_lance` | COMPLETE | 直線傷害 + 上限 12 格、2 回合的共用感電水域模組；不再施加舊單位感電 | 法師 M3 |
| `mage_teleport` | COMPLETE | `UnitTeleportModule` 兩段選取；可調友敵、地形與高度限制，落地結算地表與允許的進場事件 | 法師 M4 |
| `mage_frost_fan` | COMPLETE | 扇形三格傷害 + 2 回合冰地；一般水域接共用局部凍結服務 | 法師 M3 |
| `mage_flame_resonance` | COMPLETE | 單體火傷；主目標施放瞬間站在火海時，追擊同一相連火海中的其他敵人一次 | 法師 M4 |
| `mage_ice_crystal_shatter` | COMPLETE | 指定冰格，連通冰地全數消耗（傷害計數上限 6），並在選定格半徑 1 爆發；凍水還原水域 | 法師 M4 |
| `mage_lightning_grid_lock` | COMPLETE | 指定感電水域，立刻傷害其連通區敵人並超載 1 回合；不會擴張普通水域 | 法師 M4 |
| `mage_molten_core_bombardment` | COMPLETE | 單體高火傷；僅主擊擊殺時在目標格半徑 2 鋪火海，並接共用油火反應 | 法師 M5 |
| `mage_ice_coffin` | COMPLETE | 指定冰地敵人，套用凍結兩次完整行動；不含未定案的碎裂或解除規則 | 法師 M5 |
| `mage_thunder_prison_pressure` | COMPLETE | 範圍敵人依施放瞬間地表套用下一次 AP 上限 -1／-2／-3；普通水域先 -1 再轉感電 | 法師 M5 |
| `mage_steam_veil` | RETIRED (compat) | 蒸汽改由水火反應產生；舊資源僅供相容，待正式池／Debug 清理 | 法師核心迭代 |
| `mage_ice_bridge` | RETIRED (compat) | 新版冰不造路；舊資源僅供相容，待正式池／Debug 清理 | 法師核心迭代 |
| `mage_delayed_detonation` | RETIRED (compat) | 新版法師不採延遲引爆；舊資源僅供相容，待正式池／Debug 清理 | 法師核心迭代 |
| `mage_tempest_drop` | RETIRED (compat) | 由雷獄降壓取代高階雷系定位；舊資源僅供相容，待正式池／Debug 清理 | 法師核心迭代 |
| `mage_phase_mortar` | RETIRED (compat) | 不在新版 10 招法師正式池；舊資源僅供相容，待正式池／Debug 清理 | 法師核心迭代 |

### 🌿 Shaman（薩滿）

| 技能 ID | 狀態 | 模組／玩法 | 驗收狀態 |
|---------|------|-----------|----------|
| `shaman_earthvein_shock` | COMPLETE | 單點土傷、升高 1、連通流體外擴一圈／碎冰 | 已完成基礎手測 |
| `shaman_gale_line` | COMPLETE | 寬 3 格風線、群體推移、火焰延燒與受風蒸汽偏移 | 已完成基礎手測 |
| `shaman_earth_lift` | COMPLETE | 單格升高 2、持續 2 回合、單位隨格升降 | 已完成基礎手測 |
| `shaman_rock_stairs` | COMPLETE | 沿線依序升高 1／2／3、持續 2 回合 | 已完成基礎手測 |
| `shaman_rock_ridge` | COMPLETE | 五格鋸齒岩脊升高 3、持續 2 回合 | 已完成基礎手測 |
| `shaman_sinkhole_basin` | COMPLETE | 相連異常地表降至高度 -1、持續 2 回合 | 已完成基礎手測 |
| `shaman_worldwind` | COMPLETE | `GlobalDirectionalWindModule`；全圖自由方向強制位移 | 自動配方驗證通過，待手測 |
| `shaman_volcanic_eruption` | COMPLETE | `VolcanicEruptionModule`；指定範圍爆發＋全圖分散火雨 | 固定 seed 驗證通過，待手測 |
| `shaman_earthquake` | COMPLETE | `DamageModule`＋`StatusEffectModule`；範圍土傷與失衡 | 自動配方驗證通過，待手測 |

### 🗡️ Rogue（盜賊）

| 技能 ID | 狀態 | 缺漏項目 | 預計補齊階段 |
|---------|------|---------|-------------|
| `rogue_tar_flask` | COMPLETE | 半徑 1 油污鋪設 2 回合；無直接傷害 | 盜賊 R1 |
| `rogue_ambush_stab` | COMPLETE | 單體物理傷害；潛行起手總傷害 ×1.5 | 盜賊 R1 |
| `rogue_shadow_feint` | COMPLETE | 短衝刺後潛行；蒸氣起點／終點保留一次攻擊後潛行 | 盜賊 R1 |
| `rogue_veil_reserve` | COMPLETE | `ReserveApModule`；儲存最多 6 AP 並使下次行動最高以 10 AP 開始 | 盜賊 R2 |
| `rogue_mist_step` | COMPLETE | 基礎 2 格衝刺；蒸氣起點／終點改為 4 格並保留原潛行 | 盜賊 R2 |
| `rogue_hunter_mark` | COMPLETE | 下一次單體技能 +35% 傷害；該次擊殺返還 1 AP | 盜賊 R2 |
| `rogue_silent_cut` | COMPLETE | 潛行或側背命中留下刺殺破綻；下次單體技能 +30% 傷害 | 盜賊 R2 |
| `rogue_mist_barrage` | COMPLETE | 固定單體 2 擊；施放者或目標在蒸氣時改為 3 擊 | 盜賊 R3 |
| `rogue_throat_execution` | COMPLETE | 僅可針對生命 ≤40% 或已標記目標；低血增傷並於擊殺返還 2 AP | 盜賊 R3 |
| `rogue_night_return` | COMPLETE | 本回合下次新版盜賊單體技能擊殺後重獲潛行與移動；蒸氣擊殺縮短其他冷卻 | 盜賊 R3 |
| `rogue_hook_pull` | RETIRED (compat) | 不再出現於新版盜賊技能池 | — |
| `rogue_shadow_stab` | RETIRED (compat) | 由《伏擊刺擊》取代 | — |
| `rogue_poison_edge` | RETIRED (compat) | 第一版新盜賊不納入毒與 DoT 流派 | — |
| `rogue_oil_skate` | RETIRED (compat) | 油污鋪設與機動職責改由焦油瓶、霧行分擔 | — |
| `rogue_chain_drag` | RETIRED (compat) | 不再出現於新版盜賊技能池 | — |
| `rogue_wire_trip` | RETIRED (compat) | 不再出現於新版盜賊技能池 | — |
| `rogue_shadow_exchange` | RETIRED (compat) | 不再出現於新版盜賊技能池 | — |
| `rogue_predator_arc` | RETIRED (compat) | 新版盜賊不保留群體收割定位 | — |
| `rogue_night_harvest` | RETIRED (compat) | 新版盜賊不納入 DoT 處刑流派 | — |

### ✨ Cleric（聖職者）

| 技能 ID | 狀態 | 缺漏項目 | 預計補齊階段 |
|---------|------|---------|-------------|
| `cleric_holy_mend` | COMPLETE | — | — |
| `cleric_sanctify_rain` | COMPLETE | — | — |
| `cleric_ap_tithe` | COMPLETE | — | — |
| `cleric_guiding_lift` | COMPLETE | — | — |
| `cleric_consecrated_lane` | COMPLETE | — | — |
| `cleric_vow_of_intercept` | COMPLETE | — | — |
| `cleric_last_light` | COMPLETE | — | — |
| `cleric_order_reset` | COMPLETE | — | — |
| `cleric_tidal_benediction` | COMPLETE | — | — |
| `cleric_clockwork_benediction` | RETIRED (compat) | 舊版效果只供既有存檔相容；不在正式 draft／Debug 池 | — |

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
