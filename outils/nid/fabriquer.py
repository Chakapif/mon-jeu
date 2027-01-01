"""Fabrique le nid de dragon du jeu à partir du moulage de musée d'origine.
    python3 -I outils/nid/fabriquer.py <origine.glb> <dossier de sortie> [--planche planche.jpg]
Écrit nid.glb (de près), nid_loin.glb (de loin), nid_couleur.jpg (leur seule image) et nid.json
(où poser l'œuf, ce qui s'enterre). Il faut numpy, scipy, PIL et fast_simplification.

L'origine : « NEST DINOSAUR Maiasaura NHM LONDON 2020 », Arqueomodel3D, CC-BY-NC 4.0 (1 650 000
triangles, une image). Ce monticule se voit entier de dessus : il est refait comme un relief.
  1. le relief et la couleur, vus de dessus, une case par centimètre ;
  2. les petits œufs et les petits : tout ce qui dépasse du fond de la cuvette est effacé, le fond
     refermé en pente douce, avec le grain et la couleur de la terre d'à côté ;
  3. le socle du musée : coupé sous le pied du monticule ; une jupe descend dans la terre ;
  4. deux maillages allégés, une image vue de dessus, l'origine posée au milieu du pied.
"""
import io, json, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

PAS = 0.01            # m : une case du relief
COUPE_Y = -0.06       # m, dans le modèle d'origine : en dessous, c'est le socle du musée
JUPE_M = 0.45         # m : ce qui descend sous le pied, pour s'enterrer
CUVETTE_M = 1.7       # m : rayon où l'on cherche les œufs, autour du milieu (la crête est à 1,8 m)
OEUF_CLAIR = 188      # de 0 à 255 : plus claire que cela, une case du fond est de la coquille (la terre éclairée : 140)
OEUF_MARGE_M = 0.30   # m : ce qu'on efface autour de l'amas
CREUX_M = 0.20        # m : ce qu'on creuse au milieu du fond refermé, pour que l'œuf du jeu y tienne comme dans un nid
CREUX_BORD_M = 0.7    # m : la largeur de la pente qui descend du bord de l'amas vers ce creux
COUTURE_M = 0.15      # m : la bande adoucie de chaque côté du bord de ce qui est refermé
GRAIN = 0.6           # la force du grain de terre rendu au fond refermé (1 : celui de la terre d'à côté)
TRIANGLES = {"nid": 15000, "nid_loin": 1400}
IMAGE_PX = 1024
try:
    POLICE = ImageFont.truetype("DejaVuSans.ttf", 13)
except OSError:
    POLICE = ImageFont.load_default()
TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
TAILLES = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


# --- Lire l'origine --------------------------------------------------------------

def lire_glb(chemin):
    """Sommets (repère du monde), UV, triangles et image d'un .glb à une matière."""
    with open(chemin, 'rb') as f:
        f.read(12)
        lj, _ = struct.unpack('<I4s', f.read(8))
        doc = json.loads(f.read(lj))
        lb, _ = struct.unpack('<I4s', f.read(8))
        bloc = f.read(lb)

    def acces(i):
        a = doc['accessors'][i]
        v = doc['bufferViews'][a['bufferView']]
        t = np.dtype(TYPES[a['componentType']])
        n = TAILLES[a['type']]
        debut = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        pas = v.get('byteStride', 0)
        if pas and pas != t.itemsize * n:
            brut = np.frombuffer(bloc, np.uint8, count=pas * a['count'], offset=debut).reshape(a['count'], pas)
            return brut[:, :t.itemsize * n].copy().view(t).reshape(a['count'], n)
        return np.frombuffer(bloc, t, count=a['count'] * n, offset=debut).reshape(a['count'], n)

    S, UV, F = [], [], []
    decalage = 0

    def visiter(i, m):
        nonlocal decalage
        n = doc['nodes'][i]
        if 'matrix' in n:
            m = m @ np.array(n['matrix'], np.float64).reshape(4, 4).T
        if 'mesh' in n:
            for p in doc['meshes'][n['mesh']]['primitives']:
                s = acces(p['attributes']['POSITION']).astype(np.float64) @ m[:3, :3].T + m[:3, 3]
                S.append(s)
                UV.append(acces(p['attributes']['TEXCOORD_0']).astype(np.float64))
                F.append(acces(p['indices']).reshape(-1, 3).astype(np.int64) + decalage)
                decalage += len(s)
        for e in n.get('children', []):
            visiter(e, m)

    for racine in doc['scenes'][doc.get('scene', 0)]['nodes']:
        visiter(racine, np.eye(4))
    v = doc['bufferViews'][doc['images'][0]['bufferView']]
    image = Image.open(io.BytesIO(bloc[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']])).convert('RGB')
    return np.vstack(S), np.vstack(UV), np.vstack(F), np.asarray(image), doc['asset'].get('extras', {})


# --- Le relief vu de dessus --------------------------------------------------------

def relief(S, UV, F, image):
    """Hauteur et couleur du point le plus haut de chaque case ; « dedans » : là où il y a le modèle."""
    h, w = image.shape[:2]
    couleur = image[(np.mod(UV[:, 1], 1.0) * (h - 1)).astype(int), (np.mod(UV[:, 0], 1.0) * (w - 1)).astype(int)].astype(np.float64)
    P = np.vstack([S, S[F].mean(1)])
    CP = np.vstack([couleur, couleur[F].mean(1)])
    x0, z0 = S[:, 0].min(), S[:, 2].min()
    nx = int(np.ceil(np.ptp(S[:, 0]) / PAS)) + 1
    nz = int(np.ceil(np.ptp(S[:, 2]) / PAS)) + 1
    ix = ((P[:, 0] - x0) / PAS).astype(int)
    iz = ((P[:, 2] - z0) / PAS).astype(int)
    ordre = np.argsort(P[:, 1])  # le plus haut écrit en dernier
    H = np.full((nz, nx), np.nan)
    C = np.zeros((nz, nx, 3))
    H[iz[ordre], ix[ordre]] = P[ordre, 1]
    C[iz[ordre], ix[ordre]] = CP[ordre]
    plein = ~np.isnan(H)
    dedans = ndimage.binary_fill_holes(ndimage.binary_closing(plein, iterations=4))
    # Les cases vides du dedans prennent leur voisine pleine la plus proche.
    _, (jz, jx) = ndimage.distance_transform_edt(~plein, return_indices=True)
    H = H[jz, jx]
    C = C[jz, jx]
    return H, C, dedans, x0, z0


def refermer(H, C, masque, alea):
    """Efface ce qui est sous [masque] : hauteur en pente douce depuis le bord, grain et couleur de la terre autour."""
    H = H.copy()
    C = C.copy()
    bord = ndimage.binary_dilation(masque, iterations=12) & ~masque
    # Pente douce : une membrane tendue sur le bord (relaxation, du plus grossier au plus fin).
    lisse = _membrane(H, masque)
    descend = np.clip(ndimage.distance_transform_edt(masque) * PAS / CREUX_BORD_M, 0, 1)
    lisse = lisse - ndimage.gaussian_filter(CREUX_M * np.sin(descend * np.pi / 2) ** 2, 8)
    # Le grain de la terre : ce qui reste du fond voisin quand on lui ôte sa forme générale.
    autour = ndimage.binary_dilation(masque, iterations=40) & ~ndimage.binary_dilation(masque, iterations=3)
    grain_h = ndimage.gaussian_filter(H - ndimage.gaussian_filter(np.where(autour, H, lisse), 6), 1.5)
    base_c = np.stack([_membrane(C[:, :, k], masque) for k in range(3)], axis=2)
    grain_c = C - np.stack([ndimage.gaussian_filter(C[:, :, k], 5) for k in range(3)], axis=2)
    zs, xs = np.nonzero(autour)
    pose = np.zeros(H.shape)
    pose_c = np.zeros(C.shape)
    poids = np.zeros(H.shape)
    cote = 20  # cases : un morceau de terre de 20 cm
    fen = np.outer(np.hanning(cote), np.hanning(cote)) + 1e-3
    mz, mx = np.nonzero(masque)
    for z in range(mz.min() - cote, mz.max() + cote, cote // 2):
        for x in range(mx.min() - cote, mx.max() + cote, cote // 2):
            for _ in range(40):  # un morceau pris tout entier dans la terre d'à côté
                k = alea.integers(len(zs))
                sz, sx = zs[k] - cote // 2, xs[k] - cote // 2
                if sz < 0 or sx < 0 or sz + cote > H.shape[0] or sx + cote > H.shape[1]:
                    continue
                if autour[sz:sz + cote, sx:sx + cote].mean() > 0.93:
                    break
            else:
                continue
            if z < 0 or x < 0 or z + cote > H.shape[0] or x + cote > H.shape[1]:
                continue
            if alea.random() < 0.5:
                morceau_h, morceau_c = grain_h[sz:sz + cote, sx:sx + cote][:, ::-1], grain_c[sz:sz + cote, sx:sx + cote][:, ::-1]
            else:
                morceau_h, morceau_c = grain_h[sz:sz + cote, sx:sx + cote], grain_c[sz:sz + cote, sx:sx + cote]
            pose[z:z + cote, x:x + cote] += morceau_h * fen
            pose_c[z:z + cote, x:x + cote] += morceau_c * fen[:, :, None]
            poids[z:z + cote, x:x + cote] += fen
    poids = np.maximum(poids, 1e-3)
    # Le mélange de morceaux adoucit le grain : on lui rend sa force.
    force = 1.35 * GRAIN
    fondu = ndimage.gaussian_filter(masque.astype(float), 3)
    H = np.where(masque, lisse + force * pose / poids, H)
    H = H * (1 - fondu) + (lisse + force * pose / poids) * fondu
    neuf_c = np.clip(base_c + force * pose_c / poids[:, :, None], 0, 255)
    C = C * (1 - fondu[:, :, None]) + neuf_c * fondu[:, :, None]
    # La couture : là où le fond refermé rejoint la terre d'origine, le pied d'un œuf laisse une petite
    # marche. On l'adoucit sur une bande de 15 cm de part et d'autre.
    dehors = ndimage.distance_transform_edt(~masque)
    dedans_ = ndimage.distance_transform_edt(masque)
    couture = np.clip(1.0 - np.maximum(dehors, dedans_) / (COUTURE_M / PAS), 0, 1)
    couture = ndimage.gaussian_filter(couture, 4)
    H = H * (1 - couture) + ndimage.gaussian_filter(H, 7) * couture
    C = C * (1 - couture[:, :, None]) + np.stack([ndimage.gaussian_filter(C[:, :, k], 5) for k in range(3)], axis=2) * couture[:, :, None]
    return H, C


def _membrane(V, masque):
    """Les valeurs sous le masque, tendues comme une peau depuis son bord."""
    V = V.copy()
    _, (jz, jx) = ndimage.distance_transform_edt(masque, return_indices=True)
    V[masque] = V[jz, jx][masque]
    for sigma in (32, 16, 8, 4, 2):
        for _ in range(40):
            V[masque] = ndimage.gaussian_filter(V, sigma)[masque]
    return V


def trouver_les_oeufs(H, C, dedans):
    """L'amas des œufs et des petits : les coquilles claires du fond de la cuvette, et tout ce qu'il y a entre elles."""
    from scipy.spatial import ConvexHull
    nz, nx = H.shape
    zz, xx = np.mgrid[0:nz, 0:nx]
    cz, cx = zz[dedans].mean(), xx[dedans].mean()
    r = np.hypot(xx - cx, zz - cz) * PAS
    clair = (C.mean(2) > OEUF_CLAIR) & (r < CUVETTE_M)
    clair = ndimage.binary_opening(clair, iterations=4)  # un œuf fait 45 cm : les reflets plus petits ne comptent pas
    pz, px = np.nonzero(clair)
    contour = ConvexHull(np.stack([px, pz], 1))
    image = Image.new('L', (nx, nz), 0)
    ImageDraw.Draw(image).polygon([(float(px[i]), float(pz[i])) for i in contour.vertices], fill=255)
    amas = np.asarray(image) > 0
    # Plus large que l'amas : l'ombre et le creux au pied des œufs du bord partent avec eux.
    return ndimage.binary_dilation(amas, iterations=int(OEUF_MARGE_M / PAS)) & dedans, clair


# --- Les maillages ---------------------------------------------------------------

def mailler(H, dedans, triangles, pas_cases):
    """Le relief en triangles, allégé. Rend sommets (x, y, z en cases et mètres) et faces."""
    import fast_simplification
    nz, nx = H.shape
    gz = np.arange(0, nz, pas_cases)
    gx = np.arange(0, nx, pas_cases)
    G = ndimage.gaussian_filter(H, pas_cases * 0.5)[np.ix_(gz, gx)]
    D = dedans[np.ix_(gz, gx)]
    numero = -np.ones(D.shape, np.int64)
    numero[D] = np.arange(D.sum())
    ZZ, XX = np.meshgrid(gz, gx, indexing='ij')
    sommets = np.stack([XX[D] * PAS, G[D], ZZ[D] * PAS], axis=1)
    a, b, c, d = numero[:-1, :-1], numero[:-1, 1:], numero[1:, :-1], numero[1:, 1:]
    ok = (a >= 0) & (b >= 0) & (c >= 0) & (d >= 0)
    faces = np.vstack([np.stack([a[ok], c[ok], b[ok]], 1), np.stack([b[ok], c[ok], d[ok]], 1)])
    part = 1.0 - triangles / len(faces)
    sommets, faces = fast_simplification.simplify(sommets.astype(np.float32), faces.astype(np.int32), target_reduction=float(part))
    return sommets.astype(np.float64), faces.astype(np.int64)


def jupe(sommets, faces):
    """Le bord libre descend de JUPE_M, un peu vers le dehors : le pied s'enterre sans trou."""
    aretes = np.vstack([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    cle = np.sort(aretes, axis=1)
    _, inverse, compte = np.unique(cle, axis=0, return_inverse=True, return_counts=True)
    libres = aretes[compte[inverse] == 1]
    du_bord = np.unique(libres)
    milieu = sommets[:, [0, 2]].mean(0)
    dehors = sommets[du_bord][:, [0, 2]] - milieu
    dehors /= np.maximum(np.linalg.norm(dehors, axis=1, keepdims=True), 1e-9)
    bas = sommets[du_bord].copy()
    bas[:, 1] -= JUPE_M
    bas[:, [0, 2]] += dehors * JUPE_M * 0.35
    nouveau = {int(s): len(sommets) + i for i, s in enumerate(du_bord)}
    plus = []
    for a, b in libres:
        plus.append([a, nouveau[int(b)], b])
        plus.append([a, nouveau[int(a)], nouveau[int(b)]])
    return np.vstack([sommets, bas]), np.vstack([faces, np.array(plus, np.int64)]), len(du_bord)


def normales(sommets, faces):
    n = np.cross(sommets[faces[:, 1]] - sommets[faces[:, 0]], sommets[faces[:, 2]] - sommets[faces[:, 0]])
    N = np.zeros_like(sommets)
    for k in range(3):
        np.add.at(N, faces[:, k], n)
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


def ecrire_glb(chemin, sommets, faces, uv, image, nom):
    """Un .glb à un maillage, une matière, et son image à côté (la même pour les deux maillages)."""
    N = normales(sommets, faces)
    if N[:, 1].mean() < 0:  # les faces regardent vers le bas : on les retourne
        faces = faces[:, ::-1]
        N = -N
    morceaux = [sommets.astype('<f4').tobytes(), N.astype('<f4').tobytes(), uv.astype('<f4').tobytes(), faces.astype('<u4').tobytes()]
    vues, debut = [], 0
    for i, m in enumerate(morceaux):
        vues.append({"buffer": 0, "byteOffset": debut, "byteLength": len(m), "target": 34963 if i == 3 else 34962})
        debut += len(m)
    doc = {
        "asset": {"version": "2.0", "generator": "outils/nid/fabriquer.py"},
        "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": nom}],
        "meshes": [{"name": nom, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
        "materials": [{"name": "nid_terre", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 1.0}}],
        "textures": [{"source": 0, "sampler": 0}], "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
        "images": [{"uri": image}],
        "buffers": [{"byteLength": debut}], "bufferViews": vues,
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(sommets), "type": "VEC3", "min": sommets.min(0).tolist(), "max": sommets.max(0).tolist()},
            {"bufferView": 1, "componentType": 5126, "count": len(sommets), "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": len(sommets), "type": "VEC2"},
            {"bufferView": 3, "componentType": 5125, "count": faces.size, "type": "SCALAR"}],
    }
    texte = json.dumps(doc, separators=(',', ':')).encode()
    texte += b' ' * (-len(texte) % 4)
    binaire = b''.join(morceaux)
    binaire += b'\0' * (-len(binaire) % 4)
    with open(chemin, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(texte) + 8 + len(binaire)))
        f.write(struct.pack('<I4s', len(texte), b'JSON') + texte)
        f.write(struct.pack('<I4s', len(binaire), b'BIN\0') + binaire)
    return faces


def fabriquer(origine, dossier):
    alea = np.random.default_rng(20270101)
    S, UV, F, image, extras = lire_glb(origine)
    H, C, dedans, x0, z0 = relief(S, UV, F, image)
    avant = (H.copy(), C.copy(), dedans.copy())
    oeufs, clair = trouver_les_oeufs(H, C, dedans)
    H, C = refermer(H, C, oeufs, alea)
    # Le socle : on ne garde que ce qui est au-dessus de la coupe, d'un seul tenant, sans îlots.
    garde = dedans & (ndimage.gaussian_filter(H, 3) > COUPE_Y)
    etiquettes, n = ndimage.label(garde)
    garde = etiquettes == (1 + int(np.argmax(ndimage.sum(garde, etiquettes, range(1, n + 1)))))
    garde = ndimage.binary_fill_holes(ndimage.binary_opening(garde, iterations=3))
    nz, nx = H.shape
    cote = max(nz, nx)
    # L'image : la couleur vue de dessus, étirée au-delà du pied pour que la jupe ait de la terre.
    _, (jz, jx) = ndimage.distance_transform_edt(~garde, return_indices=True)
    Cj = C[jz, jx]
    carre = np.zeros((cote, cote, 3), np.uint8)
    carre[:nz, :nx] = np.clip(Cj, 0, 255).astype(np.uint8)
    carre[nz:, :] = carre[nz - 1:nz, :]
    carre[:, nx:] = carre[:, nx - 1:nx]
    Image.fromarray(carre).resize((IMAGE_PX, IMAGE_PX), Image.LANCZOS).save(dossier + '/nid_couleur.jpg', quality=90)
    # L'origine du modèle fini : au milieu du pied, à la hauteur de la coupe.
    gz, gx = np.nonzero(garde)
    milieu = np.array([gx.mean() * PAS, COUPE_Y, gz.mean() * PAS])
    fiche = {}
    for nom, triangles in TRIANGLES.items():
        sommets, faces = mailler(H, garde, triangles, 2 if triangles > 5000 else 6)
        sommets, faces, au_bord = jupe(sommets, faces)
        uv = np.stack([sommets[:, 0] / (cote * PAS), sommets[:, 2] / (cote * PAS)], axis=1)
        sommets = sommets - milieu
        faces = ecrire_glb('%s/%s.glb' % (dossier, nom), sommets, faces, uv, 'nid_couleur.jpg', nom)
        fiche[nom] = {"triangles": int(len(faces)), "sommets": int(len(sommets))}
        print('%s : %d triangles, %d sommets, dont %d au bord ; %.2f x %.2f x %.2f m' % (nom, len(faces), len(sommets), au_bord, *np.ptp(sommets, axis=0)))
    # Où poser l'œuf : au milieu de l'amas effacé, sur le fond refermé.
    oz, ox = np.nonzero(oeufs)
    pz, px = int(round(oz.mean())), int(round(ox.mean()))
    place = np.array([px * PAS, H[pz, px], pz * PAS]) - milieu
    rayon_pied = float(np.hypot(gx * PAS - milieu[0], gz * PAS - milieu[2]).max())
    rr = np.hypot((np.mgrid[0:nz, 0:nx][1]) * PAS - milieu[0], (np.mgrid[0:nz, 0:nx][0]) * PAS - milieu[2])
    fiche.update({
        "_": "Écrit par outils/nid/fabriquer.py, à l'échelle de l'origine. « oeuf » : où poser l'œuf, sur le fond de la cuvette (x, y, z depuis l'origine du modèle, au milieu du pied). « enterre_m » : ce qui descend sous l'origine. « rayon_pied_m », « haut_m » : ses mesures.",
        "oeuf": [round(float(v), 3) for v in place],
        "enterre_m": JUPE_M,
        "rayon_pied_m": round(rayon_pied, 2),
        "haut_m": round(float(H[garde].max() - COUPE_Y), 2),
        "fond_m": round(float(H[pz, px] - COUPE_Y), 2),
        "bord_rayon_m": round(float(rr[garde & (H > np.percentile(H[garde], 93))].mean()), 2),
        "origine": extras,
    })
    with open(dossier + '/nid.json', 'w') as f:
        json.dump(fiche, f, ensure_ascii=False, indent='\t')
        f.write('\n')
    print('œuf en', fiche["oeuf"], '; pied de %.2f m de rayon, haut de %.2f m, fond à %.2f m' % (rayon_pied, fiche["haut_m"], fiche["fond_m"]))
    return avant, (H, C, garde), oeufs


def _vue_dessus(H, C, dedans, titre, cote=700):
    """La couleur vue de dessus, éclairée de côté par son propre relief."""
    gz, gx = np.gradient(ndimage.gaussian_filter(H, 1.0), PAS)
    n = np.stack([-gx, np.ones_like(H), -gz], axis=2)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    eclat = 0.45 + 0.75 * np.clip(n @ (np.array([0.5, 0.75, 0.43]) / np.linalg.norm([0.5, 0.75, 0.43])), 0, 1)
    img = np.clip(C * eclat[:, :, None], 0, 255)
    img[~dedans] = 235
    im = Image.fromarray(img.astype(np.uint8))
    im.thumbnail((cote, cote), Image.LANCZOS)
    feuille = Image.new('RGB', (cote, cote + 24), 'white')
    feuille.paste(im, ((cote - im.width) // 2, 24 + (cote - im.height) // 2))
    ImageDraw.Draw(feuille).text((6, 5), titre, fill='black', font=POLICE)
    return feuille


def _profil(H, dedans, titre, cote=700):
    """La coupe par le milieu, d'ouest en est : hauteur en mètres."""
    nz, nx = H.shape
    ligne = H[nz // 2].copy()
    ligne[~dedans[nz // 2]] = np.nan
    feuille = Image.new('RGB', (cote, 260), 'white')
    d = ImageDraw.Draw(feuille)
    d.text((6, 5), titre, fill='black', font=POLICE)
    ech = (cote - 20) / (nx * PAS)
    base = 230
    d.line([(10, base - (COUPE_Y + 0.3) * ech), (cote - 10, base - (COUPE_Y + 0.3) * ech)], fill=(200, 60, 60))
    pts = [(10 + i * PAS * ech, base - (ligne[i] + 0.3) * ech) for i in range(nx) if not np.isnan(ligne[i])]
    d.line(pts, fill=(60, 40, 20), width=2)
    return feuille


if __name__ == '__main__':
    arguments = sys.argv[1:]
    planche = None
    if '--planche' in arguments:
        k = arguments.index('--planche')
        planche = arguments[k + 1]
        arguments = arguments[:k] + arguments[k + 2:]
    avant, apres, oeufs = fabriquer(arguments[0], arguments[1])
    print('refermé : %.2f m² de cuvette' % (oeufs.sum() * PAS * PAS))
    if planche:
        feuille = Image.new('RGB', (1400, 724 + 260), 'white')
        feuille.paste(_vue_dessus(*avant, "AVANT : l'origine, vue de dessus (1 650 000 triangles)"), (0, 0))
        feuille.paste(_vue_dessus(*apres, "APRÈS : œufs effacés, socle coupé (relief d'où viennent les deux maillages)"), (700, 0))
        feuille.paste(_profil(avant[0], avant[2], "AVANT : coupe par le milieu ; en rouge, la coupe du socle"), (0, 724))
        feuille.paste(_profil(apres[0], apres[2], "APRÈS : coupe par le milieu"), (700, 724))
        feuille.save(planche, quality=90)
