# hache_en_main.py allegee.glb sortie.glb longueur prise : une hache prête pour la main d'un draugr (« arme_en_main », pnjs.json)
# D'abord l'allègement : python3 -I outils/benkei/alleger.py <motif dans $BANQUE> allegee.glb 6000 512
# Puis ici : le manche debout (la tête vers +Y, comme les armes de KayKit sur « handslot.r »), le tranchant vers +X,
# la prise à l'origine, à « prise » de la longueur depuis la tête (0 la tête, 1 le pommeau), longue de « longueur » (unités du modèle).
import sys, json, struct
import numpy as np


def lire(chemin):
    b = open(chemin, 'rb').read()
    n = struct.unpack('<I', b[12:16])[0]
    return json.loads(b[20:20 + n]), b[20 + n:]


def repere(n):
    if 'matrix' in n:
        return np.array(n['matrix']).reshape(4, 4).T
    x, y, z, w = n.get('rotation', [0, 0, 0, 1])
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 0],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 0],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), 0], [0, 0, 0, 1]])
    t = np.eye(4)
    t[:3, 3] = n.get('translation', [0, 0, 0])
    return t @ r @ np.diag(n.get('scale', [1, 1, 1]) + [1])


def sommets(j, reste):
    donnees = reste[8:]
    points = []

    def visiter(i, m):
        n = j['nodes'][i]
        m = m @ repere(n)
        for p in (j['meshes'][n['mesh']]['primitives'] if 'mesh' in n else []):
            a = j['accessors'][p['attributes']['POSITION']]
            v = j['bufferViews'][a['bufferView']]
            q = np.frombuffer(donnees, np.float32, a['count'] * 3, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, 3)
            points.append((np.c_[q, np.ones(len(q))] @ m.T)[:, :3])
        for k in n.get('children', []):
            visiter(k, m)
    for r in j['scenes'][j.get('scene', 0)]['nodes']:
        visiter(r, np.eye(4))
    return np.vstack(points)


def main():
    source, sortie, longueur, prise = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
    j, reste = lire(source)
    P = sommets(j, reste)
    c = P.mean(0)
    _, _, V = np.linalg.svd(P - c, full_matrices=False)
    a = V[0]
    t = (P - c) @ a
    bas, haut = t.min(), t.max()

    def large(m):
        q = (P[m] - c) @ V[1]
        return q.max() - q.min()
    if large(t < bas + 0.15 * (haut - bas)) < large(t > haut - 0.15 * (haut - bas)):
        a, t, bas, haut = -a, -t, -haut, -bas  # la tête, le bout le plus large, du côté des t bas
    # L'axe du manche seul : la tête pèse trop dans le premier.
    m = t > bas + 0.4 * (haut - bas)
    c = P[m].mean(0)
    _, _, W = np.linalg.svd(P[m] - c, full_matrices=False)
    a = W[0] if W[0] @ a > 0 else -W[0]
    t = (P - c) @ a
    bas, haut = t.min(), t.max()
    y = -a
    travers = V[1] - y * (V[1] @ y)
    travers /= np.linalg.norm(travers)
    q = (P - c) @ travers
    milieu = np.median(q[t > haut - 0.2 * (haut - bas)])  # le manche, près du pommeau
    tete = t < bas + 0.25 * (haut - bas)
    x = travers if (q[tete] - milieu).max() > -(q[tete] - milieu).min() else -travers  # le tranchant dépasse plus que le dos
    z = np.cross(x, y)
    g = c + a * (bas + prise * (haut - bas)) + travers * milieu
    s = longueur / (haut - bas)
    B = np.array([x, y, z])
    M = np.eye(4)
    M[:3, :3] = s * B
    M[:3, 3] = -s * B @ g
    scene = j['scenes'][j.get('scene', 0)]
    j['nodes'].append({'name': 'Hache', 'matrix': M.T.reshape(-1).tolist(), 'children': scene['nodes']})
    scene['nodes'] = [len(j['nodes']) - 1]
    d = json.dumps(j, separators=(',', ':')).encode()
    d += b' ' * ((4 - len(d) % 4) % 4)
    open(sortie, 'wb').write(b'glTF' + struct.pack('<II', 2, 20 + len(d) + len(reste)) + struct.pack('<I', len(d)) + b'JSON' + d + reste)
    print('longueur d’origine %.3f, échelle %.4f' % (haut - bas, s))


if __name__ == '__main__':
    main()
