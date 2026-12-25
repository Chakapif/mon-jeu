# Feuille de route — Mon Jeu 3D

Préparée avec Claude le 25 décembre 2026.
Mise à jour le 2026-12-26 : 1.8c fusionnée dans 1.8a, 1.8e abandonnée, 1.9.4 bornes exactes.

## La routine à suivre à chaque étape

1. Faire un commit : `commit "avant étape X"`.
2. Demander à l'IA un plan, sans code. Le lire et le valider.
3. Fermer Godot, puis laisser l'IA écrire.
4. Relancer Godot, appuyer sur F5, vérifier que le panneau Sortie n'a aucune erreur rouge.
5. Si tout va bien : `commit "étape X validée"` + `git push`. Sinon, après 2 essais ratés, s'arrêter et comprendre avant de continuer.
6. Mettre à jour `MON_JEU_CONTEXT.md`, puis lancer `/new` avant une grosse étape.

Message à coller au début de chaque demande :

> Lis MON_JEU_CONTEXT.md. Mode direct, pas d'outils Swarm. Je suis débutant. Étape : X. Propose seulement un plan, sans modifier de fichier.

## Étape 0 — Sauvegarder en ligne — TERMINÉE

Dépôt privé : https://github.com/Chakapif/mon-jeu
Branche `main` synchronisée avec `origin/main`. `git push` fonctionne (auth via Git Credential Manager, mémorisée).

## Étape 1.8 — La forêt dense (450 arbres)

But : une grande forêt autour du spawn, qui reste fluide.

Attention : la couronne 30-80 m traverse le château (x de 56 à 124, z de -34 à 34). Il faut interdire cette zone aux arbres, ainsi que le passage entre le spawn et la porte.

1. **1.8a - MultiMesh, 1 seul modèle, 75 arbres, avec zones interdites (fusion de 1.8c)** :
   - Créer `scenes/forest_far.tscn` avec **un seul** `MultiMeshInstance3D` (modèle `Tree_1_A_Color1.gltf`).
   - 75 arbres dans une couronne **30-80 m** du spawn (0,0,0), graine fixe (ex. 1801).
   - Zones interdites : château + marge 5 m (x ∈ [51, 129] ET z ∈ [-39, 39]), couloir spawn → porte (segment (0,0,0)→(60,0,-10), marge 4 m en 2D XZ).
   - PAS de collision. `transform_format = TRANSFORM_3D`. Valeurs finales fixes dans le `.tscn` (pas de runtime, pas de script attaché à la scène).
   - Instancier `forest_far.tscn` dans `main.tscn` sous `Main`. Ne rien toucher d'autre dans `main.tscn`.
2. **1.8b - 6 modèles, 6x75 = 450 arbres** : un MultiMesh par modèle (`Tree_1_A_Color1`, `Tree_2_A_Color1`, `Tree_3_A_Color1`, `Tree_4_A_Color1`, `Tree_Bare_1_A_Color1`, `Tree_Bare_2_A_Color1`). Zones interdites déjà en place.
3. ~~1.8c - zones interdites~~ : **fusionnée dans 1.8a**.
4. **1.8d - Variété** : rotation et taille entre 0,85 et 1,15 pour les 75 + 450 arbres.

Tests F5 : forêt visible, aucun arbre dans le château, porte accessible, couleurs correctes, FPS stables (Débogueur → Moniteurs).

**1.8e - Collisions sur les MultiMesh : NE PAS FAIRE.** Les 50 `StaticBody3D` proches suffisent pour un prototype. À revoir en 2.x si gênant.

## Étape 1.9 — Finitions du monde

1. Placer des rochers et des buissons dans la forêt.
2. Ajouter de l'herbe décorative en MultiMesh.
3. Refaire éventuellement le chemin avec des bandes plates beiges de 3 m de large (`BoxMesh` 3x0.05x3, Y=0.01, sans collision).
4. Empêcher de sortir de la carte avec des murs invisibles aux bords du sol. **Bornes exactes : x ∈ [-150, +150], z ∈ [-150, +150]** (le sol fait 300x300 centré à l'origine - ne pas utiliser l'ancien 200x200 qui donnerait des bornes à ±100).

Terminé quand : on peut faire le tour du monde sans tomber ni voir de défaut gênant. Une retouche par commit.

## Étape 2.1 — Inventaire simple

1. Créer une liste d'objets dans un script séparé (nom et quantité).
2. Afficher un panneau ouvert et fermé avec la touche **I**.
3. Poser un objet dans le monde et le ramasser avec la touche **E**.
4. Jouer l'animation `PickUp`.

Test : ramasser l'objet, il disparaît et apparaît dans l'inventaire.

## Étape 2.2 — Premier PNJ

1. Créer `npc.tscn` avec le modèle `Mage.glb`.
2. Ajouter l'animation `Idle_A` et une collision.
3. Le placer près de la porte du château.
4. Ajouter une zone qui affiche « E : parler » quand on est proche.

Test : le message apparaît de près et disparaît de loin.

## Étape 2.3 — Dialogue

1. Afficher une boîte de texte quand on appuie sur E.
2. Passer à la phrase suivante avec E, puis fermer.
3. Bloquer le déplacement pendant le dialogue.
4. Plus tard seulement : proposer deux réponses au joueur.

Test : on peut parler plusieurs fois de suite sans rester bloqué.

## Étape 2.4 — Première quête

1. Le Mage demande de trouver 3 objets.
2. Compter les objets grâce à l'inventaire.
3. Afficher la progression à l'écran.
4. Retourner voir le Mage pour recevoir une récompense.

Test : la quête se fait du début à la fin, et la récompense n'est donnée qu'une fois.

## Étape 2.5 — Combat de base

À découper absolument, une partie à la fois.

1. Points de vie du joueur et barre à l'écran.
2. Un ennemi immobile avec des points de vie.
3. Attaque au clic gauche (vérifier d'abord quelle animation d'attaque est disponible).
4. Dégâts, animations `Hit_A` et `Death_A`.
5. L'ennemi poursuit puis attaque le joueur.
6. Mort du joueur et retour au spawn.

Test : on peut gagner et perdre, sans erreur.

## Étape 2.6 — Sauvegarde de la partie

1. Enregistrer la position, les points de vie, l'inventaire et l'état de la quête dans `user://`.
2. Charger au démarrage.
3. Prévoir le cas où aucune sauvegarde n'existe.

Test : fermer le jeu, relancer, retrouver sa progression.

## Étape 3 — Menu et sons

1. Menu principal : Jouer, Quitter.
2. Menu pause avec la touche Échap.
3. Sons de pas, de ramassage et d'attaque, avec licence vérifiée.
4. Une musique d'ambiance et un réglage du volume.

## Étape 4 — Créer la version jouable

1. Installer les modèles d'exportation de Godot 4.8.
2. Exporter pour Windows dans le dossier `build/`.
3. Tester le fichier sans ouvrir Godot.
4. Faire essayer le jeu à un proche et noter ses difficultés.

## Quelle IA pour quoi

| Tâche | IA conseillée |
| --- | --- |
| Plan d'une grosse étape | DeepSeek V4.1 (Build, mode direct) |
| Code sur plusieurs fichiers | DeepSeek V4.1 (Build) |
| Explication ou petite retouche | MiMo-V2.5 Free, Nemotron 3 Ultra, Ling 3.0 |
| Fallback si DeepSeek épuisé | MiMo, Nemotron, Big Pickle (dernier recours) |

Note : OpenCode v2 n'a plus l'agent Architect (plugin Swarm v1 incompatible). Tout passe par Build.