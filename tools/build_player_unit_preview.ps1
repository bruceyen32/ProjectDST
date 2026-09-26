param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

Add-Type -AssemblyName System.Drawing

$backgroundPath = Join-Path $ProjectRoot 'docs\design\forest_boundary_runtime_preview.png'
$outputPath = Join-Path $ProjectRoot 'docs\design\player_unit_visuals_v1_preview.png'
$background = [System.Drawing.Bitmap]::new($backgroundPath)
$canvas = [System.Drawing.Bitmap]::new($background.Width, $background.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$graphics = [System.Drawing.Graphics]::FromImage($canvas)

try {
    $graphics.DrawImage($background, 0, 0, $background.Width, $background.Height)
    $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality

    # These dimensions match the 64 px chibi frames at sprite_scale 0.75
    # and the initial camera zoom.
    $drawSize = 112
    $placements = @(
        @{ Id = 'player_warrior'; File = 'player_warrior_idle_6dir_chibi_v1.png'; FrameSize = 64; Row = 0; CenterX = 650; FootY = 565; AnchorOffset = @(0, 2) },
        @{ Id = 'player_mage'; File = 'player_mage_idle_6dir_chibi_v1.png'; FrameSize = 64; Row = 2; CenterX = 750; FootY = 615; AnchorOffset = @(4, 2) },
        @{ Id = 'player_rogue'; File = 'player_rogue_idle_6dir_chibi_v1.png'; FrameSize = 64; Row = 5; CenterX = 850; FootY = 565; AnchorOffset = @(3, 1) },
        @{ Id = 'player_cleric'; File = 'player_cleric_idle_6dir_chibi_v1.png'; FrameSize = 64; Row = 4; CenterX = 950; FootY = 615; AnchorOffset = @(-3, 0) }
    )

    foreach ($placement in $placements) {
        $sheetPath = Join-Path $ProjectRoot "assets\units\$($placement.Id)\battle\$($placement.File)"
        $sheet = [System.Drawing.Bitmap]::new($sheetPath)
        try {
            $graphics.InterpolationMode = if ($placement.FrameSize -eq 64) {
                [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
            } else {
                [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            }
            $sourceRect = [System.Drawing.Rectangle]::new(0, $placement.Row * $placement.FrameSize, $placement.FrameSize, $placement.FrameSize)
            # Match the per-direction runtime foot-anchor correction at the
            # preview grid's 2.35x scale.
            $anchorX = [int][Math]::Round($placement.AnchorOffset[0] * 2.35)
            $anchorY = [int][Math]::Round($placement.AnchorOffset[1] * 2.35)
            $destinationRect = [System.Drawing.Rectangle]::new(
                [int]($placement.CenterX - $drawSize / 2 + $anchorX),
                [int]($placement.FootY - $drawSize + $anchorY),
                $drawSize,
                $drawSize
            )
            $graphics.DrawImage($sheet, $destinationRect, $sourceRect, [System.Drawing.GraphicsUnit]::Pixel)
        }
        finally {
            $sheet.Dispose()
        }
    }
    $canvas.Save($outputPath, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Output $outputPath
}
finally {
    $graphics.Dispose()
    $canvas.Dispose()
    $background.Dispose()
}
