# Ce que les deux modèles de vision ont analysé

[Retour à la galerie](README.md)

**Les traces locales confirment que DINOv2 et CLIP ont traité 3 411 vignettes. Le trieur actuel ne retrouve aucune empreinte au format qu'il attend.** Le programme a changé entre les deux versions, et le calcul au nouveau format n'a jamais été lancé. La galerie fonctionne donc sans tri par image.

État relevé le 2 janvier 2027. Cette page décrit les outils privés observés à côté du jeu. Les noms de fichiers permettent de retrouver les preuves sur un poste équipé. Le dépôt public contient une [version plus restreinte de la galerie](../../outils/galerie/galerie).

## De l'image à l'ordre de présentation

Une **empreinte** est une suite de nombres qui décrit l'aspect d'une image. Deux photographies du même personnage peuvent avoir des empreintes différentes si le décor, la pose ou la lumière changent.

| Étape observée dans la première version | Résultat vérifiable |
|---|---|
| `vign.py` prépare les images | La vignette tient dans un carré de 256 pixels de côté. |
| `empreintes.py` utilise DINOv2 Base de Meta (`facebook/dinov2-base`) | 768 nombres par image dans le tableau `dino`. |
| Le même programme utilise CLIP ViT-B/16 d'OpenAI (`openai/clip-vit-base-patch16`) | 512 nombres par image dans le tableau `clip`. |
| `pca.py` combine puis résume ces informations | Les 1 280 valeurs deviennent 128 valeurs par image. |
| L'ancien `tri.py` apprend des choix passés | Il estime le risque de refus et peut écarter temporairement des propositions. |

Le calcul prévu sur le serveur porte sur les vignettes. L'apprentissage des préférences utilise les réponses sur le poste local. Dans ce parcours, les modèles de vision reçoivent des images. Ils n'examinent directement ni les triangles du fichier 3D ni le programme qui dessine ses surfaces.

Le classement graphique suit un circuit distinct. Dans `comparaisons.jsonl`, 614 classements de planches portent la mention « agent ». On en compte 265 pour la qualité, 265 pour le réalisme, 42 pour la forme et 42 pour les matières. Le programme `classer.py` transforme ces ordres en notes et tient compte des corrections. Une planche contient plusieurs modèles. Ces 614 classements ne sont donc pas 614 modèles.

## Ce qu'on peut encore lire

L'archive `empreintes.npz` contient 3 411 identifiants distincts et deux tableaux de 3 411 lignes, sans valeur infinie ou indéfinie. Dans `reduit.npz`, on retrouve les mêmes identifiants dans le même ordre. La copie de l'ancien trieur, conservée dans `avant-3112-soir`, lit ce format et les paramètres de `gout.npz`.

Cette archive ne couvre qu'une partie des modèles classés aujourd'hui. Le lot préparé contient 1 934 vignettes WebP dont les noms de base sont tous distincts des identifiants de l'archive. Une vignette préparée ne prouve ni son envoi ni son calcul, et une image peut avoir changé depuis le premier calcul.

## Où s'interrompt la mise à jour ?

La nouvelle version prévoit deux vues de chaque image, une vue entière et un cadrage central. `calcul.py` produit 256 valeurs **pour chaque vue**. Renommer l'ancien fichier de 128 valeurs ne peut pas fournir ces deux vues.

| Contrôle en lecture seule | Constat dans le dossier par défaut |
|---|---|
| Lots lus par `tri.py`, fonction `nombres()` | Aucun fichier dans `nombres/*.npz`. |
| Identifiants chargés par `connus()` | 0 |
| Prédictions chargées par `risques()` | 0, fichier `risques.json` absent. |
| Ordre fourni à la galerie | `ordre-trieur.json` absent. Sa production dépend aussi du réglage `devant`. |
| Résultat de la comparaison entre méthodes | Aucun `trois-juges.json` trouvé dans le dossier attendu. |

La boucle présente un **prérequis de démarrage**. Même si elle est appelée, `passage.py` s'arrête avant la mise à jour tant qu'aucun premier lot n'est disponible. La fonction `veille()` du trieur fait le même contrôle. La préparation initiale est prévue séparément dans `a_jour.py`, avec reprise des anciennes vignettes côté serveur.

Conséquence sur ce poste, `neuf.py` peut demander un tri mais `ordre()` donne alors la même valeur de départ à tous les candidats inconnus. Seule sa part de mélange les départage. La galerie conserve par ailleurs ses tris par notes, ses rôles et ses règles de priorité. Elle peut donc afficher une liste ordonnée même sans prédiction.

**La cause est connue.** Le premier calcul n'a jamais été lancé. Il devait partir à la main, après une autre tâche, avec `a_jour.py tout`. Ce programme crée le dossier `nombres` dès son démarrage, et ce dossier n'existe pas. Il faut le lancer une première fois, puis lancer `a_jour.py` sans option quand le calcul est fini, pour rapporter le résultat. Les mises à jour suivantes sont automatiques.

## Ce qu'il faudra mesurer ensuite

Le premier essai séparait les sujets entiers entre apprentissage et contrôle, ce qui est une bonne méthode. Son seuil avait pourtant été choisi sur les mêmes résultats que ceux qui servaient à le juger. Le compromis annoncé ne prouvait donc rien pour des choix nouveaux.

Pour le nouveau trieur, deux nombres comptent et se lisent ensemble, sur des choix qu'il n'a jamais vus :

- la part des mauvais modèles qu'il repousse en fin de liste ;
- la part des bons modèles qu'il repousse à tort.

Un bon ordre de préférence ne prouve ni la justesse des notes graphiques sur 10, ni la fiabilité des décisions autour de 4. Les résultats chiffrés restent sur le poste local, parce qu'ils viennent de réponses personnelles.
