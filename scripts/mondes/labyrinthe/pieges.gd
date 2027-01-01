extends Node3D
## =============================================================================
## pieges.gd — Où sont les pièges du labyrinthe pendant la chasse de Talos
## =============================================================================
## chasse.gd le pose au début du combat. Il lit data/mondes/labyrinthe/pieges.json, pose les
## premiers pièges, et en dévoile des neufs quand les murs ont fini de bouger : il en reste
## toujours « neufs_au_moins ». Un piège tient dans deux cases de couloir : son mécanisme au
## fond d'une impasse, sa dalle dans la case d'après ; tant qu'il n'a pas servi, leurs murs
## ne bougent plus (cases_gelees(), que murs.gd lit par labyrinthe.gd).

signal devoile(piege: Node3D)

const Piege := preload("res://scripts/mondes/labyrinthe/piege.gd")
const DONNEES := "res://scripts/bdd/data/mondes/labyrinthe/pieges.json"

var reglages: Dictionary
var pieges: Array[Piege] = []
var tirage := RandomNumberGenerator.new()

var _monde: Node3D
var _combat: Node
var _murs: Node3D
var _a_poser := 0
var _bougeaient := false
var _mouvements := 0


func preparer(monde: Node3D, combat: Node) -> void:
	name = "Pieges"
	_monde = monde
	_combat = combat
	_murs = monde.murs
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	tirage.randomize()


## Le combat commence : les pièges d'avant rentrent sous terre, « nombre » neufs se posent
## dès que les murs sont immobiles.
func recommencer() -> void:
	tout_retirer()
	_a_poser = int(reglages["nombre"])
	_mouvements = 0


func tout_retirer() -> void:
	for piege in pieges:
		if is_instance_valid(piege):
			piege.retirer()
	pieges.clear()
	_a_poser = 0


## Les cases dont les murs ne bougent pas : celles des pièges qui n'ont pas servi.
func cases_gelees() -> Dictionary:
	var gelees := {}
	for piege in pieges:
		if is_instance_valid(piege):
			for case in piege.cases:
				gelees[case] = true
	return gelees


func neufs() -> Array[Piege]:
	var trouves: Array[Piege] = []
	for piege in pieges:
		if is_instance_valid(piege) and piege.neuf():
			trouves.append(piege)
	return trouves


## Le piège neuf le plus proche de ce point du monde (x, z), ou null.
func le_plus_proche(ici: Vector2) -> Piege:
	var trouve: Piege = null
	for piege in neufs():
		if trouve == null or Vector2(piege.position.x, piege.position.z).distance_to(ici) < Vector2(trouve.position.x, trouve.position.z).distance_to(ici):
			trouve = piege
	return trouve


func _physics_process(_delta: float) -> void:
	if _combat == null or not _combat.en_cours():
		return
	var bougent: bool = _murs.en_mouvement()
	if bougent:
		_bougeaient = true
		return
	if _a_poser > 0:
		# Les premiers, tous ensemble.
		while _a_poser > 0:
			_a_poser -= 1
			_devoiler(false)
		_bougeaient = false
		return
	if not _bougeaient:
		return
	# Les murs viennent de s'arrêter : les usés rentrent, des neufs se dévoilent.
	_bougeaient = false
	_mouvements += 1
	for piege in pieges.duplicate():
		if not is_instance_valid(piege) or piege.etat == Piege.Etat.USE and piege.use_depuis > float(reglages["use_s"]):
			pieges.erase(piege)
			if is_instance_valid(piege):
				piege.retirer()
	var manque := int(reglages["neufs_au_moins"]) - neufs().size()
	if manque <= 0 and neufs().size() < int(reglages["nombre"]) and _mouvements % int(reglages["un_de_plus_tous_les"]) == 0:
		manque = 1
	for k in manque:
		_devoiler(true)


func _devoiler(le_dire: bool) -> Piege:
	var sortes := (reglages["sortes"] as Dictionary).keys().filter(func(s: String) -> bool: return reglages["sortes"][s]["prete"])
	var sorte: String = sortes[tirage.randi() % sortes.size()]
	var place := _chercher_une_place()
	if place.is_empty():
		get_node("/root/Debug").noter(Piege.JOURNAL, "aucune impasse libre pour un piège neuf : il attendra le prochain mouvement des murs")
		return null
	var piege := poser(sorte, place[0], place[1])
	if le_dire:
		_combat.dire_au_heros(str(reglages["textes"]["neuf"]), 5.0)
		devoile.emit(piege)
	return piege


## Pose un piège de cette sorte : le mécanisme au fond de la case [param fond], la dalle dans
## la case [param suivante]. Pour le combat, les essais et les images.
func poser(sorte: String, fond: int, suivante: int) -> Piege:
	var piege: Piege = (load(reglages["sortes"][sorte]["scene"]) as PackedScene).instantiate()
	var cases: Array[int] = [fond, suivante]
	piege.poser(_monde, _combat, sorte, reglages, _au_sol(fond), _au_sol(suivante), cases)
	pieges.append(piege)
	piege.arme.connect(func() -> void: _combat.dire_au_heros(("%s %s" % [reglages["textes"]["arme"], piege.fiche.get("conseil", "")]).strip_edges(), 6.0))
	piege.parti.connect(func(sous: String) -> void:
		if sous != "Talos":
			_combat.dire_au_heros(str(reglages["textes"]["sous_le_heros"]), 6.0))
	piege.use.connect(func(a_pris: bool) -> void:
		if not a_pris and piege.parti_sous == "Talos":
			_combat.dire_au_heros(str(reglages["textes"]["manque"]), 6.0))
	return piege


func _au_sol(case: int) -> Vector3:
	var m: Vector2 = _murs.milieu(case)
	return Vector3(m.x, _monde.hauteur(m.x, m.y), m.y)


# Une impasse de couloir et la case où elle débouche, libres, loin du héros et de Talos. Au
# hasard parmi celles qui sont le plus loin des autres pièges.
func _chercher_une_place() -> Array:
	var prises := cases_gelees()
	for piege in pieges:
		if is_instance_valid(piege):
			for case in piege.place:
				prises[case] = true  # un piège usé est encore là
	var interdits: Array[Vector2] = [_combat.ici()]
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var p := _monde.to_local(heros.global_position)
		interdits.append(Vector2(p.x, p.z))
	@warning_ignore("integer_division")
	var portes := [_murs.case_en(_murs.large / 2, 0), _murs.case_en(_murs.large / 2, _murs.long - 1)]
	var places := []
	for fond in _murs.large * _murs.long:
		if _murs.salle(fond) != "" or prises.has(fond) or fond in portes:
			continue
		var ouvertes: Array[int] = _murs.voisines(fond)
		if ouvertes.size() != 1:
			continue
		var suivante: int = ouvertes[0]
		if _murs.salle(suivante) != "" or prises.has(suivante) or suivante in portes or _murs.voisines(suivante).size() < 2:
			continue
		var loin := INF
		for point in interdits:
			loin = minf(loin, minf(point.distance_to(_murs.milieu(fond)), point.distance_to(_murs.milieu(suivante))))
		if loin < float(reglages["loin_du_heros_m"]):
			continue
		var des_autres := INF
		for piege in pieges:
			if is_instance_valid(piege):
				des_autres = minf(des_autres, Vector2(piege.position.x, piege.position.z).distance_to(_murs.milieu(fond)))
		places.append([fond, suivante, des_autres])
	if places.is_empty():
		return []
	places.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	return places[tirage.randi() % mini(places.size(), 4)]
