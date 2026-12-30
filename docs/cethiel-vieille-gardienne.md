# Cethiel, vieille gardienne : fiche (30/12)

**Nouvelle direction (30/12, soir) : la même dragonne, en mieux.** La base « Four Legged Predator » et les autres bêtes sont abandonnées (leurs scripts restent dans `outils/dragons/gardienne/`, pour mémoire). On repart de la forme exacte de Cethiel resculpté (`outils/dragons/sculpture/cethiel.py`, qui reste tel quel) dans une copie, `cethiel_hd.py`.

Ce qui ne change pas : quatre pattes, pas d'ailes, long cou en S, tête fine, crête de cornes ivoire, défenses, ses dents (toutes, aussi longues), peau gris-violet, plaques ocre de la gorge et du ventre, pointes bleu acier, dentelure du dos, queue lourde, ses couleurs ; le squelette, les dix gestes et les mesures de combat.

Ce qui est refait (choix provisoires, à régler à l'œil) :
1. **Forme nue** : museau plus court d'un quart (devant l'œil seulement), une seule masse de poitrail, vrais muscles (épaule, biceps, triceps, avant-bras, cuisse, mollet), coudes et jarrets marqués, doigts en phalanges avec coussinets, chaque pointe et chaque corne sort d'un bourrelet de peau.
2. **Tête** : lèvres qui couvrent la racine des dents, paupière du haut lourde, œil fendu et brillant, une grande corne ébréchée.
3. **Relief** : écailles en tuiles qui se chevauchent, basses devant et relevées vers leur bord libre, tournées vers la queue sur le corps, vers la nuque sur la tête, vers les doigts sur les pattes ; grandes sur le dos, petites vers le ventre, aux paupières, aux lèvres et aux articulations ; plis de peau aux coudes, poignets, genoux, jarrets, aisselles et à l'aine (pas sur l'os) ; plaques d'os grêlées dans un bourrelet de peau ; cicatrices refermées en bourrelet.
4. **Couleur** : les mêmes teintes, bord des écailles usé plus clair, grandes zones un peu plus violettes ou plus chaudes, cicatrices moins rouges.
5. **Jeu** : relief et matières cuits sur 40 000 triangles de peau, **par morceaux** (tête, cou, corps, pattes, queue : un Blender à la fois, chaque morceau enregistré), `sh outils/dragons/sculpture/cuire_par_morceaux.sh cethiel_hd .011 <dossier>`, puis `outils/dragons/resculpter.py <glb> assets/dragons/cethiel/boss_hd.glb`. Scène `scenes/boss_dragon_hd.tscn`, système `cethiel_hd` éteint partout (il passe devant `cethiel_resculpte` une fois allumé), test `test_cethiel_hd`, photos au lac jour et nuit côte à côte : `outils/dragons/cethiel_hd_photos.gd`. Chez Aldric, la ligne « Cethiel HD (à juger) » la pose en vraie 3D.

Direction décidée : dragon très ancien, écailles grises, cicatrices, corne cassée, un peu de mousse, lourde et triste. **Sans ailes.**
À corriger : la tête (trop longue, trop crocodile, dents du haut mal posées), la peau et les couleurs (trop lisses, pas assez de contraste), les mouvements. Rien de dessin animé.
« Fait » = lu dans la source citée. « Résumé seulement » = vu dans le résumé du moteur de recherche, page non ouverte. « Choix » = notre idée, à changer librement.

**Base choisie (30/12, 18 h 15)** : « Four Legged Predator » de timsblends, CC-BY 4.0, https://sketchfab.com/3d-models/7f68f9daa698433299092bfecaae4e9e (licence et NoAI contrôlés). Premier jet : `outils/dragons/gardienne/`.
Bases de comparaison permises : tricératops de JohnHaverkamp (CC-BY 4.0), rhinocéros blanc « Model 56A » de DigitalLife3D (CC-BY-NC 4.0, non commercial, liste à part des crédits). Le dimétrodon de JazzVincent est écarté (fait d'après un jouet du commerce).

## Dix règles

1. **Tête** : courte, haute, large à l'arrière. Longueur au plus 1,3 fois la hauteur ; museau (de l'œil au nez) au plus la moitié de la tête ; bout du museau carré. (faits 1, 2, 3 ; les nombres sont notre choix)
2. **Dents** : gueule fermée, aucune dent visible, une lèvre d'écailles les couvre. Gueule ouverte, elles sortent de la gencive. Trois ou quatre sont cassées ou absentes. (faits 4, 5)
3. **Yeux** : petits, enfoncés sous une arcade d'os, tempes creusées. Un œil voilé par une cicatrice. Pas de lueur au repos, une braise au fond de l'œil avant le feu. (faits 6, 7)
4. **Écailles** : trois tailles au moins. Minuscules et ridées autour de la gueule, des yeux et aux plis ; moyennes sur les flancs ; plaques d'os en rangs sur le dos. Sur la tête, des craquelures irrégulières, différentes à gauche et à droite. (faits 8 à 11)
5. **Couleurs** : gris pierre, dos sombre, ventre au moins deux fois plus clair. Chaque écaille a sa teinte et son brillant. Peau neuve plus colorée là où une écaille est tombée. Mousse seulement sur le dessus : dos, nuque, plaques. (faits 12 à 14)
6. **Poids** : pattes droites sous le corps, comme des piliers, l'avant porte plus que l'arrière. Dos raide, qui ne serpente pas. (faits 15, 16)
7. **Marche** : arrière gauche, avant gauche, arrière droite, avant droite ; jamais toutes les pattes en l'air. Un cycle complet dure au moins 1,4 s (0,78 s aujourd'hui, voir « Mouvements »). Hanches et épaules montent en décalé, la tête suit en retard, la queue en dernier. (faits 15, 17, 18)
8. **Repos** : respiration lente et visible, 5 à 6 s par souffle. Tête basse, parfois posée, tournée vers le lac. (choix)
9. **Attaque** : longue préparation lourde, coup rapide, longue récupération. La tête ne part jamais d'un coup sec. Le feu monte d'abord dans le poitrail et la gorge, puis sort. (faits 7, 19, 20)
10. **Souffrance** : elle ne sursaute pas, elle plie : une épaule cède, la tête tombe, elle se reprend. Vers la fin, elle boite d'une patte avant. Elle meurt en se couchant. (choix)

## Faits et liens

1. Carnotaurus a la tête la plus courte et la plus haute des grands carnivores : 59,6 cm pour un animal de 7,5 à 8 m. L'œil est en haut du crâne, un peu tourné vers l'avant. https://en.wikipedia.org/wiki/Carnotaurus
2. La tête de l'ankylosaure est plus large que longue : 64,5 cm de long, 74,5 cm de large. https://en.wikipedia.org/wiki/Ankylosaurus
3. La tête du dragon de Klagenfurt (Autriche, fin du XVIe siècle) a été sculptée d'après un crâne de rhinocéros laineux (résumé seulement). https://www.amnh.org/exhibitions/mythic-creatures/dragons/natural-history-of-dragons
4. Les grands dinosaures carnivores avaient sans doute des lèvres d'écailles sur les dents. Les dents toujours visibles, c'est le crocodile. https://www.nhm.ac.uk/discover/news/2023/march/dinosaurs-may-have-had-scaly-lips-protect-teeth-from-damage.html
5. Chez le dragon de Komodo, la gencive couvre presque toutes les dents. https://en.wikipedia.org/wiki/Komodo_dragon
6. Une éléphante de plus de 50 ans a les tempes creusées au-dessus des yeux (résumé seulement). https://blog.londolozi.com/2017/07/18/how-old-is-that-elephant/
7. Smaug : un œil naturel qui s'embrase avec la colère ; un grand feu ne s'allume pas d'un coup, il monte dans le corps. https://www.awn.com/vfxworld/weta-breathes-fire-menacing-dragon-hobbit
8. Carnotaurus : petites écailles de 5 à 12 mm, grosses bosses de 4 à 5 cm tous les 8 à 10 cm. Même lien que 1. Une étude de 2021 donne des bosses de 20 à 65 mm, réparties au hasard (résumé seulement) : https://ri.conicet.gov.ar/handle/11336/148293
9. Tyrannosaure : écailles de 1 mm au plus sur le cou, le bassin et la queue (résumé seulement). De petites écailles font paraître la bête grande (notre avis). https://rune.une.edu.au/web/handle/1959.11/21472
10. Ankylosaure : plaques d'os de 1 à 35,5 cm, en rangs séparés par des plis, petits os entre les grands. Même lien que 2.
11. Les écailles de la tête du crocodile sont des craquelures, sans symétrie (résumé seulement). https://genev.unige.ch/publication/2500 Chez le Komodo, les petits os sous la peau s'étendent avec l'âge (même lien que 5).
12. Borealopelta, dinosaure cuirassé : brun-roux, dos plus sombre que le ventre ; discuté par d'autres chercheurs (résumé seulement). https://www.nationalgeographic.com/science/article/nodosaur-dinosaur-fossil-study-borealopelta-coloration-science
13. Smaug : près d'un million d'écailles, chacune avec sa couleur et son brillant ; des lambeaux de peau morte prêts à se détacher, la peau neuve plus colorée ; peau lâche autour du museau et des yeux ; cicatrices sur la face. https://www.cgw.com/Publications/CGW/2014/Volume-37-Issue-1-Jan-Feb-2014-/The-Hobbit-Habit.aspx
14. La tortue alligator reste si immobile que des algues poussent sur sa carapace (résumé seulement). La mousse raconte une gardienne qui ne bouge plus. https://nationalzoo.si.edu/animals/alligator-snapping-turtle
15. Éléphant : pattes presque verticales, 60 % du poids sur l'avant, dos peu souple, ni trot ni galop, toujours un pied au sol. https://en.wikipedia.org/wiki/Elephant
16. Rhinocéros blanc : bosse sur la nuque, tête basse pour menacer, 48 à 50 km/h en charge. https://en.wikipedia.org/wiki/White_rhinoceros
17. Ordre des pattes au pas ; tête, hanches et poitrail rebondissent en décalé ; la queue s'anime en dernier. https://www.gamedeveloper.com/art/animating-four-legged-beasts
18. Éléphants mesurés de 0,4 à 6,8 m/s ; à une même vitesse, les plus grands font des pas moins fréquents (résumé seulement). https://cob.silverchair.com/jeb/article/209/19/3812/16362/The-locomotor-kinematics-of-Asian-and-African
19. Smaug : sa tête doit bouger lentement, sinon l'illusion se casse. Même lien que 13.
20. Un geste lourd demande plus de préparation, des appuis larges et un effort lent (résumé seulement). https://www.animationmentor.com/?p=45178

**Glaurung**, le Père des dragons de Tolkien : quatre pattes, aucune aile ; il domine par l'esprit autant que par le feu. https://en.wikipedia.org/wiki/Dragons_in_Middle-earth
**Monster Hunter** : l'équipe part de la vie des vrais animaux, et la couleur vient du lieu où vit la bête (résumé seulement). https://gamebanshee.com/k4ak6 Pour nous : la pierre et la mousse du lac.

## Mouvements

**Le défaut mesuré.** Le geste de marche dure 1,62 s et avance de 2,4 m par seconde ; or elle marche à 5 m/s, donc le jeu le passe 2,08 fois trop vite : 0,78 s par cycle, pour une bête d'environ 17 m de long. Remède sans la ralentir : un pas plus long, environ 7 m par cycle, soit 1,4 s, puis régler `pas_marche_m_s` sur le nouveau geste. La charge a le même défaut à vérifier (cycle de 0,54 s).
La marche d'origine du prédateur dure 1,17 s, sur place, la queue fouette beaucoup : à alourdir.

**D'où prendre les gestes.** Aucun geste ne se pose tel quel : il faut les transposer sur les os de Cethiel, puis les alourdir.
- **Mesh2Motion, dragon** (CC0) : attaque, mort, souffle de feu, blessé, attente, rugissement, marche. https://github.com/Mesh2Motion/mesh2motion-assets
- **0 A.D., éléphants** (CC-BY-SA 3.0, Wildfire Games) : marche 3,33 s, course 0,83 s, mort 1,67 s, quatre attaques, trois attentes. https://github.com/0ad/0ad dossier `binaries/data/mods/public/art/animation/quadraped`.
- **Le prédateur lui-même** : attente, marche, course, attaque, attaque puissante, rugissement, sommeil.

| Geste du jeu | Point de départ | À fabriquer |
|---|---|---|
| Tape du pied | attaque de l'éléphant 0 A.D. | la patte levée haut, le poids qui passe sur l'autre épaule, l'onde dans le ventre |
| Souffle de feu | souffle du dragon Mesh2Motion | le grand recul de tête (3 s), la gorge qui gonfle, la lueur qui monte du poitrail |
| Balancement puis charge | course de l'éléphant 0 A.D. | le balancement de tête (3 s), la tête qui descend, le freinage et l'essoufflement |
| Météores | rugissement du prédateur ou de Mesh2Motion | la gueule tenue vers le ciel, en boucle, pattes avant écartées |
| Repos | attentes de l'éléphant, sommeil du prédateur | respiration lente, tête posée, regard vers le lac |
| Souffrance | « blessé » Mesh2Motion | l'épaule qui cède, la boiterie de fin de combat |
| Mort | mort de l'éléphant | se coucher lentement, 4 s au moins |
