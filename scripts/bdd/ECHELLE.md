# Montée en charge des données : où ça casse

Suite de la première étude (`README.md`, mesurée à 850 entrées). Godot 4.8
`--headless`, WSL2, 8 cœurs, 7,6 Go de RAM. Ce n'est **pas** la machine cible
(8 Go, carte de 2013). Entrées synthétiques à 10 champs. 6 exécutions, la
première écartée, médiane des 5 autres. Données : `echelle/resultats/`.

## Périmètre de l’étude

Les courbes ci-dessous gardent les mesures d’origine. Sur `main`, la partie comprend aussi le compte et les données fournies par les systèmes enregistrés. La taille réelle dépend de la progression. Les journaux ont une [limite globale](../README_debug.md#la-place-des-journaux).

## Ce qui grossit dans ce projet

| Nature | Lors de l’étude | Ce qui la fait grossir |
|---|---|---|
| Catalogue | 850 entrées (500 objets, 100 sorts, 50 PNJ, 200 dialogues), 212 Ko | l'écriture à la main : lent et borné |
| État du monde | 450 arbres ; sauvegarde = position + joueur (taille non mesurée) | la surface de la carte et le nombre de systèmes : **c'est ce qui risque d'exploser** |
| Traces | `debug_log.gd`, seulement avec `--debug`, 10 fichiers de 10 Mio au plus | bornées par la rotation |

Le terrain (500×500 m, 80 000 triangles) est un maillage, pas des lignes de
données : il n'est pas concerné par ce choix de stockage.

## Courbes mesurées

**Chargement au démarrage**

| Entrées | dict+JSON | binaire (`store_var`) | `.tres` | SQLite (ouverture) |
|---:|---:|---:|---:|---:|
| 1 000 | 9 ms | 5 ms | 63 ms | 0,2 ms |
| 10 000 | 98 ms | 52 ms | 665 ms | 0,2 ms |
| 100 000 | 0,95 s | 0,52 s | 6,4 s | 0,2 ms |
| 200 000 | 2,1 s | 1,1 s | non mesuré | non mesuré |

**Mémoire ajoutée (RSS)** — le pic pendant le chargement est quasi égal.

| Entrées | dict+JSON | binaire | `.tres` | SQLite (ouverture) |
|---:|---:|---:|---:|---:|
| 1 000 | 4 Mo | 4 Mo | 3 Mo | 0,6 Mo |
| 10 000 | 47 Mo | 37 Mo | 27 Mo | 0,6 Mo |
| 100 000 | 477 Mo | 370 Mo | 268 Mo | 0,6 Mo |
| 200 000 | 955 Mo | 741 Mo | non mesuré | non mesuré |

SQLite ne charge rien à l'ouverture : son coût est payé à chaque requête.

**Recherche par identifiant (µs)**

| Entrées | dict | `.tres` | SQLite | SQLite, 50 ids par `IN` |
|---:|---:|---:|---:|---:|
| 1 000 | 0,21 | 0,21 | 34 | 9 |
| 10 000 | 0,33 | 0,33 | 35 | 10 |
| 100 000 | 0,87 | 0,69 | 37 | 14 |

**Filtrage type + rareté (environ 3 % des lignes), ms par appel**

| Entrées | dict, parcours | `.tres` | SQLite indexé | dict avec index maison |
|---:|---:|---:|---:|---:|
| 1 000 | 0,20 | 0,23 | 0,17 | 0,0004 |
| 10 000 | 5,2 | 6,4 | 2,0 | 0,0025 |
| 100 000 | 64 | 72 | 29 | 0,24 |

L'index maison se construit en 12 ms à 10 000 entrées et 123 ms à 100 000.

**Aller-retour de sauvegarde de toute la table**

| Entrées | dict+JSON | binaire | `.tres` | SQLite (tout réécrire) | SQLite (modifier 100 lignes) |
|---:|---:|---:|---:|---:|---:|
| 1 000 | 20 ms | 10 ms | 90 ms | 46 ms | 24 ms |
| 10 000 | 202 ms | 116 ms | 947 ms | 224 ms | 51 ms |
| 100 000 | 2,2 s | 1,2 s | 9,3 s | 2,2 s | 54 ms |

La dernière colonne est l'écriture seule, sans relecture.

**Poids sur disque**

| Entrées | JSON | binaire | `.tres` | SQLite |
|---:|---:|---:|---:|---:|
| 1 000 | 0,25 Mo | 0,40 Mo | 0,34 Mo | 0,20 Mo |
| 100 000 | 25 Mo | 40 Mo | 34 Mo | 19 Mo |

**Chargement à la demande** : 9 zones de 1 000 entrées en binaire se chargent
en 46 à 50 ms, à 10 000 comme à 200 000 entrées au total. C'est constant.

**Forme** : chargement, mémoire, filtrage par parcours, sauvegarde complète et
disque sont à peu près linéaires. La recherche par id est quasi constante.

Graphiques (log-log) : `echelle/courbes/`.

## Seuils de rupture

- **Chargement > 1 s** : `.tres` entre 10 000 et 100 000 ; dict+JSON et binaire
  entre 100 000 et 200 000.
- **Chargement > 3 s** : `.tres` entre 10 000 et 100 000 ; non atteint à
  200 000 pour dict et binaire dans les mesures archivées.
- **Mémoire** : dict approche 1 Go à 200 000.
- **SQLite contre dict** : le filtre SQL devance le parcours dès 1 000 (de peu),
  mais un index maison en GDScript reste très loin devant. La recherche par id
  SQL ne rattrape jamais. La sauvegarde complète fait jeu égal à 100 000. Seule
  la **modification partielle** donne un net avantage à SQLite dès 10 000.
- **Requêtes préparées** : godot-sqlite 4.9 n'expose aucun objet de requête
  réutilisable, donc non mesurables. Grouper les ids dans un `IN` divise le
  coût par 2,7 à 3,7.

### Observations isolées au-delà (journaux bruts perdus au plantage)

Une seule exécution chacune, avec une version antérieure des scripts. À
confirmer avant de s'y fier.

- dict à 500 000 : une réussite (5,1 s, 2,4 Go) et un essai précédent tué.
- dict à 1 000 000 : tué par l'OOM killer à 6,8 Go de RSS.
- SQLite à 1 000 000 : recherche 39 µs, filtre 307 ms, réécriture complète 72 s.

## Recommandation étagée

| Taille d'une table | Choix |
|---|---|
| jusqu'à 10 000 | dict + JSON, comme aujourd'hui |
| 10 000 à 100 000 | état du monde découpé par zones (binaire), chargé autour du joueur ; index maison pour les filtres fréquents ; catalogue inchangé |
| au-delà, ou sauvegardes fréquentes de petits changements | SQLite pour l'état du monde, ou un fichier par zone réécrit seulement s'il a changé |

Le découpage spatial est la vraie réponse quand le monde grossit : une base de
données ne décide pas quoi garder en mémoire à ta place.

## Signal de bascule

Changer d'étage dès qu'**un** de ces seuils est franchi, sur la machine cible :

1. une table dépasse **10 000 entrées** ;
2. le chargement des données dépasse **250 ms** ;
3. une sauvegarde dépasse **100 ms** (accroc visible en jeu).

[Catalogue](catalogue.gd) surveille `ENTREES_MAX` et `CHARGEMENT_MAX_MS`. [Sauvegarde](../sauvegarde.gd) surveille `SAUVEGARDE_MAX_MS` dans `_ecrire()`. Ces seuils produisent des avertissements. Les alertes de 292 et 434 ms du [relevé sur main](../../docs/performances.md) justifient de distinguer la taille des tables de la fréquence de reconstruction du catalogue. La machine cible et le rendu en fenêtre restent à mesurer.

## Non mesuré (TODO)

- La machine cible, et Windows.
- `.tres` et SQLite à 200 000 ; tout palier archivé au-delà.
- Le chargement complet depuis SQLite (`SELECT *` en mémoire).
- La taille réelle de la sauvegarde actuelle du jeu.

## Rejouer

```
cd scripts/bdd/echelle
./telecharger_sqlite.sh
GODOT=/chemin/vers/godot ./executer_etude.sh 1000 10000 100000
python3 analyser_resultats.py        # matplotlib pour les graphiques
```

Ne pas dépasser 200 000 avec d'autres programmes ouverts : le système peut tuer
des processus faute de mémoire.
