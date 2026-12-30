# Les règles de travail

Pour tous ceux qui travaillent sur le jeu, agents compris. Les règles du moment (qui tient quoi, ce qui est fermé ce soir)
restent sur le poste ; celles-ci durent. Les outils cités sont dans la [liste des outils](./LISEZMOI.md).
L'équilibre du jeu (durée, équipement, difficulté) a son document : [`EQUILIBRE.md`](../EQUILIBRE.md).

## RÈGLE ABSOLUE : tout s'écrit au journal, toujours, dans le jeu comme dans les outils

- Dans le jeu : chaque quête, étape, choix, phrase dite, pièce gagnée, pierre, coffre, titre, mort, attaque lancée, touchée, parée ou
  esquivée, changement de carte, bouton cliqué et erreur a sa ligne, avec l'heure, l'endroit et les valeurs. **Une nouveauté sans
  journal n'est pas finie et n'entre pas dans `main`** : un test le vérifie pendant qu'il joue.
- Dans les outils : chaque essai, envoi, fusion, téléchargement, refus et commande bloquée a sa trace, ratés compris.
- Aucun journal n'est effacé, on les compresse. On peut écrire plus vite, jamais écrire moins. Seul le résumé qu'on s'envoie est court.

## Le dépôt

- Une branche par sujet, `chantier-<sujet>`, partie de `origin/main`, et une seule PR par sujet. `main` n'est jamais fusionné dans une
  branche : en cas de conflit, branche neuve, et l'ancienne PR est fermée aussitôt.
- Ce qui est vert et relu entre tout de suite, en petits paquets. Ce qui est rouge n'entre pas. Les fusions ne s'arrêtent pour personne.
- Relire `git diff --staged` en entier avant chaque enregistrement. Jamais `--no-verify`, jamais `--amend`, jamais d'envoi forcé.
- **Ce dépôt est public.** `depot/verifier_prive.py` avant chaque enregistrement, `poste/envoyer` pour chaque envoi. Jamais de clé, de nom
  de personne ou de machine, de sauvegarde, de journal de partie ni de parole citée. Ce qui est envoyé ne se retire plus vraiment.
- Une PR qui remplace un système, un fichier ou une autre PR enlève l'ancien, ou dit pourquoi il reste.
- Tout choix de jeu est provisoire : il reste dans les données, et il a son issue « choix provisoire ».

## Prouver

- « Écrit, pas testé » tant que rien n'a tourné. Un test vert ne dit rien d'une image : ce qui se voit est regardé dans le jeu.
- « Code 0 » ne veut pas dire vert : chercher aussi `ÉCHEC`, `ECHEC` et `SCRIPT ERROR`. Un script qui enchaîne des tests rend le pire code.
- Un défaut vu et pas corrigé s'écrit dans le compte rendu, en tête s'il peut faire perdre une partie ou des objets.
- Chaque essai, raté compris, et chaque décision ont leur ligne, écrite au moment même (`poste/noter`). Une erreur se corrige par une ligne de plus.
- Dans le jeu, une nouveauté arrive avec ses lignes au journal de partie (`scripts/README_debug.md`), sinon elle n'est pas finie.
- Ce que l'on a validé en image ne change plus sans un avant et un après, au même cadrage.

## Mesurer la vitesse

- À la taille de la vraie fenêtre de jeu, en millisecondes, carte graphique et processeur séparés : moins de 16,7 ms chacun.
- Sans et avec dans la même partie, tout figé, en paires courtes ; valeur du milieu et plus mauvaise prise. Une perte compte au-dessus de 0,7 ms, répétée.
- La vitesse ne se gagne jamais en baissant la qualité de l'image sans le demander.

## Le poste et le serveur

- Tout ce qui calcule va sur le serveur ([mode d'emploi](./serveur/CALCUL.md)). Le poste sert à écrire, à jouer et aux images qui demandent sa carte graphique.
- Pendant une partie : rien de lourd, tout passe par `poste/au-calme`, aucune fenêtre, aucun son.
- On arrête un programme par son numéro, jamais par son nom, et seulement un programme qu'on a lancé.
- La copie principale du dépôt, celle avec laquelle on joue, ne sert à aucun essai. On ne touche jamais à une sauvegarde sans en faire une copie.
- Aucun `git gc`, `git prune` ni effacement de ce qu'on ne sait pas refaire. Aucun modèle de la banque ne s'efface.

## Les modèles, les images et les sons

- Dans l'ordre : la banque, une recherche, un outil d'IA gratuit, la fabrication en dernier, en notant pourquoi rien d'autre n'allait.
- Acceptés : CC0, CC BY, CC BY-NC et CC BY-NC-SA (le jeu n'est pas vendu), auteur toujours cité. Refusés sans exception : ND, NoAI,
  « tous droits réservés », origine inconnue, modèle tiré d'un jeu ou d'un film.
- Avant la première demande à un site : son `robots.txt`, puis ses conditions. Un refus s'arrête là.
- Un modèle trouvé se contrôle **avant** le premier envoi : logos, textes et signes, dans la couleur, le relief et le métal, à l'endroit, à
  l'envers, en miroir, de près et de loin. Au moindre doute, il reste dehors.
- Un choix d'allure se demande avec plusieurs vues par candidat et une fiche claire ([galerie](./galerie/LISEZMOI.md)).
