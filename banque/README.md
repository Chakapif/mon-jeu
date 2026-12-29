# Banque d'assets

Une réserve de modèles libres dans laquelle piocher pour les essais.

Godot n'importe pas ce dossier (fichier `.gdignore`), donc le jeu et les tests ne ralentissent pas.
Quand un modèle sert, on le copie dans `assets/`.

Rangement : `banque/<source>/<pack>/`, un fichier `.glb` par modèle (sauf `quaternius/maison-modulaire`,
en `.gltf` à images partagées), et un `SOURCES.md` par pack (auteur, licence, page d'origine). Les fichiers marqués CC-BY obligent à **créditer l'auteur** :
reporter sa ligne dans `assets/CREDITS.md` au moment de la copie.

| Pack | Contenu |
|---|---|
| `quaternius/monstres` | monstres animés (gobelinoïdes, blobs, squelettes, araignée…) |
| `quaternius/animaux` | ferme, forêt, mer, dinosaures |
| `quaternius/personnages` | héros et villageois animés |
| `polypizza/creatures` | dragons, ours, sanglier, golem, ogre… d'auteurs divers, surtout CC-BY |
| `quaternius/donjon-village` | bâtiments, ponts, quais, bateaux, ruines, mobilier de village |
| `quaternius/maison-modulaire` | pièces qui s'emboîtent pour bâtir une maison : murs, portes, fenêtres, toits, escaliers |
| `quaternius/nature` | arbres, rochers, plantes, cultures, champignons, cristaux |
| `quaternius/objets` | armes, armures, nourriture, potions, coffres, pièces, minerais |
| `polyhaven/ruines` | pierres, statue et morceaux de château scannés ou très réalistes |
| `polyhaven/armes` | dague avec son fourreau, écu, réalistes, CC0 |
| `objaverse/armes` | épée, hache, arc, arbalète, bouclier rond et flèches réalistes, tous CC-BY (`SOURCES.md`) |
| `polyhaven/foret-du-nord` | grand sapin en trois niveaux de détail, fougères, herbe verte, sol de forêt |
| `polyhaven/objets` | matières (cuir, bois, toile, paille, métaux) des objets réalistes, fabriqués par `outils/objets/` |
| `objaverse/armes_deux_mains` | épées à deux mains, lances et marteaux réalistes, toutes en CC-BY |
| `opengameart/vent` | boucle de vent |
| `effets/orbe_du_vide` | un effet retiré du combat de Sauron, prêt à resservir : script, scène, réglages |
| `effets/cercle_de_lances` | un effet remplacé dans le combat de Sauron, prêt à resservir : script, dessins, réglages |
| `boss/ver_dessine` | le premier Ver géant du combat final : tête, anneau et peau dessinée |
| `mesh2motion/gestes` | mouvements humains : courses, coups d'épée, gardes, tirs, chutes |
| `accad/gestes` | captures de mouvement d'acteurs (CC BY 3.0) |
