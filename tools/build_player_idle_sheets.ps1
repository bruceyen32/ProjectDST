param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

Add-Type -AssemblyName System.Drawing

$frameSize = 96
$contentWidth = 88
$contentHeight = 86
$footY = 92

$units = @(
    @{ Id = 'player_warrior'; Source = 'exec-84914085-7b93-49c3-a789-d1c0142f67c9.png'; NorthSouth = 'exec-825cf6e6-b558-460c-94b1-1bfe2195e017.png' },
    @{ Id = 'player_mage'; Source = 'exec-d8d34226-0a00-4c19-9cbe-bd2123577bdd.png'; NorthSouth = 'exec-46007ee9-c8f5-4c7e-8b2b-228840172339.png' },
    @{ Id = 'player_rogue'; Source = 'exec-77063698-8cfe-4ba1-a7cf-a4ab9db23f04.png'; NorthSouth = 'exec-7dbaf0a8-f875-4a23-9ee5-c4ace922ec5b.png' },
    @{ Id = 'player_cleric'; Source = 'exec-b9570800-0485-48d6-b24b-abda1551c9aa.png'; NorthSouth = 'exec-13b84cc3-7474-459a-bbdd-88719105fc6e.png' }
)

$generatedRoot = 'C:\Users\a4412\.codex\generated_images\01a09f9e-fb76-7010-bf7e-514ccc19229f'

function Find-AlphaBounds([System.Drawing.Bitmap]$bitmap, [int]$left, [int]$right) {
    $minX = $right
    $minY = $bitmap.Height
    $maxX = $left - 1
    $maxY = -1
    for ($y = 0; $y -lt $bitmap.Height; $y++) {
        for ($x = $left; $x -lt $right; $x++) {
            if ($bitmap.GetPixel($x, $y).A -gt 12) {
                if ($x -lt $minX) { $minX = $x }
                if ($x -gt $maxX) { $maxX = $x }
                if ($y -lt $minY) { $minY = $y }
                if ($y -gt $maxY) { $maxY = $y }
            }
        }
    }
    if ($maxX -lt $minX -or $maxY -lt $minY) {
        throw "No visible pixels found in panel $left-$right"
    }
    return [System.Drawing.Rectangle]::FromLTRB($minX, $minY, $maxX + 1, $maxY + 1)
}

function Draw-View(
    [System.Drawing.Graphics]$graphics,
    [System.Drawing.Bitmap]$source,
    [System.Drawing.Rectangle]$bounds,
    [int]$row,
    [bool]$flip
) {
    $scale = [Math]::Min($contentWidth / [double]$bounds.Width, $contentHeight / [double]$bounds.Height)
    $width = [int][Math]::Round($bounds.Width * $scale)
    $height = [int][Math]::Round($bounds.Height * $scale)
    $x = [int][Math]::Round(($frameSize - $width) / 2.0)
    $y = $row * $frameSize + $footY - $height
    $dest = [System.Drawing.Rectangle]::new($x, $y, $width, $height)

    if (-not $flip) {
        $graphics.DrawImage($source, $dest, $bounds, [System.Drawing.GraphicsUnit]::Pixel)
        return
    }
    $crop = $source.Clone($bounds, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $crop.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX)
        $graphics.DrawImage($crop, $dest)
    }
    finally {
        $crop.Dispose()
    }
}

foreach ($unit in $units) {
    $sourcePath = Join-Path $generatedRoot $unit.Source
    $northSouthPath = Join-Path $generatedRoot $unit.NorthSouth
    $battleDir = Join-Path $ProjectRoot "assets\units\$($unit.Id)\battle"
    $sourceDir = Join-Path $battleDir 'source'
    New-Item -ItemType Directory -Force -Path $sourceDir | Out-Null
    Copy-Item -LiteralPath $sourcePath -Destination (Join-Path $sourceDir "$($unit.Id)_turnaround_source.png") -Force
    Copy-Item -LiteralPath $northSouthPath -Destination (Join-Path $sourceDir "$($unit.Id)_north_south_source.png") -Force

    $source = [System.Drawing.Bitmap]::new($sourcePath)
    $northSouth = [System.Drawing.Bitmap]::new($northSouthPath)
    try {
        $panelWidth = $source.Width / 3.0
        $bounds = @()
        for ($panel = 0; $panel -lt 3; $panel++) {
            $left = [int][Math]::Floor($panel * $panelWidth)
            $right = if ($panel -eq 2) { $source.Width } else { [int][Math]::Floor(($panel + 1) * $panelWidth) }
            $bounds += Find-AlphaBounds $source $left $right
        }
        $northSouthBounds = @()
        $northSouthPanelWidth = $northSouth.Width / 2.0
        for ($panel = 0; $panel -lt 2; $panel++) {
            $left = [int][Math]::Floor($panel * $northSouthPanelWidth)
            $right = if ($panel -eq 1) { $northSouth.Width } else { [int][Math]::Floor(($panel + 1) * $northSouthPanelWidth) }
            $northSouthBounds += Find-AlphaBounds $northSouth $left $right
        }

        $sheet = [System.Drawing.Bitmap]::new($frameSize, $frameSize * 6, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $graphics = [System.Drawing.Graphics]::FromImage($sheet)
            try {
                $graphics.Clear([System.Drawing.Color]::Transparent)
                $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver
                $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality

                # Flat-top HexGrid.DIRS projected on screen: SE, S, SW, NW, N, NE.
                Draw-View $graphics $source $bounds[1] 0 $false
                Draw-View $graphics $northSouth $northSouthBounds[0] 1 $false
                Draw-View $graphics $source $bounds[1] 2 $true
                Draw-View $graphics $source $bounds[2] 3 $true
                Draw-View $graphics $northSouth $northSouthBounds[1] 4 $false
                Draw-View $graphics $source $bounds[2] 5 $false
            }
            finally {
                $graphics.Dispose()
            }
            $outputPath = Join-Path $battleDir "$($unit.Id)_idle_6dir.png"
            $sheet.Save($outputPath, [System.Drawing.Imaging.ImageFormat]::Png)
            Write-Output "$($unit.Id): $outputPath"
        }
        finally {
            $sheet.Dispose()
        }
    }
    finally {
        $source.Dispose()
        $northSouth.Dispose()
    }
}
