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

const Murs := preload("res://scripts/mondes/labyrinthe/murs.gd")
const Fil := preload("res://scripts/mondes/labyrinthe/fil.gd")
const Decor := preload("res://scripts/mondes/labyrinthe/decor.gd")

const PREMIER := 5.0          # s après l'arrivée : on le voit d'en haut
const RONDE := 0.1            # s entre deux regards sur la mer
const LARGE_DE_LA_MER := 2400.0

var murs: Murs
var fil: Fil
var decor: Decor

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


func sortir(qui: CharacterBody3D) -> void:
	super(qui)
	for buste in decor.bustes:
		buste.heros = null


func arene() -> Array:
	return [$Parvis, $Boss, []]


# --- La règle -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _heros == null:
		return
	_avant -= delta
	if _avant <= 0.0:
		_avant = float(_donnees["murs"]["toutes_les_s"])
		murs.mugir()
	var ici := to_local(_heros.global_position)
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


# Les cases du fil, et celle du héros s'il ne l'a pas encore.
func _cases_du_fil() -> Dictionary:
	var gelees := fil.cases(murs)
	if _heros != null:
		var ici := to_local(_heros.global_position)
		var case := murs.case_de(ici.x, ici.z)
		if case >= 0:
			gelees[case] = true
	return gelees


# Le héros d'abord : la poussière se lève près de lui.
func _corps() -> Array:
	var corps := [] if _heros == null else [_heros]
	return corps + ennemis.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant())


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
	var large := SurfaceTool.new()
	large.begin(Mesh.PRIMITIVE_TRIANGLES)
	large.set_normal(Vector3.UP)
	large.set_color(Color(0.5, 0.5, 1.0))
	var b := terrain.relief.largeur() / 2.0
	var l := LARGE_DE_LA_MER
	for r: Rect2 in [Rect2(-l, -l, 2 * l, l - b), Rect2(-l, b, 2 * l, l - b), Rect2(-l, -b, l - b, 2 * b), Rect2(b, -b, l - b, 2 * b)]:
		var coins := [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]
		for k: int in [0, 1, 2, 1, 3, 2]:
			large.add_vertex(Vector3(coins[k].x, 0.0, coins[k].y))
	var noeud := MeshInstance3D.new()
	noeud.name = "Large"
	noeud.mesh = large.commit()
	noeud.material_override = eau.material_override
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.position.y = float(_donnees["terrain"]["niveau_eau"])
	add_child(noeud)
