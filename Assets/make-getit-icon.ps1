# Generates Assets\GetItIcon.png (154x154), the image shown in the GetIt catalog.
# Run from any folder:  powershell -ExecutionPolicy Bypass -File Assets\make-getit-icon.ps1
Add-Type -AssemblyName System.Drawing

$Size = 154
$Out = Join-Path $PSScriptRoot 'GetItIcon.png'

function New-RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function Color([string]$hex) { return [System.Drawing.ColorTranslator]::FromHtml($hex) }

$bmp = New-Object System.Drawing.Bitmap $Size, $Size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.PixelOffsetMode = 'HighQuality'
$g.Clear([System.Drawing.Color]::Transparent)

# Background: rounded square with a diagonal blue gradient
$bg = New-RoundRect 2 2 150 150 28
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.Point 0, 0), (New-Object System.Drawing.Point $Size, $Size), (Color '#1E3A8A'), (Color '#3B82F6')
$g.FillPath($grad, $bg)

# Three "project rows", each: icon tile, title bar, colored badges (like the panel)
$rows = @(
    @{ Y = 26; Badges = @('#3FB950', '#E3A008') },
    @{ Y = 66; Badges = @('#58A6FF', '#BC8CFF') },
    @{ Y = 106; Badges = @('#3FB950') }
)
$white = New-Object System.Drawing.SolidBrush (Color '#FFFFFF')
$soft = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(150, 255, 255, 255))
foreach ($row in $rows) {
    $y = [float]$row.Y
    $tile = New-RoundRect 20 $y 24 24 6
    $g.FillPath($white, $tile)
    $title = New-RoundRect 52 ($y + 2) 82 7 3.5
    $g.FillPath($soft, $title)
    $x = 52.0
    foreach ($hex in $row.Badges) {
        $pill = New-RoundRect $x ($y + 14) 30 10 5
        $b = New-Object System.Drawing.SolidBrush (Color $hex)
        $g.FillPath($b, $pill)
        $b.Dispose()
        $x += 35
    }
}

$g.Dispose()
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Output "Wrote $Out"
