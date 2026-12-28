# Feuille de route — Mon Jeu 3D

Trois listes : ce qui est dans le jeu (branche `main`), ce qui est en cours (une pull request ou un chantier, pas encore dans le jeu), et ce qui est prévu. Les questions de game design sont dans les [issues](https://github.com/Chakapif/mon-jeu/issues) ; les valeurs actuelles sont provisoires.

## Dans le jeu

| Étape | Contenu |
|---|---|
| Monde (1.1 à 1.8, 1.9.4) | terrain 500 × 500 m, lac et rivière, forêts, château, rochers et buissons, murs invisibles aux bords |
| PNJ, dialogue, quête (2.2 à 2.4) | Maëlle, et la quête « Trop de squelettes » (dix à abattre, un niveau, répétable), avec journal |
| Combat (2.5) | six capacités, cible au clic droit, 80 squelettes dont des tireurs, mort et retour au départ |
| Inventaire et butin (2.1) | corps à fouiller, sac de 24 cases, rareté, équipement visible |
| Sauvegarde (2.6) | automatique |
| Marchand | Gaspard, au château ; réputation (trois marchands sur la carte d'essai) |
| Sons (partie de 3) | musique, ambiance, bruitages |
| Deux cartes | carte de jeu et carte d'essai, chacune avec sa partie ; écran d'accueil et menu (Échap) |
| Carte d'essai | le [résumé](./README.md#en-plus-sur-la-carte-dessai) et la [liste complète](./CARTE_D_ESSAI.md) |
| Caméra | caméra et souris comme dans WoW |
| Hors plan | niveaux (60 au maximum), minimap et grande carte, barres de vie, icônes, écran de chargement |

## En cours

Rien de ce tableau n'est encore dans le jeu. Presque tout est pour la carte d'essai.

| Sujet | Pull requests |
|---|---|
| Jeanzantest, une troisième carte : chevalier, elfe et magicien | [#276](https://github.com/Chakapif/mon-jeu/pull/276) |
| Carte de jeu : chiffres de dégâts ; brouillon du combat et des améliorations | [#375](https://github.com/Chakapif/mon-jeu/pull/375), [#155](https://github.com/Chakapif/mon-jeu/pull/155) |
| Boss final, en construction et éteint : les autres plateformes et le Sorcier | [#307](https://github.com/Chakapif/mon-jeu/pull/307), [#308](https://github.com/Chakapif/mon-jeu/pull/308), [#336](https://github.com/Chakapif/mon-jeu/pull/336), [#340](https://github.com/Chakapif/mon-jeu/pull/340), [#370](https://github.com/Chakapif/mon-jeu/pull/370) |
| Le héros en rôdeur | [#363](https://github.com/Chakapif/mon-jeu/pull/363) |
| Six caractéristiques, arbre de talents, armes rapides ou lentes | [#359](https://github.com/Chakapif/mon-jeu/pull/359), [#368](https://github.com/Chakapif/mon-jeu/pull/368), [#373](https://github.com/Chakapif/mon-jeu/pull/373), [#287](https://github.com/Chakapif/mon-jeu/pull/287), [#314](https://github.com/Chakapif/mon-jeu/pull/314) |
| Force des ennemis et des vagues, selon l'équipement | [#327](https://github.com/Chakapif/mon-jeu/pull/327), [#366](https://github.com/Chakapif/mon-jeu/pull/366), [#367](https://github.com/Chakapif/mon-jeu/pull/367) |
| Ennemis : chemins, éléphant de guerre, murs qui se cassent | [#311](https://github.com/Chakapif/mon-jeu/pull/311), [#361](https://github.com/Chakapif/mon-jeu/pull/361), [#377](https://github.com/Chakapif/mon-jeu/pull/377) |
| Météorites, objets à lancer | [#374](https://github.com/Chakapif/mon-jeu/pull/374), [#304](https://github.com/Chakapif/mon-jeu/pull/304) |
| Tours du dôme : on y entre et on monte au cristal | [#328](https://github.com/Chakapif/mon-jeu/pull/328) |
| Déplacements plus fins | [#292](https://github.com/Chakapif/mon-jeu/pull/292) |
| Outils d'essai : liste à cocher, assistant dans la partie, journaux | [#364](https://github.com/Chakapif/mon-jeu/pull/364), [#329](https://github.com/Chakapif/mon-jeu/pull/329), [#294](https://github.com/Chakapif/mon-jeu/pull/294), [#371](https://github.com/Chakapif/mon-jeu/pull/371), [#372](https://github.com/Chakapif/mon-jeu/pull/372) |
| Décor : brouillard, découpage en cases | [#116](https://github.com/Chakapif/mon-jeu/pull/116), [#88](https://github.com/Chakapif/mon-jeu/pull/88) |
| Interface : thèmes | [#92](https://github.com/Chakapif/mon-jeu/pull/92) |

La liste complète est dans les [pull requests](https://github.com/Chakapif/mon-jeu/pulls).

## Deux cartes : qui décide quoi

Répartition écrite dans [#127](https://github.com/Chakapif/mon-jeu/issues/127). La liste de la carte d'essai est dans [#130](https://github.com/Chakapif/mon-jeu/issues/130).

### Carte de jeu (Chakapif)

Scénario, équilibrage et allumage des mécanismes. Le game designer travaille maintenant sur une troisième carte, **Jeanzantest** ([#276](https://github.com/Chakapif/mon-jeu/pull/276)), pas encore sur `main` : ses réponses les plus récentes valent pour elle, et la carte de jeu ne change pas en attendant. L'organisation des trois cartes est à décider (#127).

Décisions prises pour la carte de jeu, pas toutes dans le jeu :

| Sujet | Décision |
|---|---|
| Contenu actuel | gardé : butin, Gaspard, quête de Maëlle, niveaux, réputation (#127) |
| Magie | plus de boule de feu ni de foudre pour le joueur ; squelettes mages et arbalétriers gardés (#44, #90) |
| Mort | tout est perdu, sauvegarde effacée ; pas de points de passage (#7) |
| Ressource | ni mana ni énergie ; les attaques ne coûtent que leur recharge (#7, #90) |
| Niveaux | une amélioration au choix tous les 5 niveaux, rien entre deux ; expérience de tout (#47) |
| Quête de Maëlle | 3 squelettes pour la première ; or, amélioration ou bisou (#62) |
| Butin et sac | arme légendaire dans les coffres, lingot d'or ; 24 cases, potions par 20 (#9, #12) |
| Monde | réputation gardée ; Gaspard au château, un marchand itinérant plus tard (#10) |
| Vitesse | joueur 5 m/s, squelettes 3,5 m/s (#2) |
| Combat | le joueur frappe lui-même, aucune attaque automatique ; règles définitives après un second essai (#90) |
| Chiffres de dégâts | oui (#316) |
| Boss | un dragon qui dort, facultatif ; le battre ne termine pas la partie (#131) |
| Hache et bois | pas sur la carte de jeu (#121) |

### Mécanismes commencés par Chakapif (branche `chantier-carte-de-jeu`)

D'après [#127](https://github.com/Chakapif/mon-jeu/issues/127). Ils passent par les réglages par carte, et doivent aussi pouvoir s'allumer sur la carte d'essai.

- Combat : esquive, souffle, coups annoncés (#90).
- Améliorations : un choix tous les 5 niveaux, et chez Maëlle (#47, #62).

### Carte d'essai et mécaniques communes (`@jalcim`)

Les mécanismes s'essaient sur la carte d'essai, puis s'allument sur la carte de jeu avec un réglage. Ordre prévu, sans date :

1. Collisions du château (#86) : en place, à valider par `Chakapif`.

---

Le texte des étapes ci-dessous est celui d'origine ; seuls les états ont été mis à jour. Les étapes 0 à 1.8, finies, sont résumées dans le tableau du haut.

## Étape 1.9 — Finitions du monde — pas finie

Entamé : 200 rochers et buissons sont posés sur les collines (`scenes/decors_collines.tscn`) ; la forêt n'en a pas reçu de nouveaux.

**Le point 4 (murs invisibles) est déjà fait** — voir le tableau du haut, bornes mesurées ±245 m. Ne pas le refaire.

1. Placer des rochers et des buissons dans la forêt — et sur le terrain, si besoin d'accentuer le relief.
2. Ajouter de l'herbe décorative en MultiMesh.
3. Refaire éventuellement le chemin avec des bandes plates beiges de 3 m de large (`BoxMesh` 3x0.05x3, Y=0.01, sans collision).
4. ~~Empêcher de sortir de la carte avec des murs invisibles aux bords du sol~~ — ✅ **FAIT** (`636a1e3`), bornes mesurées **x, z ∈ [-245, +245]** (hauteur 120 m).
5. ~~Donner au matériau du terrain une teinte légèrement différente du sol plat~~ — **probablement caduc** : le terrain 500×500 a déjà une couleur par sommet selon la pente/hauteur (herbe/terre/roche, 3588 couleurs distinctes mesurées), ce n'est plus une teinte unique. **À confirmer visuellement en jeu** ❓ (issue #4 ouverte).

**Avant toute retouche de la forêt** : lire les pièges 14 à 18 de `MON_JEU_CONTEXT.md` (sérialisation `Transform3D` par lignes, contraintes à tester sur le houppier et non sur le centre, synchronisation MultiMesh ↔ StaticBody3D).

Terminé quand : on peut faire le tour du monde sans tomber ni voir de défaut gênant (déjà vrai pour la chute, grâce aux murs invisibles). Une retouche par commit.

## Étape 2.1 — Inventaire simple

> **État :** dans le jeu, autrement que prévu : on fouille les corps (clic droit), et le sac s'ouvre avec **B**.

1. Créer une liste d'objets dans un script séparé (nom et quantité).
2. Afficher un panneau ouvert et fermé avec la touche **I**.
3. Poser un objet dans le monde et le ramasser avec la touche **E**.
4. Jouer l'animation `PickUp`.

Test : ramasser l'objet, il disparaît et apparaît dans l'inventaire.

## Étape 2.2 — Premier PNJ

> **État :** fait autrement que prévu : le PNJ est Maëlle, près du départ, et on lui parle au clic droit (**E** sert au pas de côté).

1. Créer `npc.tscn` avec le modèle `Mage.glb`.
2. Ajouter l'animation `Idle_A` et une collision.
3. Le placer près de la porte du château.
4. Ajouter une zone qui affiche « E : parler » quand on est proche.

Test : le message apparaît de près et disparaît de loin.

## Étape 2.3 — Dialogue

> **État :** fait en partie : on parle à Maëlle au clic droit et on peut répondre (accepter ou refuser) ; le déplacement n'est pas bloqué.

1. Afficher une boîte de texte quand on appuie sur E.
2. Passer à la phrase suivante avec E, puis fermer.
3. Bloquer le déplacement pendant le dialogue.
4. Plus tard seulement : proposer deux réponses au joueur.

Test : on peut parler plusieurs fois de suite sans rester bloqué.

## Étape 2.4 — Première quête

> **État :** une autre quête est dans le jeu (abattre dix squelettes, un niveau, répétable). La quête des 3 objets n'est pas faite.

1. Le Mage demande de trouver 3 objets.
2. Compter les objets grâce à l'inventaire.
3. Afficher la progression à l'écran.
4. Retourner voir le Mage pour recevoir une récompense.

Test : la quête se fait du début à la fin, et la récompense n'est donnée qu'une fois.

## Étape 2.5 — Combat de base — ✅ FAITE

> **État :** dans le jeu.

À découper absolument, une partie à la fois.

1. ✅ Points de vie du joueur et barre à l'écran.
2. ✅ Un ennemi immobile avec des points de vie.
3. ✅ Attaque au clic gauche (vérifier d'abord quelle animation d'attaque est disponible). *(Remplacé depuis : on attaque avec la touche `1`, voir #95.)*
4. ✅ Dégâts, animations `Hit_A` et `Death_A`. *(Fait avec `Hit_B` et `Death_A`, sur les ennemis.)*
5. ✅ L'ennemi poursuit puis attaque le joueur.
6. ✅ Mort du joueur et retour au spawn.

Test : on peut gagner et perdre, sans erreur.

## Étape 2.6 — Sauvegarde de la partie

> **État :** dans le jeu.

1. Enregistrer la position, les points de vie, l'inventaire et l'état de la quête dans `user://`.
2. Charger au démarrage.
3. Prévoir le cas où aucune sauvegarde n'existe.

Test : fermer le jeu, relancer, retrouver sa progression.

## Étape 3 — Menu et sons

> **État :** dans le jeu, sauf le réglage du volume : `F9` coupe ou remet tout le son. Le menu principal est l'écran d'accueil, où l'on choisit sa carte.

1. Menu principal : Jouer, Quitter.
2. Menu pause avec la touche Échap.
3. Sons de pas, de ramassage et d'attaque, avec licence vérifiée.
4. Une musique d'ambiance et un réglage du volume.

## Étape 4 — Créer la version jouable

> **État :** pas commencée.

1. Installer les modèles d'exportation de Godot 4.8.
2. Exporter pour Windows dans le dossier `build/`.
3. Tester le fichier sans ouvrir Godot.
4. Faire essayer le jeu à un proche et noter ses difficultés.
