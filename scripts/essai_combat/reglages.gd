extends RefCounted
## =========================================================================
## RÉGLAGES DU BROUILLON DE COMBAT, VERSION 2 — le seul fichier à toucher
## =========================================================================
## Ce fichier est RELU pendant le jeu, à chaque nouvelle vague et à chaque
## relance : on change un nombre, on enregistre, pas besoin de fermer le jeu.
## Durées en secondes, distances en mètres. Version 1 : reglages_v1.gd.

# --- Difficulté : à tourner en premier ------------------------------------
var squelette_degats := 15          # PV perdus par coup reçu
var squelette_preparation := 0.75   # durée du coup annoncé (plus long = plus facile)
var squelette_repos_min := 0.1      # temps entre deux coups d'un même squelette
var squelette_repos_max := 0.4
var squelette_suite := 0.3            # après son coup, il reste découvert
var attaquants_max := 3             # combien préparent un coup en même temps
var attaquants_max_tard := 3        # pareil, à partir de la vague 4
var ecart_attaques := 0.35           # temps minimal entre deux débuts de coup
var soin_entre_vagues := 5         # PV rendus quand une vague est finie

# --- Squelettes -----------------------------------------------------------
var squelette_pv := 75
var squelette_vitesse := 3.5
var rapide_vitesse := 5.5
var vague_des_rapides := 2          # première vague avec des rapides
var part_rapides := 0.34            # part de la vague qui est rapide
var squelette_distance_attaque := 1.9  # il commence son coup à cette distance
var squelette_portee := 2.2         # il touche jusqu'à cette distance
var squelette_angle := 100.0        # largeur de son coup, en degrés
var squelette_suivi := 0.5          # part de la préparation où il suit encore du regard
var squelette_marche_prepa := 3.0   # il avance encore un peu pendant qu'il vise (m/s)
var squelette_elan := 1.0           # bond en avant au moment du coup
var rayon_cercle := 1.6             # distance à laquelle ils entourent le joueur
var places_cercle := 6              # les suivants attendent derrière

# --- Épée automatique -----------------------------------------------------
var epee_degats := 25
var epee_portee := 2.4
var epee_arc := 120.0
var epee_cadence := 0.8             # temps entre deux coups
var epee_impact := 0.32             # délai entre le geste et le coup porté

# --- Coup puissant (touche 1) ---------------------------------------------
var puissant_degats := 35
var puissant_portee := 2.6
var puissant_recharge := 7.0
var puissant_impact := 0.24
var puissant_duree := 0.55
var puissant_recul := 8.0           # force de la poussée
var contre_multiplicateur := 2.0
var contre_etourdi := 1.5

# --- Poignards (touche 2) -------------------------------------------------
var poignard_degats := 15
var poignard_portee := 12.0
var poignard_vitesse := 18.0
var poignard_recharge := 2.0
var poignard_impact := 0.3
var poignard_duree := 0.45

# --- Esquive (Espace ou touche 3) et souffle ------------------------------
var esquive_distance := 4.0
var esquive_duree := 0.35
var esquive_invulnerable := 0.33
var souffle_max := 100.0
var souffle_esquive := 34.0
var souffle_minimum := 30.0         # en dessous, l'esquive est refusée
var souffle_pause := 0.6            # attente avant que le souffle remonte
var souffle_remontee := 50.0        # points par seconde

# --- Sensations -----------------------------------------------------------
var tampon := 0.3                   # un appui un peu trop tôt compte quand même
var arret_epee := 0.04              # micro-arrêt à l'impact
var arret_puissant := 0.05
var arret_contre := 0.06
var recul_epee := 3.0
var secousse_puissant := 0.10
var secousse_contre := 0.22
var secousse_blessure := 0.14

# --- Vagues ---------------------------------------------------------------
var premiere_vague := 3             # nombre d'ennemis de la vague 1
var delai_vagues := 3.0
var distance_arrivee := 10.0


## Fichier relu ; celui de la version 1 avec l'argument --v1.
static var chemin := "res://scripts/essai_combat/reglages.gd"


## Relit ce fichier sur le disque. Une faute de frappe garde les anciennes valeurs.
func relire() -> void:
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(chemin)
	if script.source_code == "" or script.reload() != OK:
		push_warning("reglages.gd illisible : anciennes valeurs gardées")
		return
	var frais: RefCounted = script.new()
	for propriete in frais.get_property_list():
		if propriete.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and propriete.name != "chemin":
			set(propriete.name, frais.get(propriete.name))
