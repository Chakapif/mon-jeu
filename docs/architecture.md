# Architecture technique de Skydown

Référence du relevé du 2 janvier 2027 · `main` à `57c05b01f` · Godot 4.8 · GDScript. Les noms entre accents graves sont ceux qu’on retrouve dans le dépôt et les journaux.

## Où commencer une recherche

| Symptôme | Premier fichier à lire | Question à trancher |
|---|---|---|
| Carte absente du menu | [cartes.gd](../scripts/cartes.gd), [accueil.gd](../scripts/accueil.gd) | Le monde déclare-t-il un bloc `carte` et autorise-t-il le menu ? Quelle version est lancée ? |
| Une modification de l’essai affecte Jeanzantest | [catalogue.gd](../scripts/bdd/catalogue.gd), [réglages hérités](../scripts/bdd/jeanzantest_herite.json) | La valeur vient-elle du socle ou de la couche `essai` ? |
| Action absente ou mal affichée | [touches.gd](../scripts/touches.gd), [touches.json](../scripts/bdd/data/touches.json) | Quelle action physique, quel contexte et quelle affectation enregistrée ? |
| Valeur correcte dans le profil, différente en combat | [joueur.gd](../scripts/joueur.gd), [personnage.gd](../scripts/personnage.gd), [combat_joueur.gd](../scripts/combat_joueur.gd) | Valeur de base, équipement, talents ou effet temporaire ? |
| Partie inattendue au retour | [sauvegarde.gd](../scripts/sauvegarde.gd), [voyage.gd](../scripts/voyage.gd) | Changement de personnage, visite ou simple déplacement dans la même scène ? |
| Fonctionne en éditeur, absent dans l’export | [joueurs.gd](../scripts/livraison/joueurs.gd), [fabrication](../outils/livraison/fabriquer.py) | Système neutralisé, branche de scène retirée, ressource exclue ou rendu différent ? |

## Démarrage et durée de vie

[project.godot](../project.godot) ouvre [accueil.tscn](../scenes/accueil.tscn). Godot a déjà créé six objets globaux, appelés *autoloads*. Ils survivent à un remplacement de scène. Un état que l’on oublie de réinitialiser peut donc atteindre la carte suivante.

| Ordre | Objet | Responsabilité |
|---|---|---|
| 1 | [Debug](../scripts/debug.gd) | Modules de journalisation, signal `ligne_notee`, terminal et pilotage selon le lancement |
| 2 | [Touches](../scripts/touches.gd) | Actions de saisie et préférences indépendantes des fichiers de partie |
| 3 | [Joueur](../scripts/joueur.gd) | Personnage, inventaire, quêtes, progression, talents, assaut et améliorations |
| 4 | [Sauvegarde](../scripts/sauvegarde.gd) | Choix du fichier, restauration, écritures, état de la carte et visites |
| 5 | [Sons](../scripts/sons.gd) | Ressources audio et volumes |
| 6 | [Exemplaires](../scripts/exemplaires.gd) | Historique des objets individuels. Les quantités de l’inventaire font foi |

`Catalogue` est une classe statique. Son cache est partagé. À l’inverse, `Player` est le corps physique de la scène. Garder une référence à ce corps au-delà de la scène peut laisser une référence invalide alors que `Joueur` existe toujours.

### De l’accueil à la première image

1. [accueil.gd](../scripts/accueil.gd) appelle `Cartes.quitter()`, reconstruit les choix et lit les options après `--`. Les options `--scenario=`, `--agent-port=` et `--bench` sélectionnent `jeu` par défaut. Préciser `--carte=essai` pour étudier le mode central.
2. [relance_rendu.gd](../scripts/relance_rendu.gd) compare le rendu courant à [rendu.json](../scripts/bdd/data/rendu.json). En fenêtre, une relance consentie peut changer de processus. Un rendu imposé au lancement ou le mode sans fenêtre court-circuitent cette étape. Voir [le choix du rendu](rendu.md) pour les différences entre F5, le lanceur Windows et l’export.
3. [ouverture_d_avance.gd](../scripts/ouverture_d_avance.gd) peut anticiper des lectures. La scène doit encore être installée dans l’arbre. [passage_de_carte.gd](../scripts/passage_de_carte.gd) couvre cette transition et intercepte les entrées pendant l’attente.
4. Dans [main.gd](../scripts/main.gd), `_enter_tree()` sélectionne les réglages, demande à `Joueur` de relire ses données si la couche change, puis ouvre la partie et le registre. Cela précède les `_ready()` des enfants. Déplacer ce travail dans le `_ready()` du parent ferait lire aux enfants les anciennes données.
5. `_ready()` relie l’interface et le combat, installe les systèmes autorisés et appelle `Sauvegarde.suivre($Player)`. Le relief et les obstacles doivent être disponibles avant les calculs qui en dépendent. Certains lieux arrivent en plusieurs images via [etalement.gd](../scripts/etalement.gd). La présence de `Player` ne garantit donc pas que tout le décor soit prêt.
6. À la sortie, `_exit_tree()` de la racine ferme le registre après le joueur et retire les outils de la carte, avec un traitement particulier pour le rechargement. Une fonction suspendue par `await` peut reprendre après le retrait d’un nœud. Vérifier sa durée de vie avant de relire l’arbre.

## Deux modes, trois formes d’héritage

Les scènes héritent de nœuds, les scripts héritent de méthodes, et les réglages s’appliquent par couches. Ces trois mécanismes sont indépendants. Exemple important, le Grand Siège partage les méthodes de la racine et les réglages de l’essai, mais possède sa propre scène.

| Identifiant | Scène et racine | Dossiers ajoutés après [data/](../scripts/bdd/data/) | Fichier en lancement autonome sous `user://` |
|---|---|---|---|
| `jeu` | [main.tscn](../scenes/main.tscn), `main.gd` | aucun | `sauvegarde_jeu.json` |
| `essai` | [essai.tscn](../scenes/essai.tscn) hérite de `main` | `essai` | `sauvegarde.json` |
| `jeanzantest` | [jeanzantest.tscn](../scenes/jeanzantest.tscn) hérite d’`essai` | `essai` puis `jeanzantest` | `sauvegarde_jeanzantest.json` |
| `grand_siege` | [grand_siege.tscn](../scenes/mondes/grand_siege.tscn), [carte.gd](../scripts/grand_siege/carte.gd) étend `main.gd` | `essai` puis `mondes/grand_siege` | `sauvegarde_grand_siege.json` |
| `nord` | [nord.tscn](../scenes/mondes/nord.tscn) hérite d’`essai`, [carte_monde.gd](../scripts/monde/carte_monde.gd) étend `main.gd` | `essai` puis `mondes/nord` | `sauvegarde_nord.json` |

Les trois premières entrées sont déclarées dans `Cartes.CARTES`. Les deux dernières viennent des [descriptions des mondes](../scripts/bdd/data/mondes/LISEZMOI.md). Un fichier `monde.json` sans bloc `carte` ne crée pas de bouton. La version joueurs adapte les libellés et masque les outils selon [joueurs.json](../scripts/bdd/data/joueurs.json). La version testeur a encore un autre accueil.

### Points de séparation du code

| Sous-système | `essai` | `jeanzantest` |
|---|---|---|
| Progression | [histoire/](../scripts/histoire/), [talents.gd](../scripts/talents.gd) | [assaut.gd](../scripts/assaut.gd), [ameliorations.gd](../scripts/ameliorations.gd) |
| Combat | [regle_degats.gd](../scripts/regle_degats.gd), [caracteristiques.gd](../scripts/caracteristiques.gd) | [styles.gd](../scripts/styles.gd), [pouvoirs.gd](../scripts/pouvoirs.gd) |
| Ordonnancement | [vagues.gd](../scripts/vagues.gd) | `Assaut.actif()` sélectionne [vagues_chateau.gd](../scripts/vagues_chateau.gd) |
| Réinitialisation | `quete_refaite_a_la_mort`, [refaire_la_quete.gd](../scripts/histoire/refaire_la_quete.gd) | `tout_perdu_a_la_mort` et `coffre_perdu_a_la_mort`, conservation du record |
| Configuration locale | [essai/systemes.json](../scripts/bdd/data/essai/systemes.json) | [jeanzantest/systemes.json](../scripts/bdd/data/jeanzantest/systemes.json) |

Exemple de circuit partagé dans `main.gd` · le HUD émet `sort_demande`, `CombatJoueur.lancer_case` reçoit la case et `recharge_change` actualise le HUD. Une erreur sur une case peut donc venir de la saisie, de la composition de la barre ou du combat. Comparer les deux modes à équipement et niveau connus avant de toucher au HUD commun.

## Quatre transitions à distinguer

| Chemin | Scène de départ | État conservé |
|---|---|---|
| [Train](../scripts/voyage.gd) | Fermée après lecture de la destination. Le tunnel vit dans un `SubViewport` à la racine | Chaque carte retrouve son propre personnage. En cas d’échec de lecture le train peut revenir au quai initial |
| [Visite du siège](../scripts/histoire_acte2b/partir.gd) | Remplacée via `Sauvegarde.partir_en_visite()` | Le fichier reste celui de la carte d’origine. `visite.garde` conserve objets au sol, château, lieux et coffres. Un lancement direct utilise le fichier autonome |
| [Portail](../scripts/mondes/passage_monde.gd) | Cachée et arrêtée, une autre scène est placée loin dans la même carte | Même corps et même partie. Une entrée par commande peut être marquée comme essai |
| [Pays voisin](../scripts/monde/pays_voisin.gd) | Reste active. Le pays est préparé en arrière-plan puis posé par morceaux | Même carte et même partie. Charger `nord.tscn` depuis le menu suit un autre chemin |

Un rapport reproductible doit donc indiquer le mode de départ, le trajet, la destination et si la partie était neuve ou relue. Un échec au chargement direct du siège ne suffit pas à conclure sur le chemin par visite.

## Limites des mesures

Un lancement sans fenêtre exerce le code, mais court-circuite la relance graphique et une partie de l’ouverture progressive. Le chargement, la consommation mémoire et le rythme des images demandent des relevés distincts. Voir les [alertes et leurs limites](performances.md), le [relevé des doublons](doublons.md), les [outils de vérification](../outils/README_verification.md) et le [contrat des données](../scripts/README_donnees.md).
