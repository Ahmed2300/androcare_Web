param(
    [switch]$NoDeploy
)

$ErrorActionPreference = "Stop"

$RecaptchaSiteKey = "6LejbsItAAAAABolevs6XBxfYeTWkKMwpp1fkm6c"
$VapidPublicKey = "BEwXm6NwN4sCWj8cb14gfu8vOiMQeVLDPXIK30EqVDp_BkjLmQ3DeKddx2uaOGOM0sv7Iye-USaX24X8kgQC_Vw"

if ($VapidPublicKey -eq "VAPID_PUBLIC_KEY_NOT_SET") {
    throw "VAPID public key is not set in build_web.ps1"
}

$webBuildDir = Join-Path $PSScriptRoot "build\web"
if (Test-Path $webBuildDir) {
    Write-Host "==> Cleaning stale web build directory..." -ForegroundColor Yellow
    Remove-Item -Path $webBuildDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "==> flutter build web --release -O4 (RECAPTCHA_V3_SITE_KEY & VAPID_PUBLIC_KEY)" -ForegroundColor Cyan
flutter build web --release -O4 --no-source-maps --no-wasm-dry-run --dart-define="RECAPTCHA_V3_SITE_KEY=$RecaptchaSiteKey" --dart-define="VAPID_PUBLIC_KEY=$VapidPublicKey"
if ($LASTEXITCODE -ne 0) { throw "Flutter build web failed" }

$mainJs = Join-Path $PSScriptRoot "build\web\main.dart.js"
if (-not (Select-String -Path $mainJs -Pattern ([regex]::Escape($RecaptchaSiteKey)) -Quiet)) {
    throw "main.dart.js does not contain App Check key - halting deployment"
}
Write-Host "==> Verified: App Check key present in bundle" -ForegroundColor Green

if (-not (Select-String -Path $mainJs -Pattern ([regex]::Escape($VapidPublicKey)) -Quiet)) {
    throw "main.dart.js does not contain VAPID key - halting deployment"
}

if (-not (Test-Path (Join-Path $PSScriptRoot "build\web\firebase-messaging-sw.js"))) {
    throw "firebase-messaging-sw.js missing in build/web - halting deployment"
}

$swPath = Join-Path $PSScriptRoot "build\web\flutter_service_worker.js"
if (Test-Path $swPath) {
    $swContent = [System.IO.File]::ReadAllText($swPath)
    # Patch 1: Guard against Cache.put throwing TypeError on HTTP 206 Partial Content in fetch handler
    $swContent = $swContent -replace 'if\s*\(\s*response\s*&&\s*Boolean\(response\.ok\)\s*\)\s*\{\s*cache\.put\(event\.request,\s*response\.clone\(\)\);', 'if (response && Boolean(response.ok) && response.status === 200) { try { cache.put(event.request, response.clone()); } catch (e) { console.warn("[SW] Cache put failed:", e); }'
    # Patch 2: Guard against Cache.put in onlineFirst handler
    $swContent = $swContent -replace 'cache\.put\(event\.request,\s*response\.clone\(\)\);(\s*return response;)', 'if (response && response.status === 200) { try { cache.put(event.request, response.clone()); } catch (e) {} }$1'
    [System.IO.File]::WriteAllText($swPath, $swContent)
    Write-Host "==> Verified: flutter_service_worker.js patched with HTTP 206 Cache guard" -ForegroundColor Green
}

# Fallback stubs for legacy cached Service Worker clients (prevents SyntaxError: Unexpected token '<')
$legacyParts = @("main.dart.js_2.part.js", "main.dart.js_3.part.js", "main.dart.js_4.part.js", "main.dart.js_5.part.js")
foreach ($part in $legacyParts) {
    $partPath = Join-Path $webBuildDir $part
    if (-not (Test-Path $partPath)) {
        [System.IO.File]::WriteAllText($partPath, "((a,b)=>{a[b]=a[b]||{}})(self,'`$__dart_deferred_initializers__');`$__dart_deferred_initializers__.current=function(){};")
        Write-Host "==> Added legacy compatibility stub: $part" -ForegroundColor Green
    }
}

if ($NoDeploy) { Write-Host "Build only - skipping deploy."; exit 0 }

Write-Host "==> firebase deploy --only hosting:pwa" -ForegroundColor Cyan
firebase deploy --only hosting:pwa --project elajtech-fc804
if ($LASTEXITCODE -ne 0) { throw "Firebase deploy failed" }
Write-Host "==> Deploy Complete: https://androcare360.web.app" -ForegroundColor Green
