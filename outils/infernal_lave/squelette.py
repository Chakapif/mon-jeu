"""squelette.py A|B <projet> <sortie.glb> : le squelette et les gestes de l'infernal du jeu, aux proportions de chaque version."""
import re, sys, os
qui, projet, sortie = sys.argv[1:4]
FORMES = {
 "N": ({}, {"spine": 0., "chest": 0., "head": 0.}),  # les os d'origine, dos droit : habiller.py les allonge
 "A": ({"hips": (1.35, (0, -.011, 0)), "lowerleg.l": (1.35, (0, 0, 0)), "lowerleg.r": (1.35, (0, 0, 0)), "foot.l": (1.35, (0, 0, 0)), "foot.r": (1.35, (0, 0, 0)),
        "upperleg.l": (1.0, (.03, 0, 0)), "upperleg.r": (1.0, (-.03, 0, 0)), "upperarm.l": (1.0, (.27, .06, 0)), "upperarm.r": (1.0, (-.27, .06, 0)),
        "lowerarm.l": (1.45, (0, 0, 0)), "lowerarm.r": (1.45, (0, 0, 0)), "wrist.l": (1.55, (0, 0, 0)), "wrist.r": (1.55, (0, 0, 0)), "head": (.85, (0, .05, .12))},
       {"spine": 3., "chest": 3., "head": -5.}),
 "B": ({"upperarm.l": (1.0, (.26, .02, .06)), "upperarm.r": (1.0, (-.26, .02, .06)), "lowerarm.l": (1.6, (0, 0, 0)), "lowerarm.r": (1.6, (0, 0, 0)),
        "wrist.l": (1.7, (0, 0, 0)), "wrist.r": (1.7, (0, 0, 0)), "upperleg.l": (1.0, (.08, 0, 0)), "upperleg.r": (1.0, (-.08, 0, 0)), "head": (.8, (0, -.10, .30))},
       {"spine": 18., "chest": 16., "head": -30.}),
}
source = os.path.join(projet, "outils/fabriquer_infernal.py"); s = open(source).read()
forme, penche = FORMES[qui]
s = re.sub(r"^FORME = \{.*?^\}", lambda m: "FORME = " + repr(forme), s, flags=re.S | re.M)
s = re.sub(r"^PENCHE = \{.*?\}", lambda m: "PENCHE = " + repr(penche), s, flags=re.M)
os.environ["PROJET"] = projet; sys.argv = [source, sortie]; exec(compile(s, source, "exec"), {"__name__": "__main__", "__file__": source})
