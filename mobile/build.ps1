# Builds the signed Android app: mobile\build\TouchingSounds-<version>.apk
#   powershell -ExecutionPolicy Bypass -File mobile\build.ps1 [-Out <folder to copy it to>]
# Needs mobile\app.properties (see app.properties.example) and the signing key outside the repo.
param([string]$Out = '')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

if (-not (Test-Path 'app.properties')) { throw 'mobile\app.properties is missing: copy app.properties.example and fill it in.' }
$own = ConvertFrom-StringData ((Get-Content 'app.properties' | Where-Object { $_ -notmatch '^\s*#' }) -join "`n")
if (-not (Test-Path "$HOME\.android-keys\touchingsounds-key.properties")) { throw 'The signing key is missing. An app signed with another key cannot update the installed one.' }

$version = [regex]::Match((Get-Content '..\app\version.py' -Raw), 'VERSION = "(\d+)\.(\d+)\.(\d+)"')
if (-not $version.Success) { throw 'No version found in app\version.py' }
$v = $version.Groups; $name = "$($v[1]).$($v[2]).$($v[3])"
$code = [int]$v[1].Value * 1000000 + [int]$v[2].Value * 100 + [int]$v[3].Value      # 1.15.0 -> 1001500

function Invoke-Flutter { & flutter @args; if ($LASTEXITCODE -ne 0) { throw "flutter $($args[0]) failed" } }
Invoke-Flutter pub get --enforce-lockfile
Invoke-Flutter analyze --no-pub
Invoke-Flutter test --no-pub
Invoke-Flutter build apk --release --no-pub --target-platform 'android-arm,android-arm64' `
    --build-name $name --build-number $code "--dart-define=TS_SERVER=$($own.server)" "--dart-define=TS_VERSION=$name"

$apk = "build\TouchingSounds-$name.apk"
Copy-Item 'build\app\outputs\flutter-apk\app-release.apk' $apk -Force
$tools = Get-ChildItem "$env:LOCALAPPDATA\Android\Sdk\build-tools" | Sort-Object { [version]($_.Name -replace '[^\d.].*') } | Select-Object -Last 1
& "$($tools.FullName)\apksigner.bat" verify $apk
if ($LASTEXITCODE -ne 0) { throw 'The APK is not signed properly.' }
if ($Out) { Copy-Item $apk $Out -Force }
Write-Host "Done: $apk ($name, $code)"
