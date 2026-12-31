"""chaine_blender.py preparer|photo … : les deux étapes de chaine.py qui ont besoin de Blender (bpy en module Python).
   preparer leger.glb prep.glb fiche.json mesures.json os.png : un seul maillage debout, face à +Z du jeu, pieds à zéro, à sa hauteur ;
            ses articulations devinées (puis corrigées par la fiche) pour outils/benkei/ossature.py, et leur planche.
   photo fini.glb planche.jpg geste@instant … : le modèle fini dans quelques gestes, rendu sur le processeur (Cycles), face et trois quarts.
Rien de téléchargé ne s'exécute : on ne lit que le maillage et ses images."""
import json, math, sys
import bpy, numpy as np
from mathutils import Matrix, Vector

# Articulations d'un humain debout, en parts de sa hauteur (x vers sa gauche, y en haut, z devant), celles de outils/benkei/mesures_benkei.json
# pour le tronc et les jambes. Les bras sont cherchés sur le maillage : chaque chevalier les tient à sa façon.
HUMAIN = {'hips': [0, .53, 0], 'spine': [0, .61, 0], 'chest': [0, .71, 0], 'head': [0, .865, 0], 'sommet': [0, .99, 0],
          'upperarm': [.105, .81, 0], 'upperleg': [.065, .52, 0], 'lowerleg': [.09, .285, 0], 'foot': [.10, .065, -.02], 'orteils': [.10, .02, .08]}
BRAS = .37          # de l'épaule au bout des doigts, en part de la hauteur
COUDE, POIGNET, DOIGTS = .45, .76, .90   # leur place sur la ligne épaule -> bout du bras


def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def maillage_seul(f):
    """Tous les morceaux en un seul objet, transformations appliquées ; ce qui n'est pas un maillage part."""
    vider(); bpy.ops.import_scene.gltf(filepath=f); bpy.context.view_layer.update()
    M = [o for o in bpy.data.objects if o.type == 'MESH']
    for o in M:
        w = o.matrix_world.copy(); o.parent = None; o.data.transform(w); o.matrix_world = Matrix()
        o.modifiers.clear(); o.vertex_groups.clear()
        if o.data.shape_keys: o.shape_key_clear()
    for o in list(bpy.data.objects):
        if o not in M: bpy.data.objects.remove(o)
    if len(M) > 1:
        bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in M]; bpy.context.view_layer.objects.active = M[0]; bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active or M[0]; o.name = 'Corps'; return o


def points(o):
    P = np.empty(len(o.data.vertices) * 3, 'f4'); o.data.vertices.foreach_get('co', P); return P.reshape(-1, 3).astype(float)


def preparer(entree, sortie, fiche, mesures, planche):
    F = json.load(open(fiche)); o = maillage_seul(entree); H = float(F.get('hauteur', 1.85))
    o.data.transform(Matrix.Rotation(math.radians(F.get('tour', 0)), 4, 'Z'))
    P = points(o); lo, hi = P.min(0), P.max(0); h = (hi[2] - lo[2]) / F.get('part', 1)
    c = np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]]); P = (P - c) / h * H
    o.data.vertices.foreach_set('co', P.astype('f4').ravel()); o.data.update()
    if F.get('centrer', True):   # le milieu du buste, pas celui de la boîte : une épée qui dépasse d'un côté ne décentre pas les os
        b = (P[:, 2] > .6 * H) & (P[:, 2] < .85 * H); d = np.array([np.median(P[b, 0]), np.median(P[b, 1]), 0.]) if b.sum() > 50 else np.zeros(3)
        P = P - d; o.data.vertices.foreach_set('co', P.astype('f4').ravel()); o.data.update(); print('CENTRÉ de', d.round(3).tolist(), 'm', flush=True)
    voulu, n = int(F.get('triangles', 20000)), sum(len(p.vertices) - 2 for p in o.data.polygons)
    if n > voulu * 1.1:   # gltfpack s'arrête aux coutures des images : Blender finit le travail
        d = o.modifiers.new('d', 'DECIMATE'); d.ratio = voulu / n; d.use_collapse_triangulate = True; bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier='d'); P = points(o); print('ALLÉGÉ', n, '->', len(o.data.polygons), 'triangles', flush=True)
    # Repère du jeu, en parts de la hauteur : x vers sa gauche, y en haut, z devant (Blender : -Y devant).
    G = np.c_[P[:, 0], P[:, 2], -P[:, 1]] / H
    J = deviner(G); J.update({k: v for k, v in F.get('articulations', {}).items()})
    for k, v in J.items(): J[k] = [round(float(x), 4) for x in v]
    m = {'hauteur': H, 'deja_place': True, 'articulations': J, 'durete': F.get('durete', 6), 'lissage': F.get('lissage', 6)}
    for k in ('rayons', 'rigides', 'pieces', 'jupe', 'teinte'):
        if k in F: m[k] = F[k]
    json.dump(m, open(mesures, 'w'), indent=1); print('ARTICULATIONS', json.dumps(J), flush=True)
    dessiner(G, J, planche)
    for im in bpy.data.images:   # textures à la taille voulue (gltfpack l'a déjà fait ; une image plus grande passée par la fiche est réduite ici)
        n = int(F.get('image', 1024))
        if im.size[0] > n: im.scale(n, max(1, im.size[1] * n // im.size[0])); im.pack()
    bpy.ops.export_scene.gltf(filepath=sortie, export_format='GLB', export_image_format='WEBP', export_animations=False)
    print('PRÉPARÉ', sortie, len(o.data.polygons), 'faces', flush=True)


def deviner(G):
    """Les articulations du chevalier, d'après sa forme. Tronc et jambes : tranches horizontales. Bras : le point le plus loin de l'épaule."""
    J = {k: list(v) for k, v in HUMAIN.items()}; x, y, z = G.T
    def milieu(m, d=None): return float(np.median(d[m])) if m.sum() > 20 else None
    tronc = (np.abs(x) < .09) & (y > .5) & (y < .8)
    zt = milieu(tronc, z) or 0.
    for k in ('hips', 'spine', 'chest'): J[k][2] = zt
    t = (y > .88) & (y < .96) & (np.abs(x) < .08); J['head'][2] = J['sommet'][2] = milieu(t, z) or zt
    gauche = {}
    for s in (1, -1):
        cote = x * s > .01
        for k, (a, b) in {'upperleg': (.40, .46), 'lowerleg': (.26, .31), 'foot': (.055, .10)}.items():
            m = cote & (y > a) & (y < b) & (x * s < .2)
            if m.sum() > 20: gauche[k, s] = (abs(milieu(m, x)), milieu(m, z))
        m = cote & (y < .05) & (x * s < .2)
        if m.sum() > 20: gauche['orteils', s] = (abs(milieu(m, x)), float(np.percentile(z[m], 90)) * .8)
        # le bras : sa direction est celle du point le plus écarté du corps (le bout des doigts, en T ou en A), sa longueur celle d'un humain
        S = np.array([.105 * s, .81, zt]); m = (x * s > .15) & (y < .9) & (y > .3)
        if m.sum() > 30:
            k = np.argsort(x[m] * s)[-max(5, m.sum() // 300):]; bout = G[m][k].mean(0); L = np.linalg.norm(bout - S)
            if L < .2: bout = S + np.array([.12 * s, -.35, 0]); print('ATTENTION bras', 'gauche' if s > 0 else 'droit', 'introuvable : le long du corps')
            else: bout = S + (bout - S) / L * BRAS
            gauche['bras', s] = (S, bout)
    for k in ('upperleg', 'lowerleg', 'foot', 'orteils'):
        v = [gauche[k, s] for s in (1, -1) if (k, s) in gauche]
        if v: J[k][0] = float(np.mean([a for a, _ in v])); J[k][2] = float(np.mean([b for _, b in v]))
    J['upperleg'][0] = float(np.clip(J['lowerleg'][0] * .9, .05, .075))   # la cuisse se mesure mal sous une jupe de mailles : d'après le genou
    v = [(gauche['bras', s][0] * [s, 1, 1], gauche['bras', s][1] * [s, 1, 1]) for s in (1, -1) if ('bras', s) in gauche]
    if v:   # ossature.py ne prend qu'un côté, le gauche, et le reflète : la moyenne des deux bras
        S, B = np.mean([a for a, _ in v], 0), np.mean([b for _, b in v], 0); J['upperarm'] = list(S)
        for k, f in (('lowerarm', COUDE), ('hand', POIGNET), ('doigts', DOIGTS)): J[k] = list(S + (B - S) * f)
    else:
        J |= {'lowerarm': [.215, .68, 0], 'hand': [.31, .61, 0], 'doigts': [.36, .575, .01]}
    return J


def dessiner(G, J, f):
    """Face et profil, les os par-dessus : pour vérifier d'un coup d'œil ce que deviner() a trouvé."""
    from PIL import Image, ImageDraw
    T = 600; im = Image.new('RGB', (2 * T, T), (24, 24, 28)); d = ImageDraw.Draw(im)
    def px(u, v, dx): return (int(dx + T / 2 + u * T * .95), int(T - 10 - v * T * .95))
    k = np.arange(0, len(G), max(1, len(G) // 40000))
    for dx, a in ((0, 0), (T, 2)):
        for p in G[k]: d.point(px(-p[a] if a == 0 else p[a], p[1], dx), fill=(150, 150, 150))   # de face : sa gauche à droite de l'image
    os_ = [('hips', 'spine'), ('spine', 'chest'), ('chest', 'head'), ('head', 'sommet'), ('upperarm', 'lowerarm'), ('lowerarm', 'hand'), ('hand', 'doigts'),
           ('upperleg', 'lowerleg'), ('lowerleg', 'foot'), ('foot', 'orteils'), ('chest', 'upperarm'), ('hips', 'upperleg')]
    for s in (1, -1):
        P = {n: (v[0] * (s if n not in ('hips', 'spine', 'chest', 'head', 'sommet') else 1), v[1], v[2]) for n, v in J.items()}
        for dx, a in ((0, 0), (T, 2)):
            for n1, n2 in os_:
                if n1 in P and n2 in P: d.line([px(-P[n1][a] if a == 0 else P[n1][a], P[n1][1], dx), px(-P[n2][a] if a == 0 else P[n2][a], P[n2][1], dx)], fill=(230, 60, 40), width=3)
            for n, p in P.items(): q = px(-p[a] if a == 0 else p[a], p[1], dx); d.ellipse([q[0] - 4, q[1] - 4, q[0] + 4, q[1] + 4], fill=(255, 220, 0))
    im.save(f); print('PLANCHE DES OS', f, flush=True)


def photo(entree, sortie, vues):
    """Une image par vue « geste@secondes », de face et de trois quarts."""
    from PIL import Image
    vider(); bpy.ops.import_scene.gltf(filepath=entree); bpy.context.view_layer.update(); sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 12; sc.render.resolution_x = sc.render.resolution_y = 360; sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new('m'); sc.world.use_nodes = True; sc.world.node_tree.nodes['Background'].inputs[0].default_value = (.22, .23, .26, 1); sc.world.node_tree.nodes['Background'].inputs[1].default_value = .6
    soleil = bpy.data.objects.new('s', bpy.data.lights.new('s', 'SUN')); sc.collection.objects.link(soleil); soleil.data.energy = 3.5; soleil.rotation_euler = (math.radians(50), 0, math.radians(30))
    a = next((x for x in bpy.data.objects if x.type == 'ARMATURE'), None); M = [x for x in bpy.data.objects if x.type == 'MESH']
    hz = max(max((x.matrix_world @ Vector(c)).z for c in x.bound_box) for x in M)
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'; cam.data.ortho_scale = hz * 1.25
    sol = bpy.data.meshes.new('sol'); sol.from_pydata([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [], [(0, 1, 2, 3)]); so = bpy.data.objects.new('sol', sol); sc.collection.objects.link(so)
    cases = []
    for v in vues:
        geste, t = (v.split('@') + ['0'])[:2]; act = bpy.data.actions.get(geste) or next((x for x in bpy.data.actions if x.name.startswith(geste + '_')), None)
        if a and act:
            a.animation_data_create(); a.animation_data.action = act
            if getattr(act, 'slots', None): a.animation_data.action_slot = act.slots[0]
            f0, f1 = act.frame_range; sc.frame_set(int(round(min(f1, f0 + float(t) * sc.render.fps))))
        for ang in (0, 40):
            r = math.radians(ang); cam.location = (5 * math.sin(r), -5 * math.cos(r), hz * .55); cam.rotation_euler = (math.radians(90), 0, r)
            sc.render.filepath = '/tmp/_chaine_photo.png'; bpy.ops.render.render(write_still=True); cases.append(Image.open('/tmp/_chaine_photo.png').convert('RGB'))
    n = len(cases); col = min(n, 8); im = Image.new('RGB', (360 * col, 360 * ((n + col - 1) // col)))
    for i, c in enumerate(cases): im.paste(c, (360 * (i % col), 360 * (i // col)))
    im.save(sortie, quality=88); print('PHOTO', sortie, flush=True)


if __name__ == '__main__':
    A = sys.argv[1:]
    if A[0] == 'preparer': preparer(*A[1:6])
    elif A[0] == 'photo': photo(A[1], A[2], A[3:])
    else: sys.exit(__doc__)
