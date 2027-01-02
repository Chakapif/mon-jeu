"""Copie un ou plusieurs paquets de la galerie (quatre vues + fiche_objaverse.json par modèle) dans sortie/<sujet>/<modèle>/.
Images et fiches seulement : aucun modèle n'est pris avant le choix dans la galerie."""
import json, os, shutil, sys, time

*srcs, dst = sys.argv[1:]
n = 0
journal = []
for src, sujet in sorted((s, x) for s in srcs for x in os.listdir(s)):
    ds = os.path.join(src, sujet)
    if not os.path.isdir(ds):
        continue
    for modele in sorted(os.listdir(ds)):
        dm = os.path.join(ds, modele)
        fiche = json.load(open(os.path.join(dm, "fiche_objaverse.json")))
        vues = sorted(f for f in os.listdir(dm) if f.startswith("vue_") and f.endswith((".jpg", ".png")))
        if len(vues) != 4:
            journal.append("%s ECART %s/%s : %d vues" % (time.strftime("%H:%M:%S"), sujet, modele, len(vues)))
            continue
        cible = os.path.join(dst, sujet, modele)
        shutil.copytree(dm, cible, dirs_exist_ok=True, ignore=shutil.ignore_patterns("*.import"))
        n += 1
        journal.append("%s COPIE %s/%s — %s — %s — %s — %d tri — %d gestes" % (
            time.strftime("%H:%M:%S"), sujet, modele, fiche["nom"], fiche["auteur"], fiche["licence"],
            fiche["triangles"], fiche["gestes"]))
journal.append("%s TOTAL %d modèles" % (time.strftime("%H:%M:%S"), n))
os.makedirs(dst, exist_ok=True)
open(os.path.join(dst, "journal.txt"), "w").write("\n".join(journal) + "\n")
print("\n".join(journal))
