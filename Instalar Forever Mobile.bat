@echo off
title Instalar Forever Mobile
if not exist "%~dp0Companion\Instalar.ps1" (
  echo.
  echo   Falta la carpeta Companion junto a este archivo.
  echo.
  echo   Seguramente lo has abierto desde dentro del zip sin descomprimirlo.
  echo   Haz clic derecho en el zip, elige "Extraer todo..." y abre este archivo
  echo   desde la carpeta que se crea.
  echo.
  pause
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Companion\Instalar.ps1"
pause
