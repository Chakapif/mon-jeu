"""engins.py <catapulte.zip> <trebuchet.zip> <réglages .json> [sortie] — Deux engins trouvés, armés et posés sur l'île :
  g : la catapulte, « Medival Catapult » de Daniel Patyk (CC-BY-NC 4.0) ;
  h : le trébuchet, « Medieval Siege Trebuchet » d'Imagine (CC-BY 4.0).
Les pièces sont celles des auteurs. Changé ici : taille, pose armée, cordes allégées et images réduites ; la poche
du trébuchet est ouverte en haut et agrandie, ses cordes raccourcies, pour qu'un homme y tienne. Origine au sol, là où le
héros est lancé. Tout se compte dans le repère glTF (y en haut) ; Blender ne sert qu'à lire, alléger, écrire."""
import json
import os
import sys
import zipfile
import bpy
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components


def ouvrir(archive, nom):
    d = os.path.abspath('src_' + nom)
    os.makedirs(d, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        assert all(not i.startswith('/') and '..' not in i.split('/') for i in z.namelist())
        z.extractall(d)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=d + '/scene.gltf')
    for o in [o for o in bpy.context.scene.objects if o.type == 'MESH']:
        o.data = o.data.copy()
        o.data.transform(o.matrix_world)
        o.parent = None
        o.matrix_world.identity()
        o.animation_data_clear()
    for o in [o for o in bpy.context.scene.objects if o.type != 'MESH']:
        bpy.data.objects.remove(o)
    return {o.name.split('.')[0]: o for o in bpy.context.scene.objects}


def points(o):
    P = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get('co', P)
    P = P.reshape(-1, 3)
    return np.stack([P[:, 0], P[:, 2], -P[:, 1]], 1)


def bouger(o, f):
    P = f(points(o))
    o.data.vertices.foreach_set('co', np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1).ravel())
    o.data.update()


def morceaux(o):
    """Pour chaque point, le numéro de son morceau, et les bornes de chacun."""
    P = points(o)
    E = np.empty(len(o.data.edges) * 2, int)
    o.data.edges.foreach_get('vertices', E)
    _, inv = np.unique(P.round(3), axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    E = inv[E.reshape(-1, 2)]
    k, lab = connected_components(coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), shape=(inv.max() + 1,) * 2))
    lab = lab[inv]
    return lab, [(P[lab == c].min(0), P[lab == c].max(0)) for c in range(k)]


def garder(o, choix, nom):
    """Une copie de o réduite aux morceaux choisis (choix : bornes -> vrai ou faux)."""
    import bmesh
    lab, bornes = morceaux(o)
    bons = np.array([bool(choix(*b)) for b in bornes])
    c = o.copy()
    c.data = o.data.copy()
    c.name = nom
    bpy.context.scene.collection.objects.link(c)
    b = bmesh.new()
    b.from_mesh(c.data)
    b.verts.ensure_lookup_table()
    bmesh.ops.delete(b, geom=[v for v in b.verts if not bons[lab[v.index]]], context='VERTS')
    b.to_mesh(c.data)
    b.free()
    assert len(c.data.polygons), nom + ' : aucun morceau'
    return c


def ouvrir_en_haut(o, part, epaisseur):
    """Coupe le haut d'une poche fermée et donne de l'épaisseur à la toile, visible au bord et dedans."""
    import bmesh
    P = points(o)[:, 1]
    bord = P.min() + np.ptp(P) * part
    b = bmesh.new()
    b.from_mesh(o.data)
    bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(0, 0, bord), plane_no=(0, 0, 1), clear_outer=True)
    b.to_mesh(o.data)
    b.free()
    m = o.modifiers.new('toile', 'SOLIDIFY')
    m.thickness, m.offset, m.use_rim = epaisseur, -1, True
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=m.name)


def alleger(o, part):
    if part >= 1:
        return
    m = o.modifiers.new('leger', 'DECIMATE')
    m.ratio = part
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=m.name)


def autour_x(P, pivot, degres):
    c, s = np.cos(np.radians(degres)), np.sin(np.radians(degres))
    q = P - pivot
    return np.stack([q[:, 0], q[:, 1] * c - q[:, 2] * s, q[:, 1] * s + q[:, 2] * c], 1) + pivot


def ecrire(objets, chemin):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objets:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objets[0]
    if len(objets) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.export_scene.gltf(filepath=chemin, use_selection=True, export_image_format='JPEG', export_jpeg_quality=85,
                              export_animations=False, export_extras=False)
    print('%s : %d triangles, %.1f Mo' % (os.path.basename(chemin), sum(len(p.vertices) - 2 for p in o.data.polygons), os.path.getsize(chemin) / 1e6))


def reduire_les_images(cote=1024):
    for i in bpy.data.images:
        if max(i.size) > cote:
            i.scale(cote, cote * i.size[1] // i.size[0])


class Pose:
    """Du repère du modèle à celui du tremplin : origine, taille, tour."""
    def __init__(self, origine, taille, tour):
        t = np.radians(tour)
        self.o, self.t = np.asarray(origine, float), taille
        self.R = np.array([[np.cos(t), 0, np.sin(t)], [0, 1, 0], [-np.sin(t), 0, np.cos(t)]])

    def sens(self, v):
        return np.asarray(v, float) @ self.R.T

    def __call__(self, P):
        return self.sens(np.asarray(P, float) - self.o) * self.t


def catapulte(archive, dossier):
    o = ouvrir(archive, 'catapulte')
    for x in o.values():
        bouger(x, lambda P: P / 100)  # l'auteur compte en centimètres
    bras = max(o.values(), key=lambda x: points(x)[:, 1].max())
    pivot, arme = np.array([0.60, 0.075, -0.313]), 84.0
    bouger(bras, lambda P: autour_x(P, pivot, arme))
    cuillere = points(bras)
    cuillere = cuillere[cuillere[:, 2] > cuillere[:, 2].max() - 0.5]
    milieu = (cuillere.min(0) + cuillere.max(0)) / 2
    taille = 2.2
    pose = Pose([milieu[0], -0.246 + 0.09, milieu[2]], taille, -78.0)  # les roues un peu enfoncées
    print('cuillère : %s m, dessus à %.2f m du sol' % ((np.ptp(cuillere, axis=0) * taille).round(2), pose(cuillere)[:, 1].max()))
    p = pose(pivot)
    bouger(bras, lambda P: pose(P) - p)
    fixes = [x for x in o.values() if x != bras]
    for x in fixes:
        bouger(x, pose)
    reduire_les_images()
    ecrire([bras], dossier + '/tremplin_g_mobile.glb')
    ecrire(fixes, dossier + '/tremplin_g.glb')
    return dict(souffle=False, pivot=p.round(3).tolist(), axe=pose.sens([1, 0, 0]).round(4).tolist(), angle=-81.0,
                monte=0.35, reste=1.5, retour=4.0, teinte=[1.0, 0.98, 0.94])


def trebuchet(archive, dossier):
    o = ouvrir(archive, 'trebuchet')
    axe, sol = np.array([1.12, 3.66, -0.02]), -0.16
    long = lambda b, h: (h - b).max()
    cordes = o['Object_8']
    liens = garder(cordes, lambda b, h: b[1] > 4.6 and long(b, h) < 0.6, 'liens')
    fils = garder(cordes, lambda b, h: h[1] > 7.7 and b[1] < 5, 'fils')
    treuil = [garder(o[n], lambda b, h: h[1] < 0.6, 'treuil') for n in ('Object_8', 'Object_9')]
    perche = garder(o['Object_18'], lambda b, h: h[1] > 7 or b[2] > 0.5 or (h[1] > 3.5 and h[0] > 2.5), 'perche')
    essieu = garder(o['Object_18'], lambda b, h: h[1] < 0.6, 'essieu')
    poids, poche = o['Object_6'], o['Object_20']
    for x, part in ((liens, 0.05), (fils, 0.12), (treuil[0], 0.12), (treuil[1], 0.12), (o['Object_15'], 0.12), (o['Object_16'], 0.3),
                    (perche, 0.5), (poids, 0.35), (poche, 0.5)):
        alleger(x, part)
    ouvrir_en_haut(poche, 0.74, 0.015)
    arme = -50.9  # le bout de la perche descend à 2,6 m
    haut_fils = points(fils)[:, 1].max()
    bout = np.array([1.19, haut_fils, -4.79])
    crochet = np.array([1.12, 3.09, 0.745])
    b2, c2 = autour_x(bout[None], axe, arme)[0], autour_x(crochet[None], axe, arme)[0]
    # La poche, à taille d'homme, pend au bout de la perche et touche presque le sol.
    # Large de 1,4 m, son bord à la poitrine : le héros y est debout, la tête et les épaules dehors.
    q = points(poche)
    bas, haut = q.min(0), q.max(0)
    centre = (bas + haut) / 2
    pied = sol + 0.05
    k = np.array([1.65, 1.32, 1.65]) / (haut - bas)  # avant la taille du trébuchet, 0,85
    sommet = pied + (haut[1] - bas[1]) * k[1]
    bouger(poche, lambda P: np.stack([b2[0] + (P[:, 0] - centre[0]) * k[0], pied + (P[:, 1] - bas[1]) * k[1], b2[2] + (P[:, 2] - centre[2]) * k[2]], 1))
    f = points(fils)
    fb = f[:, 1].min()
    # Leurs bouts vont au bord de la poche, tout autour.
    bouts, bord = f[f[:, 1] < fb + 0.15], points(poche)
    bord = bord[bord[:, 1] > sommet - 0.08]
    large = np.ptp(bouts, axis=0)
    evase = np.where(large > 0.15, np.clip(np.ptp(bord, axis=0) / np.maximum(large, 0.01) * 0.97, 1, 5), 1)
    ecart = ((bouts.min(0) + bouts.max(0)) / 2 - bout) * evase  # pour qu'ils arrivent centrés
    print('cordes : bouts %s m, bord %s m, évasées de %s' % (large.round(2), np.ptp(bord, axis=0).round(2), evase.round(2)))

    def tendre(P):
        t = np.clip((haut_fils - P[:, 1]) / (haut_fils - fb), 0, 1)  # 0 au bout de la perche, 1 à la poche
        return np.stack([b2[0] + (P[:, 0] - bout[0]) * (1 + (evase[0] - 1) * t) - ecart[0] * t, b2[1] + (sommet - 0.12 - b2[1]) * t, b2[2] + (P[:, 2] - bout[2]) * (1 + (evase[2] - 1) * t) - ecart[2] * t], 1)
    bouger(fils, tendre)
    for x in (perche, liens):
        bouger(x, lambda P: autour_x(P, axe, arme))
    bouger(poids, lambda P: P - crochet + c2)
    taille = 0.85
    pose = Pose([b2[0], sol + 0.06, b2[2]], taille, 66.0)
    p, pb, pc = pose(axe), pose(b2), pose(c2)
    print('poche : %s m ; bout de la perche à %.2f m' % (((haut - bas) * k * taille).round(2), pb[1]))
    fixes = [o[n] for n in ('Object_11', 'Object_12', 'Object_13', 'Object_15', 'Object_16')] + treuil + [essieu]
    for x in fixes:
        bouger(x, pose)
    for groupe, origine in (((perche, liens), p), ((poche, fils), pb), ((poids,), pc)):
        for x in groupe:
            bouger(x, lambda P, d=origine: pose(P) - d)
    reduire_les_images()
    ecrire([perche, liens], dossier + '/tremplin_h_mobile.glb')
    ecrire([poche, fils], dossier + '/tremplin_h_fronde.glb')
    ecrire([poids], dossier + '/tremplin_h_pendu.glb')
    ecrire(fixes, dossier + '/tremplin_h.glb')
    return dict(souffle=False, pivot=p.round(3).tolist(), axe=pose.sens([1, 0, 0]).round(4).tolist(), angle=108.0,
                monte=0.55, reste=1.5, retour=4.5, teinte=[0.80, 0.80, 0.80],
                pendu=(pc - p).round(3).tolist(), fronde=(pb - p).round(3).tolist())


if __name__ == '__main__':
    dossier = sys.argv[4] if len(sys.argv) > 4 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'iles')
    dossier = os.path.abspath(dossier)
    r = dict(g=catapulte(sys.argv[1], dossier), h=trebuchet(sys.argv[2], dossier))
    texte = open(sys.argv[3], encoding='utf-8').read()
    for nom, d in r.items():  # une ligne par engin, dans « idees »
        ligne = '\t\t\t"%s": %s' % (nom, json.dumps(d, ensure_ascii=False))
        debut = '\t\t\t"%s": {' % nom
        lignes = texte.split('\n')
        ou = [i for i, l in enumerate(lignes) if l.startswith(debut)]
        assert len(ou) == 1, nom
        lignes[ou[0]] = ligne + (',' if lignes[ou[0]].rstrip().endswith(',') else '')
        texte = '\n'.join(lignes)
        print('REGLAGE' + ligne.strip())
    json.loads(texte)
    open(sys.argv[3], 'w', encoding='utf-8').write(texte)
