@echo off
rem SafeNav - atualiza as listas de bloqueio agora.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Instalar.ps1" -Listas
