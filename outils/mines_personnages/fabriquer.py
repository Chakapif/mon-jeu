"""Fabrique les personnages des mines : gobelins, trolls, démon, roi nain.

  MINES_ORIGINAUX=<copies des téléchargements> blender --background --factory-startup --disable-autoexec
    --python fabriquer.py -- [gobelins] [archer] [vieux_troll] [troll_a_la_masse] [demon] [nain]

Sans fenêtre. Les téléchargements sont des données non sûres : ils sont seulement lus. Tout est
écrit dans assets/mines/personnages/."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True


def main(voulus):
	import demon
	import gobelins
	import nain
	import trolls
	quoi = {"gobelins": gobelins.les_deux_freres, "archer": gobelins.archer, "vieux_troll": trolls.vieux_troll_fini,
		"troll_a_la_masse": trolls.troll_a_la_masse, "demon": demon.demon, "nain": nain.roi_nain}
	for nom in voulus or quoi:
		quoi[nom]()


main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
