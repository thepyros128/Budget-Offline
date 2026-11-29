"""Ajustements Windows après `flutter create` : nom du programme, titre hébreu de la
fenêtre, informations du fichier (qui fixent aussi le dossier des données :
%APPDATA%\\Nihoul\\<nom>), taille de la fenêtre.
Nom : NihoulTaktzivOnline (version synchronisée) ou, avec WIN_NAME=NihoulTaktziv,
la version hors ligne (même nom que l'ancien logiciel, qu'elle remplace)."""
import os
import re
from pathlib import Path

root = Path(__file__).resolve().parent.parent
win = root / "windows"
NAME = os.environ.get("WIN_NAME", "NihoulTaktzivOnline")
TITLE = "\\u05e0\\u05d9\\u05d4\\u05d5\\u05dc \\u05ea\\u05e7\\u05e6\\u05d9\\u05d1"  # ניהול תקציב

cm = win / "CMakeLists.txt"
s = cm.read_text(encoding="utf-8")
s = re.sub(r'set\(BINARY_NAME "[^"]*"\)', f'set(BINARY_NAME "{NAME}")', s)
cm.write_text(s, encoding="utf-8")

main = win / "runner" / "main.cpp"
s = main.read_text(encoding="utf-8")
s = re.sub(r'window\.Create\(L"[^"]*"', lambda m: f'window.Create(L"{TITLE}"', s)
s = s.replace("Win32Window::Size size(1280, 720);", "Win32Window::Size size(1100, 820);")
main.write_text(s, encoding="utf-8")

rc = win / "runner" / "Runner.rc"
s = rc.read_text(encoding="utf-8", errors="replace")
for key, val in (("CompanyName", "Nihoul"), ("FileDescription", "Nihoul Taktziv"),
                 ("InternalName", NAME), ("OriginalFilename", NAME + ".exe"),
                 ("ProductName", NAME), ("LegalCopyright", "")):
    s = re.sub(rf'VALUE "{key}", "[^"]*"', lambda m, k=key, v=val: f'VALUE "{k}", "{v}"', s)
rc.write_text(s, encoding="utf-8")
print("windows modifié")
