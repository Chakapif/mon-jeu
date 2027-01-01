extends Node3D
## =============================================================================
## epreuves.gd — Les quatre coins de Jeanzantest, un gardien dans chacun
## =============================================================================
## Système « epreuves » (Jeanzantest), posé par vagues_chateau.gd. Après les vagues 1 à 4, un
## coin s'ouvre : une colonne de lumière, une flèche, un repère sur la carte, et un temps
## avant la vague suivante. Tous les chiffres sont dans bdd/data/epreuves.json.
##
## Où en est l'épreuve : Joueur.assaut.epreuve (assaut.gd), sauvée et effacée avec la partie.
## Ce nœud fait avancer son temps, montre ce qu'elle dit, et pose dans le coin le gardien
## (gardien_d_epreuve.gd) et sa petite foule (foule_de_coin.gd). Eux et leurs corps sont sous
## le nœud des vagues, comme les ennemis d'une vague : la herse et la barre de vie en ont besoin.
##
## Pas battu à temps, le gardien quitte son coin et marche sur le château derrière la foule de la
## vague, qui ne finit plus sans lui. Il ne part jamais sans elle : il attend la suivante.
##
## Partie quittée puis rouverte : le gardien est à sa place, avec ses blessures, dix squelettes
## neufs autour de lui s'il est encore au coin, et rien ne bouge pendant quelques secondes.
## Quitter ne sauve de rien.
##
## Un gardien battu laisse trois objets, un par classe, et on en prend un (offrandes.gd).
## Tant que personne n'a choisi, ils sont dans Joueur.assaut.offrandes et attendent, avec un
## crâne doré sur la carte et une ligne dans le suivi, même le coin fermé.
##
## Le temps ne coûte rien pendant une carte de niveau : le jeu est en pause. Il continue
## après la mort du gardien, pour que la vague parte quand même.

## Ce qu'il y a à faire a changé (suivi_quetes.gd).
signal change
## Le temps du coin est écoulé : la vague suivante doit partir.
signal alerte(rang: int)

const Assaut := preload("res://scripts/assaut.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Balise := preload("res://scripts/balise_de_coin.gd")
const Fleches := preload("res://scripts/fleches_des_derniers.gd")
const EcranBilan := preload("res://scripts/ecran_bilan.gd")
const CommandeEpreuve := preload("res://scripts/commande_epreuve.gd")
const GardienDEpreuve := preload("res://scripts/gardien_d_epreuve.gd")
const FouleDeCoin := preload("res://scripts/foule_de_coin.gd")
const MarcheDeCoin := preload("res://scripts/marche_de_coin.gd")
const Offrandes := preload("res://scripts/offrandes.gd")
const Butin := preload("res://scripts/butin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const SYSTEME := "epreuves"
const CHEMIN := "res://scripts/bdd/data/epreuves.json"
const OFFRANDE := "epreuve"    # la clé de ses fiches chez offrandes.gd
const OBJETS_A_PRENDRE := "Trois objets à prendre"
const LOIN_DU_CORPS_M := 12    # au plus, pour trouver où poser les trois objets
const DENIVELE_M := 0.8        # au plus, entre le milieu et chacun
const REFUS := Color(1.0, 0.5, 0.4)
const RYTHME_S := 0.25         # entre deux notes de la place et de la vie du gardien
const RETENUE := &"epreuve"    # ce qui empêche la vague de finir sans lui (vagues.gd)
const POUSSIERE_M := 3.0
const POUSSIERE_S := 1.5

static var _lus := {}

var _vagues: Node3D
var _assaut: Assaut
var _balise: Balise
var _rang := 0    # le coin dont les squelettes sont partis, 0 : aucun
var _dit := []    # ce que montrait le suivi
var _gardien: GardienDEpreuve
var _foule: FouleDeCoin
var _corps := {}  # nœud -> secondes avant de le retirer
var _attente := 0.0  # partie rouverte : secondes avant que tout bouge
var _rythme := 0.0
var _presse := false  # /epreuve depart : il part dès qu'il y a une foule


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _lus.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		if lu is Dictionary:
			_lus = lu
		else:
			push_error("epreuves.gd : %s illisible" % CHEMIN)
	return _lus


## Le coin ouvert après la vague [param rang], de 1 à 4 ; {} s'il n'y en a pas.
static func coin(rang: int) -> Dictionary:
	var coins: Array = reglages().get("coins", [])
	return coins[rang - 1] if rang >= 1 and rang <= coins.size() else {}


func _init(vagues: Node3D, assaut: Assaut) -> void:
	name = "Epreuves"
	_vagues = vagues
	_assaut = assaut


func _ready() -> void:
	add_child(Fleches.new(_a_montrer, _vagues.get_node("../Player"), {"actif": true, "nombre": 1}, Balise.DORE))
	add_child(CommandeEpreuve.new(self, _assaut))
	reprendre()


# --- Ouvrir, fermer ---------------------------------------------------------------------

## Après la vague [param rang]. Faux si ce coin n'existe pas encore dans le jeu.
func ouvrir(rang: int) -> bool:
	return rang <= int(reglages()["coins_ouverts"]) and forcer(rang)


## Le même, sans regarder « coins_ouverts » (/epreuve). Un seul coin est ouvert à la fois.
## [param vie] : la part de la sienne qu'a le gardien.
func forcer(rang: int, vie := 1.0) -> bool:
	var lieu := coin(rang)
	if lieu.is_empty():
		return false
	_clore()
	_assaut.epreuve = {"rang": rang, "temps_s": 0.0, "etat": Assaut.AU_COIN, "x": float(lieu["x"]), "z": float(lieu["z"]), "vie": vie}
	get_node("/root/Debug").noter("epreuves", "coin %d ouvert : %s" % [rang, lieu["nom"]])
	_accorder()
	_retenir_la_vague()  # celui d'avant en était peut-être le dernier
	return true


## Tout ce qui est au coin s'en va dans l'image, corps compris : partie neuve, ou /vague.
func fermer() -> void:
	_clore()
	for corps in _corps:
		if is_instance_valid(corps):
			_vagues._retirer(corps)
	_corps.clear()


# Les corps restent le temps d'être fouillés.
func _clore() -> void:
	_assaut.epreuve = {}
	_attente = 0.0
	_presse = false
	_accorder()


## La partie s'ouvre, un coin y est peut-être ouvert. Le gardien et sa foule viendront avec la
## carte des chemins (_physics_process) ; d'ici là, rien n'est réécrit. Ceux de la carte
## s'en vont tout de suite : à la fin de l'image, ils ont leur poste, et aucun n'est encore là.
func reprendre() -> void:
	if ouverte():
		_attente = float(Assaut.reglages()["reprise_s"])
		_vider_les_alentours.call_deferred(int(_assaut.epreuve["rang"]))


## Vrai aussi une fois le gardien battu, jusqu'au départ de la vague suivante.
func ouverte() -> bool:
	return not _assaut.epreuve.is_empty()


## Secondes avant que la vague suivante parte seule, 0 si c'est fait.
func temps_restant() -> float:
	return maxf(float(reglages()["alerte_s"]) - _assaut.epreuve["temps_s"], 0.0) if ouverte() else 0.0


## Le gardien et sa petite foule, tant qu'ils sont au coin. Ils comptent avec la vague
## (vagues_chateau.gd) ; en route, il en fait partie.
func vivants() -> int:
	return 1 + _foule.combien() if _foule != null else 0


## Le gardien debout, null sinon.
func gardien() -> GardienDEpreuve:
	return _gardien if is_instance_valid(_gardien) and _gardien.est_vivant() else null


## Vrai s'il est debout dans son coin.
func garde_son_coin() -> bool:
	return gardien() != null and _assaut.epreuve["etat"] == Assaut.AU_COIN


func foule() -> FouleDeCoin:
	return _foule


## Le milieu du coin, sur le sol.
func centre(rang: int) -> Vector3:
	return _vagues._au_sol(_centre(rang))


## Jusqu'où ils suivent le héros, et combien de temps ils lui en veulent (marche_de_coin.gd).
func laisse() -> Dictionary:
	return {"rayon_m": float(reglages()["rayon_du_coin_m"]), "rancune_s": float(Assaut.reglages()["marche"]["rancune_s"])}


## En l'attendant, ils regardent du côté du château.
func d_ou_vient_le_heros() -> Vector3:
	var porte: Array = Assaut.reglages()["porte"][0]
	return Vector3(porte[0], 0.0, porte[1])


# --- Le temps ---------------------------------------------------------------------------

# Partie rouverte : rien ne bouge tant que la carte des chemins n'est pas là.
func _physics_process(delta: float) -> void:
	_retenir_la_vague()
	if not _vagues._navigation.est_prete():
		return
	if not _faire_attendre(delta) and ouverte():
		_avancer(delta)
		_noter_le_gardien(delta)
	_accorder()
	_retirer_les_corps(delta)


# Partie rouverte : le temps de se repérer.
func _faire_attendre(delta: float) -> bool:
	if _attente <= 0.0:
		return false
	_attente -= delta
	if _foule != null:  # en route, il attend avec ceux de la vague
		for ennemi in [_gardien] + _foule.vivants():
			ennemi.set_physics_process(_attente <= 0.0)
	return _attente > 0.0


# De quoi reprendre : la place et les blessures du gardien. Sa foule, elle, revient entière.
func _noter_le_gardien(delta: float) -> void:
	_rythme -= delta
	if _rythme > 0.0 or gardien() == null:
		return
	_rythme = RYTHME_S
	_assaut.epreuve["x"] = snappedf(_gardien.global_position.x, 0.01)
	_assaut.epreuve["z"] = snappedf(_gardien.global_position.z, 0.01)
	_assaut.epreuve["vie"] = float(_gardien.personnage.obtenir_pv()) / _gardien.pv_max


func _avancer(delta: float) -> void:
	var avant: float = _assaut.epreuve["temps_s"]
	var limite := float(reglages()["alerte_s"])
	if _assaut.epreuve["etat"] == Assaut.VAINCU and (avant >= limite or _vagues.en_cours()):
		_clore()  # battu, et la vague est partie : plus rien à attendre
		return
	_assaut.epreuve["temps_s"] = avant + delta
	if avant < limite and avant + delta >= limite:
		sonner()
	if _doit_partir():
		_envoyer_au_chateau()


## L'alerte, tout de suite. Une seule fois par coin.
func sonner() -> void:
	avancer_a_l_alerte()
	alerte.emit(int(_assaut.epreuve["rang"]))


## Une vague part, d'où que vienne l'ordre : le coin ouvert n'en fera pas partir une autre. Le
## temps ne recule jamais, un gardien peut attendre bien plus longtemps que l'alerte.
func avancer_a_l_alerte() -> void:
	if ouverte():
		_assaut.epreuve["temps_s"] = maxf(_assaut.epreuve["temps_s"], float(reglages()["alerte_s"]))


# --- Il marche sur le château --------------------------------------------------------------

## Pour essayer : il part avec la foule, sans attendre son heure.
func presser_le_depart() -> void:
	_presse = true


# Lancée plus tôt auprès de Luthien, la vague a toujours cette avance sur lui.
func _doit_partir() -> bool:
	if not garde_son_coin() or not _vagues.a_une_foule():
		return false
	var fiche := reglages()
	return _presse or float(fiche["depart_s"]) > 0.0 and _assaut.epreuve["temps_s"] >= float(fiche["depart_s"]) \
		and _vagues._depuis >= float(fiche["depart_apres_la_vague_s"])


# Même en plein combat : un nuage de poussière, et il est derrière la foule. Les siens tombent.
func _envoyer_au_chateau() -> void:
	var lieu := coin(_gardien.rang)
	var ici := _gardien.global_position
	if not _vagues.accueillir(_gardien, lieu["route"], float(reglages()["reapparait_a_m"])):
		return
	_gardien.prendre_la_route()
	_assaut.epreuve["etat"] = Assaut.EN_ROUTE
	_rythme = 0.0  # sa place se note dans l'image
	_presse = false
	_disperser_les_siens()
	_soulever_la_poussiere(ici)
	_vagues._dire(_en_tete(reglages()["en_marche"]["depart"].format(lieu)), REFUS)
	get_node("/root/Debug").noter("epreuves", "%s quitte son coin avec %d points de vie, %d s après la vague" % [
		lieu["qui"], _gardien.personnage.obtenir_pv(), roundi(_vagues._depuis)])


# La vague s'est arrêtée sans être finie (/stop), ou le fichier est abîmé : il attend la suivante.
func _ramener_au_coin(rang: int) -> void:
	_retirer_l_epreuve()
	_assaut.epreuve.merge({"etat": Assaut.AU_COIN, "x": float(coin(rang)["x"]), "z": float(coin(rang)["z"])}, true)


# Il attend son heure, ou, partie rouverte, sa place parmi ceux de la vague. À chaque image :
# lancer() oublie ce qui la retenait.
func _retenir_la_vague() -> void:
	var etat = _assaut.epreuve.get("etat")
	if _vagues.a_une_foule() and (etat == Assaut.AU_COIN and float(reglages()["depart_s"]) > 0.0 or etat == Assaut.EN_ROUTE and gardien() == null):
		_vagues.retenir_fin(RETENUE)
	else:
		_vagues.liberer_fin(RETENUE)


func _soulever_la_poussiere(ici: Vector3) -> void:
	var nuage := Node3D.new()
	add_child(nuage)
	nuage.global_position = ici
	EffetsDanger.poussiere_ronde(nuage, 0.5, POUSSIERE_M, 1.5)
	get_tree().create_timer(POUSSIERE_S, false, true).timeout.connect(nuage.queue_free)


# --- Ce qu'on voit ----------------------------------------------------------------------

# Tout suit l'état de la partie : un coin ouvert ou fermé, un gardien battu, une partie
# rouverte ou neuve passent par ici sans que personne ait à le dire.
func _accorder() -> void:
	var rang := int(_assaut.epreuve.get("rang", 0))
	if rang != _rang:
		_vider_les_alentours(rang)
	if _assaut.epreuve.get("etat") == Assaut.EN_ROUTE and not _vagues.en_cours():
		_ramener_au_coin(rang)
	var etat: String = _assaut.epreuve.get("etat", "")
	var montre := rang if etat == Assaut.AU_COIN else 0
	if _balise != null and _balise.rang != montre:
		_balise.queue_free()
		_balise = null
	if montre > 0 and _balise == null:
		_balise = Balise.new(rang)
		add_child(_balise)
		_balise.global_position = centre(rang)
	_poser_ou_retirer(rang if etat != Assaut.VAINCU else 0)
	_accorder_les_objets()
	var dit := [rang, etat, ceili(temps_restant()), _vagues.en_cours(), _objets_a_prendre()]
	if dit != _dit:
		_dit = dit
		change.emit()


# --- Le gardien, sa foule et leurs corps -------------------------------------------------

func _poser_ou_retirer(rang: int) -> void:
	if _gardien != null and (not is_instance_valid(_gardien) or _gardien.rang != rang):
		_retirer_l_epreuve()
	if rang == 0 or _gardien != null or not _vagues._navigation.est_prete():
		return
	if _assaut.epreuve["etat"] == Assaut.AU_COIN:
		_poser_l_epreuve(rang)
	elif _vagues.a_une_foule() and _vagues._a_remettre.is_empty():  # partie rouverte pendant sa marche
		_poser_le_gardien(rang)
		_vagues.accueillir(_gardien, coin(rang)["route"], -1.0)
		_gardien.prendre_la_route()


func _poser_l_epreuve(rang: int) -> void:
	_poser_le_gardien(rang)
	_gardien.marche = MarcheDeCoin.new(_gardien, laisse(), Vector3.ZERO)
	_gardien.marche.aller(centre(rang), d_ou_vient_le_heros())
	_foule = FouleDeCoin.new(self, rang)
	add_child(_foule)


# Où il était, avec la vie qui lui restait.
func _poser_le_gardien(rang: int) -> void:
	_gardien = GardienDEpreuve.creer_pour(rang)
	_gardien.position = _vagues._navigation.au_plus_pres(_vagues._au_sol(Vector3(_assaut.epreuve["x"], 0.0, _assaut.epreuve["z"]))) + Vector3.UP * 0.05
	_gardien.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	_gardien.set_meta("origine", "coin %d" % rang)  # fichier de partie
	_vagues.add_child(_gardien)
	_gardien.preparer_pour(rang, float(_assaut.epreuve["vie"]))
	_gardien.vaincu.connect(_sur_vaincu)
	garder_le_corps(_gardien)


# Tous tombent avec lui. Le coin reste ouvert jusqu'à la vague suivante.
func _sur_vaincu() -> void:
	_assaut.epreuve["etat"] = Assaut.VAINCU
	_laisser_ses_objets()
	_gardien = null
	_disperser_les_siens()


func _disperser_les_siens() -> void:
	if _foule != null:
		_foule.disperser()
		_foule.queue_free()
		_foule = null


# Le coin se ferme sans qu'il soit battu. En route, la vague l'a peut-être déjà retiré.
func _retirer_l_epreuve() -> void:
	if is_instance_valid(_gardien) and not _gardien.is_queued_for_deletion():
		_vagues.laisser_partir(_gardien)
	_gardien = null
	if _foule != null:
		_foule.retirer()
		_foule.queue_free()
		_foule = null


## Le corps de [param ennemi] partira tout seul, même si le coin est déjà fermé.
func garder_le_corps(ennemi: Node) -> void:
	ennemi.mort.connect(func() -> void: _corps[ennemi] = ennemi.duree_cadavre)
	ennemi.butin_pris.connect(func() -> void:
		if _corps.has(ennemi):
			_corps[ennemi] = minf(_corps[ennemi], ennemi.duree_cadavre))


func _retirer_les_corps(delta: float) -> void:
	for corps in _corps.keys():
		_corps[corps] -= delta
		if _corps[corps] <= 0.0:
			_corps.erase(corps)
			if is_instance_valid(corps):
				_vagues._retirer(corps)


# --- Les trois objets qu'il laisse -------------------------------------------------------

## Leur couleur, la même pour les trois. Tirée avec la partie : quitter et revenir n'y change
## rien, et la carte « Chanceux » non plus.
static func couleur(graine: int, rang: int) -> String:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([graine, "epreuve", rang])
	return Butin.tirer_rarete(hasard, reglages()["couleurs"].duplicate())


## Un par classe, dans l'ordre de styles.json.
static func objets(rang: int, rarete: String) -> Array[String]:
	var table: Dictionary = Styles.reglages()[coin(rang)["objets"]]
	var cles: Array[String] = []
	for style: String in Styles.reglages()["noms"]:
		# « tenues » se lit dans l'autre sens : de l'objet au style.
		cles.append(Butin.cle(table[style] if table.has(style) else table.find_key(style), rarete))
	return cles


# Écrits dans la partie avant d'être montrés : quitter à cet instant n'en perd aucun.
func _laisser_ses_objets() -> void:
	var rang := _gardien.rang
	var corps := _gardien.global_position
	var ou := _ou_poser(corps)
	var ligne := {"rang": rang, "cles": objets(rang, couleur(_assaut.graine_de_la_partie(), rang)),
		"x": snappedf(ou.x, 0.01), "z": snappedf(ou.z, 0.01)}
	_assaut.offrandes.append(ligne)
	get_node("/root/Debug").noter("epreuves", "%s laisse %s" % [coin(rang)["qui"], ", ".join(ligne["cles"])])
	_poser_les_objets(ligne, corps + Vector3.UP)
	get_node("/root/Sauvegarde").demander_sauvegarde()


# Au plus près du corps, là où l'on marche au sec jusqu'à chacun des trois.
func _ou_poser(corps: Vector3) -> Vector3:
	for loin in LOIN_DU_CORPS_M:
		for tour in 8:
			var ici := _praticable(corps + Vector3.FORWARD.rotated(Vector3.UP, tour * TAU / 8.0) * loin)
			if Offrandes.places(ici, Styles.reglages()["noms"].size()).all(_se_rejoint.bind(ici)):
				return ici
	return _praticable(corps)


func _praticable(point: Vector3) -> Vector3:
	return _vagues._au_sol(_vagues._navigation.au_plus_pres(point))


func _se_rejoint(place: Vector3, depuis: Vector3) -> bool:
	var sol: Vector3 = _vagues._au_sol(place)
	var pas: Vector3 = _vagues._navigation.au_plus_pres(sol)
	return sol.y > PlaceDeCombat.NIVEAU_EAU + 0.1 and absf(sol.y - depuis.y) < DENIVELE_M \
		and Bulle.distance_a_plat(pas, sol) < 0.5 and _vagues._navigation.mene_a(depuis, pas)


# [param depuis] : le corps d'où ils tombent. Sans lui, ils sont déjà là.
func _poser_les_objets(ligne: Dictionary, depuis := Vector3.INF) -> void:
	var noms: Array = Styles.reglages()["noms"].values()
	var choix: Array[Dictionary] = []
	for i in ligne["cles"].size():
		choix.append({"nom": noms[i], "objets": [ligne["cles"][i]]})
	var fiche := {"cle": OFFRANDE, "ligne": ligne, "choix": choix, "accepte": _peut_prendre, "groupe": Balise.GROUPE, "nom_sur_la_carte": OBJETS_A_PRENDRE,
		"centre": _vagues._au_sol(Vector3(ligne["x"], 0.0, ligne["z"]))}
	if depuis != Vector3.INF:
		fiche["depuis"] = depuis
	_offrandes().poser(fiche)


# Ce qui est au sol suit la partie : relue, ses objets reviennent ; neuve, ils s'en vont.
func _accorder_les_objets() -> void:
	var offrandes := _offrandes()
	if offrandes == null:
		return
	if not offrandes.prise.is_connected(_sur_prise):
		offrandes.prise.connect(_sur_prise)
	var au_sol := offrandes.posees().filter(func(fiche: Dictionary) -> bool: return fiche["cle"] == OFFRANDE)
	for fiche: Dictionary in au_sol:
		if not _assaut.offrandes.any(func(ligne: Dictionary) -> bool: return is_same(ligne, fiche["ligne"])):
			offrandes.retirer(fiche)
	for ligne: Dictionary in _assaut.offrandes:
		if not au_sol.any(func(fiche: Dictionary) -> bool: return is_same(ligne, fiche["ligne"])):
			_poser_les_objets(ligne)


# Créé par main.gd après le nœud des vagues.
func _offrandes() -> Offrandes:
	return _vagues.get_node_or_null("../Offrandes")


# Les coins dont les trois objets attendent.
func _objets_a_prendre() -> Array:
	return _assaut.offrandes.map(func(ligne: Dictionary) -> int: return ligne["rang"])


# À une place vide, il ira sur le héros sans passer par le sac.
func _peut_prendre(choix: Dictionary) -> bool:
	var cle: String = choix["objets"][0]
	if _a_sa_place(cle) or get_node("/root/Joueur").inventaire.peut_recevoir(cle):
		return true
	_offrandes().message("Sac plein : %s reste là" % Butin.nom(cle), REFUS)
	return false


func _a_sa_place(cle: String) -> bool:
	var joueur := get_node("/root/Joueur")
	return joueur.personnage.equipement.obtenir(Catalogue.obtenir_objet(cle)["emplacement"]) == "" and joueur.refus_d_equiper(cle) == ""


func _sur_prise(fiche: Dictionary, choix: Dictionary) -> void:
	if fiche["cle"] != OFFRANDE:
		return
	_assaut.offrandes = _assaut.offrandes.filter(func(ligne: Dictionary) -> bool: return not is_same(ligne, fiche["ligne"]))
	var joueur := get_node("/root/Joueur")
	var cle: String = choix["objets"][0]
	var objet := Catalogue.obtenir_objet(cle)
	var sur_lui := _a_sa_place(cle)
	var source := "laissé par %s" % coin(fiche["ligne"]["rang"])["qui"]
	joueur.inventaire.ajouter(cle)
	get_node("/root/Debug").noter_objet("ramassé", cle, 1, source)
	JournalObjets.noter({cle: 1}, source)
	var rarete := Catalogue.obtenir_rarete(objet["rarete"])
	_offrandes().message("Trouvé : %s (%s)" % [Butin.nom(cle), rarete["nom"].to_lower()], Color(rarete["couleur"]))
	if sur_lui:
		joueur.equiper(objet["emplacement"], cle)
	else:
		_offrandes().message("Ouvre ton sac (B), clic droit pour l'équiper", Balise.DORE)
	get_node("/root/Sauvegarde").demander_sauvegarde()


# Ceux qui vivent dans le coin s'en vont, et reviennent à sa fermeture : ils frappent trop
# fort pour se battre au milieu d'eux.
func _vider_les_alentours(rang: int) -> void:
	var bulle := get_tree().get_first_node_in_group("postes_ennemis")
	if bulle != null and _rang > 0:
		bulle.laisser_revenir()
	if bulle != null and rang > 0:
		bulle.faire_fuir(_centre(rang), float(reglages()["fuite_rayon_m"]), float(reglages()["fuite_loin_des_yeux_m"]))
	_rang = rang


func _centre(rang: int) -> Vector3:
	return Vector3(coin(rang)["x"], 0.0, coin(rang)["z"])


# La flèche se tait une fois dans le coin.
func _a_montrer() -> Array:
	var heros: Node3D = _vagues.get_node("../Player")
	if _balise == null or Bulle.distance_a_plat(heros.global_position, _balise.global_position) <= float(reglages()["rayon_du_coin_m"]):
		return []
	return [_balise]


## La même forme que vagues_chateau.gd, qui les montre avec les siens.
func suivis() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	var rang := int(_assaut.epreuve.get("rang", 0))
	if ouverte():
		var suite := ""
		if temps_restant() > 0.0 and not _vagues.en_cours():
			suite = "La vague %d part dans %s" % [_assaut.prochaine, EcranBilan.duree(ceilf(temps_restant()))]
		liste.append(_ligne_du_suivi(rang, _assaut.epreuve["etat"], suite))
	for autre: int in _objets_a_prendre():
		if autre != rang or _assaut.epreuve["etat"] != Assaut.VAINCU:
			liste.append(_ligne_du_suivi(autre, Assaut.VAINCU))
	return liste


func _ligne_du_suivi(rang: int, etat: String, suite := "") -> Dictionary:
	var lieu := coin(rang)
	var titre := "%s, %s : %s" % [lieu["nom"], lieu["ou"], lieu["qui"]]
	if etat == Assaut.EN_ROUTE:
		titre = reglages()["en_marche"]["suivi"].format(lieu)
	elif etat == Assaut.VAINCU:
		titre = "%s est vaincu%s" % [lieu["qui"], " : prends un objet" if rang in _objets_a_prendre() else ""]
	return {"id": "epreuve", "titre": _en_tete(titre), "suite": suite, "objectifs": []}


func _en_tete(phrase: String) -> String:
	return phrase.left(1).to_upper() + phrase.substr(1)
