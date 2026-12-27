# Butin, équipement, marchands, réputation

Version simple, faite pour être testée vite. **Tous ces choix sont provisoires** : le game
designer tranche dans les issues #9, #10, #12, #62 et #65.

## À construire maintenant

### Étape 1 : sauvegarde et objets
- Sauvegarde automatique : au lancement (lecture), chaque minute, à la mort, à chaque
  niveau, en quittant. Après un butin, un achat ou une quête : `demander_sauvegarde()`.
- Une douzaine de vrais objets : épée, hache, dague, arbalète, bâton, deux boucliers,
  casque, cuirasse, potion de vie, potion de mana, pièces.

### Étape 2 : butin et sac
- Clic droit sur le corps d'un squelette : on prend son objet (un seul, au hasard) :
  son arme ou son bouclier, une armure, une potion ou une bourse de pièces.
- Raretés :

| Rareté | Chance | Force (dégâts, armure) |
|---|---:|---:|
| Commun | 60 % | +0 % |
| Peu commun | 28 % | +25 % |
| Rare | 10 % | +60 % |
| Épique | 2 % | +120 % |

- Carte d'essai seulement : ce qu'on trouve a aussi un niveau (+10 % de force par niveau),
  toujours assez haut pour battre ce qu'on a (système `butin_a_niveau`).
- Carte d'essai seulement : seize emplacements d'équipement au lieu de quatre (système
  `equipement_16`). Tant qu'un emplacement est vide, une protection trouvée est pour lui.
- Sac de 24 cases ; les potions s'empilent par 20.
- Clic droit dans le sac : équiper ou boire.
- L'arme et le bouclier se voient sur le chevalier.

### Étape 3 : marchand et réputation
Choix de l'utilisateur, en essai ; à revoir avec #68.

- **Un** marchand dans le château, qui achète et vend de tout.
- Réputation de 0 à 10, +1 par quête rendue (pour l'instant la même quête, répétée).
- Le stock se renouvelle à chaque quête rendue.
- La part d'objets « peu commun » chez le marchand augmente de 10 % par palier.

## Mort
Mourir ne fait rien perdre. (#68 prévoit qu'elle termine la partie : à revoir, rien n'est codé.)

## Sauvegarde
Le fichier sépare la partie en cours (`partie`) de ce qui reste d'une partie à l'autre
(`compte` : le coffre personnel, #244).

## Plus tard
Quatre marchands spécialisés (forgeron, armurier, alchimiste, enchanteur), offre spéciale,
flèches de comparaison, casque et cape visibles, environ 40 objets, suite de quêtes.
