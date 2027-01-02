# Stockage du catalogue — mesures et décision

Ce dossier contient la couche de stockage du **catalogue** (objets, sorts,
gabarits de PNJ, dialogues) : contenu écrit par l'auteur du jeu, lu en masse,
jamais modifié en cours de partie.

L’état d’une partie est porté par [Joueur](../joueur.gd) et [Sauvegarde](../sauvegarde.gd). Les objets y sont désignés par des identifiants. Le catalogue résout ces identifiants à partir des tables. Les mesures historiques de ce dossier décrivent les jeux de données des études.

## Comment retrouver une valeur effective

1. Partir de [Cartes.CARTES](../cartes.gd) et de la [liste des couches](../../docs/architecture.md#deux-modes-trois-formes-dhéritage). `choisir_reglages()` invalide le cache uniquement si la chaîne change. Le prochain accès reconstruit les tables via `_assurer_chargement()`.
2. Pour un dictionnaire, `_lire_reglages()` remplace les clés de premier niveau dans l’ordre des couches. Modifier une propriété dans un sous-objet peut donc remplacer tout le sous-objet. Pour une liste, `_appliquer_une_couche()` rapproche les entrées par `id`. Une différence ne crée pas de nouvel identifiant. Les couches `mondes/` utilisent `Monde.superposer()` pour les champs imbriqués des fiches.
3. Pour un système, suivre `PARTOUT`, les exceptions, puis [systemes_reserves.json](data/systemes_reserves.json). `jeanzantest?` exige une activation dans son propre dossier. Un monde déclaré avec `comme` est reconnu sous son nom et celui de son parent. La réservation peut aussi viser une fiche `table.id`.
4. Les forçages autorisés puis [les exclusions de l’export joueurs](../livraison/joueurs.gd) s’appliquent ensuite. Vérifier `Catalogue.systeme_actif()` au moment de l’usage. Un fichier JSON seul ne prouve pas qu’un nœud existe.
5. Consulter `lister_erreurs()` et `table_abimee()`. Les [schémas](schemas/) examinent les entrées et les références contrôlées. Une seconde fiche de base portant le même identifiant est ignorée. Deux clés identiques dans un même objet JSON peuvent déjà avoir été fusionnées par l’analyseur avant ce contrôle.

**Cas concret.** `histoire` est actif sur l’essai et désactivé dans [jeanzantest/systemes.json](data/jeanzantest/systemes.json). Le siège reprend ce système mais désactive `boss_final` dans [ses propres réglages](data/mondes/grand_siege/systemes.json). Une dépendance à la scène d’essai doit donc être distinguée d’une dépendance au système `histoire`.

Le [contrôle de l’héritage](../test_jeanzantest_herite.gd) compare les écarts repris de l’essai à [la liste de référence](jeanzantest_herite.json). Lire les différences avant d’utiliser son option `--accepter`, qui réécrit cette liste.

## Décision : dictionnaires GDScript chargés depuis du JSON

- `catalogue.gd` — classe `Catalogue` à l'API statique (`Catalogue.obtenir_objet(id)`,
  pas d'autoload, donc aucune modification de `project.godot`).
- `data/objets.json` — les objets du jeu ; `data/emplacements.json` — où ils
  s'équipent ; `data/raretes.json` — chances et multiplicateurs (`hors_tirage` : jamais au hasard) ;
  `data/qualites_outils.json` — celles de la pioche et de la hache ;
  `data/pnjs.json` — le vrai contenu des PNJ.
- `data/objets_essai.json` (500 objets), `data/pnjs_essai.json` (50 PNJ),
  `data/sorts.json` (100) et `data/dialogues.json` (200) — données d'essai
  générées pour les mesures ci-dessous et les tests.
- `schemas/*.schema.json` — les règles de chaque table, au format JSON Schema :
  seule source, lue par `validateur.gd` en jeu et par l'éditeur de texte (voir
  `.vscode/settings.json`). `x-reference` (propre au projet) nomme la table visée.
  Une entrée fautive est ignorée seule, et la faute s'affiche en jeu.
- `test_catalogue.gd` — test headless qui vérifie le chargement, les
  recherches par identifiant, les filtres et l'intégrité croisée
  (butin → objets, PNJ → dialogue).

```
godot --headless --script res://scripts/bdd/test_catalogue.gd
```

- `data/classes.json` et `data/capacites.json` — les classes de personnage et
  les capacités qu'elles donnent (voir `scripts/README_donnees.md`). Elles
  sont ici et non dans `sorts.json`, qui contient 100 sorts d'essai générés
  pour les mesures.

## Ajouter un monstre

Un ennemi est un PNJ dont l'`attitude` est `"hostile"`. Aucun code à écrire :

1. Dans `data/pnjs.json`, copier le bloc `squelette_guerrier`, lui donner un
   nouvel `id`, puis changer le nom, le modèle et les valeurs.
2. Dans Godot, poser une instance de `scenes/ennemi.tscn` dans le monde et
   écrire cet `id` dans son champ **Id Pnj**.

Dans l'entrée : `distance_abandon` est la distance à son poste au-delà de
laquelle il renonce et rentre ; `niveaux_donnes` et `experience_donnee` sont ce que le joueur
gagne en le tuant ; `reapparition` est le délai de retour en secondes (0 =
jamais), `duree_cadavre` le temps avant que le corps disparaisse.

Un ennemi qui ne se bat pas comme les autres a sa propre scène : clé `scene`
(vide : `scenes/ennemi.tscn`). Pour en faire apparaître un par le code, sans
connaître sa sorte : `Apparition.creer("id")` (`scripts/apparition.gd`).

Un PNJ sans combat (marchand) : `"attitude": "neutre"` ou `"amical"`, sans
aucune valeur de combat, avec la scène `scenes/pnj.tscn`.

## Pourquoi : les chiffres

### Méthode

- Jeu de données réaliste pour ce projet : **500 objets, 100 sorts, 50
  gabarits de PNJ, 200 lignes de dialogue** (850 entrées), généré avec une
  graine fixe pour être reproductible.
- Trois implémentations complètes du même jeu de données ont été écrites et
  mesurées : dictionnaires+JSON, Resources `.tres`, SQLite via l'extension
  `godot-sqlite` (téléchargée depuis ses releases GitHub officielles,
  version 4.9, compatible Godot ≥ 4.7).
- Mesures en `--headless`, sur Godot 4.8.stable, **6 exécutions par
  scénario, la première systématiquement écartée** (c'est le piège connu de
  ce projet : le premier lancement de Godot après une modification de
  fichiers — reconstruction du cache `.godot`, premier import — est
  anormalement lent et fausserait la mesure). Les 5 exécutions restantes sont
  stables (écart type bas) ; les valeurs ci-dessous sont les **médianes**.
- Recherche par identifiant : 2000 à 50 000 tirages aléatoires d'un objet
  parmi les 500, temps moyen par appel.
- Filtrage par critère : objets de type `arme` ET de rareté `rare`, répété
  2000 fois.
- Aller-retour « sauvegarde d'état courant » : écrire puis relire un état
  représentatif (stats joueur + 50 lignes d'inventaire + 20 quêtes) — donnée
  de comparaison seulement, l'implémentation réelle de l'état courant n'est
  pas dans ce dossier.

### Résultats (médiane sur 5 exécutions, 1ère écartée)

| Mesure | Dict + JSON | Resource `.tres` | SQLite (godot-sqlite) |
|---|---:|---:|---:|
| Chargement au démarrage | **7,2 ms** | 56,1 ms | 0,2 ms¹ |
| Mémoire occupée (delta) | 2,07 Mo | **1,75 Mo** | 1,5 Ko¹ |
| Recherche par id (par appel) | **0,30 µs** | **0,30 µs** | 36,2 µs |
| Filtrage par critère (par appel) | **111,8 µs** | 123,7 µs | 168,8 µs |
| Aller-retour sauvegarde état (20 rép.) | **0,52 ms** | 0,99 ms | ~34 ms (16–70 ms)² |
| Poids sur disque (850 entrées) | 200 Ko | 260 Ko | 172 Ko |

¹ SQLite ne « charge » pas le catalogue en mémoire GDScript à l'ouverture :
la connexion s'ouvre quasi instantanément et chaque donnée n'est lue qu'au
moment de la requête qui la demande. C'est une différence d'architecture,
pas un avantage gratuit : le coût est seulement déplacé vers le moment de la
requête, où il revient 100 à 500× plus cher qu'un accès dictionnaire (voir
lignes recherche/filtrage/aller-retour).

² Forte variance d'une exécution à l'autre : chaque `COMMIT` SQLite est une
écriture durable sur disque (comportement normal et voulu de SQLite), donc
sensible à la charge du disque au moment du test — contrairement à une
simple écriture de fichier JSON ou `.tres`.

### Point notable : le filtrage SQL est plus lent qu'un simple parcours GDScript

Résultat contre-intuitif mais cohérent : filtrer 500 lignes avec une requête
SQL indexée (168,8 µs/appel) est **plus lent** qu'un parcours linéaire de 500
dictionnaires en GDScript (111,8 µs/appel). L'extension `godot-sqlite`
reprépare et réanalyse la requête SQL à chaque appel (pas de requête
préparée réutilisable dans son API) ; à 500 lignes, ce coût d'analyse domine
largement le gain apporté par l'index. L'avantage de SQL sur un index
n'apparaîtrait qu'à une échelle que ce jeu n'atteint pas.

### Point notable : `.tres` — un fichier par catégorie bat largement un fichier par entrée

Variante mesurée en plus (non livrée) : 500 fichiers `.tres` individuels (un
par objet, le style « un fichier par entrée » qu'on trouve dans certains
tutoriels Godot) chargés un par un via `ResourceLoader.load()`. Résultat :
**101,6 ms** rien que pour les 500 objets, contre **56,1 ms** pour charger
les **4 catégories au complet** (850 entrées) regroupées en un seul fichier
par catégorie. Si `.tres` avait été retenu, c'est cette seconde forme
(sous-ressources intégrées) qu'il aurait fallu garder — le coût n'est pas
dans le format mais dans le nombre d'ouvertures de fichier.

## Recommandation

**Dictionnaires GDScript chargés depuis du JSON.** C'est l'option la plus
rapide ou ex æquo la plus rapide sur *chaque* mesure, la plus simple
(aucune classe `Resource` à écrire, aucune étape de génération, éditable à
la main dans n'importe quel éditeur de texte), et celle qui ajoute **zéro**
dépendance.

À l'échelle de ce projet (quelques centaines d'entrées), le chargement complet
du catalogue prend 7 ms et une recherche par identifiant 0,3 microseconde :
il n'y a pas de goulot à résoudre. Recommander autre chose que des
dictionnaires pour 850 entrées serait une fausse bonne idée.

## Ce qui est écarté, et pourquoi

### Resources `.tres` — écarté, mais pas disqualifié

Chiffres honnêtes : `.tres` n'est jamais catastrophique (56 ms de
chargement, mémoire même légèrement meilleure que JSON, recherche identique
puisqu'elle repasse par le même dictionnaire d'index). Il perd sur deux
points concrets :

1. **Boilerplate** : il faut écrire une classe `Resource` par type d'entrée
   (`ObjetDef`, `SortDef`, ...) avant de pouvoir charger la moindre donnée —
   pour un débutant, c'est une marche de plus sans bénéfice à cette échelle.
2. **Pas éditable à la main** : un `.tres` généré ou modifié hors de
   l'éditeur Godot est fragile (format texte propre à Godot, références
   `ExtResource`/`SubResource` par id). Du JSON s'édite avec n'importe quel
   éditeur, y compris pour copier-coller une ligne de contenu entre deux
   projets.

Son avantage réel — validation de type et édition dans l'inspecteur Godot —
ne compense pas ce coût pour un prototype solo où le contenu est modeste et
où personne d'autre que le joueur-développeur n'édite les données. À
reconsidérer si le projet grandit vers une équipe avec des personnes
non-développeuses qui doivent éditer le contenu depuis l'éditeur.

### SQLite (godot-sqlite) — écarté, et le coût d'ingénierie le confirme

Les mesures suffiraient déjà (recherche 120× plus lente, filtrage 1,5× plus
lent, aller-retour de sauvegarde 30 à 130× plus lent que JSON), mais il y a
en plus un coût structurel propre à ce projet :

- **C'est une GDExtension** : un binaire natif par plateforme
  (`libgdsqlite.*.so/.dll/.framework`), 3,1 à 3,9 Mo par couple
  plateforme/configuration (debug + release). Pour ce projet, développé
  depuis WSL/Linux et exporté vers Windows par un débutant, il faut garder
  **au moins 4 binaires** (linux + windows, debug + release) soit environ
  **14 Mo** ajoutés au dépôt, rien que pour ces deux plateformes.
- **Couplage de version** : le fichier `.gdextension` déclare
  `compatibility_minimum = "4.7"`. Une future mise à jour majeure de Godot
  peut casser la compatibilité et dépend du rythme de publication d'un
  projet tiers (2 mainteneurs) — un risque que les dictionnaires/JSON, eux,
  n'ont pas : ils sont natifs au moteur.
- **Tout ça pour résoudre un problème que ce projet n'a pas** : 500 objets
  tiennent en 200 Ko et se parcourent en 0,1 ms. Il n'y a pas de volume ni de
  requête complexe (jointures, agrégations) qui justifierait un vrai moteur
  SQL ici.

SQLite redeviendrait pertinent si le catalogue ou l'état sauvegardé
atteignaient un volume qui ne tient plus confortablement en mémoire, ou si
le jeu avait besoin de vraies requêtes relationnelles (jointures
multi-tables, agrégations) — rien de tel n'est en vue dans ce prototype.

## Pour le modèle d'état courant (hors scope ici)

Note pour le chantier qui construit l'état courant (`chantier-donnees`) :
l'aller-retour de sauvegarde mesuré ci-dessus (JSON 0,5 ms / `.tres` 1 ms /
SQLite ~34 ms) suggère que les mêmes raisons qui écartent SQLite pour le
catalogue s'appliquent à l'état courant — mais ce n'est qu'une donnée de
comparaison récoltée en passant, pas une recommandation instruite sur ce
sujet : il appartient à cet autre chantier de mesurer ses propres besoins
(fréquence de sauvegarde, taille réelle de l'état, etc.).

## La seule décision qui reste

Aucune : les mesures tranchent sans ambiguïté à l'échelle de ce projet.
Le seul cas qui rouvrirait la question est un changement d'échelle (contenu
écrit par une équipe, volume qui explose, besoin de requêtes relationnelles)
qui n'est pas celui de ce prototype aujourd'hui.
