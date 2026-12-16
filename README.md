# Forever Mobile

Un móvil dentro de **WoW Forever**: chats tipo WhatsApp, llamadas y videollamadas, cámara y galería,
LFL (conoce gente), WoWBank, Who?, WoWapop (precios de la subasta), música y más.
Disponible en español, English, Français, Deutsch, Русский y 中文.

*A phone inside WoW Forever: chats, voice and video calls, camera and gallery, LFL, bank viewer,
/who search, auction prices, music player. Available in 6 languages.*

## ☕ Invítame a un café

Forever Mobile es gratis. Si te gusta y quieres apoyar su desarrollo: **[paypal.me/xMysclaw](https://paypal.me/xMysclaw)**

## Descargar

- **Addon**: en CurseForge (busca *Forever Mobile*) o en [Releases](../../releases) → `ForeverMobile-Addon.zip`.
- **Todo en uno (Windows)**: en esta página pulsa el botón verde **Code → Download ZIP**, descomprímelo y
  abre `Instalar Forever Mobile.bat`. Instala el addon y **Forever Mobile Companion**.
  (También sirve `ForeverMobile-Instalador.zip` de [Releases](../../releases), si hay alguna.)

## Forever Mobile Companion

WoW no deja que un addon lea tus capturas ni se conecte a internet. El Companion es un pequeño
programa para Windows que:

- revela tus capturas para verlas en la galería del móvil y te deja usar imágenes propias;
- sincroniza las fotos reales de LFL;
- **se actualiza solo** (y también el addon, si no usas CurseForge), comprobando la huella SHA-256
  de cada archivo que descarga de este repositorio (`update/manifest.json`).

Se instala una sola vez. Para quitarlo: `%LOCALAPPDATA%\ForeverMobile\Desinstalar.bat`.

## Estructura

- `addon/ForeverMobile/` — el addon (Lua). Es lo que se sube a CurseForge.
- `companion/` — el Companion (PowerShell) y su instalador.
- `tools/build.py` — prepara una versión: crea los zips y `manifest.json` en `dist/`.

## Publicar una versión

1. Sube el número en `addon/ForeverMobile/ForeverMobile.toc` (y en `companion/version.txt` si cambió el Companion).
2. `python tools/build.py`
3. `git push` (con `update/manifest.json` incluido).
4. Sube `ForeverMobile-Addon.zip` a CurseForge.

Los Companion instalados (1.1.0 o más nuevos) ven el cambio en unas horas y se actualizan solos.
Las releases son opcionales: los Companion antiguos (1.0.x) solo miran ahí.

## Música incluida

- Alexander Nakarada — creatorchords.com — CC BY 4.0 (convertidas a OGG).
- OpenGameArt (RandomMind, vitalezzz, Joth, Doge, CodeManu, Bobjt) — CC0.
- La música de WoW se reproduce desde los archivos del propio juego; no se incluye.
