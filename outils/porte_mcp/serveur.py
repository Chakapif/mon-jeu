#!/usr/bin/env python3
"""Serveur MCP du jeu : chaque action annoncée par la partie ouverte devient un outil.

Voir LISEZMOI.md. La liste vient du jeu (scripts/commandes_terminal.gd) : rien à changer
ici pour une action de plus. La sortie standard est réservée au protocole.
"""
import argparse
import base64
import json
import os

import anyio
import mcp.types as types
from mcp.server.lowlevel import NotificationOptions, Server
from mcp.server.stdio import stdio_server
from mcp.server.subscriptions import InMemorySubscriptionBus, ListenHandler, ToolsListChanged

from passage import PAS_OUVERTE, Ferme, PassageFichiers

VERSION = 1  # de la forme des messages ; la même dans scripts/porte_mcp.gd
SURVEILLANCE = 2.0  # s entre deux regards sur la liste du jeu
TYPES = {"entier": "integer", "nombre": "number", "texte": "string", "booleen": "boolean"}
ETAT_PORTE = types.Tool(
    name="porte", description="Dit si le jeu est ouvert et accepte des actions, et lesquelles. "
    "Les autres outils n'apparaissent que lorsqu'il l'est.",
    input_schema={"type": "object", "properties": {}, "additionalProperties": False},
    annotations=types.ToolAnnotations(read_only_hint=True))


def outil(action):
    """L'outil MCP d'une action du jeu."""
    proprietes, obligatoires = {}, []
    for nom, regle in action["parametres"].items():
        schema = {"type": TYPES[regle["type"]], "description": regle["description"]}
        # Godot écrit parfois 60 en 60.0.
        entier = int if regle["type"] == "entier" else (lambda valeur: valeur)
        for chez_nous, chez_mcp in (("min", "minimum"), ("max", "maximum"), ("defaut", "default")):
            if chez_nous in regle:
                schema[chez_mcp] = entier(regle[chez_nous])
        if "parmi" in regle:
            schema["enum"] = regle["parmi"]
        if "defaut" not in regle:
            obligatoires.append(nom)
        proprietes[nom] = schema
    return types.Tool(
        name=action["nom"], description=action["description"],
        input_schema={"type": "object", "properties": proprietes, "required": obligatoires,
                      "additionalProperties": False},
        annotations=types.ToolAnnotations(read_only_hint=action["lecture"], open_world_hint=False))


def resultat(texte, erreur=False, image=None):
    contenu = [types.TextContent(type="text", text=texte)]
    if image is not None:
        contenu.append(types.ImageContent(type="image", mime_type="image/png", data=base64.b64encode(image).decode()))
    return types.CallToolResult(content=contenu, is_error=erreur)


def creer_serveur(passage):
    abonnes = InMemorySubscriptionBus()
    sessions = {}  # la dernière : un client d'avant 2026-07-28 est prévenu par elle

    def actions():
        annonce = passage.annonce()
        if annonce is None:
            return []
        if annonce.get("version") != VERSION:
            raise Ferme("Le jeu et ce serveur ne sont pas de la même version du dépôt")
        return annonce["actions"]

    async def lister(ctx, _params):
        sessions["derniere"] = ctx.session
        try:
            outils = [outil(action) for action in await anyio.to_thread.run_sync(actions)]
        except Ferme:
            outils = []  # l'outil « porte » dira pourquoi
        return types.ListToolsResult(tools=[ETAT_PORTE] + outils)

    async def appeler(_ctx, params):
        try:
            if params.name == ETAT_PORTE.name:
                noms = [action["nom"] for action in await anyio.to_thread.run_sync(actions)]
                return resultat("Porte ouverte. Actions : " + ", ".join(noms) if noms else PAS_OUVERTE)
            reponse = await anyio.to_thread.run_sync(passage.demander, params.name, params.arguments or {})
            donnees = reponse["donnees"]
            image = await anyio.to_thread.run_sync(passage.lire_image, donnees["image"]) if "image" in donnees else None
        except (Ferme, OSError) as erreur:
            return resultat(str(erreur), erreur=True)
        texte = reponse["texte"]
        if donnees and image is None:
            texte += "\n" + json.dumps(donnees, ensure_ascii=False)
        return resultat(texte, erreur=not reponse["ok"], image=image)

    async def surveiller():
        """Prévient le client quand le jeu s'ouvre, se ferme, ou gagne une action."""
        connues = None
        while True:
            try:
                vues = await anyio.to_thread.run_sync(actions)
            except Ferme:
                vues = []
            if connues is not None and vues != connues:
                await abonnes.publish(ToolsListChanged())
                if "derniere" in sessions:
                    await sessions["derniere"].send_tool_list_changed()
            connues = vues
            await anyio.sleep(SURVEILLANCE)

    serveur = Server("mon-jeu", version=str(VERSION), on_list_tools=lister, on_call_tool=appeler,
                     on_subscriptions_listen=ListenHandler(abonnes),
                     instructions="Lit et change la partie ouverte, sur la carte d'essai, et sur Jeanzantest dans les essais seulement. "
                     "Le joueur voit chaque action dans l'onglet 1 du chat. Commence par « etat ».")
    return serveur, surveiller


async def servir(passage):
    serveur, surveiller = creer_serveur(passage)
    async with stdio_server() as (entree, sortie), anyio.create_task_group() as taches:
        taches.start_soon(surveiller)
        await serveur.run(entree, sortie, serveur.create_initialization_options(NotificationOptions(tools_changed=True)))
        taches.cancel_scope.cancel()


if __name__ == "__main__":
    options = argparse.ArgumentParser(description=__doc__)
    options.add_argument("--dossier", default=os.environ.get("MON_JEU_MESSAGES"),
                         help="le dossier messages/ du jeu, s'il n'est pas trouvé tout seul")
    anyio.run(servir, PassageFichiers(options.parse_args().dossier))
