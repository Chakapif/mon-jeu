"""Serveur, après un essai --verbose : ce que la scène charge (garder.txt) et l'archive de ce que le PC n'a pas."""
import re, os, tarfile, hashlib
H = lambda p: hashlib.md5(open(p, "rb").read()).hexdigest()[:12]
la = set(open("outils/film_demo/tmp_la.txt").read().split("\n")); git = set(open("outils/film_demo/tmp_git.txt").read().split("\n"))
vus = set()
for l in open("verb.txt", errors="replace"):
    if "Loading resource: " in l:
        for p in re.split(r" remapped: ", l.split("Loading resource: ", 1)[1].strip()):
            if p.startswith("res://"): vus.add(p[6:].split("::")[0])
garder, prendre = set(), set()
for v in vus:
    if os.path.isfile(v) and not v.startswith(".godot/"): garder.add(v)
    if os.path.isfile(v + ".import"):
        garder.add(v + ".import")
        for d in re.findall(r'"res://(\.godot/imported/[^"]+)"', open(v + ".import").read()):
            m = re.sub(r"(-[0-9a-f]{32})\..*$", r"\1.md5", d); ici = os.path.isfile(m) and (m[16:] + " " + H(m)) in la
            for x in (d, m):
                if os.path.isfile(x):
                    garder.add(x)
                    if not ici: prendre.add(x)
connus = {re.sub(r"(-[0-9a-f]{32})\..*$", r"\1.md5", g) for g in garder}
for v in vus:  # chargés directement, sans .import cité
    if v.startswith(".godot/") and os.path.isfile(v) and re.sub(r"(-[0-9a-f]{32})\..*$", r"\1.md5", v) not in connus: garder.add(v); prendre.add(v)
prendre |= {g for g in garder if not g.startswith(".godot/") and g not in git}
prendre |= {".godot/" + f for f in os.listdir(".godot") if os.path.isfile(".godot/" + f)}
for d, _, fs in os.walk("."):
    if d.startswith(("./.godot", "./banque", "./assets")): continue
    prendre |= {os.path.join(d, f)[2:] for f in fs if f.endswith(".uid") and os.path.join(d, f)[2:] not in git}
# Une source importée n'a pas besoin d'être là : un fichier vide à son nom suffit (le PC le fait).
prendre = {p for p in prendre if not (os.path.isfile(p + ".import"))}
open("garder.txt", "w").write("\n".join(sorted(garder)) + "\n")
with tarfile.open("manque.tar.gz", "w:gz", compresslevel=5) as t:
    for p in sorted(prendre | {"garder.txt"}): t.add(p)
mo = lambda s: sum(os.path.getsize(x) for x in s) >> 20
print("MANQUE : gardés", len(garder), "dont importés", mo(x for x in garder if x.startswith(".godot")), "Mo ; à prendre", len(prendre), ":", mo(prendre), "Mo, archive", os.path.getsize("manque.tar.gz") >> 20, "Mo")
