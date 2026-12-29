extends Node3D
## =============================================================================
## nuit.gd — Le grand siège : une nuit à tenir, actes 1 à 3
## =============================================================================
## L'attente (se préparer), les échelles (courir d'un poste à l'autre), le bélier (tenir la
## porte). Le héros va où il veut : on ne tient pas tout, on choisit ce qu'on perd. Mourir coûte
## du temps, pas la nuit. Trois postes éteints, ou la herse du second mur enfoncée : le mur est
## perdu, et la nuit recommence tant que la suite (actes 4 à 7) n'est pas là.
##
## Rien n'est écrit à l'écran : les feux, les cors et la cadence disent où aller.
## Réglages : data/mondes/grand_siege/nuit.json. Trace : « [siege] » dans le journal.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Armee := preload("res://scripts/grand_siege/armee.gd")
const Ciel := preload("res://scripts/grand_siege/ciel.gd")
const Poste := preload("res://scripts/grand_siege/poste.gd")
const Porte := preload("res://scripts/grand_siege/porte.gd")
const Belier := preload("res://scripts/grand_siege/belier.gd")
const Preparatifs := preload("res://scripts/grand_siege/preparatifs.gd")
const Effort := preload("res://scripts/grand_siege/effort.gd")
const Mission := preload("res://scripts/mission.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const POTERNE := preload("res://scenes/porte_battante.tscn")
const Monde := preload("res://scripts/monde/monde.gd")
const SOL := preload("res://scripts/grand_siege/sol.gdshader")
const DONNEES := "res://scripts/bdd/data/mondes/grand_siege/nuit.json"
const MONDE := "grand_siege"
const POTERNE_OU := Vector3(24, 0, -1.3)
const CLE_POTERNE := "la poterne du Verrou"
const GROUPE := &"grand_siege"

enum Acte { ATTENTE, ECHELLES, BELIER, TENU, PERDU }

signal acte_change(acte: Acte)
## Vrai : le mur a tenu jusqu'au bout de l'acte 3. Faux : il est perdu.
signal finie(tenu: bool)

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
var heure := 0.0
var acte := Acte.ATTENTE
var armee: Node3D
var ciel: Node3D
var porte: Node3D
var belier: Node3D
var preparatifs: Node3D
var effort: Node
var poterne: Node3D
var postes: Array[Node3D] = []
var herse: Node3D
var cible_herse: Node3D
var sol := ShaderMaterial.new()
## Combien d'ennemis debout au plus à la fois, depuis le début : lu par les tests.
var plus_grand_nombre := 0

var _vif: Node3D                      # tout ce qui repart de zéro avec la nuit
var _vivants: Array[CharacterBody3D] = []
var _hasard := RandomNumberGenerator.new()
var _cadence := 0.0
var _coups_de_cadence := 0
var _coup_age := 99.0
var _attente_echelle := 0.0
var _dernier := -1
var _belier_dans := 0.0
var _entrent := 0
var _entree_dans := 0.0
var _dehors := 0.0
var _poterne_ouverte := false
var _suite_dans := 0.0
var _voile: ColorRect
var _image_de_bruit: NoiseTexture2D


func _init() -> void:
	name = "GrandSiege"


func _ready() -> void:
	add_to_group(GROUPE)
	add_child(Forteresse.new())
	armee = Armee.new()
	armee.reglages = reglages["armee"]
	add_child(armee)
	var relief := Monde.image(MONDE, "relief.exr")
	relief.convert(Image.FORMAT_RH)  # une image à 32 bits ne se lisse pas partout
	var x := []
	for p: Dictionary in reglages["postes"]:
		x.append(float(p["x"]))
	armee.batir(ImageTexture.create_from_image(relief), Vector3(x[0], x[1], x[2]), float(reglages["belier"]["x"]))
	armee.frappe.connect(func() -> void: _coup_age = 0.0)
	effort = Effort.new()
	add_child(effort)
	_voiler()
	_installer()


## Le ciel, la pluie et la lune. À part : une image ou un test peut s'en passer.
func assombrir(monde: WorldEnvironment, soleil: DirectionalLight3D) -> void:
	ciel = Ciel.new()
	ciel.bruit = _bruit()
	# À l'abri : la grande salle, et le passage de la porte.
	ciel.toits.append(AABB(Vector3(-10, 0, 80), Vector3(20, 17, 34)))
	ciel.toits.append(AABB(Vector3(10, 0, -5.2), Vector3(4, 5, 7.4)))
	add_child(ciel)
	ciel.assombrir(monde, soleil)


## La matière mouillée du terrain (terrain_monde.gd) : ses flaques sautent avec la cadence.
func habiller_le_sol(terrain: Node3D) -> void:
	if sol.shader == null:
		sol.shader = SOL
		sol.set_shader_parameter("matieres", ImageTexture.create_from_image(Monde.image(MONDE, "matieres.png")))
		sol.set_shader_parameter("terre", preload("res://assets/matieres/terre.webp"))
		sol.set_shader_parameter("terre_relief", preload("res://assets/matieres/terre_relief.webp"))
		sol.set_shader_parameter("roche", preload("res://assets/matieres/roche.webp"))
		sol.set_shader_parameter("roche_relief", preload("res://assets/matieres/roche_relief.webp"))
		sol.set_shader_parameter("dalles", preload("res://assets/chateau_nord/pierre.webp"))
		sol.set_shader_parameter("dalles_relief", preload("res://assets/chateau_nord/pierre_relief.webp"))
		sol.set_shader_parameter("bruit", _bruit())
	terrain.habiller(sol)


func _bruit() -> Texture2D:
	if _image_de_bruit == null:
		var bruit := FastNoiseLite.new()
		bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		bruit.frequency = 0.012
		bruit.fractal_octaves = 4
		_image_de_bruit = NoiseTexture2D.new()
		_image_de_bruit.width = 512
		_image_de_bruit.height = 512
		_image_de_bruit.seamless = true
		_image_de_bruit.generate_mipmaps = true
		_image_de_bruit.noise = bruit
	return _image_de_bruit


## La hauteur du terrain, en mètres.
func hauteur(x: float, z: float) -> float:
	return Monde.hauteur(MONDE, x, z)


# --- Une nuit neuve --------------------------------------------------------------------

func _installer() -> void:
	var graine := int(reglages["graine"])
	if graine != 0:
		_hasard.seed = graine
	else:
		_hasard.randomize()
	_vif = Node3D.new()
	_vif.name = "Vif"
	add_child(_vif)
	postes.clear()
	for k in reglages["postes"].size():
		var poste := Poste.new()
		poste.nuit = self
		poste.rang = k
		poste.fiche = reglages["postes"][k]
		poste.position = Vector3(float(poste.fiche["x"]), 9.0, 0.0)
		poste.pris.connect(_compter_les_pris)
		_vif.add_child(poste)
		postes.append(poste)
	porte = Porte.new()
	porte.nuit = self
	porte.position = Vector3(float(reglages["belier"]["x"]), 0.0, float(reglages["porte"]["z"]))
	porte.tombee.connect(_ouvrir_a_l_armee)
	_vif.add_child(porte)
	belier = Belier.new()
	belier.nuit = self
	belier.parti.connect(func(_vaincu: bool) -> void: _belier_dans = float(reglages["belier"]["apres_perte_s"]))
	_vif.add_child(belier)
	var ou: Array = reglages["herse"]["ou"]
	herse = Forteresse.poser(_vif, "herse", Vector3(ou[0], float(ou[1]) + 4.4, ou[2]))
	var seuil := Node3D.new()
	seuil.position = Vector3(ou[0], ou[1], ou[2])
	_vif.add_child(seuil)
	cible_herse = CibleDeMission.poser(seuil, "la herse du second mur", int(reglages["herse"]["vie"]), 1.4)
	cible_herse.detruite.connect(func(_de: Node3D) -> void: _perdre("la herse du second mur est enfoncée"))
	poterne = POTERNE.instantiate()
	poterne.ouverture = Vector2(1.7, 2.35)
	poterne.battant = Forteresse.maille("poterne_battant")
	poterne.epaisseur = 1.0
	poterne.position = POTERNE_OU
	poterne.rotation_degrees.y = 180.0
	_vif.add_child(poterne)
	preparatifs = Preparatifs.new()
	preparatifs.nuit = self
	_vif.add_child(preparatifs)
	heure = 0.0
	_cadence = 0.0
	_coups_de_cadence = 0
	_attente_echelle = 0.0
	_dernier = -1
	_belier_dans = 0.0
	_entrent = 0
	_dehors = 0.0
	_poterne_ouverte = false
	armee.remettre()
	_passer(Acte.ATTENTE)
	noter("la nuit commence : %d soldats au loin" % armee.soldats)


func _ranger() -> void:
	effort.couper("la nuit recommence")
	for ennemi in vivants():
		ennemi.queue_free()
	_vivants.clear()
	Navigation.pour(self).fermer_passage(CLE_POTERNE)
	Navigation.pour(self).fermer_passage(Porte.CLE_CHEMIN)
	var barree: bool = preparatifs.fait("barricade")
	_vif.free()
	if barree:
		Navigation.refaire(self)  # la barricade n'est plus là : la cour se retraverse


func recommencer() -> void:
	_ranger()
	_installer()
	var heros := _heros()
	if heros != null:
		var ou: Array = reglages["depart"]
		heros.global_position = Vector3(ou[0], ou[1], ou[2])
		heros.velocity = Vector3.ZERO
		heros.reset_physics_interpolation()
		get_node("/root/Joueur").personnage.restaurer_tout()


# --- Ce que les autres demandent -------------------------------------------------------

func attente() -> bool:
	return acte == Acte.ATTENTE


func en_cours() -> bool:
	return acte < Acte.TENU


func belier_la() -> bool:
	return belier.la()


func vivants() -> Array[CharacterBody3D]:
	_vivants.assign(_vivants.filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant()))
	return _vivants


func place_libre() -> bool:
	return vivants().size() < int(reglages["debout_max"])


func noter(message: String) -> void:
	get_node("/root/Debug").noter("siege", "%d:%02d %s" % [int(heure) / 60, int(heure) % 60, message])


func son(nom: String, ou: Variant = null) -> void:
	var evenement: String = reglages["sons"].get(nom, "")
	if evenement != "":
		get_node("/root/Sons").jouer(evenement, ou)


func creer(id: String, ou: Vector3, origine: String) -> CharacterBody3D:
	var ennemi := Apparition.creer(id)
	ennemi.position = ou
	ennemi.set_meta("poste_bulle", true)  # il ne réapparaît pas (ennemi.gd)
	ennemi.set_meta("origine", "grand siège, %s" % origine)
	_vif.add_child(ennemi)
	_vivants.append(ennemi)
	plus_grand_nombre = maxi(plus_grand_nombre, vivants().size())
	return ennemi


func choisir_un_grimpeur() -> String:
	var ligne: Dictionary = reglages["grimpeurs"][0]
	for l: Dictionary in reglages["grimpeurs"]:
		if heure >= float(l["des_s"]):
			ligne = l
	var tous: Array[String] = []
	for id: String in ligne["ennemis"]:
		for i in int(ligne["ennemis"][id]):
			tous.append(id)
	return tous[_hasard.randi() % tous.size()]


## Il a pris pied sur le mur : il s'en prend au feu du poste, puis à ce qui reste à prendre.
func envoyer(ennemi: CharacterBody3D, poste: Node3D) -> void:
	var but: Node3D = poste.cible if poste != null and not poste.est_pris else _suivante(ennemi)
	var mission := Mission.donner(ennemi, but, {"repere_m": float(reglages["repere_m"])})
	mission.suivante = _suivante


func _suivante(_ennemi: Node3D) -> Node3D:
	if not porte.est_tombee():
		return porte.cible
	return cible_herse


# --- Le déroulement --------------------------------------------------------------------

func _passer(nouvel: Acte) -> void:
	acte = nouvel
	acte_change.emit(acte)


func _physics_process(delta: float) -> void:
	_coup_age += delta
	match acte:
		Acte.ATTENTE:
			heure += delta
			_attendre(delta)
		Acte.ECHELLES, Acte.BELIER:
			heure += delta
			_mener_les_echelles(delta)
			_mener_le_belier(delta)
			_faire_entrer(delta)
			_surveiller_la_poterne(delta)
			if acte < Acte.TENU and heure >= float(reglages["belier"]["fin_s"]):
				_tenir()
		Acte.PERDU:
			_suite_dans -= delta
			_voile.color.a = clampf(1.0 - (_suite_dans - 1.0) / 3.0, 0.0, 1.0)
			if _suite_dans <= 0.0:
				recommencer()
	if acte != Acte.PERDU and _voile.color.a > 0.0:
		_voile.color.a = maxf(_voile.color.a - delta * 0.6, 0.0)
	_voile.visible = _voile.color.a > 0.0


func _process(_delta: float) -> void:
	if sol.shader != null:
		sol.set_shader_parameter("horloge", armee.horloge())
		sol.set_shader_parameter("coup_age", _coup_age)
		sol.set_shader_parameter("coup_force", clampf(1.35 - armee.front / 140.0, 0.25, 1.0))
		sol.set_shader_parameter("front", armee.front)


# Des feux au fond de la gorge, ils avancent, s'arrêtent. Tout se tait. Puis la cadence.
func _attendre(delta: float) -> void:
	var a: Dictionary = reglages["attente"]
	if heure >= float(a["feux_s"]) and heure - delta < float(a["feux_s"]):
		armee.avancer(float(reglages["armee"]["arret_m"]), float(a["arret_s"]) - float(a["feux_s"]))
		noter("les premiers feux au fond de la gorge")
		son("cor_des_morts")
	if heure >= float(a["arret_s"]) + float(a["silence_s"]):
		_cadence -= delta
		if _cadence <= 0.0 and _coups_de_cadence < int(a["coups_de_cadence"]):
			_cadence = float(a["cadence_s"])
			_coups_de_cadence += 1
			armee.frapper_le_sol()
			son("cadence")
	if heure >= float(a["duree_s"]):
		_passer(Acte.ECHELLES)
		armee.avancer(float(reglages["armee"]["assaut_m"]), float(reglages["armee"]["assaut_en_s"]))
		noter("l'assaut commence ; préparé : %s" % ", ".join(preparatifs.faits))
		son("cor_du_mur")


func _mener_les_echelles(delta: float) -> void:
	_attente_echelle -= delta
	var actives := postes.filter(func(p: Node3D) -> bool: return p.echelle in [p.Echelle.FILE, p.Echelle.LEVEE, p.Echelle.POSEE]).size()
	var voulues := 2 if heure >= float(reglages["echelles"]["deux_des_s"]) and not belier.la() else 1
	if actives >= voulues or _attente_echelle > 0.0 or porte.est_tombee():
		return
	var libres := postes.filter(func(p: Node3D) -> bool: return p.libre())
	if libres.size() > 1:
		libres = libres.filter(func(p: Node3D) -> bool: return p.rang != _dernier)
	if libres.is_empty():
		return
	var choisi: Node3D = libres[_hasard.randi() % libres.size()]
	if belier.la():  # au plus loin de la porte : il faut choisir
		for p: Node3D in libres:
			if absf(p.position.x - porte.position.x) > absf(choisi.position.x - porte.position.x):
				choisi = p
	_dernier = choisi.rang
	choisi.dresser(int(reglages["echelles"]["grimpeurs"]))
	var pause: Array = reglages["echelles"]["pause_s"]
	_attente_echelle = _hasard.randf_range(pause[0], pause[1])


func _mener_le_belier(delta: float) -> void:
	var b: Dictionary = reglages["belier"]
	if heure < float(b["debut_s"]) or porte.est_tombee() or belier.la():
		return
	_belier_dans -= delta
	# Il faut le temps qu'il monte et qu'il frappe : sinon, plus de bélier.
	if _belier_dans <= 0.0 and heure < float(b["fin_s"]) - float(b["montee_s"]) - 20.0:
		if acte == Acte.ECHELLES:
			_passer(Acte.BELIER)
		belier.venir()


# La porte est tombée : trois d'un coup, puis un par un, vers la herse du second mur.
func _ouvrir_a_l_armee() -> void:
	_entrent = int(reglages["porte"]["entrent_d_abord"])
	_entree_dans = 1.5
	belier.repartir()
	var heros := _heros()
	# Jamais dans le dos du héros : s'il est dans la cour haute, la herse l'attend.
	if heros == null or heros.global_position.z < 43.0:
		_baisser_la_herse()


func _baisser_la_herse() -> void:
	var bas: float = reglages["herse"]["ou"][1]
	herse.create_tween().tween_property(herse, "position:y", bas, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	noter("la herse du second mur tombe")


func _faire_entrer(delta: float) -> void:
	if not porte.est_tombee():
		return
	_entree_dans -= delta
	if _entree_dans > 0.0 or not place_libre():
		return
	_entrent -= 1
	_entree_dans = 1.4 if _entrent > 0 else float(reglages["porte"]["entrent_s"])
	var x: float = porte.position.x + _hasard.randf_range(-1.2, 1.2)
	var ennemi := creer(choisir_un_grimpeur(), Vector3(x, hauteur(x, -13.0) + 0.1, -13.0), "par la porte")
	envoyer(ennemi, null)
	noter("un ennemi entre par la porte")


# Dehors par la poterne : passé un moment, la foule envoie du monde.
func _surveiller_la_poterne(delta: float) -> void:
	if poterne.ouverte != _poterne_ouverte:
		_poterne_ouverte = poterne.ouverte
		noter("la poterne %s" % ("s'ouvre" if _poterne_ouverte else "se ferme"))
		if _poterne_ouverte:
			Navigation.pour(self).ouvrir_passage(CLE_POTERNE, POTERNE_OU, Vector3(0, 0, 1.6), Vector3(0.75, 0, 0))
		else:
			Navigation.pour(self).fermer_passage(CLE_POTERNE)
	var heros := _heros()
	if heros == null or heros.global_position.z > -2.6 or heros.global_position.y > 4.0:
		_dehors = 0.0
		return
	var avant := _dehors
	_dehors += delta
	var limite := float(reglages["sortie"]["rentrer_s"])
	if avant < limite and _dehors >= limite:
		noter("la foule a vu le héros dehors")
		for i in int(reglages["sortie"]["poursuivants"]):
			if place_libre():
				var x := 16.0 + i * 3.0
				var ennemi := creer(choisir_un_grimpeur(), Vector3(x, hauteur(x, -20.0) + 0.1, -20.0), "sortie de la foule")
				ennemi.distance_abandon = 0.0
				ennemi.distance_detection = 60.0


func _compter_les_pris() -> void:
	if postes.all(func(p: Node3D) -> bool: return p.est_pris):
		_perdre("les trois postes sont pris")


func _perdre(pourquoi: String) -> void:
	if not en_cours():
		return
	noter("le mur est perdu : %s" % pourquoi)
	_passer(Acte.PERDU)
	_suite_dans = float(reglages["second_souffle_s"])
	son("cor_des_morts")
	finie.emit(false)


func _tenir() -> void:
	noter("le mur a tenu ; %d poste(s) pris, porte à %d coup(s) sur %d" % [
		postes.filter(func(p: Node3D) -> bool: return p.est_pris).size(), porte.coups, int(reglages["porte"]["coups"])])
	_passer(Acte.TENU)
	belier.repartir()
	armee.avancer(float(reglages["armee"]["arret_m"]), 20.0)
	son("cor_du_mur")
	finie.emit(true)


func _voiler() -> void:
	var couche := CanvasLayer.new()
	couche.layer = 50
	_voile = ColorRect.new()
	_voile.color = Color(0, 0, 0, 0)
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.visible = false
	couche.add_child(_voile)
	add_child(couche)


func _heros() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D
