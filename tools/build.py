#!/usr/bin/env python3
"""Prepara una versión de Forever Mobile para publicar.

Crea en dist/:
  ForeverMobile-Addon.zip       -> el addon (también es el que se sube a CurseForge)
  ForeverMobile-Companion.zip   -> el Companion (lo usa la actualización automática)
  ForeverMobile-Instalador.zip  -> addon + Companion + "Instalar Forever Mobile.bat" (para la gente)
  manifest.json                 -> versiones y huellas SHA-256 que comprueba el Companion

Uso:  python tools/build.py
También escribe update/manifest.json: al subirlo a GitHub (git push), los Companion se actualizan solos.
Las releases son opcionales.
"""
import hashlib, json, os, re, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "addon", "ForeverMobile")
COMP = os.path.join(ROOT, "companion")
DIST = os.path.join(ROOT, "dist")
BANNED = (".bat", ".ps1", ".vbs", ".exe", ".cmd", ".sh")   # CurseForge no acepta ejecutables

def addon_version():
    toc = open(os.path.join(ADDON, "ForeverMobile.toc"), encoding="utf-8").read()
    return re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)

def add_dir(z, folder, arcbase, check_banned=False):
    for root, _, files in os.walk(folder):
        for f in sorted(files):
            if check_banned and f.lower().endswith(BANNED):
                raise SystemExit("El addon no puede llevar " + f + " (CurseForge lo rechazaría)")
            if f in ("config.json", "companion.log"):
                continue
            full = os.path.join(root, f)
            arc = os.path.join(arcbase, os.path.relpath(full, folder)).replace(os.sep, "/")
            mode = zipfile.ZIP_STORED if f.endswith(".ogg") else zipfile.ZIP_DEFLATED
            z.write(full, arc, compress_type=mode)

def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

def check_chinese_font():
    """La letra china del addon solo lleva los caracteres usados: si falta alguno, hay que regenerarla."""
    try:
        from fontTools.ttLib import TTFont
    except ImportError:
        return
    cmap = TTFont(os.path.join(ADDON, "fuentes", "chino.ttf")).getBestCmap()
    txt = open(os.path.join(ADDON, "Locales", "zh.lua"), encoding="utf-8").read()
    missing = sorted(set(c for c in txt if ord(c) > 0x2e80 and ord(c) not in cmap))
    if missing:
        raise SystemExit("Faltan caracteres en fuentes/chino.ttf: ejecuta python tools/fuentes.py (" + "".join(missing[:20]) + ")")

def main():
    check_chinese_font()
    os.makedirs(DIST, exist_ok=True)
    av = addon_version()
    cv = open(os.path.join(COMP, "version.txt"), encoding="utf-8").read().strip()
    out = {}
    p = os.path.join(DIST, "ForeverMobile-Addon.zip")
    with zipfile.ZipFile(p, "w", zipfile.ZIP_DEFLATED) as z:
        add_dir(z, ADDON, "ForeverMobile", check_banned=True)
    out["ForeverMobile-Addon.zip"] = p
    p = os.path.join(DIST, "ForeverMobile-Companion.zip")
    with zipfile.ZipFile(p, "w", zipfile.ZIP_DEFLATED) as z:
        add_dir(z, COMP, "")
    out["ForeverMobile-Companion.zip"] = p
    p = os.path.join(DIST, "ForeverMobile-Instalador.zip")
    with zipfile.ZipFile(p, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(os.path.join(ROOT, "Instalar Forever Mobile.bat"), "Instalar Forever Mobile.bat")
        add_dir(z, COMP, "Companion")
        add_dir(z, ADDON, "ForeverMobile")
    out["ForeverMobile-Instalador.zip"] = p
    manifest = {"addon": av, "companion": cv,
                "sha256": {name: sha256(path) for name, path in out.items()}}
    with open(os.path.join(DIST, "manifest.json"), "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=2)
    # manifiesto del repositorio: el Companion se actualiza leyendo el código directamente (sin releases)
    files = {}
    for base, prefix in ((ADDON, "addon/ForeverMobile/"), (COMP, "companion/")):
        for root, _, fs in os.walk(base):
            for f in sorted(fs):
                if f in ("config.json", "companion.log"):
                    continue
                full = os.path.join(root, f)
                files[prefix + os.path.relpath(full, base).replace(os.sep, "/")] = sha256(full)
    os.makedirs(os.path.join(ROOT, "update"), exist_ok=True)
    with open(os.path.join(ROOT, "update", "manifest.json"), "w", encoding="utf-8") as fh:
        json.dump({"addon": av, "companion": cv, "files": files}, fh, indent=1, sort_keys=True)
    print("Addon", av, "· Companion", cv)
    for name, path in out.items():
        print(" ", name, os.path.getsize(path) // 1024, "KB")
    print("Etiqueta sugerida para la Release: v" + av)

if __name__ == "__main__":
    main()
