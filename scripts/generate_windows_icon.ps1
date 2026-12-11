$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class QuickTranslateNative { [DllImport("user32.dll", SetLastError=true)] public static extern bool DestroyIcon(IntPtr hIcon); }
"@
$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root "Assets\AppIcon-source.jpg"
$targetDir = Join-Path $root "Windows\QuickTranslate.Windows\Assets"
$target = Join-Path $targetDir "AppIcon.ico"
New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
$image = [System.Drawing.Image]::FromFile($source)
try {
  $bitmap = New-Object System.Drawing.Bitmap 256,256
  try {
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
      $graphics.Clear([System.Drawing.Color]::FromArgb(24,25,27))
      $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $scale = [Math]::Min(256.0 / $image.Width, 256.0 / $image.Height)
      $width = [int][Math]::Round($image.Width * $scale)
      $height = [int][Math]::Round($image.Height * $scale)
      $graphics.DrawImage($image, [int]((256-$width)/2), [int]((256-$height)/2), $width, $height)
    } finally { $graphics.Dispose() }
    $handle = $bitmap.GetHicon()
    try {
      $icon = [System.Drawing.Icon]::FromHandle($handle)
      $stream = [System.IO.File]::Create($target)
      try { $icon.Save($stream) } finally { $stream.Dispose() }
    } finally { [QuickTranslateNative]::DestroyIcon($handle) | Out-Null }
  } finally { $bitmap.Dispose() }
} finally { $image.Dispose() }
Write-Host "Generated Windows icon: $target"
