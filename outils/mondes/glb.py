"""glb.py : écrit des maillages dans un .glb (positions, normales, ombre des creux, coordonnées d'image)."""
import json, struct
import numpy as np


def _fichier(chemin, morceaux):
    """morceaux : {nom: {attribut: tableau, 'indices': triangles}}."""
    tampon, vues, acces, mailles = b'', [], [], []
    genres = {np.dtype(np.float32): 5126, np.dtype(np.uint32): 5125, np.dtype(np.uint8): 5121}

    def ranger(a, sorte):
        nonlocal tampon
        plus = {'min': a.min(0).tolist(), 'max': a.max(0).tolist()} if sorte == 'POSITION' else {'normalized': True} if sorte == 'COLOR_0' else {}
        vues.append({'buffer': 0, 'byteOffset': len(tampon), 'byteLength': a.nbytes})
        acces.append(dict(bufferView=len(vues) - 1, componentType=genres[a.dtype], count=len(a),
                          type='SCALAR' if a.ndim == 1 else f'VEC{a.shape[1]}', **plus))
        tampon += a.tobytes() + b'\0' * (-a.nbytes % 4)
        return len(acces) - 1

    for nom, m in morceaux.items():
        mailles.append({'name': nom, 'primitives': [{'attributes': {k: ranger(a, k) for k, a in m.items() if k != 'indices'},
                                                      'indices': ranger(m['indices'].reshape(-1).astype(np.uint32), 'indices')}]})
        print(f"{nom} : {m['indices'].size // 3} triangles, {len(m['POSITION'])} sommets")
    j = {'asset': {'version': '2.0', 'generator': 'outils/mondes/glb.py'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(mailles)))}],
         'nodes': [{'name': m['name'], 'mesh': i} for i, m in enumerate(mailles)], 'meshes': mailles,
         'accessors': acces, 'bufferViews': vues, 'buffers': [{'byteLength': len(tampon)}]}
    t = json.dumps(j, separators=(',', ':')).encode()
    t += b' ' * (-len(t) % 4)
    open(chemin, 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(t) + len(tampon)) + struct.pack('<II', len(t), 0x4E4F534A) + t
                             + struct.pack('<II', len(tampon), 0x004E4942) + tampon)
    print(chemin, (28 + len(t) + len(tampon)) // 1024, 'Ko')


def ecrire_lisse(chemin, formes):
    """formes : {nom: (points, normales, coordonnées d'image ou None, triangles, ombre des creux)}."""
    morceaux = {}
    for nom, (p, n, uv, f, ombre) in formes.items():
        c = np.full((len(p), 4), 255, np.uint8)
        c[:, 0] = (np.asarray(ombre) * 255).round()  # l'ombre dans le rouge, le reste à 1
        morceaux[nom] = {'POSITION': p.astype(np.float32), 'NORMAL': n.astype(np.float32), 'COLOR_0': c, 'indices': np.asarray(f)}
        if uv is not None:
            morceaux[nom]['TEXCOORD_0'] = uv.astype(np.float32)
    _fichier(chemin, morceaux)
