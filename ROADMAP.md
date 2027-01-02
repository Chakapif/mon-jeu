# Feuille de route — Skydown

Référence du 2 janvier 2027 · `main` à `57c05b01f`. La [pre-alpha-1](https://github.com/Chakapif/mon-jeu/releases/tag/pre-alpha-1) est publiée depuis le 1ᵉʳ janvier. La priorité de la pré-alpha reste de terminer et de fiabiliser ce qui est engagé. Les [critères de sortie](docs/PRE_ALPHA_FINIE.md) portent sur une même version étiquetée. Le [TODO](TODO.md) garde les défauts individuels, les indices et les conditions de clôture.

## Ce qui existe sur main

| Périmètre | Ce que les sources permettent d’établir | Repère |
|---|---|---|
| Carte d’essai | Projet central. Les caractéristiques, le système de progression et `boss_final` sont activés dans ses données. | [Systèmes](scripts/bdd/data/essai/systemes.json) |
| Jeanzantest | Second mode présent sur cette branche. Il reprend la scène d’essai et possède ses propres réglages, sa partie et ses conditions de réinitialisation. | [Différences entre les deux modes](docs/architecture.md#points-de-séparation-du-code) |
| Carte de jeu | `main.tscn` reste la base des scènes héritées. Les réglages communs sont chargés avant les différences par carte. | [Catalogue](scripts/bdd/README.md) |
| Grand Siège et Nord | Deux déclarations de mondes complètent les trois entrées du registre. Le siège est accessible en visite depuis l’essai et conserve une entrée autonome. Le Nord peut aussi être intégré à la scène courante. | [Transitions](docs/architecture.md#quatre-transitions-à-distinguer) |
| Distribution | Les outils de fabrication produisent des archives Windows et Linux avec des exclusions et des contrôles propres. | [Livraison](outils/livraison/README.md) |

La présence d’une scène ou d’un outil ne dit pas si une version est prête à livrer. Le chemin autonome du Grand Siège existe toujours dans le code. Aucune suppression de cette entrée n’est actée ici.

## Rôle du prototype Godot

Le prototype sert à essayer rapidement des styles de jeu, des combats de boss et des ressources 3D. Un blocage qui empêche de juger une esquive ou de comparer deux effets mérite une correction ciblée. Pour le reste, conserver les observations utiles à la future version et éviter de développer deux fois une infrastructure complète.

La priorité est de repérer les attentes qui faussent les essais. Dans le [cas du navire](docs/performances.md#apparition-du-navire), la première piste porte sur le moment où le modèle est chargé. Pour un problème de lisibilité lié à l’éclairage, comparer une scène représentative avec les [deux méthodes de rendu](docs/rendu.md) avant d’envisager un changement général.

## Travaux techniques à suivre

| Objectif | Élément attendu pour conclure |
|---|---|
| Protéger la progression | Comparaison des [fichiers de partie](scripts/README_donnees.md) avant et après réouverture, y compris une ancienne version, un changement de carte et une visite |
| Stabiliser le démarrage | Compte rendu séparé pour l’accueil, l’ouverture autonome et le passage par l’essai, avec la carte, les réglages et le premier appel en erreur |
| Localiser les ralentissements | [Mesures comparables](docs/performances.md) sur une même machine, en distinguant import, ouverture, retour de visite et rendu en cours de partie |
| Réduire les répétitions risquées | [Dépendances inventoriées](docs/doublons.md) pour chaque ressource candidate, valeur effective des clés répétées et comportements communs des fenêtres |
| Préparer la diffusion | Vérifications des sources, contrôle des archives, reprise du profil sur les plateformes visées et revue des crédits |

Les [issues](https://github.com/Chakapif/mon-jeu/issues) conservent les arbitrages. Les [pull requests](https://github.com/Chakapif/mon-jeu/pulls) permettent de suivre les travaux qui évoluent encore.

## Historique du plan initial

<details>
<summary>Décisions de conception et étapes 1.9 à 4</summary>

Les décisions et états ci-dessous appartiennent au plan d’origine. Le partage entre les trois cartes de départ est décrit dans [#127](https://github.com/Chakapif/mon-jeu/issues/127), les essais dans [#130](https://github.com/Chakapif/mon-jeu/issues/130) et l’intégration de Jeanzantest dans [#276](https://github.com/Chakapif/mon-jeu/pull/276). Les chiffres envisagés peuvent différer des réglages actifs.

### Carte de jeu (Chakapif)

Les choix de la carte de jeu et ceux de Jeanzantest sont suivis séparément.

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
| Chiffres de dégâts | allumés (#316) |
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

Les étapes 0 à 1.8 ont posé le terrain et les premières scènes. Les notes suivantes conservent les repères de cette période.

## Étape 1.9 — Finitions du monde — pas finie

Entamé : 200 rochers et buissons sont posés sur les collines (`scenes/decors_collines.tscn`) ; la forêt n'en a pas reçu de nouveaux.

**Le point 4 (murs invisibles) est déjà fait** — bornes mesurées ±245 m. Ne pas le refaire.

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

> **État :** une autre quête est dans le jeu (abattre trois squelettes, un niveau, répétable). La quête des 3 objets n'est pas faite.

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

> L’accueil et le menu de pause existent. Les [réglages du son](docs/sons_provisoires.md#volumes) distinguent quatre bus audio.

1. Menu principal : Jouer, Quitter.
2. Menu pause avec la touche Échap.
3. Sons de pas, de ramassage et d'attaque, avec licence vérifiée.
4. Une musique d'ambiance et un réglage du volume.

## Étape 4 — Créer la version jouable

> [La chaîne d’export](outils/livraison/README.md) couvre désormais Linux et Windows.

1. Faire correspondre les modèles d’exportation à Godot 4.8 stable.
2. Produire les archives dans un dossier dédié et consulter les journaux.
3. Ouvrir le paquet sur chaque système visé, sans le dépôt.
4. Faire essayer le jeu à un proche et noter ses difficultés.

</details>
