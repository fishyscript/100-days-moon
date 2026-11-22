#Requires -Version 5.1
<#
.SYNOPSIS
  Builds the upload-ready ForgeGUI reference images in assets/marketing/forge-refs/.

.DESCRIPTION
  Copies the final renders and in-game captures listed in $Refs, crops away HUD or
  bands, flattens transparency onto a neutral grey (dark aliens vanish on black),
  scales the longest side to 1280 px and saves a JPEG. It also builds one image of
  all three aliens side by side so a single reference slot covers the whole cast.

  Sources under tmp/ are gitignored and may be gone; their outputs are committed,
  so a missing source is skipped with a warning and the old output kept.
  See docs/assets/forgegui-references.md.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\forgegui\prep_refs.ps1
#>
param(
    [string]$OutDir = (Join-Path $PSScriptRoot '..\..\assets\marketing\forge-refs')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$MaxSide = 1280
$JpegQuality = 90
$Backdrop = [System.Drawing.Color]::FromArgb(255, 122, 125, 130)

# Crop = x, y, width, height in source pixels; omit for the whole image.
$Refs = @(
    @{ Name = 'astronaut-helmet';  Source = 'tmp/appearance-check/1-default-dark-face-cover.jpg'; Crop = @(190, 140, 700, 360) }
    @{ Name = 'alien-brute';       Source = 'assets/models/aliens-v2/brute/beauty-Brute-master-angle.png' }
    @{ Name = 'alien-scythe';      Source = 'assets/models/aliens-v2/scythe/beauty-Scythe-master-angle.png' }
    @{ Name = 'alien-lancer';      Source = 'assets/models/aliens-v2/lancer/beauty-Lancer-master-angle.png' }
    @{ Name = 'generator-mk1';     Source = 'assets/models/shield-generator/beauty-three-quarter.png' }
    @{ Name = 'generator-mk5';     Source = 'assets/models/shield-generator/mk5/beauty-three-quarter.png' }
    @{ Name = 'fabricator';        Source = 'assets/models/fabricator/beauty-three-quarter.png' }
    @{ Name = 'shuttle-selene12';  Source = 'assets/models/shuttle-selene-12/.runtime/renders/front.png' }
    @{ Name = 'nest-ingame';       Source = 'tmp/nest-capture-2026-11-22/ingame-1-overview.jpg'; Crop = @(370, 200, 310, 270) }
    @{ Name = 'stalker';           Source = 'assets/models/stalker/beauty-three-quarter.png' }
)

$Lineup = @{ Name = 'aliens-lineup'; Members = @('alien-brute', 'alien-scythe', 'alien-lancer') }

function Get-JpegCodec {
    [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
}

function New-Flattened([System.Drawing.Image]$Image, [int[]]$Crop) {
    if ($Crop) {
        $src = New-Object System.Drawing.Rectangle($Crop[0], $Crop[1], $Crop[2], $Crop[3])
    } else {
        $src = New-Object System.Drawing.Rectangle(0, 0, $Image.Width, $Image.Height)
    }
    $scale = [Math]::Min(1.0, $MaxSide / [double][Math]::Max($src.Width, $src.Height))
    $w = [int][Math]::Round($src.Width * $scale)
    $h = [int][Math]::Round($src.Height * $scale)
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.Clear($Backdrop)
    $g.DrawImage($Image, (New-Object System.Drawing.Rectangle(0, 0, $w, $h)), $src, [System.Drawing.GraphicsUnit]::Pixel)
    $g.Dispose()
    return $bmp
}

function Save-Jpeg([System.Drawing.Bitmap]$Bitmap, [string]$Path) {
    $params = New-Object System.Drawing.Imaging.EncoderParameters(1)
    $params.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]$JpegQuality)
    $Bitmap.Save($Path, (Get-JpegCodec), $params)
}

New-Item -ItemType Directory -Force $OutDir | Out-Null
$built = @{}

foreach ($ref in $Refs) {
    $src = Join-Path $RepoRoot $ref.Source
    $out = Join-Path $OutDir "$($ref.Name).jpg"
    if (-not (Test-Path $src)) {
        Write-Warning "$($ref.Name): source missing ($($ref.Source)); keeping the existing output."
        continue
    }
    $img = [System.Drawing.Image]::FromFile($src)
    try {
        $bmp = New-Flattened $img $ref.Crop
        Save-Jpeg $bmp $out
        $built[$ref.Name] = $out
        '{0,-18} {1,5}x{2,-5} {3,6:N0} KB' -f $ref.Name, $bmp.Width, $bmp.Height, ((Get-Item $out).Length / 1KB)
        $bmp.Dispose()
    } finally {
        $img.Dispose()
    }
}

# Side-by-side cast image: each member scaled to the same height on the backdrop.
$members = foreach ($m in $Lineup.Members) {
    $p = Join-Path $OutDir "$m.jpg"
    if (Test-Path $p) { [System.Drawing.Image]::FromFile($p) }
}
if (@($members).Count -eq $Lineup.Members.Count) {
    $cellH = 900
    $gap = 40
    $widths = $members | ForEach-Object { [int][Math]::Round($_.Width * $cellH / [double]$_.Height) }
    $totalW = [int](($widths | Measure-Object -Sum).Sum + $gap * ($members.Count + 1))
    $canvasH = [int]($cellH + 2 * $gap)
    $canvas = New-Object System.Drawing.Bitmap -ArgumentList $totalW, $canvasH
    $g = [System.Drawing.Graphics]::FromImage($canvas)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.Clear($Backdrop)
    $x = $gap
    for ($i = 0; $i -lt $members.Count; $i++) {
        $g.DrawImage($members[$i], $x, $gap, $widths[$i], $cellH)
        $x += $widths[$i] + $gap
    }
    $g.Dispose()
    $members | ForEach-Object { $_.Dispose() }
    $flat = New-Flattened $canvas $null
    $canvas.Dispose()
    $out = Join-Path $OutDir "$($Lineup.Name).jpg"
    Save-Jpeg $flat $out
    '{0,-18} {1,5}x{2,-5} {3,6:N0} KB' -f $Lineup.Name, $flat.Width, $flat.Height, ((Get-Item $out).Length / 1KB)
    $flat.Dispose()
} else {
    $members | ForEach-Object { if ($_) { $_.Dispose() } }
    Write-Warning 'aliens-lineup: a member image is missing; not rebuilt.'
}
