extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## voleur_de_l_anneau.gd — Quête 5 : sur le retour, le gobelin prend l'anneau
## =============================================================================
## Étape « retour », entre la cale et Isaure. Rien ne l'annonce : l'objectif dit seulement de
## rentrer. Loin de la côte, le vrai gobelin voleur (gobelin_voleur.gd) vient, et ne prend que
## l'anneau, jamais un objet du sac.
##   tué, manqué, renvoyé   l'anneau est au héros ;
##   échappé                l'anneau est perdu (« perdu:anneau »), Isaure le verra.
## Pas d'anneau (la sœur emportée), pas de gobelin sur la carte, pas de place où il vienne, ou
## le héros déjà chez Isaure : l'étape passe. Dans tous les cas l'histoire continue.
## La carte rouverte pendant la fuite : l'anneau n'a pas quitté le héros, tout recommence.
## Réglages et phrases : la fiche, « voleur ».

const VEILLE_S := 0.5
const CHAMPS := ["journal", "ou", "repere"]  # de la fiche, changés pendant la fuite, puis rendus

var _regle: Dictionary = {}
var _veille := 0.0
var _voleur: Node3D
var _pris := false
var _fiche_d_avant := {}


func _au_debut() -> void:
	_regle = etape.get("voleur", {})


func _vivre(delta: float) -> void:
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	if is_instance_valid(_voleur):
		if _pris:
			_montrer_ou_il_est()
		return
	if not deroulement.memoire().sait("porte:anneau"):
		_rentrer("pas d'anneau à prendre")
		return
	var chez_elle: Array = etape.get("lieu", [0, 0, 0])
	if distance_a(Vector3(chez_elle[0], 0.0, chez_elle[2])) <= float(_regle.get("chez_isaure_m", 14.0)):
		_rentrer("le héros est déjà chez Isaure")
		return
	var cote: Array = _regle.get("cote", [0, 0, 0])
	if distance_a(Vector3(cote[0], 0.0, cote[1])) >= float(cote[2]):
		_l_envoyer()


# Le vrai gobelin, au sol et hors d'une vague. Pas de place ici : on réessaie plus loin.
func _l_envoyer() -> void:
	var lui := heros() as CharacterBody3D
	var systeme := get_tree().get_first_node_in_group("gobelin_voleur")
	if systeme == null:
		_rentrer("pas de gobelin sur cette carte")
		return
	var vagues := get_tree().get_first_node_in_group("vagues")
	if lui == null or not lui.is_on_floor() or vagues != null and vagues.en_cours() \
			or is_instance_valid(systeme.voleur) or not get_node("/root/Joueur").larcin.est_vide():
		return
	_voleur = systeme.envoyer()
	if _voleur == null:
		return
	_voleur.prend_seulement = str(_regle.get("nom", "l'anneau"))
	_voleur.a_vole.connect(_sur_vol)
	_voleur.fini.connect(_sur_fin)
	noter("retour : le gobelin vient pour l'anneau, en %s" % _voleur.global_position.snappedf(0.1))


func _sur_vol(_prise: Dictionary) -> void:
	_pris = true
	for champ: String in CHAMPS:
		_fiche_d_avant[champ] = etape.get(champ)
	etape["journal"] = str(_regle.get("journal", etape["journal"]))
	etape["ou"] = str(_regle.get("ou", etape.get("ou", "")))
	noter("retour : l'anneau est pris")
	dire(_regle.get("vole", []))
	_montrer_ou_il_est()


func _montrer_ou_il_est() -> void:
	var la := _voleur.global_position.snappedf(0.1)
	etape["repere"] = [la.x, la.y, la.z]
	deroulement.change.emit()


func _sur_fin(comment: String, _prise: Dictionary) -> void:
	var perdu := _pris and comment == "echappe"
	noter("retour : gobelin %s, l'anneau %s" % [comment, "est perdu" if perdu else "est au héros"])
	if perdu:
		deroulement.memoire().noter("perdu:anneau")
	dire(_regle.get("perdu" if perdu else "repris" if _pris else "manque", []))
	_rentrer(comment)


func _rentrer(pourquoi: String) -> void:
	_rendre_la_fiche()
	noter("retour : %s, l'histoire continue" % pourquoi)
	finir()


func _a_la_fin() -> void:
	_rendre_la_fiche()


func _exit_tree() -> void:
	_rendre_la_fiche()


func _rendre_la_fiche() -> void:
	for champ: String in _fiche_d_avant:
		if _fiche_d_avant[champ] == null:
			etape.erase(champ)
		else:
			etape[champ] = _fiche_d_avant[champ]
	_fiche_d_avant = {}
