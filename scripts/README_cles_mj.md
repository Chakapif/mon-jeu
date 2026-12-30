# Les clés des maîtres du jeu (MJ)

Le code est dans `scripts/cles_mj.gd`, et le test dans `scripts/test_cles_mj.gd`. La conception est dans `docs/conception/2026-12-30-cles-mj.md`. Le système n'utilise que ce que Godot fournit : `Crypto` et `CryptoKey`, avec RSA et SHA-256. Il n'a aucune cryptographie maison.

## Pour un MJ

1. Dans F1, groupe « Clé de maître du jeu (MJ) », clique sur **Créer ma clé de MJ**. Le jeu crée une paire de clés RSA et range la clé privée dans `user://mj/cle_privee.key`. Il ne crée jamais une clé par-dessus une autre.
2. Clique sur **Copier ma clé publique**. Seule la clé publique part dans le presse-papiers. Le jeu n'envoie rien de lui-même.
3. Ajoute une ligne à `scripts/bdd/data/cles_mj.json`, par une PR : `{"pseudo": "<ton nom public GitHub>", "date": "AAAA-MM-JJ", "etat": "active", "cle": "<la clé publique>"}`.

**La clé privée est un fichier en clair sur ton PC.** Quiconque a accès à ce PC peut la copier. Elle ne doit jamais aller dans le dépôt (`*.key` et `mj/` sont dans `.gitignore`), dans un journal, une capture, le chat, la porte MCP ou un serveur. Le jeu ne l'écrit qu'à cet endroit.

- **Clé perdue** (PC changé, fichier effacé) : crée une nouvelle clé et ajoute sa ligne. Passe l'ancienne ligne à `"etat": "perdue"` : elle n'ouvre plus le mode MJ, mais les objets qu'elle a signés restent bons.
- **Clé volée** : retire sa ligne. Le droit disparaît, et les objets signés par cette clé sont mis de côté, jamais détruits. Un autre MJ peut les signer à nouveau avec `/mj_signer_anciens`.

## Ce que fait le jeu

- **Au lancement** (`Sauvegarde._ready`), le jeu tire 32 octets au hasard. La clé de ce PC les signe, puis le jeu vérifie la signature avec chaque clé active de la liste. Si une clé la reconnaît, le mode MJ s'ouvre et un petit « MJ » discret s'affiche en haut à droite. Sinon, le jeu reste en mode joueur. Une signature ne sert qu'une fois.
- **Les commandes.** Le chat, la porte MCP, les boutons et le code du jeu passent tous par `Commandes.executer` ou `appeler`, en disant d'où ils viennent : `clavier`, `porte`, `bouton` ou `jeu`. Le classement de chaque commande est dans `data/commandes_mj.json`. Une commande `mj` est réservée aux MJ, avec la réponse « Réservé aux maîtres du jeu ». Un **bouton livré** la lance quand même pour tous : sa ligne exacte doit être dans `a_tester.json` ou dans une fiche d'essai, lus dans `res://`. Le fichier local `a_tester.jsonl` ne compte pas. Le code du jeu (histoire, découverte, suite d'un lieu) lance les siennes librement. F1 « Lancer » compte comme le clavier.
- **Les objets.** En mode MJ, un objet donné par `/objet_donner` est signé. La signature couvre sa clé (identité, rareté, niveau), ses valeurs, un exemplaire tiré au hasard, l'identifiant de la partie, le MJ et la date. Le registre est rangé avec le compte de la partie (morceau `cles_mj`), sans aucune clé. À chaque partie relue, une signature fausse, absente, venue d'une autre partie ou en double met l'objet dans `de_cote`, sans jamais le détruire. Un objet marqué `"mj_seulement": true` dans le catalogue ne s'équipe qu'en mode MJ.
- **`/mj`** dit l'état : mode, verrou, nombre de MJ, et si ce PC a une clé. Il ne donne jamais la clé.

## Le verrou est à blanc

Le verrou ne s'allume que si `"verrou_allume": true` est écrit dans `cles_mj.json` et que la liste a ses deux MJ actifs. Cette décision appartient à l'utilisateur. Avant, rien n'est refusé, rien n'est mis de côté, et le journal écrit ce qui l'aurait été (`[mj] à blanc : aurait refusé /kill (clavier)`). Les cartes de Chakapif suivent la même règle.

## Au journal (catégorie `mj`)

Le journal note le mode MJ ouvert ou refusé (avec le pseudo), le verrou, chaque commande de MJ, chaque objet signé, donné sans signature ou mis de côté, et chaque refus, vrai ou « à blanc ». Il n'écrit jamais une clé, ni un morceau de clé.

## Les tests

Aucune clé de test n'est dans le dépôt. `test_cles_mj.gd` crée ses clés en mémoire et ne les écrit que dans `user://test_cles_mj`. Il les pose avec `ClesMJ.poser_pour_essai()`. Cette fonction ne marche que si la boucle du jeu est un script lancé par `-s res://scripts/test_…` ou `-s res://outils/…`. Une partie ouverte normalement (éditeur, `godot --path .`, version exportée) a une boucle sans script : la fonction refuse et l'écrit au journal. Aucune option, aucun fichier, ni le chat ni la porte n'y mènent.

## La limite

En solo, quiconque modifie le code du jeu peut enlever le verrou. Il peut aussi copier une sauvegarde entière, objets compris. La vraie protection viendra avec la version en ligne, quand un serveur vérifiera les signatures et suivra les exemplaires. Les mêmes clés serviront alors.

## Pas encore couvert

- Les boutons de F1 qui agissent sans commande (niveaux, objets, appels, invincible) ne passent pas par le verrou. F1 n'existe que sur la carte d'essai.
- Le réglage local qui allume `/immortel` à l'ouverture n'a pas été trouvé dans le dépôt. À blanc, rien ne change pour lui.
