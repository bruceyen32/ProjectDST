param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

Add-Type -AssemblyName System.Drawing

$generatedRoot = 'C:\Users\a4412\.codex\generated_images\01a09f9e-fb76-7010-bf7e-514ccc19229f'
$units = @(
    @{ Id = 'player_mage'; Main = 'exec-0be706a3-0c98-408a-a5ca-5c9873de7346.png'; Left = 'exec-10ed5461-0fa3-4564-9b3c-4a2752d2059e.png'; Offsets = @(-2, 0, -2, -2, -2, 0) },
    @{ Id = 'player_rogue'; Main = 'exec-eae9b5da-f083-4b48-af92-521ebf5e09dc.png'; Left = 'exec-a1334956-2183-44eb-bcfb-1a891af5d0de.png'; Offsets = @(0, 0, 0, -1, -1, -1) },
    @{ Id = 'player_cleric'; Main = 'exec-cfadd1bc-d87c-40c6-a7c6-aac70e3ba618.png'; Left = 'exec-6cf4f084-18f5-4770-8382-f8e2c3e256db.png'; Offsets = @(1, 0, 0, 2, 0, -1) }
)

$frameSize = 64
$contentWidth = 60
$contentHeight = 58
$footY = 64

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
    if ($maxX -lt $minX -or $maxY -lt $minY) { throw "No visible pixels in panel $left-$right" }
    [System.Drawing.Rectangle]::FromLTRB($minX, $minY, $maxX + 1, $maxY + 1)
}

function Draw-View(
    [System.Drawing.Graphics]$graphics,
    [System.Drawing.Bitmap]$source,
    [System.Drawing.Rectangle]$bounds,
    [int]$row,
    [int]$xAdjust
) {
    $scale = [Math]::Min($contentWidth / [double]$bounds.Width, $contentHeight / [double]$bounds.Height)
    $width = [int][Math]::Round($bounds.Width * $scale)
    $height = [int][Math]::Round($bounds.Height * $scale)
    $x = [int][Math]::Round(($frameSize - $width) / 2.0) + $xAdjust
    $y = $row * $frameSize + $footY - $height
    $dest = [System.Drawing.Rectangle]::new($x, $y, $width, $height)
    $graphics.DrawImage($source, $dest, $bounds, [System.Drawing.GraphicsUnit]::Pixel)
}

foreach ($unit in $units) {
    $mainPath = Join-Path $generatedRoot $unit.Main
    $leftPath = Join-Path $generatedRoot $unit.Left
    $battleDir = Join-Path $ProjectRoot "assets\units\$($unit.Id)\battle"
    $sourceDir = Join-Path $battleDir 'source'
    New-Item -ItemType Directory -Force -Path $sourceDir | Out-Null
    Copy-Item -LiteralPath $mainPath -Destination (Join-Path $sourceDir "$($unit.Id)_chibi_pixel_four_directions_v1.png") -Force
    Copy-Item -LiteralPath $leftPath -Destination (Join-Path $sourceDir "$($unit.Id)_chibi_pixel_left_directions_v1.png") -Force

    $main = [System.Drawing.Bitmap]::new($mainPath)
    $left = [System.Drawing.Bitmap]::new($leftPath)
    try {
        $mainBounds = @()
        $mainPanelWidth = $main.Width / 4.0
        for ($panel = 0; $panel -lt 4; $panel++) {
            $panelLeft = [int][Math]::Floor($panel * $mainPanelWidth)
            $panelRight = if ($panel -eq 3) { $main.Width } else { [int][Math]::Floor(($panel + 1) * $mainPanelWidth) }
            $mainBounds += Find-AlphaBounds $main $panelLeft $panelRight
        }
        $leftBounds = @()
        $leftPanelWidth = $left.Width / 2.0
        for ($panel = 0; $panel -lt 2; $panel++) {
            $panelLeft = [int][Math]::Floor($panel * $leftPanelWidth)
            $panelRight = if ($panel -eq 1) { $left.Width } else { [int][Math]::Floor(($panel + 1) * $leftPanelWidth) }
            $leftBounds += Find-AlphaBounds $left $panelLeft $panelRight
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

                # Flat-top direction rows: SE, S, SW, NW, N, NE.
                # Keep the midpoint between the boots on frame x=32. Equipment
                # extending to either side does not participate in root alignment.
                Draw-View $graphics $main $mainBounds[0] 0 $unit.Offsets[0]
                Draw-View $graphics $main $mainBounds[1] 1 $unit.Offsets[1]
                Draw-View $graphics $left $leftBounds[0] 2 $unit.Offsets[2]
                # NW must use the corrected rear-left drawing, never a mirrored NE.
                $nwPath = Join-Path $sourceDir "$($unit.Id)_chibi_pixel_nw_corrected.png"
                if (Test-Path -LiteralPath $nwPath) {
                    $nw = [System.Drawing.Bitmap]::new($nwPath)
                    try {
                        $nwBounds = Find-AlphaBounds $nw 0 $nw.Width
                        Draw-View $graphics $nw $nwBounds 3 0
                    }
                    finally { $nw.Dispose() }
                } else {
                    Draw-View $graphics $left $leftBounds[1] 3 $unit.Offsets[3]
                }
                Draw-View $graphics $main $mainBounds[2] 4 $unit.Offsets[4]
                Draw-View $graphics $main $mainBounds[3] 5 $unit.Offsets[5]
            }
            finally { $graphics.Dispose() }
            $outputPath = Join-Path $battleDir "$($unit.Id)_idle_6dir_chibi_v1.png"
            $sheet.Save($outputPath, [System.Drawing.Imaging.ImageFormat]::Png)
            Write-Output $outputPath
        }
        finally { $sheet.Dispose() }
    }
    finally {
        $main.Dispose()
        $left.Dispose()
    }
}
