"""fabriquer.py : le gardien de l'étoile, « Le damné », prêt pour le jeu (damne.glb).

    ATELIER=<dossier> COULEURS=<damne_clair.glb> python3 outils/gardien_etoile/fabriquer.py sortie.glb

Il se sert des outils des squelettes réalistes (outils/squelettes, PR #728) : mêmes os, mêmes gestes de
KayKit. Le corps est celui du « Skeleton Lord » noirci, le crâne à cornes remplace le heaume, l'épée est la
sienne. COULEURS (facultatif) : le modèle montré dans la galerie, dont on reprend les images telles quelles.
Sources, dans $ATELIER/sources/<8 premières lettres>/modele.glb : a3f7b442 et 0d80a357 (assets/CREDITS.md)."""
import io, json, math, os, struct, sys, tempfile

SORTIE = os.path.abspath(sys.argv[1])
JEU = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
if os.environ.get("JEU"):
    JEU = os.path.abspath(os.environ["JEU"])
OUTIL = JEU + "/outils/squelettes/exporter.py"
sys.argv = [OUTIL]
source = open(OUTIL).read()


def changer(avant, apres):
    global source
    assert source.count(avant) == 1, (source.count(avant), avant)
    source = source.replace(avant, apres)


# Une quatrième image, la braise : l'outil des squelettes n'en a pas besoin.
changer("X=[np.zeros((cote,cote,4),'f4'),np.zeros((cote,cote,3),'f4'),np.zeros((cote,cote,3),'f4')]",
        "X=[np.zeros((cote,cote,4),'f4'),np.zeros((cote,cote,3),'f4'),np.zeros((cote,cote,3),'f4'),np.zeros((cote,cote,3),'f4')]")
changer("        if im: X[2][y:y+t,x:x+t]=lu(im,t)[...,:3]\n",
        "        if im: X[2][y:y+t,x:x+t]=lu(im,t)[...,:3]\n"
        "        im=next(iter(image_de(o,'Emission Color')),None)\n"
        "        if im: X[3][y:y+t,x:x+t]=lu(im,t)[...,:3]\n")
changer("image(r+'_relief',demi(X[2]),False)]", "image(r+'_relief',demi(X[2]),False),image(r+'_braise',demi(X[3]),True)]")
changer("K.new(q.outputs[0],b.inputs['Normal'])\n",
        "K.new(q.outputs[0],b.inputs['Normal']); K.new(T[3].outputs['Color'],b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value=1.\n")
exec(source)
from PIL import Image as PI, ImageFilter as PF


# --- Le charbon et la braise : repris de l'essai montré dans la galerie --------------------

def flou(a, r):
    return np.asarray(PI.fromarray((np.clip(a, 0, 1) * 255).astype("u1")).filter(PF.GaussianBlur(r)), float) / 255


def noeud_d_image(b, entree):
    for l in b.inputs[entree].links:
        n = l.from_node
        while n and n.type != "TEX_IMAGE":
            n = next((x.from_node for i in n.inputs for x in i.links), None)
        if n:
            return n


def principal(m):
    return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def bruler(L, graine=1, cote=1024, noir=.10, cendre=.34, braise=1., seuil=.045, force=5., metal=False, poudre=.35):
    """Charbon sur les creux, cendre sur les arêtes, braise au fond des creux les plus sombres."""
    for o in L:
        for m in o.data.materials:
            if not m or m.name in FAITES or not m.node_tree:
                continue
            FAITES.add(m.name)
            b = principal(m)
            t = noeud_d_image(b, "Base Color")
            if not t:
                continue
            im = t.image
            a = pixels(im, cote)
            h, w = a.shape[:2]
            l = a[..., :3].mean(2)
            e = min(h, w) / 1024
            fin, large = l - flou(l, 5 * e), l - flou(l, 28 * e)
            s = lambda x: x / (np.std(x) + 1e-6)
            r = np.clip(.5 + .20 * s(fin) + .17 * s(large), 0, 1)
            P = np.clip((bruit(h, w, graine + 7, ((5, 1), (17, .8), (60, .6), (200, .6))) - (1 - poudre)) * 4, 0, 1)
            v = noir * .35 + (noir * 1.9 - noir * .35) * r ** 1.6
            c = v[..., None] * np.array([1.05, .97, .92])
            f = (P * r ** 1.3 * .9)[..., None]
            c = c * (1 - f) + np.array([.98, .96, .95]) * cendre * (.55 + .6 * r[..., None]) * f
            creux = np.clip((-large - seuil) / .07, 0, 1) * np.clip((.42 - r) / .25, 0, 1)
            ou = np.clip((bruit(h, w, graine + 3, ((4, 1), (11, .8), (30, .4))) - .50) * 5, 0, 1)
            k = np.clip(creux * ou * braise * (.6 + .8 * bruit(h, w, graine + 9, ((60, 1), (180, .7)))), 0, 1)
            a[..., :3] = np.clip(c * (1 - .7 * k[..., None]), 0, 1)
            im.pixels.foreach_set(a.astype("f4").ravel())
            im.update()
            R = np.stack([np.clip(k * 1.25, 0, 1) ** 1.1, np.clip(k - .22, 0, 1) ** 1.5 * .62,
                          np.clip(k - .62, 0, 1) ** 2 * .35, np.ones_like(k)], 2)
            q = bpy.data.images.new(m.name + "_braise", w, h)
            q.pixels.foreach_set(R.astype("f4").ravel())
            q.update()
            n = m.node_tree.nodes.new("ShaderNodeTexImage")
            n.image = q
            m.node_tree.links.new(n.outputs["Color"], b.inputs["Emission Color"])
            b.inputs["Emission Strength"].default_value = force
            for x in ("Roughness", "Metallic"):
                for z in list(b.inputs[x].links):
                    m.node_tree.links.remove(z)
            b.inputs["Roughness"].default_value = .62 if metal else .93
            b.inputs["Metallic"].default_value = .55 if metal else 0
            print("BRULE", m.name, (w, h), "braise %.2f %%" % (100 * (k > .3).mean()), flush=True)


def crane(p, larg, z, y, **b):
    """Le crâne à cornes à la place de la tête. larg : sa largeur, cornes comprises."""
    L = charger("0d80a357", souder=True)
    total(L, 6500)
    bruler(L, **b)
    V = np.concatenate([lire(o) for o in L])
    lo, hi = V.min(0), V.max(0)
    q = larg / (hi[0] - lo[0])
    c = (lo + hi) / 2
    for o in L:
        ecrire(o, (lire(o) - [c[0], c[1], lo[2] + .46 * (hi[2] - lo[2])]) * q + [0, y, z])
        p.rigide(o, "head")


def reprendre_les_couleurs(p, fichier):
    """Les images du modèle montré dans la galerie, matière par matière ; l'épée, qu'il n'avait pas, reçoit
    la même clarté que l'armure."""
    b = open(fichier, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    suite = b[20 + n + 8:]
    images = {}
    for m in j["materials"]:
        t = j["textures"][m["pbrMetallicRoughness"]["baseColorTexture"]["index"]]
        v = j["bufferViews"][j["images"][t.get("source", t.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))]["bufferView"]]
        d = v.get("byteOffset", 0)
        images[m["name"]] = np.asarray(PI.open(io.BytesIO(suite[d:d + v["byteLength"]])).convert("RGBA"), "f4") / 255
    vus = {}
    for o, _, _ in p.M:
        for m in o.data.materials:
            nid = noeud_d_image(principal(m), "Base Color")
            if nid is None or m.name in vus:
                continue
            if m.name in images:
                a = images[m.name][::-1]
                neuf = bpy.data.images.new(m.name + "_vu", a.shape[1], a.shape[0], alpha=True)
                neuf.pixels.foreach_set(np.ascontiguousarray(a).ravel())
                neuf.update()
                # Un seul nœud peut servir à la couleur et à la transparence : on change l'image, pas les liens.
                nid.image = neuf
                vus[m.name] = "galerie"
            else:
                a = pixels(nid.image, 1024)
                l = np.median(a[..., :3].mean(2))
                corps = np.median(images["body"][..., :3].mean(2)) if "body" in images else l * 1.6
                a[..., :3] = np.clip(a[..., :3] * min(corps / max(l, 1e-3), 3.), 0, .9)
                nid.image.pixels.foreach_set(a.astype("f4").ravel())
                nid.image.update()
                vus[m.name] = "éclaircie x %.2f" % (corps / max(l, 1e-3))
    print("COULEURS", vus, "| dans la galerie :", sorted(images), flush=True)


seigneur_d_origine = seigneur


def damne():
    global patiner
    vieux = patiner
    patiner = lambda L, **x: bruler(L, graine=21, noir=.12, cendre=.36, metal=True, seuil=.085, braise=.55, force=3., poudre=.45)
    try:
        p, t, r, a = seigneur_d_origine()
    finally:
        patiner = vieux
    p.M = [m for m in p.M if not ("helm" in (m[0].get("orig") or "") or m[0].data.materials[0].name.startswith(("yeux", "halo")))]
    garde = {m[0] for m in p.M}
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o not in garde:
            bpy.data.objects.remove(o, do_unlink=True)
    H = p.J["head"]
    crane(p, .24, H[2] + .035, H[1] - .004, graine=12, noir=.13, cendre=.36, seuil=.05, braise=.45, force=3.)
    if os.environ.get("COULEURS"):
        reprendre_les_couleurs(p, os.environ["COULEURS"])
    print("MORCEAUX", [(m[0].name, m[0].get("orig"), m[0].data.materials[0].name) for m in p.M],
          "triangles", triangles([m[0] for m in p.M]), flush=True)
    return p, 3.4, r, a


piece = lambda o, W, T: ["Corps"] * len(T)  # il ne tombe pas en morceaux : un seul dessin
ROLES["seigneur"] = damne
NOMS["seigneur"] = "damne"
COMMUN = ["Idle_Combat", "Walking_A", "Running_A", "Hit_A", "Death_A", "Spawn_Ground_Skeletons"]
CLIPS["seigneur"] = ["2H_Melee_Idle", "2H_Melee_Attack_Chop", "2H_Melee_Attack_Slice", "2H_Melee_Attack_Spin", "Spellcast_Raise"]
os.makedirs(R_ + "sorties", exist_ok=True)
exporter("seigneur")
os.replace(R_ + "sorties/damne.glb", SORTIE)
print("ECRIT", SORTIE, os.path.getsize(SORTIE) // 1024, "Ko", flush=True)
