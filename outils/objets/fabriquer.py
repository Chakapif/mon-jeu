"""Fabrique les objets réalistes de la carte d'essai : assets/objets/*.glb.

    python3 outils/objets/fabriquer.py <dossier> [potion_vie casque …]

Avec Blender en module Python (bpy 5). Formes : pieces.py, outillage.py et meubles.py. Outils : forge.py. Matières et modèles
de départ : banque/polyhaven/objets (CC0, auteurs dans son SOURCES.md).
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import forge  # noqa: E402
import meubles  # noqa: E402
import outillage  # noqa: E402
import pieces  # noqa: E402

if __name__ == "__main__":
	suite = [a for a in sys.argv[1:] if a != "--"]
	os.makedirs(suite[0], exist_ok=True)
	for nom, fonction in [(f.__name__, f) for f in pieces.PETITS + outillage.OUTILS] + meubles.GRANDS:
		if len(suite) == 1 or nom in suite[1:]:
			debut = time.time()
			forge.nettoyer()
			forge.ecrire(fonction(), os.path.join(suite[0], nom + ".glb"))
			print("   en %.1f s" % (time.time() - debut), flush=True)
