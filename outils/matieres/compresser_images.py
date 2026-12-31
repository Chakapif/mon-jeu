#!/usr/bin/env python3
"""compresser_images.py : règle en BC7 les images sorties d'un modèle que Godot a laissées sans compression.

  python3 -I outils/matieres/compresser_images.py lister               ce qui serait changé, sans rien écrire
  python3 -I outils/matieres/compresser_images.py regler [début…]      écrit les .import (tous, ou ceux dont le chemin commence ainsi)
  git checkout origin/main -- <image>.import                           la remet comme avant, si elle y perd

Godot importe « sans compression » une image sortie d'un GLB, et ne corrige que dans l'éditeur, qu'on n'ouvre pas. Entière,
elle prend quatre fois plus de place dans la carte graphique. BC7 (« high_quality ») est le format qui garde le mieux l'image.
On ne touche qu'aux images de 512 points au moins sur chaque côté : en dessous, il n'y a presque rien à gagner.
Le rôle de chaque image (couleur, relief, brillance) est lu dans le modèle, pas deviné sur son nom.
Avant de garder : comparer_compression.gd (l'écart, image par image), puis photo_compression.gd (de tout près).
"""
import collections, io, json, os, re, struct, subprocess, sys

COTE = 512


def lire(chemin):
    if os.path.exists(chemin):
        with open(chemin, "rb") as f:
            return f.read()
    r = subprocess.run(["git", "cat-file", "blob", "HEAD:" + chemin], capture_output=True)  # copie de travail sans les modèles
    return r.stdout if r.returncode == 0 else b""


def suivis(motif):
    return subprocess.run(["git", "ls-files", "-z", motif], capture_output=True, check=True).stdout.decode().split("\0")[:-1]


def taille(octets):
    from PIL import Image
    return Image.open(io.BytesIO(octets)).size


def roles(modele):
    """{nom de l'image: {"relief", "couleur", "brillance", "lueur", "ombre"}}, d'après les matières du GLB ou du glTF."""
    b = lire(modele)
    if modele.endswith(".glb"):
        if b[:4] != b"glTF":
            return {}
        b = b[20:20 + struct.unpack("<I", b[12:16])[0]]
    d = json.loads(b)
    vus = collections.defaultdict(set)

    def noter(texture, role):
        if texture is None:
            return
        t = d["textures"][texture["index"]]
        i = t.get("source", t.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))
        if i is None:
            return
        image = d["images"][i]
        nom = image.get("name", "")
        if "uri" in image and not image["uri"].startswith("data:"):
            nom = os.path.splitext(os.path.basename(image["uri"]))[0]
        vus[nom].add(role)
        vus[str(i)].add(role)  # une image sans nom reçoit son numéro

    for m in d.get("materials", []):
        p = m.get("pbrMetallicRoughness", {})
        noter(p.get("baseColorTexture"), "couleur")
        noter(p.get("metallicRoughnessTexture"), "brillance")
        noter(m.get("normalTexture"), "relief")
        noter(m.get("occlusionTexture"), "ombre")
        noter(m.get("emissiveTexture"), "lueur")
    return vus


def role_de(image, connus, modeles):
    """Godot nomme l'image « <modèle>_<nom de l'image> » : le modèle au nom le plus long qui convient."""
    dossier, fichier = os.path.split(os.path.splitext(image)[0])
    for m in sorted(modeles.get(dossier, []), key=len, reverse=True):
        base = os.path.basename(m).split(".")[0]  # « tonneau.gltf.glb » aussi
        if fichier.startswith(base + "_"):
            if m not in connus:
                connus[m] = roles(m)
            return connus[m].get(fichier[len(base) + 1:], set())
    return set()


def a_regler():
    modeles = collections.defaultdict(list)
    for m in suivis("assets/*.glb") + suivis("assets/*.gltf"):
        modeles[os.path.dirname(m)].append(m)
    connus = {}
    for f in suivis("assets/*.import"):
        with open(f, encoding="utf8") as h:
            texte = h.read()
        if 'importer="texture"' not in texte or "generator_parameters" not in texte or "\ncompress/mode=0\n" not in texte:
            continue
        image = f[:-len(".import")]
        l, h = taille(lire(image))
        if l < COTE or h < COTE:
            continue
        yield f, texte, l, h, role_de(image, connus, modeles)


def regle(texte, relief):
    def remplacer(cle, valeur, t):
        t, n = re.subn(rf"(?m)^{re.escape(cle)}=.*$", f"{cle}={valeur}", t)
        assert n == 1, cle
        return t
    ancien = re.search(r'(?m)^path="(res://\.godot/imported/.*)\.ctex"$', texte)[1]
    texte = texte.replace(f'path="{ancien}.ctex"', f'path.bptc="{ancien}.bptc.ctex"')
    texte = texte.replace(f'dest_files=["{ancien}.ctex"]', f'dest_files=["{ancien}.bptc.ctex"]')
    texte = texte.replace('metadata={\n"vram_texture": false\n}', 'metadata={\n"imported_formats": ["s3tc_bptc"],\n"vram_texture": true\n}')
    assert '.bptc.ctex"]' in texte and '"vram_texture": true' in texte
    for cle, valeur in [("compress/mode", "2"), ("compress/high_quality", "true"), ("compress/normal_map", "1" if relief else "2"),
                        ("mipmaps/generate", "true"), ("detect_3d/compress_to", "0")]:
        texte = remplacer(cle, valeur, texte)
    return texte


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ("lister", "regler"):
        sys.exit(__doc__)
    ordre, debuts = sys.argv[1], tuple(sys.argv[2:])
    nombre, points, inconnues = 0, 0, 0
    for f, texte, l, h, role in list(a_regler()):
        if debuts and not f.startswith(debuts):
            continue
        inconnues += not role
        if "relief" in role and len(role) > 1:
            print("ATTENTION, relief et autre chose à la fois :", f, sorted(role))
        nombre += 1
        points += l * h
        print(f"{l}x{h}\t{'+'.join(sorted(role)) or '?'}\t{f}")
        if ordre == "regler":
            with open(f, "w", encoding="utf8") as s:
                s.write(regle(texte, "relief" in role))
    mo = points * 4 / 3 / 1e6  # avec les réductions (mipmaps)
    print(f"--- {nombre} images ; {mo * 4:.0f} Mo sans compression (4 octets par point), {mo:.0f} Mo en BC7, si tout est chargé")
    if inconnues:
        print(f"--- rôle inconnu pour {inconnues} : aucune matière du modèle ne s'en sert, ou le modèle n'est pas trouvé")


if __name__ == "__main__":
    main()
