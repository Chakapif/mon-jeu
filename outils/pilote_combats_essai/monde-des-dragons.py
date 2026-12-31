#!/usr/bin/env python3
"""monde-des-dragons.py <partie à compléter> <partie d'où prendre> : « /histoire N » n'écrit pas ce que le combat des dragons laisse dans le monde (Cethiel morte,
barrière de l'escalier ouverte, victoire). Sans ça, la 14 et la 16 partent d'un monde impossible : escalier fermé, portail noir absent (047174, 047208, 047212).
Prend seulement les lieux « horloge_du_monde » et « gardiens_iles » d'une partie où ces combats ont été joués. Le héros ne change pas."""
import json, sys
a, b = (json.load(open(f)) for f in sys.argv[1:3])
for k in ("horloge_du_monde", "gardiens_iles"):
    a["partie"]["lieux"][k] = b["partie"]["lieux"][k]
json.dump(a, open(sys.argv[1], "w"), ensure_ascii=False)
g = a["partie"]["lieux"]["horloge_du_monde"]["memoire"]["evenements"]["dragons"]["garde"]["etat"]
print("[partie préparée] monde des dragons repris de %s : morts %s, phase %s, victoire %s" % (sys.argv[2].split("/")[-1], g.get("morts"), g.get("phase"), g.get("cycle_fini", False)))
