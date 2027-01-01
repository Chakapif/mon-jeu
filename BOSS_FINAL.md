# Boss final : le Sorcier et le Néant

Ce document raconte le dernier combat du jeu. **Combat défini de notre côté, pour la carte d'essai.**
Le combat est en construction et reste éteint. Les cinq esprits et le Sorcier **restent seulement sur la carte d'essai**. Aucune autre carte ne peut les allumer, même si elle reprend ses réglages (`scripts/bdd/data/systemes_reserves.json`).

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

- **On entre à tout niveau**, et rien ne prévient : on assume. (Choix provisoire : `portail.niveau_min`, dans `boss_final/ossature.json`.)
- **Le combat est toujours de niveau 60** : la vie du Sorcier et des esprits ne baisse pas pour un héros plus faible. Une erreur coûte la même part de sa vie à tout le monde. Un essai (`/phase`) s'adapte encore au niveau du héros. (Choix provisoire : `reference.niveau`, dans `boss_final/commun.json`.)
- **Quitter le jeu en plein combat n'est pas une mort** : on revient avant le combat, sans rien perdre. Une fois le Sorcier vaincu, on ne risque plus rien.
- 💡 Le portail s'ouvre quand les gardiens des îles ne reviennent plus, et reste ouvert : on a le temps de ranger ses affaires au coffre et de s'équiper.
- 💡 Une fois franchi, on ne revient plus en arrière.
- 💡 Une colonne noire bordée de violet monte jusqu'au ciel, pour le repérer sans texte ni flèche.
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
Le temps qui reste est toujours à l'écran. Quand il est fini, une phrase le dit, et chez le Ver on le voit : il nous avale, ressort du sable et nous recrache (« renvoi » dans `terre.json`).

Dès que la barrière se lève, le Sorcier prépare un sort de **3 minutes**. C'est le temps qu'on a pour battre le miniboss et revenir. S'il arrive au bout :

- il **détruit au hasard un des éléments posés** et **regagne 20 % de vie**, puis **remet sa barrière tout de suite** ;
- il faut retourner chercher l'élément perdu et refaire **tout** le combat de son miniboss, avec un nouveau chrono de 3 minutes ;
- si aucun élément n'est posé, la plateforme explose et on meurt. Le Griffon, le premier, se joue donc sans filet.

**Aucun compteur de vies à l'écran** : les éléments posés se voient dans le décor du Néant.

💡 Les détails d'un échec :
- Avec ses 20 % rendus, le Sorcier revient juste à la barrière d'avant. Exemple : le temps s'écoule chez le Phénix (barrière à 40 %), et l'eau est détruite. Le Sorcier remonte à 60 % et lève sa barrière. On refait le Kraken, on combat le Sorcier de 60 à 40 %, puis on retourne chez le Phénix.
- Le miniboss qu'on était en train de combattre reprend toute sa vie.
- L'élément perdu emporte son bonus et son esprit, mais son fantôme quitte aussi le Sorcier.
- Le nombre d'échecs n'est pas limité par un compteur : le sol détruit par le Sorcier ne revient jamais ([voir plus bas](#ses-trois-magies)), et après deux ou trois échecs il n'en reste presque plus.

### Mourir
Comme partout sur la carte d'essai : on se relève au château, on garde tout, et la quête en cours repart du début. Aucune exception pour ce combat. Quitter le jeu avant la fin ne compte pas comme une mort : on revient avant le combat.

### La durée
**Environ 23 minutes bien jouées** : 11 contre le Sorcier, environ 2 par miniboss, et les trajets.

## Les règles générales

Elles valent pour les six combats. Il y en a peu, exprès : trop de variété rendrait le combat injouable.

- **Jamais plus de 2,5 secondes sans rien avoir à faire.** Se déplacer compte. C'est aussi le temps d'incanter un sort.
- **Une couleur, une réponse.** Rouge : on esquive (dash, prêt toutes les 2 s). Jaune : on pare (bouclier, prêt toutes les 5 s).
- **Le terrain est actif.** On le lit, on choisit le bon endroit au bon moment, et un mauvais choix se paie.
- **Aucun sort ni aucune arme obligatoire.** Tout se fait en bougeant, en esquivant, en parant et en frappant avec ce qu'on a. Incanter rapporte plus, mais n'est jamais exigé.
- **Presque rien n'est écrit à l'écran** : le temps qui reste, qui rougeoie et bat dans ses dix dernières secondes, et une phrase quand il est fini (choix provisoire : « ecran », dans `boss_final/ossature.json`). Le décor, les sons et les voix disent tout. Étourdi, le héros a des étoiles qui tournent autour de la tête, sans texte ni compte à rebours. Ni minicarte ni grande carte : elles reviennent à la sortie.

### L'examen des 80 %
L'adversaire ne s'ouvre que par moments : il est à terre, coincé ou assommé, environ 8 secondes. Pendant ce temps, il faut faire **80 % des dégâts d'un joueur parfait**, équipé de **rare** (bleu) contre un miniboss, d'**épique** (violet) contre le Sorcier, de niveau 60 (dans un essai : au niveau du héros).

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

**Le geste : conduire, en gardant un œil sur tout.** C'est un combat d'**observation**. Il se passe dans une immense boule d'eau suspendue dans le ciel, 150 m de large, avec la carte visible à travers. Grâce à la bulle, on se laisse porter par des **courants** visibles et très rapides, comme au volant : on en change quand on veut, et un carrefour arrive toutes les 2,5 s. Rien n'indique le bon courant : il faut lire le circuit, les oursins et la gueule.

**Le Kraken est intouchable, sauf quand il a avalé un oursin explosif.** **Deux oursins** attendent, immobiles, de part et d'autre de lui. On les **frappe** pour les faire avancer dans le courant, jusqu'à la gueule ; les toucher ou foncer dedans ne sert à rien. Chacun enlève **10 % de vie** au Kraken, puis revient à sa place 1,5 s après.

**Garder un œil sur ses recharges.** Un coup donne de l'élan à l'oursin : il file devant, puis ralentit, et le joueur le rattrape juste quand **l'attaque qu'il vient d'utiliser** est de nouveau prête. On frappe, il repart. Toutes les armes et tous les sorts marchent, chacun à son rythme : un coup rapide le pousse pour une seconde, une foudre pour cinq. Le coup automatique ne lance pas un oursin qui attend, mais il soutient celui qui file ; seul, il ne suffit jamais. Frappé juste quand on le double, l'oursin repasse devant. Coup raté ou en retard : on dépasse l'oursin, il retourne à sa place. C'est la seule punition. Le temps passé à parer ou à dasher ne compte pas : bien faits, ils ne font jamais perdre un oursin. Le coup automatique ne pousse rien.

**La magie seule suffit.** Tant qu'un courant l'emporte, tourner ne coupe pas un sort. Parer ou dasher le met en pause ; il reprend là où il en était. Sa portée ne se juge qu'au début : l'oursin déjà doublé est touché quand même, et repasse devant. À la nage, bouger coupe un sort, comme à pied.

**Le courant fort et le courant mince.** À chaque carrefour, un des courants est large, rapide et plein de bulles : il emporte l'oursin, et le joueur qui ne touche à rien. L'autre est mince et lent.

- Sur les deux carrefours face à la gueule, **un seul** envoie le courant fort dedans : c'est par là que l'oursin sera avalé. À l'autre, il continue son tour, ce qui coûte environ 5 s.
- Ce courant-là emporte aussi le joueur : il doit tourner vers le mince. Pris, il a 2 s pour en sortir au dash, sinon il est avalé.
- Le grand anneau, dehors, est mince, plus long, et il n'y attend aucun oursin.

**Il frappe, et les courants changent.** Toutes les 10 s environ, deux tentacules se lèvent sur les deux carrefours et s'abattent ensemble : le courant de la gueule passe de l'un à l'autre. Rien d'autre ne change les courants, et il reste toujours 2 s pour choisir.

**Ses attaques partent de ses propres tentacules.** On voit laquelle se lève, et ce qu'elle touche est exactement ce qu'on voit. Aucune zone n'est dessinée : la tentacule **rougeoie sous sa peau**, le long des ventouses et des bords, et l'eau se creuse et bouillonne là où elle va frapper. **Braise sombre, on dashe ; vieil or, on pare.** La forme le dit aussi : tranchante et hérissée dans un cas, ronde et fermée dans l'autre.

**Il aspire** chaque fois que sa gueule s'ouvre : l'eau et les bulles filent vers elle. Dans un courant, à pleine vitesse, on résiste. Si on ralentit, si on lance un sort ou si on sort des courants, on glisse vers elle ; un dash s'en arrache. La gueule s'ouvre 4 s toutes les 10 s, ses yeux allumés 2,5 s avant, et toujours quand un oursin arrive.

**Des obstacles** apparaissent au hasard dans les courants, visibles 2,5 s avant : une bête ronde et **jaune** se pare, des cristaux pointus et **rouges** se traversent au dash. Sinon on se cogne : on ralentit une seconde et on perd 15 % de vie. Ils n'apparaissent que si le bouclier ou le dash sera revenu à temps.

Au troisième oursin, les courants s'arrêtent, tout devient silencieux : c'est l'examen des 80 %. Il dure 11 s : le temps de nager jusqu'à lui, puis de frapper. Si l'on était en train de tomber, il attend qu'on soit remonté. Trois phases de trois oursins, soit 90 %. Les 10 % qui restent sont pour les coups du joueur pendant les silences. Examen raté : un seul oursin suffit pour en rouvrir un autre, et le Kraken ne regagne pas de vie.

1. **Les tentacules** : elles balaient (braise), s'enroulent autour du joueur (vieil or), et changent les courants.
2. **L'encre** : le même circuit et les mêmes oursins, mais dans le noir. On a 5 s pour se repérer, puis il faut conduire **de mémoire**. Aucune tentacule ne frappe : le dernier circuit vu reste le bon. Rien ne brille tout seul, mais tout ce qui remue l'eau (un tir, un sort, le joueur) laisse une **traînée bleue** de plancton. Un oursin n'apparaît que de près.
3. **L'entonnoir** : il aspire sans arrêt, l'encre avec, de plus en plus fort à chaque oursin. La lumière revient. Sans rien faire, on est avalé en 10 s. Le coup qui envoie l'oursin dans la gueule fait remonter le joueur d'un cran : un seul geste, deux effets.

- **Punition mineure, le vent** : touché, la bulle éclate, l'Esprit du vent en refait une ; 2 s étourdi, puis juste le temps d'un dash.
- **Punition majeure, l'eau** : avalé, on est recraché hors de la boule, on tombe vers la carte, et l'Esprit de l'eau nous ramène.

**Rythme** : environ 2 minutes pour le pilote qui joue le combat pendant les tests (visé, à mesurer dans cette version) ; plus long pour un joueur.

- 💡 Attirer soi-même la tentacule sur un courant, pour qu'il le dévie vers sa propre gueule.
- 💡 Sous l'eau, la foudre se répand et éclaire tout un instant. La boule de feu s'éteint en un jet de vapeur, qui pousse fort mais blesse peu.

### 3. Le Phénix (feu)

**Le geste : tracer son chemin.** Un lac de lave dans un cratère. Le manteau d'eau **durcit la lave sous nos pas**, mais chaque pierre refond en 2,5 s. **Fermer une boucle** avec ses pas durcit tout l'intérieur : une île qui tient 8 s, et un jet de vapeur qui **piège le Phénix** s'il est à cet endroit.

**Une seule chose à la fois**, toutes les 2 à 2,5 s, et toujours les trois mêmes réponses : **rouge, on dashe ; jaune, on pare ; au ras du sol, on saute.** Jamais deux jaunes à moins de 5 s, le temps que le bouclier revienne.

**Il faut parer pour avoir le droit de l'enfermer.** Il vole trop haut, et attaque plusieurs fois de suite. Si on pare son coup d'aile, il perd l'équilibre et vole bas pendant 4 s : c'est là qu'on ferme la boucle. Sinon, il reprend son vol, refait les deux premières attaques de son ouverture, puis recommence : chaque occasion manquée coûte une quinzaine de secondes, et le temps est compté.

**Tout est affaire de place.** Avant son coup d'aile, il **tourne autour de nous**, et paré, il repart **d'où il venait** : on suit des yeux d'où il viendra, et on se place pour qu'il tombe là où la boucle est facile à fermer, loin du bord et des flammes. Il reste toujours au moins une place libre, à portée de dash.

**Trois vies, trois oiseaux.** Une fois piégé : examen des 80 %. Ensuite il devient un œuf, et on a **8 secondes pour aller le briser**. Trop tard, il renaît avec un tiers de sa vie.

| Vie | Ce qui change | Sa suite d'attaques | L'œuf |
|---|---|---|---|
| **Orange**, le feu | il traverse le lac **trois fois, dans trois directions** (dash), et chaque passage laisse un **mur de feu** qui brûle 16 s. La ligne nous suit 3 s avant de se figer, le temps de l'emmener au bord : on choisit de quel côté dasher pour garder de quoi fermer sa boucle. Ses plumes plantées au sol explosent | il traverse encore (dash), une vague basse (saut), l'aile (parade) | immobile, près du bord |
| **Bleu**, la plongée | il nage **sous** la lave, on ne voit que sa lueur. Elle fonce sous nos pieds (dash), il **jaillit**, et sa chute fait partir une vague ronde (saut) : quatre fois, de plus en plus vite. Puis une grande vague avec un passage | une vague basse (saut), il traverse (dash), l'aile (parade) | emporté par la lave, une boucle l'arrête |
| **Blanc**, les mirages | trois Phénix, mais un seul a un **reflet** dans la lave | une vague basse (saut), puis **les trois foncent l'un après l'autre** : les faux en rouge (dash), le vrai en jaune (parade), dans un ordre différent à chaque tour | trois œufs, un seul a un reflet |

**Même à terre, il se défend.** Pendant qu'on le frappe, une aile en feu fait le tour de l'île au ras du sol, toutes les 4 s, puis toutes les 2,5 s chez le blanc : on la saute sans arrêter d'attaquer. Autour de l'œuf, deux lignes de flammes tournent : on passe entre les deux, ou on dashe au travers.

- **Punitions mineures** : le vent (un coup d'aile non paré nous projette, on choisit où retomber) ; l'eau (une aile au ras du sol, un faux oiseau : le manteau éclate ; 2 s étourdi, sur une pierre neuve).
- **Punition majeure, le feu** : une plume, un mur de flammes, une vague basse, les flammes de l'œuf ou la lave. On brûle 5 s sans pouvoir attaquer. Fermer une boucle n'éteint pas les flammes. Si on tombe dans la lave, l'Esprit du feu nous recrache très haut, et on dirige sa chute.

**Rythme** : environ 2 minutes.

- 💡 Fermer une boucle doit pardonner : se recouper à 1,5 m près suffit.
- 💡 Les sorts de feu lui font moitié moins de dégâts, mais ne le soignent pas.

### 4. Le Ver géant (terre)

**Le geste : se figer.** Ici, le terrain, c'est lui. Trois endroits, trois examens des 80 %. La flamme du Phénix passe dans l'arme qu'on porte, quelle qu'elle soit : chaque coup brûle les racines qui lui servent d'armure.

1. **Sous nos pieds**, comme à « un, deux, trois, soleil ». Il est aveugle et chasse au bruit. Tant que le sol gronde, on court. Le grondement s'arrête : il écoute 2 s, on ne bouge plus. Incanter ne fait pas de bruit, c'est donc le bon moment. Pendant le grondement, il balaie avec sa queue, qui se dresse à côté de nous au-dessus d'un cercle de lumière, ou crache du sable qui englue.
   - **La ligne.** Il a entendu du bruit : il s'enfonce, et une ligne de sable part de là vers nous. Elle se fend sur son passage et sa trace reste quelques secondes. Sa tête tourne vers celui qui court, mais lentement. Si on s'arrête, elle continue tout droit.
   - **Le piège** : la guider sur une colonne de pierre. On court pour la faire tourner, on se fige pour qu'elle garde son cap. Il s'assomme dessus. On brûle alors ses racines. Il faut l'y prendre cinq fois, et chaque choc brise une colonne : il en reste de moins en moins où l'attirer.
   - **La fin** : elle avance un peu moins vite que nous, puis accélère, et courir au large ne suffit plus. Tout près, le sable se creuse et monte en colonnes à un endroit fixe, bordé de braise, et il jaillit 0,6 s après : un dash en sort. Si elle ne trouve personne, il ressort plus loin, et ce tour est perdu.
2. **Sur son dos : le rodéo.** Il nous emporte, et fait tout pour nous éjecter. Au loin, tout son corps se tord et ondule, et chaque choc secoue la vue. On court vers la tête en domptant ses ruades. Son corps les annonce :
   - **il penche**, puis se couche d'un coup : on court du côté le plus haut. Qui y est à cet instant tient jusqu'au bout ;
   - **il se cabre** : une bosse descend son dos depuis la tête. On saute quand elle passe sous nos pieds ;
   - **il fouette** : sa queue se dresse à côté de nous, son bord s'allume comme une braise et elle cingle son dos. On dashe au travers.

   D'abord une de chaque, puis dans le désordre et **par séries** : deux de suite, puis trois près de la tête. La suivante s'annonce dès que la première a frappé, pendant qu'il se redresse encore. Quand il penche, il s'incline tout de suite et prévient toujours 2,5 s avant de se coucher : le temps de courir d'un bord à l'autre. Pour les deux autres, il prévient de 1,15 s au début à 0,8 s près de la tête, jamais moins, et ne fouette pas deux fois en moins de 2,5 s, pour que le dash soit prêt. Entre deux ruades, on frappe ses **racines** : ça le calme un instant. Le dash passe au travers : la queue peut s'abattre juste devant elles, et il faut toujours une bonne réponse. Mais elles restent debout, et il n'y perd rien. Rester sur place, c'est glisser. Derrière, l'anneau de queue s'enfonce toutes les 2,5 s.

   **Des petits vers** sont toujours là, deux ou trois à la fois. Ils rampent vers nous, contournent, plongent dans la peau et ressortent plus près. Un coup suffit à les tuer. L'un d'eux se dresse, sa peau se borde de lumière, puis il mord : 5 % de vie, et une demi-seconde étourdi. On pare, ou on s'écarte. Étourdi quand il rue, on est éjecté. Ils attaquent aussi pendant les ruades, mais jamais à l'instant où il faut sauter ou dasher, ni celui qui n'a pas encore gagné le côté haut quand le Ver va se coucher ; et une morsure n'étourdit jamais jusqu'au geste suivant : une faute, une seule punition. Et ses ruades en éjectent. À la tête, pendant l'examen, ils restent sous la peau.

   **Éjecté** : c'est la punition majeure (25 % de vie, 5 s). On revient là où l'on était, les racines arrachées le restent, et il laisse le temps de se reprendre.
3. **Dans son ventre.** Il nous avale. Il fait noir, la flamme éclaire, l'acide monte derrière nous. On court sur une longue pente, large et douce, jusqu'à son cœur.
   - **Pendant la montée**, des pierres dévalent à gauche ou à droite, et de l'acide goutte du plafond, là où la chair se fend et fume. Quand les deux tombent ensemble, courir tout droit ne passe plus : il faut attendre ou reculer d'un pas.
   - **Devant le cœur**, une salle ronde assez grande pour dasher, et une attaque toutes les 1,75 s, dans un ordre qui change. Le cœur enfle et se dore, puis la chair du sol se lève en **vague**, la lumière sur la crête : on la pare. Une **griffe** sort de la paroi et fait le tour de la salle : on la saute. Le cœur verdit, la chair **se fend en bande** vers nous, son bord s'avive quand elle se fixe, puis un jet d'acide la remplit : on dashe sur le côté. Jamais une onde sans bouclier prêt, ni un jet sans dash prêt.
   - Chacun de ces coups enlève 15 % de vie, sans étourdir. Pour vider le cœur, on a 24 s au lieu de 8, puisqu'il faut aussi se défendre.

- **Punitions mineures** : le vent (lancé en l'air quand il jaillit), l'eau (englué par le sable), le feu (agrippé par les racines).
- **Punition majeure, la terre** : tomber dans un trou ou de son dos, ou être pris par l'acide. L'Esprit de la terre fait monter une colonne sous nos pieds et rebouche le trou.

**Rythme** : environ 2 minutes, autel compris.

### 5. L'Élémentaire de foudre (foudre)

**Le thème : la logique.** Tout tient en deux signes, qui se reconnaissent à leur forme : une **boule pleine** (positif) et un **anneau vide** (négatif). Rien n'est écrit à l'écran, et rien ne donne la réponse : c'est au joueur de réfléchir.

**Les portes.** Sept plateformes rondes entourent le sanctuaire, chacune avec sa porte. Sur sa stèle, un seul signe est gravé : le symbole électronique de la porte (NON, OU, ET, NON-ET, NON-OU, OU exclusif, NON-OU exclusif), dans sa forme américaine classique, avec un petit rond quand la sortie est inversée. On prend une charge en touchant un pylône, le positif ou le négatif, et on la pose en marchant sur une entrée. Les charges posées se voient ; rien d'autre ne réagit avant la dernière. Si la porte en fait sortir un positif, elle ouvre le passage suivant. Sinon, les entrées se vident et une décharge s'annonce : on s'écarte, et on recommence aussitôt. Pendant ce temps l'Élémentaire attaque toutes les 4 s, une fois d'un éclair (rouge, on esquive), une fois d'une boule (jaune : la parer change la charge qu'on porte).

1. **Sept portes, sept passages.** La première, à une seule entrée, est la leçon, au calme ; elle ouvre un simple pont. Les six autres passages reprennent chacun le thème d'un combat, tout en électricité :
   - **réactivité** (Griffon) : des obstacles foncent sur nous. Rouge, on dashe ; jaune, on pare ; au ras du sol, on saute. Leur ordre est au hasard, mais jamais plus vite que nos temps de recharge ;
   - **observation** (Kraken) : des dalles s'allument l'une après l'autre, puis c'est le noir. On refait le chemin de mémoire ; les autres dalles sont creuses ;
   - **gestion du boss** (Ver) : des murs barrent le pont. Il plonge sur nous : on l'attire au pied du mur, on part au dernier moment, et c'est lui qui le casse. Dès que son cercle touche un mur, le mur casse ; s'il nous touche aussi, on est puni quand même. Au premier plongeon qui nous touche : « Attire-le sur le mur. » ;
   - **placement** (Phénix) : des murs balaient le pont, on se place dans leur trou, qui glisse ;
   - **logique** (Foudre) : un labyrinthe dont les portes ne laissent passer qu'une charge. De petits pylônes la changent en route ;
   - **espace** (le Sorcier) : un échiquier dont les dalles apparaissent une à une, puis tombent au bout de 2,5 s.
2. **Les quatre morceaux.** Au sanctuaire, il éclate en deux morceaux positifs et deux négatifs, qui attaquent ensemble, et il nous donne une charge. Les contraires nous poursuivent, les semblables s'éloignent et tirent ; une parade échange les rôles. Deux cordes de foudre en croix balaient le sol : on les saute. Après chaque percussion, ceux qui restent repartent des bords et retendent une corde. **Le piège** : amener un positif près d'un négatif. Un arc les relie, on dashe, et ils se percutent. Il tombe : c'est l'examen des dégâts. Deux percussions, deux examens.
3. **Le grand circuit.** Les sept portes sont assemblées au hasard sur un tableau, avec quatre entrées. Le tableau part vide et suit la même règle que les portes : seuls les fils partis des entrées prennent la couleur des charges posées, et une mauvaise réponse annonce une décharge. Il faut faire sortir un positif au sommet : le sanctuaire s'active, et le courant le termine. Il y a toujours une solution : 3 ou 4 sur les 16 combinaisons.

**Sa mort** : un immense éclair blanc, **sans aucun bruit**. Le noir, le silence. Puis le tonnerre, en retard, comme dans un vrai orage. L'autel est là, dans un ciel dégagé.

- **Punitions mineures** : le vent (un obstacle), l'eau (touché par lui, par sa boule ou par une corde), le feu (un mur qui balaie), la terre (son plongeon, ou une case électrique). Un éclair du ciel coûte 15 % de la vie, sans rien d'autre.
- **Punition majeure, la foudre** : une chute. On reprend au dernier endroit sûr du passage, pas au début : la dernière bonne dalle du chemin, ou la dernière dalle de l'échiquier, qui revient nous attendre.

**Rythme** : environ 2 minutes pour le pilote, en comptant 2 à 4 secondes de réflexion par porte, et 3 minutes au chrono. Mesuré le 29/12, une fois le combat durci, sur trois combats gagnés en violet : de 124 à 135 s.

- L'apparence : de la vieille pierre sombre, usée et gravée de runes, et du fer noirci ; la foudre court dans les gravures. Le bleu et le violet sont les deux charges, le blanc l'énergie. Les pierres sont taillées par `outils/foudre/pierres.py`.
- 💡 Pas de touche nouvelle : on prend et on pose une charge au contact.
- 💡 Quand un joueur finit un passage, l'Esprit de la foudre tire les autres jusqu'à lui.
- 💡 Examen raté : la paire se reforme, les coups restent acquis.

---

## Le Sorcier

On l'affronte en six morceaux, entre les passages. Il a sa propre magie ; les fantômes des minibosses l'accompagnent, ils ne la remplacent pas.

### Ses trois magies

**L'ombre : il nous copie.** Notre ombre se détache et se bat contre nous comme un autre joueur, jusqu'à ce qu'on la tue ([plus bas](#ton-ombre)). Ses coups peuvent aussi le frapper : il faut se placer pour qu'il se trouve entre elle et nous.

**Le vide : il n'y a plus ni haut ni bas.** Une seconde dalle flotte au-dessus, à l'envers et en morceaux. Régulièrement, **tout se retourne** et on tombe dessus. Il faut être sous un morceau de dalle au bon moment, sinon on tombe dans le vide.
- 💡 Le sol luit en violet là où il y a une dalle au-dessus, pour ne pas devoir lever la caméra.
- 💡 Le Sorcier obéit à la même règle : attiré là où rien ne luit, il tombe aussi.
- 💡 À partir de 80 %, la dalle se retourne environ toutes les 30 s.

**Le néant : il efface.**
- Son **rayon** efface une bande de sol, **pour tout le combat**. Un trou se saute toujours, mais la place diminue, et des deux côtés : ce qui manque en bas manquera aussi quand tout se retournera. Bien choisir où l'on fait passer le rayon est le cœur du combat.
- Son **sceau** (jaune) efface un de nos sorts pendant 10 s. Paré, c'est lui qui perd une de ses magies pendant 10 s.
- **Le regard** est son grand sort : pendant qu'il l'incante, le sol n'existe que là où l'on regarde. Un **gong** lourd et grave résonne : on se retourne et on ne le regarde plus. Il perd son propre sol et tombe.

💡 Les détails :
- Le rayon part vers l'endroit où se trouve le joueur, annoncé 2,5 s avant. On peut donc le gâcher en l'emmenant vers un bord ou vers un trou déjà fait.
- Deux trous l'un au-dessus de l'autre ne coûtent qu'une place : c'est la stratégie à découvrir.
- Le sceau vise le dernier sort utilisé, donc varier ses sorts protège. Il ne touche jamais le dash ni le bouclier.
- Le gong résonne exactement 2,5 s, le temps de rester retourné. Se retourner trop tôt ne sert à rien, trop tard fait tomber.
- Chaque magie a aussi deux petites attaques. Ombre : des lances au sol (rouge) et une griffe (jaune). Vide : un point qui aspire puis éclate (rouge) et un orbe à renvoyer (jaune).

### Quand le frapper
💡 Trois coups d'une même ombre le mettent à terre 8 s, pour l'examen des 80 %. Même chose pendant 10 s après chaque explosion de barrière bien parée.

### Ton ombre
Son grand sort d'ombre. Elle se détache de nous et **se bat comme nous** : notre arme, nos sorts, notre vitesse, notre dash et notre bouclier au moment où elle naît. Si l'on change d'arme, la suivante a la nouvelle. **Elle ne part que quand on la tue**, et plusieurs peuvent être là ensemble.
- Un corps de noir qui s'effiloche, pâle de loin, et qui fume : on ne la confond ni avec nous ni avec le violet de Sauron. Le doré au sol n'apparaît que pour son gros coup, à parer.
- 💡 Trois au plus. Une ombre demande environ 7 s de coups. Le duel dure toujours deux minutes : les tuer prend sur ce temps.
- 💡 Ses coups touchent aussi le Sorcier s'il est sur leur chemin. Elle évite ses zones ; si elle tombe quand même, elle perd un quart de sa vie et remonte.
- 💡 Quand il est à terre, ou quand un sceau paré lui retire l'ombre, elle se fige : elle ne frappe plus, mais reste là.
- 💡 Elle ne boit pas de potion. Tous ses nombres sont dans `sorcier.json`, `ton_ombre`.

### Il grandit
Le Sorcier **grandit de 50 % à chaque phase**, et cela s'accumule : 2 m au départ, puis 3, 4,5, 6,8, 10 et enfin 15 m. Il frappe plus loin et prend de la place sur un sol qui rétrécit, mais il est plus facile à toucher.
- 💡 Son rayon ne grandit pas (4 m de large), pour qu'un trou se saute toujours. Les annonces restent à 2,5 s.
- 💡 Après un échec, il rapetisse d'un cran : sa taille montre où l'on en est.

### Ses fantômes
Un de plus à chaque retour, et ils restent. Le combat est donc de plus en plus difficile, sans règle nouvelle.
- 💡 Chacun n'a qu'une attaque, déjà apprise sur sa plateforme et annoncée par son cri : le piqué du Griffon, la tentacule du Kraken, le coup d'aile du Phénix, le Ver qui jaillit sous celui qui bouge, la boule de l'Élémentaire.
- 💡 Chacun attaque toutes les 20 s, à tour de rôle, jamais deux ensemble.
- Le Kraken vient en personne : il surgit tout entier du vide, au bord de la dalle, du côté du joueur ; l'une de ses tentacules s'abat dans la bande annoncée, puis il replonge. (Choix provisoire.)

### Les six morceaux
💡 Une chose nouvelle à la fois :

| Vie du Sorcier | Ses magies | Fantômes |
|---|---|---|
| 100 à 80 % | ombre | aucun |
| 80 à 60 % | vide | Griffon |
| 60 à 40 % | néant | + Kraken |
| 40 à 20 % | ombre et vide | + Phénix |
| 20 à 0 % | les trois | + Ver géant |
| 0 %, dernier duel | le Néant se déchire | + Élémentaire |

### Se tromper contre lui
Au début, **aucun esprit n'est là : tomber de la plateforme tue**. Une fois l'air rapporté, l'Esprit du vent rattrape toutes les chutes, contre 15 % de vie. Si le Sorcier détruit l'air, tomber tue de nouveau. Exception : une fois l'arche allumée, tomber en y allant tue, même avec l'Esprit du vent.

**Le chemin vers l'arche peut être cassé** par ses attaques de zone : au joueur de les attirer ailleurs. Un trou se passe d'un saut, ou au dash s'il est trop large. S'il ne reste aucun chemin, même en sautant et en dashant, le combat est perdu tout de suite : l'arche s'éteint, se brise, et le Sorcier explose.

💡 Les autres esprits font pareil avec une sorte d'erreur chacun : l'eau quand on est touché, le feu contre notre propre ombre, la terre contre les points qui aspirent. Tant que l'esprit n'est pas acquis, l'erreur coûte 25 % de vie.

## La fin et la récompense

La foudre déchire le Néant, et le Sorcier redevient mortel. Commence un **dernier duel de 10 secondes** : nos cinq bonus contre ses cinq fantômes.
Puis les esprits, enfin réunis, appellent leurs anciens gardiens. Les fantômes se retournent contre le Sorcier et l'emportent.

**Récompense : une arme légendaire du Néant**, au choix parmi les six sortes d'armes. Une ombre répète chacun de ses coups 2,5 s plus tard.
- **Aucun niveau gagné**, quel que soit celui du héros.
- **Elle est toujours de niveau 60**, et un héros plus bas peut la porter. (Choix provisoire : `recompense.niveau`, dans `boss_final/ossature.json`.)
- 💡 L'ombre frappe à moitié force. À pleine force, l'arme doublerait les dégâts.

---

## La réalisation

Carte d'essai seulement. Tout le combat dépend d'un seul interrupteur, `boss_final`, éteint tant que tout n'est pas prêt. On commence avec des formes simples, les vrais modèles viennent après.

Tous les chantiers avancent en même temps, chacun sur sa branche. Les branches marquées « à venir » n'existaient pas encore quand ce document a été écrit, leur nom peut changer.

| Étape | Ce qu'on fait | Branche |
|---|---|---|
| 1. Les gestes | quatre petits essais séparés : la dalle qui se retourne et le regard ; le courant et la lave | `chantier-gestes-neant`, `chantier-gestes-eau-feu` |
| 2. L'ossature | tout le combat du début à la fin, avec des mannequins à la place des minibosses | `chantier-boss-ossature` |
| 3. Le Sorcier | ses magies, sa taille, le sol qui disparaît | à venir |
| 4. Le Griffon | | `chantier-boss-air` |
| 5. Le Kraken | les courants, les oursins, l'encre, le tourbillon et son fantôme | `chantier-boss-eau` |
| 6. Le Phénix | la lave, la boucle, les trois vies, l'œuf et son fantôme | `chantier-boss-feu` |
| 7. Le Ver géant | | `chantier-boss-terre` |
| 8. L'Élémentaire | les portes, les six passages, les quatre morceaux, le grand circuit et son fantôme | `chantier-boss-foudre` ([#301](https://github.com/Chakapif/mon-jeu/pull/301)), puis `chantier-foudre-portes` |
| 9. L'habillage | les voix, le gong, les modèles, la fin, l'arme du Néant | à venir |

**Il faut d'abord** : étourdir, repousser et le dash toutes les 2 s (`chantier-ca-cogne`, [#291](https://github.com/Chakapif/mon-jeu/issues/291)), et la nouvelle règle des dégâts ([#293](https://github.com/Chakapif/mon-jeu/pull/293)). Sans elle, l'arme ne compte presque pas dans l'examen des 80 %.

**Où changer les chiffres** : dans `scripts/bdd/data/boss_final/`, un fichier par partie, qui arrive avec chaque branche. Les règles partagées (15 %, 25 %, 80 %, 2,5 s de répit) sont dans `commun.json`. Aucun nombre ne doit être écrit dans le code.

**Ce qui peut mal tourner**
- La dalle qui se retourne peut donner la nausée, le regard dépend de la caméra, et le dos du Ver bouge sous les pieds. Les deux premiers font partie des essais de l'étape 1. Chacun aura une solution de repli.
- Cinq fantômes et un Sorcier de 15 m : il faudra mesurer les images par seconde.
- La mana doit suffire à esquiver, parer et incanter à ce rythme. À vérifier.

### À regarder en essayant

- [ ] L'ossature, avec des mannequins : le portail noir se voit-il de loin ? Le Néant, les cinq secteurs, l'explosion à parer, la taille du Sorcier (#300)
- [ ] Le Kraken (`/plateforme eau`) : frapper un oursin au rythme de ses recharges, reconnaître de loin le courant fort, voir les courants changer quand ses tentacules frappent, résister quand il aspire, conduire de mémoire dans l'encre
- [ ] Le Phénix (`/plateforme feu`) : les trois gestes se lisent-ils (rouge au dash, jaune au bouclier, ras du sol en sautant) ? Voit-on d'où il viendra avant son coup d'aile ? 4 s pour l'enfermer après la parade, est-ce assez ? Le vrai parmi les trois, l'aile en feu à sauter, les flammes autour de l'œuf
- [ ] L'Élémentaire de foudre (`/plateforme foudre`) : les signes des portes font-ils réfléchir, sans bloquer trop longtemps ? Distingue-t-on la boule pleine de l'anneau vide ? Lequel des six passages est trop dur, ou trop facile ? Voit-on quand dasher pour que deux morceaux se percutent ? Le grand circuit se lit-il d'en bas ?

**Les modèles**

| Personnage | Où on en est |
|---|---|
| Sorcier | aux portails du lac et des îles, sur la carte d'essai : le roi déchu (système « roi_dechu ») ; ailleurs, l'ancien : `assets/quaternius/sorcier/sorcier.glb` |
| Élémentaire | en place : `assets/boss_final/foudre/chevalier.glb`, un chevalier de pierre sans tête, avec une foudre bleue et violette (« Stone Knight » de MZAK3D, CC-BY 4.0) |
| Kraken | en place : une tête de pieuvre, huit tentacules et une gueule à crocs, dans `assets/boss_final/kraken/` |
| Griffon | en place : un grand gypaète réaliste, dix gestes, dans `assets/boss_final/griffon/` (« modele » de `air.json`) ; l'ancien, `griffon.glb`, reste à côté |
| Ver | en place, réaliste : écailles, chair et os, dans `assets/boss_final/ver/` ; les colonnes et les rochers de son île aussi. Matières : « matieres » de `terre.json`. Ce qu'on voit de son dos et de son ventre est posé sur les obstacles d'avant, qui n'ont pas changé. L'ancien est dans `banque/boss/ver_dessine/` |
| Phénix | en place, provisoire : des formes simples (`phenix.gd`). 💡 Ensuite, un faucon libre (CC-BY) qui sait voler, avec un effet de feu |

**Les mondes autour des combats** (ce qu'on voit seulement ; aucune règle n'en dépend)

| Plateforme | Où on en est |
|---|---|
| Foudre | les sept plateformes et le sanctuaire sont les sommets de pics de roche noire, qui sortent d'une mer de nuages. Au-dessus, l'orage tourne autour du sanctuaire et un jour pâle tombe par son œil ; il pleut sur la vieille pierre. Des éclairs tombent très loin, derrière les montagnes : jamais une attaque. À sa mort, le tonnerre ouvre le ciel. Réglages : `monde_foudre.json`. Code : `scripts/boss_final/foudre/monde/` et `nuages.gd` |
