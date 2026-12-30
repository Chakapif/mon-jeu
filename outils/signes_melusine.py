"""Redessine les signes de Mélusine : sa pierre levée, ses galons brodés et ceux qui flottent dans sa main.

    python3 outils/signes_melusine.py assets/enchanteresse

Les signes viennent de outils/motifs_graves.py. Seules les images des signes changent, dans melusine.glb et
pierre_a_runes.glb puis dans les copies que Godot en tire à côté : formes, squelette et gestes restent tels quels.
Il faut numpy et Pillow.
"""
import hashlib
import io
import json
import os
import re
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from controle_signes import verifier  # noqa: E402
from motifs_graves import ASTRE, COMETE, LAC, LUNE, MAREE, PALIERS, RIDES, VIEILLE_PORTE, VIEUX_CADRE  # noqa: E402

DOSSIER = sys.argv[1]
FLOTTANTS = [LUNE, COMETE, PALIERS, MAREE, VIEUX_CADRE, ASTRE, RIDES, VIEILLE_PORTE]
PIERRE = [ASTRE, LAC, VIEILLE_PORTE, MAREE, LUNE]        # de haut en bas
# Pas de vagues ici : la bande se plie, et couchées elles font deux S.
GALON = [RIDES, LUNE, VIEUX_CADRE, COMETE, PALIERS, MAREE, VIEILLE_PORTE, ASTRE, RIDES, LUNE, VIEUX_CADRE, COMETE]
GALON_DEBOUT = [PALIERS, ASTRE, VIEUX_CADRE, RIDES, VIEILLE_PORTE, LUNE, COMETE, MAREE, VIEUX_CADRE, PALIERS, RIDES, ASTRE]
FOND, FIL, LUEUR = (20, 26, 42), (141, 144, 152), (134, 202, 255)
LARGE = .55                     # la largeur d'un signe, pour une hauteur de 1


def tracer(taille, signe, x, y, haut, epais):
    """Le signe en blanc sur noir, à bouts ronds, dessiné quatre fois trop grand pour des bords nets."""
    im = Image.new("L", (taille[0] * 4, taille[1] * 4))
    dessin, r = ImageDraw.Draw(im), epais * 2
    for ligne in signe:
        points = [((x + (u + 1) / 2 * LARGE * haut) * 4, (y + (1 - v) / 2 * haut) * 4) for u, v in ligne]
        dessin.line(points, fill=255, width=epais * 4)
        for a, b in points:
            dessin.ellipse((a - r, b - r, a + r, b + r), fill=255)
    return im.resize(taille, Image.BOX)


def avec_halo(im, flou, force):
    halo = np.asarray(im.filter(ImageFilter.GaussianBlur(flou))) * force
    return Image.fromarray(np.maximum(np.asarray(im), halo).clip(0, 255).astype("u1"))


def flottants():
    """Huit cases de 64 × 96, blanches : le signe et son halo sont dans la transparence."""
    planche = Image.new("L", (512, 96))
    for i, signe in enumerate(FLOTTANTS):
        case = avec_halo(tracer((128, 192), signe, 31, 36, 118, 11), 9, 1.3)
        planche.paste(case.resize((64, 96), Image.LANCZOS), (i * 64, 0))
    return Image.merge("RGBA", [Image.new("L", planche.size, 255)] * 3 + [planche])


def pierre():
    """Cinq signes l'un sous l'autre, bleus, avec leur halo."""
    im = Image.new("L", (192, 960))
    for k, signe in enumerate(PIERRE):
        im.paste(avec_halo(tracer((192, 180), signe, 96 - LARGE * 50, 40, 100, 9), 7.5, 1.3), (0, 6 + k * 190))
    trait, halo = (np.asarray(i, float) / 255 for i in (im, im.filter(ImageFilter.GaussianBlur(9))))
    couches = [60 + 110 * trait, 120 + 100 * trait, 190 + 60 * trait, np.clip(trait + halo * .55, 0, 1) * 255]
    return Image.fromarray(np.stack(couches, -1).astype("u1"), "RGBA")


def galon(signes, graine, debout):
    """La bande brodée et sa lueur. debout : les signes se lisent quand la bande est verticale."""
    L, H = 2048, 256
    hasard = np.random.default_rng(graine)
    im, lueur = Image.new("RGB", (L, H), FOND), Image.new("L", (L, H))
    d = ImageDraw.Draw(im)
    for y in (14, H - 34):                                  # le galon tressé
        d.rectangle((0, y, L, y + 20), fill=tuple(int(v * .45) for v in FIL))
        for x in range(-20, L, 14):
            d.line((x, y + 19, x + 14, y + 1), fill=FIL, width=5)
    for y in (40, H - 46):
        d.line((0, y, L, y), fill=tuple(int(v * .7) for v in FIL), width=4)
    pas = L / len(signes)
    terni = tuple(int(.62 * a + .38 * b) for a, b in zip(LUEUR, FIL))
    for i, signe in enumerate(signes):
        x, vif = i * pas + pas * .18, int(120 + 135 * hasard.random())
        for toile, couleur, epais in ((im, terni, 10), (lueur, vif, 7)):
            masque = tracer((150, 150), signe, 45, 19, 112, epais)
            if debout:
                toile.paste(couleur, (int(x) - 8, 53, int(x) + 142, 203), masque.rotate(-90))
            else:
                toile.paste(couleur, (int(x) - 45, 53, int(x) + 105, 203), masque)
        cx = int(i * pas + pas * .78)
        ImageDraw.Draw(im).polygon([(cx, 118), (cx + 9, 129), (cx, 140), (cx - 9, 129)], fill=FIL)
        ImageDraw.Draw(lueur).polygon([(cx, 122), (cx + 6, 129), (cx, 136), (cx - 6, 129)], fill=60)
    yy, xx = np.mgrid[0:H, 0:L]
    trame = 1 + .13 * np.sin(xx * .9) * np.sin(yy * .9) + .10 * (hasard.random((H, L)) - .5)
    usure = np.asarray(Image.fromarray((hasard.random((8, 64)) * 255).astype("u1")).resize((L, H), Image.BICUBIC)) / 255
    brode = np.asarray(im, float) * trame[..., None] * (.70 + .42 * usure[..., None])
    trait, halo = (np.asarray(i, float) / 255 for i in (lueur, lueur.filter(ImageFilter.GaussianBlur(9))))
    luit = np.clip(trait * (.75 + .35 * usure) + halo * .42, 0, 1)[..., None] * np.array(LUEUR)
    return [Image.fromarray(np.clip(a, 0, 255).astype("u1")).resize((1024, 128), Image.BOX) for a in (brode, luit)]


def remplacer(nom, neuves):
    """Met ces images à la place des anciennes dans le .glb, dans la copie à côté et dans son empreinte .import."""
    chemin = os.path.join(DOSSIER, nom + ".glb")
    octets = open(chemin, "rb").read()
    fin = 20 + struct.unpack("<I", octets[12:16])[0]
    j, corps = json.loads(octets[20:fin]), octets[fin + 8:]
    morceaux = [corps[v.get("byteOffset", 0):][:v["byteLength"]] for v in j["bufferViews"]]
    for image in j["images"]:
        if image["name"] not in neuves:
            continue
        neuve = neuves.pop(image["name"])
        vieille = Image.open(io.BytesIO(morceaux[image["bufferView"]]))
        assert neuve.size == vieille.size and neuve.mode == vieille.mode, image["name"]
        sortie = io.BytesIO()
        if vieille.format == "JPEG":
            neuve.save(sortie, "JPEG", qtables=vieille.quantization, subsampling=2)
        else:
            neuve.save(sortie, "PNG", optimize=True)
        morceaux[image["bufferView"]] = sortie.getvalue()
        copie = os.path.join(DOSSIER, f"{nom}_{image['name']}." + ("jpg" if vieille.format == "JPEG" else "png"))
        open(copie, "wb").write(sortie.getvalue())
        empreinte = hashlib.md5(Image.open(copie).tobytes()).hexdigest()    # celle que Godot calcule : les pixels
        fiche = open(copie + ".import", encoding="utf-8").read()
        fiche, vues = re.subn(r'(generator_parameters=\{\n"md5": ")\w+', r"\g<1>" + empreinte, fiche)
        assert vues == 1, copie
        open(copie + ".import", "w", encoding="utf-8").write(fiche)
    assert not neuves, neuves.keys()
    corps = bytearray()
    for vue, morceau in zip(j["bufferViews"], morceaux):
        corps += b"\0" * (-len(corps) % 4)
        vue["byteOffset"], vue["byteLength"] = len(corps), len(morceau)
        corps += morceau
    j["buffers"][0]["byteLength"] = len(corps)
    corps += b"\0" * (-len(corps) % 4)
    tete = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode()
    tete += b" " * (-len(tete) % 4)
    with open(chemin, "wb") as f:
        f.write(b"glTF" + struct.pack("<II", 2, 28 + len(tete) + len(corps)) + struct.pack("<I", len(tete)) + b"JSON"
                + tete + struct.pack("<I", len(corps)) + b"BIN\0" + corps)


tous = FLOTTANTS + PIERRE + GALON + GALON_DEBOUT
verifier({f"signe {i + 1}": s for i, s in enumerate(tous)}, "signes_melusine.py, ")
couche, lueur = galon(GALON, 3, False)
debout, lueur_debout = galon(GALON_DEBOUT, 23, True)
remplacer("melusine", {"runes_1024": flottants(), "bande_bleue": couche, "bande_bleue_e": lueur,
                       "bande_bleue_v": debout, "bande_bleue_v_e": lueur_debout})
remplacer("pierre_a_runes", {"runes": pierre()})
