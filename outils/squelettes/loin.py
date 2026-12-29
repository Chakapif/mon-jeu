"""loin.py modele.glb… : ajoute à un ennemi fini sa version simple, le maillage « Loin » : mêmes os, une seule matière.
Environ 2 600 à 3 300 triangles. Le jeu la montre à partir de 15 m ; plus près, elle ne fait que l'ombre. Écrit dans le même fichier ; relancé, il la refait.
   python3 outils/squelettes/loin.py assets/creatures/squelettes/*.glb
Règle aussi l'import de chaque modèle (distances, ombres), s'il a déjà son fichier .import."""
import json, os, re, sys
import bpy, bmesh, numpy as np   # bpy d'abord : c'est lui qui apporte bmesh

# Triangles pour l'arme et ce qu'il porte, la tête et son casque, puis le reste. À part : souder la peau écraserait une lame.
PARTS = {'objets': 400, 'tete': 700, 'corps': 1500}
OBJETS = ('Arme', 'Bouclier', 'Arc', 'Corde', 'Fleche', 'Carquois', 'Baton', 'Epee', 'Fourreau')
TETE = ('Head', 'Helmet')
DISTANCE = 15.0      # m : en deçà, le corps détaillé
ENSEMBLE = 0.3       # m : juste avant la limite, les deux se voient. Godot mesure jusqu'au milieu de chaque maillage, à quelques
                     # centimètres près : sans cela, l'ennemi disparaîtrait entre les deux. Pas de « margin », pour la même raison :
                     # un ennemi apparu dans cette marge resterait invisible.
A_PART = ('Eyes', 'Loin', 'Ombre')
T = {5120: 'i1', 5121: 'u1', 5122: 'i2', 5123: 'u2', 5125: 'u4', 5126: 'f4'}
C = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


def lire(f):
    b = open(f, 'rb').read(); k = int.from_bytes(b[12:16], 'little')
    return json.loads(b[20:20 + k]), bytearray(b[28 + k:28 + k + int.from_bytes(b[20 + k:24 + k], 'little')])


def acces(j, o, i):
    a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]; t = np.dtype(T[a['componentType']]); n = C[a['type']]
    d = v.get('byteOffset', 0) + a.get('byteOffset', 0); pas = v.get('byteStride', t.itemsize * n)
    x = np.lib.stride_tricks.as_strided(np.frombuffer(bytes(o[d:d + pas * (a['count'] - 1) + t.itemsize * n]), 'u1'), (a['count'], t.itemsize * n), (pas, 1))
    x = np.ascontiguousarray(x).view(t).reshape(a['count'], n)
    return x / np.iinfo(t).max if a.get('normalized') else x


def part(nom):
    return 'objets' if nom in OBJETS else 'tete' if nom in TETE else 'corps'


def corps(j, o, laquelle):
    """Les morceaux d'une des PARTS, jamais les yeux : points, triangles, images, os."""
    P, F, U, W, k = [], [], [], [], 0
    nos = len(j['skins'][0]['joints'])
    for n in j['nodes']:
        if 'mesh' not in n or n['name'].startswith(A_PART) or part(n['name']) != laquelle: continue
        for p in j['meshes'][n['mesh']]['primitives']:
            a = p['attributes']; v = acces(j, o, a['POSITION']).astype(float); w = np.zeros((len(v), nos))
            J, G = acces(j, o, a['JOINTS_0']).astype(int), acces(j, o, a['WEIGHTS_0']).astype(float)
            for c in range(4): np.add.at(w, (np.arange(len(v)), J[:, c]), G[:, c])
            P.append(v); U.append(acces(j, o, a['TEXCOORD_0']).astype(float)); W.append(w)
            F.append(acces(j, o, p['indices']).reshape(-1, 3).astype(int) + k); k += len(v)
    return np.concatenate(P), np.concatenate(F), np.concatenate(U), np.concatenate(W)


def simplifier(P, F, U, W, voulu, souder):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _, un, q = np.unique(np.round(P, 5), axis=0, return_index=True, return_inverse=True); q = q.ravel()   # les coutures se referment
    G = q[F]; bon = (G[:, 0] != G[:, 1]) & (G[:, 1] != G[:, 2]) & (G[:, 0] != G[:, 2]); G, uv = G[bon], U[F[bon]]
    me = bpy.data.meshes.new('loin'); me.from_pydata(P[un].tolist(), [], G.tolist())
    me.uv_layers.new(name='UVMap').data.foreach_set('uv', uv.ravel()); me.shade_smooth()
    ob = bpy.data.objects.new('loin', me); bpy.context.scene.collection.objects.link(ob); w = W[un]
    for i in range(W.shape[1]):
        g = ob.vertex_groups.new(name=str(i))
        for v in np.nonzero(w[:, i] > .004)[0]: g.add([int(v)], float(w[v, i]), 'REPLACE')
    # La peau déchirée est faite de lambeaux séparés, qu'on ne peut pas simplifier un par un : on les soude de proche en proche,
    # d'un peu plus loin à chaque essai, jusqu'à atteindre le nombre voulu.
    d = ob.modifiers.new('moins', 'DECIMATE'); d.use_collapse_triangulate = True
    for ecart in (0, .0042, .0063, .0094, .0137) if souder else (0,):
        if ecart:
            b = bmesh.new(); b.from_mesh(me); bmesh.ops.remove_doubles(b, verts=b.verts, dist=ecart); b.to_mesh(me); b.free(); me.update()
        me.calc_loop_triangles(); d.ratio = min(1., voulu / len(me.loop_triangles))
        ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()); m = ev.to_mesh(); m.calc_loop_triangles()
        print('  soudé à', round(ecart * 1000, 1), 'mm :', len(m.loop_triangles), 'triangles', flush=True)
        if len(m.loop_triangles) <= voulu * 1.45 or not souder: break
        ev.to_mesh_clear()
    else: raise SystemExit('pas assez simplifié')
    V = np.array([v.co for v in m.vertices]); N = np.array([v.normal for v in m.vertices]); X = np.zeros((len(V), W.shape[1]))
    for v in m.vertices:
        for g in v.groups: X[v.index, g.group] = g.weight
    L = np.array([t.loops[:] for t in m.loop_triangles]); uv = np.array([x.uv for x in m.uv_layers[0].data]); vl = np.array([l.vertex_index for l in m.loops])
    cle = np.column_stack([vl, np.round(uv * 4096)]).astype(int); _, un, q = np.unique(cle, axis=0, return_index=True, return_inverse=True); vi = vl[un]
    return V[vi], q.ravel()[L], uv[un], N[vi], X[vi]


def ajouter(j, o, P, F, U, N, W):
    ordre = np.argsort(-W, axis=1)[:, :4]; g = np.take_along_axis(W, ordre, 1); g = g / np.maximum(g.sum(1, keepdims=True), 1e-9); ordre[g <= 0] = 0
    def vue(x, t, genre, but, **plus):
        while len(o) % 4: o.append(0)
        j['bufferViews'].append({'buffer': 0, 'byteOffset': len(o), 'byteLength': x.nbytes, 'target': but}); o.extend(x.tobytes())
        j['accessors'].append({'bufferView': len(j['bufferViews']) - 1, 'componentType': t, 'count': len(x), 'type': genre, **plus}); return len(j['accessors']) - 1
    P = P.astype('f4')
    a = {'POSITION': vue(P, 5126, 'VEC3', 34962, min=P.min(0).tolist(), max=P.max(0).tolist()), 'NORMAL': vue(N.astype('f4'), 5126, 'VEC3', 34962),
         'TEXCOORD_0': vue(U.astype('f4'), 5126, 'VEC2', 34962), 'JOINTS_0': vue(ordre.astype('u1'), 5121, 'VEC4', 34962), 'WEIGHTS_0': vue(g.astype('f4'), 5126, 'VEC4', 34962)}
    i = vue(F.ravel().astype('u2'), 5123, 'SCALAR', 34963)
    noms = [m['name'] for m in j['materials']]; matiere = next((k for k, m in enumerate(noms) if m.endswith('_troue')), 0)
    j['meshes'].append({'name': 'Loin', 'primitives': [{'attributes': a, 'indices': i, 'material': matiere}]})
    rig = next(n for n in j['nodes'] if n.get('name') == 'Rig')
    for nom in ('Loin', 'Ombre'):   # le même maillage deux fois : le corps de loin avec son ombre, et l'ombre seule de près
        j['nodes'].append({'mesh': len(j['meshes']) - 1, 'name': nom, 'skin': 0}); rig['children'].append(len(j['nodes']) - 1)


def enlever(j, o):
    """La version d'avant, si le script est déjà passé : elle est toujours à la fin du fichier."""
    if not any(n.get('name') == 'Loin' for n in j['nodes']): return
    rig = next(n for n in j['nodes'] if n.get('name') == 'Rig'); rig['children'] = rig['children'][:-2]; j['nodes'] = j['nodes'][:-2]; j['meshes'].pop()
    del o[j['bufferViews'][-6]['byteOffset']:]; j['bufferViews'] = j['bufferViews'][:-6]; j['accessors'] = j['accessors'][:-6]


def ecrire(f, j, o):
    while len(o) % 4: o.append(0)
    j['buffers'][0]['byteLength'] = len(o); t = json.dumps(j, ensure_ascii=False, separators=(',', ':')).encode(); t += b' ' * (-len(t) % 4)
    open(f, 'wb').write(b'glTF' + (2).to_bytes(4, 'little') + (28 + len(t) + len(o)).to_bytes(4, 'little') + len(t).to_bytes(4, 'little') + b'JSON' + t + len(o).to_bytes(4, 'little') + b'BIN\0' + bytes(o))


def regler_l_import(f, j):
    """Les réglages de Godot (fenêtre « Import avancé ») : ombre 0 = non, 1 = oui, 3 = l'ombre seulement."""
    if not os.path.exists(f + '.import'): return
    noeuds = {}
    for n in j['nodes']:
        if 'mesh' not in n: continue
        nom = n['name']; r = {'mesh_instance/cast_shadow': {'Ombre': 3, 'Loin': 1}.get(nom, 0)}
        if nom == 'Loin': r.update({'mesh_instance/visibility_range_begin': DISTANCE - ENSEMBLE})
        elif nom != 'Eyes': r.update({'mesh_instance/visibility_range_end': DISTANCE})
        noeuds['PATH:Rig/Skeleton3D/' + nom] = r
    s = open(f + '.import').read(); t = '_subresources=' + json.dumps({'nodes': noeuds}, indent=0, ensure_ascii=False)
    s, k = re.subn(r'^_subresources=.*?(?=^\w[\w/]*=|\Z)', lambda _: t + '\n', s, flags=re.M | re.S); assert k == 1, f
    open(f + '.import', 'w').write(s)


for f in sys.argv[1:]:
    j, o = lire(f); enlever(j, o); morceaux = []; avant = k = 0
    for nom, voulu in PARTS.items():
        P, F, U, W = corps(j, o, nom); V, G, uv, N, X = simplifier(P, F, U, W, voulu, nom == 'corps')
        ecart = max(np.abs(P.min(0) - V.min(0)).max(), np.abs(P.max(0) - V.max(0)).max())
        print(' ', nom, len(F), '->', len(G), 'triangles, bords à', round(ecart * 100, 1), 'cm', flush=True)
        assert ecart < .1, (f, nom, 'une partie a disparu')
        morceaux.append((V, G + k, uv, N, X)); k += len(V); avant += len(F)
    V, G, uv, N, X = (np.concatenate(x) for x in zip(*morceaux))
    ajouter(j, o, V, G, uv, N, X); ecrire(f, j, o); regler_l_import(f, j)
    print('LOIN', os.path.basename(f), avant, '->', len(G), 'triangles,', len(V), 'points,', os.path.getsize(f) // 1024, 'Ko', flush=True)
