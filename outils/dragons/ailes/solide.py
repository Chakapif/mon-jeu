"""Ferme une bête sans ailes par voxels : surface d'origine, solide sans trous, bouchons aux coupes.

    AILE="..." [RG=14] [BOUCHON=0.05] [CAP=1] [GARROT=x,z] python3 solide.py <scene.gltf> <sortie.npz> [voxel] [retrait]

Première piste, gardée pour mémoire : sur les maillages faits par outil de génération, le solide sort trop mou (bosses aux épaules).
"""
import bpy, sys, os, numpy as np, time
from scipy import ndimage as nd
from skimage import measure
src, out = sys.argv[1], sys.argv[2]
VOX = float(sys.argv[3]) if len(sys.argv) > 3 else 0.002
t0 = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ms = [o for o in bpy.context.scene.objects if o.type == 'MESH']
dg = bpy.context.evaluated_depsgraph_get()
V, F, UV = [], [], []
n0 = 0
for o in ms:
    me = o.evaluated_get(dg).to_mesh(); me.calc_loop_triangles()
    v = np.empty(len(me.vertices) * 3, 'f4'); me.vertices.foreach_get('co', v); v = v.reshape(-1, 3)
    mw = np.array(o.matrix_world); v = v @ mw[:3, :3].T + mw[:3, 3]
    f = np.empty(len(me.loop_triangles) * 3, 'i4'); me.loop_triangles.foreach_get('vertices', f); f = f.reshape(-1, 3)
    lo = np.empty(len(me.loop_triangles) * 3, 'i4'); me.loop_triangles.foreach_get('loops', lo)
    uv = np.empty(len(me.loops) * 2, 'f4'); me.uv_layers[0].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)[lo].reshape(-1, 3, 2)
    V.append(v); F.append(f + n0); UV.append(uv); n0 += len(v)
V, F, UV = np.concatenate(V), np.concatenate(F), np.concatenate(UV)
c = V[F].mean(1)
X, Y, Z = c.T
REGLE = os.environ.get("AILE", "(np.abs(Y) > 0.095) & (Z > -0.04) & (X > 0.05) & (X < 0.37) | (np.abs(Y) > 0.07) & (Z > -0.03) & (X > 0.17) & (X < 0.36)")
aile = eval(REGLE, {"np": np, "X": X, "Y": Y, "Z": Z})
print("faces", len(F), "ailes", aile.sum(), "%.0fs" % (time.time() - t0))
# bord des coupes : sommets (par position) partagés entre une face retirée et une face gardée
cle = lambda f: set(map(tuple, np.round(V[np.unique(f)] / 1e-5).astype(np.int64)))
kd, kg = cle(F[aile]), cle(F[~aile])
commun = np.array(sorted(kd & kg), float) * 1e-5
coupe = commun if len(commun) else c[aile]
print("bord des coupes", len(coupe))
F, UV = F[~aile], UV[~aile]
# morceaux isolés : on garde ce qui touche le corps plus tard (le solide décide)
lo, hi = V[np.unique(F)].min(0) - 0.03, V[np.unique(F)].max(0) + 0.03
shape = np.ceil((hi - lo) / VOX).astype(int) + 1
print("grille", shape, shape.prod() / 1e6, "M")
# échantillons denses sur les triangles
A = V[F]
aire = np.linalg.norm(np.cross(A[:, 1] - A[:, 0], A[:, 2] - A[:, 0]), axis=1) / 2
n = np.maximum(1, np.ceil(aire / (VOX * VOX * 0.25)).astype(int))
idx = np.repeat(np.arange(len(F)), n)
r = np.random.default_rng(0).random((len(idx), 2)).astype('f4')
m = r.sum(1) > 1; r[m] = 1 - r[m]
P = A[idx, 0] + r[:, :1] * (A[idx, 1] - A[idx, 0]) + r[:, 1:] * (A[idx, 2] - A[idx, 0])
occ = np.zeros(shape, bool)
g = np.round((P - lo) / VOX).astype(int); occ[g[:, 0], g[:, 1], g[:, 2]] = True
del P, g, idx, r
print("échantillons faits %.0fs" % (time.time() - t0))
dext = nd.distance_transform_edt(~occ)   # distance à la surface, en voxels

def exterieur(plein):
    lab, nl = nd.label(~plein)
    bord = np.unique(np.r_[lab[0].ravel(), lab[-1].ravel(), lab[:, 0].ravel(), lab[:, -1].ravel(), lab[:, :, 0].ravel(), lab[:, :, -1].ravel()])
    return np.isin(lab, bord[bord > 0])

RG = float(os.environ.get('RG', '14'))
ext_g = exterieur(dext <= RG)
EXTRA = float(sys.argv[4]) if len(sys.argv) > 4 else 6.0
phi_g = nd.distance_transform_edt(~ext_g) - RG - EXTRA
gc = np.round((coupe - lo) / VOX).astype(int); gc = np.clip(gc, 0, shape - 1)
mk = np.zeros(shape, bool); mk[gc[:, 0], gc[:, 1], gc[:, 2]] = True
dk = nd.distance_transform_edt(~mk) * VOX
bouchon = (~ext_g) & (dk < float(os.environ.get('BOUCHON', '0.05')))
ext_f = exterieur((dext <= 2.0) | bouchon)
coque = dext <= 2.0
libre = np.zeros(shape, 'u1')
for ax in range(3):
    c1 = np.cumsum(coque, axis=ax) == 0                      # rien avant, dans ce sens
    c2 = np.flip(np.cumsum(np.flip(coque, ax), axis=ax), ax) == 0
    libre += c1.astype('u1') + c2.astype('u1')
    del c1, c2
vu = libre >= int(os.environ.get('LIBRE', '2'))
dedans = (~ext_f) | ((~vu) & (~ext_g))
print("dedans", dedans.sum(), "fin", (~ext_f).sum())
phi_p = nd.distance_transform_edt(dedans) - nd.distance_transform_edt(~dedans) - 2.0
print("intérieur fin", (~ext_f).sum(), "gros", (~ext_g).sum())
PB = float(os.environ.get('BOUCHON', '0.05')); w = np.clip((PB - dk) / 0.02, 0, 1)
phi = np.maximum(phi_p, w * phi_g + (1 - w) * phi_p)
# dos : hauteur de l'échine mesurée hors de la zone des ailes (sans les épines), reliée d'un trait au-dessus
ix = np.arange(shape[0]) * VOX + lo[0]; iy = np.arange(shape[1]) * VOX + lo[1]; iz = np.arange(shape[2]) * VOX + lo[2]
centre = np.abs(iy) < 0.015
zb = np.full(shape[0], np.nan)
zone = (dk.min(axis=(1, 2)) < 0.075)
for i in range(shape[0]):
    if zone[i]: continue
    s_ = nd.binary_opening(phi[i][centre] > 0, iterations=4)
    hauts = [iz[np.flatnonzero(c)[-1]] for c in s_ if c.any()]
    if hauts: zb[i] = np.median(hauts)
ok = ~np.isnan(zb); zb = np.interp(ix, ix[ok], zb[ok])
GARROT = [float(x) for x in os.environ.get('GARROT', '0.30,-0.035').split(',')]
if zone.any():
    a_, b_ = np.flatnonzero(zone)[[0, -1]]
    zb[zone] = np.interp(ix[zone], [ix[a_], GARROT[0], ix[b_]], [zb[a_], GARROT[1], zb[b_]])
zi = np.flatnonzero(zone); bosse = np.zeros(shape[0])
if len(zi): u = (ix - ix[zi[0]]) / max(ix[zi[-1]] - ix[zi[0]], 1e-6); bosse = np.where(zone, 0.012 * np.sin(np.pi * np.clip(u, 0, 1)), 0)
zb = zb + bosse
print("échine", [(round(float(ix[i]), 2), round(float(zb[i]), 3)) for i in range(0, shape[0], 25)])
w2 = np.clip((0.07 - dk) / 0.025, 0, 1) * float(os.environ.get('CAP', '1'))
cap = (zb[:, None, None] - 2.5 * iy[None, :, None] ** 2 - iz[None, None, :]) / VOX
phi = np.where(w2 > 0, np.minimum(phi, w2 * cap + (1 - w2) * 60), phi)
phi = nd.gaussian_filter(phi.astype('f4'), 0.8)
np.save(out.replace('.npz','_phi.npy'), phi.astype('f2')); np.save(out.replace('.npz','_grille.npy'), np.r_[lo, VOX])
print("solide fait %.0fs" % (time.time() - t0))
vs, fs, _, _ = measure.marching_cubes(phi, 0.0)
vs = vs * VOX + lo
fs = fs[:, ::-1]
print("cubes", len(vs), len(fs))
# garder le plus gros morceau
lab = measure.label  # inutile
import scipy.sparse as sp
nv = len(vs); e = np.r_[fs[:, [0, 1]], fs[:, [1, 2]]]
G = sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(nv, nv))
k, cc = sp.csgraph.connected_components(G, directed=False)
gros = np.bincount(cc).argmax(); garde = cc[fs[:, 0]] == gros
print("morceaux", k)
fs = fs[garde]
u, inv = np.unique(fs, return_inverse=True); vs = vs[u]; fs = inv.reshape(-1, 3)
np.savez_compressed(out, V=V, F=F, UV=UV, Vs=vs.astype('f4'), Fs=fs.astype('i4'), coupe=coupe)
print("fini", len(fs), "%.0fs" % (time.time() - t0))
