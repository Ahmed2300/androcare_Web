$sourceLib = (Get-Item "lib").FullName
$destLib = (Get-Item "..\elajtech\lib").FullName
$sourceTest = (Get-Item "test").FullName
$destTest = (Get-Item "..\elajtech\test").FullName

Write-Host "Syncing lib/ to elajtech/lib/..."
robocopy $sourceLib $destLib /MIR /R:2 /W:1 /NP /NDL /NFL

Write-Host "Syncing test/ to elajtech/test/..."
robocopy $sourceTest $destTest /MIR /R:2 /W:1 /NP /NDL /NFL

Write-Host "Sync complete!"
