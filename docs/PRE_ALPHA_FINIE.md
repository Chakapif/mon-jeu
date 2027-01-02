# Quand la pré-alpha est finie

La pré-alpha est finie quand ces cinq points sont vrais en même temps, dans la même version étiquetée.

| | Critère | Comment on le vérifie |
|---|---|---|
| 1 | Les dix-huit quêtes se jouent d'une traite, sans aucune aide, par trois pilotes automatiques qui jouent différemment. | Trois journaux de parties neuves, jouées jusqu'au bout : ni commande, ni étape passée, ni immortalité. |
| 2 | Aucun boss n'est impraticable. Difficile, oui ; impossible à comprendre ou à battre, non. | Chaque boss de l'histoire est battu sans aide, et le journal dit comment. |
| 3 | Le jeu tient 30 images par seconde, et l'image ne s'arrête jamais plus de 5 secondes. | Les relevés d'images du journal, pendant toute la partie. |
| 4 | Rien ne se perd par notre faute : partie, objets, sorts, talents, quête en cours. | La partie est fermée puis rouverte à chaque quête, et comparée. |
| 5 | Il ne reste rien de style dessin animé : ni modèle, ni image, même petite. | Une relecture en images, lieu par lieu et fenêtre par fenêtre. |

## Plus d'idée nouvelle

Après la version e du 31 décembre, la pré-alpha ne reçoit plus d'idée nouvelle. Tout ce qui est déjà commencé se termine et y entre, et on peut l'atteindre en jouant, sans taper de commande. Y entrent aussi les réparations, et ce qui aide à remplir les cinq points. Une idée dont rien n'existe encore va dans l'alpha, sur une nouvelle carte.

Les corrections continuent d'entrer dans `main` au fur et à mesure : ce sont les idées nouvelles qui s'arrêtent, pas le travail.

## Éléments à réunir pour la même version

La documentation de `main` à `57c05b01f` ne permet pas de déclarer ces cinq critères remplis. Conserver ensemble le nom de la version, le commit, la plateforme et le résultat de chaque parcours. Les journaux et les sauvegardes restent privés.

- **Parcours et combats.** Les [données de progression](../scripts/bdd/data/essai/histoire/LISEZMOI.md) comprennent 18 numéros et une insertion 10b, soit 19 fichiers d’étape numérotés. Suivre leurs identifiants et leur ordre réel pour repérer une omission. [L’inventaire généré](inventaire_release.md) décrit les accès prévus.
- **Fluidité.** Les [relevés Windows](performances.md#mesures-en-fenêtre-sous-windows) montrent des passages sous 30 images/s sur les deux cartes et une interruption de plus de 5 s au retour sur l’essai. Pour statuer sur une version étiquetée, garder la fréquence et la plus longue interruption sur le parcours complet, y compris le retour du Grand Siège. Une alerte du catalogue sans fenêtre ne mesure qu’une partie du chargement.
- **Reprise.** Comparer l’état avant fermeture et après réouverture, y compris au retour d’une visite. Les [règles de sauvegarde](../scripts/README_donnees.md) distinguent le compte partagé, la carte et la visite en cours.
- **Aspect visuel.** Une liste de fichiers donne les ressources présentes. Il reste à examiner le résultat affiché avec les réglages de la [version distribuée](../outils/livraison/README.md).

Le [suivi technique](../TODO.md#priorités-techniques) distingue les erreurs observées, les anciens signalements à confirmer et les pistes d’explication.
