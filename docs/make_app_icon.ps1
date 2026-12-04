param([string]$OutDir, [string]$PreviewPath, [string]$Variants = 'light,dark,tinted')
Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = 'Stop'
$S = 1024

function C([int]$a, [int]$r, [int]$g, [int]$b) { [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }
function Brush($color) { [System.Drawing.SolidBrush]::new($color) }

function RoundRect([double]$x, [double]$y, [double]$w, [double]$h, [double]$r) {
  $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
  $d = [float]($r * 2)
  $p.AddArc([float]$x, [float]$y, $d, $d, 180, 90)
  $p.AddArc([float]($x + $w - $d), [float]$y, $d, $d, 270, 90)
  $p.AddArc([float]($x + $w - $d), [float]($y + $h - $d), $d, $d, 0, 90)
  $p.AddArc([float]$x, [float]($y + $h - $d), $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}
function Circle([double]$cx, [double]$cy, [double]$r) {
  $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
  $p.AddEllipse([float]($cx - $r), [float]($cy - $r), [float]($r * 2), [float]($r * 2))
  return $p
}
function NewCanvas([bool]$alpha) {
  $fmt = [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
  $bmp = [System.Drawing.Bitmap]::new($S, $S, $fmt)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g.Clear([System.Drawing.Color]::Transparent)
  return @($bmp, $g)
}
function LinBrush([double]$x1, [double]$y1, [double]$x2, [double]$y2, $colors, $positions) {
  $b = [System.Drawing.Drawing2D.LinearGradientBrush]::new([System.Drawing.PointF]::new([float]$x1, [float]$y1), [System.Drawing.PointF]::new([float]$x2, [float]$y2), $colors[0], $colors[$colors.Count - 1])
  $blend = [System.Drawing.Drawing2D.ColorBlend]::new($colors.Count)
  $blend.Colors = [System.Drawing.Color[]]$colors
  $blend.Positions = [float[]]$positions
  $b.InterpolationColors = $blend
  return $b
}
function Glow($g, [double]$cx, [double]$cy, [double]$r, $center) {
  $p = Circle $cx $cy $r
  $b = [System.Drawing.Drawing2D.PathGradientBrush]::new($p)
  $b.CenterColor = $center
  $b.SurroundColors = [System.Drawing.Color[]]@([System.Drawing.Color]::FromArgb(0, $center.R, $center.G, $center.B))
  $g.FillPath($b, $p)
}
# 축소했다가 다시 키워서 흐리게 (가우시안 블러 근사)
function Blurred($bmp, [int]$small) {
  $tiny = [System.Drawing.Bitmap]::new($small, $small, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $tg = [System.Drawing.Graphics]::FromImage($tiny)
  $tg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
  $tg.DrawImage($bmp, [System.Drawing.Rectangle]::new(0, 0, $small, $small))
  $tg.Dispose()
  $big = [System.Drawing.Bitmap]::new($S, $S, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $bg = [System.Drawing.Graphics]::FromImage($big)
  $bg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $bg.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $bg.DrawImage($tiny, [System.Drawing.Rectangle]::new(-8, -8, $S + 16, $S + 16))
  $bg.Dispose()
  $tiny.Dispose()
  return $big
}
function SoftShadow($g, $path, [double]$dx, [double]$dy, [int]$small, $color) {
  $layer = NewCanvas $true
  $lb = $layer[0]; $lg = $layer[1]
  $p2 = $path.Clone()
  $m = [System.Drawing.Drawing2D.Matrix]::new()
  $m.Translate([float]$dx, [float]$dy)
  $p2.Transform($m)
  $lg.FillPath((Brush $color), $p2)
  $lg.Dispose()
  $blur = Blurred $lb $small
  $g.DrawImage($blur, [System.Drawing.Rectangle]::new(0, 0, $S, $S))
  $blur.Dispose(); $lb.Dispose()
}

# ---------------- 레이아웃 ----------------
$moonX = 640; $moonY = 352; $moonR = 236
$cardX = 112; $cardY = 474; $cardW = 572; $cardH = 400; $cardR = 112

function DrawScene([string]$variant) {
  $canvas = NewCanvas $true
  $bmp = $canvas[0]; $g = $canvas[1]
  $dark = ($variant -ne 'light')

  if (-not $dark) {
    $sky = LinBrush 0 0 $S $S @((C 255 9 20 66), (C 255 22 52 150), (C 255 47 108 255)) @(0.0, 0.5, 1.0)
    $g.FillRectangle($sky, 0, 0, $S, $S)
    Glow $g 820 980 620 (C 90 92 150 255)
    # 별
    foreach ($star in @(@(168, 168, 6.0, 230), @(300, 104, 4.0, 200), @(118, 318, 3.6, 170), @(402, 214, 3.0, 150), @(250, 262, 2.6, 140), @(930, 120, 3.2, 150), @(880, 640, 2.6, 110))) {
      Glow $g $star[0] $star[1] ($star[2] * 4) (C 60 200 220 255)
      $g.FillPath((Brush (C $star[3] 255 255 255)), (Circle $star[0] $star[1] $star[2]))
    }
  }

  # 달빛 (후광)
  Glow $g $moonX $moonY ($moonR * 1.5) (C 40 255 232 190)
  Glow $g $moonX $moonY ($moonR * 1.16) (C 64 255 238 200)

  # 달 = 동전 (입체 음영)
  $moon = Circle $moonX $moonY $moonR
  $shade = [System.Drawing.Drawing2D.PathGradientBrush]::new($moon)
  $shade.CenterPoint = [System.Drawing.PointF]::new([float]($moonX - $moonR * 0.56), [float]($moonY - $moonR * 0.56))
  $shade.CenterColor = (C 255 255 246 214)
  $shade.SurroundColors = [System.Drawing.Color[]]@((C 255 214 138 44))
  $shade.FocusScales = [System.Drawing.PointF]::new(0, 0)
  $blend = [System.Drawing.Drawing2D.ColorBlend]::new(5)
  $blend.Colors = [System.Drawing.Color[]]@((C 255 204 124 38), (C 255 236 172 70), (C 255 248 202 120), (C 255 254 228 172), (C 255 255 248 228))
  $blend.Positions = [float[]]@(0.0, 0.3, 0.6, 0.86, 1.0)
  $shade.InterpolationColors = $blend
  $g.FillPath($shade, $moon)
  # 동전 테두리
  $g.SetClip($moon)
  Glow $g ($moonX + $moonR * 0.72) ($moonY + $moonR * 0.72) ($moonR * 1.25) (C 96 150 70 6)
  $g.ResetClip()
  $rimBrush = LinBrush ($moonX - $moonR) ($moonY - $moonR) ($moonX + $moonR * 0.1) ($moonY + $moonR * 0.1) @((C 190 255 252 236), (C 0 255 252 236)) @(0.0, 1.0); $rimLight = [System.Drawing.Pen]::new($rimBrush, [float]3)
  $g.DrawArc($rimLight, [float]($moonX - $moonR + 5), [float]($moonY - $moonR + 5), [float](($moonR - 5) * 2), [float](($moonR - 5) * 2), 140, 170)

  # ₩ (양각)
  $glyph = [System.Drawing.Drawing2D.GraphicsPath]::new()
  $family = [System.Drawing.FontFamily]::new("Segoe UI")
  $glyph.AddString([string][char]0x20A9, $family, [int][System.Drawing.FontStyle]::Bold, 218, [System.Drawing.PointF]::new(0, 0), [System.Drawing.StringFormat]::GenericTypographic)
  $bounds = $glyph.GetBounds()
  $m = [System.Drawing.Drawing2D.Matrix]::new()
  $m.Translate([float]($moonX - $bounds.X - $bounds.Width / 2), [float]($moonY - 18 - $bounds.Y - $bounds.Height / 2))
  $glyph.Transform($m)
  $sh = $glyph.Clone(); $m2 = [System.Drawing.Drawing2D.Matrix]::new(); $m2.Translate(0, 7); $sh.Transform($m2)
  $shLayer = NewCanvas $true
  $shb = $shLayer[0]; $shg = $shLayer[1]
  $shg.FillPath((Brush (C 150 156 82 10)), $sh)
  $shg.Dispose()
  $shBlur = Blurred $shb 300
  $g.DrawImage($shBlur, [System.Drawing.Rectangle]::new(0, 0, $S, $S))
  $shBlur.Dispose(); $shb.Dispose()
  $glyphBrush = LinBrush 0 ($moonY - 130) 0 ($moonY + 90) @((C 255 255 255 255), (C 255 255 243 222)) @(0.0, 1.0)
  $g.FillPath($glyphBrush, $glyph)

  # 카드 그림자 (유리 아래)
  $card = RoundRect $cardX $cardY $cardW $cardH $cardR
  if ($dark) { SoftShadow $g $card 0 30 40 (C 140 0 0 0) } else { SoftShadow $g $card 0 34 40 (C 120 4 12 50) }

  $g.Dispose()
  return $bmp
}

function DrawGlass($bmp, [string]$variant) {
  $dark = ($variant -ne 'light')
  $blur = Blurred $bmp 26
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
  $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
  $card = RoundRect $cardX $cardY $cardW $cardH $cardR

  $g.SetClip($card)
  $g.DrawImage($blur, [System.Drawing.Rectangle]::new(0, 0, $S, $S))
  if ($dark) {
    $tint = LinBrush 0 $cardY 0 ($cardY + $cardH) @((C 175 70 76 92), (C 200 36 40 52)) @(0.0, 1.0)
  } else {
    $tint = LinBrush $cardX $cardY ($cardX + $cardW) ($cardY + $cardH) @((C 110 236 242 255), (C 62 226 236 255), (C 48 200 220 255)) @(0.0, 0.55, 1.0)
  }
  $g.FillPath($tint, $card)
  # 위쪽 광택
  Glow $g ($cardX + 150) ($cardY + 10) 330 (C 70 255 255 255)
  $g.ResetClip()
  $blur.Dispose()

  # 유리 테두리 (빛 받는 쪽만 밝게)
  $edge = LinBrush $cardX $cardY ($cardX + $cardW) ($cardY + $cardH) @((C 230 255 255 255), (C 70 255 255 255), (C 30 255 255 255), (C 110 255 255 255)) @(0.0, 0.35, 0.7, 1.0)
  $pen = [System.Drawing.Pen]::new($edge, [float]3.2)
  $g.DrawPath($pen, $card)

  # 달력 내용
  $white = C 255 255 255 255
  $pad = 62
  $g.FillPath((Brush (C 245 255 255 255)), (RoundRect ($cardX + $pad) ($cardY + 54) 168 24 12))
  $g.FillPath((Brush (C 130 255 255 255)), (RoundRect ($cardX + $pad) ($cardY + 90) 104 18 9))
  $cols = 7; $gridW = $cardW - $pad * 2; $step = $gridW / ($cols - 1)
  $rowY = @(($cardY + 188), ($cardY + 258), ($cardY + 328))
  for ($r = 0; $r -lt 3; $r++) {
    for ($c = 0; $c -lt $cols; $c++) {
      $x = $cardX + $pad + $c * $step; $y = $rowY[$r]
      if ($r -eq 0 -and $c -ge 2 -and $c -le 4) { continue }
      if ($r -eq 1 -and $c -eq 5) { continue }
      $g.FillPath((Brush (C 120 255 255 255)), (Circle $x $y 11.5))
    }
  }
  # 여러 날 일정 (흰 바)
  $bx = $cardX + $pad + 2 * $step - 15; $bw = 2 * $step + 30
  $g.FillPath((Brush (C 240 255 255 255)), (RoundRect $bx ($rowY[0] - 15) $bw 30 15))
  # 오늘 (금빛)
  $tx = $cardX + $pad + 5 * $step; $ty = $rowY[1]
  Glow $g $tx $ty 46 (C 150 255 200 90)
  $gold = LinBrush ($tx - 20) ($ty - 20) ($tx + 20) ($ty + 20) @((C 255 255 232 160), (C 255 247 170 40)) @(0.0, 1.0)
  $g.FillPath($gold, (Circle $tx $ty 19))
  $g.Dispose()
}

function Save($bmp, [string]$file, [bool]$opaque) {
  if ($opaque) {
    $flat = [System.Drawing.Bitmap]::new($S, $S, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $fg = [System.Drawing.Graphics]::FromImage($flat)
    $fg.DrawImage($bmp, [System.Drawing.Rectangle]::new(0, 0, $S, $S))
    $fg.Dispose()
    $flat.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
    $flat.Dispose()
  } else {
    $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
  }
}

function Grayscale($bmp) {
  $out = [System.Drawing.Bitmap]::new($S, $S, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $gg = [System.Drawing.Graphics]::FromImage($out)
  $gg.Clear([System.Drawing.Color]::Transparent)
  $rows = [float[][]]@(
    [float[]]@(0.299, 0.299, 0.299, 0, 0),
    [float[]]@(0.587, 0.587, 0.587, 0, 0),
    [float[]]@(0.114, 0.114, 0.114, 0, 0),
    [float[]]@(0, 0, 0, 1, 0),
    [float[]]@(0, 0, 0, 0, 1)
  )
  $cm = [System.Drawing.Imaging.ColorMatrix]::new($rows)
  $ia = [System.Drawing.Imaging.ImageAttributes]::new()
  $ia.SetColorMatrix($cm)
  $gg.DrawImage($bmp, [System.Drawing.Rectangle]::new(0, 0, $S, $S), 0, 0, $S, $S, [System.Drawing.GraphicsUnit]::Pixel, $ia)
  $gg.Dispose()
  return $out
}

$light = DrawScene 'light'; DrawGlass $light 'light'; Save $light (Join-Path $OutDir 'AppIcon.png') $true
$dark = DrawScene 'dark'; DrawGlass $dark 'dark'; Save $dark (Join-Path $OutDir 'AppIcon-Dark.png') $false
$tinted = Grayscale $dark; Save $tinted (Join-Path $OutDir 'AppIcon-Tinted.png') $false

# ---------------- 미리보기 ----------------
$pw = 1500; $ph = 640
$prev = [System.Drawing.Bitmap]::new($pw, $ph, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$pg = [System.Drawing.Graphics]::FromImage($prev)
$pg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$pg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$pg.FillRectangle((LinBrush 0 0 750 $ph @((C 255 238 232 250), (C 255 206 222 246)) @(0.0, 1.0)), 0, 0, 750, $ph)
$pg.FillRectangle((Brush (C 255 16 16 20)), 750, 0, 750, $ph)
function Place($img, [int]$x, [int]$y, [int]$size, $bgColor) {
  $mask = RoundRect $x $y $size $size ($size * 0.225)
  $pg.SetClip($mask)
  if ($bgColor) { $pg.FillRectangle((LinBrush $x $y $x ($y + $size) @($bgColor, (C 255 10 10 14)) @(0.0, 1.0)), $x, $y, $size, $size) }
  $pg.DrawImage($img, [System.Drawing.Rectangle]::new($x, $y, $size, $size))
  $pg.ResetClip()
}
Place $light 40 60 300 $null
Place $light 380 60 180 $null
Place $light 600 60 120 $null
Place $light 380 300 90 $null
Place $light 500 300 60 $null
Place $light 590 300 40 $null
Place $dark 790 60 300 (C 255 44 44 50)
Place $dark 1130 60 180 (C 255 44 44 50)
Place $tinted 1340 60 120 (C 255 30 36 58)
Place $dark 1130 300 90 (C 255 44 44 50)
Place $tinted 1250 300 90 (C 255 30 36 58)
$pg.Dispose()
$prev.Save($PreviewPath, [System.Drawing.Imaging.ImageFormat]::Png)
"done"
