"""Les plaques de Cethiel sur la peau close : le relief moyen de la peau du jeu (écailles des flancs, plaques du ventre et
du cou), mesuré au-dessus d'elle-même lissée, est reporté le long des normales de la peau neuve, au plus proche point.
La bête neuve étant posée sur les mêmes os, le plus proche point de Cethiel est au même endroit du corps.

    [LISSE=40] [FIN=4] [GAIN=1.0] [HMAX=0.15] [HMIN=-0.12] [DMAX=0.8] [EFFACE=0.5] [OS=base,back1,...]
    python3 plaques.py <peau.blend> <cethiel_repos.npz> <sortie.blend>

Le relief est pris entre deux lissages (FIN et LISSE) : ni le grain ni la forme, seulement les plaques. EFFACE adoucit
d'abord d'autant le relief moyen de la peau neuve là où les plaques se posent, pour qu'elles ne se noient pas dans les
bosses de la base. Seuls les os de OS en reçoivent (corps, cou, haut des pattes et de la queue) : pieds, griffes et bout
de queue gardent leur forme.

Les grandes pointes (plus hautes que HMAX) sont rabotées : elles sont déjà des pièces à part. La tête (os des mâchoires
et de la langue) n'est pas touchée ; plus loin que DMAX de la peau de Cethiel, rien ne bouge.
"""
import bpy, sys, os, numpy as np
import scipy.sparse as sp
from scipy.spatial import cKDTree
from scipy.sparse.csgraph import connected_components
bpy.ops.wm.open_mainfile(filepath=sys.argv[1])
cs = np.load(sys.argv[2])
LISSE, GAIN = int(os.environ.get("LISSE", "40")), float(os.environ.get("GAIN", "1.0"))
HMAX, HMIN, DMAX = float(os.environ.get("HMAX", "0.15")), float(os.environ.get("HMIN", "-0.12")), float(os.environ.get("DMAX", "0.8"))
CV, CF, CM, CW, noms = cs["V"], cs["F"], cs["M"], cs["W"], np.array([str(x) for x in cs["noms"]])
# soudure par position (le glTF coupe la peau aux coutures d'UV), puis lissage de la peau soudée
_, sd = np.unique(np.round(CV / 1e-5).astype(np.int64), axis=0, return_inverse=True); sd = sd.ravel()
nc = sd.max() + 1; F = sd[CF]
E = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
A = sp.csr_matrix((np.ones(len(E) * 2), (np.r_[E[:, 0], E[:, 1]], np.r_[E[:, 1], E[:, 0]])), (nc, nc)); A.data[:] = 1
Mo = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
V = np.zeros((nc, 3)); np.add.at(V, sd, CV); V /= np.bincount(sd, minlength=nc)[:, None]
W = np.zeros((nc, CW.shape[1])); W[sd] = CW
L = V.copy(); FIN = int(os.environ.get("FIN", "4"))
for i in range(LISSE):
    L = 0.5 * L + 0.5 * (Mo @ L)
    if i + 1 == FIN: Vf = L.copy()
if FIN <= 0: Vf = V
fn = np.cross(L[F[:, 1]] - L[F[:, 0]], L[F[:, 2]] - L[F[:, 0]]); N = np.zeros((nc, 3))
for k in range(3): np.add.at(N, F[:, k], fn)
N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
h = np.clip(((Vf - L) * N).sum(1), HMIN, HMAX)
# seulement le corps : la plus grande pièce soudée, matériau du corps, hors mâchoires et langue
_, lab = connected_components(A, directed=False); grand = lab == np.bincount(lab).argmax()
corps = np.zeros(nc, bool); corps[F[CM == 0].ravel()] = True
tete = np.isin(noms[W.argmax(1)], ["jaw_upper", "jaw_lower", "tongue"])
OSP = os.environ.get("OS", "base,back1,back2,neck1,neck2,neck3,tail1,tail2,leg_front_shoulder,leg_front_upper,leg_back_hip,leg_back_upper").split(",")
dom = noms[W.argmax(1)]
tout = grand & corps & ~tete
ok = tout & np.isin(dom, OSP + [n.replace("_", ".") for n in OSP] + [n + s for n in OSP for s in (".L", ".R", "_L", "_R", "_l", "_r")])
print("Cethiel : %d sommets de corps, relief de %.2f à %.2f" % (ok.sum(), h[ok].min(), h[ok].max()))
arbre = cKDTree(L[tout]); hs = h[tout]; oks = ok[tout].astype(float)
o = bpy.data.objects["peau"]; me = o.data
P = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", P); P = P.reshape(-1, 3)
Pn = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("normal", Pn); Pn = Pn.reshape(-1, 3)
# la peau neuve : son relief moyen adouci là où les plaques se posent
EFF = float(os.environ.get("EFFACE", "0.5"))
Fp = np.empty(len(me.polygons) * 3, int); me.polygons.foreach_get("vertices", Fp); Fp = Fp.reshape(-1, 3)
Ep = np.r_[Fp[:, [0, 1]], Fp[:, [1, 2]], Fp[:, [2, 0]]]; npv = len(P)
Ap = sp.csr_matrix((np.ones(len(Ep) * 2), (np.r_[Ep[:, 0], Ep[:, 1]], np.r_[Ep[:, 1], Ep[:, 0]])), (npv, npv)); Ap.data[:] = 1
Mp = sp.diags(1 / np.maximum(np.asarray(Ap.sum(1)).ravel(), 1)) @ Ap
d, j = arbre.query(P, k=6)
w = 1 / np.maximum(d, 1e-3) ** 2; hp = (hs[j] * w).sum(1) / w.sum(1)
poids = np.clip((DMAX - d[:, 0]) / 0.3, 0, 1) * (oks[j] * w).sum(1) / w.sum(1)
for _ in range(3): poids = 0.5 * poids + 0.5 * (Mp @ poids)   # bord doux entre zones à plaques et sans
Ps = P.copy()
for _ in range(int(os.environ.get("LISSE_PEAU", "15"))): Ps = 0.5 * Ps + 0.5 * (Mp @ Ps)
P = P + (Ps - P) * (EFF * poids)[:, None]
P = P + Pn * (GAIN * hp * poids)[:, None]
me.vertices.foreach_set("co", P.ravel()); me.update()
print("peau : %d sommets déplacés, de %.2f à %.2f" % ((poids > 0).sum(), (hp * poids).min(), (hp * poids).max()))
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[3])
