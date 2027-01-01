extends "res://scripts/mondes/monde_visite.gd"
## =============================================================================
## labyrinthe.gd — Le labyrinthe de l'île : les murs bougent, sauf où passe le fil
## =============================================================================
## Ce que tous les mondes partagent (arrivée, ennemis, boss) est dans monde_visite.gd.
##
## La règle du lieu : passée la porte, le héros déroule un fil. À chaque mugissement, les
## murs rentrent sous terre ou en sortent, sauf autour des cases où passe le fil. On peut
## toujours aller jusqu'à la mer (murs.gd dit pourquoi).
##
## On arrive en haut d'une terrasse, au sud ; le portail de retour est de l'autre côté,
## sur le parvis. Le parvis est dégagé sur quarante mètres : il attend son boss.
##
## Le combat de Talos est en chantier : « combat » de talos.json choisit l'ancien (« parvis »)
## ou le nouveau (« chasse », scripts/mondes/talos/chasse.gd), et /talos passe de l'un à
## l'autre sur place. Pendant la chasse, le fil est rompu : seules les cases que le combat
## gèle (ses pièges) gardent leurs murs, et les murs s'écartent aussi de Talos.

const Murs := preload("res://scripts/mondes/labyrinthe/murs.gd")
const Fil := preload("res://scripts/mondes/labyrinthe/fil.gd")
const Decor := preload("res://scripts/mondes/labyrinthe/decor.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const TALOS := "res://scripts/bdd/data/mondes/labyrinthe/talos.json"
const COMBATS := {"parvis": "res://scripts/mondes/talos/talos.gd", "chasse": "res://scripts/mondes/talos/chasse.gd"}

const PREMIER := 5.0          # s après l'arrivée : on le voit d'en haut
const RONDE := 0.1            # s entre deux regards sur la mer
const LARGE_DE_LA_MER := 2400.0

var murs: Murs
var fil: Fil
var decor: Decor
## Le fil s'est rompu (la chasse de Talos) : il ne se déroule plus, et ne retient plus les murs.
var fil_rompu := false
## D'un mugissement à l'autre, en secondes ; 0 : ce que dit monde.json.
var rythme_des_murs := 0.0

var _avant := PREMIER
var _avant_ronde := 0.0
var _vus := {}                # salles déjà visitées


func _init() -> void:
	nom = "labyrinthe"
	reperes.merge({"parvis": "Parvis", "boss": "Boss"})


func _ready() -> void:
	batir_le_sol()
	_etendre_la_mer()
	var tirage := RandomNumberGenerator.new()
	tirage.randomize()
	murs = Murs.new()
	murs.name = "Murs"
	murs.tirage.randomize()
	add_child(murs)
	murs.batir(_donnees["plan"], _donnees["murs"], Decor.matiere("gres", Color(0.98, 0.90, 0.78)))
	murs.geler = _cases_du_fil
	murs.a_menager = _corps
	murs.marge_de = _marge
	murs.mugit.connect(_sur_mugissement)
	murs.bouge.connect(_sur_mouvement)
	decor = Decor.new()
	decor.name = "Decor"
	add_child(decor)
	decor.batir(_donnees["plan"], murs, terrain.hauteur, tirage)
	for buste in decor.bustes:
		buste.tourne.connect(func() -> void: noter("un des quatorze a tourné la tête"))
	fil = Fil.new()
	fil.name = "Fil"
	fil.preparer(_donnees["fil"], terrain.hauteur)
	add_child(fil)
	tracer_les_chemins()
	murs.commencer(navigation)


func entrer(heros: CharacterBody3D) -> void:
	super(heros)
	for buste in decor.bustes:
		buste.heros = heros
	Commandes.ajouter("talos", "labyrinthe : choisir le combat de Talos, chasse (le nouveau, en chantier) ou parvis (l'ancien)", _commande_talos)


func sortir(qui: CharacterBody3D) -> void:
	super(qui)
	for buste in decor.bustes:
		buste.heros = null
	Commandes.oublier("talos")


# --- Les deux combats de Talos --------------------------------------------------------

func _accueillir_le_boss() -> void:
	installer_le_combat(str(JSON.parse_string(FileAccess.get_file_as_string(TALOS)).get("combat", "parvis")))


## Pose ce combat à la place de celui qui est là : « parvis » ou « chasse ».
func installer_le_combat(lequel: String) -> void:
	if combat != null:
		combat.sortir(_heros)
		remove_child(combat)
		combat.queue_free()
	combat = load(COMBATS[lequel]).new()
	add_child(combat)
	combat.callv("installer", [self] + arene())
	noter("le combat de Talos : %s" % lequel)


func _commande_talos(mots: PackedStringArray) -> String:
	if mots.is_empty() or not COMBATS.has(mots[0]):
		return "/talos chasse ou /talos parvis"
	installer_le_combat(mots[0])
	return "Talos : %s. Il attend sur le parvis." % mots[0]


func arene() -> Array:
	return [$Parvis, $Boss, []]


# --- La règle -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _heros == null:
		return
	_avant -= delta
	if _avant <= 0.0:
		_avant = rythme_des_murs if rythme_des_murs > 0.0 else float(_donnees["murs"]["toutes_les_s"])
		murs.mugir()
	var ici := to_local(_heros.global_position)
	if not fil_rompu:
		_derouler(ici)
	_avant_ronde -= delta
	if _avant_ronde > 0.0:
		return
	_avant_ronde = RONDE
	if ici.y < float(_donnees["mer"]["y"]):
		repecher(float(_donnees["mer"]["part"]), "la mer")
	elif _heros.is_on_floor() and terrain.relief.pente(ici.x, ici.z) < 25.0 \
			and terrain.hauteur(ici.x, ici.z) > float(_donnees["plan"]["sol_m"]) - 0.5:
		_sur = _heros.global_position


func _derouler(ici: Vector3) -> void:
	var case := murs.case_de(ici.x, ici.z)
	if not fil.noue():
		if case < 0:
			return
		var porte := Monde.lieu(nom, "entree")
		fil.nouer(Vector2(porte["x"], porte["z"]))
		noter("le fil est noué à la porte")
	fil.suivre(Vector2(ici.x, ici.z))
	var salle := murs.salle(case)
	if case >= 0 and salle != "" and not _vus.has(salle):
		_vus[salle] = true
		noter("entre dans « %s »" % salle)


## Le fil se rompt : plus rien ne retient les murs, sauf ce que le combat gèle.
func rompre_le_fil() -> void:
	if fil_rompu:
		return
	fil_rompu = true
	fil.couper()
	noter("le fil se rompt : les murs bougent partout")


# Les cases du fil, et celle du héros s'il ne l'a pas encore. Le fil rompu : celles du combat.
func _cases_du_fil() -> Dictionary:
	if fil_rompu:
		return combat.cases_gelees() if combat != null and combat.has_method("cases_gelees") else {}
	var gelees := fil.cases(murs)
	if _heros != null:
		var ici := to_local(_heros.global_position)
		var case := murs.case_de(ici.x, ici.z)
		if case >= 0:
			gelees[case] = true
	return gelees


# Le héros d'abord : la poussière se lève près de lui. Le combat ajoute les siens (un géant).
func _corps() -> Array:
	var corps := [] if _heros == null else [_heros]
	if combat != null and combat.has_method("corps_a_menager"):
		corps += combat.corps_a_menager()
	return corps + ennemis.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant())


func _marge(corps: Node3D) -> float:
	return float(corps.get_meta("marge_des_murs", Murs.MARGE))


func _sur_mugissement() -> void:
	get_node("/root/Sons").jouer("mugissement", decor.to_global(Vector3(0, 20, 0)))
	noter("mugissement n° %d, %.0f m de fil" % [murs.tour, fil.longueur()])


func _sur_mouvement(combien: int) -> void:
	if _heros != null:
		get_node("/root/Sons").jouer("murs_qui_bougent", _heros.global_position)
	noter("%d murs bougent" % combien)


# --- Le décor -------------------------------------------------------------------------

# Le terrain commun s'arrête à 160 m : la mer, elle, va jusqu'à l'horizon.
func _etendre_la_mer() -> void:
	var eau := terrain.get_node("Eau") as MeshInstance3D
	var b := terrain.relief.largeur() / 2.0
	var l := LARGE_DE_LA_MER
	var large := Decor.nappe([Rect2(-l, -l, 2 * l, l - b), Rect2(-l, b, 2 * l, l - b),
		Rect2(-l, -b, l - b, 2 * b), Rect2(b, -b, l - b, 2 * b)], _mer_opaque(eau.material_override))
	large.name = "Large"
	large.position.y = float(_donnees["terrain"]["niveau_eau"])
	add_child(large)


# Au large il n'y a rien sous l'eau : une surface opaque, aux couleurs de l'autre, coûte moins.
func _mer_opaque(pres: ShaderMaterial) -> ShaderMaterial:
	var large := ShaderMaterial.new()
	large.shader = preload("res://scripts/mondes/labyrinthe/large.gdshader")
	for couleur: String in ["eau_claire", "eau_profonde"]:
		large.set_shader_parameter(couleur, pres.get_shader_parameter(couleur))
	return large
