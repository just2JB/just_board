# 새 버전 내보내기: 윈도우 + 폰 릴리스 빌드를 Supabase 저장소(app-updates)에 올린다.
# 노트북 앱과 폰 앱은 다음에 켤 때 이걸 받아서 스스로 바꾼다 (lib/app/updater.dart).
#
# 쓰는 법 (main을 pull 한 다음):  powershell -ExecutionPolicy Bypass -File release.ps1
#   -SkipWindows / -SkipAndroid 로 하나만 올릴 수 있다.
#
# 필요한 것 (둘 다 git 제외):
#   env.local.json      앱 키 (build.bat과 같은 파일)
#   release.local.json  {"SUPABASE_SERVICE_ROLE_KEY": "..."}  Supabase > Project Settings > API Keys 의 service_role 키.
#                       올리기에만 쓰고 앱에는 넣지 않는다.
# 버전 번호는 git 커밋 수라서 main에서 돌리면 항상 올라간다.
param([switch]$SkipWindows, [switch]$SkipAndroid)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$cfg = Get-Content env.local.json -Raw | ConvertFrom-Json
$secret = (Get-Content release.local.json -Raw | ConvertFrom-Json).SUPABASE_SERVICE_ROLE_KEY
if (-not $secret) { throw 'release.local.json에 SUPABASE_SERVICE_ROLE_KEY가 없어.' }
$build = [int](git rev-list --count HEAD)
$commit = (git rev-parse --short HEAD).Trim()
$storage = "$($cfg.SUPABASE_URL)/storage/v1"
$auth = @{ Authorization = "Bearer $secret"; apikey = $secret }
$defines = @('--dart-define-from-file=env.local.json', "--dart-define=APP_BUILD=$build", "--build-number=$build")
Write-Host "버전 $build ($commit)"

# 저장소가 없으면 만든다 (비공개). 읽기 권한은 supabase/migrations/0002_app_updates.sql
try {
  Invoke-RestMethod -Method Post -Uri "$storage/bucket" -Headers $auth -ContentType 'application/json' `
    -Body '{"id":"app-updates","name":"app-updates","public":false}' | Out-Null
} catch {}

function Upload([string]$path, [string]$name, [string]$type) {
  $h = $auth + @{ 'x-upsert' = 'true'; 'cache-control' = 'no-cache' }
  Invoke-RestMethod -Method Post -Uri "$storage/object/app-updates/$name" -Headers $h -ContentType $type -InFile $path | Out-Null
  Write-Host "  올림: $name"
}

# 지난 버전 파일은 새 latest.json을 올린 뒤에 지운다
$old = $null
try {
  $old = Invoke-RestMethod -Uri "$storage/object/authenticated/app-updates/latest.json" -Headers $auth
} catch {}
$manifest = [ordered]@{ build = $build; commit = $commit }
if ($old) {
  # 하나만 올릴 때 다른 쪽은 지난 파일을 그대로 가리킨다
  if ($SkipWindows -and $old.windows) { $manifest.windows = $old.windows }
  if ($SkipAndroid -and $old.android) { $manifest.android = $old.android }
}

$exe = Join-Path $PSScriptRoot 'build\windows\x64\runner\Release\just_board.exe'
$wasRunning = $false
if (-not $SkipWindows) {
  # 빌드 폴더의 exe가 켜져 있으면 덮어쓰지 못해서 끈다
  $p = Get-Process just_board -ErrorAction SilentlyContinue
  if ($p) { $wasRunning = $true; $p | Stop-Process -Force; Start-Sleep -Seconds 1 }
  flutter build windows --release @defines
  if ($LASTEXITCODE) { throw '윈도우 빌드 실패' }
  $zip = Join-Path $env:TEMP "just_board-windows-$build.zip"
  if (Test-Path $zip) { Remove-Item $zip }
  Compress-Archive -Path (Join-Path (Split-Path $exe) '*') -DestinationPath $zip
  Upload $zip "windows-$build.zip" 'application/zip'
  $manifest.windows = "windows-$build.zip"
}

if (-not $SkipAndroid) {
  # 갤럭시 A54는 arm64. 지금 폰에 깔린 앱과 같은 키(노트북 debug 키)로 서명된다.
  flutter build apk --release --split-per-abi @defines
  if ($LASTEXITCODE) { throw '폰 빌드 실패' }
  Upload 'build\app\outputs\flutter-apk\app-arm64-v8a-release.apk' "android-$build.apk" 'application/vnd.android.package-archive'
  $manifest.android = "android-$build.apk"
}

$json = Join-Path $env:TEMP 'just_board-latest.json'
[IO.File]::WriteAllText($json, ($manifest | ConvertTo-Json))
Upload $json 'latest.json' 'application/json'

if ($old) {
  $stale = @($old.windows, $old.android) | Where-Object { $_ -and ($_ -ne $manifest.windows) -and ($_ -ne $manifest.android) }
  if ($stale) {
    Invoke-RestMethod -Method Delete -Uri "$storage/object/app-updates" -Headers $auth -ContentType 'application/json' `
      -Body (@{ prefixes = @($stale) } | ConvertTo-Json) | Out-Null
  }
}

if ($wasRunning) { Start-Process $exe }
Write-Host "끝: 버전 $build. 앱을 다시 켜면 새 버전으로 바뀐다."
