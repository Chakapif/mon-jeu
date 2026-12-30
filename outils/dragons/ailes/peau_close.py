"""Une seule peau close autour de toutes les pièces d'un .blend (corps de la base, tête et pointes de Cethiel) : les
surfaces sont posées dans une grille de voxels, les fentes plus étroites que FERME sont refermées, l'intérieur est
rempli depuis le dehors, puis la surface est retirée (marching cubes) et adoucie. Le relief fin revient à la cuisson.

    [VOXEL=0.04] [FERME=0.12] [FERME2=0.35] [RETRAIT=0.06] [COQUE=0.03] [OBJETS=bete,tete]
    [GARDER="tete:(M == 1) & ((Y < -1.9) | (Z > 8.1))"] python3 peau_close.py <assemble.blend> <sortie.blend>

Deux fermetures : FERME referme les fentes fines sans empâter le relief ; FERME2, plus large, bouche les trous des pièces
ouvertes (jointures des pattes, nuque), enfoncé de RETRAIT sous la peau pour ne pas souder les creux voisins.
GARDER : faces d'un objet laissées telles quelles, hors de la grille (expression numpy sur M, l'indice du matériau, et
X, Y, Z, le centre des faces) ; elles sortent dans l'objet « garde », qui chevauche la peau : la tête de Cethiel garde
ses dents, ses défenses et sa crête sans être empâtée.

Les objets d'origine restent dans le fichier (cachés au rendu) : ce sont les sources de la cuisson.
"""
import bpy, sys, os, time, numpy as np
from scipy import ndimage as nd
from skimage import measure
t0 = time.time()
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
VOX = float(os.environ.get("VOXEL", "0.04")); FERME = float(os.environ.get("FERME", "0.12"))
obs = [bpy.data.objects[n] for n in os.environ.get("OBJETS", "bete,tete").split(",") if n in bpy.data.objects]
GARDER = os.environ.get("GARDER", "tete:(M == 1) & ((Y < -1.9) | (Z > 8.1))")
gnom, gexpr = GARDER.split(":", 1) if GARDER else ("", "")
dg = bpy.context.evaluated_depsgraph_get(); P = []
rng = np.random.default_rng(0)
for o in obs:
    me = o.evaluated_get(dg).to_mesh(); me.calc_loop_triangles()
    V = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", V); V = V.reshape(-1, 3)
    mw = np.array(o.matrix_world); V = V @ mw[:3, :3].T + mw[:3, 3]
    F = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get("vertices", F); F = F.reshape(-1, 3)
    if o.name == gnom:
        # faces gardées : copiées telles quelles dans « garde », retirées de la grille
        tp = np.empty(len(me.loop_triangles), int); me.loop_triangles.foreach_get("polygon_index", tp)
        C = np.array([p.center for p in o.data.polygons]) @ mw[:3, :3].T + mw[:3, 3]
        M = np.array([p.material_index for p in o.data.polygons]); X, Y, Z = C.T
        gp = np.asarray(eval(gexpr), bool)
        g = o.copy(); g.data = o.data.copy(); g.name = g.data.name = "garde"; bpy.context.scene.collection.objects.link(g)
        import bmesh
        bm = bmesh.new(); bm.from_mesh(g.data); bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not gp[f.index]], context="FACES"); bm.to_mesh(g.data); bm.free()
        # AUSSI : faces gardées qui entrent quand même dans la grille (bande de recouvrement : la peau passe sous le
        # bord de la tête gardée, et le bord ne s'ouvre pas quand le cou plie)
        aussi = np.asarray(eval(os.environ["AUSSI"]), bool) if os.environ.get("AUSSI") else np.zeros_like(gp)
        F = F[~gp[tp] | aussi[tp]]
        print("gardé de", o.name, int(gp.sum()), "faces")
    o.evaluated_get(dg).to_mesh_clear()
    T = V[F]; aire = 0.5 * np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1)
    n = np.maximum(1, np.ceil(aire / (VOX * VOX * 0.1)).astype(int))   # assez de points pour ne laisser aucun voxel vide
    k = np.repeat(np.arange(len(F)), n); u, v = rng.random(len(k)), rng.random(len(k)); s = u + v > 1; u[s], v[s] = 1 - u[s], 1 - v[s]
    P.append(T[k, 0] + u[:, None] * (T[k, 1] - T[k, 0]) + v[:, None] * (T[k, 2] - T[k, 0])); P.append(V[np.unique(F)])
P = np.concatenate(P)
m = int(np.ceil(max(FERME, float(os.environ.get("FERME2", "0.35"))) / VOX)) + 3
o0 = P.min(0) - m * VOX; dims = np.ceil((P.max(0) - o0) / VOX).astype(int) + m + 1
G = np.zeros(dims, bool); ij = np.floor((P - o0) / VOX).astype(int); G[tuple(ij.T)] = True
print("grille", dims, "points", len(P), "%.0f s" % (time.time() - t0))
# fermeture par distances (plus douce que des voxels pleins) : gonfler de FERME, remplir depuis le dehors, dégonfler de
# FERME ; une fine coque autour des surfaces d'origine garde dents, griffes et pointes minces.
dsurf = nd.distance_transform_edt(~G) * VOX
dehors = nd.label(dsurf > FERME)[0]; dehors = dehors == dehors[0, 0, 0]
sd = (nd.distance_transform_edt(~dehors) - nd.distance_transform_edt(dehors)) * VOX
champ = np.maximum(sd - FERME + VOX, float(os.environ.get("COQUE", str(VOX * 0.8))) - dsurf)
FERME2, RETRAIT = float(os.environ.get("FERME2", "0.35")), float(os.environ.get("RETRAIT", "0.06"))
if FERME2 > FERME:
    dehors = nd.label(dsurf > FERME2)[0]; dehors = dehors == dehors[0, 0, 0]
    sd = (nd.distance_transform_edt(~dehors) - nd.distance_transform_edt(dehors)) * VOX
    champ = np.maximum(champ, sd - FERME2 - RETRAIT)
    del sd, dehors
print("champ fait, %.0f s" % (time.time() - t0))
lab, nl = nd.label(champ > 0); tailles = np.bincount(lab.ravel()); tailles[0] = 0
champ[(lab != tailles.argmax()) & (champ > 0)] = -VOX   # une seule pièce
Vm, Fm, _, _ = measure.marching_cubes(champ.astype("f4"), 0.0)
Vm = Vm * VOX + o0
# lissage de Taubin : efface les marches des voxels sans faire fondre la forme
import scipy.sparse as sp
nv = len(Vm); E = np.r_[Fm[:, [0, 1]], Fm[:, [1, 2]], Fm[:, [2, 0]]]
A = sp.csr_matrix((np.ones(len(E) * 2), (np.r_[E[:, 0], E[:, 1]], np.r_[E[:, 1], E[:, 0]])), (nv, nv)); A.data[:] = 1
L = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
for _ in range(int(os.environ.get("TAUBIN", "25"))):
    Vm = Vm + 0.5 * (L @ Vm - Vm); Vm = Vm - 0.53 * (L @ Vm - Vm)
vol = (np.einsum("ij,ij->i", Vm[Fm[:, 0]], np.cross(Vm[Fm[:, 1]], Vm[Fm[:, 2]])) / 6).sum()
if vol < 0: Fm = Fm[:, ::-1]
me = bpy.data.meshes.new("peau"); me.from_pydata(Vm.tolist(), [], Fm.tolist()); me.update()
for p in me.polygons: p.use_smooth = True
op = bpy.data.objects.new("peau", me); bpy.context.scene.collection.objects.link(op)
gris = bpy.data.materials.new("peau_grise"); gris.use_nodes = True; me.materials.append(gris)
for o in obs: o.hide_render = o.name != "garde"
print("peau close", len(Vm), "sommets", len(Fm), "faces, %.0f s" % (time.time() - t0))
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[2])
