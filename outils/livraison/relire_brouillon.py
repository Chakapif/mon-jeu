#!/usr/bin/env -S python3 -I
"""relire_brouillon.py <étiquette> <commit> <SHA256SUMS.txt> : avant de publier, relit le brouillon d'une release sur GitHub.
Il ne fait que lire (gh api, sans rien écrire), et ne descend que les petits textes, jamais les zips : GitHub donne leur somme.
Dit ce qui ne va pas : un mot resté à remplir, un autre commit que celui des paquets, un fichier absent, de trop, de la
mauvaise taille ou à la mauvaise somme, une somme absente de la page. Code 0 : on peut publier ; 1 : non ; 2 : pas lu.
<SHA256SUMS.txt> est celui de release.py, gardé ici : on compare à lui, pas à celui qui est en ligne."""
import json, re, subprocess, sys

DEPOT = "Chakapif/mon-jeu"
A_REMPLIR = re.compile(r"\[À REMPLIR[^\]]{0,80}|@[A-Z_]+@")
TEXTES = ("INSTALLATION.md", "CREDITS.txt", "SHA256SUMS.txt")


def juger(etiquette, commit, sommes, release, commit_de_l_etiquette, textes):
    """Tout ce qui empêche de publier. [sommes] : {fichier: sha256} attendus, SHA256SUMS.txt compris ; [release] : ce que dit GitHub ;
    [commit_de_l_etiquette] : "" si l'étiquette n'existe pas ; [textes] : {fichier: contenu en ligne}."""
    fautes = []
    if release.get("tag_name") != etiquette:
        fautes.append(f"le brouillon est pour « {release.get('tag_name')} », pas « {etiquette} »")
    if not release.get("draft"):
        fautes.append("ce n'est plus un brouillon : la page est déjà publiée")
    if commit_de_l_etiquette:
        if commit_de_l_etiquette != commit:
            fautes.append(f"l'étiquette {etiquette} est sur {commit_de_l_etiquette[:9]}, les paquets viennent de {commit[:9]}")
    elif release.get("target_commitish") != commit:
        fautes.append(f"l'étiquette n'existe pas, et publier la poserait sur « {str(release.get('target_commitish'))[:40]} », pas sur {commit[:9]}")
    la = {x["name"]: x for x in release.get("assets", [])}
    fautes += [f"{n} manque" for n in sorted(set(sommes) - set(la))] + [f"{n} est de trop" for n in sorted(set(la) - set(sommes))]
    for n in sorted(set(sommes) & set(la)):
        if la[n].get("state") != "uploaded":
            fautes.append(f"{n} n'est pas arrivé en entier ({la[n].get('state')})")
        recue = str(la[n].get("digest") or "")
        if recue != "sha256:" + sommes[n]:
            fautes.append(f"{n} : somme {'inconnue de GitHub' if not recue else 'fausse, ' + recue[7:19] + '…'}, attendue {sommes[n][:12]}…")
    page = release.get("body") or ""
    for ou, t in [("la page", page)] + sorted(textes.items()):
        fautes += [f"à remplir dans {ou} : {m}" for m in A_REMPLIR.findall(t)]
    fautes += [f"la page ne donne pas la somme de {n}" for n in sorted(sommes) if n.endswith(".zip") and sommes[n] not in page.lower()]
    if f"/tree/{etiquette}" not in page:
        fautes.append(f"la page ne donne pas le code de cette version (…/tree/{etiquette})")
    return fautes


def lire(chemin, brut=False):
    r = subprocess.run(["gh", "api", "--method", "GET", chemin] + (["-H", "Accept: application/octet-stream"] if brut else []), capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def main(a):
    if len(a) != 3 or not re.fullmatch(r"[A-Za-z0-9._-]+", a[0]) or not re.fullmatch(r"[0-9a-f]{40}", a[1]):
        print(__doc__ + "\n(le commit s'écrit en entier : 40 signes)")
        return 2
    etiquette, commit, fichier = a
    import hashlib
    octets = open(fichier, "rb").read()
    sommes = {l.split()[1]: l.split()[0] for l in octets.decode().splitlines() if l.strip()}
    sommes["SHA256SUMS.txt"] = hashlib.sha256(octets).hexdigest()
    liste = lire(f"repos/{DEPOT}/releases?per_page=50")
    if liste is None:
        print("PAS LU : GitHub n'a pas répondu, ou ce compte ne voit pas les brouillons")
        return 2
    pour = [r for r in json.loads(liste) if r["tag_name"] == etiquette]
    if len(pour) != 1:
        print(f"{'AUCUNE' if not pour else len(pour)} release pour {etiquette}" + (" : il en faut une seule" if pour else ""))
        return 1
    refs = json.loads(lire(f"repos/{DEPOT}/git/matching-refs/tags/{etiquette}") or "null")
    if refs is None:
        print("PAS LU : les étiquettes")
        return 2
    exact = [r for r in refs if r["ref"] == f"refs/tags/{etiquette}"]
    pose = ""
    if exact:  # une étiquette annotée pointe vers un objet, qui pointe vers le commit
        o = exact[0]["object"]
        pose = o["sha"] if o["type"] == "commit" else json.loads(lire(f"repos/{DEPOT}/git/tags/{o['sha']}") or '{"object":{"sha":"illisible"}}')["object"]["sha"]
    textes = {}
    for x in pour[0]["assets"]:
        if x["name"] in TEXTES:
            t = lire(f"repos/{DEPOT}/releases/assets/{x['id']}", brut=True)
            if t is None:
                print("PAS LU :", x["name"])
                return 2
            textes[x["name"]] = t
    fautes = juger(etiquette, commit, sommes, pour[0], pose, textes)
    for f in fautes:
        print("NON :", f)
    print(f"{'ON PEUT PUBLIER' if not fautes else str(len(fautes)) + ' chose(s) à régler, NE PAS PUBLIER'} : {etiquette}, {len(pour[0]['assets'])} fichiers, "
          + (f"étiquette sur {pose[:9]}" if pose else f"étiquette pas encore posée, elle ira sur {str(pour[0]['target_commitish'])[:9]}"))
    return 1 if fautes else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
