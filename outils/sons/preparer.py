#!/usr/bin/env python3
"""Prépare les sons provisoires, sur le serveur (ffmpeg, Internet).
    python3 outils/sons/preparer.py outils/sons/choix.json <dossier de sortie> [évènement…]
choix.json : {"évènement": {"clips": [["dev", "12345"], …], "boucle": false, "duree_s": 3.0,
              "niveau_db": -18, "filtre": "asetrate=…"}} ; tout est facultatif sauf « clips ».
Chaque clip de FSD50K devient <évènement>_<n>.ogg : mono, silences coupés, niveau égal, sans
saturation ; une boucle se raccorde sur elle-même. Puis il est remesuré, et une ligne « À VOIR »
dit ce qui sort des bornes. Écrit aussi credits.tsv (fichier, titre, auteur, licence, page) et sons_provisoires.json, la
table du jeu (« jeu » : ses réglages). Un clip peut aussi être un fichier du dépôt (« assets/… »)."""
import json, os, random, re, subprocess, sys, time, urllib.request
B = "https://huggingface.co/datasets/Fhrozen/FSD50k/resolve/ccf1acaff12f3f4a4c10052dddafbb6d22152c9b/"
TAUX = 44100
DEBUT = "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.01"

def prendre(chemin):
    c = os.path.join("fsd50k", chemin.replace("/", "_"))
    if not os.path.exists(c):
        os.makedirs("fsd50k", exist_ok=True)
        r = urllib.request.Request(B + chemin, headers={"User-Agent": "game-sound-fetch/1.0"})
        d = urllib.request.urlopen(r, timeout=100).read()
        time.sleep(random.uniform(1.0, 4.0))   # au rythme d'un visiteur, par égard pour le site
        open(c + ".x", "wb").write(d); os.rename(c + ".x", c)
    return c

def ff(*a):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", *a], capture_output=True, text=True)
    if r.returncode: sys.exit(r.stderr[-800:])
    return r.stderr

def duree(f):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", f],
                                capture_output=True, text=True, check=True).stdout)

def mesurer(f):
    t = ff("-i", f, "-af", "volumedetect,silencedetect=n=-50dB:d=0.3", "-f", "null", "-")
    v = lambda m: float(re.search(m + r": (-?[\d.]+) dB", t)[1])
    vide = sum(float(x) for x in re.findall(r"silence_duration: ([\d.]+)", t))
    return duree(f), v("mean_volume"), v("max_volume"), vide

def fabriquer(source, sortie, f):
    brut = sortie + ".wav"
    chaine = [DEBUT, "areverse", DEBUT, "areverse", "highpass=f=35"] + ([f["filtre"]] if f.get("filtre") else [])
    if f.get("duree_s"): chaine.append("atrim=0:%g" % f["duree_s"])
    ff("-i", source, "-ac", "1", "-ar", str(TAUX), "-af", ",".join(chaine), brut)
    d = duree(brut)
    if f.get("boucle"):   # la fin se fond dans le début : aucun claquement au raccord
        x = min(1.5, d / 4)
        g = (f"[0]asplit[a][b];[a]atrim={x:g}:{d:g},asetpts=PTS-STARTPTS[c];[b]atrim=0:{x:g},asetpts=PTS-STARTPTS[e];"
             f"[c][e]acrossfade=d={x:g}:c1=qsin:c2=qsin")
        ff("-i", brut, "-filter_complex", g, "-ar", str(TAUX), sortie + ".b.wav"); os.replace(sortie + ".b.wav", brut)
    else:
        ff("-i", brut, "-af", f"afade=t=in:d=0.003,afade=t=out:st={max(d - min(0.15, d / 4), 0):g}:d={min(0.15, d / 4):g}",
           sortie + ".b.wav"); os.replace(sortie + ".b.wav", brut)
    _, moyen, crete, _ = mesurer(brut)
    gain = min(float(f.get("niveau_db", -18)) - moyen, -1.5 - crete)   # jamais au-dessus de -1,5 dB
    ff("-i", brut, "-af", f"volume={gain:.2f}dB", "-c:a", "libvorbis", "-q:a", "3", sortie)
    os.remove(brut)

choix, dossier, seuls = json.load(open(sys.argv[1], encoding="utf8")), sys.argv[2], sys.argv[3:]
os.makedirs(dossier, exist_ok=True)
infos = {p: json.load(open(prendre(f"metadata/{p}_clips_info_FSD50K.json"), encoding="utf8")) for p in ("dev", "eval")}
table = {n: {"fichiers": [f"res://assets/sons/provisoires/{n}_{k}.ogg" for k in range(1, len(f["clips"]) + 1)], "provisoire": True, **f["jeu"]}
         for n, f in choix.items() if not n.startswith("_")}
credits = open(os.path.join(dossier, "credits.tsv"), "w", encoding="utf8")
total = 0
for nom, f in choix.items():
    if nom.startswith("_") or seuls and nom not in seuls: continue
    for n, clip in enumerate(f["clips"], 1):
        if isinstance(clip, str):
            i, licence, source, page = {"title": os.path.basename(clip), "uploader": "déjà dans le dépôt"}, "voir CREDITS.md", clip, clip
        else:
            part, numero = clip
            i = infos[part][numero]; licence = i["license"]
            source, page = f"clips/{part}/{numero}.wav", f"https://freesound.org/s/{numero}/"
        if isinstance(clip, list) and not ("zero" in licence or "publicdomain" in licence or "/by/" in licence or "/by-nc/" in licence):
            sys.exit(f"{nom} : licence refusée, {licence}")
        sortie = os.path.join(dossier, f"{nom}_{n}.ogg")
        fabriquer(source if isinstance(clip, str) else prendre(source), sortie, f)
        d, moyen, crete, vide = mesurer(sortie); total += os.path.getsize(sortie)
        voir = [m for m, faux in (("très court", d < 0.08), ("faible", moyen < -38), ("sature", crete > -0.3), ("surtout du silence", vide > d / 2)) if faux]
        print(f"{nom}_{n}.ogg  {d:.2f} s  moyen {moyen:.1f}  crête {crete:.1f}  vide {vide:.1f} s  {'À VOIR : ' + ', '.join(voir) if voir else 'bon'}  « {i['title']} »")
        credits.write("\t".join([f"{nom}_{n}.ogg", " ".join(i["title"].split()), i["uploader"], licence, page]) + "\n")
print("total %.1f Mo" % (total / 1e6))
json.dump({"_lisez_moi": "Les sons provisoires (système « sons_provisoires », carte d'essai et grand siège). Même forme que sons.json. Ils remplissent les emplacements vides, sans jamais remplacer un évènement de sons.json. Pour mettre le vrai son : déposer un fichier du même nom dans assets/sons/provisoires/. Écrit par outils/sons/preparer.py.", "evenements": table},
          open(os.path.join(dossier, "sons_provisoires.json"), "w", encoding="utf8"), ensure_ascii=False, indent="\t")
