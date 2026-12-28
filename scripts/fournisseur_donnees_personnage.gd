class_name FournisseurDonneesPersonnage
extends RefCounted
## =========================================================================
## fournisseur_donnees_personnage.gd — POINT DE RACCORD entre le HUD et le
##                                      futur modèle de données du personnage
## =========================================================================
## Un autre agent construit en ce moment le modèle réel du personnage
## (identité, statistiques vitales, inventaire, équipement, sorts, quêtes,
## sauvegarde...). Ce fichier NE DOIT PAS être modifié par l'agent HUD : il
## se contente de décrire le contrat que le HUD attend, pour ne pas avoir à
## deviner l'API réelle à l'avance.
##
## Quand le vrai modèle existe, deux façons de le brancher :
##   1) Créer une classe qui `extends FournisseurDonneesPersonnage` et qui
##      redéfinit les 6 méthodes ci-dessous avec les vraies données.
##   2) Ou, puisque GDScript fait du duck-typing, n'importe quel objet qui
##      offre les mêmes 6 méthodes (mêmes noms, mêmes types de retour)
##      convient, même sans hériter de cette classe.
## Puis, une seule ligne suffit pour brancher le HUD dessus :
##
##     hud.definir_fournisseur_donnees(MonVraiFournisseur.new())
##
## -- Les 6 domaines ---------------------------------------------------------
##
## 1) obtenir_identite() -> Dictionary
##      { "nom": String, "niveau": int }
##      Utilisé par le panneau Profil (nom + niveau affichés en en-tête).
##
## 2) obtenir_stats_vitales() -> Dictionary
##      { "pv_courants": int, "pv_max": int,
##        "mana_courante": int, "mana_max": int }
##      Instantané en LECTURE SEULE. Les deux barres en haut à gauche du HUD,
##      elles, ne passent PAS par ici : elles s'abonnent en direct aux
##      signaux de StatsVitales (scripts/stats_vitales.gd), qui est la
##      source de vérité réactive. Cette méthode sert au panneau Profil, qui
##      veut juste lire un instantané cohérent avec l'identité et
##      l'équipement au moment où il s'ouvre. Quand le vrai modèle existera,
##      le plus simple sera de le faire lire ces nombres sur le MÊME
##      StatsVitales que celui branché au HUD (voir hud.definir_stats_vitales) :
##      les deux affichages seront alors automatiquement synchronisés.
##
## 3) obtenir_inventaire() -> Array[Dictionary]
##      [ { "nom": String, "quantite": int, "icone": String }, ... ]
##      "icone" est un chemin res:// ; absent ou vide, le sac affiche le nom.
##
## 4) obtenir_equipement() -> Dictionary
##      { "arme": String, "bouclier": String, "casque": String, "torse": String }
##      Chaîne vide ("") = emplacement vide. Le HUD affiche "(vide)" à la place.
##
## 5) obtenir_sorts() -> Array[Dictionary]
##      Jusqu'à 4 entrées, une par emplacement de la barre de sorts :
##      [ { "nom": String, "cout_mana": int,
##          "temps_recharge": float, "temps_recharge_restant": float }, ... ]
##      Emplacement vide = dictionnaire vide ({}) à cet index (ou index absent
##      si la liste est plus courte que 4).
##
## 6) obtenir_quetes() -> Array[Dictionary]
##      [ { "titre": String, "etat": String }, ... ]
##      "etat" est une chaîne libre pour l'instant (ex. "en cours",
##      "terminée", "échouée").
##
## Facultatif : obtenir_totaux() -> Dictionary, une ligne de plus dans le Profil
##      { "facteur_degats": float, "bonus_degats": int,
##        "armure": int, "reduction": float (0 à 1),
##        "caracteristiques": [{"nom", "valeur", "detail"}] (facultatif : à la
##        place de la ligne des dégâts et de l'armure) }
##
## Les implémentations ci-dessous ne font qu'affirmer le contrat : elles
## signalent une erreur si on les appelle telles quelles (pour repérer vite
## un oubli d'implémentation), plutôt que de renvoyer silencieusement du vide.

## Le fournisseur émet ces signaux quand les données changent ; le HUD relit
## alors ce qui est affiché. Un fournisseur aux données fixes n'émet rien.
## (Le sac et le journal sont raccordés ailleurs : butin_joueur.gd et main.gd.)
signal profil_change
signal sorts_change
## La barre d'objets : son contenu ou les quantités du sac.
signal barre_change

func obtenir_identite() -> Dictionary:
	push_error("FournisseurDonneesPersonnage.obtenir_identite() non implémenté")
	return {}

func obtenir_stats_vitales() -> Dictionary:
	push_error("FournisseurDonneesPersonnage.obtenir_stats_vitales() non implémenté")
	return {}

func obtenir_inventaire() -> Array[Dictionary]:
	push_error("FournisseurDonneesPersonnage.obtenir_inventaire() non implémenté")
	return []

func obtenir_equipement() -> Dictionary:
	push_error("FournisseurDonneesPersonnage.obtenir_equipement() non implémenté")
	return {}

func obtenir_sorts() -> Array[Dictionary]:
	push_error("FournisseurDonneesPersonnage.obtenir_sorts() non implémenté")
	return []

func obtenir_quetes() -> Array[Dictionary]:
	push_error("FournisseurDonneesPersonnage.obtenir_quetes() non implémenté")
	return []
