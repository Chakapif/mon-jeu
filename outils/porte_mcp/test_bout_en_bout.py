#!/usr/bin/env python3
"""Du client MCP au vrai jeu, sans fenêtre : ramener des objets trop forts.
GODOT=<godot> <venv>/bin/python outils/porte_mcp/test_bout_en_bout.py

Une partie écrite à l'avance contient des objets trop forts partout où le jeu en range.
Le jeu tourne, un client MCP les ramène au niveau 40, puis on relit la sauvegarde."""
import json
import os
import pathlib
import signal
import subprocess
import sys
import tempfile
import time

import anyio
from mcp import Client
from mcp.client.stdio import StdioServerParameters

ICI = pathlib.Path(__file__).resolve().parent
RACINE = ICI.parents[1]
GODOT = os.environ.get("GODOT", "godot")
OUVERTURE_MAX = float(os.environ.get("OUVERTURE_MAX", 180))  # s, chargement de la carte compris
EPEE, CASQUE, ARC = "epee:rare:60", "casque:epique:60", "arc:legendaire:60"
PARTIE = {"version": 5, "compte": {"coffre": [{"cle": EPEE, "quantite": 1}, {}, {"cle": ARC, "quantite": 1}]}, "partie": {
    "position": {"x": 0.0, "y": 1.0, "z": 0.0},
    "joueur": {
        "personnage": {"nom": "Essai", "classe": "mj", "niveau": 60, "experience": 0, "points_de_vie": 500,
                       "points_de_vie_max": 500, "mana": 100, "mana_max": 100,
                       "equipement": {"arme": EPEE, "casque": CASQUE}},
        "inventaire": {EPEE: 1, "potion_vie": 4, ARC: 1, "dague:rare:12": 1},
        "pieces": 77, "barre_objets": [ARC, "potion_vie"]},
    "places_sac": [{"cle": EPEE, "quantite": 1}, {}, {"cle": "potion_vie", "quantite": 4}, {},
                   {"cle": ARC, "quantite": 1}, {"cle": "dague:rare:12", "quantite": 1}],
    "au_sol": [{"cle": CASQUE, "quantite": 1, "position": [3.0, 0.0, 3.0]}]}}

echecs = 0


def verifier(vrai, texte):
    global echecs
    print(("  [OK] " if vrai else "  [ECHEC] ") + texte, flush=True)
    echecs += not vrai


def lire(chemin):
    return json.loads(pathlib.Path(chemin).read_text(encoding="utf-8"))


def descendants(numero):
    """Le programme [numero] et tous ceux qu'il a lancés."""
    trouves = [numero]
    for enfants in pathlib.Path(f"/proc/{numero}/task").glob("*/children"):
        for enfant in enfants.read_text().split():
            trouves += descendants(int(enfant))
    return trouves


def ports_ouverts(numeros):
    """Les ports sur lesquels un de ces programmes écoute (TCP) ou reçoit (UDP)."""
    prises = set()
    for numero in numeros:
        for lien in pathlib.Path(f"/proc/{numero}/fd").iterdir():
            try:
                prises.add(os.readlink(lien))
            except OSError:
                pass  # fermé entre-temps
    trouves = []
    for sorte in ("tcp", "tcp6", "udp", "udp6"):
        for ligne in pathlib.Path(f"/proc/net/{sorte}").read_text().splitlines()[1:]:
            champs = ligne.split()
            if f"socket:[{champs[9]}]" in prises and (champs[3] == "0A" or sorte.startswith("udp")):
                trouves.append(f"{sorte} {champs[1]}")
    return trouves


def fichiers(racine):
    """Les fichiers sous [racine], avec leur date ; sans ce que Godot et git y rangent pour eux."""
    return {f: f.stat().st_mtime_ns for f in racine.rglob("*")
            if f.is_file() and not {".godot", ".git", "__pycache__"} & set(f.relative_to(racine).parts)}


async def appeler(client, outil, parametres=None):
    debut = time.monotonic()
    reponse = await client.call_tool(outil, parametres or {})
    texte = reponse.content[0].text
    print(f"  {outil} ({(time.monotonic() - debut) * 1000:.0f} ms) : {texte.splitlines()[0]}", flush=True)
    return not reponse.is_error, json.loads(texte.split("\n", 1)[1]) if "\n{" in texte else {}


async def essayer_la_liste(client, messages):
    """La liste « à tester » du jeu (F2) : ajouter une ligne, la voir se cocher, la relire, la retirer."""
    presente, _ = await appeler(client, "essais_lire")
    if not presente:
        print("  (cette version du jeu n'a pas de liste « à tester »)")
        return
    fichier = messages / "a_tester.jsonl"
    # Sa trace est aussi dans son texte : l'ajouter ne doit pas la cocher.
    ligne = {"id": "bourse", "texte": "Changer la bourse : 79 cuivre", "trace": "79 cuivre"}
    ok, etat = await appeler(client, "essai_ajouter", ligne)
    vues = {vue["id"]: vue for vue in etat.get("lignes", [])}
    verifier(ok and list(vues) == ["bourse"] and json.loads(fichier.read_text(encoding="utf-8")) == ligne,
             "ligne ajoutée au fichier du jeu")
    with open(fichier, "a", encoding="utf-8") as suite:  # sans passer par la porte, en même temps
        suite.write(json.dumps({"id": "clic", "texte": "Cocher à la main"}) + "\n")
    await anyio.sleep(1.5)
    _, etat = await appeler(client, "essais_lire")
    verifier([(vue["id"], vue["coche"]) for vue in etat["lignes"]] == [("bourse", False), ("clic", False)],
             "relue avec celle écrite à la main, rien n'est coché d'avance")
    await appeler(client, "heros", {"pieces": 79})
    _, etat = await appeler(client, "essais_lire")
    verifier([vue["coche"] for vue in etat["lignes"]] == [True, False] and etat["lignes"][0]["facon"] == "par le journal",
             "l'essai fait se coche tout seul, et l'assistant le voit")
    await appeler(client, "essai_cocher", {"id": "clic"})
    _, etat = await appeler(client, "essai_retirer", {"id": "bourse"})
    verifier([(vue["id"], vue["coche"]) for vue in etat["lignes"]] == [("clic", True)]
             and "bourse" not in fichier.read_text(encoding="utf-8"), "cocher et retirer")


async def essai(dossier, partie):
    donnees = dossier / "donnees"
    messages = donnees / "godot/app_userdata/Mon Jeu 3D/messages"
    env = {**os.environ, "XDG_DATA_HOME": str(donnees)}
    donnees.mkdir()
    depot = fichiers(RACINE)
    jeu = subprocess.Popen([GODOT, "--headless", "--path", str(RACINE), "--",
                            "--carte=essai", "--terminal", "--debug", f"--sauvegarde={partie}"],
                           env=env, stdout=open(dossier / "jeu.txt", "w"), stderr=subprocess.STDOUT)
    try:
        # Le dossier est imposé : chercher tout seul pourrait trouver la partie ouverte du joueur.
        serveur = StdioServerParameters(command=sys.executable, args=[str(ICI / "serveur.py"), "--dossier", str(messages)])
        async with Client(serveur, mode="legacy") as client:
            fin = time.monotonic() + OUVERTURE_MAX
            outils = []
            while len(outils) < 2 and time.monotonic() < fin and jeu.poll() is None:
                await anyio.sleep(1)
                outils = [outil.name for outil in (await client.list_tools()).tools]
            verifier("objets_plafonner" in outils, f"le jeu s'ouvre, {len(outils)} outils : {', '.join(outils)}")
            _, avant = await appeler(client, "etat")
            verifier(avant["equipement"]["arme"]["cle"] == EPEE, "les objets de niveau 60 sont bien là")
            ok, _ = await appeler(client, "objets_plafonner", {"niveau": 40})
            verifier(ok, "le jeu dit que c'est fait")
            _, apres = await appeler(client, "etat")

            def attendu(objet):
                return {**objet, "cle": objet["cle"].replace(":60", ":40"), "force": None, "nom": None}

            def sans_force(objet):
                return {**objet, "force": None, "nom": None}
            for ou in ("sac", "coffre"):
                verifier([attendu(o) for o in avant[ou]] == [sans_force(o) for o in apres[ou]] and avant[ou],
                         f"{ou} : {len(apres[ou])} objets, mêmes cases, aucun perdu")
            verifier({e: attendu(o) for e, o in avant["equipement"].items()}
                     == {e: sans_force(o) for e, o in apres["equipement"].items()}, "équipement : toujours porté")
            verifier(apres["barre_objets"][:2] == [ARC.replace("60", "40"), "potion_vie"], "barre d'objets")
            verifier(apres["heros"]["pieces"] == 77, "pièces intactes")
            await appeler(client, "message", {"texte": "C'est fait."})
            await essayer_la_liste(client, messages)
            await appeler(client, "heros", {"pieces": 78})
            await anyio.sleep(2)  # la partie s'écrit
            # GODOT peut être un lanceur : on cherche Godot lui-même.
            moteurs = [n for n in descendants(jeu.pid) if "godot" in os.readlink(f"/proc/{n}/exe").lower()]
            verifier(len(moteurs) == 1 and descendants(moteurs[0]) == moteurs, "le jeu n'a aucun autre programme en route")
            ouverts = ports_ouverts(moteurs)
            verifier(moteurs and ouverts == [], f"le jeu n'écoute sur aucun port {ouverts or ''}")
        jeu.send_signal(signal.SIGTERM)
        ecrite = lire(partie)
        verifier(":60" not in json.dumps(ecrite) and ecrite["partie"]["joueur"]["pieces"] == 78,
                 "la partie est écrite aussitôt, sans objet trop fort")
        verifier([objet["cle"] for objet in ecrite["partie"]["au_sol"]] == [CASQUE.replace("60", "40")],
                 "l'objet au sol y est toujours")
        copies = list(dossier.glob("partie.json.avant-assistant-*"))
        verifier(len(copies) == 1 and json.dumps(lire(copies[0])).count(":60") >= 8,
                 "la copie de la partie, prise avant, garde les objets d'origine")
        a_cote = [str(f.relative_to(dossier)) for f in fichiers(dossier)]
        # partie.json, sa copie, le secours que le jeu garde toujours, et les numéros d'objets.
        ailleurs = [f for f in a_cote if f != "jeu.txt"
                    and not f.startswith(("donnees/godot/", "partie.json", "partie_objets"))]
        verifier(ailleurs == [] and fichiers(RACINE) == depot,
                 f"rien d'écrit dans le dépôt, ni hors du dossier du jeu et de la sauvegarde {ailleurs or ''}")
        chat = (messages / "porte_reponses.jsonl").read_text(encoding="utf-8")
        verifier("ramenés au niveau 40" in chat, "les réponses sont dans le fichier du passage")
    finally:
        jeu.terminate()
        jeu.wait(30)
        journal = (dossier / "jeu.txt").read_text(errors="replace")
        verifier("SCRIPT ERROR" not in journal and "Invalid call" not in journal, "aucune erreur dans le jeu")
        print("\n".join(ligne for ligne in journal.splitlines() if "[porte]" in ligne or "ERROR" in ligne or "sauvegarde.gd" in ligne))


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temporaire:
        partie = pathlib.Path(temporaire) / "partie.json"
        partie.write_text(json.dumps(PARTIE))
        anyio.run(essai, pathlib.Path(temporaire), partie)
    print(f"\n=== {echecs} échec(s) ===")
    sys.exit(1 if echecs else 0)
