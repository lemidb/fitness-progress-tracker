# Draws the Google Play screenshots, then removes their alpha channel, which Play refuses.
$ErrorActionPreference = 'Stop'
Set-Location "$PSScriptRoot\.."
flutter test --no-pub --update-goldens tool/store_screenshots.dart
if ($LASTEXITCODE) { exit $LASTEXITCODE }
Add-Type -AssemblyName System.Drawing
Get-ChildItem (Resolve-Path '..\store\screenshots') -Filter *.png | ForEach-Object {
    $source = [Drawing.Image]::FromFile($_.FullName)
    $copy = New-Object Drawing.Bitmap($source.Width, $source.Height, [Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $canvas = [Drawing.Graphics]::FromImage($copy)
    $canvas.DrawImage($source, 0, 0, $source.Width, $source.Height)
    $canvas.Dispose(); $source.Dispose()
    $copy.Save($_.FullName, [Drawing.Imaging.ImageFormat]::Png)
    $copy.Dispose()
}
