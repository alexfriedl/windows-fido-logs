@echo off
rem Startet das Skript ohne Execution-Policy-Sperre
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0collect-fido-logs.ps1" %*
