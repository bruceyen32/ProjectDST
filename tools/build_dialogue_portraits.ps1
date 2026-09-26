param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$entries = @(
    @{ Id = "player_warrior"; Source = "player_warrior_neutral_source_v1.png"; Output = "player_warrior_neutral_v1.png" },
    @{ Id = "player_warrior"; Source = "player_warrior_neutral_face_left_source_v1.png"; Output = "player_warrior_neutral_face_left_v1.png" },
    @{ Id = "player_mage"; Source = "player_mage_neutral_source_v1.png"; Output = "player_mage_neutral_v1.png" },
    @{ Id = "player_mage"; Source = "player_mage_neutral_face_left_source_v1.png"; Output = "player_mage_neutral_face_left_v1.png" },
    @{ Id = "player_rogue"; Source = "player_rogue_neutral_source_v1.png"; Output = "player_rogue_neutral_v1.png" },
    @{ Id = "player_rogue"; Source = "player_rogue_neutral_face_left_source_v1.png"; Output = "player_rogue_neutral_face_left_v1.png" },
    @{ Id = "player_cleric"; Source = "player_cleric_neutral_source_v1.png"; Output = "player_cleric_neutral_v1.png" },
    @{ Id = "player_cleric"; Source = "player_cleric_neutral_face_left_source_v1.png"; Output = "player_cleric_neutral_face_left_v1.png" }
)

foreach ($entry in $entries) {
    $portraitRoot = Join-Path $ProjectRoot "assets/units/$($entry.Id)/dialogue"
    $sourcePath = Join-Path $portraitRoot "source/$($entry.Source)"
    $outputPath = Join-Path $portraitRoot $entry.Output
    if (-not (Test-Path -LiteralPath $sourcePath)) {
        throw "Missing portrait source: $sourcePath"
    }

    New-Item -ItemType Directory -Force -Path $portraitRoot | Out-Null
    $source = [System.Drawing.Bitmap]::FromFile($sourcePath)
    try {
        $targetWidth = 640
        $targetHeight = 720
        $minX = $source.Width
        $minY = $source.Height
        $maxX = -1
        $maxY = -1
        for ($y = 0; $y -lt $source.Height; $y++) {
            for ($x = 0; $x -lt $source.Width; $x++) {
                if ($source.GetPixel($x, $y).A -gt 8) {
                    if ($x -lt $minX) { $minX = $x }
                    if ($x -gt $maxX) { $maxX = $x }
                    if ($y -lt $minY) { $minY = $y }
                    if ($y -gt $maxY) { $maxY = $y }
                }
            }
        }
        if ($maxX -lt $minX -or $maxY -lt $minY) {
            throw "Portrait has no visible pixels: $sourcePath"
        }
        $sourceRect = [System.Drawing.Rectangle]::new($minX, $minY, ($maxX - $minX + 1), ($maxY - $minY + 1))
        $scale = [Math]::Min(600.0 / $sourceRect.Width, 708.0 / $sourceRect.Height)
        $drawWidth = [int][Math]::Round($sourceRect.Width * $scale)
        $drawHeight = [int][Math]::Round($sourceRect.Height * $scale)
        $drawX = [int](($targetWidth - $drawWidth) / 2)
        $drawY = $targetHeight - $drawHeight

        $target = New-Object System.Drawing.Bitmap($targetWidth, $targetHeight, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $graphics = [System.Drawing.Graphics]::FromImage($target)
            try {
                $graphics.Clear([System.Drawing.Color]::Transparent)
                $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
                $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $targetRect = [System.Drawing.Rectangle]::new($drawX, $drawY, $drawWidth, $drawHeight)
                $graphics.DrawImage($source, $targetRect, $sourceRect, [System.Drawing.GraphicsUnit]::Pixel)
            }
            finally {
                $graphics.Dispose()
            }
            $target.Save($outputPath, [System.Drawing.Imaging.ImageFormat]::Png)
        }
        finally {
            $target.Dispose()
        }
    }
    finally {
        $source.Dispose()
    }
}

Write-Host "Built dialogue portraits."
