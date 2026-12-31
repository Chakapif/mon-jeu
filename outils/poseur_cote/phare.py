# Le phare aux deux étages (« Lighthouse_of_X-FivE ») mis aux mesures du phare du jeu :
# tout le dehors entre le mur du jeu (r >= 3.05) et la rampe (r <= 3.55), le sol de la terrasse
# du haut sous la dalle (y 14.9), la lanterne posée sur la dalle (y 15), la porte ouverte en +x,
# une brèche dans le parapet là où la rampe arrive. Coupole et pierre ternies, sans lueur propre.
# Sortie en mètres du jeu, origine au pied de la tour, y en haut (glTF).
# D'abord l'allègement : python3 -I outils/benkei/alleger.py 88816057740253e1/lighthouse phare-150k.glb 150000 1024
# puis : blender -b --factory-startup --python outils/poseur_cote/phare.py -- phare-150k.glb phare_plein.glb "$(cat outils/poseur_cote/phare.json)"
# puis, de près : gltfpack -i phare_plein.glb -o phare.glb -noq -kn -tw -si 0.55 (60 000 triangles)
# et de loin : blender -b --factory-startup --python outils/poseur_cote/phare_loin.py -- phare_plein.glb phare_loin.glb 6000 512
# Réglages (phare.json) : mur, rampe : rayons entre lesquels tient le dehors ; fin_deg, breche : la brèche du
# parapet, en degrés autour de la fin de la rampe ; porte_l, porte_h ; teintes des matières ; grain
# (depuis la racine du projet) et creneaux : la pierre usée repeinte sur les créneaux.
import bpy, sys, math, bmesh, json
import numpy as np
from mathutils import Vector

a = sys.argv[sys.argv.index('--') + 1:]
src, dst, P = a[0], a[1], json.loads(a[2])
CX, CY = 0.0026, -0.0216

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ms = [o for o in bpy.context.scene.objects if o.type == 'MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in ms:
    o.select_set(True)
bpy.context.view_layer.objects.active = ms[0]
bpy.ops.object.join()
o = bpy.context.view_layer.objects.active
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for x in [x for x in bpy.data.objects if x.type != 'MESH']:
    bpy.data.objects.remove(x)
me = o.data
while len(me.uv_layers) > 1:
    me.uv_layers.remove(me.uv_layers[-1])


def lin(knots, v):
    xs = [k[0] for k in knots]; ys = [k[1] for k in knots]
    if v <= xs[0]:
        return ys[0] * v / xs[0] if xs[0] > 0 else ys[0]
    if v >= xs[-1]:
        return ys[-1] + (v - xs[-1]) * (ys[-1] - ys[-2]) / (xs[-1] - xs[-2])
    return float(np.interp(v, xs, ys))


RA = [(0.0, 0.0), (0.174, P['mur']), (0.25, P['rampe'])]
RT1 = [(0.0, 0.0), (0.10, P['mur']), (0.117, P['mur'] + 0.1), (0.13, P['mur'] + 0.15), (0.175, P['mur'] + 0.2), (0.24, P['rampe'])]
RB = [(0.0, 0.0), (0.09, P['mur']), (0.117, P['mur'] + 0.1), (0.136, P['rampe'] - 0.05)]
H = P['hauteur']
Y = [(0.062, 0.0), (0.17, 4.41), (0.325, 7.82), (0.48, 14.14), (0.515, H - 0.1), (0.58, H - 0.1 + 0.065 * 18.0)]
ZL, FC = 0.607, P['lanterne']  # la lanterne : sol de la galerie posé sur la dalle


def zone_r(z, r):
    def m(k):
        return lin(k, r)
    bords = [(0.235, RA, RT1), (0.325, RT1, RB)]
    if z < bords[0][0] - 0.008:
        return m(RA)
    for i, (zb, k0, k1) in enumerate(bords):
        if abs(z - zb) < 0.008:
            w = (z - zb + 0.008) / 0.016
            return m(k0) * (1 - w) + m(k1) * w
        if i == 0 and zb + 0.008 <= z < bords[1][0] - 0.008:
            return m(RT1)
    return m(RB)


def vers_jeu(p):
    x, y, z = p.x - CX, p.y - CY, p.z
    r = math.hypot(x, y)
    if z >= ZL - 0.004 and r < 0.1:
        rr, yy = r * FC, H + (z - ZL) * FC
    else:
        rr = zone_r(z, r)
        yy = lin(Y, z) if z >= 0.062 else (z - 0.062) * 22.0
        if yy < H - 0.25:
            rr = max(rr, P['mur'] - 0.08)  # rien du modèle dans la salle du gardien
    k = rr / r if r > 1e-6 else 0.0
    return Vector((x * k, y * k, yy)), r, z


orig = [v.co.copy() for v in me.vertices]
info = []
for v in me.vertices:
    q, r, z = vers_jeu(v.co)
    info.append((r, z))
    v.co = q

bm = bmesh.new(); bm.from_mesh(me)
bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
lz = bm.verts.layers.float.new('z0'); lr = bm.verts.layers.float.new('r0')
for v in bm.verts:
    v[lr], v[lz] = info[v.index]
fin = math.radians(P['fin_deg'])


def angle_jeu(c):  # glTF : z_jeu = -y de Blender
    return math.atan2(-c.y, c.x)


mortes = set()
for f in bm.faces:
    vs = [(v[lr], v[lz]) for v in f.verts]
    cs = [v.co for v in f.verts]
    # les rochers de la base, et ce qui est sous la grève
    if any(r > 0.262 for r, z in vs) or all(c.z < -0.3 for c in cs):
        mortes.add(f); continue
    # le tambour sous la galerie : il cacherait le foyer
    if all(0.522 < z < ZL - 0.002 and r < 0.095 for r, z in vs):
        mortes.add(f); continue
    # la porte, en +x
    if any(c.x > P['mur'] - 0.6 and abs(c.y) < P['porte_l'] / 2 and c.z < P['porte_h'] for c in cs):
        mortes.add(f); continue
    # la brèche du parapet, là où la rampe arrive
    if all(c.z > H - 0.12 for c in cs) and all(math.hypot(c.x, c.y) > P['mur'] - 0.3 for c in cs) and all(z < ZL for r, z in vs):
        d = math.atan2(math.sin(angle_jeu(f.calc_center_median()) - fin), math.cos(angle_jeu(f.calc_center_median()) - fin))
        if P['breche'][0] < math.degrees(d) < P['breche'][1]:
            mortes.add(f); continue
print('faces', len(bm.faces), 'retirées', len(mortes))
bmesh.ops.delete(bm, geom=list(mortes), context='FACES')
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
bm.to_mesh(me); bm.free()

# matières : la pierre ternie, la coupole ternie, le verre de la lanterne
img = {}
for i in bpy.data.images:
    n = i.name.lower()
    img['c' if 'image_0' in n else 'm' if 'image_1' in n else 'n'] = i
print('images', {k: (v.name, v.size[:]) for k, v in img.items()})
px = np.array(img['c'].pixels[:]).reshape(img['c'].size[1], img['c'].size[0], 4)


def matiere(nom, teinte, rugosite, alpha=1.0, metal=None):
    m = bpy.data.materials.new(nom); m.use_nodes = True
    t = m.node_tree; b = t.nodes['Principled BSDF']
    c = t.nodes.new('ShaderNodeTexImage'); c.image = img['c']
    mix = t.nodes.new('ShaderNodeMix'); mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'; mix.inputs['Factor'].default_value = 1.0
    t.links.new(c.outputs['Color'], mix.inputs['A']); mix.inputs['B'].default_value = (*teinte, 1.0)
    t.links.new(mix.outputs['Result'], b.inputs['Base Color'])
    mr = t.nodes.new('ShaderNodeTexImage'); mr.image = img['m']; mr.image.colorspace_settings.name = 'Non-Color'
    sep = t.nodes.new('ShaderNodeSeparateColor'); t.links.new(mr.outputs['Color'], sep.inputs['Color'])
    if metal is None:
        t.links.new(sep.outputs['Blue'], b.inputs['Metallic'])
    else:
        b.inputs['Metallic'].default_value = metal
    ro = t.nodes.new('ShaderNodeMath'); ro.operation = 'MULTIPLY'; ro.inputs[1].default_value = rugosite
    t.links.new(sep.outputs['Green'], ro.inputs[0]); t.links.new(ro.outputs['Value'], b.inputs['Roughness'])
    nt = t.nodes.new('ShaderNodeTexImage'); nt.image = img['n']; nt.image.colorspace_settings.name = 'Non-Color'
    nm = t.nodes.new('ShaderNodeNormalMap'); t.links.new(nt.outputs['Color'], nm.inputs['Color']); t.links.new(nm.outputs['Normal'], b.inputs['Normal'])
    if alpha < 1.0:
        b.inputs['Alpha'].default_value = alpha
        m.surface_render_method = 'BLENDED'
    return m


pierre = matiere('pierre', P['pierre'], P['rugosite'], metal=0.0)
coupole = matiere('coupole', P['coupole'], P['rugosite'], metal=0.0)
verre = matiere('verre', P['verre'], 0.25, alpha=P['verre_alpha'], metal=0.0)
me.materials.clear()
for m in (pierre, coupole, verre):
    me.materials.append(m)
uv = me.uv_layers[0].data
Z0 = [d.value for d in me.attributes['z0'].data]
W, Hh = img['c'].size
nv = nc = 0
for p in me.polygons:
    zs = [Z0[i] for i in p.vertices]
    p.material_index = 0
    if min(zs) > 0.722:
        p.material_index = 1; nc += 1
    elif 0.615 < min(zs) and max(zs) < 0.722:
        u = sum(uv[l].uv[0] for l in p.loop_indices) / p.loop_total
        w = sum(uv[l].uv[1] for l in p.loop_indices) / p.loop_total
        cl = px[min(Hh - 1, max(0, int(w * Hh))), min(W - 1, max(0, int(u * W)))]
        if cl[2] > cl[0] + 0.04 and cl[2] >= cl[1]:
            p.material_index = 2; nv += 1
print('coupole', nc, 'verre', nv)

# Les créneaux : leur coin de l'image est pâle et lisse (des blocs de plastique, de près). Il
# prend la teinte du mur de la tour et le grain d'une pierre usée (grain : une image de mur).
R0 = [d.value for d in me.attributes['r0'].data]


def creneau(p):
    zs = [Z0[i] for i in p.vertices]; rs = [R0[i] for i in p.vertices]
    return (0.505 < min(zs) and max(zs) < 0.59 and min(rs) > 0.112) or (0.24 < min(zs) and max(zs) < 0.326 and min(rs) > 0.165)


def centre_uv(p):
    return (sum(uv[l].uv[0] for l in p.loop_indices) / p.loop_total, sum(uv[l].uv[1] for l in p.loop_indices) / p.loop_total)


mur = [px[min(Hh - 1, int(v * Hh)), min(W - 1, int(u * W)), :3] for u, v in
       (centre_uv(p) for p in me.polygons if p.material_index == 0 and 0.34 < Z0[p.vertices[0]] < 0.46 and R0[p.vertices[0]] < 0.125)]
teinte = np.median(np.array(mur), axis=0)
masque = np.zeros((Hh, W), bool)
nk = 0
for p in me.polygons:
    if p.material_index != 0 or not creneau(p):
        continue
    nk += 1
    pts = np.array([(uv[l].uv[0] * W, uv[l].uv[1] * Hh) for l in p.loop_indices])
    x0, y0 = np.floor(pts.min(0)).astype(int) - 1; x1, y1 = np.ceil(pts.max(0)).astype(int) + 1
    x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, W - 1), min(y1, Hh - 1)
    if x1 < x0 or y1 < y0:
        continue
    gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    dedans = np.zeros(gx.shape, bool)
    for k in range(1, len(pts) - 1):  # le polygone en éventail de triangles
        a_, b_, c_ = pts[0], pts[k], pts[k + 1]
        d = (b_[1] - c_[1]) * (a_[0] - c_[0]) + (c_[0] - b_[0]) * (a_[1] - c_[1])
        if abs(d) < 1e-9:
            continue
        l1 = ((b_[1] - c_[1]) * (gx - c_[0]) + (c_[0] - b_[0]) * (gy - c_[1])) / d
        l2 = ((c_[1] - a_[1]) * (gx - c_[0]) + (a_[0] - c_[0]) * (gy - c_[1])) / d
        dedans |= (l1 >= -0.02) & (l2 >= -0.02) & (1 - l1 - l2 >= -0.02)
    masque[y0:y1 + 1, x0:x1 + 1] |= dedans
g = bpy.data.images.load(P['grain'])
gw, gh = g.size
gr = np.array(g.pixels[:], dtype=np.float32).reshape(gh, gw, 4)[:, :, :3].mean(2)
gr = gr / max(gr.mean(), 1e-3)
yy, xx = np.nonzero(masque)
grain = gr[(yy * 2) % gh, (xx * 2) % gw][:, None]
px[yy, xx, :3] = (px[yy, xx, :3] * 0.35 + teinte * 0.65) * P['creneaux'] * np.clip(grain, 0.55, 1.4)
img['c'].pixels.foreach_set(px.astype(np.float32).ravel()); img['c'].update()
print('créneaux', nk, 'faces,', int(masque.sum()), 'pixels, teinte du mur', teinte.round(3))
for p in me.polygons:
    p.use_smooth = True
try:
    me.normals_split_custom_set([(0, 0, 0)] * len(me.loops))
except Exception as e:
    print('normales', e)
bpy.ops.object.shade_auto_smooth(angle=math.radians(40))
o.name = 'Phare'; me.name = 'Phare'
V = np.array([v.co[:] for v in me.vertices])
print('final tris', sum(len(p.vertices) - 2 for p in me.polygons), 'min', V.min(0).round(2), 'max', V.max(0).round(2))
for zz in [0.5, 3, 6, 8, 11, 14, 15.5, 17]:
    s = V[np.abs(V[:, 2] - zz) < 0.25]
    if len(s):
        rr = np.hypot(s[:, 0], s[:, 1]); print(f'  y {zz:5.1f} r {rr.min():.2f} .. {rr.max():.2f}')
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', export_image_format='WEBP', export_yup=True, export_apply=True)
