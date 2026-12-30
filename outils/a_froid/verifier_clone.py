#!/usr/bin/env python3
"""verifier_clone.py <clone> [--apres-import] : ce qu'un clone neuf montre chez quelqu'un d'autre (Windows compris).
Sans lancer Godot : fichiers en double à la casse près, noms interdits sous Windows, chemins trop longs, chemins
de notre PC, res:// introuvables ou à la mauvaise casse, uid:// sans propriétaire, .import ou .uid absents.
--apres-import : en plus, ce que le premier import a créé ou réécrit dans le clone (git status).
Écrit ECHEC (ça casse chez lui) ou AVERTISSEMENT (sans effet, à savoir). Code 1 si un ECHEC."""
import os, re, sys, subprocess, time, collections
clone = sys.argv[1]; apres = '--apres-import' in sys.argv
def heure(): return time.strftime('%H:%M:%S')
def dire(genre, texte): print(f'[{heure()}] {genre} : {texte}', flush=True)
fichiers = subprocess.run(['git', '-C', clone, 'ls-files', '-z'], capture_output=True, check=True).stdout.decode().split('\0')
fichiers = [f for f in fichiers if f]
connus = set(fichiers); en_bas = collections.defaultdict(list)
for f in fichiers: en_bas[f.lower()].append(f)
dossiers = set()
for f in fichiers:
    p = f.split('/')
    for i in range(1, len(p)): dossiers.add('/'.join(p[:i]))
echecs = []; avert = []
def echec(t): echecs.append(t); dire('ECHEC', t)
def avertir(t): avert.append(t); dire('AVERTISSEMENT', t)
# 1. Deux fichiers qui n'en font qu'un sous Windows ou macOS
for bas, L in en_bas.items():
    if len(L) > 1: echec('mêmes noms à la casse près (un seul survit sous Windows) : ' + ', '.join(L))
bas_dossiers = collections.defaultdict(set)
for d in dossiers: bas_dossiers[d.lower()].add(d)
for bas, L in bas_dossiers.items():
    if len(L) > 1: echec('dossiers de même nom à la casse près : ' + ', '.join(sorted(L)))
# 2. Noms interdits sous Windows
RESERVES = {'con', 'prn', 'aux', 'nul'} | {f'com{i}' for i in range(10)} | {f'lpt{i}' for i in range(10)}
for f in fichiers:
    for morceau in f.split('/'):
        if re.search(r'[<>:"|?*\\]', morceau) or morceau.endswith((' ', '.')) or morceau.split('.')[0].lower() in RESERVES:
            echec('nom impossible sous Windows : ' + f); break
# 3. Chemins trop longs sous Windows (260 caractères sans réglage spécial), clone dans un dossier ordinaire
# Le dossier du clone chez lui : le disque, son dossier personnel (un nom de dix signes), Documents, GitHub,
# mon-jeu, et la barre de fin : 45 signes.
BASE = 45
plus_long = max(fichiers, key=len)
# l'import écrit .godot/imported/<nom>-<32 signes>.<format>.ctex (ou .scn, .mesh…)
def importe(f): return '.godot/imported/' + os.path.basename(f) + '-' + 'x' * 32 + '.s3tc.ctex'
plus_long_importe = max((importe(f) for f in fichiers if f.endswith('.import')), key=len, default='')
for f in fichiers:
    if BASE + len(f) >= 260: echec(f'chemin de {BASE + len(f)} caractères sous Windows (plus de 259) : {f}')
dire('MESURE', f'chemin le plus long : {BASE + len(plus_long)} caractères, cloné dans un dossier de {BASE} signes ({plus_long})')
if plus_long_importe:
    n = BASE + len(plus_long_importe[:-len('.import')])
    texte = f'fichier importé le plus long : {n} caractères ({plus_long_importe})'
    echec(texte) if n >= 260 else dire('MESURE', texte)
# 4. Textes que Godot lit
TEXTES = ('.gd', '.tscn', '.tres', '.gdshader', '.gdshaderinc', '.json', '.cfg', '.godot', '.import', '.cs', '.gdextension')
def du_jeu(f): return not f.startswith(('outils/', 'docs/', 'addons/gut/')) and f.endswith(TEXTES)
# Un chemin qui ne vaut que sur une machine : sous le dossier des dossiers personnels de celle-ci,
# dans ses fichiers temporaires ou ses disques montés, ou commençant par une lettre de disque.
MAISONS = re.escape(os.path.dirname(os.path.expanduser('~')).rstrip('/') + '/')
PERSO = re.compile(MAISONS + r'[A-Za-z0-9_.-]+|/tmp/|/mnt/[a-z]/|\b[A-Za-z]:[\\/][A-Za-z]|\\\\wsl')
RES = re.compile(r'res://(?:[^"\'\s\)\]\}<>,\[]|\[[^\]"\']*\])+')
UID_REF = re.compile(r'uid://[a-z0-9]+')
uids_definis = {}; uids_cites = collections.defaultdict(set)
for f in fichiers:
    if f.endswith('.uid'):
        try: uids_definis[open(os.path.join(clone, f), errors='replace').read().strip()] = f
        except OSError: pass
for f in fichiers:
    if not f.endswith(TEXTES): continue
    try: texte = open(os.path.join(clone, f), errors='replace').read()
    except OSError as e: echec(f'illisible : {f} ({e})'); continue
    if f.endswith(('.import', '.tscn', '.tres')):
        m = re.search(r'^\[(?:remap|gd_scene|gd_resource)[^\]]*?\buid="(uid://[a-z0-9]+)"', texte, re.M) or re.search(r'^uid="(uid://[a-z0-9]+)"', texte, re.M)
        if m: uids_definis.setdefault(m[1], f)
    if not du_jeu(f): continue
    for n, ligne in enumerate(texte.splitlines(), 1):
        if PERSO.search(ligne) and not ligne.lstrip().startswith(('#', '##')) and not os.path.basename(f).startswith('test_'):
            echec(f'chemin de notre PC ou du serveur : {f}:{n} : {ligne.strip()[:160]}')
        for r in RES.findall(ligne):
            r = r.rstrip('.;:'); c = r[len('res://'):]
            if not c or any(x in c for x in '%{$*') or c.endswith('/') or c.startswith('.godot/'): continue
            if '::' in c: c = c.split('::')[0]
            if c in connus or c in dossiers: continue
            if c.lower() in en_bas or c.lower() in bas_dossiers:
                echec(f'casse différente (marche ici, cassé dans un export ou sous Linux chez lui) : {f}:{n} cite {r}, le fichier est {(en_bas.get(c.lower()) or sorted(bas_dossiers[c.lower()]))[0]}')
            elif f.endswith(('.tscn', '.tres', 'project.godot')) or re.search(r'(preload|load|ext_resource)\s*\(?\s*["\']' + re.escape(r), ligne) or 'path="' + r in ligne:
                (avertir if f.endswith('.gd') and 'preload' not in ligne else echec)(f'fichier absent du dépôt : {f}:{n} cite {r}')
        for u in UID_REF.findall(ligne): uids_cites[u].add(f)
for u, L in sorted(uids_cites.items()):
    if u not in uids_definis: avertir(f'{u} sans fichier qui le porte (Godot passe par le chemin écrit à côté, s\'il y en a un) : cité par {", ".join(sorted(L)[:3])}')
# 5. .uid et .import absents
for f in fichiers:
    if f.endswith(('.gd', '.gdshader', '.gdshaderinc')) and not f.startswith(('outils/',)) and f + '.uid' not in connus:
        avertir(f'.uid absent (Godot le crée au premier import, chacun le sien) : {f}')
IMPORTABLES = ('.png', '.jpg', '.jpeg', '.webp', '.svg', '.glb', '.gltf', '.fbx', '.obj', '.blend', '.wav', '.ogg', '.mp3', '.ttf', '.otf', '.exr', '.hdr', '.tga', '.bmp')
ignores = set(subprocess.run(['git', '-C', clone, 'check-ignore', '--stdin', '-z', '--no-index'], input='\0'.join(fichiers).encode(), capture_output=True).stdout.decode().split('\0'))
def sous_gdignore(f):
    p = f.split('/')
    return any('/'.join(p[:i] + ['.gdignore']) in connus for i in range(len(p)))
sans_import = [f for f in fichiers if f.lower().endswith(IMPORTABLES) and f + '.import' not in connus and not sous_gdignore(f) and not f.startswith('outils/')]
for f in sans_import[:40]: avertir(f'.import absent (réglages d\'import par défaut chez lui, nouvel uid) : {f}')
if len(sans_import) > 40: avertir(f'… et {len(sans_import) - 40} autres .import absents')
orphelins = [f for f in fichiers if f.endswith('.import') and f[:-7] not in connus]
for f in orphelins[:20]: avertir(f'.import sans son fichier : {f}')
# 6. Après l'import : ce que Godot a écrit dans le clone
if apres:
    s = subprocess.run(['git', '-C', clone, 'status', '--porcelain', '-z', '--untracked-files=all'], capture_output=True, check=True).stdout.decode().split('\0')
    nouveaux = [x[3:] for x in s if x.startswith('??')]; changes = [x[3:] for x in s if x[:2].strip() and not x.startswith('??')]
    for f in nouveaux[:60]: avertir(f'créé par le premier import (absent du dépôt) : {f}')
    if len(nouveaux) > 60: avertir(f'… et {len(nouveaux) - 60} autres fichiers créés par l\'import')
    for f in changes[:60]: avertir(f'réécrit par le premier import : {f}')
    dire('MESURE', f'après import : {len(nouveaux)} fichier(s) créé(s), {len(changes)} réécrit(s) dans le clone')
dire('BILAN', f'{len(fichiers)} fichiers suivis, {len(echecs)} échec(s), {len(avert)} avertissement(s)')
sys.exit(1 if echecs else 0)
