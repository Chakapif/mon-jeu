#!/usr/bin/env python3
"""Les ordres provisoires du seigneur draugr, à son entrée dans la salle : voix de synthèse
(Supertonic 3, M4), plus grave, rauque, creuse, écho de crypte ; forte (-15 LUFS) sans saturer.
    .voix/bin/python -I outils/voix/ordres_du_seigneur.py <dossier du modèle> <dossier de sortie>"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synthese

ORDRES = ["Debout, mes morts ! Prenez la salle !", "En avant ! Que personne ne voie l'aube !", "Brisez la porte ! Le héros est à moi !"]
GRAPHE = ("[0]aresample=44100,silenceremove=start_periods=1:start_threshold=-45dB,asplit[a][b];[a]asetrate=44100*0.78,aresample=44100,atempo=1.12[x];"
          "[b]asetrate=44100*0.6,aresample=44100,atempo=1.45,volume=0.35[y];[x][y]amix=inputs=2:normalize=0,"
          "highpass=f=60,lowpass=f=5200,acompressor=threshold=0.25:ratio=3:attack=5:release=150,"
          "asoftclip=type=atan:threshold=0.8,aecho=0.8:0.6:70|160|290:0.3|0.22|0.14,"
          "loudnorm=I=-15:TP=-1.5:LRA=7,apad=pad_dur=0.3")
modele, sortie = sys.argv[1], sys.argv[2]
os.makedirs(sortie, exist_ok=True)
s = synthese.Synthese(modele)
for i, phrase in enumerate(ORDRES, 1):
    brut = os.path.join(tempfile.mkdtemp(), "ordre.wav")
    synthese.ecrire_wav(brut, s.dire(phrase, "M4", 0.85), s.taux)
    fichier = os.path.join(sortie, f"seigneur_draugr_ordre_{i}.ogg")
    subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", "-i", brut, "-filter_complex", GRAPHE, "-ar", "44100",
                    "-ac", "1", "-c:a", "libvorbis", "-q:a", "5", fichier], check=True, capture_output=True)
    print("écrit :", fichier, "«", phrase, "»")
