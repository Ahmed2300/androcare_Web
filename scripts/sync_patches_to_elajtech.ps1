$source = "d:\Freelancing projects\flutter clinics\newProject"
$target = "d:\Freelancing projects\flutter clinics\elajtech"

$files = @(
    "functions\index.js",
    "web\firebase-messaging-sw.js",
    "lib\core\call\call_status_utils.dart",
    "test\core\call\call_status_utils_test.dart"
)

foreach ($f in $files) {
    $srcFile = Join-Path $source $f
    $dstFile = Join-Path $target $f
    $dstDir = Split-Path $dstFile -Parent
    if (!(Test-Path $dstDir)) {
        New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
    }
    Copy-Item -Path $srcFile -Destination $dstFile -Force
    Write-Host "Synced: $f"
}
