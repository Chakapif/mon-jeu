# Installer Mon Jeu 3D (@VERSION@)

Rien ne s'installe : on extrait le zip, on double-clique.

## Windows (64 bits)

1. Télécharge `MonJeu3D-@VERSION@-windows.zip`.
2. Clic droit sur le fichier, « Extraire tout ».
3. Dans le dossier extrait, double-clic sur `MonJeu3D.exe`.
4. Si Windows dit « Windows a protégé votre ordinateur » (le jeu n'est pas signé) :
   « Informations complémentaires », puis « Exécuter quand même ».

## Linux (64 bits)

1. Télécharge `MonJeu3D-@VERSION@-linux.zip` et extrais-le.
2. Double-clic sur `MonJeu3D.x86_64`, ou dans un terminal : `./MonJeu3D.x86_64`.

## Bon à savoir

- La première ouverture est longue (une minute ou plus) : l'image peut sembler arrêtée.
- Tes parties sont gardées hors du dossier du jeu (Windows : `%APPDATA%\mon-jeu`, Linux :
  `~/.local/share/mon-jeu`). Une nouvelle version les retrouve, et garde une copie de l'ancienne
  dans le sous-dossier `avant`.
- Pour tout effacer : supprime le dossier du jeu, puis celui des parties.
- Il faut une carte graphique qui sait faire OpenGL 3.3 ou Vulkan.
