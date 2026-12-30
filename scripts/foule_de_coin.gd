extends Node
## =============================================================================
## foule_de_coin.gd — Les dix squelettes d'un gardien, et ceux qui sortent de terre
## =============================================================================
## Posé par epreuves.gd avec le gardien d'un coin. Dix squelettes, dont trois plus rapides
## que le héros. Quand il en reste peu, la terre rougit et dix autres en sortent : il y a
## toujours une foule à attirer sous le coup du gardien. Les premiers rapportent comme ceux
## d'une vague, les renforts rien. Tous tombent avec le gardien.
## Réglages : epreuves.json, « foule ». Leur force : celle de la vague de même numéro.

const Assaut := preload("res://scripts/assaut.gd")
const Danger := preload("res://scripts/danger_des_vagues.gd")
const Apparition := preload("res://scripts/apparition.gd")
const SortieDeTerre := preload("res://scripts/sortie_de_terre.gd")
const MarcheDeCoin := preload("res://scripts/marche_de_coin.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const ORDINAIRE := "squelette_guerrier"
const AU_PLUS_PRES_M := 3.5   # du gardien : personne ne sort sous ses pieds
const TACHE_M := 1.0
const SOUS_TERRE_M := 1.8
const SORTIR_S := 0.4

var _epreuves: Node3D
var _vagues: Node3D
var _rang := 0
var _fiche := {}
var _vivants: Array[Node] = []
var _a_creer: Array[Dictionary] = []      # {"sorte", "ou", "sortie"}, un par image
var _sorties: Array[SortieDeTerre] = []   # annoncés au sol, pas encore là
var _places := {}                         # ennemi qui frappe -> secondes avant de rendre sa place
var _avant_le_suivant := 0.0
var _avant_renfort := 0.0
var _finie := false


func _init(epreuves: Node3D, rang: int) -> void:
	name = "FouleDeCoin"
	_epreuves = epreuves
	_vagues = epreuves.get_parent()
	_rang = rang
	_fiche = epreuves.reglages()["foule"]
	_avant_renfort = float(_fiche["renfort_s"])
	for place in _places_autour(epreuves.centre(rang)):
		_a_creer.append({"sorte": place["sorte"], "ou": place["ou"], "sortie": null})


func vivants() -> Array:
	return _vivants.filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant())


## Ceux qui sont là, et ceux qui arrivent.
func combien() -> int:
	return vivants().size() + _a_creer.size() + _sorties.size()


func _physics_process(delta: float) -> void:
	if _finie:
		return
	_vivants.assign(vivants())
	_rendre_les_places(delta)
	if not _a_creer.is_empty():
		_creer(_a_creer.pop_front())
	for sortie: SortieDeTerre in _sorties.duplicate():
		sortie.reste -= delta
		if sortie.reste <= 0.0:
			_sorties.erase(sortie)
			_a_creer.append({"sorte": sortie.sorte, "ou": sortie.global_position, "sortie": sortie})
	_avant_renfort -= delta
	if _avant_renfort <= 0.0 and combien() < int(_fiche["renfort_sous"]):
		_annoncer_des_renforts()


# --- Venir ------------------------------------------------------------------------------

func _annoncer_des_renforts() -> void:
	_avant_renfort = float(_fiche["renfort_s"])
	var gardien: Node3D = _epreuves.gardien()
	for place in _places_autour(gardien.global_position if gardien != null else _epreuves.centre(_rang)):
		var sortie := SortieDeTerre.new(place["sorte"], {}, float(_fiche["annonce_s"]))
		sortie.position = place["ou"]
		_vagues.add_child(sortie)
		sortie.rougir(TACHE_M)
		_sorties.append(sortie)


# Une couronne autour de [param centre], sur un sol où l'on marche. Les rapides y sont
# répartis.
func _places_autour(centre: Vector3) -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	var nombre := int(_fiche["nombre"])
	var rapides := int(_fiche["rapides"])
	var depart := randf() * TAU
	for i in nombre:
		var loin := randf_range(AU_PLUS_PRES_M, float(_fiche["rayon_m"]))
		var point := centre + Vector3.FORWARD.rotated(Vector3.UP, depart + i * TAU / nombre) * loin
		var rapide := (i + 1) * rapides / nombre > i * rapides / nombre
		places.append({"sorte": Catalogue.reglages_vagues()["ennemi_rapide"] if rapide else ORDINAIRE,
			"ou": _vagues._navigation.au_plus_pres(_vagues._au_sol(point)) + Vector3.UP * 0.05})
	return places


func _creer(venu: Dictionary) -> void:
	var renfort: bool = venu["sortie"] != null
	var ennemi := Apparition.creer(venu["sorte"])
	ennemi.part_de_recompense = 0.0 if renfort else Assaut.part_de_recompense(_rang)
	ennemi.position = venu["ou"]
	ennemi.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	ennemi.set_meta("origine", "coin %d" % _rang)  # fichier de partie
	_vagues.add_child(ennemi)
	ennemi.distance_abandon = 0.0
	ennemi.renforcer(Assaut.vie_de(_rang), 1.0)
	_mettre_en_marche(ennemi)
	_regler_ses_coups(ennemi)
	_vivants.append(ennemi)
	_epreuves.garder_le_corps(ennemi)
	if renfort:
		venu["sortie"].queue_free()
		_sortir(ennemi)


func _mettre_en_marche(ennemi: CharacterBody3D) -> void:
	var centre: Vector3 = _epreuves.centre(_rang)
	var place := (ennemi.global_position - centre) * Vector3(1.0, 0.0, 1.0)
	ennemi.marche = MarcheDeCoin.new(ennemi, _epreuves.laisse(), place.limit_length(float(_fiche["rayon_m"])))
	ennemi.marche.aller(centre, _epreuves.d_ou_vient_le_heros())
	ennemi.marche.chasseur = true  # à sa place, il attend sans frapper dans le vide
	if ennemi.id_pnj == Catalogue.reglages_vagues()["ennemi_rapide"]:
		ennemi.marche.course *= float(Catalogue.reglages_vagues()["facteur_rapide"])


func _regler_ses_coups(ennemi: CharacterBody3D) -> void:
	var niveau: int = get_node("/root/Joueur").personnage.obtenir_niveau()
	ennemi.set_meta("coup", Danger.coup(_rang, niveau, ennemi.donnees["degats"]))
	ennemi.set_meta("special", false)
	ennemi.raretes_du_butin = Assaut.raretes_du_butin(_rang)
	ennemi.peut_frapper = prendre_une_place
	ennemi.coup_final = _vagues._coup_final


# Il monte du sol, dans la poussière.
func _sortir(ennemi: CharacterBody3D) -> void:
	var modele: Node3D = ennemi.modele_racine
	var debout := modele.position.y
	modele.position.y = debout - SOUS_TERRE_M
	modele.create_tween().tween_property(modele, "position:y", debout, SORTIR_S)
	Effets.poussiere_ronde(ennemi, 0.2, TACHE_M, 0.8)


# --- Frapper chacun son tour --------------------------------------------------------------

## Quelques-uns frappent à la fois, et jamais deux au même instant (comme dans une vague).
func prendre_une_place(ennemi: Node) -> bool:
	var a_la_fois := int(_fiche["attaquants"])
	if _avant_le_suivant > 0.0 or not _places.has(ennemi) and _places.size() >= a_la_fois:
		return false
	_places[ennemi] = ennemi.cadence_attaque
	_avant_le_suivant = Danger.CADENCE / a_la_fois * 0.9
	return true


func _rendre_les_places(delta: float) -> void:
	_avant_le_suivant -= delta
	for ennemi in _places.keys():
		_places[ennemi] -= delta
		if _places[ennemi] <= 0.0 or not is_instance_valid(ennemi) or not ennemi.est_vivant():
			_places.erase(ennemi)


# --- S'en aller ---------------------------------------------------------------------------

## Le gardien est tombé : tous tombent, et plus personne ne vient.
func disperser() -> void:
	_ne_plus_venir()
	vivants().map(faire_tomber)


## Il meurt sans que le héros l'ait frappé : la même récompense, mais ni ralenti, ni jauge du
## coup ultime (pouvoirs.gd).
static func faire_tomber(ennemi: Node) -> void:
	ennemi.set_meta(&"sans_jauge", true)
	ennemi.personnage.definir_pv(0)
	ennemi._mourir()


## Le coin se ferme sans que le gardien soit battu : ils ne sont plus là.
func retirer() -> void:
	_ne_plus_venir()
	for ennemi in vivants():
		_vagues._retirer(ennemi)
	_vivants.clear()


func _ne_plus_venir() -> void:
	_finie = true
	_a_creer.clear()
	for sortie in _sorties:
		sortie.queue_free()
	_sorties.clear()
