"""Lit un modèle .dae de 0 A.D. (Blender 5 ne sait plus) : points, triangles, UV, poids et os au repos."""
import xml.etree.ElementTree as ET, numpy as np

def lire(chemin):
    r = ET.parse(chemin).getroot()
    n = r.tag.split('}')[0] + '}'
    geo = next(r.iter(n + 'geometry'))
    src = {s.get('id'): np.array(s.find(n + 'float_array').text.split(), float) for s in geo.iter(n + 'source')}
    P = next(v for k, v in src.items() if k.endswith('positions')).reshape(-1, 3)
    UV = next(v for k, v in src.items() if k.endswith('map-0')).reshape(-1, 2)
    t = next(geo.iter(n + 'triangles'))
    idx = np.array(t.find(n + 'p').text.split(), int).reshape(-1, 3, len(t.findall(n + 'input')))
    peau = next(r.iter(n + 'skin'))
    mat = lambda e: np.array(e.text.split(), float).reshape(4, 4)
    P = (mat(peau.find(n + 'bind_shape_matrix')) @ np.c_[P, np.ones(len(P))].T).T[:, :3]
    noms = next(peau.iter(n + 'Name_array')).text.split()
    inv = poids = None
    for s in peau.findall(n + 'source'):
        a = s.find(n + 'float_array')
        if a is None:
            continue
        if s.get('id').endswith('bind_poses'):
            inv = np.array(a.text.split(), float).reshape(-1, 4, 4)
        elif s.get('id').endswith('weights'):
            poids = np.array(a.text.split(), float)
    vw = peau.find(n + 'vertex_weights')
    nb = np.array(vw.find(n + 'vcount').text.split(), int)
    v = np.array(vw.find(n + 'v').text.split(), int).reshape(-1, 2)
    W, i = [], 0
    for c in nb:
        W.append({noms[a]: poids[b] for a, b in v[i:i + c]})
        i += c
    os_ = {a: np.linalg.inv(m)[:3, 3] for a, m in zip(noms, inv)}
    return P, idx[:, :, 0], UV[idx[:, :, 2]], W, os_

if __name__ == '__main__':
    import sys
    P, T, UV, W, os_ = lire(sys.argv[1])
    print(len(P), len(T), 'boite', P.min(0).round(2), P.max(0).round(2))
    for a, p in os_.items():
        print(a.replace('Elephantidae', ''), p.round(2))
