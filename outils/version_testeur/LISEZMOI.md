# Une version à donner à un testeur

Cette procédure utilise la fonction `testeur`. Pour les paquets publics avec la fonction `joueurs`, voir [la livraison Linux et Windows](../livraison/README.md). Les dossiers de sauvegarde et les options d’accueil diffèrent.

`faire.sh` fabrique un dossier compressé pour Windows : on l'extrait, on double-clique sur `Skydown.exe`, rien ne s'installe. Il ne publie et n'envoie rien.

```
outils/version_testeur/faire.sh <Godot_v4.8-stable_export_templates.tpz> <sortie.zip>
```

- À lancer sur une **copie** du projet déjà importée : le script y change `project.godot`.
- Les modèles d'export sont ceux de Godot, vérifiés par leur empreinte.
- **La partie de quelqu'un qui joue déjà n'est jamais touchée** : cette version a son nom et son dossier, `%APPDATA%\mon-jeu-testeur`.
- Le repère `testeur` (`OS.has_feature("testeur")`) fait deux choses : l'accueil ne montre que « Découverte guidée » et « Jeu libre », et le journal de partie s'écrit toujours.
- Dans le dossier : `A-LIRE.txt`, et `Credits/` avec la licence du jeu, celle de Godot et celle de chaque ressource.
- N'y sont pas : la banque de modèles, les outils, les documents, les tests.

Avant de donner une version : l'ouvrir une fois sur un vrai Windows, faire un chapitre, et regarder ce que contient le fichier d'avis.
