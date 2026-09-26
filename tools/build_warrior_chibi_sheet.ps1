param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

Add-Type -AssemblyName System.Drawing

$generatedPath = 'C:\Users\a4412\.codex\generated_images\01a09f9e-fb76-7010-bf7e-514ccc19229f\exec-a1e5b81d-fce9-47f3-8760-7686c3d2b939.png'
$leftGeneratedPath = 'C:\Users\a4412\.codex\generated_images\01a09f9e-fb76-7010-bf7e-514ccc19229f\exec-82ee69ec-641f-416c-a65f-16336f5f06db.png'
$battleDir = Join-Path $ProjectRoot 'assets\units\player_warrior\battle'
$nwGeneratedPath = 'C:\Users\a4412\.codex\generated_images\01a09f9e-fb76-7010-bf7e-514ccc19229f\exec-d3869c1d-f63b-4455-8b19-b68488400a62.png'
$sourceDir = Join-Path $battleDir 'source'
$sourceCopy = Join-Path $sourceDir 'player_warrior_chibi_pixel_four_directions_v2.png'
$leftSourceCopy = Join-Path $sourceDir 'player_warrior_chibi_pixel_left_source.png'
$outputPath = Join-Path $battleDir 'player_warrior_idle_6dir_chibi_v1.png'
$frameSize = 64
$contentWidth = 60
$contentHeight = 58
$footY = 64

New-Item -ItemType Directory -Force -Path $sourceDir | Out-Null
Copy-Item -LiteralPath $generatedPath -Destination $sourceCopy -Force
Copy-Item -LiteralPath $leftGeneratedPath -Destination $leftSourceCopy -Force
Copy-Item -LiteralPath $nwGeneratedPath -Destination (Join-Path $sourceDir 'player_warrior_chibi_pixel_nw_corrected.png') -Force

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
    if ($maxX -lt $minX -or $maxY -lt $minY) { throw "No sprite pixels found in panel $left-$right" }
    [System.Drawing.Rectangle]::FromLTRB($minX, $minY, $maxX + 1, $maxY + 1)
}

function Draw-PixelView(
    [System.Drawing.Graphics]$graphics,
    [System.Drawing.Bitmap]$source,
    [System.Drawing.Rectangle]$bounds,
    [int]$row,
    [bool]$flip,
    [int]$xAdjust = 0
) {
    $scale = [Math]::Min($contentWidth / [double]$bounds.Width, $contentHeight / [double]$bounds.Height)
    $width = [int][Math]::Round($bounds.Width * $scale)
    $height = [int][Math]::Round($bounds.Height * $scale)
    $x = [int][Math]::Round(($frameSize - $width) / 2.0) + $xAdjust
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

$source = [System.Drawing.Bitmap]::new($generatedPath)
$leftSource = [System.Drawing.Bitmap]::new($leftGeneratedPath)
$nwSource = [System.Drawing.Bitmap]::new($nwGeneratedPath)
try {
    $panelWidth = $source.Width / 4.0
    $bounds = @()
    for ($panel = 0; $panel -lt 4; $panel++) {
        $left = [int][Math]::Floor($panel * $panelWidth)
        $right = if ($panel -eq 3) { $source.Width } else { [int][Math]::Floor(($panel + 1) * $panelWidth) }
        $bounds += Find-AlphaBounds $source $left $right
    }
    $leftBounds = @()
    # The corrected source has its transparent gutter at x=810 of 1536.
    # Split in that gutter so the SW cape is not cropped into the NW frame.
    $leftSplit = [int][Math]::Round($leftSource.Width * 810.0 / 1536.0)
    for ($panel = 0; $panel -lt 2; $panel++) {
        $left = if ($panel -eq 0) { 0 } else { $leftSplit }
        $right = if ($panel -eq 1) { $leftSource.Width } else { $leftSplit }
        $leftBounds += Find-AlphaBounds $leftSource $left $right
    }

    $sheet = [System.Drawing.Bitmap]::new($frameSize, $frameSize * 6, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $graphics = [System.Drawing.Graphics]::FromImage($sheet)
        try {
            $graphics.Clear([System.Drawing.Color]::Transparent)
            $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver
            $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighSpeed
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
            $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::None

            # All six directions preserve character handedness: sword right, shield left.
            # Per-view horizontal corrections align the midpoint between both
            # boots to frame x=32. Weapons and shields do not affect the root.
            Draw-PixelView $graphics $source $bounds[0] 0 $false 0
            Draw-PixelView $graphics $source $bounds[1] 1 $false 0
            Draw-PixelView $graphics $leftSource $leftBounds[0] 2 $false -2
            $nwBounds = Find-AlphaBounds $nwSource 0 $nwSource.Width
            Draw-PixelView $graphics $nwSource $nwBounds 3 $false 5
            Draw-PixelView $graphics $source $bounds[2] 4 $false 4
            Draw-PixelView $graphics $source $bounds[3] 5 $false 3
        }
        finally {
            $graphics.Dispose()
        }
        $sheet.Save($outputPath, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $sheet.Dispose()
    }
}
finally {
    $source.Dispose()
    $leftSource.Dispose()
    $nwSource.Dispose()
}

Write-Output $outputPath
