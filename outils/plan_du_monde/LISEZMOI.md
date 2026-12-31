# Le plan du monde

Une page web, sur ton ordinateur seulement, pour décider de la carte de l'alpha. On y voit le monde entier à l'échelle, et on peut tout
déplacer. Elle montre ce qui est décidé, ce qui est proposé, et en gris ce dont personne n'a encore parlé.

Un schéma tout fait existe aussi : [`schema.png`](../../carnet-du-monde/02-carte/plan/schema.png).

## Ouvrir

```
outils/plan_du_monde/plan ouvrir
```

La page est à l'adresse http://localhost:8738. Il faut Python 3 et Pillow ; librsvg pour « Faire une image ».

| Commande | Ce qu'elle fait |
|---|---|
| `plan demarrer` | démarre sans ouvrir le navigateur |
| `plan ouvrir` | démarre au besoin, puis ouvre le navigateur |
| `plan etat` | dit ce qui a été modifié |
| `plan arreter` | arrête la page |

## S'en servir

| Bouton | Ce qu'on fait |
|---|---|
| Regarder | molette pour zoomer ; un clic sur un lieu, une zone ou une route ouvre sa fiche |
| Déplacer | tirer un lieu : les routes suivent. Cliquer une zone, une route ou une région : tirer ses points. Une frontière bouge des deux côtés à la fois |
| Ajouter un lieu, Dessiner une zone, Écrire une note | choisir quoi, puis cliquer sur la carte |
| Mesurer | cliquer le départ puis chaque étape : distance, et temps en courant à 10 m par seconde |
| Annuler | défait le dernier geste, puis celui d'avant, sans limite. Ctrl+Z aussi |
| Faire une image | dessine le plan tel qu'il est, à télécharger |

- Dans une fiche : le nom, l'état (proposé ou décidé), une note libre, et le passage du [carnet du monde](../../carnet-du-monde) qui en parle.
- À gauche : la surface de chaque région (en rouge si elle s'écarte de plus de 5 % des autres), les distances entre les villes, et la part
  du monde encore grise. Tout se recalcule pendant qu'on déplace.
- Trait plein : décidé. Pointillé : proposé. Une ville peut être décidée sans que sa place le soit.

## Où vont les modifications

Hors du dépôt, dans `~/.local/share/mon-jeu-plan` (ou `PLAN_DOSSIER`). **Elles restent privées** tant que personne ne les a relues.

| Fichier | Contenu |
|---|---|
| `journal.jsonl` | un geste par ligne : l'heure, quoi, avant, après. Rien ne s'y efface, « Annuler » ajoute une ligne |
| `monde-local.geojson` | le plan partagé, avec tous ces gestes appliqués |
| `images/` | les images faites avec le bouton |

Pour faire entrer ces modifications dans le dépôt : relire `plan etat`, enlever les notes privées, recopier `monde-local.geojson` sur
`carnet-du-monde/02-carte/plan/monde.geojson`, refaire le schéma avec `dessiner_schema.py`, ouvrir une PR. Puis ranger l'ancien journal
ailleurs, sinon ses gestes seraient rejoués par-dessus.

## Si quelque chose casse

- La page tient dans un seul envoi : elle ne peut pas se charger à moitié. Si le service s'arrête, elle le dit, garde les gestes et les
  renvoie seule. Une nouvelle version de la page se charge seule aussi.
- Le service est surveillé : s'il tombe ou ne répond plus, il repart. Après un redémarrage de l'ordinateur, il faut refaire `plan demarrer`.

## Les fichiers

| Fichier | Rôle |
|---|---|
| `plan` | le service et ses commandes |
| `page/` | la page ; `page/tiers/`, les deux bibliothèques, copiées ici : rien ne vient d'internet |
| `apparence.json` | les couleurs et les signes, communs à la page et à l'image |
| `dessiner_schema.py` | `monde.geojson` → `schema.svg` et `schema.png` |
| `fabriquer_monde.py` | a fabriqué la première version du plan. **Ne pas le relancer** une fois le plan retouché à la main |
| `test_plan.py` | les vérifications ; la page est essayée dans un Firefox sans fenêtre |

Dans [`carnet-du-monde/02-carte/plan`](../../carnet-du-monde/02-carte/plan) : `monde.geojson` (tout ce qui se déplace), `relief.png` (l'ombre
des montagnes, qui ne suit pas les déplacements), `conflits.json`, et le schéma.

## Relire le plan dans Godot

`monde.geojson` est du JSON simple, que `JSON.parse_string` sait lire. Tout est en mètres, 0,0 au centre, x vers l'est, y vers le **nord** :
dans le jeu, `Vector3(x, hauteur, -y)`. Le plan ne contient pas de hauteurs.

## Pourquoi cet outil

[Leaflet](https://leafletjs.com) 1.9.4 (BSD-2-Clause) affiche le plan, [Leaflet-Geoman](https://github.com/geoman-io/leaflet-geoman) gratuit
2.20.9 (MIT) dessine et déplace les points. Les deux licences vont avec l'AGPLv3 du projet.
Ce sont les fichiers officiels publiés sur npm. Une seule retouche : l'adresse de courriel du vendeur, ôtée de Leaflet-Geoman, parce que le
contrôle du dépôt refuse toute adresse. La version 2.20.10 existe, mais elle avait deux jours : on a pris celle d'avant.

- **Excalidraw** : très bien pour un croquis, mais ni échelle, ni couches, ni mètres.
- **Azgaar's Fantasy Map Generator** : invente un monde entier. Le nôtre est déjà décrit, avec ses surfaces et ses distances.
