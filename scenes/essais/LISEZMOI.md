# Essayer une idée

## Héritage des cartes

Les scènes s’enchaînent dans l’ordre `main.tscn` → `essai.tscn` → `jeanzantest.tscn`. L’essai est le mode central. Les différences de Jeanzantest et les exclusions de systèmes se règlent séparément. Le Grand Siège réutilise le script de base sur une scène distincte. Voir le [tableau des cartes](../../docs/architecture.md#deux-modes-trois-formes-dhéritage).

**Les mécanismes sont communs.** Une carte ne contient que trois choses : ce qui
est **posé**, ce qui est **activé** et ses **réglages différents**. Rien n'est
copié d'une carte à l'autre.

Tout **mécanisme** présent sur la carte de jeu doit être aussi sur la carte
d'essai ; l'inverse n'arrive jamais tout seul, il faut l'accord du game
designer. Le **scénario** (textes, quêtes, destinations) n'est pas concerné.

```
scripts/                        commun : tout le code
scripts/bdd/data/               commun : les données (= la carte de jeu)
scripts/bdd/data/essai/         carte d'essai : seulement ce qui diffère
scenes/*.tscn                   commun : hache, boss, mannequin...
scenes/main.tscn                carte de jeu
scenes/essai.tscn               carte d'essai, héritée de main.tscn
scenes/jeanzantest.tscn         hérite de la scène d’essai
scripts/bdd/data/jeanzantest/   dernières différences de Jeanzantest
scenes/essais/                  les placements des essais, aucun script
```

Pour un mécanisme partagé, privilégier une activation ou un réglage. Un placement propre à une scène doit aussi vérifier que ses nœuds existent. `scripts/test_reglages_cartes.gd` le contrôle, ainsi que les doublons.

La **carte de jeu** (`scenes/main.tscn`) est celle du game designer : rien n'y
entre sans son accord. La **carte d'essai** (`scenes/essai.tscn`) hérite d'elle :
même terrain, mêmes systèmes. Une correction du monde profite donc aux deux.

**Jeanzantest** (`scenes/jeanzantest.tscn`) est une troisième carte, celle des styles
du game designer (#239). Elle hérite de la carte d'essai : tout ce qu'on y ajoute y
arrive aussi. Ses différences sont dans `scripts/bdd/data/jeanzantest/`, appliquées
après celles de `essai/`.

## Ajouter un essai

1. Faire une petite scène dans ce dossier, par exemple `scenes/essais/dragon.tscn`.
   Elle doit marcher seule : si elle a besoin du joueur, elle le trouve par le
   groupe `joueur`.
2. Ouvrir `scenes/essai.tscn` et la poser sous le nœud `Essais`. En texte, cela
   fait deux ajouts :

   ```
   [ext_resource type="PackedScene" path="res://scenes/essais/dragon.tscn" id="essai_dragon"]

   [node name="Dragon" parent="Essais" instance=ExtResource("essai_dragon")]
   ```

**Aucun chemin vers le parent** (`../Player`, `../Terrain`) : l'essai est posé
sous `Essais`, il n'y trouverait rien. Il demande le joueur au groupe `joueur`.
**Chaque essai a son test**, qui charge la vraie `scenes/essai.tscn` et vérifie
qu'il fait ce qu'il doit. `test_fiches_essais.gd` contrôle les deux.

Pour retirer l'essai, enlever ces lignes. Un essai ne modifie jamais
`scenes/main.tscn`.

## La fiche de chaque essai

Tout essai a sa fiche, `scripts/bdd/data/fiches_essais/<id>.json` (mêmes champs
que les fiches déjà là) : c'est ce que le game designer lit pour choisir. Puis
récrire [`CARTE_D_ESSAI.md`](../../CARTE_D_ESSAI.md) :
`godot --headless --path . -s res://outils/generer_carte_essai.gd`.
`scripts/test_fiches_essais.gd` échoue si une fiche manque, ne correspond à rien
ou si le document n'est pas à jour.

Le champ `systeme` nomme le système de l'essai (`systemes.json`). `F2` ne montre la fiche
que si ce système est allumé sur la carte ouverte : le remplir dès que l'essai en a un.

Un nombre réglable ne se recopie pas dans un texte : on écrit où il est,
`{quetes.json:quete_squelettes.objectif.quantite}`, et chaque carte montre sa valeur.

Une carte où l'essai est différent peut changer la fiche chez elle, dans
`fiches_essais/<carte>/<id>.json`, avec seulement les champs qui changent :
`{ "comment": "…" }`, ou `{ "etat": "écarté" }` pour ne pas la montrer du tout.

Le champ `trace` dit la ligne du journal qui prouve qu'on s'en est servi, par exemple
`"trace": "\\[sorts\\] rangé"` (l'essai la note avec `Debug.noter`). Après une partie,
`python3 outils/lire_partie.py essais <partie>` dit ce qui a été essayé, et ce qui ne l'a
pas été.
La trace vient d'un geste du joueur, jamais de l'ouverture de la carte (« apparu : … »).
`scripts/test_traces_essais.gd` fait le geste des fiches et cherche leur trace. Une fiche
sans `trace` le fait échouer, sauf dans sa liste `SANS_TRACE` (rien à faire, tout à
regarder). Une trace dont le geste manque encore donne un avertissement.

## Changer un réglage sur la carte d'essai seulement

Dans `scripts/bdd/data/essai/`, un fichier du même nom que le commun, avec
seulement ce qui change : `[ { "id": "foudre", "portee": 20.0 } ]` pour une
liste, `{ "cle": valeur }` pour un fichier de réglages. Un réglage sans fichier
à lui va dans `reglages.json` (`Catalogue.reglage("nom")`). **Passer au jeu** :
mettre la valeur dans le fichier commun et l'enlever de `essai/`.

## Activer un système sur la carte d'essai seulement

Ajouter `"nom": false` à `data/systemes.json` et `"nom": true` à
`data/essai/systemes.json`. Le code commun demande
`Catalogue.systeme_actif("nom")`. **Passer au jeu** : `true` dans le commun, et
enlever la ligne de `essai/`.

**Réservé à certaines cartes** : ajouter en plus `"nom": ["essai"]` à
`data/systemes_reserves.json`. Le système reste éteint sur les cartes qui ne sont
pas citées, même sur une carte qui reprend les réglages de la carte d'essai.
`"x?"` donne à la carte x le droit de l'allumer, sans l'allumer : il faut encore
`"nom": true` dans `data/x/systemes.json`.

## Ce qui est allumé sur la carte d'essai seulement

La liste à jour est `scripts/bdd/data/essai/systemes.json`. Les réglages
différents sont dans les autres fichiers de `scripts/bdd/data/essai/`.

## Faire passer un essai posé dans la carte de jeu

Seulement avec l'accord du game designer : poser la même scène dans
`scenes/main.tscn` et la retirer de `essai.tscn` (la carte d'essai l'hérite).
