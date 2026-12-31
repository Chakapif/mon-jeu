#!/usr/bin/env python3
"""lot_notes.py : un lot de photos séparées pour noter les modèles, une image par modèle, nommée par son chemin.

  python3 outils/photo_modeles/lot_notes.py <dossier de sortie> chemin1 chemin2 …   (ou @liste.txt)

Chaque modèle passe par photo_modeles.py (--case=960x720 --separees, angle 25, lumière du jeu), par paquets de 12 :
un paquet qui plante est refait modèle par modèle. Un .gltf est d'abord réuni en un .glb (mêmes données, rien de
changé). Sortie : <dossier>/<chemin avec __ pour />.jpg, et <dossier>/rates.txt (chemin, puis la raison).
"""
import base64, json, os, re, shutil, struct, subprocess, sys, tempfile, time

ICI = os.path.dirname(os.path.realpath(__file__))
DEPOT = os.path.dirname(os.path.dirname(ICI))
PAQUET = 12
MIME = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".ktx2": "image/ktx2"}


def journal(texte):
    print(time.strftime("%H:%M:%S ") + texte, flush=True)


def octets(uri, dossier):
    if uri.startswith("data:"):
        return base64.b64decode(uri.split(",", 1)[1])
    from urllib.parse import unquote
    with open(os.path.join(dossier, unquote(uri)), "rb") as f:
        return f.read()


def lire_glb(chemin):
    """Le JSON et le morceau binaire d'un .glb."""
    with open(chemin, "rb") as f:
        donnees = f.read()
    if donnees[:4] != b"glTF":
        raise ValueError("pas un vrai .glb")
    long_json = struct.unpack("<I", donnees[12:16])[0]
    g = json.loads(donnees[20:20 + long_json])
    reste = donnees[20 + long_json:]
    binaire = reste[8:8 + struct.unpack("<I", reste[:4])[0]] if len(reste) >= 8 else b""
    return g, binaire


def externe(chemin):
    """Un .glb qui lit des images ou des tampons à côté de lui : le studio ne copie que le .glb."""
    g, _ = lire_glb(chemin)
    return any("uri" in x and not x["uri"].startswith("data:") for x in g.get("images", []) + g.get("buffers", []))


def reunir(gltf_chemin, glb_chemin):
    """Un .gltf (ou un .glb qui lit des fichiers à côté) et ses tampons et images en un seul .glb."""
    dossier = os.path.dirname(gltf_chemin)
    interne = b""
    if gltf_chemin.endswith(".glb"):
        g, interne = lire_glb(gltf_chemin)
    else:
        with open(gltf_chemin, encoding="utf-8") as f:
            g = json.load(f)
    blob = bytearray()
    decalage = []
    for b in g.get("buffers", []):
        donnees = octets(b["uri"], dossier) if "uri" in b else interne
        blob += b"\0" * (-len(blob) % 4)
        decalage.append(len(blob))
        blob += donnees
    for v in g.get("bufferViews", []):
        v["byteOffset"] = v.get("byteOffset", 0) + decalage[v["buffer"]]
        v["buffer"] = 0
    for im in g.get("images", []):
        if "uri" not in im:
            continue
        donnees = octets(im["uri"], dossier)
        if not im.get("mimeType"):
            im["mimeType"] = MIME.get(os.path.splitext(im["uri"].split("?")[0])[1].lower(), "image/png")
        del im["uri"]
        blob += b"\0" * (-len(blob) % 4)
        g.setdefault("bufferViews", []).append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(donnees)})
        im["bufferView"] = len(g["bufferViews"]) - 1
        blob += donnees
    blob += b"\0" * (-len(blob) % 4)
    g["buffers"] = [{"byteLength": len(blob)}] if blob else []
    texte = json.dumps(g).encode()
    texte += b" " * (-len(texte) % 4)
    morceaux = struct.pack("<I4s", len(texte), b"JSON") + texte
    if blob:
        morceaux += struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob)
    with open(glb_chemin, "wb") as f:
        f.write(b"glTF" + struct.pack("<II", 2, 12 + len(morceaux)) + morceaux)


LUMIERE = []  # --clair, --studio… : passé tel quel à photo_modeles.py


def photographier(fichiers, noms, base):
    """fichiers : chemins .glb ; rend {rang: raison ou ""} et les images base-<rang>.jpg."""
    mots = [sys.executable, ICI + "/photo_modeles.py", "--case=960x720", "--separees"] + LUMIERE + [base + ".jpg"]
    mots += ["%s:nom=%s" % (f, n.replace(":", "_")) for f, n in zip(fichiers, noms)]  # f peut finir par :anim=…
    r = subprocess.run(mots, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    sortie = r.stdout
    for l in sortie.splitlines():
        if l.startswith("[") or l.startswith("BILAN") or "ERROR" in l:
            print("   " + l)
    rendu = {}
    for m in re.finditer(r"^\[(OK|ECHEC)\] photo (\d+), [^\n]*", sortie, re.M):
        i = int(m.group(2)) - 1
        rendu[i] = "" if m.group(1) == "OK" else m.group(0).split(" ; ", 1)[-1]
    return rendu, r.returncode, sortie[-600:]


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    dossier = os.path.abspath(sys.argv[1])
    chemins = []
    for a in sys.argv[2:]:
        if a.startswith("--"):
            LUMIERE.append(a)
        elif a.startswith("@"):
            chemins += [l.strip() for l in open(a[1:], encoding="utf-8") if l.strip()]
        else:
            chemins.append(a)
    os.makedirs(dossier, exist_ok=True)
    rates = []
    debut = time.time()
    journal("LOT %s : %d modèles" % (os.path.basename(dossier), len(chemins)))
    with tempfile.TemporaryDirectory(prefix="lot-notes-") as tmp:
        prets = []  # (chemin du dépôt, fichier .glb)
        for c in chemins:
            c, _, habille = c.partition("=")  # chemin=fichier.scn[:options] : déjà habillé par habiller_comme_le_jeu.gd
            habille, _, reglage = habille.partition(":")
            reglage = ":" + reglage if reglage else ""
            vrai = os.path.join(DEPOT, c)
            if habille:
                blanc = habille[:-4] + ".blanc"
                if os.path.isfile(blanc):
                    rates.append((c, open(blanc, encoding="utf-8").read().strip()))
                elif os.path.isfile(habille):
                    geste = habille[:-4] + ".anim"
                    geste = ":anim=%s@0.5" % open(geste, encoding="utf-8").read().strip() if os.path.isfile(geste) else ""
                    prets.append((c, os.path.abspath(habille) + ("" if "anim=" in reglage else geste) + reglage))
                else:
                    rates.append((c, "pas habillé (aucun .scn)"))
            elif not os.path.isfile(vrai):
                rates.append((c, "fichier absent"))
            elif c.endswith(".glb") and not externe(vrai):
                prets.append((c, vrai))
            elif c.endswith((".gltf", ".glb")):
                la = "%s/g%d.glb" % (tmp, len(prets))
                try:
                    reunir(vrai, la)
                    prets.append((c, la))
                except (OSError, ValueError, KeyError) as e:
                    rates.append((c, "gltf pas réuni en glb : %s" % e))
            else:
                rates.append((c, "format %s : l'outil ne lit que le glTF" % os.path.splitext(c)[1]))
        for p in range(0, len(prets), PAQUET):
            paquet = prets[p:p + PAQUET]
            essais = [paquet]
            while essais:
                part = essais.pop(0)
                base = "%s/p%d_%d" % (tmp, p, len(essais))
                rendu, code, fin = photographier([f for _, f in part], [os.path.basename(c) for c, _ in part], base)
                refaire = []
                for i, (c, f) in enumerate(part):
                    raison = rendu.get(i)
                    image = "%s-%d.jpg" % (base, i + 1)
                    if raison and len(part) == 1:
                        rates.append((c, raison))
                    elif raison:
                        refaire.append((c, f))  # seul, il peut passer ; sinon sa raison sera notée
                    elif raison == "" and os.path.isfile(image):
                        shutil.move(image, os.path.join(dossier, c.replace("/", "__") + ".jpg"))
                    elif len(part) > 1:
                        refaire.append((c, f))
                    else:
                        rates.append((c, "Godot n'a rien rendu (code %d) : %s" % (code, fin.replace("\n", " | ")[-200:])))
                if refaire:
                    journal("paquet de %d : %d à refaire un par un (code %d)" % (len(part), len(refaire), code))
                    essais = [[x] for x in refaire] + essais
            journal("fait %d/%d" % (min(p + PAQUET, len(prets)), len(prets)))
    with open(os.path.join(dossier, "rates.txt"), "w", encoding="utf-8") as f:
        for c, raison in rates:
            f.write("%s\t%s\n" % (c, raison))
    images = [x for x in os.listdir(dossier) if x.endswith(".jpg")]
    poids = sum(os.path.getsize(os.path.join(dossier, x)) for x in images) / 1e6
    journal("BILAN LOT %s : %d images, %d ratés, %.1f Mo, %.0f s" % (os.path.basename(dossier), len(images), len(rates), poids, time.time() - debut))
    for c, raison in rates:
        print("   RATÉ %s : %s" % (c, raison))


if __name__ == "__main__":
    main()
