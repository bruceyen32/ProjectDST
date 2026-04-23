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
    $rows.Add([pscustomobject]$o)
  } catch [Microsoft.VisualBasic.FileIO.MalformedLineException] {}
}
$parser.Close()

function Pick($arr){
  foreach($p in $arr){
    $m = $headers | Where-Object { $_ -match $p } | Select-Object -First 1
    if($m){ return $m }
  }
  return $null
}

$class = Pick @('職業','職階','Class','class','profession')
$branch = Pick @('分支','Branch','branch','路線')
$elem = Pick @('元素','屬性','Element','element','tag','標籤')
$sid = Pick @('技能ID','skill.?id','SkillID','編號')
$ord = Pick @('排序','order','Order','順序')
$sname = Pick @('技能名稱','skill.?name','名稱','name')

'===HEADER==='
for($i=0;$i -lt $headers.Count;$i++){ '{0}:{1}' -f $i,$headers[$i] }
'===MAP==='
"class=$class"
"branch=$branch"
"elem=$elem"
"skillId=$sid"
"order=$ord"
"skillName=$sname"

function Dist($col,$name){
  if(-not $col){ "[skip]$name"; return }
  "===DIST:$name==="
  $rows |
    Group-Object -Property $col |
    Sort-Object -Property Count,Name -Descending |
    ForEach-Object { '{0} => {1}' -f (($_.Name -replace '^$','<empty>')),$_.Count }
}

Dist $class 'class'
Dist $branch 'branch'
Dist $elem 'element'
if($sid){ Dist $sid 'skillid' }
if($ord){ Dist $ord 'order' }

if($class -and $branch -and $elem){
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
      '{0}|{1} => {2}' -f $g.$class,$g.$branch,$_.Count
    }

  $crows = $rows | Where-Object { [string]($_.$branch).Trim() -eq 'C' }
  '===BRANCH_C==='
  "rows=$($crows.Count)"

  if($elem){
    'ByElement'
    $crows |
      Group-Object -Property $elem |
      Sort-Object -Property Count,Name -Descending |
      ForEach-Object { '{0} => {1}' -f (($_.Name -replace '^$','<empty>')),$_.Count }
  }

  if($class){
    'ByClass'
    $crows |
      Group-Object -Property $class |
      Sort-Object -Property Count,Name -Descending |
      ForEach-Object { '{0} => {1}' -f (($_.Name -replace '^$','<empty>')),$_.Count }
  }

  if($elem){
    $ice = $crows | Where-Object { [string]($_.$elem) -match '冰|ice' }
    '===BRANCH_C_ICE_ROWS==='
    "rows=$($ice.Count)"
    $ice | ForEach-Object {
      $a = if($sid){ $_.$sid } else { '' }
      $b = if($ord){ $_.$ord } else { '' }
      $c = if($class){ $_.$class } else { '' }
      $d = $_.$branch
      $e = if($sname){ $_.$sname } else { '' }
      $f = $_.$elem
      'SkillID={0} | Order={1} | Class={2} | Branch={3} | Skill={4} | Elem={5}' -f $a,$b,$c,$d,$e,$f
    }
  }
}
