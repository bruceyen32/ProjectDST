param([string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot))
Add-Type -AssemblyName System.Drawing
$source = [Drawing.Bitmap]::new((Join-Path $ProjectRoot 'assets/ui/tower_base/party_rest_source_v1.png'))
$cuts = @(0, 576, 1085, 1595, 2172)
$ids = @('warrior', 'mage', 'rogue', 'cleric')
try {
    for ($i = 0; $i -lt 4; $i++) {
        $minX = $cuts[$i+1]; $maxX = 0; $minY = $source.Height; $maxY = 0
        for ($x = $cuts[$i]; $x -lt $cuts[$i+1]; $x++) {
            for ($y = 0; $y -lt $source.Height; $y++) {
                if ($source.GetPixel($x,$y).A -gt 12) {
                    $minX = [Math]::Min($minX,$x); $maxX = [Math]::Max($maxX,$x)
                    $minY = [Math]::Min($minY,$y); $maxY = [Math]::Max($maxY,$y)
                }
            }
        }
        $rect = [Drawing.Rectangle]::FromLTRB($minX,$minY,$maxX+1,$maxY+1)
        $scale = 76.0 / [Math]::Max($rect.Width,$rect.Height)
        $w = [int][Math]::Round($rect.Width*$scale); $h = [int][Math]::Round($rect.Height*$scale)
        $sprite = [Drawing.Bitmap]::new(80,80,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [Drawing.Graphics]::FromImage($sprite)
        try {
            $g.Clear([Drawing.Color]::Transparent)
            $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
            $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::Half
            $g.DrawImage($source,[Drawing.Rectangle]::new([int]((80-$w)/2),80-$h,$w,$h),$rect,[Drawing.GraphicsUnit]::Pixel)
            $sprite.Save((Join-Path $ProjectRoot "assets/ui/tower_base/player_$($ids[$i])_rest_v1.png"),[Drawing.Imaging.ImageFormat]::Png)
        } finally { $g.Dispose(); $sprite.Dispose() }
    }
} finally { $source.Dispose() }
