# exporter.py choix.json dossier_vues sortie "sujet:0,4,7" ... -> sortie/<sujet>/<modèle>/v0-3.jpg + fiche_objaverse.json
import sys, json, os, re
from PIL import Image
if os.path.isdir(sys.argv[1]):
    import glob
    choix = {os.path.basename(f)[:-5]: json.load(open(f)) for f in glob.glob(os.path.join(sys.argv[1], "*.json"))}
else:
    choix = json.load(open(sys.argv[1]))
vues = sys.argv[2]; out = sys.argv[3]
OU = json.load(open(os.environ["OU"])) if os.environ.get("OU") else {}
LICN = {"cc0": "CC0", "by": "CC-BY 4.0", "by-nc": "CC-BY-NC 4.0", "by-nc-sa": "CC-BY-NC-SA 4.0"}
n = 0
for arg in sys.argv[4:]:
    s, idx = arg.split(":"); sujet_src = s.split("=")[-1]; sujet = s.split("=")[0]
    for i in [int(x) for x in idx.split(",") if x]:
        a = choix[sujet_src][i]
        slug = re.sub(r"[^a-z0-9]+", "_", a["nom"].lower()).strip("_")[:40] or "modele"
        d = os.path.join(out, sujet, "%s_%s" % (slug, a["uid"][:8])); os.makedirs(d, exist_ok=True)
        for v in range(4):
            Image.open(os.path.join(vues, a["uid"], "v%d.png" % v)).convert("RGB").save(os.path.join(d, "vue_%d.jpg" % v), quality=86)
        fiche = dict(uid=a["uid"], nom=a["nom"], auteur=a["auteur"], compte=a["compte"], licence=LICN[a["lic"]],
                     triangles=a["tri"], gestes=a["anim"], likes=a["likes"], vues_sketchfab=a["vues"],
                     adresse="https://sketchfab.com/3d-models/" + a["uid"], tags=a["tags"][:15],
                     source_vues="rendus Cap3D (Hugging Face tiange/Cap3D, zip %03d)" % a["cap3d"]["z"],
                     sujet=sujet, ou_dans_le_jeu=OU.get(a["uid"][:8], OU.get(sujet, "")), scan=a.get("scan", False), choix="provisoire : retenu sur planche, à juger dans la galerie")
        json.dump(fiche, open(os.path.join(d, "fiche_objaverse.json"), "w"), ensure_ascii=False, indent=1)
        n += 1
        print(sujet, a["nom"], a["auteur"], fiche["licence"], a["tri"], a["anim"])
print("total", n)
