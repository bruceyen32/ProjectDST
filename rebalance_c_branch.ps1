$csv = 'E:\Bruce\ProjectDST\docs\gdd\14-skill-pool-concrete-design.csv'

# Update map: skill_id -> [col27_damage, col28_element, col29_debuff, col30_dur, col31_stacks, col32_resist]
$updates = @{
  # warrior_00_slash_c: ice desc -> fire slash (matches warrior fire theme)
  'warrior_00_slash_lv3_c'                  = @('physical','fire','burning','1','1','target.fire_resistance -10%')
  # mage_00_teleport_c: fix to ice (相位冰躍 description mentions ice)
  'mage_00_teleport_lv3_c'                  = @('none','ice','chill','1','1','target.ice_resistance -10%')
  # mage_07_tempest_drop_c: fix lightning->ice (暴雪墜擊 description is ice)
  'mage_07_tempest_drop_lv3_c'              = @('ice','ice','chill','2','1','target.ice_resistance -10%')
  # cleric_08_clockwork_benediction_c: lightning->holy
  'cleric_08_clockwork_benediction_lv3_c'   = @('none','holy','control_resist_up','1','1','none')
  # cleric_09_last_light_c: none->holy (凝時微光)
  'cleric_09_last_light_lv3_c'              = @('none','holy','frozen','1','1','none')
  # druid_00_wildshape_pounce_c: none->nature (寒牙 -> 野形撲擊 stays nature)
  'druid_00_wildshape_pounce_lv3_c'         = @('physical','nature','root','1','1','none')
  # ranger_00_piercing_shot_c: add physical element tag (霜貫箭 -> physical bleed)
  'ranger_00_piercing_shot_lv3_c'           = @('physical','physical','bleed','1','1','none')
  # ranger_03_trapline_c: add physical element tag
  'ranger_03_trapline_lv3_c'               = @('physical','physical','root','1','1','none')
  # monk_00_step_kick_c: none->physical (too many ice in monk, simplify)
  'monk_00_step_kick_lv3_c'                 = @('physical','none','off_balance','1','1','none')
  # monk_06_counter_stance_c: none->physical
  'monk_06_counter_stance_lv3_c'            = @('physical','none','off_balance','1','1','none')
  # monk_10_asura_flurry_c: none->ice (寒修羅, finale skill, most impactful)
  'monk_10_asura_flurry_lv3_c'              = @('ice','ice','combo_consume+chill','1','1','target.ice_resistance -10%')
  # berserker_00_blood_cleave_c: fix element to physical (霜血裂 -> berserker stays physical)
  'berserker_00_blood_cleave_lv3_c'         = @('physical','physical','self_bleed','1','1','self.physical_resistance -10%')
  # berserker_03_war_howl_c: element physical
  'berserker_03_war_howl_lv3_c'             = @('physical','physical','attack_down','1','1','none')
  # berserker_06_butchers_pursuit_c: element physical
  'berserker_06_butchers_pursuit_lv3_c'     = @('physical','physical','none','0','0','none')
}

Add-Type -AssemblyName Microsoft.VisualBasic
$parser = New-Object Microsoft.VisualBasic.FileIO.TextFieldParser($csv, [System.Text.Encoding]::UTF8)
$parser.TextFieldType = 'Delimited'
$parser.SetDelimiters(',')
$parser.HasFieldsEnclosedInQuotes = $true

$rows = @()
$header = $parser.ReadFields()
while (-not $parser.EndOfData) {
    $rows += ,($parser.ReadFields())
}
$parser.Close()

$updated = 0
foreach ($row in $rows) {
    $id = $row[0]
    if ($updates.ContainsKey($id)) {
        $u = $updates[$id]
        $row[27] = $u[0]; $row[28] = $u[1]; $row[29] = $u[2]
        $row[30] = $u[3]; $row[31] = $u[4]; $row[32] = $u[5]
        $updated++
    }
}

# Write back
$sb = [System.Text.StringBuilder]::new()
$null = $sb.AppendLine(($header | ForEach-Object { if ($_ -match ',') { "`"$_`"" } else { $_ } }) -join ',')
foreach ($row in $rows) {
    $null = $sb.AppendLine(($row | ForEach-Object { if ($_ -match ',') { "`"$_`"" } else { $_ } }) -join ',')
}
[System.IO.File]::WriteAllText($csv, $sb.ToString(), [System.Text.Encoding]::UTF8)
Write-Output "Updated: $updated rows"
