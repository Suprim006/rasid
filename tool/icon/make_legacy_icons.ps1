# Legacy (API 24-25) launcher PNGs and a 512 px preview, drawn from the same geometry as
# res/drawable/ic_launcher_foreground.xml. Run from the repo root:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tool/icon/make_legacy_icons.ps1
Add-Type -AssemblyName System.Drawing
$res = "android/app/src/main/res"
$sizes = [ordered]@{ mdpi=48; hdpi=72; xhdpi=96; xxhdpi=144; xxxhdpi=192; preview=512 }
function C($hex){ [System.Drawing.ColorTranslator]::FromHtml($hex) }
foreach ($k in $sizes.Keys) { foreach ($round in $false,$true) {
  if ($k -eq 'preview' -and $round) { continue }
  $n = $sizes[$k]; $bmp = New-Object System.Drawing.Bitmap $n,$n
  $g = [System.Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'; $g.Clear([System.Drawing.Color]::Transparent)
  $inset = $n/48.0; $sz = $n - 2*$inset
  $bg = New-Object System.Drawing.Drawing2D.GraphicsPath
  if ($round) { $bg.AddEllipse($inset,$inset,$sz,$sz) } else {
    $r = 0.22*$sz*2; $bg.AddArc($inset,$inset,$r,$r,180,90); $bg.AddArc($inset+$sz-$r,$inset,$r,$r,270,90)
    $bg.AddArc($inset+$sz-$r,$inset+$sz-$r,$r,$r,0,90); $bg.AddArc($inset,$inset+$sz-$r,$r,$r,90,90); $bg.CloseFigure() }
  $g.FillPath((New-Object System.Drawing.SolidBrush (C '#0B5F52')), $bg)
  # map viewport (18..90) to (inset .. inset+sz)
  $s = $sz/72.0; $g.TranslateTransform($inset - 18*$s, $inset - 18*$s); $g.ScaleTransform($s,$s)
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $p.AddArc(36,28,8,8,180,90); $p.AddArc(64,28,8,8,270,90)
  $p.AddLines([System.Drawing.PointF[]]@(
    [System.Drawing.PointF]::new(72,76),[System.Drawing.PointF]::new(67.5,80),[System.Drawing.PointF]::new(63,76),
    [System.Drawing.PointF]::new(58.5,80),[System.Drawing.PointF]::new(54,76),[System.Drawing.PointF]::new(49.5,80),
    [System.Drawing.PointF]::new(45,76),[System.Drawing.PointF]::new(40.5,80),[System.Drawing.PointF]::new(36,76)))
  $p.CloseFigure(); $g.FillPath([System.Drawing.Brushes]::White, $p)
  $teal = New-Object System.Drawing.SolidBrush (C '#0B5F52')
  $g.FillRectangle($teal, 42,36,24,4); $g.FillRectangle($teal, 42,45,16,4)
  $g.FillEllipse((New-Object System.Drawing.SolidBrush (C '#F2B84B')), 52,56,16,16)
  $pen = New-Object System.Drawing.Pen (C '#16201C'), 2.6; $pen.StartCap='Round'; $pen.EndCap='Round'; $pen.LineJoin='Round'
  $g.DrawLines($pen, [System.Drawing.PointF[]]@([System.Drawing.PointF]::new(56.2,64.3),[System.Drawing.PointF]::new(58.9,67),[System.Drawing.PointF]::new(64,61.6)))
  if ($k -eq 'preview') { $out = "docs/redesign/icon_preview_512.png" }
  else { $name = if ($round) { 'ic_launcher_round.png' } else { 'ic_launcher.png' }; $out = "$res/mipmap-$k/$name" }
  $bmp.Save((Join-Path (Get-Location) $out), [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose() } }
