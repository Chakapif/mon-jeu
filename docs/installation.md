# Installer la pré-alpha

> **Brouillon, pas encore publié.** Cette page attend l'accord de l'auteur du jeu avant d'être
> montrée à qui que ce soit. Ce qui est entre crochets [ainsi] reste à décider.

## C'est quoi ?

Un jeu d'aventure et de combat en 3D, qu'on joue seul, à la souris et au clavier. Tu te
réveilles sur une route, et tu avances dans l'histoire, quête après quête.

C'est une **pré-alpha** : un morceau du jeu, pas le jeu fini. Il y a des bugs, des sons
provisoires, des endroits encore bruts. On te le donne pour savoir ce qui marche, ce qui
bloque et ce qui ennuie. Ton avis compte plus que ta patience.

Le jeu est dur, et c'est voulu.

## Le PC qu'il faut

On dit à part ce qu'on a vraiment mesuré et ce qu'on suppose seulement.

**Ce qui est sûr :**
- **Windows 10 ou 11, 64 bits.** C'est la seule version prête pour l'instant.
- **Une carte graphique qui sait faire OpenGL 3.3.** La plupart des cartes de ces dix dernières
  années le font, puces intégrées Intel et AMD comprises. Si la tienne ne le fait pas, Windows passe
  tout seul par un chemin de secours (Direct3D) ; si même ça ne marche pas, une fenêtre en
  anglais le dit avant que le jeu s'ouvre. Ce message vient de Godot, le moteur du jeu, pas de
  nous.
- **Un clavier et une souris.** La manette n'est pas prévue.

**Ce qu'on a mesuré :** pas encore assez. Le jeu a surtout tourné sur nos propres machines
et sur notre serveur d'essai, pas sur des PC ordinaires. [À remplir après les premières
parties : la taille du fichier, le temps de la première ouverture, les images par seconde
sur deux ou trois PC.]

**Ce qu'on suppose :**
- 8 Go de mémoire vive. Avec moins, ça peut marcher, mais lentement ; le jeu te le dit.
- Une carte graphique de joueur des cinq ou six dernières années pour l'image au maximum.
  Une puce intégrée récente devrait suffire en qualité moyenne.
- Quelques Go de libres sur le disque. [La vraie taille, une fois le fichier fait.]

**La qualité de l'image se règle toute seule** à la première ouverture, d'après ta carte
graphique : au maximum sur une bonne carte, plus bas sur une puce intégrée ou une carte
faible. Tu la changes quand tu veux dans **Échap, puis Options**. Ton choix est gardé.

## Installer

Rien ne s'installe vraiment : on dézippe et on joue.

1. Télécharge le fichier .zip [à décider : où].
2. Clic droit dessus, « Extraire tout ».
3. Dans le dossier MonJeu, double-clic sur **MonJeu.exe**.
4. Windows peut dire « Windows a protégé votre ordinateur », parce que le jeu n'est pas
   signé. Clique sur « Informations complémentaires », puis « Exécuter quand même ».
5. La première ouverture est longue : une minute, parfois plus. Laisse faire, même si l'image
   semble arrêtée.

Pour tout enlever : supprime le dossier MonJeu, puis le dossier
`%APPDATA%\mon-jeu-testeur` (tape-le dans la barre d'adresse de l'explorateur).

## Jouer : ce qu'il faut savoir avant

- **La mort efface tout.** En jeu libre, si ton héros meurt, la partie est perdue : tu
  repars de zéro, au début. Ce n'est pas un bug, c'est la règle du jeu.
- **Quitter en plein combat compte comme une mort.** Mets-toi à l'abri avant de fermer.
- La partie s'enregistre toute seule. Pas besoin de bouton.
- La « Découverte guidée » montre le jeu une chose à la fois, et là, mourir ne fait rien
  perdre. C'est un bon début si tu n'as jamais joué.
- Au début d'une partie neuve, « Premiers pas » en haut à droite te montre les gestes de
  base, avec tes vraies touches.
- **Échap** met le jeu en pause : options, signaler un problème, quitter.

## Signaler un problème

Dans le jeu, appuie sur **Échap**, puis **« Signaler un problème »**.

Le jeu prépare un seul fichier sur ton ordinateur, et te montre où il est (avec un bouton
« Ouvrir le dossier »). Dedans : le journal du jeu, une image de l'écran, la version du jeu et
le nom de ta carte graphique. Ton nom de compte, le nom de ton ordinateur et le chemin de tes
dossiers en sont retirés avant. Tu peux tout ouvrir et tout lire.

**Rien ne part tout seul.** Le jeu n'ouvre aucune connexion. C'est toi qui envoies le fichier,
si tu veux, [à décider : à quelle adresse ou par quel moyen], avec deux mots : ce que tu
faisais, et ce qui s'est passé.

Si le jeu a planté et ne s'ouvre plus : rouvre-le une fois, puis fais « Signaler un
problème » tout de suite ; le fichier prend aussi le journal du lancement d'avant.

## Les défauts qu'on connaît

- La première ouverture est longue, et l'écran de chargement bouge peu.
- Les sons sont provisoires ; certains manquent.
- Sur une puce intégrée, de grandes batailles peuvent ramer. Baisse la qualité dans Options.
- La qualité choisie toute seule se devine au nom de la carte graphique, sans mesurer : elle
  peut être trop haute ou trop basse. Change-la si besoin.
- Si ta carte ne sait pas faire OpenGL 3.3, le message qui le dit est en anglais.
- Seul Windows est prêt.
- [À compléter avec les défauts trouvés juste avant la sortie.]

Merci d'essayer.
