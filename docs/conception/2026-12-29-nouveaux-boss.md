# Nouveaux boss : huit maudits, un par monde

> Carnet de conception du 29 décembre 2026 : des idées de départ, pas l'état du jeu. **Les choix sont provisoires**, le game
> designer tranche. Ce qui est fait se lit dans `CARTE_D_ESSAI.md`.

Écrit dans la nuit du 29/12/2026. Portée : carte d'essai et mondes mythiques. **Tout est proposé, rien n'est décidé.** Les chiffres sont des points de départ, jamais essayés en jeu.

## Le fil commun
Le roi déchu ne crée rien : il va chercher les maudits des vieilles légendes et ouvre leur porte. Il apparaît, les crocs de pierre jaillissent, on voit l'autre monde à travers le violet, il s'en va. Le boss vaincu, le passage du retour s'ouvre.

Aucun dieu encore prié : seulement des créatures, des héros et des rois.

| Rang | Boss | Monde | Thème | La mécanique en une phrase |
|---|---|---|---|---|
| 1 | Garm | nordique | trajectoire | Fais-lui faire le tour des pierres : sa chaîne s'enroule et l'étrangle. |
| 2 | Benkei | Japon | duel et choix | Il ramasse la lame la plus proche : tu choisis l'arme contre laquelle tu te bats. |
| 3 | Garlon | arthurien | lire le sol | Il est invisible, mais la neige le trahit. |
| 4 | Naneferkaptah | Égypte | suivre la lumière | On ne peut le blesser que dans la lumière du Livre. |
| 5 | Talos | Grèce | courage | Son talon se découvre quand il lève l'autre pied pour t'écraser. |
| 6 | Humbaba | Mésopotamie | stratégie | Chaque cèdre qu'il abat en te visant lui retire une attaque. |
| 7 | Popiel | Pologne | reconnaître | Ses rats prennent la forme du coup à venir ; quand ils frappent, le roi est nu. |
| 8 | Le Passeur | Bretagne, mer | équilibre | Le pont penche de son côté : détache une charge, elle roule sur lui. |

## Règles valables pour tous
- **Fautes** : majeure 25 %, mineure 15 %, jamais de coup mortel d'office. Après chaque faute, on a de quoi repartir.
- **Durée** : 2 minutes au pilote, 3 à un joueur. Une action toutes les 2 à 2,5 s, sans pause.
- **Hors ouverture**, les coups comptent pour un quart (la valeur provisoire de Cethiel). La force vient de l'ouverture, pas de la vie du boss.
- **Une attaque dorée toutes les 7 s au plus**, et toujours évitable autrement. Le bouclier tient 2 s et revient 5 s après ; la parade sans bouclier revient en 36 s (`capacites.json`). Un combat fait seulement de parades serait donc impossible.
- **Dash** : 6 m toutes les 2 s. Jamais deux attaques de braise en moins de 2 s.
- **L'annonce est la matière elle-même** : neige, poussière, lames, rats. Aucun texte ni flèche.
- **Rendu** : le jeu se lance par défaut en `gl_compatibility`, qui n'a ni « decals » ni brouillard volumétrique. Les traces et les rayons seront donc de vrais volumes.

## Ce que disent les sources
**Ce qui reste en mémoire**
- Un boss est un examen et une histoire : gestes simples d'abord, puis montée, tournant au milieu, vraie mort à la fin (Game Developer, « Boss Battle Design and Structure »).
- Le décor doit exprimer le boss ou servir ses attaques, sans handicaper le joueur (Game Developer, « 3 Elements »).
- Une épreuve à la fois, des coups qui préviennent, des boss qu'on retourne contre eux-mêmes (conférence d'Itay Keren, GDC 2018, lue en traduction).
- Mr. Freeze (Arkham City) est cité dans plusieurs articles parce qu'il interdit de répéter la même ruse.

**Ce dont les joueurs se plaignent**
- Mourir sans comprendre, coups retardés partout, boss qui se ressemblent tous (eXputer, sur Elden Ring).
- Un ennemi invisible presque tout le combat (Monster Hunter, résumé de TV Tropes).
- Refaire un long trajet après chaque mort (Silksong, PC Gamer).
- Une difficulté qui saute d'un coup et tout à recommencer (A Plague Tale, forum Steam).

**Ajouté ensuite** (pages lues en résumé)
- Sur 418 483 avis Steam de jeux à la Dark Souls, les reproches portent surtout sur l'esquive, la parade, les commandes et les images par seconde (https://www.mdpi.com/2073-431X/14/8/339). Conséquence : dans chaque essai, vérifier d'abord que le dash répond net et que le jeu reste fluide, avant de régler la difficulté.
- Sekiro : chaque coup a une seule réponse claire (https://www.superjumpmagazine.com/the-art-and-science-of-sekiros-combat/). Les tableaux ci-dessous suivent déjà cette idée.
- Piste non retenue pour l'instant : une jauge d'équilibre que la parade remplit. Avec une parade toutes les 7 s au bouclier et 38 s sans, elle favoriserait trop le bouclier. À revoir si ces recharges changent ; Benkei serait le bon boss pour l'essayer.

---

## 1. Garm, le chien de la porte des morts
**Qui.** Le chien-loup au poitrail en sang, lié devant la caverne de Gnipa. Les poèmes annoncent le jour où les fers rompront ; le roi déchu n'a pas attendu.
**En arrivant.** Une gorge gelée, une nuit bleue, six pierres levées. Une chaîne énorme sort de la neige et se tend. Au bout, deux yeux.

**Mécanique centrale.** Il te poursuit au bout de sa chaîne : fais-lui faire le tour des pierres, elle s'enroule, se raccourcit et l'étrangle.
**Pourquoi c'est amusant.** On court avec un monstre aux talons, mais c'est nous qui dessinons le piège. Tout se voit : la chaîne tendue montre où on en est.
**Ce qu'on apprend en mourant.** Fuir tout droit ne sert à rien, la chaîne va partout. Elle est aussi une arme : tendue, elle fauche.

| Attaque | Annonce | Réponse | Faute |
|---|---|---|---|
| Bond | il se ramasse, la neige se tasse sous ses pattes | dash de côté | 25 % |
| Chaîne qui fauche | elle se tend et soulève une ligne de neige | sauter ou dasher au travers | 15 % |
| Morsure (dorée) | gueule ouverte, lumière sur les crocs | parer, il recule de deux pas ; ou s'écarter | 15 % |
| Coups de patte | épaule basse, griffes dans la glace | dash vers son flanc | 15 % |
| Hurlement | la glace de la gorge craque au-dessus de toi | ne pas rester sur place | 15 % |
| Pierre arrachée | étranglé, il tire ; la pierre se fend | sortir de son ombre | 25 % |

**Deux moments.** Aux deux tiers, il a compris : si tu le sèmes, il repart en sens inverse et se déroule ; il faut rester assez près pour qu'il te veuille. Au dernier tiers, ses fers rompent : il est libre, plus rapide, et traîne sa chaîne et l'anneau arraché.
**Ouverture créée par le joueur.** Chaîne enroulée : 6 s étranglé, puis il arrache la pierre. Six pierres pour cinq ouvertures. Une fois libre, son anneau se coince entre les pierres et les souches : il faut l'y faire passer.
**Réutilisé.** Fautes (`punitions.gd`), passage du retour (`passage.gd`), examen des dégâts, roches en relief. **À écrire.** Le calcul de la chaîne : une ligne tendue qui contourne des cercles, vue de dessus. Des maillons physiques seraient instables à cette vitesse.
**Modèle.** Piste la plus avancée : « Gray Wolf (Northwestern Wolf) », Animal Animator, CC-BY, 10 animations, 271 240 triangles à alléger. Vu en vignette seulement, à comparer au draugr. Le « Grimhound » est écarté (bête sans poil). Collier et chaîne à trouver.
**Inspiration.** Gylfaginning et Völuspá ; les chaînes de Fyrus (Zelda) ; Diablos, dont les cornes se coincent dans un pilier (Monster Hunter). Différence avec le Ver géant : ici, c'est le trajet qui compte, pas le choc contre une colonne.

---

## 2. Benkei, le moine aux mille sabres
**Qui.** Un moine guerrier de deux mètres, qui prit leurs sabres à 999 guerriers et attend le millième. Il est mort debout, criblé de flèches, et personne n'osait approcher.
**En arrivant.** Une plaine inondée sous la lune, des centaines de lames plantées. Un homme immobile, de dos. Il se retourne quand tu touches l'eau.

**Mécanique centrale.** Quand son arme casse, il prend la plus proche : tu choisis l'arme contre laquelle tu vas te battre.
**Pourquoi c'est amusant.** Un vrai duel à taille humaine, où se déplacer change l'adversaire. Chacun a l'arme qu'il préfère affronter.
**Ce qu'on apprend en mourant.** Quelle arme on supporte mal, et comment ne plus la lui laisser.

| Attaque | Annonce | Réponse | Faute |
|---|---|---|---|
| Sabre, trois coups | la lame remonte, l'eau se ride à ses pieds | dash au premier, tourner autour de lui | 15 % |
| Lance naginata, grand cercle | il recule un pied, l'eau s'ouvre en arc | entrer contre lui | 15 % |
| Masse, choc au sol | levée à deux mains, l'eau se retire | dash, puis sauter la vague | 25 % |
| Hache lancée | il l'arme derrière l'épaule | dash de côté ; elle coupe les lames sur son passage | 25 % |
| Coup de grâce (doré) | un pas, silence, lumière sur le tranchant | parer : son arme s'ébrèche deux fois plus | 15 % |

**Deux moments.** À la moitié, il prend deux armes, une par main : la paire dépend encore de l'endroit. À 20 %, il plante tout et vient à mains nues chercher ton arme, la millième : court, violent, sans arme à casser.
**Ouverture créée par le joueur.** Ses grands coups et les tiens fauchent les lames plantées. Vide le terrain autour de lui, use son arme (les brèches se voient), et il n'a plus rien à prendre : 8 s désarmé.
**La fin.** Il meurt debout. Rien ne tombe, l'eau redevient lisse, le passage s'ouvre derrière lui.
**Réutilisé.** Corps et gestes du draugr, fautes. **À écrire.** Douze grandes armes qu'il peut prendre ; le reste des lames est un décor en un seul lot (MultiMesh).
**Modèle.** Articulé, à essayer : un corps de 59 646 triangles. Base : « Benkei », MouraMatthew, CC-BY **à relire à la source avant tout dépôt**. Gestes : attente, veille, marche, course, coupe, fauche, garde, touche, mort. Il reste en bronze verdi, exprès : mort debout, il est devenu sa propre statue, et elle s'éveille quand tu touches l'eau. Demandés : mains fermées sur l'arme, masse abattue à deux mains, lame arrachée du sol, hache lancée. Pour sa mort debout : le figer dans `veille` ou `garde`. Vu en images fixes seulement.
**Inspiration.** La légende de Benkei ; le Soul of Cinder (Dark Souls 3), qui change d'arme ; le rythme des duels de Sekiro.

---

## 3. Garlon, le chevalier invisible
**Qui.** Un seigneur qui tuait les chevaliers sans être vu, frère du roi Pellam. Sa mort a entraîné celle du royaume : la Terre Gaste.
**En arrivant.** Une clairière sous la neige, des sapins chargés, aucun bruit. Des empreintes de sabots se creusent toutes seules et viennent vers toi.

**Mécanique centrale.** Tu ne le vois pas, mais la neige le trahit : lis ses traces, et fais-lui tomber un sapin de neige dessus pour le voir.
**Pourquoi c'est amusant.** On a peur d'un sol vide, puis on apprend à le lire. L'annonce de chaque coup est la neige elle-même.
**Ce qu'on apprend en mourant.** Regarder par terre, pas devant soi. Des traces légères : le cheval est seul, lui est ailleurs.

| Attaque | Annonce | Réponse | Faute |
|---|---|---|---|
| Charge | deux lignes de sabots accélèrent vers toi, la neige vole | dash de côté au dernier moment | 25 % |
| Lance baissée (dorée) | en fin de charge, une pointe s'allume dans le vide | parer : il est désarçonné ; ou dash | 15 % |
| Coup à pied | des pas tournent autour de toi, puis s'arrêtent | dash à l'arrêt des pas | 15 % |
| Fausse piste | sabots peu profonds : le cheval court seul | ignorer le cheval, chercher les pas | 15 % |
| Traversée de l'étang | plus de traces sur la glace, seulement son souffle blanc | revenir dans la neige | 15 % |

**Deux moments.** Vers 60 %, son cheval tombe : le combat devient un encerclement à pied. À 30 %, la tempête efface les traces en 2 s, mais il saigne : chaque coup que tu as porté laisse du rouge sur la neige.
**Ouverture créée par le joueur.** Attire sa charge au ras d'un sapin, ou frappe le tronc quand il passe : la neige l'ensevelit, on voit enfin sa forme, 7 s. Six sapins.
**Contre le défaut connu.** Il n'est jamais illisible : toujours une trace, un souffle ou du sang, et visible environ un tiers du temps.
**Réutilisé.** Fautes, flocons et poussière. **À écrire.** Des empreintes en creux, en un seul lot, qui s'effacent.
**Modèle.** Prêt à essayer. En selle : 53 067 triangles (attente, galop, charge lance baissée, cabré), caparaçon déchiré et chanfrein. À pied : 12 608 triangles (attente, veille, marche, course, coupe, fauche, pique, touche, mort, relève, et six gestes assis). Désarçonné : `Assis_Desarconne`, à couper avant la fin, puis `releve`. Bases : « Strong Knight », DJMaesen, et « White Horse », BlueMesh, CC-BY annoncé, **à relire à la source avant tout dépôt**. Vu en images fixes seulement. L'encolure se plie mal à la mort du cheval : le faire disparaître dans la neige soulevée.
**Inspiration.** Malory, Le Morte d'Arthur, livre II ; Chameleos (Monster Hunter), en corrigeant ce que les joueurs lui reprochent.

---

## 4. Naneferkaptah, le prince au Livre
**Qui.** Un prince qui vola le livre de magie de Thot et le paya de sa vie et de sa famille. Dans son tombeau, il le garde encore et le joue contre les voleurs.
**En arrivant.** Une salle de colonnes à moitié ensablée. Au centre, un livre ouvert jette un rayon qui tourne lentement, comme un phare. Une ombre passe de colonne en colonne.

**Mécanique centrale.** On ne peut le blesser que dans la lumière du Livre : cours avec elle et force-le à y entrer.
**Pourquoi c'est amusant.** On ne reste jamais en place, le combat a la forme d'une ronde. Lui veut l'ombre, toi la lumière.
**Ce qu'on apprend en mourant.** Dans le noir il te touche et toi non. Se tenir au bord du rayon l'oblige à en sortir pour frapper.

| Attaque | Annonce | Réponse | Faute |
|---|---|---|---|
| Coup de damier | il lève la table de jeu, la dalle devient sable | dash ; sinon tu es enfoncé jusqu'aux jambes, 2 s | 25 % |
| Main d'ombre | l'ombre d'une colonne s'allonge et se soulève | rejoindre la lumière | 15 % |
| Pions jetés (dorés) | sept points d'or s'alignent devant lui | parer ou passer derrière une colonne | 15 % |
| Souffle de sable | le sable coule du plafond et voile le rayon | sortir du nuage | 15 % |

**Deux moments.** À la moitié, il prend le Livre : comme dans le conte, la lumière marche devant lui et l'obscurité derrière. Il faut le combattre de face. À 20 %, il ferme le Livre par instants : 2 s de noir, seuls les pions brillent.
**Ouverture créée par le joueur.** Son damier brise les colonnes : place-toi devant elles, et il perd ses abris. Pris en pleine lumière sans ombre proche, il est figé 6 s.
**Réutilisé.** Fautes, colonnes cassables. **À écrire.** Un rayon en volume et un test « dans la lumière ou non » (un simple angle et un lancer de rayon).
**Modèle.** À faire à partir d'un corps desséché. Les modèles de momies trouvés sont écartés : origine douteuse pour les uns, restes humains scannés pour les autres. Voiles et bijoux à ajouter.
**Inspiration.** Le conte de Setné, lu sur attalus.org : le livre qui éclaire, les trois parties perdues, l'adversaire enfoncé dans le sol. Les spectres du Witcher 3, qui ne prennent corps que dans un cercle.

---

## 5. Talos, le gardien de bronze
**Qui.** Un géant de bronze qui faisait trois fois par jour le tour de la Crète et lançait des rochers aux navires. Une seule veine, fermée au talon par un clou.
**En arrivant.** Un parvis au bord de la mer. Ce qu'on prenait pour deux colonnes, ce sont ses jambes. Environ 11 m.

**Mécanique centrale.** Son talon se découvre quand il lève l'autre pied pour t'écraser : reste dessous.
**Pourquoi c'est amusant.** L'instinct dit de fuir, la victoire demande de rester. Le danger et l'ouverture sont le même geste.
**Ce qu'on apprend en mourant.** Loin de lui, ce sont les rochers, et on ne gagne rien.

| Attaque | Annonce | Réponse | Faute |
|---|---|---|---|
| Écrasement | le pied monte, la poussière tombe de la semelle | dash vers l'autre pied, frapper le clou | 25 % |
| Balayage du pied (doré) | la jambe recule, lumière au tibia | parer : il perd l'équilibre ; ou sauter | 15 % |
| Rocher | loin de lui, il arrache un bloc | dash de côté, revenir | 25 % |
| Métal brûlant | le bronze rougit depuis les pieds, le sol fume | sortir en 2,5 s, revenir quand il noircit | 25 % |
| Main qui ramasse | il se penche, son ombre s'étale | passer entre ses jambes | 15 % |

**Deux moments.** Aux deux tiers, il reprend sa ronde en courant : il faut couper sa route pour rester sous lui. Au dernier tiers, une jambe s'est vidée : il traîne, tombe à genoux et se bat avec les mains.
**Ouverture créée par le joueur.** Chaque coup au talon fait sortir le clou d'un cran. Au troisième, il tombe sur un genou, 8 s.
**Réutilisé.** Rochers, secousses, fautes. **À écrire.** Une marche de géant dont les pieds se posent vraiment.
**Modèle.** Rien trouvé. Piste : un corps réaliste et un vrai bronze verdi, d'après des statues de musée.
**Inspiration.** Apollodore et Apollonios (page Talos de Wikipédia) ; la taille et l'armure à faire céder de Gaius (Shadow of the Colossus).

---

## 6. Humbaba, le gardien des cèdres
**Qui.** Le géant chargé de garder la forêt de cèdres, vêtu de terreurs. Il défend les arbres, et c'est lui qui va les détruire en te poursuivant.
**En arrivant.** Des cèdres hauts comme des tours, une odeur de résine, des oiseaux. Puis ils se taisent.

**Mécanique centrale.** Ses terreurs vivent dans ses cèdres : mets-toi devant celui que tu veux voir tomber, il l'abat en te visant et perd l'attaque.
**Pourquoi c'est amusant.** On choisit l'ordre, donc son combat. Deux joueurs ne se battront pas de la même façon.
**Ce qu'on apprend en mourant.** Quelle terreur retirer d'abord : chaque arbre tombé rend les autres attaques un peu plus rapides.

| Attaque | Annonce | Réponse | Faute |
|---|---|---|---|
| Charge (toujours là) | il gratte le sol, les racines tremblent | dash ; derrière toi, l'arbre tombe | 25 % |
| Bouche de feu (cèdre de braise) | sa gorge s'éclaire, les aiguilles roussissent | passer dans son dos | 25 % |
| Voix du Déluge (cèdre ruisselant, dorée) | il inspire, les feuilles partent vers lui | parer, ou s'abriter derrière un tronc | 15 % |
| Souffle de mort (cèdre gris) | une brume rampe au ras du sol | monter sur une souche | 15 % |
| Racines (cèdre noueux) | la terre se bombe en lignes | quitter la ligne | 15 % |

**Deux moments.** Au deuxième arbre tombé, la lumière entre dans la forêt et il devient fou de rage. Au quatrième, sans terreurs, il n'est plus qu'un vieux géant : duel court et nu, puis il demande grâce, comme dans le récit.
**Ouverture créée par le joueur.** Ses cornes restent prises dans le tronc : 6 s. Le tronc couché sert ensuite d'abri.
**Simplifié.** Le texte dit sept terreurs. Quatre suffisent pour deux minutes.
**Réutilisé.** Arbres abattus, fautes. **À écrire.** La chute orientée d'un très grand arbre.
**Modèle.** Rien de tout fait. Une première silhouette est en fabrication : 5,5 m, masque d'argile enroulé, cornes de taureau, peau d'écorce. Pas encore vue.
**Inspiration.** Les récits de Gilgamesh ; Mégaera (World of Warcraft), dont chaque tête perdue renforce les autres.

---

## 7. Popiel, le roi dévoré par les rats
**Qui.** Un roi qui empoisonna ses oncles et jeta leurs corps au lac. Les rats sortis des cadavres l'ont mangé dans sa tour ; depuis, ils portent sa couronne.
**En arrivant.** La salle haute d'une tour, un lac noir, quatre braseros. Le sol bouge.

**Mécanique centrale.** La marée de rats prend la forme du coup qu'elle va porter ; quand elle frappe, le roi qu'elle cachait est nu.
**Pourquoi c'est amusant.** L'annonce est un spectacle : une vague, une lance, un poing. Plus le coup est gros, plus le roi est à découvert.
**Ce qu'on apprend en mourant.** Reculer laisse la marée revenir sur lui. Il faut traverser le coup.

| Attaque | Annonce | Réponse | Faute |
|---|---|---|---|
| Vague | la marée se dresse en mur | dash au travers, dans le creux | 25 % |
| Lance | elle s'étire en pointe | dash de côté, puis courir au roi | 15 % |
| Poing (doré) | un poing se ferme, or sur les phalanges | parer : les rats se dispersent ; ou s'écarter | 15 % |
| Grouillement | le sol se couvre, sauf autour du feu | rejoindre un brasero | 15 % |

**Deux moments.** À 60 %, le plancher rongé cède : on tombe d'un étage, avec d'autres braseros. À 25 %, toute la marée devient lui : un roi de rats de six mètres.
**Ouverture créée par le joueur.** Renverse un brasero entre lui et ses rats : l'huile en feu les sépare, 6 s. Quatre braseros par étage.
**La fin.** Les rats cessent d'obéir et le mangent une seconde fois.
**Réutilisé.** Feu au sol, fautes. **À écrire.** Une foule en un seul lot : 400 rats de 150 triangles au départ, images par seconde à mesurer.
**Modèle.** « Rat Multi Animations (Textured) », Kim.David.Hauser, CC-BY, 4 108 triangles, 12 animations, crédible sur vignette. Roi : un mort couronné, à monter.
**Inspiration.** La légende de Popiel ; Vitalis (A Plague Tale), ses tourbillons et ses piliers de rats.
**En réserve pour ce monde.** L'immortel dont la mort est cachée dans un œuf : belle idée, mais briser un œuf est déjà le combat du Phénix.

---

## 8. Le Passeur du Bag-Noz
**Qui.** Le barreur du bateau de nuit, qui emporte les noyés le long des côtes bretonnes. On dit qu'il chasse les curieux d'un coup de barre.
**En arrivant.** Un pont de navire dans la tempête, des charges mal arrimées. Il lâche la barre, et tout le bateau s'incline vers lui.

**Mécanique centrale.** Le pont penche du côté du Passeur : détache une charge quand il est en bas, elle roule sur lui.
**Pourquoi c'est amusant.** Le poids du boss fait tout bouger. On cherche sans cesse le haut de la pente.
**Ce qu'on apprend en mourant.** Une charge détachée trop tôt roule aussi sur toi.

| Attaque | Annonce | Réponse | Faute |
|---|---|---|---|
| Coup de barre (doré) | il l'arme derrière lui, l'eau en coule | parer, ou passer derrière le mât | 15 % |
| Saut d'un bord à l'autre | il fléchit, les cordages se tendent | remonter la pente avant la bascule | 15 % |
| Ancre lancée | la chaîne racle le bois | dash ; l'ancre coupe des amarres | 25 % |
| Lame de travers | l'horizon monte derrière le bastingage | gagner le bord haut ou s'abriter | 25 % |
| Mains des noyés | des doigts passent entre les planches | ne pas rester sur place | 15 % |

**Deux moments.** À 60 %, le mât tombe et devient la plus grosse charge du pont. À 30 %, le bateau prend l'eau et garde une pente : il reste moins de place en haut.
**Ouverture créée par le joueur.** La charge qui le percute : 6 s cloué au bastingage. Six charges et le mât.
**Réutilisé.** Îlots qui penchent sous le poids, chute rattrapée, fautes. **À écrire.** Des charges guidées par la pente. Pente de 12° au plus, caméra droite contre le mal de mer ; le joueur qui court ne glisse pas.
**Modèle.** Rien trouvé. Un draugr noyé et agrandi, en manteau, est la piste la plus courte. Navire à trouver.
**Inspiration.** La légende du bag-noz ; Iggy (Super Mario World), qu'on fait glisser sur une plateforme qui bascule.

---

## Classement : les trois à essayer d'abord
1. **Garm.** La mécanique se comprend en une course, elle s'essaie avec six cylindres et une chaîne, et un loup animé est déjà repéré. Son monde se construit en premier.
2. **Benkei.** L'opposé de Garm : un homme, un duel, de la technique. Son modèle est articulé, il lui manque quatre gestes.
3. **Garlon.** Le plus surprenant. L'annonce est de la matière en relief, et l'allure du modèle compte peu.

Ensuite : Naneferkaptah (belle idée, corps à préparer), Talos, Humbaba et Popiel (modèle ou foule à résoudre), le Passeur (le plus risqué techniquement).

**À surveiller.** Garm, Naneferkaptah et Humbaba demandent tous de placer le boss. Ne pas les faire à la suite.

## En réserve
Arachné (couper le fil qui la porte ; araignée géante, à demander avant), l'Hydre (ses têtes se mordent entre elles), le Premier Empereur (il passe d'une statue à l'autre, on brise d'avance celles qu'il voudrait).

## Questions ouvertes
1. Après une mort, le portail reste-t-il ouvert au même endroit ? Conseil : oui, refaire le trajet est ce que les joueurs détestent le plus.
2. Humbaba demande grâce : on peut l'épargner, ou non ?

## Sources
**Pages lues** (en entier ou en partie, à travers un outil qui les résume) :
- https://www.gamedeveloper.com/design/boss-battle-design-and-structure
- https://www.gamedeveloper.com/design/3-elements-that-every-great-boss-fight-needs
- https://www.gamedeveloper.com/design/breaking-down-my-favorite-boss-fights-of-all-time
- https://www.gcores.com/articles/103804 (conférence d'Itay Keren, traduite)
- https://exputer.com/features/fromsoftware-boss-design/
- https://www.gamewatcher.com/a-plague-tale-innocence-vitalis-final-boss-fight
- https://www.attalus.org/egypt/setne.html
- Wikipédia (en anglais) : Garmr, Benkei, Popiel, Humbaba, Talos

**Vu seulement dans des résumés de recherche** : Fyrus, Diablos, Chameleos, Witcher 3, Gaius, Mégaera, Iggy, Garlon chez Malory, le bag-noz, les duels de Sekiro, les plaintes sur Silksong et A Plague Tale.
**Cherché sans rien trouver de solide** : God of War et Lies of P (surtout des guides et des avis isolés), les préférences des créateurs de World of Warcraft, un boss en essaim dans NieR.
