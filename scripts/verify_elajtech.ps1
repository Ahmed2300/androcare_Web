Set-Location "d:\Freelancing projects\flutter clinics\elajtech"
Write-Host "Current Directory: $(Get-Location)"
Write-Host "Running flutter analyze..."
flutter analyze
Write-Host "Exit Code: $LASTEXITCODE"
