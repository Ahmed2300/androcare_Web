Add-Type -AssemblyName System.Drawing

$spalshPath = "assets\icons\spalsh.png"
if (Test-Path $spalshPath) {
    $img = [System.Drawing.Image]::FromFile($spalshPath)
    $targetWidth = 720
    $targetHeight = [int]($img.Height * ($targetWidth / $img.Width))
    
    $bmp = New-Object System.Drawing.Bitmap($targetWidth, $targetHeight)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.DrawImage($img, 0, 0, $targetWidth, $targetHeight)
    $g.Dispose()
    $img.Dispose()
    
    $tempPath = "assets\icons\spalsh_opt.png"
    $bmp.Save($tempPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    
    $optSize = (Get-Item $tempPath).Length
    Write-Host "Optimized size: $([math]::Round($optSize / 1KB, 1)) KB"
    
    Move-Item -Force $tempPath $spalshPath
    Write-Host "spalsh.png resized to 720p successfully!"
}
