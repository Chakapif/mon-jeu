extends Node3D
## =============================================================================
## mine.gd — Ceux qui courent avec la mine, qu'on abat depuis le rempart
## =============================================================================
## Des morts sortent de l'armée, une charge sur l'épaule (un tonneau, une mèche qui fume), et
## courent au pied du pan de la mine. Chaque charge posée avance la brèche : le mur se fend, des
## pierres tombent. Chaque porteur tué la retarde, mais il en revient de plus en plus, et le retard
## gagné diminue à chaque vague : la brèche arrive toujours, au plus tard à « au_plus_tard_s ».
## Un porteur tué lâche sa charge : elle peut sauter là où elle tombe, et blesser les siens.
## Réglages : nuit.json, « suite », « mine », « porteurs » (PROVISOIRE). Trace : « [siege] ».
## Pour essayer : « /nuit mine », ou le bouton du moment « mine ».

const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const Mission := preload("res://scripts/mission.gd")
const Apparition := preload("res://scripts/apparition.gd")

var nuit: Node3D
var suite: Node3D

## Charges posées au pied du pan, porteurs sortis, tués, arrivés : lus par les tests.
var charges := 0
var sortis := 0
var tues := 0
var arrives := 0
var vagues := 0
## Secondes gagnées en abattant les porteurs.
var retard_gagne := 0.0
## L'heure où la dernière charge voulue est posée, ou -1 : la mèche est alors allumée.
var prete_a := -1.0

var _regles: Dictionary      # « mine »
var _p: Dictionary           # « porteurs »
var _prochaine := 0.0        # l'heure où part la vague suivante
var _a_partir: Array[float] = []  # les heures de départ de ceux de la vague en cours
var _courent: Array[Dictionary] = []  # {ennemi, charge, de, vers, t, duree, vague, rentre}
var _lachees: Array[Dictionary] = []  # {charge, dans, saute}
var _vu := 0.0               # l'heure à l'image d'avant : un saut d'heure se rattrape
var _crie := false
var _finie := false
var _repere: Node3D
var _fissures: Array[Decal] = []
var _fumee_dans := 0.0
var _par_terre: Array[Node3D] = []  # les charges posées ou lâchées, les pierres tombées
static var _image_fissure: ImageTexture


func _ready() -> void:
	name = "Mine"
	_regles = nuit.reglages["suite"]["mine"]
	_p = _regles["porteurs"]
	_prochaine = float(_p["debut_s"])
	_vu = nuit.heure
	_poser_les_fissures()


# --- Ce que les autres demandent -------------------------------------------------------

func _bonus() -> float:
	return float(_regles["retard_s"]) if nuit.brute_abattue else 0.0


## L'heure où le mur tombe : la mèche allumée, pas avant « chute_s » ; sinon « au_plus_tard_s ».
func chute_s() -> float:
	var tot := float(_regles["chute_s"]) + _bonus()
	var tard := float(_regles["au_plus_tard_s"]) + _bonus()
	if prete_a < 0.0:
		return tard
	return clampf(prete_a + float(_p["meche_s"]), tot, tard)


## Pourquoi le mur tombe maintenant : écrit au journal avec sa chute.
func pourquoi() -> String:
	var h: float = nuit.heure
	if h + 0.5 < chute_s():
		return "un moment d'essai le fait tomber avant l'heure (%d charge(s) posée(s))" % charges
	if prete_a >= 0.0:
		var dit := "%d charges posées, la mèche a brûlé %.0f s" % [charges, float(_p["meche_s"])]
		if prete_a + float(_p["meche_s"]) < chute_s() - 0.5:
			dit += ", pas avant %s" % _en_clair(chute_s())
		return dit
	return "l'heure la plus tardive est venue (%s) : %d charge(s) sur %d, %d porteur(s) abattu(s), mais ils ont creusé quand même" % [
		_en_clair(chute_s()), charges, int(_p["charges"]), tues]


## De 0 à 1 : ce qui est posé de ce qu'il faut.
func part() -> float:
	return clampf(float(charges) / float(_p["charges"]), 0.0, 1.0)


func porteurs() -> Array[CharacterBody3D]:
	var liste: Array[CharacterBody3D] = []
	for c: Dictionary in _courent:
		if is_instance_valid(c["ennemi"]) and c["ennemi"].est_vivant() and not c["rentre"]:
			liste.append(c["ennemi"])
	return liste


func pied() -> Vector3:
	var x := float(_p["pied"][0])
	var z := float(_p["pied"][1])
	return Vector3(x, nuit.hauteur(x, z), z)


# --- Chaque image ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if nuit == null or _finie:
		return
	var h: float = nuit.heure
	var saut := h - _vu > 1.0
	_vu = h
	_faire_courir(delta)
	_attendre_les_lachees(delta)
	if suite.mur_tombe:
		finir()
		return
	if nuit.acte < nuit.Acte.ECHELLES or nuit.acte > nuit.Acte.MINE:
		return
	if saut:
		_rattraper(h)
	if prete_a < 0.0 and _a_partir.is_empty() and h >= _prochaine:
		_lancer_une_vague()
	while not _a_partir.is_empty() and h >= _a_partir[0]:
		_a_partir.pop_front()
		_sortir_un_porteur()


# L'heure a sauté (un moment d'essai, « /nuit 6 ») : personne n'a tiré entre-temps.
func _rattraper(h: float) -> void:
	var avant := charges
	while prete_a < 0.0 and _prochaine + _course_s() <= h:
		var n := _taille(vagues)
		vagues += 1
		sortis += n
		arrives += n
		charges += n
		if charges >= int(_p["charges"]):
			prete_a = _prochaine + _course_s()
		_prochaine += float(_p["entre_vagues_s"])
	if charges != avant:
		_montrer_la_breche()
		nuit.noter("mine : l'heure a sauté, %d charge(s) posée(s) entre-temps, %d sur %d" % [charges - avant, charges, int(_p["charges"])])
		if prete_a >= 0.0:
			nuit.noter("mine : la mèche est allumée, brèche prévue à %s" % _en_clair(chute_s()))


func _taille(rang: int) -> int:
	var tailles: Array = _p["vagues"]
	return int(tailles[mini(rang, tailles.size() - 1)])


func _retard(rang: int) -> float:
	var liste: Array = _p["retard_par_tue_s"]
	return float(liste[mini(rang, liste.size() - 1)])


func _course_s() -> float:
	return (float(_p["depart_m"]) + float(_p["pied"][1])) / float(_p["vitesse_m_s"])


func _lancer_une_vague() -> void:
	var n := _taille(vagues)
	for i in n:
		_a_partir.append(nuit.heure + i * float(_p["entre_porteurs_s"]))
	vagues += 1
	_prochaine = nuit.heure + float(_p["entre_vagues_s"])
	nuit.noter("mine : vague %d, %d porteur(s) sortent de l'armée ; la suivante à %s" % [vagues, n, _en_clair(_prochaine)])
	if not _crie:
		_crier()


# Les défenseurs l'ont vu les premiers : ils crient, et la minimap montre l'endroit.
func _crier() -> void:
	_crie = true
	var cri: String = _p["cri"]
	nuit.etat_porte.dire(cri)
	nuit.noter("cri des défenseurs : « %s »" % cri.replace("\n", " "))
	nuit.son("cri_de_la_mine", pied())
	nuit.alerter(pied())
	_repere = Node3D.new()
	_repere.name = "RepereDeLaMine"
	_repere.set_meta("signe", str(_p["repere"]))
	_repere.add_to_group("but_histoire")  # vue_carte.gd : un signe sur la minimap, au bord s'il est loin
	add_child(_repere)
	_repere.global_position = pied()
	nuit.noter("repère de la mine sur la minimap : x %.0f z %.0f" % [_repere.global_position.x, _repere.global_position.z])


func _sortir_un_porteur() -> void:
	var hasard: RandomNumberGenerator = nuit.hasard
	var ecart := float(_p["ecart_x_m"])
	var x0: float = float(_p["pied"][0]) + hasard.randf_range(-ecart, ecart)
	var z0: float = -minf(float(_p["depart_m"]), nuit.armee.front - 2.0)
	var large := float(_p["pied_large_m"])
	var x1: float = float(_p["pied"][0]) + hasard.randf_range(-large, large)
	var z1 := float(_p["pied"][1])
	var de := Vector3(x0, nuit.hauteur(x0, z0) + 0.05, z0)
	var vers := Vector3(x1, nuit.hauteur(x1, z1) + 0.05, z1)
	var ennemi := Apparition.creer(str(_p["pnj"]))
	ennemi.position = de
	ennemi.set_meta("poste_bulle", true)  # il ne réapparaît pas (ennemi.gd)
	ennemi.set_meta("origine", "grand siège, porteur de la mine")
	add_child(ennemi)
	ennemi.renforcer(float(_p["vie"]), 1.0)
	ennemi.set_physics_process(false)  # il court où on lui dit, sans se battre
	ennemi.encaisse_debout = true       # touché, il court encore
	ennemi.distance_detection = 0.0
	ennemi.rotation.y = atan2(vers.x - de.x, vers.z - de.z)
	ennemi._jouer(ennemi.anim_poursuite)
	var charge := _tonneau()
	ennemi.add_child(charge)
	charge.position = Vector3(0.0, float(_p["charge_haut_m"]), 0.0)
	var course := {"ennemi": ennemi, "charge": charge, "de": de, "vers": vers, "t": 0.0,
		"duree": de.distance_to(vers) / float(_p["vitesse_m_s"]), "vague": vagues - 1, "rentre": false}
	_courent.append(course)
	ennemi.mort.connect(_tombe.bind(course))
	sortis += 1
	nuit.noter("mine : un porteur de la mine sort (vague %d), de x %.0f z %.0f vers le pied du pan, %d de vie" % [vagues, de.x, de.z, ennemi.pv_max])


# Un tonneau cerclé de fer et sa mèche qui brûle : on le voit de loin, la nuit.
func _tonneau() -> Node3D:
	var tonneau := Node3D.new()
	tonneau.name = "Charge"
	var bois := StandardMaterial3D.new()
	bois.albedo_color = Color(0.33, 0.22, 0.13)
	bois.roughness = 0.9
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color(0.12, 0.12, 0.13)
	fer.metallic = 0.6
	fer.roughness = 0.5
	for moitie: Array in [[0.0, 0.2, 0.25], [0.3, 0.25, 0.2]]:  # renflé au milieu
		var douve := CylinderMesh.new()
		douve.bottom_radius = moitie[1]
		douve.top_radius = moitie[2]
		douve.height = 0.3
		douve.radial_segments = 12
		douve.material = bois
		_morceau(tonneau, douve, Vector3(0, moitie[0] + 0.15, 0))
	for y: float in [0.07, 0.53]:
		var cercle := CylinderMesh.new()
		cercle.bottom_radius = 0.225
		cercle.top_radius = 0.225
		cercle.height = 0.045
		cercle.radial_segments = 12
		cercle.material = fer
		_morceau(tonneau, cercle, Vector3(0, y, 0))
	var meche := CylinderMesh.new()
	meche.top_radius = 0.012
	meche.bottom_radius = 0.018
	meche.height = 0.22
	meche.material = fer
	_morceau(tonneau, meche, Vector3(0.05, 0.7, 0)).rotation.z = -0.35
	# La lueur de la mèche : elle éclaire le tonneau et le sol autour, on la suit de loin dans la nuit.
	Flamme.poser(tonneau, Vector3(0.09, 0.82, 0), float(_p["lueur"][0]), float(_p["lueur"][1]), float(_p["lueur"][2]))
	return tonneau


func _morceau(parent: Node3D, maille: Mesh, ou: Vector3) -> MeshInstance3D:
	var vue := MeshInstance3D.new()
	vue.mesh = maille
	vue.position = ou
	parent.add_child(vue)
	return vue


func _faire_courir(delta: float) -> void:
	_fumee_dans -= delta
	var fumer := _fumee_dans <= 0.0
	if fumer:
		_fumee_dans = 0.5
	for c: Dictionary in _courent.duplicate():
		var ennemi = c["ennemi"]
		if not is_instance_valid(ennemi) or not ennemi.est_vivant():
			_courent.erase(c)
			continue
		c["t"] += delta / maxf(c["duree"], 0.1)
		var t: float = minf(c["t"], 1.0)
		var ou: Vector3 = c["de"].lerp(c["vers"], t)
		ennemi.position = Vector3(ou.x, nuit.hauteur(ou.x, ou.z) + 0.05, ou.z)
		if fumer and is_instance_valid(c["charge"]):
			Poussiere.souffler(self, c["charge"].global_position + Vector3(0.1, 0.9, 0), Vector3(0.04, 0.04, 0.04), 2, 0.35, Vector3.UP * 0.9, 1.3)
		if t < 1.0:
			continue
		if c["rentre"]:
			_courent.erase(c)
			ennemi.queue_free()
		else:
			_poser(c)


# Arrivé au pied du pan : la charge est posée, il repart à l'armée.
func _poser(c: Dictionary) -> void:
	var ennemi: CharacterBody3D = c["ennemi"]
	var charge: Node3D = c["charge"]
	charge.reparent(self)
	_par_terre.append(charge)
	charge.global_position = ennemi.global_position + Vector3(nuit.hasard.randf_range(-0.4, 0.4), 0.0, 0.3)
	charge.rotation = Vector3.ZERO
	c["charge"] = null
	charges += 1
	arrives += 1
	nuit.noter("mine : un porteur arrive au pied du pan, charge posée : %d sur %d" % [charges, int(_p["charges"])])
	_montrer_la_breche()
	if prete_a < 0.0 and charges >= int(_p["charges"]):
		prete_a = nuit.heure
		nuit.noter("mine : la mèche est allumée, brèche prévue à %s" % _en_clair(chute_s()))
	c["rentre"] = true
	c["de"] = c["vers"]
	c["vers"] = Vector3(c["vers"].x, 0.0, -float(_p["depart_m"]))
	c["t"] = 0.0
	ennemi.rotation.y += PI


# Abattu : la mine prend du retard, s'il portait encore sa charge. Elle tombe là, et peut sauter.
func _tombe(c: Dictionary) -> void:
	var ennemi: CharacterBody3D = c["ennemi"]
	if c["rentre"]:
		nuit.noter("mine : un porteur tué en rentrant, sans sa charge : pas de retard")
		return
	tues += 1
	var gagne := 0.0
	if prete_a < 0.0:
		gagne = _retard(c["vague"])
		_prochaine += gagne
		retard_gagne += gagne
	nuit.noter("mine : un porteur tué à x %.1f z %.1f, à %.0f m du pied du pan (vague %d) : %.0f s de gagnées, %.0f s en tout, la vague suivante à %s ; %d tué(s)" % [
		ennemi.global_position.x, ennemi.global_position.z, ennemi.global_position.distance_to(pied()), int(c["vague"]) + 1, gagne, retard_gagne, _en_clair(_prochaine), tues])
	var charge: Node3D = c["charge"]
	c["charge"] = null
	if not is_instance_valid(charge):
		return
	var sol := ennemi.global_position
	charge.reparent(self)
	_par_terre.append(charge)
	charge.global_position = Vector3(sol.x + 0.4, nuit.hauteur(sol.x + 0.4, sol.z), sol.z)
	charge.rotation = Vector3(0, 0, PI / 2)  # couchée
	var l: Dictionary = _p["lachee"]
	var saute: bool = nuit.hasard.randf() < float(l["saute_part"])
	var apres: Array = l["apres_s"]
	_lachees.append({"charge": charge, "dans": nuit.hasard.randf_range(apres[0], apres[1]), "saute": saute})
	nuit.noter("mine : charge lâchée, %s" % ("la mèche brûle encore" if saute else "la mèche s'éteint dans la boue"))


func _attendre_les_lachees(delta: float) -> void:
	for l: Dictionary in _lachees.duplicate():
		l["dans"] -= delta
		if l["dans"] > 0.0:
			continue
		_lachees.erase(l)
		var charge: Node3D = l["charge"]
		if not is_instance_valid(charge):
			continue
		if l["saute"]:
			_sauter(charge.global_position)
			charge.queue_free()
		else:
			for feu in charge.get_children():
				if feu is Flamme:
					feu.force = 0.0


# La charge lâchée saute : elle blesse ceux qui sont autour, les siens d'abord.
func _sauter(ou: Vector3) -> void:
	var l: Dictionary = _p["lachee"]
	var rayon := float(l["souffle_m"])
	Poussiere.souffler(self, ou + Vector3(0, 0.8, 0), Vector3(1.2, 0.8, 1.2), 22, 2.6, Vector3.UP * 3.0, 3.2)
	var eclair := OmniLight3D.new()
	eclair.light_color = Color(1.0, 0.62, 0.3)
	eclair.light_energy = 9.0
	eclair.omni_range = rayon * 2.5
	add_child(eclair)
	eclair.global_position = ou + Vector3(0, 1.0, 0)
	var eteindre := create_tween()
	eteindre.tween_property(eclair, "light_energy", 0.0, 0.6)
	eteindre.tween_callback(eclair.queue_free)
	nuit.son("charge_saute", ou)
	var touches := 0
	var autour: Array = nuit.vivants().duplicate()
	autour.append_array(porteurs())
	for ennemi: CharacterBody3D in autour:
		if is_instance_valid(ennemi) and ennemi.est_vivant() and ennemi.global_position.distance_to(ou) < rayon:
			Mission.blesser(ennemi, maxi(roundi(ennemi.pv_max * float(l["part_ennemis"])), 1), "une charge de la mine", "le souffle")
			touches += 1
	var heros: CharacterBody3D = nuit.heros()
	if heros != null and heros.global_position.distance_to(ou) < rayon:
		get_node("/root/Debug").annoncer_attaque("une charge de la mine", "souffle")
		heros.get_node("CombatJoueur").recevoir_part_de_vie(float(l["part_heros"]), "une charge de la mine")
		nuit.noter("mine : la charge lâchée a pris le héros")
	nuit.noter("mine : une charge lâchée saute à x %.0f z %.0f, %d des leurs dans le souffle" % [ou.x, ou.z, touches])


# --- La brèche qui avance --------------------------------------------------------------

# Une fissure par charge voulue, cachée : chaque charge posée en montre une, de plus en plus haut.
func _poser_les_fissures() -> void:
	if _image_fissure == null:
		_image_fissure = _dessiner_une_fissure()
	var pan: Node3D = suite.pan()
	var n := int(_p["charges"])
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 4021
	for k in n:
		var dehors := k % 3 != 2  # deux sur trois dehors, au-dessus des charges ; une dans la cour
		var haut: float = lerpf(-0.3, 6.5, float(k) / maxf(n - 1, 1)) if dehors else lerpf(1.0, 7.0, float(k) / maxf(n - 1, 1))
		var fissure := Decal.new()
		fissure.texture_albedo = _image_fissure
		var taille: float = 2.6 + 0.35 * k
		fissure.size = Vector3(taille, 1.2, taille * 1.3)
		fissure.normal_fade = 0.35
		fissure.modulate = Color(1, 1, 1, 0)
		# Projetée dans le mur (son -y local), tournée sur elle-même dans le plan du mur.
		fissure.basis = Basis(Vector3.RIGHT, -PI / 2 if dehors else PI / 2) * Basis(Vector3.UP, tirage.randf_range(-0.6, 0.6))
		add_child(fissure)
		fissure.global_position = pan.global_position + Vector3(tirage.randf_range(-3.5, 3.5), haut, -2.2 if dehors else 2.2)
		fissure.visible = false
		_fissures.append(fissure)


func _montrer_la_breche() -> void:
	for k in _fissures.size():
		var f := _fissures[k]
		if k < charges and not f.visible:
			f.visible = true
			create_tween().tween_property(f, "modulate:a", 1.0, 1.2)
			_pierres(k)
	nuit.noter("mine : la brèche avance, %d %% ; brèche prévue au plus tard à %s" % [roundi(100.0 * part()), _en_clair(chute_s())])


# Des pierres se détachent du haut du pan, et un peu de poussière.
func _pierres(rang: int) -> void:
	var pan: Node3D = suite.pan()
	for i in 2:
		var x: float = pan.global_position.x + nuit.hasard.randf_range(-4.5, 4.5)
		var pierre := Forteresse.vue("gravats_petit")
		pierre.name = "Pierre%d_%d" % [rang, i]
		pierre.scale = Vector3.ONE * 0.12
		add_child(pierre)
		_par_terre.append(pierre)
		pierre.global_position = Vector3(x, 9.3, -2.4)
		var sol: float = nuit.hauteur(x, -4.6)
		var chute := create_tween()
		chute.tween_property(pierre, "global_position", Vector3(x + nuit.hasard.randf_range(-0.6, 0.6), sol, -4.6), 1.1) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(0.3 * i)
		chute.parallel().tween_property(pierre, "rotation", Vector3(nuit.hasard.randf_range(-3, 3), 0, nuit.hasard.randf_range(-3, 3)), 1.1).set_delay(0.3 * i)
		Poussiere.souffler(self, Vector3(x, 9.0, -2.5), Vector3(0.7, 0.3, 0.1), 6, 1.0, Vector3.DOWN * 1.2, 1.8)
	Poussiere.souffler(self, pied() + Vector3(0, 0.6, 0.5), Vector3(2.0, 0.4, 0.4), 10, 1.8, Vector3(0, 0.5, -1.0), 2.4)
	nuit.son("mur_tremble", pied())


## Le mur est tombé : plus personne ne court, ce qui était dessus part avec lui.
func finir() -> void:
	if _finie:
		return
	_finie = true
	for c: Dictionary in _courent:
		if is_instance_valid(c["ennemi"]):
			c["ennemi"].queue_free()
	_courent.clear()
	for f in _fissures:
		f.visible = false
	if is_instance_valid(_repere):
		_repere.queue_free()
	for objet in _par_terre:
		if is_instance_valid(objet):
			objet.queue_free()
	_par_terre.clear()
	_lachees.clear()
	nuit.noter("mine : la brèche s'ouvre à %s ; %d porteur(s) sorti(s), %d tué(s), %d arrivé(s), %d charge(s), %.0f s de retard gagnés en %d vague(s)" % [
		_en_clair(nuit.heure), sortis, tues, arrives, charges, retard_gagne, vagues])


func _en_clair(h: float) -> String:
	return "%d:%02d" % [int(h) / 60, int(h) % 60]


# Des traits noirs qui partent du milieu et se ramifient. Une seule image, pour toutes.
static func _dessiner_une_fissure() -> ImageTexture:
	var cote := 256
	var image := Image.create(cote, cote, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 77
	var branches: Array = []
	for i in 5:
		branches.append([Vector2(cote / 2.0, cote / 2.0), TAU * i / 5.0 + tirage.randf_range(-0.4, 0.4), 7.0, 46])
	while not branches.is_empty():
		var b: Array = branches.pop_back()
		var p: Vector2 = b[0]
		var angle: float = b[1]
		var epais: float = b[2]
		for pas_ in int(b[3]):
			angle += tirage.randf_range(-0.45, 0.45)
			p += Vector2(cos(angle), sin(angle)) * 2.2
			if p.x < 2 or p.y < 2 or p.x > cote - 3 or p.y > cote - 3:
				break
			var e := maxi(roundi(epais), 1)
			image.fill_rect(Rect2i(roundi(p.x) - e / 2 - 1, roundi(p.y) - e / 2 - 1, e + 2, e + 2), Color(0.16, 0.14, 0.12, 0.45))
			image.fill_rect(Rect2i(roundi(p.x) - e / 2, roundi(p.y) - e / 2, e, e), Color(0.03, 0.025, 0.02, 0.95))
			epais = maxf(epais - 0.09, 2.0)
			if tirage.randf() < 0.06 and epais > 2.5:
				branches.append([p, angle + tirage.randf_range(-1.2, 1.2), epais * 0.6, 24])
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
