$text = [System.IO.File]::ReadAllText("functions\index.js", [System.Text.Encoding]::UTF8)
$lines = $text -split "`r?`n"
for ($i = 0; $i -lt $lines.Length; $i++) {
    if ($lines[$i] -match "يتصل|مكالمة|incoming_call") {
        Write-Host "$($i + 1): $($lines[$i].Trim())"
    }
}
