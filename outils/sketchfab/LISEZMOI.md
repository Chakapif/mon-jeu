# Chercher des modèles libres sur Sketchfab

Il faut Python 3, `curl` et ta propre clé Sketchfab (elle est dans les réglages de ton compte). Range-la dans
`~/.config/mon-jeu/sketchfab.txt`, lisible par toi seul (`chmod 600`), ou ailleurs avec `SKETCHFAB_CLE=<fichier>`.
**Jamais dans le dépôt.** Le programme ne l'affiche pas et ne la donne qu'à l'API de Sketchfab.

| Commande | Ce qu'elle fait |
|---|---|
| `outils/sketchfab/sketchfab chercher "<mots en anglais>" [--anime] [--max 40]` | cherche, range les vignettes et une planche numérotée (avec Pillow) |
| `… prendre <identifiant>` | vérifie la licence et l'origine, télécharge le modèle, écrit sa fiche et la ligne de crédit |
| `… etat` | ce qui reste avant les plafonds, sans rien demander au site |
| `… declarer <identifiant> --pour "<sujet>"` | inscrit un modèle de Sketchfab pris ailleurs, à contrôler |
| `… controler` | lit la fiche des modèles inscrits : licence et étiquette NoAI |
| `… refuser <identifiant> --raison "<raison>"` | écarte un modèle à la main |
| `… comptes` | les comptes refusés, et ce qui attend un contrôle |
| `… relire [numéro]` | remontre une recherche gardée (1 : la dernière), avec les comptes refusés depuis ; rien au site |
| `… retenir <identifiant…> --pour "<sujet>"` | met des candidats dans la liste « à prendre » |
| `… a-prendre [--oublier <identifiant…>]` | la liste « à prendre », et quand la prochaine prise sera permise |
| `… prendre --liste` | prend le premier de la liste ; pris ou refusé, il en sort ; un téléchargement raté y reste |
| `… non-commercial` | les modèles pris sous licence « non commercial », à signaler dans `assets/CREDITS.md` |

Tout est rangé hors du dépôt, dans `~/.local/share/mon-jeu-sketchfab` ou `SKETCHFAB_DOSSIER` : `recherches/`, `modeles/`,
`fiches/`, et `journal.txt` : chaque commande, chaque demande au site et sa réponse, chaque refus, raté ou arrêt, avec
l'heure. Il n'est jamais effacé ; la clé et les adresses de téléchargement n'y passent pas. Le fichier `comptes-refuses.txt` (facultatif, une ligne par compte : `nom | raison`) écarte des comptes d'office.

## Ce qui est accepté

- Licences CC0, CC-BY, CC-BY-NC et CC-BY-NC-SA. Le jeu n'est pas vendu ; un modèle « non commercial » se signale dans
  `assets/CREDITS.md`. Jamais ND : on modifie toujours les modèles.
- **Jamais un modèle marqué NoAI**, un modèle tiré d'un jeu ou d'un film, ni un modèle dont l'auteur n'est pas le créateur.
- `REFUS` : n'en prends pas. Si c'est une erreur, lis la page puis `--verifie "<raison>"` : la raison reste dans la fiche.
- `ATTENTION` : un doute à lever. « Copie probable » : le même nombre de triangles existe chez un autre auteur, trouve
  l'original.
- Pas d'avertissement ne prouve rien : le programme ne lit que le nom, la description et les étiquettes. Regarde la page.

## Ménager le site

20 recherches par heure, 20 modèles par jour, cinq minutes entre deux. Les cinq dernières recherches de l'heure sont gardées au contrôle NoAI :
une recherche s'arrête à 15, un contrôle passe jusqu'à 20 (choix provisoire, `RESERVE_CONTROLE`). Ces plafonds sont les nôtres. Au premier frein ou
refus du site, tout s'arrête (code 76) et `ARRET.txt` dit pourquoi : règle le problème avant de supprimer ce fichier.

Tester, sans rien demander au site : `python3 outils/sketchfab/test_sketchfab.py`.
