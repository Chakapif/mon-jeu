extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## aller_au_lieu.gd — Marcher jusqu'à un lieu vivant (le cercle des orages, le tumulus)
## =============================================================================
## Dans la fiche :
##   "lieu_vivant": "orages"     son identifiant (scripts/bdd/data/lieux_vivants/)
##   "rayon_m": 45               fait à cette distance de son milieu
##   "deja_fait": {"etape_du_lieu": "calme", "etape": "gardien", "option": ""}
##       le lieu est déjà dans cette étape (vaincu plus tôt dans la partie) : l'étape
##       « etape » de l'histoire est faite aussi (ou « option » choisie, pour un choix).
##   "suite": phrases dites une à une, à l'arrivée seulement.
##   "repliques_du_lieu": [{"trace", "qui", "texte", "voix"}] : tant que le nœud vit (voir
##       « vit_aussi_pendant »), chaque ligne du journal qui reconnaît « trace » fait dire
##       sa phrase, une seule fois.
##   "en_chemin": [{"pnj", "place": [x, z]}] : ceux qu'on croise en arrivant, dans le repère
##       du lieu (tournés vers son milieu). Ils se battent comme les autres.
##   "rendre": {"signal": "rassis", "passage": "couronne rendue"} : le roi du tumulus
##       se rassoit, sa couronne sur les genoux : une ligne « passage » au journal.

const Apparition := preload("res://scripts/apparition.gd")

var _arrive := false
var _dites := {}
var _regex := {}
var _ecoute_branchee: Object = null
var _croises_sur: Node = null  # la carte où ceux du chemin sont posés


func _vivre(_delta: float) -> void:
	var lieu := lieu_vivant(str(etape.get("lieu_vivant", "")))
	_brancher_le_lieu(lieu)
	if not a_son_tour() or _arrive or lieu == null:
		return
	if _croises_sur != get_tree().current_scene:
		_croises_sur = get_tree().current_scene
		_poser_ceux_du_chemin(lieu)
	if distance_a(lieu.global_position) > float(etape.get("rayon_m", 40.0)):
		return
	_arrive = true
	noter("arrivé : %s, à %.0f m" % [etape.get("lieu_vivant", ""), distance_a(lieu.global_position)])
	lancer_la_suite(etape.get("suite", []))
	var deja: Dictionary = etape.get("deja_fait", {})
	var vaincu: bool = not deja.is_empty() and str(lieu.get("etape")) == str(deja.get("etape_du_lieu", ""))
	finir("arrivée : %s" % etape.get("lieu_vivant", ""))
	if vaincu:
		noter("déjà vaincu plus tôt dans la partie : %s (%s)" % [etape.get("lieu_vivant", ""), deja.get("etape_du_lieu", "")])
		_passer_l_etape_vaincue.call_deferred(deja)


func _passer_l_etape_vaincue(deja: Dictionary) -> void:
	if str(deroulement.etape_en_cours().get("id", "")) != str(deja.get("etape", "")):
		return
	if str(deja.get("option", "")) != "":
		deroulement.choisir(str(deja["option"]))
	else:
		deroulement.finir_etape(str(deja["etape"]))


func _sur_ligne(texte: String) -> void:
	for i in etape.get("repliques_du_lieu", []).size():
		var ligne: Dictionary = etape["repliques_du_lieu"][i]
		if _dites.has(i):
			continue
		var motif := str(ligne.get("trace", ""))
		if not _regex.has(motif):
			_regex[motif] = RegEx.create_from_string(motif)
		if _regex[motif].is_valid() and _regex[motif].search(texte) != null:
			_dites[i] = true
			dire.call_deferred([ligne])


# Le roi qui se rassoit n'écrit rien de particulier : on l'écoute, et on l'écrit.
func _brancher_le_lieu(lieu: Node3D) -> void:
	var rendre: Dictionary = etape.get("rendre", {})
	if rendre.is_empty() or lieu == null:
		return
	var cerveau: Variant = lieu.get("cerveau")
	if not cerveau is Object or cerveau == _ecoute_branchee or not (cerveau as Object).has_signal(str(rendre["signal"])):
		return
	_ecoute_branchee = cerveau
	(cerveau as Object).connect(str(rendre["signal"]), _sur_rendu)


func _sur_rendu() -> void:
	noter("passage : %s" % etape.get("rendre", {}).get("passage", ""))


func _poser_ceux_du_chemin(lieu: Node3D) -> void:
	for i in etape.get("en_chemin", []).size():
		var quoi: Dictionary = etape["en_chemin"][i]
		var ici := vecteur(quoi.get("place", [0, 40]))
		var monde := lieu.to_global(Vector3(ici.x, 0.0, ici.z))
		var croise := Apparition.creer(str(quoi.get("pnj", "squelette_guerrier")))
		croise.name = "EnChemin%d" % i
		get_tree().current_scene.add_child(croise)
		croise.global_position = Vector3(monde.x, sol(monde.x, monde.z) + 0.1, monde.z)
		croise.look_at(Vector3(lieu.global_position.x, croise.global_position.y, lieu.global_position.z), Vector3.UP, true)
		noter("en chemin vers %s : %s en (%.0f, %.0f)" % [etape.get("lieu_vivant", ""), quoi.get("pnj", ""), monde.x, monde.z])
