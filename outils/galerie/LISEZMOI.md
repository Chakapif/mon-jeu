# La galerie : choisir les modèles, les lieux et les images

Une page web qui tourne sur ton ordinateur. Chaque **sujet** pose une question et montre plusieurs
**candidats**, avec leurs images. On clique « Je prends », « Peut-être » ou « Non », et la réponse
s'enregistre.

L'outil sert à fabriquer le jeu. Il n'est pas dans une version exportée, et Godot l'ignore (`.gdignore`).

## Lancer

Il faut Python 3 (3.10 ou plus), sous Linux ou sous WSL. Pillow (`python3-pil`) est facultatif : il
allège les grandes images.

```
outils/galerie/galerie ouvrir
```

La page s'ouvre dans le navigateur, à l'adresse http://localhost:8737. La première fois, la galerie
contient un seul sujet d'exemple, pour essayer.

La page ne montre que les sujets en attente. Dès qu'un sujet a sa réponse, il rejoint le lien
« déjà répondus », en haut à droite. On peut l'y rouvrir et changer d'avis : rien n'est effacé.

| Commande | Ce qu'elle fait |
|---|---|
| `galerie demarrer` | démarre sans ouvrir le navigateur |
| `galerie ouvrir` | démarre au besoin, puis ouvre le navigateur |
| `galerie etat` | dit ce qui attend une réponse et ce qui est choisi |
| `galerie ajouter <dossier>` | vérifie un sujet, le copie, allège ses images |
| `galerie retirer <sujet>` | le range dans `archives/`, sans rien supprimer |
| `galerie images` | ajoute les sujets partagés sur la branche `galerie-images` du dépôt, si elle existe |
| `galerie arreter` | arrête la page |

## Où sont les données

Hors du dépôt, dans `~/.local/share/mon-jeu-galerie`. Pour un autre dossier, ou un autre port :

```
GALERIE_DOSSIER=<dossier> GALERIE_PORT=8738 outils/galerie/galerie demarrer
```

| Dans ce dossier | Contenu |
|---|---|
| `sujets/`, `archives/` | les sujets montrés, et ceux déjà rangés |
| `reponses.jsonl` | chaque clic et chaque commentaire, une ligne à la fois |
| `etat.json` | le résumé, refait à chaque réponse |
| `cache/`, `serveur.log`, `serveur.pid` | ce dont le programme a besoin pour tourner |

**Ces fichiers restent privés.** Les commentaires sont écrits librement, et certaines images ne peuvent
pas être republiées. Le programme refuse donc un dossier de données placé dans le dépôt. La page
n'est visible que depuis l'ordinateur où elle tourne.

Ce qui est public, c'est la liste de ce qui a été retenu, sans les commentaires : [`CHOIX.md`](./CHOIX.md).

## Préparer un sujet

Un dossier au nom simple (minuscules, chiffres, tirets), avec les images (jpg, png, webp) et un fichier
`sujet.json`. Le plus simple est de recopier [`exemple/exemple-tours`](./exemple/exemple-tours).

```json
{
  "titre": "Une tour de guet",
  "question": "Laquelle garder ?",
  "multiple": false,
  "candidats": [
    {
      "numero": 1,
      "nom": "La tour ronde",
      "explication": "Une ligne.",
      "auteur": "Son auteur",
      "licence": "CC-BY 4.0",
      "images": ["1.jpg", {"fichier": "1-dos.jpg", "vue": "de dos"}],
      "fiche": {"Taille": "12 m", "Déjà jouable ?": "Non"}
    }
  ]
}
```

- Six candidats au plus, neuf images au plus par candidat. Trois vues au moins : de près, de loin,
  dans le jeu. En dessous, la page le signale.
- `multiple` : `true` si l'on peut en prendre plusieurs.
- `fiche`, facultative : des titres libres et des phrases courtes. Ce que c'est, sa taille, ce qui change
  si on dit oui, et si l'image vient du jeu ou d'un calcul à part.
- `modele`, facultatif : `{"fichier": "1.glb"}`, un modèle que le jeu peut venir chercher ici
  (80 Mo au plus).
- `auteur` et `licence` sont obligatoires. Vérifie la licence avant de montrer un modèle.
- Trie avant d'ajouter : seulement des images de bonne qualité, dans le style du jeu. Ne repropose
  pas un sujet déjà tranché.

Les sujets s'affichent du plus ancien au plus récent, selon la date de `sujet.json`.

Un nom de sujet ne sert qu'une fois : pour une nouvelle recherche, prends `<sujet>-2`. Pour compléter un
sujet en ligne, copie d'abord les images, puis remplace `sujet.json` d'un coup avec `mv`. Ne change
jamais un `numero` : les réponses y sont attachées.

## Lire les réponses

`galerie etat`, ou `etat.json`. Pour suivre les clics : `tail -n0 -F <dossier>/reponses.jsonl`.

- Réponses possibles : `prends`, `peut-etre`, `non`, `aucun` (chercher encore), `annule` (remplacé par un
  autre). La dernière compte.
- Un `commentaire` n'est jamais un choix. Chaque version ajoute une ligne, la dernière compte, un texte
  vide l'efface.
- `envoi` : le numéro de l'envoi. Le même envoi répété n'est compté qu'une fois.
- `vu`, avec `"sujet_change": true` : le sujet a changé, ou a été rangé, entre l'affichage et le clic. La
  réponse vaut pour la version que la personne regardait : vérifie qu'elle vaut encore pour la nouvelle.
- N'écris jamais à la main dans `reponses.jsonl` ni dans `etat.json`.
- Une fois la réponse appliquée, ajoute à `CHOIX.md` ce qui a été retenu (ni « aucun », ni
  « peut-être », ni commentaire), puis range le sujet avec `galerie retirer`.

Dans l'image agrandie : ← → changent d'image, ↑ ↓ de candidat, Échap ferme.

## Aucune réponse ne se perd

- Chaque clic et chaque texte sont gardés dans le navigateur avant de partir. Ils n'en sortent qu'une fois
  enregistrés. D'ici là, un bandeau rouge le dit et la page les renvoie seule, même après avoir été
  rechargée ou fermée puis rouverte.
- Un envoi refusé est gardé en entier dans `refus.jsonl`, avec l'heure et la raison. `galerie etat` signale
  ceux qui n'ont jamais été enregistrés. Seules les demandes venues d'un autre site ne sont pas gardées.
- Un sujet qui change pendant qu'on y répond reste affiché tel quel. La nouvelle version vient ensuite.
- Limite : Firefox écrit sa mémoire sur le disque après quelques secondes. S'il est tué juste après un clic
  (coupure de courant), seule la copie de `refus.jsonl` reste.

## Tester

```
python3 outils/galerie/test_galerie.py
python3 outils/galerie/test_page.py      # dans Firefox, sauté s'il n'est pas installé
```

Le test démarre une galerie sur un port libre, avec le sujet d'exemple et un dossier temporaire. Il ne
touche ni à la tienne, ni à tes réponses.
