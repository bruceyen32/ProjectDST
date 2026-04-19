$path = 'd:\ProjectDST\docs\gdd\14-skill-pool-concrete-design.csv'
$rows = Import-Csv -Path $path

$map = @{
  'warrior_00_slash' = @('已實作','基礎傷害與橫掃已可用')
  'warrior_00_push' = @('已實作','傷害與擊退已可用')
  'mage_00_fireball' = @('已實作','火球特判、油汙連鎖與蒸汽反應已可用')
  'mage_00_rainstorm' = @('已實作','範圍與潮濕3回合已可用')
  'mage_00_thunder_lance' = @('已實作','直線與水域感電特判已可用')
  'mage_00_teleport' = @('已實作','選單位後傳送至空格流程已可用')
  'rogue_00_shadow_stab' = @('已實作','基礎單體傷害已可用')
  'rogue_00_hook_pull' = @('已實作','傷害與拉近2格已可用')
  'cleric_00_holy_mend' = @('已實作','單體治療已可用')
  'cleric_00_sanctify_rain' = @('已實作','範圍治療與水地表已可用')

  'warrior_01_battering_drive' = @('部分實作','傷害與擊退已可用；失衡1回合未實作')
  'warrior_02_bulwark_step' = @('部分實作','拉1格已可用；守護1回合未實作')
  'warrior_03_iron_pin' = @('部分實作','傷害已可用；定身1回合未實作')
  'warrior_04_rampart_hook' = @('已實作','直線傷害與拉2格已可用')
  'warrior_05_faultline_cleave' = @('部分實作','扇形傷害與推1格已可用；流血1回合未實作')
  'warrior_06_wall_sentence' = @('部分實作','高傷害與推1格已可用；靠牆條件與暈眩未實作')
  'warrior_07_phalanx_exchange' = @('部分實作','目前為單體治療；換位與傷害轉移未實作')
  'warrior_08_seismic_guard' = @('部分實作','自身範圍傷害與擊退已可用；反擊待命未實作')
  'warrior_09_breach_lane' = @('已實作','直線多格傷害與推2格已可用')
  'warrior_10_ember_ram' = @('部分實作','火屬性傷害、擊退與地表反應已可用；燃燒2回合狀態未實作')

  'mage_01_elemental_surge' = @('已實作','範圍傷害與地表鋪設已可用')
  'mage_02_steam_veil' = @('部分實作','可鋪設水地表；蒸汽遮蔽與鎖定干擾規則未完整')
  'mage_03_ice_bridge' = @('部分實作','直線技能可用；冰橋通行/滑行專屬規則未完整')
  'mage_04_delayed_detonation' = @('部分實作','目前為即時範圍傷害；延時引爆未實作')
  'mage_05_arc_lens' = @('部分實作','直線傷害可用；標記命中增益未實作')
  'mage_06_frost_parallax' = @('部分實作','傷害與擊退可用；冰牆阻擋與寒冷狀態未實作')
  'mage_07_tempest_drop' = @('部分實作','範圍雷傷與感電地表可用；水域收益加成規則未明確')
  'mage_08_cinder_grid' = @('部分實作','範圍火傷與火地表可用；路徑封鎖節奏效果未完整')
  'mage_09_gravity_well' = @('部分實作','範圍傷害與拉1格可用；減速1回合未實作')
  'mage_10_phase_mortar' = @('部分實作','遠距範圍傷害可用；破甲1回合未實作')

  'rogue_01_shadow_exchange' = @('部分實作','目前為單體傷害；與目標換位未實作')
  'rogue_02_wire_trip' = @('部分實作','傷害與拉1格可用；陷阱觸發機制未實作')
  'rogue_03_oil_skate' = @('部分實作','自身技能可施放；衝刺3格與閃避提升未實作')
  'rogue_04_vapor_cut' = @('部分實作','單體傷害可用；蒸汽/草叢條件與沉默未實作')
  'rogue_05_chain_drag' = @('部分實作','直線傷害與拉2格可用；失衡1回合未實作')
  'rogue_06_backline_tax' = @('部分實作','單體傷害可用；偷AP1點未實作')
  'rogue_07_glass_step' = @('部分實作','目前為單體治療；與友換位與偽裝未實作')
  'rogue_08_predator_arc' = @('部分實作','弧形傷害可用；低血門檻、追擊位移與流血未完整')
  'rogue_09_static_thread' = @('部分實作','直線雷傷、拉1格與感電地表可用；陷阱鏈未實作')
  'rogue_10_night_harvest' = @('部分實作','單體高傷可用；持續傷害條件與擊殺回AP未實作')

  'cleric_01_purifying_spring' = @('部分實作','範圍治療與水地表可用；淨化層數未實作')
  'cleric_02_ap_tithe' = @('未實作','目前為0數值技能；AP轉移機制未實作')
  'cleric_03_guiding_lift' = @('部分實作','單體治療與拉2格可用；免疫定身未實作')
  'cleric_04_consecrated_lane' = @('部分實作','直線治療與鋪地表可用；聖域規則未實作')
  'cleric_05_burden_transfer' = @('部分實作','單體治療可用；負面狀態轉移未實作')
  'cleric_06_vow_of_intercept' = @('未實作','目前為0數值技能；攔截一次攻擊未實作')
  'cleric_07_shaded_communion' = @('部分實作','範圍治療可用；吸取轉化與虛弱未實作')
  'cleric_08_clockwork_benediction' = @('部分實作','範圍治療可用；連鎖兩名與冷卻縮減未實作')
  'cleric_09_last_light' = @('部分實作','單體高治療可用；免死1回合未實作')
  'cleric_10_judgment_exchange' = @('部分實作','目前為單體治療型數值與地表轉換；生命交換與換位未實作')
}

$out = foreach ($row in $rows) {
  $id = $row.skill_id
  if ($map.ContainsKey($id)) {
    $row | Add-Member -NotePropertyName '實作狀態' -NotePropertyValue $map[$id][0] -Force
    $row | Add-Member -NotePropertyName '實作差異' -NotePropertyValue $map[$id][1] -Force
  } else {
    $row | Add-Member -NotePropertyName '實作狀態' -NotePropertyValue '待確認' -Force
    $row | Add-Member -NotePropertyName '實作差異' -NotePropertyValue '' -Force
  }
  $row
}

$out | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8
