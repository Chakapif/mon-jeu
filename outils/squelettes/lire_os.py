# lire_os.py : la liste des os et des muscles pris dans BodyParts3D, et leur lecture (points et triangles, en millimètres)
import os
import numpy as np

ICI = os.path.dirname(os.path.abspath(__file__)) + '/'
OBJ = os.path.join(os.environ.get('ATELIER') or os.path.expanduser('~/.cache/mon-jeu-tests/squelettes-realistes'), 'neuf', 'obj', '')


def noms():
    """numéro du fichier -> nom anglais de l'os ou du muscle"""
    lignes = open(ICI + 'os_bp3d.txt', encoding='utf-8').read().split('\n')
    return dict(l.split('\t') for l in lignes if '\t' in l)


def obj(numero):
    points, triangles = [], []
    for l in open(OBJ + numero + '.obj', encoding='utf-8', errors='replace'):
        if l.startswith('v '):
            points.append([float(x) for x in l.split()[1:4]])
        elif l.startswith('f '):
            i = [int(x.split('/')[0]) - 1 for x in l.split()[1:]]
            triangles += [(i[0], i[j], i[j + 1]) for j in range(1, len(i) - 1)]
    return np.array(points, 'f4'), np.array(triangles, 'i4')
