#!/usr/bin/env python3
"""Voix provisoires des esprits du boss final : Supertonic 3 (Supertone Inc., modèle sous OpenRAIL-M),
puis un traitement (plus grave, écho de pierre, souffle, légère saturation). Voix de synthèse : à dire.
    python3 outils/voix/synthese.py <dossier du modèle> <dossier de sortie> <esprit> <erreur> [<esprit> <erreur>…]
Les phrases sont lues dans docs/conception/2026-12-27-phrases-esprits.md (trois indices par erreur).
Sortie : <dossier>/<esprit>/<erreur>_<1, 2, 3>.ogg, le nom que lit voix_esprits.gd.
Il faut onnxruntime et numpy (environnement à part, hors du dépôt) et ffmpeg.

Le calcul suit l'exemple officiel de Supertonic (py/helper.py, licence MIT, © Supertone Inc.),
réduit à ce qui sert ici : une phrase à la fois, sur le processeur."""
import builtins, datetime, json, os, re, subprocess, sys, unicodedata, wave
import numpy as np
import onnxruntime as ort

ICI = os.path.dirname(os.path.abspath(__file__))
PHRASES = os.path.join(ICI, "../../docs/conception/2026-12-27-phrases-esprits.md")
# Choix provisoire : une voix du modèle par esprit, et son traitement.
#   voix : style du modèle ; vitesse : 1 = normal ; grave : facteur de hauteur (< 1 : plus grave) ;
#   filtre : ffmpeg après la hauteur (écho de pierre, souffle, saturation légère).
PIERRE = "aecho=0.8:0.5:60|110|190:0.30|0.20|0.12"
SOUFFLE = "highpass=f=70,lowpass=f=7000"
SATURE = "asoftclip=type=tanh:threshold=0.7"
ESPRITS = json.load(open(os.path.join(ICI, "esprits.json"), encoding="utf8"))


def phrases():
    """{(esprit, erreur): [indice 1, 2, 3]} d'après les tableaux du document."""
    texte = open(PHRASES, encoding="utf8").read()
    tout, esprit = {}, None
    noms = {"Vent": "air", "Eau": "eau", "Feu": "feu", "Terre": "terre", "Foudre": "foudre"}
    for ligne in texte.splitlines():
        m = re.match(r"\*\*(Vent|Eau|Feu|Terre|Foudre)\b", ligne) or re.match(r"Aucun esprit acquis\. Tout est au \*\*(Vent|Eau|Feu|Terre|Foudre)", ligne)
        if m:
            esprit = noms[m[1]]
        c = [x.strip() for x in ligne.strip().strip("|").split("|")]
        if esprit and len(c) == 5 and "`" in c[0]:
            erreur = re.search(r"`([^`]+)`", c[0])[1]
            qui = esprit
            if "/" in erreur:   # plus loin, l'esprit est écrit devant : « eau/sable »
                qui, erreur = erreur.split("/")
            tout.setdefault((qui, erreur), c[2:5])
            if "★" in c[0]:
                ETOILES.add((qui, erreur))
    return tout


ETOILES = set()   # les erreurs marquées ★ : à faire d'abord


JOURNAL = []   # le dossier de sortie : chaque ligne y est aussi écrite, avec l'heure, jamais effacée
def print(*a, **k):
    builtins.print(*a, **k)
    if JOURNAL:
        with open(os.path.join(JOURNAL[0], "journal.txt"), "a", encoding="utf8") as f:
            f.write(datetime.datetime.now().strftime("%d/%m %H:%M:%S ") + " ".join(str(x) for x in a) + "\n")


class Synthese:
    def __init__(self, modele):
        o = os.path.join(modele, "onnx")
        self.cfg = json.load(open(os.path.join(o, "tts.json")))
        self.indexeur = json.load(open(os.path.join(o, "unicode_indexer.json")))
        s = lambda n: ort.InferenceSession(os.path.join(o, n + ".onnx"), providers=["CPUExecutionProvider"])
        self.dp, self.enc, self.est, self.voc = s("duration_predictor"), s("text_encoder"), s("vector_estimator"), s("vocoder")
        self.modele = modele
        self.taux = self.cfg["ae"]["sample_rate"]

    def style(self, nom):
        v = json.load(open(os.path.join(self.modele, "voice_styles", nom + ".json")))
        f = lambda k: np.array(v[k]["data"], dtype=np.float32).reshape(1, *v[k]["dims"][1:])
        return f("style_ttl"), f("style_dp")

    def texte(self, t, langue="fr"):
        t = unicodedata.normalize("NFKD", t)
        for a, b in {"–": "-", "—": "-", "’": "'", "‘": "'", "“": '"', "”": '"', "…": "..."}.items():
            t = t.replace(a, b)
        t = re.sub(r"\s+", " ", t).strip()
        if not re.search(r"[.!?;:,'\"]$", t):
            t += "."
        t = f"<{langue}>{t}</{langue}>"
        ids = np.array([[self.indexeur[ord(c)] for c in t]], dtype=np.int64)
        return ids, np.ones((1, 1, ids.shape[1]), dtype=np.float32)

    def dire(self, phrase, voix, vitesse=1.0, pas=10, graine=1):
        ttl, dp = self.style(voix)
        ids, masque = self.texte(phrase)
        duree = self.dp.run(None, {"text_ids": ids, "style_dp": dp, "text_mask": masque})[0] / (1.05 * vitesse)
        emb = self.enc.run(None, {"text_ids": ids, "style_ttl": ttl, "text_mask": masque})[0]
        morceau = self.cfg["ae"]["base_chunk_size"] * self.cfg["ttl"]["chunk_compress_factor"]
        longueur = int((duree[0] * self.taux + morceau - 1) // morceau)
        hasard = np.random.default_rng(graine)   # la même phrase redonne le même son
        x = hasard.standard_normal((1, self.cfg["ttl"]["latent_dim"] * self.cfg["ttl"]["chunk_compress_factor"], longueur)).astype(np.float32)
        masque_l = np.ones((1, 1, longueur), dtype=np.float32)
        total = np.array([pas], dtype=np.float32)
        for k in range(pas):
            x = self.est.run(None, {"noisy_latent": x, "text_emb": emb, "style_ttl": ttl, "text_mask": masque,
                                    "latent_mask": masque_l, "current_step": np.array([k], dtype=np.float32), "total_step": total})[0]
        son = self.voc.run(None, {"latent": x})[0][0]
        return son[: int(duree[0] * self.taux)]


def ecrire_wav(chemin, son, taux):
    with wave.open(chemin, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(taux)
        w.writeframes((np.clip(son, -1, 1) * 32767).astype(np.int16).tobytes())


def traiter(brut, sortie, taux, reglage):
    g = reglage["grave"]
    chaine = [f"asetrate={taux}*{g}", f"aresample=44100", f"atempo={1 / g:.4f}" if reglage.get("garder_le_debit") else None,
              SOUFFLE, reglage.get("filtre", PIERRE), SATURE if reglage.get("sature") else None,
              "silenceremove=start_periods=1:start_threshold=-50dB", "loudnorm=I=-18:TP=-2:LRA=7", "apad=pad_dur=0.25"]
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", "-i", brut, "-ac", "1", "-af", ",".join(x for x in chaine if x),
                        "-ar", "44100", "-c:a", "libvorbis", "-q:a", "4", sortie], capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stderr[-600:])


def mesurer(f):
    t = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-i", f, "-af", "volumedetect", "-f", "null", "-"], capture_output=True, text=True).stderr
    d = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", f], capture_output=True, text=True).stdout
    v = lambda m: float(re.search(m + r": (-?[\d.]+) dB", t)[1])
    return float(d), v("mean_volume"), v("max_volume")


if __name__ == "__main__":
    modele, dossier, demandes = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(dossier, exist_ok=True); JOURNAL.append(dossier)
    print("départ :", " ".join(sys.argv[1:]))
    tout, s = phrases(), Synthese(modele)
    paires = list(zip(demandes[::2], demandes[1::2]))
    if demandes == ["etoiles"]:   # toutes les ★, dans l'ordre du document
        paires = [k for k in tout if k in ETOILES]
    for esprit, erreur in paires:
        if os.path.exists(os.path.join(dossier, esprit, f"{erreur}_3.ogg")):
            continue   # déjà faite : on peut relancer après un arrêt
        reglage = ESPRITS[esprit]
        os.makedirs(os.path.join(dossier, esprit), exist_ok=True)
        for i, phrase in enumerate(tout[(esprit, erreur)], 1):
            brut = os.path.join(dossier, esprit, f"{erreur}_{i}.wav")
            ecrire_wav(brut, s.dire(phrase, reglage["voix"], reglage.get("vitesse", 1.0)), s.taux)
            sortie = brut[:-4] + ".ogg"
            traiter(brut, sortie, s.taux, reglage); os.remove(brut)
            d, moyen, crete = mesurer(sortie)
            voir = [m for m, faux in (("trop long (plus de 4,5 s)", d > 4.5), ("faible", moyen < -30), ("sature", crete > -0.5)) if faux]
            print(f"{esprit}/{erreur}_{i}.ogg  {d:.2f} s  moyen {moyen:.1f}  crête {crete:.1f}  {'À VOIR : ' + ', '.join(voir) if voir else 'bon'}  « {phrase} »", flush=True)
