extends Node3D
## =========================================================================
## bulle_ennemis.gd — Les ennemis n'existent que près du joueur
## =========================================================================
## Un « poste » est un ennemi quelque part sur la carte : ceux posés dans
## main.tscn, plus ceux de postes_ennemis.json (voir outils/placer_ennemis.gd).
## Seuls ceux de la bulle (bulle_monde.gd) sont dans la scène, créés un par
## image. Des autres, il ne reste que leurs données : points de vie, mort ou
## vivant, temps avant réapparition. La distance seule compte, jamais la caméra.
##
## La grande carte lit obtenir_postes() (nœud du groupe "postes_ennemis").

const Bulle := preload("res://scripts/bulle_monde.gd")
const CorpsAuSol := preload("res://scripts/corps_au_sol.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const SCENE_ENNEMI := preload("res://scenes/ennemi.tscn")
const CHEMIN_POSTES := "res://scripts/bdd/data/postes_ennemis.json"
## Un mort ne revient pas tant que le joueur est plus près (reapparition.gd).
const DISTANCE_RETOUR := 10.0
const DUREE_FONDU := 0.6  # secondes
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const Paysage := preload("res://scripts/lieux/paysage.gd")


## Un ennemi vient d'être créé à son poste.
signal apparu(nom: String, noeud: CharacterBody3D)


class Poste:
	var id_pnj: String
	var famille: String
	var nom: StringName
	var transforme: Transform3D
	var parent: Node
	var noeud: Node3D          # null tant qu'il est hors de la bulle
	var pv := -1               # -1 : en pleine forme
	var pv_max := 0            # sur combien : sa force peut avoir changé au retour
	var vivant := true
	var retour_dans := -1.0    # secondes avant de revivre (-1 : jamais)
	var cadavre_dans := 0.0
	var id_partie := ""        # fichier de partie : le même au retour dans la bulle
	var fuit := false          # chassé par faire_fuir(), jusqu'à laisser_revenir()
	var refuge := Vector3.ZERO
	var s_efface := false


var _postes: Array[Poste] = []
var _ressources: Array[Resource] = []  # gardées en mémoire : pas d'à-coup
var _joueur: Node3D
# Un poste vide ne bouge pas : tant que le héros n'a pas fait les mètres qui l'en séparent,
# il n'y a rien à y regarder. Les postes à suivre à chaque pas sont peu nombreux.
var _a_suivre: Array[Poste] = []  # ennemi présent, ou mort qui attend son retour
var _marge := 0.0                 # mètres avant d'atteindre le plus proche poste vide
var _ici_du_tour := Vector3.ZERO  # où était le héros au dernier tour complet
var _entree_du_tour := 0.0       # le rayon d'entrée de ce tour : s'il change, tout est à revoir
var _loin_des_yeux := 0.0      # m du joueur : plus près, on ne disparaît ni ne revient


func _ready() -> void:
	add_to_group("postes_ennemis")
	_charger_postes()


func _charger_postes() -> void:
	# Une carte peut poser certains ennemis ailleurs (Catalogue).
	var ailleurs := Catalogue.deplacements_ennemis().merged(MarcheVersLeNord.postes(), true)
	# Les ennemis posés à la main dans la scène sont des postes comme les autres.
	var poses := get_node_or_null("../Ennemis")
	if poses != null:
		for noeud: Node3D in poses.get_children():
			var nouvelle := _position_voulue(ailleurs, noeud.name)
			if nouvelle != Vector3.INF:
				noeud.deplacer_poste(nouvelle)
			var poste := _nouveau_poste(noeud.id_pnj, noeud.name, noeud.transform, poses)
			poste.noeud = noeud
			_suivre(poste)
	var fichier := Monde.fichier(CHEMIN_POSTES)
	var liste = JSON.parse_string(FileAccess.get_file_as_string(fichier))
	if liste == null:
		push_error("bulle_ennemis.gd : impossible de lire " + fichier)
		return
	for i in liste.size():
		var p: Dictionary = liste[i]
		# Les déplacements de la carte d'essai visent ses postes, pas ceux d'un monde.
		var nom := ("Poste%03d" if fichier == CHEMIN_POSTES else "Garde%03d") % i
		var ici := _position_voulue(ailleurs, nom)
		if ici == Vector3.INF:
			var y: float = p["y"] if p.has("y") else Monde.hauteur(Monde.ouvert, p["x"], p["z"])
			ici = Vector3(p["x"], y + 0.05, p["z"])
		ici.y += Paysage.bosse(ici.x, ici.z)
		_nouveau_poste(p["pnj"], nom, Transform3D(Basis(Vector3.UP, p["angle"]), ici), self)
	var renforts := Catalogue.renforts_ennemis()
	for i in renforts.size():
		var r: Dictionary = renforts[i]
		_nouveau_poste(r["pnj"], "Renfort%03d" % i, Transform3D(Basis(Vector3.UP, r["angle"]),
			Vector3(r["x"], r["y"] + 0.05, r["z"])), self)
	_precharger()


## Les ennemis d'un pays collé à la carte (pays_voisin.gd), une fois son sol posé. Leurs places
## sont celles du pays ; [param decalage] les met sur la carte.
func ajouter_un_pays(pays: String, liste: Array, decalage: Vector3) -> void:
	for i in liste.size():
		var p: Dictionary = liste[i]
		var ici := Vector3(p["x"], Monde.hauteur(pays, p["x"], p["z"]) + 0.05, p["z"]) + decalage
		_nouveau_poste(p["pnj"], "%s%03d" % [pays.capitalize(), i], Transform3D(Basis(Vector3.UP, p["angle"]), ici), self)
	_marge = 0.0  # à compter au prochain pas


# La position de remplacement du poste, ou Vector3.INF s'il n'en a pas.
func _position_voulue(ailleurs: Dictionary, nom: StringName) -> Vector3:
	var p: Array = ailleurs.get(String(nom), [])
	return Vector3(p[0], p[1] + 0.05, p[2]) if p.size() == 3 else Vector3.INF


## Change la place d'un poste avant que son ennemi existe (muraille.gd).
func deplacer(nom: StringName, ou: Vector3) -> void:
	for poste in _postes:
		if poste.nom == nom and poste.noeud == null:
			poste.transforme.origin = ou


func _nouveau_poste(id_pnj: String, nom: StringName, transforme: Transform3D,
		parent: Node) -> Poste:
	var poste := Poste.new()
	poste.id_pnj = id_pnj
	poste.famille = Catalogue.obtenir_pnj(id_pnj).get("famille", "")
	poste.nom = nom
	poste.transforme = transforme
	poste.parent = parent
	_postes.append(poste)
	return poste


# --- Des postes tenus par autre chose (points_tenus.gd) ------------------------------------

func ajouter_poste(id_pnj: String, nom: StringName, transforme: Transform3D) -> void:
	_nouveau_poste(id_pnj, nom, transforme, self)


## Ces postes n'existent plus sur cette carte.
func oublier_postes(noms: Array) -> void:
	for poste: Poste in _postes.filter(func(p: Poste) -> bool: return String(p.nom) in noms):
		if is_instance_valid(poste.noeud):
			poste.noeud.free()
		_postes.erase(poste)


## Son ennemi, mort ou vif, ou null hors de la bulle.
func noeud_de(nom: String) -> CharacterBody3D:
	var poste := _poste(nom)
	return poste.noeud if poste != null and is_instance_valid(poste.noeud) else null


## Il s'en va et ne revient pas. Déjà mort, son corps reste.
func congedier(nom: String) -> void:
	var poste := _poste(nom)
	if poste.vivant and is_instance_valid(poste.noeud):
		poste.noeud.free()
		poste.noeud = null
	poste.vivant = false
	poste.retour_dans = -1.0


## Un ennemi neuf à ce poste.
func ranimer(nom: String) -> void:
	var poste := _poste(nom)
	if is_instance_valid(poste.noeud):
		poste.noeud.free()
	poste.noeud = null
	poste.vivant = true
	poste.pv = -1
	poste.id_partie = ""


func _poste(nom: String) -> Poste:
	for poste in _postes:
		if String(poste.nom) == nom:
			return poste
	return null


func _precharger() -> void:
	var chemins := {}
	for poste in _postes:
		var donnees := Catalogue.obtenir_pnj(poste.id_pnj)
		chemins[donnees.get("modele", "")] = true
		for objet in donnees.get("equipement", []):
			chemins[objet["modele"]] = true
		chemins[donnees["attaque"].get("modele", "")] = true
		chemins[donnees["attaque"].get("effet_visuel", "")] = true
	chemins.erase("")
	for chemin in chemins:
		_ressources.append(load(chemin))


func obtenir_postes() -> Array:
	return _postes.map(func(p: Poste): return {
		"id_pnj": p.id_pnj, "famille": p.famille, "position": _position(p),
		"vivant": p.vivant, "charge": is_instance_valid(p.noeud)})


func _position(poste: Poste) -> Vector3:
	if is_instance_valid(poste.noeud) and poste.noeud.is_inside_tree():
		return poste.noeud.global_position
	return poste.transforme.origin


func _physics_process(delta: float) -> void:
	if _joueur == null or not is_instance_valid(_joueur):
		_joueur = get_tree().get_first_node_in_group("joueur") as Node3D
		if _joueur == null:
			return
	_mettre_a_jour([_joueur.global_position], delta)


## Pendant la visée, tout est en pause, ce nœud compris : longue_vue.gd demande elle-même
## les ennemis autour du point visé. Au retour du jeu, ils repartent.
func montrer_autour(point: Vector3) -> void:
	if is_instance_valid(_joueur):
		_marge = 0.0
		_mettre_a_jour([_joueur.global_position, point], 0.0)
		_marge = 0.0


# [param points] : là où les ennemis existent, le joueur d'abord. [param delta] nul : le
# jeu est en pause, aucun délai n'avance.
func _mettre_a_jour(points: Array[Vector3], delta: float) -> void:
	var complet := Bulle.distance_a_plat(points[0], _ici_du_tour) >= _marge or Bulle.entree_ennemis() != _entree_du_tour
	var postes := _postes if complet else _a_suivre
	if complet:
		_a_suivre = []
		_marge = INF
		_ici_du_tour = points[0]
		_entree_du_tour = Bulle.entree_ennemis()
	var a_creer: Poste = null
	var plus_proche := INF
	for poste in postes:
		var charge := is_instance_valid(poste.noeud)
		if complet and (charge or not poste.vivant):
			_a_suivre.append(poste)
		if not poste.vivant:
			if delta > 0.0:
				_attendre_le_retour(poste, delta, points[0])
				if poste.vivant:  # son poste est vide : à compter au prochain pas
					_marge = 0.0
			continue
		if poste.fuit:
			if charge and delta > 0.0:
				_conduire_au_refuge(poste, points[0])
			continue
		if not charge and _loin_des_yeux > 0.0 and Bulle.distance_a_plat(poste.transforme.origin, points[0]) < _loin_des_yeux:
			_marge = 0.0  # jamais sur le joueur : à revoir dès qu'il s'éloigne
			continue
		var distance := INF
		for point in points:
			distance = minf(distance, Bulle.distance_a_plat(_position(poste), point))
		if charge:
			if not Bulle.doit_charger(distance, true) and not _engage(poste.noeud):
				_retirer(poste)
				_marge = 0.0
			continue
		# Vidé depuis le dernier tour complet : il en faut un autre.
		_marge = minf(_marge, maxf(distance - Bulle.entree_ennemis(), 0.0)) if complet else 0.0
		if Bulle.doit_charger(distance, false) and distance < plus_proche:
			plus_proche = distance
			a_creer = poste
	if a_creer != null:
		_creer(a_creer, delta > 0.0)


## Un danger plus grand qu'eux (les deux dragons) : ceux dont le poste est à moins de
## [param rayon] mètres de [param centre] lâchent tout et courent hors de là, puis
## s'effacent à plus de [param loin_des_yeux] mètres du joueur. Ils ne meurent pas : ni
## expérience, ni butin, ni compte de quête. Rend combien étaient là.
func faire_fuir(centre: Vector3, rayon: float, loin_des_yeux: float) -> int:
	_loin_des_yeux = loin_des_yeux
	var partis := 0
	for poste in _postes:
		var ici := poste.transforme.origin
		if poste.fuit or not poste.vivant or Bulle.distance_a_plat(ici, centre) >= rayon:
			continue
		poste.fuit = true
		var dehors := (ici - centre) * Vector3(1, 0, 1)
		dehors = dehors.normalized() if dehors.length() > 0.5 else Vector3.FORWARD
		poste.refuge = centre + dehors * (rayon + 10.0)
		partis += int(is_instance_valid(poste.noeud))
	return partis


## Le danger est passé : chacun retrouve son poste, mais jamais sur le joueur.
func laisser_revenir() -> void:
	_marge = 0.0
	for poste in _postes:
		if not poste.fuit:
			continue
		poste.fuit = false
		if is_instance_valid(poste.noeud):
			poste.noeud.poste = poste.transforme.origin
			poste.noeud.distance_detection = poste.noeud.donnees["distance_detection"]


# Il court à son refuge par le retour au poste (ennemi.gd), sans plus voir personne. Un coup
# reçu l'arrête : on le lui redit.
func _conduire_au_refuge(poste: Poste, ici: Vector3) -> void:
	var noeud: Node3D = poste.noeud
	noeud.poste = Vector3(poste.refuge.x, noeud.global_position.y, poste.refuge.z)
	noeud.distance_detection = 0.0
	if noeud.etat != noeud.Etat.RETOUR and noeud.etat != noeud.Etat.TOUCHE:
		noeud.oublier_joueur()
		if noeud.etat == noeud.Etat.REPOS and Bulle.distance_a_plat(noeud.global_position, noeud.poste) > 1.0:
			noeud._changer_etat(noeud.Etat.RETOUR)
	if poste.s_efface or Bulle.distance_a_plat(noeud.global_position, noeud.poste) > 3.0 \
			or Bulle.distance_a_plat(noeud.global_position, ici) < _loin_des_yeux:
		return
	poste.s_efface = true
	var fondu := noeud.create_tween().set_parallel()
	for piece: GeometryInstance3D in noeud.modele_racine.find_children("*", "GeometryInstance3D", true, false):
		fondu.tween_property(piece, "transparency", 1.0, DUREE_FONDU)
	fondu.chain().tween_callback(func() -> void:
		poste.s_efface = false
		if poste.fuit and poste.vivant:
			_retirer.call_deferred(poste))


# Celui qui se bat, poursuit, est désigné ou qu'un tir suit reste, même loin.
func _engage(noeud: Node3D) -> bool:
	if noeud.etat in [noeud.Etat.POURSUITE, noeud.Etat.ATTAQUE, noeud.Etat.TOUCHE]:
		return true
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	if ciblage != null and ciblage.cible_actuelle() == noeud:
		return true
	# La hache lancée et les météores ne suivent personne : ils n'ont pas de cible.
	return get_tree().get_nodes_in_group("projectiles_joueur").any(func(tir) -> bool:
		var cible = tir.get("cible")
		return is_instance_valid(cible) and cible == noeud)


func _attendre_le_retour(poste: Poste, delta: float, ici: Vector3) -> void:
	if is_instance_valid(poste.noeud) and CorpsAuSol.garde(poste.noeud):
		poste.noeud = null  # le corps reste, même quand le héros s'éloigne ; le poste est libre
	if is_instance_valid(poste.noeud):
		poste.cadavre_dans -= delta
		var loin := not Bulle.doit_charger(
			Bulle.distance_a_plat(poste.noeud.global_position, ici), true)
		# Sans réapparition, le corps reste tant qu'il est dans la bulle.
		if loin or (poste.cadavre_dans <= 0.0 and poste.retour_dans >= 0.0):
			poste.noeud.free()
			poste.noeud = null
	if poste.retour_dans < 0.0:
		return
	poste.retour_dans = maxf(poste.retour_dans - delta, 0.0)
	if poste.retour_dans == 0.0 and not is_instance_valid(poste.noeud) \
			and Bulle.distance_a_plat(poste.transforme.origin, ici) >= DISTANCE_RETOUR:
		poste.vivant = true
		poste.pv = -1
		poste.id_partie = ""   # un nouvel ennemi, un nouveau numéro


# [param anime] faux : le jeu est en pause, il est tout de suite là, dans sa pose de repos.
func _creer(poste: Poste, anime := true) -> void:
	var noeud: Node3D = SCENE_ENNEMI.instantiate()
	noeud.id_pnj = poste.id_pnj
	noeud.name = poste.nom
	noeud.transform = poste.transforme
	if poste.id_partie != "":
		noeud.set_meta("id_partie", poste.id_partie)
		noeud.set_meta("apparu", true)
	poste.noeud = noeud
	poste.parent.add_child(noeud)
	_suivre(poste)
	apparu.emit(String(poste.nom), noeud)
	if poste.pv >= 0:
		var pv := poste.pv
		if noeud.pv_max != poste.pv_max:  # plus fort qu'avant : blessé de la même part
			pv = maxi(roundi(float(pv) * noeud.pv_max / poste.pv_max), 1)
		noeud.personnage.modifier_pv(pv - noeud.personnage.obtenir_pv())
	if not anime:
		noeud.lecteur.advance(0.0)
		return
	var fondu := noeud.create_tween().set_parallel()
	for piece: GeometryInstance3D in noeud.modele_racine.find_children("*", "GeometryInstance3D", true, false):
		piece.transparency = 1.0
		fondu.tween_property(piece, "transparency", 0.0, DUREE_FONDU)


## Le héros est redevenu faible : ceux qui sont là repartent entiers, à sa force du
## moment (elle est fixée à l'apparition). Recréés un par image, comme d'habitude.
func remettre_a_la_force() -> void:
	for poste in _postes:
		if not poste.vivant:
			continue
		if is_instance_valid(poste.noeud):
			poste.noeud.free()
			poste.noeud = null
		poste.pv = -1
	_marge = 0.0


func _suivre(poste: Poste) -> void:
	poste.noeud.set_meta("poste_bulle", true)
	poste.noeud.mort.connect(_sur_mort.bind(poste))
	poste.noeud.butin_pris.connect(_sur_butin_pris.bind(poste))


func _retirer(poste: Poste) -> void:
	# Un ennemi qui rentrait à son poste l'a, loin des yeux, déjà rejoint.
	var rentrait: bool = poste.noeud.etat == poste.noeud.Etat.RETOUR
	poste.pv = -1 if rentrait else poste.noeud.personnage.obtenir_pv()
	if poste.pv == poste.noeud.pv_max:
		poste.pv = -1
	poste.pv_max = poste.noeud.pv_max
	if poste.noeud.has_meta("apparu"):  # déjà dans le fichier de partie
		poste.id_partie = get_node("/root/Debug").id_de(poste.noeud)
	poste.noeud.free()
	poste.noeud = null


func _sur_butin_pris(poste: Poste) -> void:
	if is_instance_valid(poste.noeud):
		poste.cadavre_dans = minf(poste.cadavre_dans, poste.noeud.duree_cadavre)


func _sur_mort(poste: Poste) -> void:
	var delai: float = poste.noeud.reapparition
	poste.vivant = false
	poste.retour_dans = delai if delai > 0.0 else -1.0
	poste.cadavre_dans = minf(poste.noeud.duree_cadavre, delai)
