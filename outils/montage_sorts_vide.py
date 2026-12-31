#!/usr/bin/env python3
"""montage_sorts_vide.py — Les films de film_sorts_vide.gd, prêts pour la galerie.

    python3 outils/montage_sorts_vide.py <dossier des images> <sortie> <sort>

Pour chaque version : la version d'aujourd'hui à gauche, elle à droite, de jour et de nuit
(une vidéo mp4 et une image animée webp), et une image fixe au moment du coup. Puis un
sujet de galerie (sujet.json) et une fiche courte. N'écrit que dans <sortie>.
"""
import json
import os
import shutil
import subprocess
import sys

IPS = 30


def encodeurs():
    sortie = subprocess.run(["ffmpeg", "-hide_banner", "-encoders"], capture_output=True, text=True).stdout
    video = next((e for e in ["libx264", "libopenh264", "mpeg4"] if f" {e} " in sortie), "mpeg4")
    anime = "libwebp_anim" if " libwebp_anim " in sortie else ("libwebp" if " libwebp " in sortie else None)
    return video, anime


def ffmpeg(*args):
    commande = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args]
    r = subprocess.run(commande, capture_output=True, text=True)
    print("ffmpeg", "ok" if r.returncode == 0 else "ÉCHEC " + r.stderr[-400:], args[-1], flush=True)
    return r.returncode == 0


def entree(dossier):
    return ["-framerate", str(IPS), "-i", os.path.join(dossier, "%04d.jpg")]


def main():
    images, sortie, sort = sys.argv[1], sys.argv[2], sys.argv[3]
    os.makedirs(sortie, exist_ok=True)
    donnees = json.load(open("scripts/bdd/data/effets_vide.json"))
    versions = donnees["versions"][sort]
    video, anime = encodeurs()
    print("encodeurs :", video, anime, flush=True)
    candidats = []
    for numero, (cle, fiche) in enumerate(versions.items(), start=1):
        vues = []
        for moment in ["jour", "nuit"]:
            avant = os.path.join(images, f"{sort}-{moment}-aujourdhui")
            apres = os.path.join(images, f"{sort}-{moment}-{cle}")
            if not os.path.isdir(apres):
                print("manque :", apres, flush=True)
                continue
            nom = f"{numero}-{moment}"
            cote = ["-filter_complex", "[0:v][1:v]hstack=inputs=2[v]", "-map", "[v]"]
            ffmpeg(*entree(avant), *entree(apres), *cote, "-c:v", video, "-b:v", "8M", "-pix_fmt", "yuv420p",
                   os.path.join(sortie, nom + ".mp4"))
            if anime:
                if ffmpeg(*entree(avant), *entree(apres), "-filter_complex",
                          "[0:v][1:v]hstack=inputs=2,fps=15,scale=2400:-2[v]", "-map", "[v]",
                          "-c:v", anime, "-loop", "0", "-quality", "62", "-compression_level", "4",
                          os.path.join(sortie, nom + ".webp")):
                    vues.append({"fichier": nom + ".webp", "vue": f"{moment}, à gauche aujourd'hui, à droite « {fiche['nom']} »"})
            fixe = os.path.join(apres, "0038.jpg" if sort == "trait_du_vide" else "0050.jpg")
            if os.path.exists(fixe):
                shutil.copy(fixe, os.path.join(sortie, f"{nom}-fixe.jpg"))
                vues.append({"fichier": f"{nom}-fixe.jpg", "vue": f"{moment}, une image"})
        candidats.append({
            "numero": numero,
            "nom": fiche["nom"],
            "explication": f"{fiche['nom']} : la version d'aujourd'hui à gauche, la nouvelle à droite.",
            "auteur": "Fait pour ce jeu ; fumées : Unity Labs Paris (WispySmoke01, Explosion00) et Kenney (Particle Pack)",
            "licence": "AGPLv3 (le jeu) ; fumées CC0",
            "images": vues,
            "fiche": {
                "Ce que c'est": "Particules de Godot, une matière partagée, et les planches de fumée Unity Labs déjà dans le jeu.",
                "Tourné": "Dans le jeu, carte d'essai, sur un squelette, de jour puis de nuit.",
                "Si oui": "Seule la version choisie se dessine ; les autres restent dans les données.",
            },
        })
    # Les quatre ensemble, de jour et de nuit.
    for moment in ["jour", "nuit"]:
        dossiers = [os.path.join(images, f"{sort}-{moment}-{v}") for v in ["aujourdhui", *versions.keys()]]
        dossiers = [d for d in dossiers if os.path.isdir(d)]
        if len(dossiers) >= 2:
            args = []
            for d in dossiers:
                args += entree(d)
            k = len(dossiers)
            filtre = ("[0:v][1:v][2:v][3:v]xstack=inputs=4:layout=0_0|w0_0|0_h0|w0_h0[v]" if k == 4
                      else "".join(f"[{i}:v]" for i in range(k)) + f"hstack=inputs={k}[v]")
            ffmpeg(*args, "-filter_complex", filtre, "-map", "[v]", "-c:v", video, "-b:v", "12M", "-pix_fmt", "yuv420p",
                   os.path.join(sortie, f"ensemble-{moment}.mp4"))
    titre = {"trait_du_vide": "Le Trait du Vide", "malediction": "La Malédiction"}.get(sort, sort)
    sujet = {
        "titre": titre + " : son dessin",
        "question": "Quelle version garder ? (à gauche, celle d'aujourd'hui)",
        "multiple": False,
        "candidats": candidats,
    }
    json.dump(sujet, open(os.path.join(sortie, "sujet.json"), "w"), ensure_ascii=False, indent=1)
    with open(os.path.join(sortie, "fiche.txt"), "w") as f:
        f.write(f"{titre} : {len(candidats)} versions, chacune à côté de celle d'aujourd'hui.\n")
        f.write("Vidéos : <n>-jour.mp4, <n>-nuit.mp4 ; animées : <n>-jour.webp ; les quatre ensemble : ensemble-jour.mp4.\n")
        f.write("Fumée noire mêlée (pas ajoutée), rongée par le bord ; ce bord prend un liseré violet, visible de nuit.\n")
        for c in candidats:
            f.write(f"{c['numero']}. {c['nom']}\n")
    print("montage : fini,", len(candidats), "versions", flush=True)


if __name__ == "__main__":
    main()
