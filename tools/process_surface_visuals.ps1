param(
    [string]$SourceDirectory = "assets/surfaces/surface_visual_v1/source",
    [string]$OutputDirectory = "assets/surfaces/surface_visual_v1"
)

Add-Type -AssemblyName System.Drawing

function Resize-Png([string]$InputPath, [string]$OutputPath, [int]$Size, [int]$PaintResolution = 96, [int]$AlphaDilation = 0) {
    $source = [System.Drawing.Bitmap]::FromFile((Resolve-Path $InputPath))
    try {
        # Deliberately reduce information before the final resize. The generated
        # sources are only prototypes; this keeps them painterly at battle scale
        # instead of reading as photographic material samples.
        $paint = New-Object System.Drawing.Bitmap($PaintResolution, $PaintResolution, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $paintGraphics = [System.Drawing.Graphics]::FromImage($paint)
        try {
            $paintGraphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
            $paintGraphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $paintGraphics.DrawImage($source, 0, 0, $PaintResolution, $PaintResolution)
        } finally {
            $paintGraphics.Dispose()
        }
        if ($AlphaDilation -gt 0) {
            $dense = New-Object System.Drawing.Bitmap($PaintResolution, $PaintResolution, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            for ($y = 0; $y -lt $PaintResolution; $y++) {
                for ($x = 0; $x -lt $PaintResolution; $x++) {
                    $current = $paint.GetPixel($x, $y)
                    $best = $current
                    for ($oy = -$AlphaDilation; $oy -le $AlphaDilation; $oy++) {
                        for ($ox = -$AlphaDilation; $ox -le $AlphaDilation; $ox++) {
                            $sampleX = ($x + $ox + $PaintResolution) % $PaintResolution
                            $sampleY = ($y + $oy + $PaintResolution) % $PaintResolution
                            $sample = $paint.GetPixel($sampleX, $sampleY)
                            if ($sample.A -gt $best.A) { $best = $sample }
                        }
                    }
                    $expandedAlpha = [Math]::Max($current.A, [int]($best.A * 0.78))
                    $sourceColor = $best
                    if ($current.A -gt 40) { $sourceColor = $current }
                    $dense.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($expandedAlpha, $sourceColor.R, $sourceColor.G, $sourceColor.B))
                }
            }
            $paint.Dispose()
            $paint = $dense
        }
        $output = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $graphics = [System.Drawing.Graphics]::FromImage($output)
            try {
                $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
                $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
                $graphics.DrawImage($paint, 0, 0, $Size, $Size)
            } finally {
                $graphics.Dispose()
            }
            $output.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
        } finally {
            $output.Dispose()
        }
        $paint.Dispose()
    } finally {
        $source.Dispose()
    }
}

function Build-FlameSheet([string]$InputPath, [string]$OutputPath) {
    $source = [System.Drawing.Bitmap]::FromFile((Resolve-Path $InputPath))
    try {
        $frameWidth = [int]($source.Width / 4)
        $bounds = @()
        for ($frame = 0; $frame -lt 4; $frame++) {
            $minX = $frameWidth
            $minY = $source.Height
            $maxX = 0
            $maxY = 0
            $offsetX = $frame * $frameWidth
            for ($y = 0; $y -lt $source.Height; $y += 2) {
                for ($x = 0; $x -lt $frameWidth; $x += 2) {
                    if ($source.GetPixel($offsetX + $x, $y).A -gt 20) {
                        $minX = [Math]::Min($minX, $x)
                        $minY = [Math]::Min($minY, $y)
                        $maxX = [Math]::Max($maxX, $x)
                        $maxY = [Math]::Max($maxY, $y)
                    }
                }
            }
            $bounds += [System.Drawing.Rectangle]::FromLTRB(
                [Math]::Max(0, $minX - 8),
                [Math]::Max(0, $minY - 8),
                [Math]::Min($frameWidth, $maxX + 10),
                [Math]::Min($source.Height, $maxY + 10)
            )
        }

        $frameSize = 256
        $sheet = New-Object System.Drawing.Bitmap($($frameSize * 4), $frameSize, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $graphics = [System.Drawing.Graphics]::FromImage($sheet)
            try {
                $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                for ($frame = 0; $frame -lt 4; $frame++) {
                    $src = $bounds[$frame]
                    $scale = [Math]::Min(220.0 / $src.Width, 220.0 / $src.Height)
                    $drawWidth = [int]($src.Width * $scale)
                    $drawHeight = [int]($src.Height * $scale)
                    $drawX = $frame * $frameSize + [int](($frameSize - $drawWidth) / 2)
                    $drawY = $frameSize - $drawHeight - 10
                    $dest = New-Object System.Drawing.Rectangle($drawX, $drawY, $drawWidth, $drawHeight)
                    $graphics.DrawImage($source, $dest, $frame * $frameWidth + $src.X, $src.Y, $src.Width, $src.Height, [System.Drawing.GraphicsUnit]::Pixel)
                }
            } finally {
                $graphics.Dispose()
            }
            $sheet.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
        } finally {
            $sheet.Dispose()
        }
    } finally {
        $source.Dispose()
    }
}

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
Resize-Png "$SourceDirectory/water_source.png" "$OutputDirectory/water_overlay.png" 512
Resize-Png "$SourceDirectory/ice_source.png" "$OutputDirectory/ice_overlay.png" 512
Resize-Png "$SourceDirectory/oil_source.png" "$OutputDirectory/oil_overlay.png" 512 96 6
Resize-Png "$SourceDirectory/fire_ground_source.png" "$OutputDirectory/fire_ground_overlay.png" 512 128
Build-FlameSheet "$SourceDirectory/fire_flame_source.png" "$OutputDirectory/fire_flame_strip.png"
