Set-Location "d:\Freelancing projects\flutter clinics\elajtech"
Write-Host "Current Directory: $(Get-Location)"
Write-Host "Running flutter build apk --debug..."
flutter build apk --debug
Write-Host "Build finished with exit code: $LASTEXITCODE"
