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

    $sid = [string]$o['skill_id']
    $branch = ''
    $order = ''
    if($sid -match '_lv3_([abc])$'){
      $branch = $Matches[1].ToUpper()
      $order = 'lv3'
    } elseif($sid -match '_lv2$'){
      $order = 'lv2'
    } elseif(-not [string]::IsNullOrWhiteSpace($sid)){
      $order = 'base'
    }

    $o['__branch'] = $branch
    $o['__order'] = $order
    $rows.Add([pscustomobject]$o)
  } catch [Microsoft.VisualBasic.FileIO.MalformedLineException] {}
}
$parser.Close()

$class='職業'; $elem='元素標籤'; $sid='skill_id'; $sname='技能名稱'; $dtype='傷害類型'; $debuff='Debuff類型'; $branch='__branch'

"===1) MATRIX 職業+branch+元素標籤==="
$matrix = $rows |
  Group-Object -Property $class,$branch,$elem |
  Sort-Object -Property @{Expression='Count';Descending=$true}, @{Expression='Name';Descending=$false}
$matrix | ForEach-Object {
  $g = $_.Group[0]
  '{0}|{1}|{2} => {3}' -f $g.$class,($(if([string]::IsNullOrWhiteSpace($g.$branch)){'<empty>'}else{$g.$branch})),$g.$elem,$_.Count
}

"`n===2) 元素標籤='dual' ROWS==="
$dual = $rows | Where-Object { ([string]($_.$elem)).Trim().ToLower() -eq 'dual' }
"rows=$($dual.Count)"
$dual |
  Sort-Object -Property $class,$branch,$sid |
  ForEach-Object {
    '{0} | {1} | {2} | {3} | {4} | {5} | {6}' -f $_.$sid,$_.$class,($(if([string]::IsNullOrWhiteSpace($_.$branch)){'<empty>'}else{$_.$branch})),$_.$sname,$_.$elem,$_.$dtype,$_.$debuff
  }

"`n===3) BRANCH C and NOT ICE ROWS==="
$cNonIce = $rows | Where-Object {
  ([string]($_.$branch)).Trim().ToUpper() -eq 'C' -and
  -not (([string]($_.$elem)) -match '冰|ice')
}
"rows=$($cNonIce.Count)"
$cNonIce |
  Sort-Object -Property $class,$sid |
  ForEach-Object {
    '{0} | {1} | {2} | {3} | {4} | {5} | {6}' -f $_.$sid,$_.$class,($(if([string]::IsNullOrWhiteSpace($_.$branch)){'<empty>'}else{$_.$branch})),$_.$sname,$_.$elem,$_.$dtype,$_.$debuff
  }
