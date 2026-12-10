Set-Location "d:\Freelancing projects\flutter clinics\elajtech"
$output = flutter analyze
$errors = $output | Where-Object { $_ -match "^\s*error -" }
$warnings = $output | Where-Object { $_ -match "^\s*warning -" }
Write-Host "Errors found: $($errors.Count)"
$errors | ForEach-Object { Write-Host $_ }
Write-Host "Warnings found: $($warnings.Count)"
$warnings | ForEach-Object { Write-Host $_ }
