#!/usr/bin/env -S python3 -I
"""controler_archive.py : cherche dans tous les octets des archives d'une partie ce qui ne doit pas y être (essai_reel.sh).
  controler_archive.py <cas> <captures attendues> <mot attendu dans les messages> <compte> <machine> <dossier personnel> <compte du serveur> <machine du serveur> <archive.zip…>"""
import os, re, sys, unicodedata, zipfile

nom, captures, mot, compte, machine, maison, moi, ici, *zips = sys.argv[1:]
dedans = {}
for c in zips:
    with zipfile.ZipFile(c) as z:
        for n in z.namelist():
            if not n.endswith("/"):
                dedans[os.path.basename(c) + ":" + n] = z.read(n)
interdits = {compte, unicodedata.normalize("NFD", compte), "Müller", "Muller", "lodie", machine, maison, os.path.basename(maison), "secret de l onglet deux"}
# Le vrai compte du serveur n'est pas celui du joueur d'essai : s'il s'appelle « jeu », c'est un mot de nos textes.
entiers = {m for m in (moi, ici) if len(m) >= 3 and m != "jeu"}
restes = []
for n, octets in dedans.items():
    texte = (n + "\n" + octets.decode("utf-8", "replace")).lower()
    restes += [(n, m) for m in interdits if m and (m.lower() in texte or m.lower().encode() in octets.lower())]
    if not n.endswith(".jpg"):
        restes += [(n, "(compte ou machine du serveur)") for m in entiers if re.search(r"(?<![A-Za-z0-9])" + re.escape(m.lower()) + r"(?![A-Za-z0-9])", texte)]
images = [n for n in dedans if ":captures/" in n]
textes = "".join(o.decode() for n, o in dedans.items() if n.endswith(":messages.txt"))
ok = not restes and len(images) == int(captures) and mot in textes and all(os.path.getsize(c) <= 9e6 for c in zips)
print("[essai réel]", "OK" if ok else "ECHEC", f"{nom} : {len(restes)} reste(s) {restes[:3]}, {len(images)} capture(s) sur {captures}, message attendu {'là' if mot in textes else 'ABSENT'},",
      " + ".join(f"{os.path.getsize(c) / 1e6:.2f} Mo" for c in zips), "|", ", ".join(sorted({n.split(':', 1)[1] for n in dedans if ':captures/' not in n})))
sys.exit(not ok)
