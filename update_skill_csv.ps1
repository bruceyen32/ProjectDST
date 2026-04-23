param(
  [string]$Path = "docs/gdd/14-skill-pool-concrete-design.csv"
)

$updateMap = [ordered]@{
  "warrior_00_slash_lv3_c" = @("physical","none","none","0","0","none")
  "warrior_03_iron_pin_lv3_c" = @("physical","none","root","1","1","none")
  "warrior_06_wall_sentence_lv3_c" = @("fire","fire","burning","1","1","target.fire_resistance -10%")
  "warrior_08_seismic_guard_lv3_c" = @("lightning","lightning","shocked","1","1","target.lightning_resistance -10%")
  "warrior_10_ember_ram_lv3_c" = @("fire","fire","burning","1","1","target.fire_resistance -10%")
  "mage_00_teleport_lv3_c" = @("none","none","none","0","0","none")
  "mage_07_tempest_drop_lv3_c" = @("lightning","lightning","shocked","1","1","target.lightning_resistance -10%")
  "mage_10_phase_mortar_lv3_c" = @("physical","none","armor_break","1","1","target.physical_resistance -15%")
  "rogue_00_hook_pull_lv3_c" = @("physical","none","none","0","0","none")
  "rogue_00_shadow_stab_lv3_c" = @("physical","none","bleed","1","1","none")
  "rogue_03_oil_skate_lv3_c" = @("none","none","slip_immunity","1","1","none")
  "rogue_05_chain_drag_lv3_c" = @("physical","none","off_balance","1","1","none")
  "rogue_10_night_harvest_lv3_c" = @("fire","fire","burning","1","1","target.fire_resistance -10%")
  "cleric_00_holy_mend_lv3_c" = @("none","water","damage_reduction","1","1","none")
  "cleric_00_sanctify_rain_lv3_c" = @("none","water","none","0","0","none")
  "cleric_03_guiding_lift_lv3_c" = @("none","water","root_immunity","1","1","none")
  "cleric_08_clockwork_benediction_lv3_c" = @("none","lightning","shocked","1","1","none")
  "cleric_09_last_light_lv3_c" = @("none","none","death_ward","1","1","none")
  "paladin_00_holy_bastion_lv3_c" = @("physical","holy","guard","1","1","none")
  "paladin_03_guardian_vow_lv3_c" = @("holy","holy","guard","1","1","none")
  "paladin_06_sanctified_field_lv3_c" = @("holy","holy","none","0","0","none")
  "paladin_10_martyr_aegis_lv3_c" = @("none","holy","damage_redirect","1","1","none")
  "ranger_00_hunter_mark_lv3_c" = @("physical","none","hunter_mark","2","1","target.physical_resistance -10%")
  "ranger_00_piercing_shot_lv3_c" = @("physical","none","none","0","0","none")
  "ranger_03_trapline_lv3_c" = @("physical","none","root","1","1","none")
  "ranger_06_eagle_reposition_lv3_c" = @("none","none","accuracy_up","1","1","none")
  "ranger_08_barrage_hunt_lv3_c" = @("lightning","lightning","shocked","1","1","target.lightning_resistance -10%")
  "ranger_10_heartseeker_raid_lv3_c" = @("physical","none","armor_break","2","1","none")
  "druid_00_vine_bind_lv3_c" = @("nature","nature","root","1","1","none")
  "druid_00_wildshape_pounce_lv3_c" = @("physical","none","none","0","0","none")
  "druid_03_spore_mist_lv3_c" = @("nature","nature","off_balance","1","1","none")
  "druid_06_tidebloom_rite_lv3_c" = @("none","water","slow","1","1","none")
  "druid_08_stormseed_lv3_c" = @("lightning","lightning","shocked","1","1","target.lightning_resistance -10%")
  "monk_00_step_kick_lv3_c" = @("physical","none","none","0","0","none")
  "monk_03_focus_breath_lv3_c" = @("none","none","control_resist_up","1","1","none")
  "monk_06_counter_stance_lv3_c" = @("physical","none","counter_ready","1","1","none")
  "monk_10_asura_flurry_lv3_c" = @("physical","none","combo_consume","0","0","none")
  "berserker_00_blood_cleave_lv3_c" = @("physical","none","self_bleed","1","1","self.physical_resistance -10%")
  "berserker_03_war_howl_lv3_c" = @("physical","none","attack_down","1","1","none")
  "berserker_06_butchers_pursuit_lv3_c" = @("physical","none","none","0","0","none")
  "berserker_10_skullbreaker_feast_lv3_c" = @("fire","fire","burning","1","1","target.fire_resistance -10%")
}

Add-Type -AssemblyName Microsoft.VisualBasic
$parser = New-Object Microsoft.VisualBasic.FileIO.TextFieldParser($Path, [System.Text.Encoding]::UTF8)
$parser.TextFieldType = [Microsoft.VisualBasic.FileIO.FieldType]::Delimited
$parser.SetDelimiters(',')
$parser.HasFieldsEnclosedInQuotes = $true
$parser.TrimWhiteSpace = $false

$header = $parser.ReadFields()
if (-not $header) { throw "CSV header not found." }

$index = @{}
for ($i = 0; $i -lt $header.Length; $i++) { $index[$header[$i]] = $i }

$requiredCols = @('skill_id','傷害類型','元素標籤','Debuff類型','Debuff持續','Debuff層數','抗性互動')
$missingCols = $requiredCols | Where-Object { -not $index.ContainsKey($_) }
if ($missingCols.Count -gt 0) { throw "Missing required columns: $($missingCols -join ', ')" }

$rows = New-Object 'System.Collections.Generic.List[object]'
$updatedRows = 0
$found = New-Object 'System.Collections.Generic.HashSet[string]'

while (-not $parser.EndOfData) {
  $fields = $parser.ReadFields()
  if ($null -eq $fields) { continue }
  if ($fields.Length -lt $header.Length) {
    $fields = $fields + @('') * ($header.Length - $fields.Length)
  } elseif ($fields.Length -gt $header.Length) {
    $fields = $fields[0..($header.Length - 1)]
  }

  $skillId = $fields[$index['skill_id']]
  if ($updateMap.Contains($skillId)) {
    $vals = $updateMap[$skillId]
    $fields[$index['傷害類型']] = $vals[0]
    $fields[$index['元素標籤']] = $vals[1]
    $fields[$index['Debuff類型']] = $vals[2]
    $fields[$index['Debuff持續']] = $vals[3]
    $fields[$index['Debuff層數']] = $vals[4]
    $fields[$index['抗性互動']] = $vals[5]
    $updatedRows++
    [void]$found.Add($skillId)
  }

  [void]$rows.Add($fields)
}
$parser.Close()

function Escape-CsvField([string]$value) {
  if ($null -eq $value) { $value = '' }
  $needsQuote = $value.Contains(',') -or $value.Contains('"') -or $value.Contains("`r") -or $value.Contains("`n")
  $escaped = $value.Replace('"','""')
  if ($needsQuote) { '"' + $escaped + '"' } else { $escaped }
}

$lines = New-Object 'System.Collections.Generic.List[string]'
[void]$lines.Add(($header | ForEach-Object { Escape-CsvField $_ }) -join ',')
foreach ($r in $rows) {
  [void]$lines.Add(($r | ForEach-Object { Escape-CsvField $_ }) -join ',')
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllLines($Path, $lines, $utf8)

$missingSkillIds = @($updateMap.Keys | Where-Object { -not $found.Contains($_) })
Write-Output ("UpdatedRows: {0}" -f $updatedRows)
Write-Output ("MissingSkillIds: {0}" -f ($(if ($missingSkillIds.Count -gt 0) { $missingSkillIds -join ', ' } else { '(none)' })))
