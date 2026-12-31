# mailles.py (Blender) source.gltf sortie_dossier modeles.json [clé] : les remplaçants d'anciens modèles, tirés d'un scan
# Poly Haven. Chaque remplaçant prend la place et la boîte de l'ancien, au plus près sans déformer la pierre, avec ses
# triangles (pas plus), sans image : la matière vient du jeu. blender -b -P mailles.py -- source.gltf sortie modeles.json rochers
import bmesh, bpy, json, os, sys
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'nature'))
from glb import ecrire
a = sys.argv[sys.argv.index('--') + 1:]
SOURCE, SORTIE, LISTE = a[0], a[1], json.load(open(a[2]))[a[3]]
FOND = LISTE.pop('_dessous', None)
BORD = np.zeros((1, 3))
os.makedirs(SORTIE, exist_ok=True)

def charger():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SOURCE, import_shading='SMOOTH', merge_vertices=True)
    o = [x for x in bpy.data.objects if x.type == 'MESH'][0]
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    if FOND:
        boucher(o)
    return o

# Un scan est ouvert dessous. Penché, son bord sortirait de terre : on le ferme d'une face plate, peinte d'un carré de
# pierre pleine pris dans son image (« _dessous » : centre et demi-côté, en uv glTF).
def boucher(o):
    bm = bmesh.new(); bm.from_mesh(o.data); uv = bm.loops.layers.uv.active
    global BORD
    BORD = np.array([v.co[:] for e in bm.edges if e.is_boundary for v in e.verts])
    neuves = bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)['faces']
    pts = np.array([[v.co.x, v.co.y] for f in neuves for v in f.verts]); c = (pts.max(0) + pts.min(0)) / 2; r = (pts.max(0) - pts.min(0)).max() / 2
    cu, d = np.array([FOND['centre_uv'][0], 1 - FOND['centre_uv'][1]]), FOND['demi']
    for f in neuves:
        for l in f.loops:
            q = cu + (np.array([l.vert.co.x, l.vert.co.y]) - c) / r * d; l[uv].uv = (q[0], q[1])
    bmesh.ops.triangulate(bm, faces=neuves); bm.to_mesh(o.data); bm.free()
    print('DESSOUS', len(neuves), 'faces ajoutées', flush=True)

def rotation(penche, sens, cap):
    a, b, c = np.radians([penche, sens, cap]); ca, sa = np.cos(a), np.sin(a)
    axe = np.array([np.cos(b), 0, np.sin(b)]); K = np.array([[0, -axe[2], axe[1]], [axe[2], 0, -axe[0]], [-axe[1], axe[0], 0]])
    R = np.eye(3) + sa * K + (1 - ca) * K @ K
    Y = np.array([[np.cos(c), 0, np.sin(c)], [0, 1, 0], [-np.sin(c), 0, np.cos(c)]])
    return Y @ R

# Le scan n'a pas les proportions de l'ancien. On le tourne, et on le penche d'au plus « penche_max » degrés, jusqu'à ce que
# sa part au-dessus de son bord du dessous ressemble le plus à la boîte de l'ancien ; ce bord reste toujours sous terre
# (y = 0 est le sol de l'ancien modèle). Puis on l'étire, sans dépasser « etirement_max » d'un axe à l'autre : la pierre ne se déforme pas.
def ajuster(co, cmi, cma, penche_max, etirement_max):
    enfoui = 0.5 * cmi[1]  # le bord du dessous, à la moitié de ce que l'ancien avait sous terre : il ne sort pas dans une pente
    ech = co[::max(1, len(co) // 3000)]; cible = np.array([cma[0] - cmi[0], cma[1] - enfoui, cma[2] - cmi[2]]); mieux = (9e9,)
    for penche in range(0, penche_max + 1, 5):
        for sens in range(0, 360 if penche else 1, 15):
            for cap in range(0, 180, 10):
                R = rotation(penche, sens, cap); x = ech @ R.T; bord = (BORD_JEU @ R.T)[:, 1].max()
                k = cible / np.array([np.ptp(x[:, 0]), x[:, 1].max() - bord, np.ptp(x[:, 2])])
                if k.max() / k.min() < mieux[0] - 1e-3: mieux = (k.max() / k.min(), R, k, (penche, sens, cap))
    _, R, k, angles = mieux; g = np.exp(np.log(k).mean()); k = np.clip(k, g / etirement_max ** .5, g * etirement_max ** .5)
    x = co @ R.T; bord = (BORD_JEU @ R.T)[:, 1].max(); c = (x.max(0) + x.min(0)) / 2
    depart = np.array([c[0], bord, c[2]]); arrivee = np.array([(cmi[0] + cma[0]) / 2, enfoui, (cmi[2] + cma[2]) / 2])
    print('POSE penche, sens, cap', angles, 'étirement', (k / k.min()).round(2), flush=True)
    return R, k, depart, arrivee

POSES = {}
PENCHE_MAX = int(os.environ.get("PENCHE_MAX", 25))

def sortir(nom, r):
    o = charger()
    n0 = len(o.data.polygons) and sum(len(p.vertices) - 2 for p in o.data.polygons)
    m = o.modifiers.new('d', 'DECIMATE'); m.ratio = min(1.0, r['triangles'] / n0); m.use_collapse_triangulate = True
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); e.calc_loop_triangles(); W = np.array(o.matrix_world)
    nl = len(e.loops); vi = np.empty(nl, int); e.loops.foreach_get('vertex_index', vi)
    co = np.empty(len(e.vertices) * 3); e.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
    uv = np.empty(nl * 2); e.uv_layers[0].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)
    T = np.empty(len(e.loop_triangles) * 3, int); e.loop_triangles.foreach_get('loops', T); T = T.reshape(-1, 3)
    jeu = lambda q: (lambda w: np.c_[w[:, 0], w[:, 2], -w[:, 1]])(np.c_[q, np.ones(len(q))] @ W.T)  # repère du jeu : y en haut
    co = jeu(co); global BORD_JEU; BORD_JEU = jeu(BORD)
    cmi, cma = np.array(r['min']), np.array(r['max'])
    if r.get('comme') in POSES:  # la version lointaine garde la pose et la taille du modèle complet
        pose = POSES[r['comme']]
    else:
        pose = ajuster(co, cmi, cma, r.get('penche_max', PENCHE_MAX), r.get('etirement_max', 1.3))
    POSES[nom] = pose; R, k, depart, arrivee = pose
    co = (co @ R.T - depart) * k + arrivee
    V = co[vi]; cle = np.round(np.c_[V, uv], 5); _, ix, inv = np.unique(cle, axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel(); F = inv[T]; P = V[ix]; U = uv[ix].copy(); U[:, 1] = 1 - U[:, 1]
    fn = np.cross(co[vi[T[:, 1]]] - co[vi[T[:, 0]]], co[vi[T[:, 2]]] - co[vi[T[:, 0]]]); N = np.zeros_like(co)
    for k in range(3): np.add.at(N, vi[T[:, k]], fn)
    N /= np.linalg.norm(N, axis=1)[:, None] + 1e-9
    ecrire(os.path.join(SORTIE, nom + '.glb'), [dict(P=P, N=N[vi][ix], UV=U, F=F, nom=r.get('matiere', nom))], r.get('matiere', nom))
    print('REMPLACANT', nom, 'triangles', n0, '->', len(F), 'boîte', co.min(0).round(2), co.max(0).round(2), 'ancienne', cmi, cma, flush=True)

for nom, r in LISTE.items():
    sortir(nom, r)
