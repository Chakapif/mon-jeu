extends Node3D
## =============================================================================
## etals_pilles.gd — Une vague entrée au château vide les étals du marché, et les brûle
## =============================================================================
## Système « etals_pilles », carte d'essai ; réglages dans data/horloge_du_monde.json, clé
## « pillage ». Un étal par ligne d'« etals », sous le nom qu'il a dans le marché (marche.gd).
## vague_seule.gd choisit quand : un passage est ouvert, et personne ne l'arrête.
##
## Pillé, il brûle un moment, puis reste noirci. Le marchand est toujours là : il achète, il
## rend ce qu'on lui a vendu, mais ne vend plus que ce qu'il a sauvé (marchand.gd, piller()).
## Rien de ce qui est au héros n'est touché. L'étal se rebâtit avec du bois (a_reparer.gd),
## et il est de nouveau plein.
##
## Qui est pillé est écrit avec les marchands, dans la partie ; les coups reçus et la fin du
## feu, à la place des lieux vivants (Sauvegarde.lieux). La mort qui efface tout l'efface.

const AReparer := preload("res://scripts/a_reparer.gd")
const Flamme := preload("res://scripts/lieux/flamme.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const SYSTEME := "etals_pilles"
const GROUPE := &"etals_pilles"
const FUMEE := Color(0.5, 0.46, 0.43)
const BOIS_BRULE := preload("res://scripts/bois_brule.gdshader")
## Autour de la table : dessus, devant, et derrière elle sous l'auvent.
const FOYERS := [Vector3(-0.95, 0.9, 0.0), Vector3(0.75, 0.9, 0.15), Vector3(0.0, 0.05, 0.7), Vector3(-0.4, 1.5, -1.6), Vector3(1.0, 1.3, -2.0)]
const EFFONDRE_DEG := 4.0

var reglages: Dictionary
var etals := {}  # nom -> Etal


func _ready() -> void:
	name = "EtalsPilles"
	add_to_group(GROUPE)
	reglages = Catalogue.reglages_horloge()["pillage"]
	var marche := get_parent().get_node_or_null("Essais/Marche")
	for nom: String in reglages["etals"]:
		var corps := marche.get_node_or_null(nom) as Node3D if marche != null else null
		if corps != null and not corps.has_node("BlocTable"):
			continue  # l'ancien marché, sans le château réaliste : ses étals ne brûlent pas
		if corps == null:
			push_warning("horloge_du_monde.json, pillage : aucun étal « %s »" % nom)
			continue
		var etal := Etal.new()
		etal.name = nom
		etal.corps = corps
		etal.fiche = reglages["etals"][nom]
		etal.reglages = reglages
		add_child(etal)
		etals[nom] = etal


## L'étal encore debout le plus proche de [param depuis], comme ChateauFrappe.cible() : {} s'il
## n'en reste pas, ou là où ce système n'est pas.
static func cible(arbre: SceneTree, depuis: Vector3) -> Dictionary:
	var ici := arbre.get_first_node_in_group(GROUPE)
	var choix := {}
	for etal: Etal in ici.etals.values() if ici != null else []:
		if not etal.est_pille() and (choix.is_empty()
				or depuis.distance_squared_to(etal.global_position) < depuis.distance_squared_to(choix["point"])):
			choix = {"piece": etal, "nom": etal.fiche["nom"], "point": etal.global_position,
				"devant": Vector3(etal.fiche["devant"][0], etal.global_position.y, etal.fiche["devant"][1])}
	return choix


## Pour « /vague pillage » : le plus proche du héros brûle tout de suite.
func bruler_le_plus_proche(depuis: Vector3) -> String:
	var une := cible(get_tree(), depuis)
	if une.is_empty():
		return "Tous les étals ont déjà brûlé. Un clic droit les rebâtit, avec du bois."
	une["piece"].piller()
	return "Pillé et brûlé : %s." % une["nom"]


## L'étal d'un marchand mort (histoire/place_d_un_mort.gd) : rebâti sans le héros ni son bois, une
## fois le feu éteint. Celui qui a repris ses affaires (« reprend », personnages.json) a l'étal plein.
func remettre_debout(id_pnj: String) -> void:
	for etal: Etal in etals.values():
		if etal.fiche["marchand"] == id_pnj and etal.est_pille() and not etal.brule():
			etal.rebatir()
			get_node("/root/Sauvegarde").demander_sauvegarde()


class Etal extends Node3D:
	var corps: Node3D        # celui du marché
	var fiche: Dictionary    # sa ligne des réglages
	var reglages: Dictionary

	var _feu: Node3D
	var _charbon: ShaderMaterial

	func _ready() -> void:
		global_transform = corps.global_transform
		var table := corps.get_node("BlocTable") as CollisionShape3D
		var taille: Vector3 = (table.shape as BoxShape3D).size if table.shape is BoxShape3D else Vector3(2.0, 1.0, 1.0)
		# Au ras de la table : au-dessus, on clique encore sur le marchand.
		AReparer.poser(self, table.position, taille + Vector3.ONE * 0.1, {
			"nom": fiche["nom"], "objet": reglages["objet"], "son": "coupe_bois",
			"combien": func() -> int: return int(reglages["rebatir"]) if est_pille() and _feu == null else 0,
			"reparer": rebatir})
		if est_pille():
			_noircir(true)
			if _brule_encore():
				_allumer(table.position)

	func brule() -> bool:
		return _feu != null

	func est_pille() -> bool:
		return fiche["marchand"] in get_node("/root/Joueur").marchand.pilles

	## Comme une porte (chateau_frappe.gd). Renvoie vrai s'il vient d'être pillé.
	func encaisser(force: int, _point: Vector3, _direction: Vector3) -> bool:
		if est_pille():
			return false
		var memoire := _memoire()
		memoire["coups"] = int(memoire.get("coups", 0)) + force
		if int(memoire["coups"]) < int(reglages["coups"]):
			Poussiere.souffler(self, Vector3.UP, Vector3(1.4, 0.5, 0.6), 14, 1.6)
			return false
		piller()
		return true

	func piller() -> void:
		var perdus: int = get_node("/root/Joueur").marchand.piller(fiche["marchand"])
		_memoire()["coups"] = 0
		_memoire()["brule_s"] = _temps() + float(reglages["brule_s"])
		_noircir(true)
		_allumer((corps.get_node("BlocTable") as Node3D).position)
		get_node("/root/Debug").noter("pillage", "%s pillé et brûlé : %d articles perdus" % [fiche["nom"], perdus])
		get_node("/root/Sauvegarde").demander_sauvegarde()

	func rebatir() -> void:
		var joueur := get_node("/root/Joueur")
		joueur.marchand.rebatir(fiche["marchand"], joueur.quetes, joueur.personnage.arme_de_combat())
		_noircir(false)
		get_node("/root/Debug").noter("pillage", "%s rebâti" % fiche["nom"])

	func _process(_delta: float) -> void:
		if _feu != null and not _brule_encore():
			_eteindre()

	func _memoire() -> Dictionary:
		var lieux: Dictionary = get_node("/root/Sauvegarde").lieux
		if not lieux.has(SYSTEME):
			lieux[SYSTEME] = {"etape": "", "memoire": {}}
		var tout: Dictionary = lieux[SYSTEME]["memoire"]
		if not tout.get(str(name)) is Dictionary:
			tout[str(name)] = {}
		return tout[str(name)]

	# Le feu suit l'heure du monde : quitter ne l'éteint pas, une pause non plus.
	func _temps() -> float:
		var horloge := Horloge.de(self)
		return float(horloge.memoire["temps_s"]) if horloge != null else 0.0

	func _brule_encore() -> bool:
		var fin: Variant = _memoire().get("brule_s", 0.0)
		return (fin is float or fin is int) and _temps() < float(fin) and Horloge.de(self) != null

	func _allumer(ou: Vector3) -> void:
		if _feu != null:
			return
		_feu = Node3D.new()
		add_child(_feu)
		for foyer: Vector3 in FOYERS:
			Flamme.poser(_feu, ou * Vector3(1.0, 0.0, 1.0) + foyer, 2.3, 8.0)
		var fumee := Poussiere.preparer(Vector3(1.4, 0.3, 1.2), 44, 3.6, Vector3.UP * 2.4, 6.0, FUMEE)
		fumee.one_shot = false
		fumee.explosiveness = 0.0
		fumee.position = ou + Vector3.UP * 1.6
		_feu.add_child(fumee)
		_charbon.set_shader_parameter("braise", 1.0)
		fumee.emitting = true
		set_process(true)

	func _eteindre() -> void:
		for flamme: Node in _feu.get_children():
			if flamme is CPUParticles3D:
				flamme.emitting = false
			else:
				flamme.eteindre(2.0)
		create_tween().tween_method(func(v: float) -> void: _charbon.set_shader_parameter("braise", v), 1.0, 0.0, 12.0)
		get_tree().create_timer(6.0).timeout.connect(_feu.queue_free)
		_feu = null

	# En charbon, l'auvent troué, un peu affaissé. Ses collisions ne bougent pas.
	func _noircir(oui: bool) -> void:
		if _charbon == null:
			_charbon = ShaderMaterial.new()
			_charbon.shader = BOIS_BRULE
			_charbon.set_shader_parameter("pied", global_position)
		for vue: GeometryInstance3D in corps.find_children("*", "GeometryInstance3D", true, false):
			vue.material_override = _charbon if oui else null
		var etal := corps.get_node_or_null("Etal") as Node3D
		if etal != null:
			etal.rotation_degrees.z = EFFONDRE_DEG if oui else 0.0
		# Les marchandises posées dessus : emportées.
		for objet: Node in corps.get_children():
			if objet is Node3D and not objet is CollisionShape3D and str(objet.name) not in reglages["reste_debout"]:
				objet.visible = not oui
