using namespace System.Drawing
using namespace System.Drawing.Drawing2D
$ErrorActionPreference="Stop"
Add-Type -AssemblyName System.Drawing
$style=[StringFormat]::GenericTypographic
function Get-ColorBrush([string]$code) {
  $packed=[Convert]::ToUInt32($code,16)
  $col=[Color]::FromArgb(($packed -band 255),($packed -shr 24),($packed -shr 16 -band 255),($packed -shr 8 -band 255))
  return [SolidBrush]::new($col)
}
function Get-StrokePath($line) {
  $pts=[PointF[]]::new($line.Count/2)
  for ($i=0; $i -lt $line.Count; $i+=2){$pts[$i/2]=[PointF]::new($line[$i],$line[$i+1])}
  return ,$pts
}
$map=[Bitmap]::new((Resolve-Path -LiteralPath './art/map.png').Path)
foreach ($kind in $args) {
  $path=(Resolve-Path -LiteralPath ("../frame_"+$kind+".json")).Path
  $list=Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json
  $render=[Bitmap]::new(1152,648)
  $g=[Graphics]::FromImage($render)
  $g.SmoothingMode=[SmoothingMode]::AntiAlias
  $g.TextRenderingHint=[Text.TextRenderingHint]::AntiAliasGridFit
  $sky=[LinearGradientBrush]::new([PointF]::new(0,0),[PointF]::new(0,648),[Color]::FromArgb(125,156,184),[Color]::FromArgb(82,77,53))
  $g.FillRectangle($sky,0,0,1152,648)
  $sky.Dispose()
  foreach($item in $list) {
    $p=$null
    $ink=$null
    switch($item[0]){
      'transform' {
        $g.ResetTransform()
        $g.TranslateTransform(($item[1]*.8),($item[2]*.8))
        $g.RotateTransform(($item[3]*57.29577951))
        $g.ScaleTransform(($item[4]*.8),($item[5]*.8))
      }
      'text' {
        if(-not $item[3] -or $item[7] -le 0){continue}
        $ink=Get-ColorBrush $item[5]
        $family=@('Segoe UI','Bahnschrift','Consolas')[$item[6]]
        $s=if($item[6] -eq 1){[FontStyle]::Bold}else{[FontStyle]::Regular}
        $font=[Font]::new($family,[single]$item[4],$s,[GraphicsUnit]::Pixel)
        $str=[string]$item[3]
        $box=$g.MeasureString($str,$font,[PointF]::Empty,$style)
        $state=$g.Save()
        $g.TranslateTransform($item[1],($item[2]-$font.Size*.97))
        $g.ScaleTransform(($item[7]/[Math]::Max(1.,$box.Width)),1)
        $g.DrawString($str,$font,$ink,[PointF]::Empty,$style)
        $g.Restore($state)
        $font.Dispose()
      }
      'rect' {
        $ink=Get-ColorBrush $item[5]
        $box=[RectangleF]::new($item[1],$item[2],$item[3],$item[4])
        if ($item[6] -gt 0){$p=[Pen]::new($ink,[single]$item[6]);$g.DrawRectangle($p,$box.X,$box.Y,$box.Width,$box.Height)}
        else {$g.FillRectangle($ink,$box)}
      }
      'line' {
        $ink=Get-ColorBrush $item[2]
        $p=[Pen]::new($ink,[single]$item[3])
        $g.DrawLines($p,(Get-StrokePath $item[1]))
      }
      'fill' {
        $ink=Get-ColorBrush $item[2]
        $g.FillPolygon($ink,(Get-StrokePath $item[1]))
      }
      'round' {
        $ink=Get-ColorBrush $item[4]
        $g.FillEllipse($ink,[single]($item[1]-$item[3]),[single]($item[2]-$item[3]),[single]($item[3]*2),[single]($item[3]*2))
      }
      'crop' { $g.DrawImage($map,[RectangleF]::new($item[1],$item[2],$item[3],$item[3]),[RectangleF]::new($item[4],$item[5],$item[6],$item[6]),[GraphicsUnit]::Pixel) }
      'map' { $g.DrawImage($map,[RectangleF]::new($item[1],$item[2],$item[3],$item[3])) }
      'gradient' {
        $pts=Get-StrokePath $item[1]
        $b1=Get-ColorBrush $item[2]
        $b2=Get-ColorBrush $item[3]
        $j=if ($item[4] -eq 1){1}else{3}
        $ink=[LinearGradientBrush]::new($pts[0],$pts[$j],$b1.Color,$b2.Color)
        $ink.WrapMode=[WrapMode]::TileFlipXY
        $g.FillPolygon($ink,$pts)
        $b1.Dispose();$b2.Dispose()
      }
    }
    if($null -ne $ink){$ink.Dispose()}
    if($null -ne $p){$p.Dispose()}
  }
  $g.Dispose()
  $dest=Join-Path (Resolve-Path '..').Path ("proof_"+$kind+".png")
  $render.Save($dest,[System.Drawing.Imaging.ImageFormat]::Png)
  $render.Dispose()
  Write-Output $kind
}
$map.Dispose()
