$ErrorActionPreference = 'Stop'
$path = 'docs/gdd/14-skill-pool-concrete-design.csv'
Add-Type -AssemblyName Microsoft.VisualBasic
$parser = New-Object Microsoft.VisualBasic.FileIO.TextFieldParser($path)
$parser.TextFieldType = [Microsoft.VisualBasic.FileIO.FieldType]::Delimited
$parser.SetDelimiters(',')
$parser.HasFieldsEnclosedInQuotes = $true
$headers = $parser.ReadFields()
$rows = New-Object System.Collections.Generic.List[object]
while(-not $parser.EndOfData){
  try {
    $f = $parser.ReadFields()
    if($null -eq $f){ continue }
    $o = [ordered]@{}
    for($i=0; $i -lt $headers.Count; $i++){
      $o[$headers[$i]] = if($i -lt $f.Count){ $f[$i] } else { '' }
    }
    if($o.Contains('skill_id')){
      $sid = [string]$o['skill_id']
      $branch = ''
      if($sid -match '_lv3_([abc])$'){ $branch = $Matches[1].ToUpper() }
      $order = ''
      if($sid -match '_lv3_[abc]$'){ $order = 'lv3' }
      elseif($sid -match '_lv2$'){ $order = 'lv2' }
      elseif($sid -ne ''){ $order = 'base' }
      $o['__branch'] = $branch
      $o['__order'] = $order
    } else {
      $o['__branch'] = ''
      $o['__order'] = ''
    }
    $rows.Add([pscustomobject]$o)
  } catch [Microsoft.VisualBasic.FileIO.MalformedLineException] {}
}
$parser.Close()

$class='職業'; $elem='元素標籤'; $sid='skill_id'; $ord='__order'; $branch='__branch'; $sname='技能名稱'

'===HEADER==='
for($i=0;$i -lt $headers.Count;$i++){ '{0}:{1}' -f $i,$headers[$i] }
'===MAP==='
"class=$class"
"branch=$branch (derived from skill_id *_lv3_a/b/c)"
"elem=$elem"
"skillId=$sid"
"order=$ord (derived: base/lv2/lv3)"
"skillName=$sname"

function Dist($col,$name,$top=20){
  "===DIST:$name==="
  $rows |
    Group-Object -Property $col |
    Sort-Object -Property Count,Name -Descending |
    Select-Object -First $top |
    ForEach-Object { '{0} => {1}' -f (($_.Name -replace '^$','<empty>')),$_.Count }
}

Dist $class 'class' 20
Dist $branch 'branch' 10
Dist $elem 'element' 20
Dist $sid 'skillid' 20
Dist $ord 'order' 10

$dual = $rows | Where-Object {
  $t = [string]($_.$elem)
  if([string]::IsNullOrWhiteSpace($t)){ $false }
  elseif($t -match '[+/]|雙'){ $true }
  else { (($t -split '[\s,，、|;；]+') | Where-Object { $_ }).Count -ge 2 }
}

'===DUAL_BY_CLASS_BRANCH==='
"total=$($dual.Count)"
$dual |
  Group-Object -Property $class,$branch |
  Sort-Object -Property Count -Descending |
  ForEach-Object {
    $g = $_.Group[0]
    '{0}|{1} => {2}' -f $g.$class,($(if([string]::IsNullOrWhiteSpace($g.$branch)){'<empty>'}else{$g.$branch})),$_.Count
  }

$crows = $rows | Where-Object { [string]($_.$branch).Trim() -eq 'C' }
'===BRANCH_C==='
"rows=$($crows.Count)"

'ByElement'
$crows |
  Group-Object -Property $elem |
  Sort-Object -Property Count,Name -Descending |
  ForEach-Object { '{0} => {1}' -f (($_.Name -replace '^$','<empty>')),$_.Count }

'ByClass'
$crows |
  Group-Object -Property $class |
  Sort-Object -Property Count,Name -Descending |
  ForEach-Object { '{0} => {1}' -f (($_.Name -replace '^$','<empty>')),$_.Count }

$ice = $crows | Where-Object { [string]($_.$elem) -match '冰|ice' }
'===BRANCH_C_ICE_ROWS==='
"rows=$($ice.Count)"
$ice | ForEach-Object {
  'SkillID={0} | Order={1} | Class={2} | Branch={3} | Skill={4} | Elem={5}' -f $_.$sid,$_.$ord,$_.$class,$_.$branch,$_.$sname,$_.$elem
}
