#!/usr/bin/python3 -I
"""fabriquer.py <projet> <sortie> [--galerie galerie.json] : la liste des modèles à noter, et le paquet facultatif.

Écrit dans <sortie> :
  modeles_a_noter.json   la liste des modèles du jeu, à copier dans scripts/bdd/data/
  paquet/                ce qui va dans le .pck : liste.json, m/*.glb.gz, images/*.webp (paquet.gd le ferme)
  CREDITS-modeles.txt    auteur, licence et page de chaque modèle du paquet, à livrer avec lui
  bilan.txt              combien, combien pèsent-ils, et ce qui est écarté, avec la raison

Rien n'est changé dans <projet>. Les modèles du jeu ne sont pas recopiés, sauf ceux que la fabrication des joueurs laisse
dehors (outils/livraison/reserve.py). Les images sont réduites à IMAGE points, en WebP, chacune une seule fois.
galerie.json : d'autres modèles, déjà triés : [{id, nom, auteur, licence, page, categorie, fichier}] ; « $BANQUE » est remplacé.
Chaque modèle ne garde que sa pose de repos et ce qui se voit, puis il est compressé (gzip).
Besoin de numpy et de Pillow ; de gltfpack pour alléger ceux de la galerie. À jouer sur le serveur."""
import argparse, gzip, hashlib, importlib.util, io, json, os, re, struct, subprocess, sys, tempfile, zipfile
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import unquote
import numpy as np
from PIL import Image

ICI = Path(__file__).resolve().parent
IMAGE, QUALITE, TRIANGLES = 1024, 88, 100_000
LICENCES = re.compile(r'^(CC0|CC[- ]BY(-NC)?(-SA)?( \d\.\d)?|MIT|domaine public|celle du jeu)', re.I)   # ni ND, ni inconnue
MODELES = ('.glb', '.gltf')


# --- Lire et écrire un glTF --------------------------------------------------------------------------

def ouvrir(p, racine):
    """(description, octets de géométrie), d'un .glb ou d'un .gltf et de ses .bin. Rien ne se lit hors de [racine]."""
    b = p.read_bytes()
    if b[:4] == b'glTF':
        n = struct.unpack('<I', b[12:16])[0]; j = json.loads(b[20:20 + n]); q = 20 + n
        return j, b[q + 8:q + 8 + struct.unpack('<I', b[q:q + 4])[0]] if q + 8 <= len(b) else b''
    j = json.loads(b); morceaux = b''; debuts = []
    for t in j.get('buffers', []):
        while len(morceaux) % 4: morceaux += b'\0'
        debuts.append(len(morceaux)); morceaux += _adresse(p, t['uri'], racine)
    for v in j.get('bufferViews', []): v['byteOffset'] = v.get('byteOffset', 0) + debuts[v['buffer']]; v['buffer'] = 0
    j['buffers'] = [{'byteLength': len(morceaux)}] if morceaux else []
    return j, morceaux


def _adresse(p, uri, racine):
    if uri.startswith('data:'):
        import base64; return base64.b64decode(uri.split(',', 1)[1])
    f = (p.parent / unquote(uri)).resolve()
    if not f.is_relative_to(racine.resolve()): raise ValueError('fichier hors du dossier')
    return f.read_bytes()


def sans_habit(j, a_nous, importe):
    """Vrai si le jeu lui met sa matière à part : seul, il serait blanc, ou montrerait les couleurs qui nous servent de repères.
    [a_nous] : un modèle préparé pour le jeu ; ailleurs, une couleur de sommet est une vraie couleur, et le blanc peut être voulu.
    [importe] : le texte de son .import, qui peut lui donner des matières ; elles comptent si le jeu l'ouvre par là."""
    A, M = j.get('accessors', []), j.get('materials', []); nu = tout = 0
    dehors = set(re.findall(r'"([^"]+)": \{[^{}]*"use_external/enabled": true', importe))
    for p in (p for m in j.get('meshes', []) for p in m['primitives']):
        n = A[p['indices'] if 'indices' in p else p['attributes']['POSITION']]['count']; tout += n
        m = M[p['material']] if 'material' in p else {}; d = m.get('pbrMetallicRoughness', {}); c = d.get('baseColorFactor', [1, 1, 1, 1])[:3]
        if 'baseColorTexture' in d or 'extensions' in m or m.get('name') in dehors: continue
        blanc = max(c) - min(c) < .02 and min(c) > .75
        nu += n * (blanc and (a_nous or 'COLOR_0' not in p['attributes']))
    return nu > (.3 if a_nous else .95) * tout


def lire(j, bin_, n):
    """Les valeurs d'un accesseur, une ligne par élément."""
    a = j['accessors'][n]; dt = np.dtype(TYPES[a['componentType']]); k = PARTS[a['type']]; q = a['count']
    def tranche(vue, debut, combien, dt, k):
        v = j['bufferViews'][vue]; pas = v.get('byteStride') or dt.itemsize * k; o = v.get('byteOffset', 0) + debut
        if v.get('extensions'): raise ValueError('géométrie compressée')
        if o + pas * (combien - 1) + dt.itemsize * k > len(bin_): raise ValueError('géométrie coupée')
        return np.ndarray((combien, k), dt, bin_, o, (pas, dt.itemsize)).copy()
    x = tranche(a['bufferView'], a.get('byteOffset', 0), q, dt, k) if 'bufferView' in a else np.zeros((q, k), dt)
    if 'sparse' in a:
        s = a['sparse']; i, w = s['indices'], s['values']
        x[tranche(i['bufferView'], i.get('byteOffset', 0), s['count'], np.dtype(TYPES[i['componentType']]), 1)[:, 0]] = tranche(w['bufferView'], w.get('byteOffset', 0), s['count'], dt, k)
    return x


REPOS = ('idle', 'attente', 'repos')
TYPES = {5120: 'i1', 5121: 'u1', 5122: '<i2', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
PARTS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT2': 4, 'MAT3': 9, 'MAT4': 16}


def ranger(p, racine, paquet, nom):
    """Écrit m/<nom>.glb.gz : la géométrie qui se voit, et ses images à part, réduites."""
    j, bin_ = ouvrir(p, racine); images = []
    for i in j.get('images', []):
        if 'bufferView' in i:
            v = j['bufferViews'][i['bufferView']]; o = v.get('byteOffset', 0); d = bin_[o:o + v['byteLength']]
        else: d = _adresse(p, i['uri'], racine)
        images.append({'uri': 'images/' + _image(d, paquet), 'mimeType': 'image/webp'})
    if images:
        j['images'] = images
        for t in j.get('textures', []):
            s = t.pop('source', None); e = t.pop('extensions', {})
            s = next((x['source'] for x in e.values() if 'source' in x), s)
            if s is not None: t['extensions'] = {'EXT_texture_webp': {'source': s}}
        for c in ('extensionsUsed', 'extensionsRequired'):
            j[c] = sorted(set(j.get(c, [])) - {'KHR_texture_basisu', 'MSFT_texture_dds'} | {'EXT_texture_webp'})
    neuf = serrer(j, bin_)
    t = json.dumps(j, separators=(',', ':'), ensure_ascii=False).encode(); t += b' ' * (-len(t) % 4); neuf += b'\0' * (-len(neuf) % 4)
    tout = struct.pack('<4sII', b'glTF', 2, 20 + len(t) + (8 + len(neuf) if neuf else 0)) + struct.pack('<I4s', len(t), b'JSON') + t
    if neuf: tout += struct.pack('<I4s', len(neuf), b'BIN\0') + neuf
    (paquet / 'm' / (nom + '.glb.gz')).write_bytes(gzip.compress(tout, 6, mtime=0))


def serrer(j, bin_):
    """Ne garde que le geste de repos et les données qui servent, chacune à part. Change j, rend les octets."""
    gestes = j.get('animations', [])
    if len(gestes) > 1: j['animations'] = [next((a for a in gestes if any(r in a.get('name', '').lower() for r in REPOS)), gestes[0])]
    formes_bougent = any(c['target'].get('path') == 'weights' for a in j.get('animations', []) for c in a['channels'])
    cartes = {int(n) for n in re.findall(r'"texCoord": (\d+)', json.dumps(j.get('materials', [])))} | {0}
    A = j.get('accessors', []); neuf = bytearray(); vues, lus, rangs = [], [], {}   # lire() a besoin des anciennes vues jusqu'au bout
    def garder(n, indices=False):
        if n in rangs: return rangs[n]
        x = lire(j, bin_, n); a = {k: v for k, v in A[n].items() if k not in ('bufferView', 'byteOffset', 'sparse')}
        if indices and a['componentType'] == 5125 and x.max(initial=0) < 65535: x = x.astype('<u2'); a['componentType'] = 5123
        while len(neuf) % 4: neuf.append(0)
        ligne = x.dtype.itemsize * x.shape[1]; plein = -(-ligne // 4) * 4 if not indices and ligne % 4 else ligne   # un sommet commence toujours sur 4 octets
        d = np.pad(x.view('u1').reshape(len(x), -1), ((0, 0), (0, plein - ligne))).tobytes()
        v = {'buffer': 0, 'byteOffset': len(neuf), 'byteLength': len(d)}
        if plein != ligne: v['byteStride'] = plein
        neuf.extend(d); vues.append(v); a['bufferView'] = len(vues) - 1; lus.append(a); rangs[n] = len(lus) - 1
        return rangs[n]
    for m in j.get('meshes', []):
        formes = formes_bougent or any(m.get('weights', []))
        if not formes: m.pop('weights', None)
        for p in m['primitives']:
            if (p.get('extensions') or {}).keys() - {'KHR_materials_variants'}: raise ValueError('géométrie compressée')
            p['attributes'] = {k: garder(n) for k, n in p['attributes'].items() if re.match(r'POSITION|NORMAL|COLOR_0|JOINTS|WEIGHTS', k) or k.startswith('TEXCOORD_') and int(k[9:]) in cartes}
            if 'indices' in p: p['indices'] = garder(p['indices'], True)
            if formes: p['targets'] = [{k: garder(n) for k, n in c.items() if k != 'TANGENT'} for c in p.get('targets', [])]
            else: p.pop('targets', None)
    for s in j.get('skins', []):
        if 'inverseBindMatrices' in s: s['inverseBindMatrices'] = garder(s['inverseBindMatrices'])
    for a in j.get('animations', []):
        for s in a['samplers']: s['input'], s['output'] = garder(s['input']), garder(s['output'])
    for n in j.get('nodes', []): n.pop('weights', None); (n.get('extensions') or {}).pop('EXT_mesh_gpu_instancing', None)
    j['accessors'], j['bufferViews'], j['buffers'] = lus, vues, [{'byteLength': len(neuf)}]
    return neuf


def _image(d, paquet):
    n = hashlib.sha256(d).hexdigest()[:20] + '.webp'; o = paquet / 'images' / n
    if not o.exists():
        with Image.open(io.BytesIO(d)) as im:
            if im.mode in ('I;16', 'I;16B', 'I'): im = im.point(lambda v: v / 256).convert('L')
            im = im.convert('RGBA' if im.mode in ('RGBA', 'LA', 'PA') or 'transparency' in im.info else 'RGB')
            if im.mode == 'RGBA' and im.getchannel('A').getextrema()[0] == 255: im = im.convert('RGB')
            if max(im.size) > IMAGE: im = im.resize([max(1, round(c * IMAGE / max(im.size))) for c in im.size], Image.LANCZOS)
            t = o.with_suffix(f'.{os.getpid()}-{id(im)}'); im.save(t, 'WEBP', quality=QUALITE, method=4, exact=False); os.replace(t, o)
    return n


# --- Qui l'a fait -----------------------------------------------------------------------------------

def tableaux(projet):
    """{chemin sans extension: {nom, auteur, licence, page}}, lu dans les SOURCES.md de la banque."""
    faits = {}
    for f in sorted((projet / 'banque').rglob('SOURCES.md')):
        tete = None
        for l in f.read_text(encoding='utf-8').split('\n'):
            if not l.startswith('|'): tete = None; continue
            c = [x.strip() for x in l.strip().strip('|').split('|')]
            if tete is None: tete = [x.lower() for x in c]; continue
            if set(l) <= set('|-: '): continue
            d = dict(zip(tete, c)); m = re.match(r'`([^`]+)`', c[0])
            if not m: continue
            page = re.search(r'https?://[^\s|,)]+', l)
            faits[str(f.parent.relative_to(projet) / re.sub(r'\.(glb|gltf)$', '', m[1]))] = {k: v for k, v in {'nom': d.get('titre'), 'auteur': d.get('auteur'),
                'licence': d.get('licence'), 'page': page and page[0]}.items() if v and v.lower() not in ('le même', 'la même')}
    return faits


def credits_du_jeu(projet):
    """[(chemin ou motif, {auteur, licence, page})], lu dans assets/CREDITS.md ; le plus précis d'abord."""
    r = []
    for l in (projet / 'assets/CREDITS.md').read_text(encoding='utf-8').split('\n'):
        c = [x.strip() for x in l.strip().strip('|').split('|')]
        if not l.startswith('| `') or len(c) < 3: continue
        page = re.search(r'https?://[^\s|,)]+', c[0]); dossier = ''; tete = re.split(r' — | – ', c[0])[0]
        for x in re.findall(r'`([^`]+)`', tete):
            x = re.sub(r'\.glb$', '', x)
            if '/' in x: dossier = x.rsplit('/', 1)[0]
            elif dossier: x = dossier + '/' + x
            r.append(('assets/' + x.rstrip('/'), {'auteur': re.sub(r'\*\*|\(https?://[^)]*\)', '', c[1]).strip(), 'licence': c[2], 'page': page and page[0]}))
    return sorted(r, key=lambda x: -len(x[0]))


def credit(chemin, lignes):
    for motif, f in lignes:
        if motif.endswith('*') and chemin.startswith(motif[:-1]) or chemin == motif or chemin.startswith(motif + '/'): return f
    return {}


def du_dossier(chemin, dossiers):
    m = [d for d in dossiers if chemin.startswith(d + '/')]
    return (max(m, key=len), dossiers[max(m, key=len)]) if m else (None, None)


def court(texte, n):
    return texte if len(texte) <= n else texte[:n].rsplit(' ', 1)[0].rstrip(' ,;') + '…'


def beau(nom, mots={}):
    nom = re.sub(r'\.gltf$', '', nom)
    if not mots: nom = re.sub(r'_(?=[^_]*\d)[A-Za-z0-9]{10,11}$|_[0-9a-f]{8}([0-9a-f]{24})?$', '', nom)   # le numéro du site
    nom = re.sub(r'(?<=[a-z])(?=[A-Z])', ' ', nom); nom = ' '.join(mots.get(m, m) for m in re.sub(r'[-_]+', ' ', nom).split())
    return nom[:1].upper() + nom[1:]


def rencontres(boss, lignes):
    """{identifiant Sketchfab: quête} : les modèles d'origine des boss, d'après les pages de nos crédits."""
    faits = {}
    for d, quete in boss.items():
        for motif, f in lignes:
            i = re.search(r'[0-9a-f]{32}', f['page'] or '')   # la première page de la ligne : son corps, pas ses accessoires
            if i and (motif == d or motif.startswith(d + '/')): faits.setdefault(i[0], quete)
    return faits


def quete_de(m, boss, origines):
    d = [b for b in boss if m['id'] == b or m['id'].startswith(b + '/')]
    return boss[max(d, key=len)] if d else next((q for i, q in origines.items() if i in m['id'] or i in m['page']), None)


# --- Tout réunir --------------------------------------------------------------------------------------

def main():
    a = argparse.ArgumentParser(); a.add_argument('projet', type=Path); a.add_argument('sortie', type=Path); a.add_argument('--galerie', type=Path); a = a.parse_args()
    projet, sortie = a.projet.resolve(), a.sortie.resolve(); S = json.loads((ICI / 'sources.json').read_text(encoding='utf-8')); paquet = sortie / 'paquet'
    for d in ('m', 'images'): (paquet / d).mkdir(parents=True, exist_ok=True)
    techniques, doubles = re.compile(S['techniques']), re.compile(S['doubles']); ecartes = Counter(); detail = []
    def ecarter(quoi, pourquoi): ecartes[pourquoi] += 1; detail.append(f'{pourquoi}\t{quoi}')
    jeu, dehors, vus, ids = [], [], {}, set()
    T, C = tableaux(projet), credits_du_jeu(projet); reserve = hors_du_paquet(projet)
    travail = []
    for racine, dossiers in (('assets', S['jeu']), ('banque', S['banque']), ('assets/kaykit', S['banque'])):
        for p in sorted((projet / racine).rglob('*')):
            r = str(p.relative_to(projet))
            if p.suffix.lower() not in MODELES or racine == 'assets' and r.startswith('assets/kaykit/'): continue
            sans = re.sub(r'\.(glb|gltf)$', '', r); dossier, D = du_dossier(sans, dossiers)
            if D is None: continue
            sans = re.sub(r'\.gltf$', '', sans); nom = sans.rsplit('/', 1)[1]
            if techniques.search(nom): ecarter(r, 'version technique'); continue
            if doubles.search(r): ecarter(r, 'même modèle, autre couleur'); continue
            if sans in S['exclus']: ecarter(r, 'habillé par le jeu : seul, il n\'a pas ses vraies couleurs'); continue
            h = hashlib.sha256(p.read_bytes()).hexdigest()
            if h in vus or sans in ids: ecarter(r, 'copie exacte d\'un autre'); continue
            try: j, _ = ouvrir(p, projet)
            except Exception as e: ecarter(r, f'illisible : {e}'); continue
            if not j.get('meshes'): ecarter(r, 'gestes seuls'); continue
            i = p.with_name(p.name + '.import'); dedans = racine == 'assets' and r not in reserve
            if sans_habit(j, D.get('tour', 2) < 3 and not D.get('vraies_couleurs'), i.read_text(encoding='utf-8') if dedans and i.exists() else ''): ecarter(r, 'habillé par le jeu : seul, il n\'a pas ses vraies couleurs'); continue
            q = {k: v for k, v in (T.get(sans) or credit(sans, C)).items() if v}
            if q.get('licence') == 'comme le jeu': q.update(auteur='fait pour le jeu', licence='celle du jeu')
            elif not LICENCES.match(q.get('licence', D.get('licence', ''))) or q.get('auteur', '').startswith('voir '): q = {k: q[k] for k in ('nom', 'page') if k in q}   # la case renvoie ailleurs : le dossier répond
            q = {**{k: D[k] for k in ('auteur', 'licence', 'page') if k in D}, **q}
            if not q.get('auteur') or not LICENCES.match(q.get('licence', '')) or re.search(r'\bND\b', q['licence']): ecarter(r, 'auteur ou licence pas trouvés'); continue
            vus[h] = r; ids.add(sans)
            m = {'id': sans, 'nom': S['noms'].get(sans) or q.get('nom') or beau(nom, S['mots'] if racine == 'assets' else {}), 'auteur': court(q['auteur'], 90), 'licence': court(re.sub(r' ?\([^)]*\)?|\*', '', q['licence']), 40), 'page': q.get('page') or '',
                'categorie': D['categorie'], 'tour': D.get('tour', 2)}
            if racine == 'assets' and r not in reserve: jeu.append({**m, 'chemin': 'res://' + r})
            else: travail.append((m, p))
    for m in json.loads(a.galerie.read_text(encoding='utf-8')) if a.galerie else []:
        travail.append(({**{k: m[k] for k in ('id', 'nom', 'auteur', 'licence', 'page', 'categorie')}, 'tour': 1}, Path(m['fichier'].replace('$BANQUE', os.environ.get('BANQUE', '')))))
    def un(t):
        m, p = t; nom = hashlib.sha256(m['id'].encode()).hexdigest()[:16]
        try:
            if m['id'].startswith('sketchfab/'):
                with tempfile.TemporaryDirectory() as d: ranger(*alleger(p, Path(d)), paquet, nom)
            else: ranger(p, projet, paquet, nom)
            return {**m, 'chemin': f'res://modeles_a_noter/m/{nom}.glb.gz'}, ''
        except Exception as e: return m, f'pas pu être préparé : {type(e).__name__} {str(e)[:120]}'
    with ThreadPoolExecutor(int(os.environ.get('FILS', '4'))) as e:
        for m, raison in e.map(un, travail):
            if raison: ecarter(m['id'], raison)
            else: dehors.append(m)
    origines = rencontres(S['boss'], C)
    for m in jeu + dehors:
        quete = quete_de(m, S['boss'], origines)
        if quete: m['quete'] = quete
    print('cachés avant leur quête :', ' ; '.join(sorted(f"{m['nom']} ({m['quete'][:2]})" for m in jeu + dehors if 'quete' in m)))
    forme = lambda l: '[\n' + ',\n'.join('\t\t' + json.dumps(m, ensure_ascii=False) for m in sorted(l, key=lambda m: m['id'])) + '\n\t]'
    (paquet / 'liste.json').write_text('{"modeles": ' + forme(dehors) + '}\n', encoding='utf-8')
    dit = 'Fait par outils/modeles_a_noter/fabriquer.py, ne pas changer à la main. Les modèles du jeu qu\'on note chez le montreur (scripts/galerie/modeles_a_noter.gd). « id » : le nom stable, il ne change jamais. « tour » : 1 passe avant 2. « paquet » : le fichier facultatif qui apporte les autres.'
    (sortie / 'modeles_a_noter.json').write_text('{\n\t"_lisez_moi": ' + json.dumps(dit, ensure_ascii=False) + ',\n\t"categories": ' + json.dumps(S['categories'], ensure_ascii=False)
        + ',\n\t"paquet": ' + json.dumps({'fichier': S['fichier'], 'modeles': len(dehors)}, ensure_ascii=False) + ',\n\t"modeles": ' + forme(jeu) + '\n}\n', encoding='utf-8')
    (sortie / 'CREDITS-modeles.txt').write_text('Les modèles de ' + S['fichier'] + '. Tous ont été allégés et leurs images réduites.\r\n\r\n' + ''.join(
        f"{m['nom']} : {m['auteur']}, {m['licence']}{', ' + m['page'] if m['page'] else ''}\r\n" for m in sorted(dehors, key=lambda m: (m['auteur'].lower(), m['nom']))), encoding='utf-8')
    poids = lambda d: sum(f.stat().st_size for f in (paquet / d).iterdir()) / 1e6
    bilan = [f'{len(jeu)} modèles du jeu ; {len(dehors)} dans le paquet : formes {poids("m"):.0f} Mo, images {poids("images"):.0f} Mo',
        'par tour : ' + str(dict(Counter(m['tour'] for m in jeu + dehors))), 'par catégorie : ' + str(dict(Counter(m['categorie'] for m in jeu + dehors))), 'écartés : ' + str(dict(ecartes.most_common()))]
    print('\n'.join(bilan)); (sortie / 'bilan.txt').write_text('\n'.join(bilan + [''] + sorted(detail)) + '\n', encoding='utf-8')
    return 0 if jeu and dehors else 1


def hors_du_paquet(projet):
    """Les fichiers que la fabrication des joueurs n'emporte pas."""
    s = importlib.util.spec_from_file_location('reserve', projet / 'outils/livraison/reserve.py'); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
    return set(m.jamais_charges(str(projet), m.dossiers()))


def alleger(source, d):
    """Une archive ou un .glb venu d'ailleurs : dézippé à part, puis environ TRIANGLES triangles, sans compression
    à décoder. Rend (fichier, dossier où sont ses images)."""
    src, racine = source, source.parent
    if source.suffix == '.zip':
        t = d / 'source'; t.mkdir()
        with zipfile.ZipFile(source) as z:
            if sum(i.file_size for i in z.infolist()) > 6e9: raise ValueError('archive trop grosse')
            for i in z.infolist():
                if not (t / i.filename).resolve().is_relative_to(t.resolve()) or (i.external_attr >> 16) & 0o170000 == 0o120000: raise ValueError('chemin interdit')
            z.extractall(t)
        trouves = sorted([*t.rglob('*.gltf'), *t.rglob('*.glb')], key=lambda p: -p.stat().st_size)
        if not trouves: raise ValueError('ni glTF ni GLB')
        src, racine = trouves[0], t
    n = triangles(ouvrir(src, racine)[0])
    if n <= TRIANGLES * 1.3: return src, racine
    r = d / 'leger.glb'
    for plus in (['-se', '0.02'], ['-se', '0.05', '-sa']):   # la seconde fois, il peut fermer des détails
        x = subprocess.run(['gltfpack', '-i', str(src), '-o', str(r), '-noq', '-km', '-kn', '-si', f'{TRIANGLES / n:.4f}', *plus], capture_output=True, text=True)
        if x.returncode: raise ValueError('gltfpack : ' + (x.stderr or x.stdout)[-100:])
        if triangles(ouvrir(r, d)[0]) <= TRIANGLES * 1.8: break
    return r, d


def triangles(j):
    A = j.get('accessors', []); n = 0
    for m in j.get('meshes', []):
        for p in m['primitives']: n += A[p['indices'] if 'indices' in p else p['attributes']['POSITION']]['count'] // 3
    return n


if __name__ == '__main__': sys.exit(main())
