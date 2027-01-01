#!/usr/bin/python3 -I
"""abimer.py <Skydown-modeles.pck> <dossier> : de quoi faire un petit paquet abîmé (essayer_noter.sh).
Trois modèles, montrés en premier : un absent, un coupé en deux, un bon."""
import gzip, json, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'livraison'))
import fabriquer

pck, sortie = sys.argv[1], Path(sys.argv[2])
rangs = {n.removeprefix('res://'): (o, t) for n, o, t, _ in fabriquer.lire_pck(pck, True)}
with open(pck, 'rb') as f:
    def lire(n):
        o, t = rangs[n]; f.seek(o); return f.read(t)
    m = next(m for m in json.loads(lire('modeles_a_noter/liste.json'))['modeles'] if m['id'].startswith('assets/kaykit'))
    d = lire(m['chemin'].removeprefix('res://')); plein = gzip.decompress(d)
    (sortie / 'm/bon.glb.gz').write_bytes(d); (sortie / 'm/coupe.glb.gz').write_bytes(d[:len(d) // 2])
    for n in rangs:
        court = n.rsplit('/', 1)[-1]
        if n.startswith('modeles_a_noter/images/') and court.encode() in plein: (sortie / 'images' / court).write_bytes(lire(n))
(sortie / 'liste.json').write_text(json.dumps({'modeles': [{**m, 'id': 'essai/' + n, 'tour': 0, 'chemin': f'res://modeles_a_noter/m/{n}.glb.gz'} for n in ('absent', 'coupe', 'bon')]}))
