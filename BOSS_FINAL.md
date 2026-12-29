# Boss final : le Sorcier et le Néant

Ce document raconte le dernier combat du jeu. **Combat défini de notre côté, d'abord pour la carte d'essai.**
Le combat est en construction et reste éteint. Une fois fini, il pourra aussi aller sur **Jeanzantest** ([#297](https://github.com/Chakapif/mon-jeu/issues/297)) : Chakapif le branchera, et les règles restent les nôtres. Avant de l'allumer là-bas, il faudra vérifier que l'examen des dégâts reste faisable avec les sorts de chaque classe. D'ici là, aucune autre carte que la carte d'essai ne peut l'allumer, même si elle reprend ses réglages (`scripts/bdd/data/systemes_reserves.json`).

**Comment lire ce document**
- Dans le récit, les règles et les combats, ce qui n'a pas de marque est **décidé**.
- Ce qui porte la marque 💡 est une **proposition**, pas encore validée.
- Les durées, les tailles et les distances sont des points de départ, à régler en jouant.

**Aller à** : [l'idée](#lidée) · [le déroulement](#le-déroulement) · [les règles](#les-règles-générales) · [les esprits et les punitions](#les-esprits-et-les-punitions) · [les combats](#les-cinq-minibosses) · [le Sorcier](#le-sorcier) · [la fin et la récompense](#la-fin-et-la-récompense) · [la réalisation](#la-réalisation)

---

## L'idée

Le Sorcier est le boss de fin. On l'affronte dans le **Néant**, une plateforme noire et vide, haut dans le ciel, où une barrière finit toujours par le protéger.
Pour briser cette barrière, il faut passer cinq portails, battre cinq minibosses et rapporter cinq éléments : l'air, l'eau, le feu, la terre et la foudre.
Peu à peu, le Néant se remplit de vie. Le cinquième élément le détruit, et le Sorcier avec lui.

C'est le combat le plus long et le plus technique du jeu.

## Le déroulement

### On entre
Un **portail noir** attend au sommet de l'île volante la plus haute, à côté du tremplin. On le voit de partout. Là-haut, il y a donc deux sorties côte à côte : le tremplin pour repartir, le portail pour affronter le Sorcier.

- **Il faut être au niveau 60.** En dessous, le portail se voit mais il est éteint et fermé, et un court message le dit quand on s'approche.
- **Quitter le jeu en plein combat compte comme une mort**, même après une coupure de courant. Le portail prévient avant qu'on entre. Une fois le Sorcier vaincu, on ne risque plus rien.
- 💡 Le portail s'ouvre quand les gardiens des îles ne reviennent plus, et reste ouvert : on a le temps de ranger ses affaires au coffre et de s'équiper.
- 💡 Une fois franchi, on ne revient plus en arrière.
- 💡 Une fumée noire monte jusqu'au ciel, pour le repérer sans texte ni flèche.
- 💡 Il se trouve à plus de 7 m du tremplin, pour ne pas y tomber par erreur.

### La boucle
1. Le combat commence contre le Sorcier, **sans barrière**.
2. À **80, 60, 40, 20 et 0 %** de sa vie, il lève sa barrière. Plus rien ne le touche.
3. Un portail de la couleur d'un élément s'ouvre. Il mène à une plateforme volante, avec un **miniboss** et un **autel**.
4. On bat le miniboss, puis on clique sur l'autel : on reçoit l'élément et son bonus.
5. On revient poser l'élément dans le Néant. **La barrière explose, et il faut parer le coup.** C'est toujours la même explosion, qu'on apprend une seule fois.
6. Le combat contre le Sorcier reprend. À chaque retour, le **fantôme** du miniboss vaincu l'a rejoint, et il reste.

| Barrière à | Élément | Miniboss | L'autel donne la clé du passage suivant | et un bonus |
|---|---|---|---|---|
| 80 % | Air | Griffon | une bulle, pour respirer sous l'eau | + 20 % de vitesse |
| 60 % | Eau | Kraken | un manteau d'eau, qui durcit la lave | 20 % des dégâts rendus en vie |
| 40 % | Feu | Phénix | une flamme, qui brûle les racines | + 20 % de dégâts |
| 20 % | Terre | Ver géant | une armure de pierre, contre les éclairs | − 20 % de dégâts reçus |
| 0 % | Foudre | Élémentaire de foudre | l'énergie qui détruit le Néant | incantations 20 % plus courtes |

L'ordre est fixe, puisque chaque élément ouvre le suivant. Les bonus s'ajoutent et durent tant que l'élément est posé dans le Néant.

À 0 %, le Sorcier ne meurt pas : le Néant le rend immortel. Il faut encore rapporter la foudre.

### Le temps : 3 minutes par passage
Dès que la barrière se lève, le Sorcier prépare un sort de **3 minutes**. C'est le temps qu'on a pour battre le miniboss et revenir. S'il arrive au bout :

- il **détruit au hasard un des éléments posés** et **regagne 20 % de vie**, puis **remet sa barrière tout de suite** ;
- il faut retourner chercher l'élément perdu et refaire **tout** le combat de son miniboss, avec un nouveau chrono de 3 minutes ;
- si aucun élément n'est posé, la plateforme explose et on meurt. Le Griffon, le premier, se joue donc sans filet.

**Aucun compteur de vies à l'écran** : les éléments posés se voient dans le décor du Néant.

💡 Les détails d'un échec :
- Avec ses 20 % rendus, le Sorcier revient juste à la barrière d'avant. Exemple : le temps s'écoule chez le Phénix (barrière à 40 %), et l'eau est détruite. Le Sorcier remonte à 60 % et lève sa barrière. On refait le Kraken, on combat le Sorcier de 60 à 40 %, puis on retourne chez le Phénix.
- Le miniboss qu'on était en train de combattre reprend toute sa vie.
- L'élément perdu emporte son bonus et son esprit, mais son fantôme quitte aussi le Sorcier.
- Le nombre d'échecs n'est pas limité par un compteur, mais le sol détruit par le Sorcier ne revient jamais ([voir plus bas](#ses-trois-magies)) : chaque échec laisse un peu moins de place.

### Mourir
Comme partout sur la carte d'essai : on perd tout, sauf le contenu du coffre personnel, et la partie recommence. Aucune exception pour ce combat. Quitter le jeu avant la fin, c'est mourir aussi.

### La durée
**Environ 23 minutes bien jouées** : 11 contre le Sorcier, environ 2 par miniboss, et les trajets.

💡 Bien joué, chacun des cinq duels contre le Sorcier dure environ **2 minutes** (mesuré avec un pilote automatique en équipement épique, avant les dalles de 60 m : à refaire). Sa vie se règle avec `morceau_s`, dans `scripts/bdd/data/boss_final/ossature.json`.

## Les règles générales

Elles valent pour les six combats. Il y en a peu, exprès : trop de variété rendrait le combat injouable.

- **Jamais plus de 2,5 secondes sans rien avoir à faire.** Se déplacer compte. C'est aussi le temps d'incanter un sort.
- **Une couleur, une réponse.** Rouge : on esquive (dash, prêt toutes les 2 s). Jaune : on pare (bouclier, prêt toutes les 5 s).
- **Le terrain est actif.** On le lit, on choisit le bon endroit au bon moment, et un mauvais choix se paie.
- **Aucun sort ni aucune arme obligatoire.** Tout se fait en bougeant, en esquivant, en parant et en frappant avec ce qu'on a. Incanter rapporte plus, mais n'est jamais exigé.
- **Rien n'est écrit à l'écran.** Le décor, les sons et les voix disent tout. Étourdi, le héros a des étoiles qui tournent autour de la tête, sans texte ni compte à rebours. Ni minicarte ni grande carte : elles reviennent à la sortie.

### L'examen des 80 %
L'adversaire ne s'ouvre que par moments : il est à terre, coincé ou assommé, environ 8 secondes. Pendant ce temps, il faut faire **80 % des dégâts d'un joueur parfait**, équipé de **rare** (bleu) contre un miniboss, d'**épique** (violet) contre le Sorcier, toujours à son niveau.

- Réussi : le combat avance.
- Raté : la phase recommence. **Les dégâts déjà faits restent acquis**, on perd seulement du temps.
- La référence est la même pour tous, donc l'équipement compte vraiment. Elle fixe aussi la vie de l'adversaire : mieux équipé, le combat est plus court.
- Le trajet et les esquives comptent aussi : bien se placer avant l'ouverture fait partie de l'examen.
- Le Griffon, premier miniboss, n'a pas d'examen : on le bat à son rythme, dans les 3 minutes.
- 💡 On voit où on en est sans chiffre : sa peau se fissure et s'éclaire à l'approche des 80 %.

💡 D'après le calcul fait avec la nouvelle règle des dégâts ([#293](https://github.com/Chakapif/mon-jeu/pull/293)), voici la part de la perfection qu'il faut atteindre selon son arme :

| Son arme | commune | peu commune | rare | épique | légendaire |
|---|---|---|---|---|---|
| Contre un miniboss | 92 % | 87 % | **80 %** | 71 % | 61 % |
| Contre le Sorcier | 104 % | 98 % | 90 % | **80 %** | 69 % |

Avec une arme commune contre le Sorcier, il faut donc au moins deux ouvertures. C'est à mesurer en jeu.

## Les esprits et les punitions

**Deux mots à ne pas mélanger**
- Les **esprits** aident le joueur. Il y en a un par autel : vent, eau, feu, terre, foudre.
- Les **fantômes** aident le Sorcier. Ce sont les minibosses déjà vaincus.

### Ils sauvent, mais ça coûte
Un esprit rattrape le joueur après une erreur. Ce n'est pas un garde-fou, il y a toujours un prix.

| Punition | Quand | Prix |
|---|---|---|
| **Mineure** | l'esprit concerné est **déjà acquis** | 15 % de vie, et de quoi se rattraper par l'adresse (souvent 2 s étourdi, puis un dash) |
| **Majeure** | c'est l'esprit **du lieu**, pas encore acquis | 25 % de vie et 5 secondes perdues |

**Pas assez de vie pour payer : on meurt.** Avec moins de 25 % de vie pour une majeure, ou moins de 15 % pour une mineure, l'esprit ne sauve pas. La règle est la même sur les cinq plateformes et dans le Néant.
💡 L'esprit prévient avant, quand il ne reste plus assez de vie pour payer.

Plus on avance, plus on a d'esprits avec soi : un seul chez le Kraken, quatre chez l'Élémentaire.

**Jamais deux punitions à la suite sans pouvoir réagir** : après chacune, on repart avec 2,5 s de répit, sur une pierre neuve chez le Phénix par exemple.

### Ils parlent, et c'est le seul guide
Après chaque erreur, l'esprit explique ce qui n'allait pas, à sa façon, **à voix haute et jamais par écrit**. C'est ainsi qu'on apprend le combat.
**La voix seule, pour tout le monde** : aucun réglage n'affiche les indices à l'écran.
L'utilisateur fournira les voix à la fin du travail. D'ici là, les esprits se taisent.

- Trois indices par erreur, de plus en plus clairs : une remarque, puis un vrai indice, puis exactement quoi faire. Le troisième aussi se dit avec des mots. Qui ne se trompe pas n'entend rien.
- 💡 Une phrase courte, dite pendant la punition, jamais pendant qu'il faut réagir. Environ 60 phrases en tout.
- 💡 Cinq caractères : le **vent**, jeune et joueur ; l'**eau**, vieille et calme ; le **feu**, fier et moqueur ; la **terre**, très lente, trois mots à la fois ; la **foudre**, qui parle beaucoup trop vite.
- 💡 Chaque miniboss était le gardien de son esprit, avant que le Sorcier le rende fou.

---

## Les cinq minibosses

Chaque plateforme apprend un geste nouveau, et un seul : **sauter**, **conduire**, **tracer**, **se figer**, puis **l'aimant**.

### 1. Le Griffon (air)

**Le geste : sauter d'îlot en îlot.** Trois îlots flottent dans le ciel, reliés par des courants d'air qui emportent le joueur en une seconde. Chacun sert à quelque chose :

| Îlot | À quoi il sert |
|---|---|
| Les **Ruines** | leurs murs sont le seul abri contre la rafale : il faut être derrière |
| Le **Roc** | son sol est assez dur pour coincer le bec du Griffon |
| Le **Nid** | il rend de la mana, mais le Griffon y revient, et il faut l'en déloger |

**Réagir.** Son corps annonce ce qu'il va faire 4 secondes avant : du pire endroit, il reste une seconde pour comprendre et partir. Chaque tour contient les trois actions, dans un ordre mélangé : on passe toujours par les trois îlots.
- il monte en flèche : c'est le **piqué** (rouge). On va sur le Roc, on esquive, et son bec reste planté 4,5 s. C'est l'ouverture ;
- il ouvre grand les ailes : c'est la **rafale**. On file aux Ruines, derrière un mur. Une onde de choc part de lui et avance ; elle s'arrête sur les murs et frappe en passant ;
- il se pose au Nid et **referme ses ailes** : rien ne le blesse, et il finit par reprendre de la vie, jusqu'à ce qu'on vienne. Il se défend d'un coup de serres (jaune) ; paré, il reste par terre 3 s. C'est la deuxième ouverture.

Il lâche tout pour venir griffer celui qui reste immobile plus de 2,5 s, ou qui s'attarde au Nid. Mais **une seule attaque à la fois** : tant que son bec est planté, rien d'autre ne menace.

**Se tromper.** Rafale sans mur devant soi : projeté dans le vide. Piqué hors du Roc : pas d'ouverture, et l'îlot se fissure ; à la deuxième fissure, il s'effondre 20 s, puis se reforme.

**À mi-vie**, rien de nouveau à apprendre, mais les îlots se mettent à tourner : il faut retrouver le bon.

**Sous 30 % de sa vie**, il accélère : plus que 3 secondes d'annonce. Il faut partir au premier geste.

**Punition majeure, le vent** : on tombe, l'Esprit du vent nous rattrape et nous remonte.

**Rythme** : un tour d'environ 25 s, quatre ou cinq tours, environ 2 minutes en tout, autel compris.

### 2. Le Kraken (eau)

**Le geste : conduire.** Le combat se passe dans une immense boule d'eau suspendue dans le ciel, 150 m de large, avec la carte visible à travers. Grâce à la bulle, on se laisse porter par des **courants** visibles et très rapides, comme au volant : on en change quand on veut, et un carrefour arrive toutes les 2,5 s. Quand une tentacule frappe un courant, elle le dévie.

**Le Kraken est intouchable, sauf quand il a avalé un oursin explosif.** On pousse les oursins vers sa gueule, au dash. Chacun lui enlève **10 % de vie**. Au troisième, les courants s'arrêtent, tout devient silencieux : c'est l'examen des 80 %. Il dure 11 s : le temps de nager jusqu'à lui, puis de frapper. Si l'on était en train de tomber, il attend qu'on soit remonté.

Cinq oursins roulent dans la boucle du milieu, sept dans l'entonnoir : il en faut trois. La gueule s'ouvre 5 s toutes les 9 s, et les yeux s'allument 2,5 s avant. Passer à côté ne suffit pas pour être avalé : il faut foncer dedans, ou se laisser glisser au fond de l'entonnoir (10 s).

Trois phases de trois oursins, soit 90 %. Les 10 % qui restent sont pour les coups du joueur pendant les silences. Examen raté : un seul oursin suffit pour en rouvrir un autre, et le Kraken ne regagne pas de vie.

1. **Les tentacules** : elles balaient (rouge) ou attrapent (jaune).
2. **Le labyrinthe noir** : il crache son encre. On a quelques secondes pour retenir la place des courants et des oursins, puis il faut conduire **de mémoire**. Rien ne brille tout seul, mais tout ce qui remue l'eau (un tir, un sort, le joueur) laisse une **traînée bleue** de plancton. Un oursin n'apparaît que de près.
3. **L'entonnoir** : il aspire tout, l'encre avec, et la lumière revient. Aller vite garde sur le bord, ralentir fait glisser vers la gueule. Pousser un oursin fait remonter le joueur, et le Kraken l'avale : un seul geste, deux effets.

- **Punition mineure, le vent** : touché, la bulle éclate, l'Esprit du vent en refait une ; 2 s étourdi, puis juste le temps d'un dash.
- **Punition majeure, l'eau** : un mauvais courant éjecte de la boule, on tombe vers la carte, et l'Esprit de l'eau nous ramène. Pareil si on est avalé.

**Rythme** : environ 1 min 45, mesuré avec le pilote qui joue le combat pendant les tests ; plus long pour un joueur.

- 💡 Attirer soi-même la tentacule sur un courant, pour qu'il le dévie vers sa propre gueule.
- 💡 En fuyant dans le noir, le Kraken laisse aussi une traînée bleue, qui s'efface vite : c'est le fil à suivre.
- 💡 Sous l'eau, la foudre se répand et éclaire tout un instant. La boule de feu s'éteint en un jet de vapeur, qui pousse fort mais blesse peu.

### 3. Le Phénix (feu)

**Le geste : tracer son chemin.** Un lac de lave dans un cratère. Le manteau d'eau **durcit la lave sous nos pas**, mais chaque pierre refond en 2,5 s. **Fermer une boucle** avec ses pas durcit tout l'intérieur : une île qui tient 8 s, et un jet de vapeur qui **piège le Phénix** s'il est à cet endroit.

**Trois vies, trois oiseaux.** Une fois piégé : examen des 80 %. Ensuite il devient un œuf, et on a **8 secondes pour aller le briser**. Trop tard, il renaît avec un tiers de sa vie.

| Vie | Ce qui change | L'œuf |
|---|---|---|
| **Orange**, le feu | il traverse l'arène en flammes (rouge) et laisse un mur de feu ; coup d'aile (jaune) ; ses plumes plantées au sol explosent | immobile, près du bord |
| **Bleu**, la plongée | il nage **sous** la lave, on ne voit que sa lueur ; des geysers et une vague de lave | emporté par la lave, une boucle l'arrête |
| **Blanc**, les mirages | trois Phénix, mais un seul a un **reflet** dans la lave | trois œufs, un seul a un reflet |

- **Punitions mineures** : le vent (un coup d'aile non paré nous projette, on choisit où retomber) ; l'eau (touché, le manteau éclate ; 2 s étourdi, sur une pierre neuve).
- **Punition majeure, le feu** : une plume, un mur de flammes ou la lave. On brûle 5 s sans pouvoir attaquer. Fermer une boucle n'éteint pas les flammes. Si on tombe dans la lave, l'Esprit du feu nous recrache très haut, et on dirige sa chute.

**Rythme** : environ 2 min 15.

- 💡 Fermer une boucle doit pardonner : se recouper à 1,5 m près suffit.
- 💡 Les sorts de feu lui font moitié moins de dégâts, mais ne le soignent pas.

### 4. Le Ver géant (terre)

**Le geste : se figer.** Ici, le terrain, c'est lui. Trois endroits, trois examens des 80 %. La flamme du Phénix passe dans l'arme qu'on porte, quelle qu'elle soit : chaque coup brûle les racines qui lui servent d'armure.

1. **Sous nos pieds**, comme à « un, deux, trois, soleil ». Il est aveugle et chasse au bruit. Tant que le sol gronde, on court. Le grondement s'arrête : il écoute 2 s, on ne bouge plus. Incanter ne fait pas de bruit, c'est donc le bon moment. Il jaillit (rouge), balaie avec sa queue (jaune), crache du sable qui englue. **Le piège** : faire du bruit en courant vers une colonne de pierre, puis s'écarter. Il fonce dessus et s'assomme : on brûle alors ses racines. Il faut l'y prendre cinq fois. Chaque choc brise une colonne : il en reste de moins en moins où l'attirer.
2. **Sur son dos.** Il nous emporte. L'anneau de queue s'enfonce toutes les 2,5 s ; devant, les anneaux sortent assez tôt pour ne jamais attendre. On court vers la tête, on saute les épines, on frappe les nœuds de racines. En chemin :
   - **des petits vers** barrent la route. Un coup ou deux les tuent. Ceux qu'on laisse vivants nous poursuivent jusqu'à la tête et mordent (5 % de vie, six au plus) ;
   - **il se tord** : son dos penche à gauche, puis à droite. On court du côté le plus haut, sinon on glisse et on tombe ;
   - **une vague d'épines** remonte derrière nous (15 % de vie), des pointes rouges devant elle. En courant, on garde un peu d'avance ; un dash la rend après une erreur.
3. **Dans son ventre.** Il nous avale. Il fait noir, la flamme éclaire, l'acide monte derrière nous. On court sur une longue pente, large et douce, jusqu'à son cœur.
   - **Pendant la montée**, des pierres dévalent à gauche ou à droite, et de l'acide goutte du plafond dans un rond rouge. Quand les deux tombent ensemble, courir tout droit ne passe plus : il faut attendre ou reculer d'un pas.
   - **Devant le cœur**, une salle ronde assez grande pour dasher, et une attaque toutes les 2 s, dans un ordre qui change. Le cœur enfle, puis un mur de lumière **jaune** en part : on le pare. Une **griffe** sort de la paroi et fait le tour de la salle : on la saute. Le cœur verdit, une **bande rouge** nous vise, s'allume en se fixant, puis un jet d'acide la remplit : on dashe sur le côté. Jamais une onde sans bouclier prêt, ni un jet sans dash prêt.
   - Chacun de ces coups enlève 15 % de vie, sans étourdir. Pour vider le cœur, on a 24 s au lieu de 8, puisqu'il faut aussi se défendre.

- **Punitions mineures** : le vent (lancé en l'air quand il jaillit), l'eau (englué par le sable), le feu (agrippé par les racines).
- **Punition majeure, la terre** : tomber dans un trou ou de son dos, ou être pris par l'acide. L'Esprit de la terre fait monter une colonne sous nos pieds et rebouche le trou.

**Rythme** : environ 2 minutes, autel compris.

### 5. L'Élémentaire de foudre (foudre)

**Le geste : l'aimant.** On porte une charge, bleue ou violette. La couleur contraire **attire** à toute vitesse, la même couleur **repousse**, et **une parade change notre couleur**. Le sol est un damier : une case s'allume, puis se décharge 2,5 s plus tard.

**La foudre tombe du ciel**, pendant tout le combat. Un cercle rouge se remplit au sol, là où l'on va passer, et l'éclair tombe 2,5 s après. Un nouveau cercle toutes les 2,5 s. Il ne fait que des dégâts (15 % de la vie) : ni étourdissement, ni recul, ni punition. Il épargne celui qui ne peut pas bouger, et il n'en tombe pas pendant les examens, ni quand l'Élémentaire plonge.

1. **Les pylônes.** Quatre pylônes, deux bleus et deux violets, où il se recharge, intouchable. On se fait tirer jusqu'à un pylône de couleur contraire pour l'éteindre d'un coup. Il envoie des boules de foudre lentes : les parer change notre couleur, les esquiver la garde. On choisit donc où on pourra aller. Les quatre éteints, il plonge : on pare, et l'armure de pierre le vide dans le sol.
2. **Les deux moitiés.** Il se coupe en deux, une bleue et une violette. L'une fonce sur nous, l'autre tire, et une corde de foudre tendue entre elles balaie l'arène : on la saute. **Le piège** : les amener l'une près de l'autre, puis s'écarter. Elles s'attirent aussi, et se percutent.
3. **Le circuit.** L'arène éclate en quatre morceaux. On tire un fil de foudre à travers les quatre, avec les gestes déjà appris : sauter de nuage en nuage, conduire sur un rail, tracer une boucle, se figer quand le tonnerre se tait. Il remonte le fil derrière nous, comme le feu sur une mèche. Sur chaque morceau, un **gardien de foudre** barre la route : il se tue en 5 s, et sa mort ouvre le passage suivant. Pendant ce combat-là, l'Élémentaire attend. Sur le rail, on passe à côté des éclairs du ciel.

**Sa mort** : un immense éclair blanc, **sans aucun bruit**. Le noir, le silence. Puis le tonnerre, en retard, comme dans un vrai orage. L'autel est là, dans un ciel dégagé.

- **Punitions mineures** : le vent (repoussé dans les airs), l'eau (touché par lui), le feu (des étincelles nous brûlent), la terre (une case électrique fait craquer l'armure).
- **Punition majeure, la foudre** : le grand éclair, annoncé 2,5 s avant par une ombre au sol, ou une chute de l'arène.

**Rythme** : environ 1 min 50, un peu plus de marge que les autres, car c'est le dernier.

- 💡 Pas de touche nouvelle : sauter vers un pylône de couleur contraire suffit pour être attiré.
- 💡 Dernier examen raté : seul le dernier morceau du circuit est à refaire.

---

## Le Sorcier

On l'affronte en six morceaux, entre les passages. Il a sa propre magie ; les fantômes des minibosses l'accompagnent, ils ne la remplacent pas.

### Ses trois magies

**L'ombre : il nous copie.** Notre ombre se détache et refait tous nos gestes 2,5 s plus tard, coups compris. Elle nous blesse, mais elle peut aussi le frapper : il faut se placer pour qu'il se trouve entre elle et nous.

**Le vide : il n'y a plus ni haut ni bas.** Une seconde dalle flotte au-dessus, à l'envers. Au début, les deux sont entières et symétriques. Régulièrement, **tout se retourne** et on tombe dessus. Il faut être sous un morceau de dalle au bon moment, sinon on tombe dans le vide.
- 💡 Le sol s'éclaire d'une lumière pâle et froide là où il y a une dalle au-dessus, pour ne pas devoir lever la caméra.
- **Lui ne tombe jamais** : il se pose toujours sur du sol plein, corps entier, et contourne les trous. Sans chemin, **il saute** : on n'est à l'abri sur aucun îlot. Il va sur le nôtre s'il y tient, sinon au plus près.
- 💡 Son saut s'annonce par son geste : accroupi, cape levée, pendant 0,8 s. Il saute entre deux attaques, jamais pendant l'œil ni juste avant une bascule. Son arrivée ne blesse pas (choix provisoire). Réglages : `saut` dans `sorcier.json`.
- Tout se retourne **souvent, dès le premier duel** : 💡 toutes les 12 s, puis de plus en plus vite, jusqu'à 8 s au cinquième. La lumière pâle s'allume 2,5 s avant.
- **On tombe alors de 14 mètres** sur l'autre dalle. La chute coûte environ un tiers de la vie, comme partout sur la carte d'essai. **Un dash juste avant de toucher le sol, et elle ne coûte rien** : 💡 dans la dernière demi-seconde. L'anneau au sol se referme pendant la chute, et rougit quand c'est le moment.
- 💡 Ce dash-là s'arrête au bord du sol : il ne jette pas dans un trou. Et aucune attaque n'oblige à dasher juste avant : il est toujours prêt.
- 💡 Tomber dans un trou garde sa punition à elle. La hauteur ne compte pas en plus.
- 💡 Un joueur étourdi ne peut pas courir : la dalle attend qu'il se relève.

**Le néant : il efface.**
- Son **rayon** efface une longue bande de sol.
- Son **sceau** (jaune) efface un de nos sorts pendant 10 s. Paré, c'est lui qui perd une de ses magies pendant 10 s.
- **Le regard** est son grand sort. Il retourne au milieu, ou au plus près si le milieu est tombé ou flotte, et son œil s'ouvre. Un **gong** lourd et grave résonne, et **tout ce que notre écran montre du sol tombe**, sur les deux dalles. Il faut donc lui tourner le dos, et regarder dehors. On n'y gagne rien : on survit.

💡 Les détails :
- Le sceau vise le dernier sort utilisé, donc varier ses sorts protège. Il ne touche jamais le dash ni le bouclier.
- L'œil s'ouvre pendant 2,5 s, puis le gong sonne : il faut s'être retourné au plus tard **0,5 s après**. Entre les deux, ce qui va tomber s'éclaire et suit la vue. Se retourner plus tôt ne change rien : seul compte ce qu'on voit à la fin.
- S'il est à l'écran, le sol tombe aussi sous nos pieds : au premier duel, sans l'esprit du vent, on en meurt. Si on lui tourne le dos, un rond de 2 m tient sous nous. Le sol tient aussi sous lui.
- Tout près du bord, tourné vers le vide, on ne perd presque rien. Au milieu, on en perd bien plus.

### Le sol disparaît : le cœur du combat
**Chaque attaque de zone détruit le sol là où elle tombe, pour tout le combat.** C'est au joueur de choisir ce qu'il perd, par la place qu'il prend. 💡 À la fin du cinquième duel, il devrait en rester entre un tiers, pour qui se place bien, et presque rien : c'est un calcul fait hors du jeu, à mesurer.

- La zone se fixe à l'annonce, 2,5 s avant : on l'emmène exprès au bon endroit, puis on s'écarte. Tout ce qui est annoncé tombe, et rien d'autre.
- **Le sol est fait de morceaux irréguliers**, d'environ 1,5 m. Un morceau touché tombe en entier : la cassure n'est jamais nette. Pendant l'annonce, les morceaux qui vont tomber se décollent, se soulèvent un peu et tremblent, eux seuls : la braise couve au fond des fentes et de la cendre s'en échappe. Réglages : `morceaux` dans `sorcier.json`, `sol` dans `decor.json`.
- **Ce qui n'est plus relié au reste devient un îlot** : il flotte, dérive un peu et se balance, sans jamais tomber tout seul. Il s'enfonce et penche sous notre poids, puis remonte quand on le quitte. Sauron pèse bien plus lourd. 💡 Un îlot dérive de 30 cm au plus de chaque côté. Réglages : `ilots` et `poids_par_metre` dans `sorcier.json`.
- Une zone qui tombe en partie sur un trou détruit moins de sol. Deux trous l'un au-dessus de l'autre ne coûtent qu'une place : c'est la stratégie à découvrir.
- **Rien ne nous aide en cachette.** Aucune attaque n'est retenue pour sauver le sol. Mal placé, on finit sans place.
- 💡 **Dur, mais toujours possible** : si le joueur ne peut plus sortir d'une zone à temps, il en lance une autre, moins large. **Une exception** : l'effondrement gravitationnel du dernier assaut, si large qu'on n'en sort presque plus. C'est le but.
- 💡 Entre deux bascules, il casse le sol une fois, parfois deux dans les premiers duels, d'habitude dès qu'on arrive sur la dalle. **Les deux dalles s'usent autant** : si celle où l'on est a déjà perdu plus de sol que l'autre, il attend la bascule, et la prochaine zone tombe sur l'autre.
- 💡 Chaque dalle fait **60 m de large** (`rayon_dalle_m` dans `sorcier.json`, et `diametre` dans `ossature.json`). Du bord, on reste à portée de toutes ses attaques.
- **Cinq arches de pierre, une par esprit, sont au bord de chaque dalle dès le début**, éteintes, aux mêmes endroits en haut et en bas. Rien ne les casse, ni le peu de sol qui les porte. Mais ce sol n'abrite personne : les attaques y blessent comme ailleurs. À la fin d'un duel, celle de l'esprit suivant s'allume, et on la traverse.
- **Si des trous coupent le chemin jusqu'à elle, personne ne nous aide** : on saute, on dashe, ou on tombe. On voit les cinq arches dès le début, donc c'est à nous de garder un chemin.
- 💡 Touché par une zone, on est jeté sur le sol le plus proche : l'erreur coûte de la vie, pas une chute en plus. Sauf le rayon et l'effondrement gravitationnel : on tombe dans leur trou, et c'est la seule punition.
- 💡 Les zones s'étendent à chaque duel (`ampleur` dans `sorcier.json`), séparément de sa taille.

### Ses attaques
**Toutes servent dans tous les duels, dès le premier**, une seule à la fois, annoncée 2,5 s avant. Rien n'est dessiné sur le sol : c'est lui qui prévient.
- 💡 **Esquiver** : le sol se fend et s'ouvre sur du violet et du noir, les couleurs du vide. Une braise sombre court sur son bord : tout ce qui est dedans va tomber.
- 💡 **Parer** : une lumière d'or pâle monte du sol, sous nos pieds, et nous suit.

| Attaque | Magie | Ce qu'on fait |
|---|---|---|
| Les lances (zone) | ombre | s'écarter des trois lignes où le sol se fend ; des lances de roche en sortent |
| La croix (zone) | ombre | des lances sortent en croix sous nos pieds, puis en diagonale là où l'on vient d'aller : changer de place deux fois |
| Le cercle | ombre | une vague de roche se referme sur nous : sauter par-dessus |
| La griffe | ombre | de grandes griffes sortent du sol autour de nous et se referment : parer |
| Les deux griffes | ombre | deux cercles de griffes, donc deux coups de suite : garder le même bouclier levé jusqu'au second |
| L'effondrement gravitationnel (zone) | vide | une boule noire nous aspire, puis fait un trou là où il est apparu : en sortir en courant, il nous ralentit de moitié |
| L'orbe | vide | une boule noire aux veines d'or : la renvoyer en parant |
| Le rayon (zone) | néant | il part de la pointe de son épée : s'écarter, et choisir où il passe ; il revient deux fois plus souvent que les autres zones, jamais deux fois de suite |
| Le sceau | néant | parer |

### Quand le frapper
💡 Trois coups d'une même ombre le mettent à terre 8 s, pour l'examen des 80 %. Même chose pendant 10 s après chaque explosion de barrière bien parée.

### Ton ombre
Son grand sort d'ombre. Elle se détache de nous et **se bat comme nous** : notre arme, nos sorts, notre vitesse, notre dash et notre bouclier au moment où elle naît. Si l'on change d'arme, la suivante a la nouvelle. **Elle ne part que quand on la tue**, et plusieurs peuvent être là ensemble.
- Noire, bordée de violet, elle fume : on ne la confond pas avec son héros. Le doré au sol n'apparaît que pour son gros coup, à parer.
- 💡 Trois au plus. Une ombre demande environ 7 s de coups. Le duel dure toujours deux minutes : les tuer prend sur ce temps.
- 💡 Ses coups touchent aussi le Sorcier s'il est sur leur chemin. Elle évite ses zones ; si elle tombe quand même, elle perd un quart de sa vie et remonte.
- 💡 Quand il est à terre, ou quand un sceau paré lui retire l'ombre, elle se fige : elle ne frappe plus, mais reste là.
- 💡 Elle ne boit pas de potion. Tous ses nombres sont dans `sorcier.json`, `ton_ombre`.

### Il grandit
Le Sorcier **grandit de 38 % à chaque phase**, et cela s'accumule : 2 m au départ, puis 2,8, 3,8, 5,3, 7,2 et enfin **10 m, son maximum**. Il frappe plus loin et prend de la place sur un sol qui rétrécit, mais il est plus facile à toucher.
- 💡 Ses zones s'allongent, mais leurs bandes restent assez étroites pour être sautées (4 à 5 m). Les annonces restent à 2,5 s.
- 💡 Après un échec, il rapetisse d'un cran : sa taille montre où l'on en est.

### Ses fantômes
Un de plus à chaque retour, et ils restent. Le combat est donc de plus en plus difficile, sans règle nouvelle.
- 💡 Chacun n'a qu'une attaque, déjà apprise sur sa plateforme et annoncée par son cri : le piqué du Griffon, la tentacule du Kraken, le coup d'aile du Phénix, le Ver qui jaillit sous celui qui bouge, la boule de l'Élémentaire.
- 💡 Chacun attaque toutes les 20 s, à tour de rôle, jamais deux ensemble.
- 💡 Aucun ne frappe pendant que tout se retourne, car on ne peut alors rien esquiver : celui dont c'est le tour attend la fin (`fantomes_attendent` dans `sorcier.json`).

### Les six duels
Ses attaques ne changent pas : ce sont sa taille, ses fantômes et son rythme qui montent.

| Vie du Sorcier | Taille | Fantômes | 💡 Répit entre deux attaques | 💡 Tout se retourne toutes les |
|---|---|---|---|---|
| 100 à 80 % | 2 m | aucun | 1 s | 12 s |
| 80 à 60 % | 2,8 m | Griffon | 0,75 s | 11 s |
| 60 à 40 % | 3,8 m | + Kraken | 0,5 s | 10 s |
| 40 à 20 % | 5,3 m | + Phénix | 0,25 s | 9 s |
| 20 à 0 % | 7,2 m | + Ver géant | aucun | 8 s |
| 1 %, dernier assaut | 10 m | + Élémentaire | aucun | jamais |

**Le premier duel montre les règles tout de suite.** Il commence toujours par le rayon qui efface le sol, puis tout se retourne : les deux en moins de 20 secondes (`ouverture` dans `sorcier.json`).

💡 Pendant le dernier assaut, ni bascule, ni grand sort, ni néant : il ne dure que 10 secondes.

### Se tromper contre lui
Au début, **aucun esprit n'est là : tomber de la plateforme tue**. Dès le premier duel, il faut donc se méfier du rayon et du gong. Une fois l'air rapporté, l'Esprit du vent rattrape toutes les chutes, contre 15 % de vie. Si le Sorcier détruit l'air, tomber tue de nouveau.

💡 Les autres esprits font pareil avec une sorte d'erreur chacun : l'eau quand on est touché, le feu contre notre propre ombre, la terre contre les points qui aspirent. Tant que l'esprit n'est pas acquis, l'erreur coûte 25 % de vie.

## La fin et la récompense

La foudre déchire le Néant, et le Sorcier redevient mortel. Commence un **dernier assaut de 10 secondes** : nos cinq bonus contre ses cinq fantômes.
- Il est à **1 % de vie et se soigne sans arrêt**. Chaque coup l'y ramène, jamais plus bas.
- S'il remonte trop, ou s'il n'est pas à 1 % à la fin, **il explose et nous tue**. Rien ne pare cette explosion.
- 💡 On le voit venir sans un mot : sa barre remonte, il gonfle et se fend de rouge.
- 💡 Il se soigne aussi vite que 80 % des dégâts d'un joueur parfait. Il explose à 5 %.

Puis **il meurt sous nos yeux**, en une dizaine de secondes, sans un mot :
1. Il tombe à genoux, et la vue se tourne vers lui.
2. Les cinq esprits se placent en cercle autour de lui, sous la forme de leurs anciens gardiens.
3. Ils lancent un sort ensemble : cinq rayons, chacun de sa couleur. Le Sorcier se fend de lumière et gonfle.
4. **Il explose, et le Néant avec lui.** Les deux dalles se brisent et partent dans l'espace, l'écran devient blanc.
5. On se retrouve au sommet de l'île la plus haute, debout devant un coffre. Le portail noir se brise derrière nous.

Pendant toute la scène, rien ne peut nous blesser. L'explosion est blanche ; celle du dernier assaut perdu, qui tue, est rouge.

**Récompense : une arme légendaire du Néant.** Un clic droit ouvre le coffre : les six sortes d'armes en sortent, on en prend une. Une ombre répète chacun de ses coups 2,5 s plus tard.
- 💡 Le coffre reste là tant qu'il n'est pas vidé : sac plein, jeu quitté, même pendant la scène. Après une mort, il attend le retour des îles.
- 💡 Refaire le combat donne une arme de plus. Un essai (`/phase`) montre le même coffre, mais ne donne rien. Si les îles ne sont pas encore apparues, il est posé devant nous.
- **Aucun niveau gagné** : on entre déjà au niveau 60, le plus haut.
- 💡 L'ombre frappe à moitié force. À pleine force, l'arme doublerait les dégâts.

---

## La réalisation

Sur la carte d'essai d'abord, puis sur Jeanzantest une fois fini. Tout le combat dépend d'un seul interrupteur, `boss_final`, éteint tant que tout n'est pas prêt. On commence avec des formes simples, les vrais modèles viennent après.

Tous les chantiers avancent en même temps, chacun sur sa branche. Les branches marquées « à venir » n'existaient pas encore quand ce document a été écrit, leur nom peut changer.

| Étape | Ce qu'on fait | Branche |
|---|---|---|
| 1. Les gestes | quatre petits essais séparés : la dalle qui se retourne et le regard ; le courant et la lave | `chantier-gestes-neant`, `chantier-gestes-eau-feu` |
| 2. L'ossature | tout le combat du début à la fin, avec des mannequins à la place des minibosses | `chantier-boss-ossature` |
| 3. Le Sorcier | ses magies, sa taille, le sol qui disparaît | `chantier-sauron` ([#486](https://github.com/Chakapif/mon-jeu/pull/486)) |
| 4. Le Griffon | | `chantier-boss-air` |
| 5. Le Kraken | les courants, les oursins, l'encre, le tourbillon et son fantôme | `chantier-boss-eau` |
| 6. Le Phénix | la lave, la boucle, les trois vies, l'œuf et son fantôme | `chantier-boss-feu` |
| 7. Le Ver géant | | `chantier-boss-terre` |
| 8. L'Élémentaire | l'aimant, les pylônes, les deux moitiés, le circuit et son fantôme | `chantier-boss-foudre` ([#301](https://github.com/Chakapif/mon-jeu/pull/301)) |
| 9. L'habillage | les voix, le gong, les modèles, la fin, l'arme du Néant | à venir |

**Il faut d'abord** : étourdir, repousser et le dash toutes les 2 s (`chantier-ca-cogne`, [#291](https://github.com/Chakapif/mon-jeu/issues/291)), et la nouvelle règle des dégâts ([#293](https://github.com/Chakapif/mon-jeu/pull/293)). Sans elle, l'arme ne compte presque pas dans l'examen des 80 %.

**Où changer les chiffres** : dans `scripts/bdd/data/boss_final/`, un fichier par partie, qui arrive avec chaque branche. Les règles partagées (15 %, 25 %, 80 %, 2,5 s de répit) sont dans `commun.json`. Aucun nombre ne doit être écrit dans le code.

**Ce qui peut mal tourner**
- La dalle qui se retourne peut donner la nausée, le regard dépend de la caméra, et le dos du Ver bouge sous les pieds. Les deux premiers font partie des essais de l'étape 1. Chacun aura une solution de repli.
- Cinq fantômes et un Sorcier de 10 m : il faudra mesurer les images par seconde.
- La mana doit suffire à esquiver, parer et incanter à ce rythme. À vérifier.

### À regarder en essayant

- [ ] L'ossature, avec des mannequins : le portail noir se voit-il de loin ? Le Néant, les cinq secteurs, l'explosion à parer, la taille du Sorcier (#300)
- [ ] Le Sorcier (`/phase 1` à `/phase 6`) : chaque attaque se comprend-elle du premier coup, surtout la croix, le cercle à sauter et les deux griffes ? Neuf attaques dès le premier duel, est-ce trop ? Peut-on vraiment retourner ton ombre contre lui ? Le sol part-il au bon rythme, sur les deux dalles ? Trop dense, trop calme ?
- [ ] La fin (`/phase 6`, puis le garder à 1 % pendant 10 s) : comprend-on qu'il meurt ? La scène est-elle trop longue ? Trouve-t-on le coffre tout de suite ? Sait-on quelle arme on prend ?
- [ ] Le Kraken (`/plateforme eau`) : voir la gueule s'ouvrir, se repérer dans l'encre, sentir l'entonnoir
- [ ] Le Phénix (`/plateforme feu`) : fermer la boucle autour de lui, reconnaître le vrai à son reflet, suivre la lueur de la vie bleue
- [ ] L'Élémentaire de foudre (`/plateforme foudre`) : sent-on l'aimant ? Voit-on sa charge, les pylônes, les cases, la corde ? Le rail et les nuages se comprennent-ils ? Les éclairs du ciel s'évitent-ils, les gardiens tombent-ils en 5 s ? L'orage autour est-il beau ?

**Les modèles**

| Personnage | Où on en est |
|---|---|
| Sorcier | déjà dans le jeu : `assets/quaternius/sorcier/sorcier.glb` |
| Élémentaire | en place : `assets/quaternius/creatures/hywirl.glb`, avec un effet d'énergie bleu et violet ; ses gardiens : `goleling.glb` |
| Kraken | en place : une tête de pieuvre, huit tentacules et une gueule à crocs, dans `assets/boss_final/kraken/` |
| Griffon | en place : `assets/boss_final/griffon/griffon.glb` |
| Ver | en place : une tête et des anneaux, dans `assets/boss_final/ver/` ; son dos, où l'on court, garde des formes simples |
| Phénix | en place, provisoire : des formes simples (`phenix.gd`). 💡 Ensuite, un faucon libre (CC-BY) qui sait voler, avec un effet de feu |
