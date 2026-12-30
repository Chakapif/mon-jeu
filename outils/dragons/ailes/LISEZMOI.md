# Cethiel à partir d'un dragon ailé

Piste : prendre un dragon réaliste à quatre pattes et ailes, lui retirer les ailes, refermer les épaules, le poser sur
le squelette de Cethiel et lui donner sa peau, sa crête, ses défenses et ses pointes. Travail en cours.

## Les bases (banque du serveur, licence CC-BY 4.0, auteurs cités dans `SOURCES.md`)

| | Base | Ce qu'elle donne | Ce qui coince |
|---|---|---|---|
| A | Ferocious Fire-Breathing Dragon with Wings | tête et pattes fortes | cou court, ailes immenses |
| B | Dark Evil Dragon with Ripped Leather Wings | pose debout proche, pattes articulées | cou très court : x30 pour le cou de Cethiel |
| C | dragon 3d model | long cou en S, rangs d'écailles de plusieurs tailles, plaques de gorge, épines enracinées | ailes repliées le long des flancs, tête tournée |

Les trois sont faites avec un outil de génération (le nom des matières le dit) : pas de NoAI, aucun logo ni texte dans
les images. Choix provisoire : **C**, la seule dont le cou a la longueur de celui de Cethiel. B a été menée jusqu'à la
pose sur le squelette (voir plus bas) : son cou étiré ne tient pas.

## La chaîne

Tout se lance avec le Python qui a `bpy` (Blender en module), depuis n'importe quel dossier, sur des copies dans `/tmp`.

1. `comparer.py` : la base et Cethiel côte à côte, même échelle, mêmes vues.
2. `ortho.py` : vues quadrillées pour écrire la règle des ailes et relever les repères des os.
3. `sans_ailes.py` : efface les faces des ailes (règle `AILE`).
4. `boucher.py` : soude, jette les miettes, bouche en bombé les trous des épaules.
5. `voiles.py` : retire les restes de membrane minces.
6. `os_cethiel.py` puis `conformer.py` : pose la bête sur les os de Cethiel ; ses poids servent à la peau du jeu.
7. À venir : maillage léger, cuisson couleur/relief/matière, couleurs de Cethiel, crête, défenses, pointes, puis
   greffe sur `boss.glb` (os et dix gestes) comme le fait `../resculpter.py`, dans un fichier à part.

`solide.py` et `lisser_dos.py` : première piste (fermer par voxels), trop molle sur ces maillages ; gardés pour mémoire.

Règle des ailes de C (repère du modèle : x avant, y gauche, z haut) :

    AILE="((np.abs(Y) > 0.175) | (np.abs(Y) > 0.11) & (Z > -0.03) & (X > 0.1) & (X < 0.4)
          | (np.abs(Y) > 0.095) & (Z > -0.09) & (X > 0.22) & (X < 0.36))
          & ~((X > 0.3) & (Z > 0.12)) & ~((Z < -0.25) & (np.abs(Y) < 0.19))"
    ZONE="lambda c: c.z > -0.2 and 0.1 < c.x < 0.42"          # boucher.py
    ZONE="lambda c: abs(c.y) > 0.055 and 0.08 < c.x < 0.42 and c.z > -0.22"   # voiles.py
