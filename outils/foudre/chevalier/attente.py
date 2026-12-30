"""attente.py corps.glb : « attente », sa pose d'origine (les deux mains sur l'épée plantée), qui respire à peine ; « a_terre » ; et la course calmée."""
import json, struct, sys, numpy as np
from au_sol import lire
f = sys.argv[1]; j, B = lire(f); B = bytearray(B); N = j['nodes']; O = sorted({x for s in j['skins'] for x in s['joints']}); DUREE, PAS = 4.0, 9
def ajoute(a, t, mm=False):
    while len(B) % 4: B.append(0)
    a = np.asarray(a, '<f4'); j['bufferViews'].append(dict(buffer=0, byteOffset=len(B), byteLength=a.nbytes)); B.extend(a.tobytes()); d = dict(bufferView=len(j['bufferViews']) - 1, componentType=5126, count=len(a), type=t)
    if mm: d |= dict(min=[float(a.min())], max=[float(a.max())])
    j['accessors'].append(d); return len(j['accessors']) - 1
def fois(p, q): x, y, z, w = p; a, b, c, d = q; return [w*a+x*d+y*c-z*b, w*b-x*c+y*d+z*a, w*c+x*b-y*a+z*d, w*d-x*a-y*b-z*c]
T = np.linspace(0, DUREE, PAS); t = ajoute(T[:, None], 'SCALAR', True); A = dict(name='attente', channels=[], samplers=[])
def piste(i, chemin, v, sorte): A['samplers'].append(dict(input=t, output=ajoute(v, sorte), interpolation='LINEAR')); A['channels'].append(dict(sampler=len(A['samplers']) - 1, target=dict(node=i, path=chemin)))
for i in O:
    q = N[i].get('rotation', [0, 0, 0, 1]); nom = N[i]['name']; s = np.sin(2 * np.pi * T / DUREE)
    angle = np.radians({'chest': 1.1, 'spine': .6, 'head': -.8}.get(nom, 0)) * s
    piste(i, 'rotation', [fois(q, [np.sin(a / 2), 0, 0, np.cos(a / 2)]) for a in angle], 'VEC4')
    if nom == 'hips': piste(i, 'translation', np.array(N[i].get('translation', [0, 0, 0])) + np.outer(s, [0, .015, 0]), 'VEC3')
N_ANIM = {x['name']: x for x in j['animations']}
def lis(k): a = j['accessors'][k]; o = j['bufferViews'][a['bufferView']]['byteOffset'] + a.get('byteOffset', 0); n = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4}[a['type']]; return o, np.frombuffer(bytes(B[o:o + a['count'] * n * 4]), '<f4').reshape(-1, n).copy()
# À terre : accroupi, l'épée en travers, tiré du geste où il se relève (à 1,4 s), et le souffle court.
S_ = N_ANIM['releve']; A2 = dict(name='a_terre', channels=[], samplers=[]); T2 = np.linspace(0, 2.4, PAS); t2 = ajoute(T2[:, None], 'SCALAR', True); s2 = np.sin(2 * np.pi * T2 / 2.4)
for c in S_['channels']:
    x = S_['samplers'][c['sampler']]; _, temps = lis(x['input']); _, v = lis(x['output']); k = int(np.abs(temps[:, 0] - 1.4).argmin()); nom = N[c['target']['node']]['name']; rot = c['target']['path'] == 'rotation'
    if rot: angle = np.radians({'chest': 3.0, 'spine': 1.5}.get(nom, 0)) * s2; v = [fois(v[k], [np.sin(a / 2), 0, 0, np.cos(a / 2)]) for a in angle]
    else: v = np.repeat(v[k][None], PAS, 0)
    A2['samplers'].append(dict(input=t2, output=ajoute(v, 'VEC4' if rot else 'VEC3'), interpolation='LINEAR')); A2['channels'].append(dict(sampler=len(A2['samplers']) - 1, target=dict(c['target'])))
# La course : ces gestes viennent d'un corps aux jambes courtes, le rebond du bassin serait énorme.
for c in N_ANIM['course']['channels']:
    if c['target']['path'] == 'translation' and N[c['target']['node']]['name'] == 'hips':
        o, v = lis(N_ANIM['course']['samplers'][c['sampler']]['output']); print('course, bassin de', v[:, 1].min().round(2), 'à', v[:, 1].max().round(2)); v[:, 1] = v[:, 1].min() + .3 * (v[:, 1] - v[:, 1].min()); B[o:o + v.nbytes] = v.astype('<f4').tobytes()
j['animations'] = [x for x in j['animations'] if x['name'] not in ('attente', 'a_terre', 'releve')] + [A, A2]; B += b'\0' * (-len(B) % 4); j['buffers'][0]['byteLength'] = len(B); x = json.dumps(j, separators=(',', ':')).encode(); x += b' ' * (-len(x) % 4)
open(f, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(x) + len(B)) + struct.pack('<I4s', len(x), b'JSON') + x + struct.pack('<I4s', len(B), b'BIN\0') + bytes(B)); print('ATTENTE', len(O), 'os')
