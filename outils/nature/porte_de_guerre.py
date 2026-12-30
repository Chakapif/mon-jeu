"""porte_de_guerre.py maquette.glb assets/portes/porte_de_guerre.glb : la porte de la muraille, prête pour le jeu.

La maquette (cadre, deux battants, barre, herse) porte les images du château : le jeu les a déjà. Ici on les ôte, on compte ses
images en mètres comme muraille.gdshader, on donne au cadre les couleurs de point de la muraille, et on ajoute à chaque morceau
sa version simple, « …_loin », vue de loin et qui fait toutes les ombres (scripts/porte_de_guerre.gd).
Origine : le milieu du seuil, au sol ; la carte est vers +z. Les battants ont leur origine sur leurs gonds."""
import io, os, sys

entree, sortie = sys.argv[1:3]; sys.argv = sys.argv[:1]   # loin.py traite tout ce qu'il trouve dans sys.argv
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'squelettes'))
import loin   # bpy d'abord : c'est lui qui apporte bmesh
import numpy as np, trimesh
from PIL import Image

SANS_LOIN = 'barre'            # derrière les battants : elle ne se voit pas de loin
PETIT = .30                    # m : clous et rivets, plus petits que cela, s'effacent au loin
PIERRE = (.95, .12, .25, 1.)   # creux, mousse, coulures : les pans de muraille.py
METRES_PAR_IMAGE = 3.0         # la maquette compte en images de pierre, la muraille en mètres

j, o = loin.lire(entree); neuf = bytearray(); vues, accs = [], []


def acces(x, t, genre, but, **plus):
    while len(neuf) % 4: neuf.append(0)
    x = np.ascontiguousarray(x, t); vues.append(dict(buffer=0, byteOffset=len(neuf), byteLength=x.nbytes, target=but)); neuf.extend(x.tobytes())
    accs.append(dict(bufferView=len(vues) - 1, componentType={'<f4': 5126, 'u1': 5121, '<u2': 5123, '<u4': 5125}[t], count=len(x), type=genre, **plus)); return len(accs) - 1


def maillage(nom, P, N, U, F, matiere):
    P = P.astype('f4'); a = dict(POSITION=acces(P, '<f4', 'VEC3', 34962, min=P.min(0).tolist(), max=P.max(0).tolist()), NORMAL=acces(N, '<f4', 'VEC3', 34962), TEXCOORD_0=acces(U, '<f4', 'VEC2', 34962))
    if j['materials'][matiere]['name'] == 'pierre': a['COLOR_0'] = acces(np.tile(np.round(np.array(PIERRE) * 255), (len(P), 1)), 'u1', 'VEC4', 34962, normalized=True)
    return dict(name=nom, primitives=[dict(attributes=a, indices=acces(F.ravel(), '<u2' if len(P) < 65536 else '<u4', 'SCALAR', 34963), material=matiere)])


def de_loin(P, U, F):
    """Tout est fait de blocs aux arêtes cassées, qu'on ne sait pas simplifier un par un : chacun devient une boîte de douze
    triangles, à la même place. Ce qui n'est pas un bloc (les anneaux) perd des triangles ; les clous disparaissent."""
    u, a = np.pad(U, ((0, 0), (0, 1)))[F], P[F]; k = np.sqrt(np.abs(np.cross(u[:, 1] - u[:, 0], u[:, 2] - u[:, 0])).sum() / np.linalg.norm(np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]), axis=1).sum())   # images par mètre
    corps = trimesh.Trimesh(P, F, process=False); corps.merge_vertices(merge_tex=True, merge_norm=True, digits_vertex=4); T, boites = [], []
    for piece in corps.split(only_watertight=False):
        if piece.extents.max() < PETIT: continue
        boite = piece.bounding_box_oriented; boites.append((np.linalg.inv(boite.primitive.transform), boite.primitive.extents / 2 - .03))
        if len(piece.faces) <= 12: T.append(piece.triangles)
        elif len(piece.faces) > 100 and piece.is_watertight and abs(piece.volume) < .5 * boite.volume: T.append(piece.simplify_quadric_decimation(face_count=max(60, len(piece.faces) // 5)).triangles)
        else: T.append(boite.to_mesh().triangles)
    # Les pierres se touchent : une face collée à sa voisine ne se voit jamais.
    M, demi = np.array([m for m, _ in boites]), np.array([d for _, d in boites]); vues_ = []   # dans le repère de chaque bloc : ceux de l'arc sont penchés
    for i, t in enumerate(T):
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); devant = t.mean(1) + n * .15
        cache = (np.abs(np.einsum('kab,tb->kta', M[:, :3, :3], devant) + M[:, None, :3, 3]) < demi[:, None]).all(2); cache[i] = False; vues_.append(t[~cache.any(0)])
    T = np.concatenate(vues_); n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    axe = np.abs(n).argmax(1); uv = np.stack([np.where(axe[:, None] == 0, T[..., 2], T[..., 0]), np.where(axe[:, None] == 1, T[..., 2], -T[..., 1])], -1) * k   # comme les pans de la muraille
    return T.reshape(-1, 3), np.repeat(n, 3, 0), uv.reshape(-1, 2), np.arange(len(T) * 3).reshape(-1, 3)


meshes, ajoutes = [], {}
for n, x in enumerate(list(j['nodes'])):
    if 'mesh' not in x: continue
    p = j['meshes'][x['mesh']]['primitives'][0]; a = p['attributes']; P, N, U = (loin.acces(j, o, a[c]).astype(float) for c in ('POSITION', 'NORMAL', 'TEXCOORD_0')); F = loin.acces(j, o, p['indices']).reshape(-1, 3).astype(int)
    if x['name'].endswith('_pierre'): U = U * METRES_PAR_IMAGE
    _, un, q = np.unique(np.round(np.c_[P, N, U], 4), axis=0, return_index=True, return_inverse=True); F = q.ravel()[F]; P, N, U = P[un], N[un], U[un]   # la maquette répète chaque point
    x['mesh'] = len(meshes); meshes.append(maillage(x['name'], P, N, U, F, p['material'])); print(x['name'], len(F), 'triangles,', len(P), 'points')
    if not x['name'].startswith(SANS_LOIN):
        v, m, u, f = de_loin(P, U, F); assert max(np.abs(P.min(0) - v.min(0)).max(), np.abs(P.max(0) - v.max(0)).max()) < .5, x['name']
        meshes.append(maillage(x['name'] + '_loin', v, m, u, f, p['material'])); j['nodes'].append(dict(name=x['name'] + '_loin', mesh=len(meshes) - 1)); ajoutes[n] = len(j['nodes']) - 1; print('  au loin :', len(f), 'triangles')
for x in j['nodes']:
    if x.get('children'): x['children'] = [d for c in x['children'] for d in ([c, ajoutes[c]] if c in ajoutes else [c])]
# L'acier garde ses images, en plus petit ; la pierre et le bois prennent celles du château, dans le jeu.
images, textures = [], []; anciennes = j.get('textures', []), j.get('images', [])
for m in j['materials']:
    r = m['pbrMetallicRoughness']
    for ou, cle, nom in ((r, 'baseColorTexture', 'couleur'), (m, 'normalTexture', 'relief')):
        if m['name'] != 'acier': ou.pop(cle, None); continue
        v = j['bufferViews'][anciennes[1][anciennes[0][ou[cle]['index']]['source']]['bufferView']]; d = v.get('byteOffset', 0); b = io.BytesIO()
        Image.open(io.BytesIO(bytes(o[d:d + v['byteLength']]))).convert('RGB').resize((512, 512), Image.LANCZOS).save(b, 'WEBP', quality=88, method=6)
        while len(neuf) % 4: neuf.append(0)
        vues.append(dict(buffer=0, byteOffset=len(neuf), byteLength=b.tell())); neuf.extend(b.getvalue()); images.append(dict(name='acier_' + nom, mimeType='image/webp', bufferView=len(vues) - 1))
        textures.append(dict(extensions=dict(EXT_texture_webp=dict(source=len(images) - 1)))); ou[cle] = dict(index=len(textures) - 1)
j.update(meshes=meshes, accessors=accs, bufferViews=vues, images=images, textures=textures, buffers=[{}], extensionsUsed=['EXT_texture_webp'], extensionsRequired=['EXT_texture_webp']); j.pop('samplers', None)
os.makedirs(os.path.dirname(sortie) or '.', exist_ok=True); loin.ecrire(sortie, j, neuf); print('PORTE', os.path.getsize(sortie) // 1024, 'Ko')
