# Installer @NOM@ (@VERSION@)

Une pré-alpha : le jeu n'est pas fini, gratuit, et rien ne s'installe. On extrait le zip, on double-clique.

**Où le télécharger** : @ADRESSE@ (en bas de la page, « Assets »).

| | Windows | Linux |
|---|---|---|
| Fichier | `@FICHIER@-@VERSION@-windows.zip` | `@FICHIER@-@VERSION@-linux.zip` |
| Taille à télécharger | @ZIP_WINDOWS@ | @ZIP_LINUX@ |
| Place une fois extrait | @PLACE_WINDOWS@ | @PLACE_LINUX@ |

## Le PC qu'il faut

- Windows 10 ou 11 en 64 bits, ou un Linux 64 bits (x86_64).
- Une carte graphique qui sait faire OpenGL 3.3 : presque toutes celles d'après 2012, celles
  intégrées au processeur comprises. Un pilote graphique à jour.
- La place du tableau ci-dessus, plus celle du zip le temps de l'extraire, et un peu pour tes parties.
- Un clavier et une souris.

## Windows

**Pas encore ouverte par nous sur un vrai PC Windows.** Le fichier est fabriqué et contrôlé sur Linux, où
seule la version Linux est essayée. Si quelque chose ne va pas sous Windows, dis-le-nous (en bas de la page).

1. Télécharge `@FICHIER@-@VERSION@-windows.zip`. Il arrive dans « Téléchargements », ou là où tu l'as enregistré.
2. Clic droit sur le fichier, « Extraire tout… », puis « Extraire ». Un seul dossier apparaît, au nom du zip, et
   le jeu est dedans. Ne le lance pas depuis l'intérieur du zip : il ne trouverait pas ses données.
3. Dans le dossier extrait, double-clic sur **@FICHIER@**, de type « Application ». Windows cache souvent la fin
   de son nom, `.exe`. Le fichier `@FICHIER@.pck`, à côté, doit y rester.
4. **Au premier lancement**, Windows peut afficher en bleu « Windows a protégé votre ordinateur ».
   Le jeu n'est pas signé (une signature est payante) : c'est ce message-là. Clique sur
   « Informations complémentaires », puis sur « Exécuter quand même ». Il ne revient pas ensuite.
   Fais-le seulement si le zip vient de notre page. En cas de doute, ferme la fenêtre et demande-nous.
   Si ton antivirus le met de côté, tu peux le lui rendre : le code du jeu est public, et
   `SHA256SUMS.txt`, sur la page de téléchargement, permet de vérifier que le zip n'a pas changé.

## Linux

1. Télécharge `@FICHIER@-@VERSION@-linux.zip` et extrais-le.
2. Double-clic sur `@FICHIER@.x86_64`, ou dans un terminal, dans le dossier : `./@FICHIER@.x86_64`.

## Bon à savoir

- **Le premier chargement est long.** L'image peut rester arrêtée une minute ou deux, et Windows peut dire que le jeu
  « ne répond pas ». Il travaille : attends, ne le ferme pas.
- Tes parties sont gardées hors du dossier du jeu (Windows : `%APPDATA%\@PARTIES@`, Linux :
  `~/.local/share/@PARTIES@`). Une nouvelle version les retrouve, et garde d'abord une copie de
  l'ancienne dans le sous-dossier `avant`. Ce dossier ne change plus jamais, même si le jeu change de nom.
- Échap ouvre le menu : on y signale un problème, on y lit les crédits, on y quitte le jeu.
- Pour tout effacer : supprime le dossier du jeu, puis celui des parties.

## Nous parler

Notre Discord : @DISCORD@

- **« problèmes »** : une panne, un blocage, quelque chose de bizarre. Écris ce que tu faisais.
- **« dossiers-de-test »** : si tu testes le jeu pour nous, dépose là l'archive de ta partie.

**L'archive** : quand tu quittes le jeu, il en prépare une et te montre où elle est, dans « Documents », dossier
`@FICHIER@-dossiers-de-test`. Elle contient les journaux de ta partie, tes captures, tes messages de l'onglet 1 du
chat, la version du jeu et une description de ton ordinateur ; ton nom de compte et tes dossiers en sont retirés.
Rien ne part tout seul : tu peux l'ouvrir, la lire, puis glisser le fichier `.zip` dans le salon.

## Si ça ne marche pas

- **Rien ne s'ouvre, ou une fenêtre noire** : mets à jour le pilote de ta carte graphique (site
  du fabricant : NVIDIA, AMD ou Intel), puis réessaie. Sur un portable à deux cartes graphiques,
  choisis la plus puissante pour `@FICHIER@.exe`.
- **« Impossible de trouver… » ou le jeu se ferme tout de suite** : vérifie que le zip est bien
  extrait, et que `@FICHIER@.pck` est à côté de l'exécutable.
- **Linux : « Permission non accordée »** : dans le dossier, `chmod +x @FICHIER@.x86_64`.
- **Une partie qui ne se lit plus après une mise à jour** : la copie d'avant est dans le
  sous-dossier `avant` du dossier des parties.
- **Pour nous le dire** : dans le jeu, Échap > « Signaler un problème ». Il fait un fichier zip sur ton PC,
  sans ton nom de compte ni tes dossiers, et rien ne part tout seul : dépose ce zip dans « problèmes », sur le
  Discord, ou joins-le sur https://github.com/Chakapif/mon-jeu/issues.
- **Si le jeu ne s'ouvre pas** : décris ce que tu vois au même endroit. Tu peux joindre `logs/godot.log`, dans
  le dossier des parties, mais relis-le d'abord : ton nom d'utilisateur peut y être, dans les chemins des
  dossiers.
