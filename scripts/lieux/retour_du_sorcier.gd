extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## retour_du_sorcier.gd — Il revient, ouvre un portail vers un autre monde, et s'en va
## =============================================================================
## La foudre violette frappe un même endroit, de plus en plus près. Le sorcier en sort,
## lève son arme, le portail s'ouvre ; il le franchit et disparaît. Le portail reste un
## moment : le franchir mène dans l'un des mondes de « mondes » (data/lieux_vivants/
## sorcier.json), des noms de data/mondes.json, l'un après l'autre. Au retour, il se ferme.
##
## Rien n'est refait ici : le voyage est à mondes/passage_monde.gd, le portail à
## portail_crocs.gd, le corps du sorcier à boss_final/sorcier/corps_sorcier.gd. Tant que
## l'un d'eux n'est pas dans le jeu, l'ancien portail ou l'ancien sorcier le remplace.
##
## Brancher un boss : poser un Marker3D « Boss » dans la scène du monde ; son script
## l'y fait entrer dans entrer(heros), et retient le retour avec retour_permis().

const PassageMonde := "res://scripts/mondes/passage_monde.gd"
const PortailCrocs := "res://scripts/portail_crocs/portail_crocs.gd"
const PortailFoudre := preload("res://scripts/portail_foudre.gd")
const CorpsSorcier := "res://scripts/boss_final/sorcier/corps_sorcier.gd"
const AncienSorcier := preload("res://scripts/sorcier.gd")
const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
const VIOLET := Color(0.55, 0.3, 1.0)
const LOIN := 450.0  # m : plus loin que ça, on n'est plus sur la carte

var portail: Node3D
var sorcier: Node3D

var _marche: Tween
var _eclair_dans := 0.0
var _ouvert := false


func _preparer() -> void:
	portail = _nouveau_portail()
	portail.largeur = fiche["portail_m"][0]
	portail.hauteur = fiche["portail_m"][1]
	add_child(portail)
	portail.position.y = _au_sol(Vector3.ZERO)


func _nouveau_portail() -> Node3D:
	if ResourceLoader.exists(PortailCrocs):
		return (load(PortailCrocs) as GDScript).nouveau("vide")
	var ancien := PortailFoudre.new()
	ancien.couleur = VIOLET
	return ancien


func _entrer_dans(nouvelle: String, _avant: String) -> void:
	match nouvelle:
		"signe":
			_eclair_dans = 0.0
		"vient":
			_faire_venir()
		"ouvre":
			_lever_son_arme()
			_ouvrir_le_portail()
		"s_en_va":
			_marcher_vers(Vector3.ZERO, float(fiche["etapes"]["s_en_va"]["dure_s"][0]))
		"ouvert":
			_retirer_le_sorcier()
			if not _ouvert:  # la commande /lieu y mène tout droit
				_ouvrir_le_portail()
			noter("portail ouvert vers « %s »" % monde_suivant())
		"ferme":
			_ouvert = false
			portail.fermer()
		"absent", "bientot":
			_retirer_le_sorcier()
			if _ouvert:
				_ouvert = false
				portail.fermer()


func _vivre(delta: float) -> void:
	match etape:
		"signe":
			_faire_tomber_la_foudre(delta)
		"ouvert":
			if heros != null and dans_le_portail(heros.global_position):
				_partir()


## Le monde où mène le portail qui est là, ou le prochain.
func monde_suivant() -> String:
	# Un monde dont le système est éteint n'existe pas ici : on passe au suivant.
	var permis: Dictionary = load(PassageMonde).mondes()
	var mondes: Array = fiche["mondes"].filter(func(nom_du_monde: String) -> bool: return permis.has(nom_du_monde))
	return mondes[int(memoire.get("voyages", 0)) % mondes.size()]


func dans_le_portail(point: Vector3) -> bool:
	var ici := portail.to_local(point)
	return absf(ici.x) < portail.largeur * 0.4 and absf(ici.z) < 0.7 and ici.y > -1.0 and ici.y < portail.hauteur


# --- Le voyage ------------------------------------------------------------------------

func _partir() -> void:
	if not ResourceLoader.exists(PassageMonde) or not s_engager():
		return
	var passage: Node = (load(PassageMonde) as GDScript).de(heros)
	var ou := monde_suivant()
	# Devant le portail, et non dedans : au retour, il ne repart pas aussitôt.
	heros.global_position = portail.to_global(Vector3(0.0, 0.1, 2.5))
	if not passage.partir(heros, ou):
		se_degager(QUITTE)
		return
	noter("parti vers « %s »" % ou)
	passage.revenu.connect(func(qui: Node3D, d_ou: String) -> void:
		# Par le portail, il est encore là-bas quand le monde se referme ; mort, il est déjà ici.
		var a_pied := qui.global_position.distance_to(global_position) > LOIN
		noter("revenu de « %s »%s" % [d_ou, "" if a_pied else ", mort"])
		se_degager(GAGNE if a_pied else PERDU), CONNECT_ONE_SHOT)


# Mort là-bas, il peut y retourner : le portail reste. Revenu, il se ferme sur ce monde.
func _se_relacher(issue: String) -> void:
	if etape == "ouvert" and issue == GAGNE:
		memoire["voyages"] = int(memoire.get("voyages", 0)) + 1
		passer_a("ferme")


# --- Le sorcier -----------------------------------------------------------------------

func _faire_venir() -> void:
	_retirer_le_sorcier()
	if ResourceLoader.exists(CorpsSorcier):
		sorcier = (load(CorpsSorcier) as GDScript).new()
		sorcier.scale = Vector3.ONE * float(fiche["sorcier_m"]) / 2.0
	else:
		sorcier = AncienSorcier.new()
		sorcier.taille = float(fiche["sorcier_m"])
	add_child(sorcier)
	_poser(sorcier, fiche["il_arrive_m"])
	_foudre_sur(sorcier.global_position)
	_marcher_vers(_point(fiche["il_ouvre_m"]), float(fiche["etapes"]["vient"]["dure_s"][0]) - 0.6)


func _retirer_le_sorcier() -> void:
	if _marche != null:
		_marche.kill()
	if sorcier != null:
		sorcier.queue_free()
		sorcier = null


# Il ne vole ni ne traverse le sol : chaque pas est posé sur le terrain.
func _marcher_vers(but: Vector3, duree: float) -> void:
	if sorcier == null:
		return
	var de := sorcier.position
	sorcier.rotation.y = atan2(but.x - de.x, but.z - de.z)
	if sorcier is AncienSorcier:
		sorcier.jouer("Walk")
	else:
		sorcier.jouer("attente")  # ses jambes suivent ses pas
	_marche = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_marche.tween_method(func(part: float) -> void:
		var ici := de.lerp(but, part)
		sorcier.position = Vector3(ici.x, _au_sol(ici), ici.z), 0.0, 1.0, maxf(duree, 0.1))
	_marche.tween_callback(func() -> void:
		if sorcier is AncienSorcier:
			sorcier.jouer("Idle_Weapon"))


func _lever_son_arme() -> void:
	if sorcier == null:
		return
	sorcier.rotation.y = atan2(-sorcier.position.x, -sorcier.position.z)
	sorcier.tenir_le_geste()


func _ouvrir_le_portail() -> void:
	_ouvert = true
	portail.ouvrir()


# --- Le ciel --------------------------------------------------------------------------

# De loin en loin, puis coup sur coup : on a le temps de lever les yeux et d'y courir.
func _faire_tomber_la_foudre(delta: float) -> void:
	_eclair_dans -= delta
	if _eclair_dans > 0.0:
		return
	var part := clampf(depuis / maxf(float(fiche["etapes"]["signe"]["dure_s"][1]), 0.1), 0.0, 1.0)
	_eclair_dans = lerpf(float(fiche["eclairs_s"][0]), float(fiche["eclairs_s"][1]), part)
	var ecart := Vector2.from_angle(tirage.randf() * TAU) * lerpf(float(fiche["eclairs_a_m"]), 0.5, part)
	_foudre_sur(to_global(Vector3(ecart.x, _au_sol(Vector3(ecart.x, 0.0, ecart.y)), ecart.y)))


func _foudre_sur(ou: Vector3) -> void:
	FoudreDuCiel.tomber(self, ou + Vector3(tirage.randf_range(-9.0, 9.0), 60.0, tirage.randf_range(-9.0, 9.0)), ou, VIOLET)
	get_node("/root/Sons").jouer("foudre", ou)


# --- Places ---------------------------------------------------------------------------

func _point(ecart: Array) -> Vector3:
	return Vector3(ecart[0], 0.0, ecart[1])


func _poser(noeud: Node3D, ecart: Array) -> void:
	var ici := _point(ecart)
	noeud.position = Vector3(ici.x, _au_sol(ici), ici.z)


# La hauteur du sol à cette place du lieu, dans son repère.
func _au_sol(ici: Vector3) -> float:
	var y: Variant = sol(to_global(ici))
	return 0.0 if y == null else y - global_position.y
