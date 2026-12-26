# Feuille de route — Mon Jeu 3D

Préparée avec Claude le 25 décembre 2026.
Mise à jour le 2026-12-26 : **étape 1.8 terminée**, terrain de collines ajouté, 1.8e finalement faite (collisions sur la forêt lointaine), 1.9.4 bornes exactes.
État détaillé et mesures dans `MON_JEU_CONTEXT.md`.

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

## Étape 1.8 — La forêt dense (450 arbres) — ✅ TERMINÉE

`scenes/forest_far.tscn` : 6 `MultiMeshInstance3D` × 75 = **450 arbres**, couronne 30-80 m, `transform_format = TRANSFORM_3D`, valeurs figées dans le `.tscn`, instancié sous `Main`.

Écarts par rapport au plan, actés :

| Prévu | Fait |
| --- | --- |
| Pas de collision (1.8e : « NE PAS FAIRE ») | **450 `StaticBody3D`** ajoutés (`4d95884`). Consigne annulée. |
| Taille 0,85 à 1,15 | **2,00 à 2,74** (×1,2 puis ×2, décision du 2026-12-26) |
| Zones interdites respectées | appliquées aux **centres** seulement → 7 houppiers étaient entrés dans la zone du château, corrigé sur `fix/revue-post-terrain` |

Test F5 réel du 2026-12-26 : forêt visible, aucun arbre dans le château (marge au mur : 5,28 m), porte accessible, 0 erreur script.

## Étape « terrain » — ✅ FAITE (hors roadmap initiale)

`scenes/collines.tscn` : relief en **anneau** (rien avant 37,2 m du spawn, rien dans la zone du château), 7162 faces, hauteurs 0 à 10,67 m, pentes max 34,1° — tout est franchissable. Les 313 arbres lointains concernés ont été reposés dessus.

**Limite connue** : le relief a la même couleur que le sol, il ne se voit presque pas. À traiter en 1.9.

## Étape 1.9 — Finitions du monde — ⬅️ PROCHAINE

**Commencer par le point 4** : c'est le seul qui casse vraiment l'expérience, aujourd'hui rien n'empêche de marcher jusqu'au bord de la dalle.

1. Placer des rochers et des buissons dans la forêt — et **sur les collines**, pour que le relief se voie enfin.
2. Ajouter de l'herbe décorative en MultiMesh.
3. Refaire éventuellement le chemin avec des bandes plates beiges de 3 m de large (`BoxMesh` 3x0.05x3, Y=0.01, sans collision).
4. **Empêcher de sortir de la carte** avec des murs invisibles aux bords du sol. **Bornes exactes : x ∈ [-150, +150], z ∈ [-150, +150]** (le sol fait 300x300 centré à l'origine - ne pas utiliser l'ancien 200x200 qui donnerait des bornes à ±100).
5. Donner au matériau du terrain une teinte légèrement différente du sol plat (les deux sont aujourd'hui en `Color(0.38, 0.66, 0.35)`).

**Avant toute retouche de la forêt** : lire les pièges 21 à 25 de `MON_JEU_CONTEXT.md` (sérialisation `Transform3D` par lignes, contraintes à tester sur le houppier et non sur le centre, synchronisation MultiMesh ↔ StaticBody3D).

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