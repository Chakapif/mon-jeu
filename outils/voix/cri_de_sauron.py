#!/usr/bin/env python3
"""Le cri provisoire de Sauron à l'implosion, « Destruction ! » : voix de synthèse (Supertonic 3, M5,
la plus grave), deux couches (plus grave, et une octave dessous), compressée, un peu déformée,
écho de pierre ; forte (-14 LUFS) sans saturer (crête -1,5 dB).
    python3 outils/voix/cri_de_sauron.py <dossier du modèle> <sortie.ogg>"""
import os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synthese

modele, sortie = sys.argv[1], sys.argv[2]
s = synthese.Synthese(modele)
brut = os.path.join(tempfile.mkdtemp(), "cri.wav")
synthese.ecrire_wav(brut, s.dire("Destruction !", "M5", 0.8), s.taux)
graphe = ("[0]aresample=44100,asplit[a][b];[a]asetrate=44100*0.72,aresample=44100,atempo=1.18[x];"
          "[b]asetrate=44100*0.5,aresample=44100,atempo=1.7,volume=0.6[y];[x][y]amix=inputs=2:normalize=0,highpass=f=50,"
          "acompressor=threshold=0.2:ratio=4:attack=5:release=120,asoftclip=type=tanh:threshold=0.6,"
          "aecho=0.8:0.7:120|230|380:0.35|0.25|0.18,loudnorm=I=-14:TP=-1.5:LRA=7,apad=pad_dur=0.3")
subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", "-i", brut, "-filter_complex", graphe, "-ar", "44100", "-ac", "1",
                "-c:a", "libvorbis", "-q:a", "5", sortie], check=True, capture_output=True)
print("écrit :", sortie)
