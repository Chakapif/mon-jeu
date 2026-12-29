"""Les signes des cinq esprits, à graver sur la clef de chaque arche.

    python3 outils/neant/emblemes.py assets/boss_final/neant

emblemes.png : air, eau, feu, terre et foudre, de gauche à droite. Rouge : ce qui est creusé ;
vert : le trait, qui luit quand l'arche est allumée. Il faut numpy, scipy et Pillow.
"""
import math
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

from bruits import bruit

COTE, FIN = 256, 4
planche = Image.new("L", (5 * COTE * FIN, COTE * FIN), 0)
crayon = ImageDraw.Draw(planche)


def trait(case, points, epais=11):
    p = [((case + x) * COTE * FIN, y * COTE * FIN) for x, y in points]
    e = epais * FIN
    crayon.line(p, fill=255, width=e, joint="curve")
    for x, y in p:
        crayon.ellipse((x - e / 2, y - e / 2, x + e / 2, y + e / 2), fill=255)


def arc(x, y, rayon, debut, fin, serre=0.0):
    n = 40
    return [(x + rayon * (1 - serre * i / n) * math.cos(math.radians(debut + (fin - debut) * i / n)),
             y + rayon * (1 - serre * i / n) * math.sin(math.radians(debut + (fin - debut) * i / n))) for i in range(n + 1)]


# Air : trois souffles qui s'enroulent.
trait(0, [(.14, .42), (.60, .42)] + arc(.60, .27, .15, 90, -200, .45))
trait(0, [(.14, .58), (.72, .58)] + arc(.72, .70, .12, -90, 190, .45))
trait(0, [(.14, .74), (.44, .74)] + arc(.44, .83, .09, -90, 170, .4))
# Eau : trois vagues, la plus haute se casse.
for y in (.62, .80):
    trait(1, [(.12 + .76 * i / 40, y + .055 * math.sin(i / 40 * math.tau * 2)) for i in range(41)])
trait(1, arc(.52, .46, .34, 175, 330) + arc(.70, .36, .13, -40, 200, .5))
# Feu : une flamme et son cœur.
trait(2, [(.50, .10), (.66, .30), (.74, .44), (.80, .60), (.74, .78), (.60, .89), (.42, .89), (.27, .79), (.21, .62), (.27, .46), (.36, .38), (.41, .50), (.47, .32), (.50, .10)])
trait(2, [(.50, .60), (.58, .71), (.52, .79), (.45, .73), (.50, .60)], 9)
# Terre : une montagne et ses couches.
trait(3, [(.10, .72), (.36, .26), (.50, .46), (.62, .32), (.90, .72), (.10, .72)])
trait(3, [(.22, .86), (.78, .86)])
trait(3, [(.31, .57), (.45, .62), (.58, .55), (.71, .60)], 8)
# Foudre : l'éclair, et l'endroit où il tombe.
trait(4, [(.62, .08), (.34, .48), (.58, .48), (.40, .80)], 13)
trait(4, [(.20, .88), (.80, .88)])
trait(4, [(.62, .70), (.76, .78)], 8)
trait(4, [(.24, .70), (.14, .78)], 8)

vert = np.asarray(planche.resize((5 * COTE, COTE), Image.LANCZOS), float) / 255
# L'usure : le bord du trait est mangé par endroits.
usure = np.hstack([bruit(COTE, 9, 4, .55, 50 + i) for i in range(5)])
vert = np.clip((gaussian_filter(vert, 1.6) - .5 - (usure - .5) * .75) * 5 + .5, 0, 1) * (gaussian_filter(vert, 1.0) > .08)
rouge = np.clip(gaussian_filter(vert, 2.2) * 1.5, 0, 1)
Image.fromarray((np.stack([rouge, vert, np.zeros_like(vert)], -1) * 255).astype("u1")).save(f"{sys.argv[1]}/emblemes.png")
