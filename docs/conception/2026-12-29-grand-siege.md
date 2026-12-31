# Le grand siège : une nuit à tenir (conception)

> Carnet de conception du 29 décembre 2026 : des idées de départ, pas l'état du jeu. **Les choix sont provisoires**, le game
> designer tranche. Ce qui est fait se lit dans `CARTE_D_ESSAI.md`.

Écrit le 29/12/2026.
État au 29 décembre : **les sept actes sont écrits en code. Un pilote automatique joue la nuit entière et tient jusqu'à l'aube ; un joueur maladroit la perd. Personne ne l'a encore jouée à la main.** Tous les nombres sont provisoires et dans les données (`scripts/bdd/data/mondes/grand_siege/nuit.json`).

Ce qui diffère du texte ci-dessous :
- la grande salle n'a pas d'intérieur : le dernier carré se joue sur son parvis ;
- le héros ne touche pas à la herse (31/12) : un des nôtres crie le repli, compte, puis « Baissez la herse ! », et elle tombe 12 s après le mur, héros rentré ou non (`repli.gd`) ;
- l'aube vient à 12 minutes, une minute plus tôt si le feu du signal a été allumé ;
- trois postes pris font reculer plus tôt, sans perdre la nuit ;
- pas encore faits : les défenseurs à relever, les archers d'en bas, les renforts à pied, les sons.

Demande : pouvoir jouer un très grand siège de nuit, sous la pluie : une forteresse au fond d'une gorge, un long mur, une armée immense, le mur qui tombe, le repli de cour en cour jusqu'à la grande salle, puis l'aube et les renforts.

## 1. L'idée en cinq lignes

1. **La nuit dure un temps fixe (13 minutes). Il faut qu'il reste quelqu'un debout à l'aube.** On ne gagne pas en tuant l'armée : on gagne du temps.
2. La forteresse, **le Verrou**, a quatre lignes : le mur, la cour basse, la cour haute, la grande salle. En perdre une ne fait pas perdre la partie, mais il faudra tenir plus longtemps sur la suivante.
3. L'armée des morts porte des **feux pâles et froids**. Les nôtres sont **orange**. Toute la nuit, les crêtes de la gorge restent noires. À l'aube, des feux orange s'y allument.
4. Au loin, des milliers de silhouettes. Au contact, **cinq ennemis au plus**, chacun solide, chacun avec son coup à lire.
5. Deux dangers à la fois, jamais au même endroit : le jeu demande sans cesse **« où vas-tu ? »**.

Notre histoire : les morts du Nord descendent la gorge. Les derniers vivants de la vallée sont dans la grande salle, derrière toi.

## 2. Ce qui rend un grand siège mémorable (sources lues le 29/12)

| Constat | Source | Ce qu'on en fait |
|---|---|---|
| La bataille la plus citée du cinéma fantastique est construite comme un petit film : 24 moments, un déclencheur, des petites victoires, un sommet ; les trois quarts sont de nuit. | [AV Club](https://www.avclub.com/breaking-down-lord-of-the-rings-triumphant-battle-of-h-1798258857) | Sept actes courts, chacun avec une petite victoire possible et un retournement. |
| Ce qui reste : la boue, la pluie, des vagues sans fin, et l'idée qu'on se bat seulement pour gagner du temps. | [Paste](https://pastemagazine.com/movies/lotr/the-two-towers-helms-deep-best-fantasy-battle) | Le but est l'aube, pas le nombre de morts. |
| Contre-jour de lune bleuté et presque sans couleur ; le bruit des boucliers et des pas en cadence. | [Inverse, récit des auteurs](https://inverse.com/entertainment/helms-deep-oral-history-lord-of-the-rings-two-towers) | Lune froide derrière l'armée, seules les flammes ont une couleur. Emplacements de sons prêts pour la cadence. |
| Un historien : les échelles échouent presque toujours, il faut plusieurs dangers à la fois ; le bélier devrait être couvert ; un bélier se prend de côté ; prendre le mur ne donne pas le château. | [ACOUP, 5e partie](https://acoup.blog/2020/05/28/collections-the-battle-of-helms-deep-part-v-ladders-are-chaos/) | Bélier couvert, qu'on arrête par le flanc ; le mur n'est que la première ligne. |
| Le même : l'armée ne meurt pas, elle **craque**. Quelques chocs coup sur coup (le jour, le cor, la sortie, des secours) et elle fuit. | [ACOUP, 7e partie](https://acoup.blog/2020/06/12/collections-the-battle-of-helms-deep-part-vii-hanging-by-a-thread/) | La fin : quatre chocs en 40 secondes, et la foule reflue. |
| Dans les pièces fermées, moins de soldats et des vagues successives : entassés, « c'est une corvée ». Des barricades de meubles. | [Bannerlord, journal des développeurs](http://www.gamebanshee.com/k4cd3) | Dernier carré : trois ennemis debout, barricades. |
| Un siège trop vide déçoit : dix ennemis à la fois devant un petit mur, « le vide du champ de bataille ». | [bit-tech](https://www.bit-tech.net/reviews/gaming/pc/lord-of-the-rings-conquest-pc-review/2/) | La foule est la première chose construite. |
| Voir l'armée depuis le mur est « un sacré spectacle » ; mais le combattant s'ennuie si les soldats font tout et si l'ennemi l'ignore. | [Ten Ton Hammer](https://www.tentonhammer.com/articles/lotro-helm-s-deep-review) | Nos défenseurs tiennent, ils ne gagnent pas ; tout ennemi au contact est pour toi. |
| Carte de siège faite par des joueurs, avec replis successifs : « à jouer au moins une fois », mais trop facile car trop de réserves ; et un mur invisible qui tue. | [avis d'un joueur, Steam](https://steamcommunity.com/workshop/filedetails/discussion/2532868357/6027566653456788177) | Peu de potions, aucun mur invisible sur le chemin de ronde. |
| Quand le dernier mur tombe, il y a presque un soulagement ; mais une vague finale « de tous les côtés à la fois » passe pour injuste. | recherche sur *They Are Billions* : AV Club, forums Steam (**extraits lus, pas les pages entières**) | Le mur tombe pour tout le monde. Jamais plus de deux endroits à la fois. |
| Plaintes de joueurs : ennemis bloqués en haut des échelles, 500 soldats qui attendent sous deux échelles. | forums Steam de *Bannerlord* (**extraits lus seulement**) | Un seul grimpeur par échelle à la fois, et le haut de l'échelle est toujours dégagé. |

**Comment de vrais châteaux tenaient** :
- Château-Gaillard, 1203-1204 : cour après cour. Mine sous le premier mur, repli ; entrée par une fenêtre de la chapelle, repli ; puis la dernière cour ([Wikipédia](https://en.wikipedia.org/wiki/Siege_of_Ch%C3%A2teau_Gaillard)).
- Rochester, 1215 : la mine sous le donjon brûle avec la graisse de quarante porcs, un coin s'effondre, les défenseurs se battent encore dans l'autre moitié ([English Heritage](https://www.english-heritage.org.uk/visit/places/rochester-castle/history/)).
- Contre les échelles, de longues perches ; contre le bélier, des crochets et des pierres ; bois et pierre gardés pour réparer ([English Heritage](https://english-heritage.org.uk/learn/story-of-england/medieval/siege-warfare)).
- Trous au plafond de l'entrée, sorties par surprise ([Herefordshire](https://htt.herefordshire.gov.uk/herefordshires-past/the-medieval-period/castles/warfare-and-siege/the-castle-under-siege-defence)).
- Entendre une mine : un bol d'eau posé au sol, dont la surface tremble (plusieurs sites d'histoire, **extraits lus**).

## 3. Ce qui est à nous (dépôt public)

- Aucun nom, personnage, réplique, musique, plan ni modèle tiré du livre, des films ou d'un jeu.
- Ce qui nous distingue exprès : l'armée des morts aux feux froids ; la porte au milieu d'un mur à trois postes ; **une mine creusée sous le mur, qu'on sent venir dans les flaques** (pas de charge dans un égout, pas de porteur de torche) ; une herse et une barricade qu'on lâche soi-même ; le feu de signal qu'on a pris le temps d'allumer, ou non ; des secours à pied sur les deux crêtes (pas de cavaliers dévalant une pente, pas de magicien).
- Restent communs à tous les sièges du monde : la nuit, la pluie, un mur, des échelles, un bélier, l'aube.

## 4. Le lieu (320 m de côté, l'armée vient du nord, vers -z)

```
 nord  (-z)
        la gorge, 150 m, qui descend et tourne vers l'ouest : l'armée
        chaussée de 6 m vers la porte (x = 12), vide des deux côtés, fossé au pied du mur
  poste ouest    (la mine)    poste du milieu    LA PORTE    poterne    poste est
   x = -36        x = -12          x = 0           x = 12     x = 24     x = 36
        LE MUR          84 m de long, 9 m de haut LIGNE 1     z = 0
        cour basse      z 2 à 44, sol à 0 m       LIGNE 2     barricade, herse en x = -12
        second mur de 8 m, z = 46 ; la rampe passe dessous
        cour haute      z 48 à 78, sol à 7 m      LIGNE 3     brasero du signal
        grande salle    20 x 34 m, z 80 à 114     LIGNE 4
 sud   (+z)  [ montagne ]
```
- **Tout l'espace sert** : le chemin de ronde (de bout en bout en 7 secondes à notre vitesse de 10 m/s), trois escaliers vers la cour, le dessus de la porte, la poterne et la chaussée, le pied du mur, la tour du signal, les deux cours, la salle.
- **Falaises** de 40 m des deux côtés : on sait toujours où est l'ennemi, et le regard va vers l'armée.
- **La gorge descend** : du mur, on voit l'armée entière. Un éclair toutes les 20 à 40 secondes la montre d'un coup.
- **La lune est derrière l'armée** : silhouettes en contre-jour, casques qui brillent, flaques qui luisent.

## 5. La nuit, acte par acte

### Acte 1. L'attente (0:00 à 1:30) — partout dans la forteresse
- **On voit** : une gorge vide et noire, la pluie. À 0:20, une lueur froide au tournant. Puis une rivière de feux pâles qui remplit la gorge pendant une minute.
- **On fait** : cinq préparatifs, et du temps pour **trois**, quatre en se pressant. Chacun est un objet posé là, clic droit.

| Préparatif | Où | Temps, trajet compris | Ce que ça change |
|---|---|---|---|
| Allumer le feu de signal | tour, cour haute | 25 s | l'aube et les secours une minute plus tôt |
| Étayer la porte | derrière la porte | 20 s | elle tient deux coups de bélier de plus |
| Monter des pierres | au-dessus de la porte | 20 s | trois pierres à lâcher sur le bélier |
| Verser l'huile | pied du mur, poste du milieu | 20 s | un mur de feu, une seule fois |
| Dresser la barricade | cour basse | 20 s | un arrêt de plus dans le repli |

- **Le retournement** : l'armée s'arrête à 90 m, d'un seul coup. Les feux cessent de bouger. Cinq secondes de pluie seule. Puis ils frappent le sol en cadence, et la surface des flaques saute à chaque coup.
- **Mesure de réussite** : au premier essai, personne ne fait les cinq.

### Acte 2. Le mur et les échelles (1:30 à 4:30) — le chemin de ronde
- **Le signe** : une file de feux se détache de la masse et court vers un poste, 8 secondes avant. Puis l'échelle se lève (2,5 s) et cogne le mur : le haut dépasse du créneau.
- **La règle** : l'échelle se renverse d'un clic droit tenu (1,2 s), **mais seulement si personne n'est en haut**. Il faut donc battre celui qui vient d'arriver, puis pousser avant le suivant : six secondes. Un coup reçu interrompt la poussée.
- **L'ennemi** : un seul grimpeur par échelle à la fois, cinq debout sur le mur au plus.
  - l'épée : coups rapides, à **parer** ;
  - la hache : coup lourd, à **dasher** ;
  - le bouclier : se tourne vers toi ; à prendre après son coup ;
  - l'archer, resté en bas : une flèche toutes les 4 secondes sur qui reste immobile à découvert.
- **La décision** : à partir de 2:30, deux échelles à la fois, aux deux bouts. Un poste laissé seul est tenu par ses défenseurs une vingtaine de secondes. Ensuite son brasero s'éteint : le poste est pris, et des morts descendent vers la porte par l'escalier.
- **Perdre du terrain** : un poste pris peut être repris (battre ceux qui le tiennent, rallumer le brasero). Trois postes pris : repli tout de suite, l'acte 5 commence plus tôt et dure plus longtemps.

### Acte 3. La porte et le bélier (4:00 à 6:30) — la porte, son dessus, la chaussée
- **Le signe** : la foule s'ouvre en deux. Le bélier avance dans l'allée, sous un toit de peaux mouillées, poussé par quatre porteurs et gardé par une **brute**. 25 secondes pour monter la chaussée.
- **À la porte** : un coup toutes les 7 secondes. Le bois se fend à la vue de tous : une planche par coup, puis la barre plie. Huit coups, dix si elle est étayée.
- **Trois façons de l'arrêter**, à choisir :
  1. **D'en haut** : trois pierres. La première crève le toit, les suivantes touchent les porteurs. Sans danger, mais jamais suffisant seul.
  2. **Par la poterne** : sortir sur la chaussée, prendre le bélier par le flanc, battre la brute dans un passage de 6 m avec le vide de chaque côté. Le bélier brûle : réglé, et une minute de calme. Le choix le plus fort et le plus dangereux : la poterne se referme derrière toi, il faut rentrer avant que la foule bouge (12 secondes).
  3. **De derrière** : remettre les étais (3 secondes, sans bouger). Chacun rachète un coup, pas plus.
- **Pendant ce temps**, une échelle se lève au poste le plus loin de la porte.
- **La porte tombe** : trois morts solides entrent dans la cour basse, puis un toutes les 8 secondes. Ce n'est pas perdu : c'est l'acte 5 avec un front de plus.

### Acte 4. Le mur tombe (6:30 à 7:20) — le mur, au poste de la mine
- **Le signe, dès 5:30** : au-dessus de la mine, les flaques du chemin de ronde tremblent sans que personne ne frappe le sol. De la poussière sort des joints. Le joueur attentif comprend et s'en éloigne.
- **Le calme** : à 6:30, les échelles tombent d'elles-mêmes. La foule recule. Plus un bruit. Tout le monde croit avoir gagné : dix secondes.
- **La chute** : le sol se creuse au pied du mur, la fumée sort, et 14 m de mur descendent d'un bloc, puis s'ouvrent. Le souffle couche tout à 12 m. Poussière, cinq secondes presque sans image.
- **La course** : la foule entre dans la brèche. 60 m jusqu'à la herse. En chemin, des défenseurs à terre : relever quelqu'un prend 1,5 seconde. **Chaque vivant ramené sera à côté de toi dans la salle.**
- Personne n'empêche le mur de tomber. Une sortie réussie à l'acte 3 retarde la mine de 30 secondes.

### Acte 5. De cour en cour (7:20 à 10:30) — cour basse, rampe, cour haute
- Trois arrêts : **la barricade** (si elle est dressée), **la herse**, **les marches de la salle**. À chacun, un passage de 4 à 6 m : trois ennemis au contact.
- **La décision est de lâcher, et quand.** La herse tombe quand **tu** coupes sa corde. Trop tôt : tu donnes la cour pour rien et des vivants restent dehors. Trop tard : ils sont déjà passés dessous. Même chose pour mettre le feu à la barricade.
- **Tireurs** sur le mur perdu : on ne reste pas à découvert dans la cour qu'on vient de quitter.
- **La brute** revient enfoncer la herse. C'est un duel : trois coups annoncés, à dasher, à sauter, à parer.
- Chaque minute tenue ici est une minute de moins dans la salle.

### Acte 6. Le dernier carré (10:30 à 12:20) — la grande salle
- La porte se ferme. Six feux dans la salle, les vivants au fond. Le silence, la pluie sur le toit, les coups.
- La porte cède. **Trois ennemis debout, jamais plus**, et ils éteignent les feux un à un. Une zone sans feu est noire : on ne voit plus que leurs yeux. Rallumer un feu prend 2 secondes.
- **Le seigneur draugr** entre à 11:20. Duel d'une minute, technique, une action toutes les 2 à 2,5 secondes, avec ce que la salle offre : piliers pour couper la charge, feux qu'il craint.
- **Le retournement** : les fenêtres hautes, noires depuis le début, deviennent grises. Rien d'autre ne l'annonce.
- Perdu si tu tombes, ou si le dernier feu s'éteint avec des ennemis dans la salle.

### Acte 7. L'aube (12:20 à 13:00) — de la salle à la brèche
- **C'est toi qui ouvres la porte.** Dehors, la lumière descend la falaise. Les morts qu'elle touche ralentissent.
- Quatre chocs en 40 secondes : le jour, le cor, ta sortie, puis **des feux orange qui s'allument un par un sur les deux crêtes**, là où tout était noir. Si le feu de signal a été allumé, ils sont deux fois plus nombreux et une minute plus tôt.
- La foule s'arrête, se défait, reflue. Tu la suis par les cours perdues, dans l'autre sens, jusqu'à la brèche. Fin sur la gorge vide, au soleil, sous la dernière pluie.
- Récompense : à trancher par le game designer. Emplacement vide dans les données.

## 6. Guider sans texte ni flèche

| Signe | Sens |
|---|---|
| Des feux froids qui convergent | ils vont attaquer **là**, dans 8 secondes |
| Un brasero orange éteint sur le mur | poste perdu |
| L'allée qui s'ouvre dans la foule | le bélier arrive |
| Les flaques qui sautent en cadence | l'armée frappe le sol |
| Les flaques qui tremblent sans cadence | la mine est dessous |
| Un défenseur qui lève son feu et regarde quelque part | regarde là |
| Une planche brisée à la porte | un coup de moins |
| Trois sons de cor, à fournir | assaut, brèche, secours |

Les sons viendront plus tard : emplacements vides, noms de fichier fixes. **Rien d'important ne passe par le son seul**, tant qu'ils manquent et pour qui joue sans.

Annonces des coups : les règles communes de la carte d'essai (geste, matière en relief, liseré de braise pour dasher, lumière dorée pour parer).

## 7. Difficulté

- Dur. Trois joueurs automatiques qui se battent pour de vrai et peuvent mourir (`test_grand_siege_combat.gd`, écrit, pas encore lancé) : l'habile tient au moins deux nuits sur trois ; le moyen perd les premières fois, après avoir vu le mur tomber ; le maladroit perd plus tôt.
- L'ancien pilote ne meurt jamais et abat chaque ennemi en un temps fixe : il prouve le déroulement, pas la difficulté.
- L'échec vient d'une faute lisible : resté au mauvais endroit, coup non évité, herse lâchée trop tôt ou trop tard.
- Jamais plus de deux endroits à la fois, jamais deux coups inévitables ensemble.
- Un beau geste a un grand effet, un coup ordinaire reste sobre (étude sur 1 699 joueurs, https://doi.org/10.1145/3613904.3642656) : ici, l'échelle qui bascule avec son grimpeur, la pierre qui écrase le bélier, la herse lâchée juste devant eux.
- Échouer de peu donne envie de repartir. Sans texte : le ciel pâlit à l'est dans les trois dernières minutes ; qui perd là voit qu'il s'en fallait de peu (écrit, pas encore vu).
- Potions : ce que porte le héros, plus trois dans la cour haute.
- Mourir : la règle de la carte s'applique (retour dans la cour, et ce qu'elle fait perdre). La nuit continue : mourir coûte du temps, donc du terrain. Une fois le mur tombé, on revient dans la cour haute, plus au milieu des ennemis.

## 8. La foule, la pluie, les images par seconde

- **Foule** : 3 000 à 5 000 silhouettes en `MultiMesh` (fourni par Godot), dessinées pour ce jeu (`outils/grand_siege/foule.py`), aucun modèle repris ailleurs. Le mouvement (pas, balancement, marche, reflux) est dans le shader. Aucune collision, aucun calcul par soldat. Deux niveaux : 300 triangles pour les six premiers rangs, une image plate de deux triangles pour les autres (`outils/grand_siege/foule_image.py`).
- **Feux** : un soldat sur dix, une flamme plate qui brille, sans vraie lumière. Quelques vraies lampes froides seulement près du mur.
- **Pluie** : des traits autour de la caméra, plus les ronds dans les flaques, dans la matière du sol.
- **Éclair** : la lampe de la lune monte et redescend.
- **Au contact** : cinq ennemis, une brute au plus.
- **Budget** : 16,6 ms par image. Visé : foule 2,5 ms, pluie 1 ms. À mesurer sur la vraie carte graphique avant tout le reste. Si ça ne tient pas : moins de triangles d'abord, moins de soldats ensuite, en le disant.

## 9. Ce qu'on réutilise

| Besoin | Existe | Dans |
|---|---|---|
| Format de carte, relief, menu | dossier `mondes/<nom>/`, `relief.exr`, `lieux.json` | chantier de la nouvelle carte |
| Ennemis réalistes, brute, seigneur draugr | un autre corps est cherché ; en attendant, les squelettes de `main` | à venir |
| Viser une porte, un poste, un feu | `mission.gd`, `cible_de_mission.gd` | #470 |
| Mur et portes qui se cassent, brèche dans les chemins | `mur_cassable.gd`, `porte_du_chateau.gd` | #467 |
| Pierre, bois, toits, outils de construction | Forteresse du Nord | #477 (braseros, torches et chaudron : faits ici) |
| Mercenaires | plus tard, comme défenseurs | #471 |
| Falaises, rochers, engins de siège | à chercher | `banque/` |

Maison, et pourquoi : le déroulement de la nuit (aucune extension ne le fait), et le shader de la foule (Godot dessine un `MultiMesh`, il ne l'anime pas).

## 10. Dans quel ordre

1. **PR 1, le lieu** : relief de la gorge, mur, porte, cours, salle ; nuit, pluie, feux, foule au loin. Images et mesure.
2. **PR 2, actes 1 à 3** : attente, échelles, bélier. Pilote qui tient, maladroit qui perd.
3. PR 3, actes 4 et 5 : le mur tombe, le repli.
4. PR 4, actes 6 et 7 : la salle, l'aube.

Contrôles : la carte de jeu et Jeanzantest ne changent pas ; le pilote passe les trois premiers actes ; le maladroit perd ; jamais plus de cinq ennemis au contact ; chaque action laisse une ligne au journal (`[siege] …`).

## 11. À trancher par le game designer (choix provisoires)

1. L'armée porte des **feux froids** et les vivants des feux orange. Ou des torches ordinaires partout ?
2. **13 minutes** d'une traite. Bon format, ou deux moitiés ?
3. Mourir coûte du temps, **la nuit continue**. Ou elle recommence ?
4. Le mur tombe **toujours**. Ou une défense parfaite peut le sauver ?
5. La récompense de l'aube.
