@echo off
rem env.local.json(키, git 제외)을 넣어서 릴리스 빌드. 없으면 예시 데이터로 빌드된다.
cd /d %~dp0
if exist env.local.json (
  flutter build windows --release --dart-define-from-file=env.local.json
) else (
  flutter build windows --release
)
