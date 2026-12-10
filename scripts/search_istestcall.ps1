Get-ChildItem -Path lib -Recurse -Filter *.dart | Select-String -Pattern 'isTestCall' | ForEach-Object { "$($_.Path):$($_.LineNumber): $($_.Line.Trim())" }
