@echo off
REM One-shot backend runner for Windows — double-click or: scripts\run-backend.bat
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-backend.ps1"
pause
