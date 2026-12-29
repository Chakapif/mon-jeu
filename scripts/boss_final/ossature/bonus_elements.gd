extends Node
## =============================================================================
## bonus_elements.gd — Le cadeau de chaque autel, tant que l'élément est posé
## =============================================================================
## Air : on court plus vite. Eau : une part des dégâts infligés revient en vie. Feu :
## chaque coup brûle, une part de dégâts en plus. Terre : moins de dégâts reçus.
## Foudre : incantations plus courtes. Ils s'ajoutent. Les parts sont dans
## ossature.json, « bonus ».

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")

## Les joueurs qui en profitent.
var joueurs: Array = []

var _donnes: Array = []
var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")["bonus"]


func suivre(les_joueurs: Array) -> void:
	joueurs = les_joueurs
	for joueur in joueurs:
		var combat := OutilsJoueur.combat(joueur)
		if not combat.coup_porte.is_connected(_sur_coup):
			combat.coup_porte.connect(_sur_coup)


func donnes() -> Array:
	return _donnes.duplicate()


func donner(element: String) -> void:
	if not element in _donnes:
		_donnes.append(element)
		_appliquer(element, true)


func retirer(element: String) -> void:
	if element in _donnes:
		_donnes.erase(element)
		_appliquer(element, false)


func tout_retirer() -> void:
	for element in donnes():
		retirer(element)


func _exit_tree() -> void:
	tout_retirer()


# L'eau et le feu agissent à chaque coup (_sur_coup) ; les autres se posent sur le
# joueur et s'enlèvent.
func _appliquer(element: String, oui: bool) -> void:
	for joueur in joueurs:
		if not is_instance_valid(joueur):
			continue
		var combat := OutilsJoueur.combat(joueur)
		match element:
			"air":
				var facteur := 1.0 + float(_reglages["air"]["vitesse"])
				joueur.vitesse = joueur.vitesse * facteur if oui else joueur.vitesse / facteur
			"terre":
				combat.protection = float(_reglages["terre"]["protection"]) if oui else 0.0
			"foudre":
				combat.incantation_en_moins = float(_reglages["foudre"]["incantation"]) if oui else 0.0


func _sur_coup(cible: Node3D, degats: int) -> void:
	# Un coup arrêté (barrière, coquille) ne brûle ni ne soigne.
	if not is_instance_valid(cible) or cible.has_method("hors_d_atteinte") and cible.hors_d_atteinte():
		return
	var total := degats
	if "feu" in _donnes and cible.est_vivant():
		var brulure := roundi(degats * float(_reglages["feu"]["brulure"]))
		get_node("/root/Debug").annoncer_coup("bonus_feu")
		CoupDonne.porter(cible, brulure, false)
		total += brulure
	if "eau" in _donnes:
		var personnage: Personnage = get_node("/root/Joueur").personnage
		if personnage.est_vivant():
			get_node("/root/Debug").annoncer_soin(personnage, "bonus_eau")
			# Un coup qui porte peu (le Phénix en vol) rend aussi peu de vie.
			var part: float = cible.facteur if "facteur" in cible else 1.0
			personnage.modifier_pv(roundi(total * part * float(_reglages["eau"]["vie_rendue"])))
