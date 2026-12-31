#!/usr/bin/env python3
"""Prépare les sons provisoires, sur le serveur (ffmpeg, Internet).
    python3 outils/sons/preparer.py outils/sons/choix.json <dossier de sortie> [évènement…]
choix.json : {"évènement": {"clips": [["dev", "12345"], …], "boucle": false, "duree_s": 3.0,
              "niveau_db": -18, "filtre": "asetrate=…"}} ; tout est facultatif sauf « clips ».
Chaque clip de FSD50K devient <évènement>_<n>.ogg : mono, silences coupés, niveau égal, sans
saturation ; une boucle se raccorde sur elle-même. Puis il est remesuré, et une ligne « À VOIR »
dit ce qui sort des bornes. Écrit aussi credits.tsv (fichier, titre, auteur, licence, page) et sons_provisoires.json, la
table du jeu (« jeu » : ses réglages). Un clip peut aussi être un fichier du dépôt (« assets/… »)."""
import builtins, datetime, json, os, re, subprocess, sys, time, urllib.error, urllib.request
ICI = os.path.dirname(os.path.abspath(__file__))
INFOS = os.path.join(ICI, "infos_fsd50k.json")   # titre, auteur, licence des clips utiles : une fois pour toutes
# Repérés pour le paquet 2 : leurs fiches sont gardées aussi, pour ne pas reprendre les grosses listes.
PAQUET_2 = ("434352 155833 201183 201182 260121 260122 260123 338964 213133 342129 4211 213036 213037 333900 275640 "
            "68687 245037 268884 215137 119914 154663 85603 48248 416859 416860 416861 416862 157890 59452 163276 "
            "163277 163278 163279 341178 323084 199953 96933 184483 141366").split()
B = "https://huggingface.co/datasets/Fhrozen/FSD50k/resolve/ccf1acaff12f3f4a4c10052dddafbb6d22152c9b/"
TAUX = 44100
DEBUT = "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.01"

def prendre(chemin):
    """Une prise après l'autre, jamais deux à la fois. Hugging Face est fait pour les programmes :
    on suit ses limites officielles (en-tête « ratelimit »), sans pause ajoutée (décidé le 30/12).
    Un refus (403, 429…) arrête tout."""
    c = os.path.join("fsd50k", chemin.replace("/", "_"))
    if not os.path.exists(c):
        os.makedirs("fsd50k", exist_ok=True)
        r = urllib.request.Request(B + chemin, headers={"User-Agent": "game-sound-fetch/1.0"})
        try:
            d = urllib.request.urlopen(r, timeout=100).read()
        except urllib.error.HTTPError as e:
            sys.exit(f"REFUS du site ({e.code}) pour {chemin} : arrêt complet, rien n'est contourné")
        open(c + ".x", "wb").write(d); os.rename(c + ".x", c)
        print(f"  pris : {chemin} ({len(d) // 1000} Ko)", flush=True)
    return c

JOURNAL = []   # le dossier de sortie : chaque ligne y est aussi écrite, avec l'heure, jamais effacée
def print(*a, **k):
    builtins.print(*a, **k)
    if JOURNAL:
        with open(os.path.join(JOURNAL[0], "journal.txt"), "a", encoding="utf8") as f:
            f.write(datetime.datetime.now().strftime("%d/%m %H:%M:%S ") + " ".join(str(x) for x in a) + "\n")


def ff(*a):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", *a], capture_output=True, text=True)
    if r.returncode: raise RuntimeError(r.stderr[-800:])
    return r.stderr

def duree(f):
    t = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", f],
                       capture_output=True, text=True, check=True).stdout.strip()
    if t not in ("", "N/A"):
        return float(t)
    h, m, x = re.findall(r"time=(\d+):(\d+):([\d.]+)", ff("-i", f, "-f", "null", "-"))[-1]   # en-tête sans durée : on lit tout
    return int(h) * 3600 + int(m) * 60 + float(x)

def mesurer(f):
    t = ff("-i", f, "-af", "volumedetect,silencedetect=n=-50dB:d=0.3", "-f", "null", "-")
    v = lambda m: float(re.search(m + r": (-?[\d.]+) dB", t)[1])
    vide = sum(float(x) for x in re.findall(r"silence_duration: ([\d.]+)", t))
    return duree(f), v("mean_volume"), v("max_volume"), vide

def boucler(wav, x):
    """Les x dernières secondes se fondent dans les x premières, qu'on retire : la fin rejoint
    le début sans claquement. (acrossfade de ffmpeg 7.1 rend ici un fichier vide.)"""
    import numpy as np, wave
    with wave.open(wav) as w:
        p = w.getparams(); a = np.frombuffer(w.readframes(p.nframes), dtype=np.int16).astype(np.float32)
    n = int(x * p.framerate)
    t = np.linspace(0, np.pi / 2, n, dtype=np.float32)
    raccord = a[-n:] * np.cos(t) + a[:n] * np.sin(t)   # puissance égale
    b = np.concatenate([a[n:-n], raccord])
    with wave.open(wav, "wb") as w:
        w.setparams(p); w.writeframes(np.clip(b, -32768, 32767).astype(np.int16).tobytes())


def fabriquer(source, sortie, f):
    brut = sortie + ".wav"
    chaine = [DEBUT, "areverse", DEBUT, "areverse", "highpass=f=35"] + ([f["filtre"]] if f.get("filtre") else [])
    if f.get("duree_s"): chaine.append("atrim=0:%g" % f["duree_s"])
    ff("-i", source, "-ac", "1", "-ar", str(TAUX), "-af", ",".join(chaine), brut)
    d = duree(brut)
    if f.get("boucle"):   # la fin se fond dans le début : aucun claquement au raccord
        boucler(brut, min(1.5, d / 4))
    else:
        ff("-i", brut, "-af", f"afade=t=in:d=0.003,afade=t=out:st={max(d - min(0.15, d / 4), 0):g}:d={min(0.15, d / 4):g}",
           sortie + ".b.wav"); os.replace(sortie + ".b.wav", brut)
    _, moyen, crete, _ = mesurer(brut)
    gain = min(float(f.get("niveau_db", -18)) - moyen, -1.5 - crete)   # jamais au-dessus de -1,5 dB
    ff("-i", brut, "-af", f"volume={gain:.2f}dB", "-c:a", "libvorbis", "-q:a", "3", sortie)
    os.remove(brut)

choix, dossier, seuls = json.load(open(sys.argv[1], encoding="utf8")), sys.argv[2], sys.argv[3:]
os.makedirs(dossier, exist_ok=True)
JOURNAL.append(dossier)
print("départ :", " ".join(sys.argv[1:]))
utiles = {"dev": set(PAQUET_2), "eval": set()}
for f in choix.values():
    for clip in f.get("clips", []):
        if isinstance(clip, list): utiles[clip[0]].add(clip[1])
infos = json.load(open(INFOS, encoding="utf8")) if os.path.exists(INFOS) else {}
connus = set(infos.get("dev", {})) | set(infos.get("eval", {}))
if not utiles["dev"] | utiles["eval"] <= connus:
    # un clip nouveau : les grandes listes (déjà prises, elles sont gardées), dont on ne garde que les clips utiles
    infos = {}
    cherches = utiles["dev"] | utiles["eval"]   # un clip noté « dev » peut être dans « eval » : on regarde les deux
    for p in ("dev", "eval"):
        tout = json.load(open(prendre(f"metadata/{p}_clips_info_FSD50K.json"), encoding="utf8"))
        infos[p] = {k: {c: tout[k][c] for c in ("title", "uploader", "license")} for k in sorted(cherches, key=int) if k in tout}
    json.dump(infos, open(os.path.join(dossier, "infos_fsd50k.json"), "w", encoding="utf8"), ensure_ascii=False, indent=1)
table = {}
credits = open(os.path.join(dossier, "credits.tsv"), "w", encoding="utf8")
total = 0
def ecrire_table():
    json.dump({"_lisez_moi": LISEZ_MOI, "evenements": table},
              open(os.path.join(dossier, "sons_provisoires.json"), "w", encoding="utf8"), ensure_ascii=False, indent="\t")
LISEZ_MOI = ("Les sons provisoires (système « sons_provisoires », carte d'essai et grand siège). Même forme que sons.json. "
             "Ils remplissent les emplacements vides ; un évènement de sons.json n'est remplacé que si le provisoire porte « remplace » "
             "(il revient quand le système s'éteint). Pour mettre le vrai son : "
             "déposer un fichier du même nom dans assets/sons/provisoires/. Écrit par outils/sons/preparer.py.")
for nom in (seuls or list(choix)):   # dans l'ordre demandé
    f = choix[nom]
    if nom.startswith("_"): continue
    faits = []
    for n, clip in enumerate(f["clips"], 1):
        if isinstance(clip, str):
            i, licence, source, page = {"title": os.path.basename(clip), "uploader": "déjà dans le dépôt"}, "voir CREDITS.md", clip, clip
        else:
            numero = clip[1]
            part = "dev" if numero in infos.get("dev", {}) else "eval"
            if numero not in infos.get(part, {}):
                print(f"{nom}_{n}.ogg  À VOIR : clip {numero} absent de FSD50K"); continue
            i = infos[part][numero]; licence = i["license"]
            source, page = f"clips/{part}/{numero}.wav", f"https://freesound.org/s/{numero}/"
        if isinstance(clip, list) and not ("zero" in licence or "publicdomain" in licence or "/by/" in licence or "/by-nc/" in licence):
            print(f"{nom}_{n}.ogg  écarté : licence refusée, {licence}"); continue
        sortie = os.path.join(dossier, f"{nom}_{n}.ogg")
        try:
            fabriquer(source if isinstance(clip, str) else prendre(source), sortie, f)
            d, moyen, crete, vide = mesurer(sortie)
        except (RuntimeError, ValueError, IndexError) as e:
            print(f"{nom}_{n}.ogg  À VOIR : ffmpeg a échoué : {str(e)[-300:]}"); continue
        total += os.path.getsize(sortie)
        voir = [m for m, faux in (("très court", d < 0.08), ("faible", moyen < -38), ("sature", crete > -0.3), ("surtout du silence", vide > d / 2)) if faux]
        print(f"{nom}_{n}.ogg  {d:.2f} s  moyen {moyen:.1f}  crête {crete:.1f}  vide {vide:.1f} s  {'À VOIR : ' + ', '.join(voir) if voir else 'bon'}  « {i['title']} »")
        credits.write("\t".join([f"{nom}_{n}.ogg", " ".join(i["title"].split()), i["uploader"], licence, page]) + "\n")
        credits.flush(); faits.append(f"res://assets/sons/provisoires/{nom}_{n}.ogg")
    if faits:
        table[nom] = {"fichiers": faits, "provisoire": True, **f["jeu"]}
        ecrire_table()
print("total %.1f Mo" % (total / 1e6))
ecrire_table()
