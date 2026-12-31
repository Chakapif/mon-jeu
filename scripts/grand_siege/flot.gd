extends Node3D
## =============================================================================
## flot.gd — Ils entrent en flot : de vrais combattants près du héros, une foule simple au loin
## =============================================================================
## Par la brèche ou par la porte tombée, ils entrent à plusieurs de front, vague après vague, et ne
## s'arrêtent pas : on ne les tue pas tous, on recule. « dedans_max » borne la place, « vrais_max »
## (nuit.json, « debout_max ») les vrais ennemis, les seuls qui coûtent cher.
##
## Un soldat simple n'est pas un nœud : une ligne de données et une place dans un MultiMesh. Il suit
## la carte des chemins, frappe ce qu'il doit prendre, tombe sous nos flèches. Les plus proches du
## héros deviennent de vrais ennemis, un par un ; un vrai resté loin redevient simple, sa vie gardée.
## Godot n'a rien de tout fait pour cela ; MultiMesh fait le dessin.
## Réglages : « flot » dans nuit.json. Coût : test_flot_du_siege.gd le mesure.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Mission := preload("res://scripts/mission.gd")
const SOLDAT := preload("res://scripts/grand_siege/soldat_simple.gdshader")
const PLACES := 72            # au plus, corps à terre compris
const CHUTE_S := 0.55
const A_TERRE_S := 7.0
const ECART := 1.05           # m entre deux qui frappent côte à côte
const DE_FRONT := 7
const RANGS_QUI_FRAPPENT := 2

class Soldat:
	var ou := Vector3.ZERO
	var regard := 0.0
	var route := PackedVector3Array()
	var point := 0
	var but: Node3D
	var place := 0            # devant ce qu'il frappe
	var voie := 0.0           # m, à côté de la route : ils n'y vont pas en file
	var vie := 1.0
	var pas := 0.0
	var allure := 0.0         # 0 à l'arrêt, 1 en marche
	var coup := 0.0           # s avant de frapper à nouveau
	var mort := -1.0          # s depuis sa chute
	var perdu := false        # il n'a plus de route
	var numero := 0           # pour le journal

var nuit: Node3D
var soldats: Array[Soldat] = []
## Combien sont entrés, et combien à la fois au plus : lu par les tests et le bilan.
var entres := 0
var au_plus := 0

var _regles: Dictionary
var _tas: MultiMesh
var _matiere: ShaderMaterial
var _attendent: Array[Dictionary] = []   # {dans, route, origine} : le reste de la vague en cours
var _vague_dans := 0.0
var _echange_dans := 0.0
var _numeros := 0                         # chacun le sien, au journal


func _ready() -> void:
	name = "Flot"
	add_to_group("foule_simple")  # /kill
	_regles = nuit.reglages["flot"]
	_matiere = ShaderMaterial.new()
	_matiere.shader = SOLDAT
	_matiere.set_shader_parameter("clarte", float(_regles["clarte"]))
	var feu: Array = _regles["feu"]
	_matiere.set_shader_parameter("feu", Vector3(feu[0], feu[1], feu[2]))
	_tas = MultiMesh.new()
	_tas.transform_format = MultiMesh.TRANSFORM_3D
	_tas.use_colors = true
	_tas.use_custom_data = true
	_tas.mesh = Forteresse.maille("foule_pres_a")
	_tas.instance_count = PLACES
	_tas.visible_instance_count = 0
	for i in PLACES:
		_tas.set_instance_color(i, Color.WHITE)
	_tas.custom_aabb = AABB(Vector3(-50, -8, -20), Vector3(100, 24, 120))
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = _tas
	vue.material_override = _matiere
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vue)


## Le jour se lève : leur lumière suit celle de l'armée.
func eclairer(part: float) -> void:
	_matiere.set_shader_parameter("ambiance", Vector3(0.13, 0.21, 0.38).lerp(Vector3(0.38, 0.30, 0.24), part))
	_matiere.set_shader_parameter("lune", Vector3(0.35, 0.53, 0.98).lerp(Vector3(1.4, 0.75, 0.30), part))


# --- Ce que les autres demandent -------------------------------------------------------

func debout() -> Array[Soldat]:
	return soldats.filter(func(s: Soldat) -> bool: return s.mort < 0.0)


## Tous ceux qui sont dans la place, vrais et simples.
func nombre() -> int:
	return nuit.vivants().size() + debout().size()


## Combien sont à moins de [param rayon] mètres de [param ici], vrais et simples.
func pres_de(ici: Vector3, rayon: float) -> int:
	return nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.distance_to(ici) < rayon).size() \
		+ debout().filter(func(s: Soldat) -> bool: return s.ou.distance_to(ici) < rayon).size()


## Le soldat simple le plus proche de [param ici], ou null.
func le_plus_pres(ici: Vector3, rayon: float) -> Soldat:
	var choisi: Soldat = null
	for s in soldats:  # sans debout() : chacun des nôtres le demande, plusieurs fois par seconde
		if s.mort >= 0.0:
			continue
		var loin := s.ou.distance_to(ici)
		if loin < rayon:
			rayon = loin
			choisi = s
	return choisi


func blesser(s: Soldat, part: float, de := "", avec := "") -> void:
	if s.mort >= 0.0:
		return
	var avant := s.vie
	s.vie -= part
	_noter("%s blesse %s : %s, %d %% de vie en moins, il lui en reste %d %%" % [de, _nom(s), avec, roundi(100 * minf(part, avant)), roundi(100 * maxf(s.vie, 0.0))])
	if s.vie <= 0.0:
		s.mort = 0.0
		_noter("%s tombe sous %s" % [_nom(s), de])


## Fait tomber tous ceux pour qui [param lequel] rend vrai ; combien.
func faucher(lequel: Callable, par: String) -> int:
	var tombes := 0
	for s in debout():
		if lequel.call(s.ou):
			s.mort = 0.0
			tombes += 1
			_noter("%s tombe sous %s" % [_nom(s), par])
	return tombes


# Une ligne au journal du jeu, sans charger l'histoire de la nuit, que le bilan relit.
func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("siege", "%d:%02d %s" % [int(nuit.heure) / 60, int(nuit.heure) % 60, texte])


func _nom(s: Soldat) -> String:
	return "le soldat %d de la foule, en (%.1f, %.1f, %.1f)" % [s.numero, s.ou.x, s.ou.y, s.ou.z]


# --- Entrer ----------------------------------------------------------------------------

## À chaque pas où l'armée a une ouverture. [param par] : « breche » ou « porte ».
func verser(delta: float, par: String) -> void:
	_vague_dans -= delta
	if _vague_dans <= 0.0 and _attendent.is_empty():
		var v: Dictionary = _regles[par]
		_vague_dans = float(v["toutes_les_s"])
		var combien: int = mini(nuit.hasard.randi_range(int(v["vague"][0]), int(v["vague"][1])), int(_regles["dedans_max"]) - nombre())
		for i in combien:
			_attendent.append({"dans": floorf(i / 3.0) * 0.75 + nuit.hasard.randf() * 0.3, "par": par, "file": i % 3 - 1})
		if combien > 0:
			nuit.noter("une vague entre par %s : %d, ils sont %d dans la place" % ["la brèche" if par == "breche" else "la porte", combien, nombre() + combien])


## La vague se tait un moment : après la chute du mur, par exemple.
func attendre(secondes: float) -> void:
	_vague_dans = secondes


func _faire_entrer(delta: float) -> void:
	for a: Dictionary in _attendent.duplicate():
		a["dans"] -= delta
		if a["dans"] <= 0.0:
			_attendent.erase(a)
			var s := ajouter(nuit.suite.passage(a["par"], a["file"]))
			if s != null:
				_noter("%s entre par %s" % [_nom(s), "la brèche" if a["par"] == "breche" else "la porte"])


## Un soldat de plus. [param route] : ses premiers pas ; il cherche ensuite son chemin.
func ajouter(route: PackedVector3Array) -> Soldat:
	if soldats.size() >= PLACES:
		return null
	var s := Soldat.new()
	s.ou = route[0]
	s.route = route
	s.point = 1
	s.voie = nuit.hasard.randf_range(-1.1, 1.1)
	s.pas = nuit.hasard.randf() * TAU
	s.regard = PI if route.size() > 1 and route[1].z < route[0].z else 0.0
	soldats.append(s)
	entres += 1
	_numeros += 1
	s.numero = _numeros
	return s


# --- Avancer ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_faire_entrer(delta)
	var cherches := 2   # chemins calculés par pas, au plus
	for s in soldats:
		if s.mort >= 0.0:
			s.mort += delta
			continue
		if s.but != null and not (is_instance_valid(s.but) and s.but.est_debout()):
			s.but = null
			s.route.clear()
			s.point = 0
		if s.point < s.route.size():
			_marcher(s, delta)
		elif s.but != null:
			_frapper(s, delta)
		elif cherches > 0:
			cherches -= 1
			_chercher(s)
	soldats = soldats.filter(func(s: Soldat) -> bool: return s.mort < A_TERRE_S)
	au_plus = maxi(au_plus, nombre())
	_echange_dans -= delta
	if _echange_dans <= 0.0:
		_echange_dans = float(_regles["echange_s"])
		_echanger()


## Le chemin a changé (herse, porte) : chacun revoit où il va.
func revoir() -> void:
	for s in debout():
		if s.but != null and nuit.suite.but_de(s.ou) != s.but:
			s.but = null
			s.route.clear()
			s.point = 0


func _chercher(s: Soldat) -> void:
	s.but = nuit.suite.but_de(s.ou)
	if s.but == null:
		return
	var prises := {}
	for autre in debout():
		if autre != s and autre.but == s.but:
			prises[autre.place] = true
	s.place = 0
	while prises.has(s.place):
		s.place += 1
	var fin := _place(s)
	s.route = Navigation.pour(nuit).chemin(s.ou, fin)
	s.perdu = s.route.is_empty()
	s.route.append(fin)
	s.point = 1 if s.route.size() > 1 else 0


# Devant ce qu'ils frappent, en rangs ; autour d'un homme ou d'un feu, en cercle.
func _place(s: Soldat) -> Vector3:
	var la: Vector3 = s.but.global_position
	var large: float = s.but.demi_large
	if large <= 0.0:
		var tour := s.place * 2.4
		return la + Vector3(sin(tour), 0, cos(tour)) * (float(s.but.rayon) + 0.8 + 0.25 * (s.place / 5))
	var de_front := maxi(int(large * 2.0 / ECART), 1)
	var rang := s.place / de_front
	var file := s.place % de_front
	var sens := -1.0 if s.ou.z < la.z else 1.0
	return la + Vector3((file - (de_front - 1) / 2.0) * ECART + (0.5 if rang % 2 == 1 else 0.0), 0, sens * (maxf(0.9, float(s.but.rayon) + 0.3) + rang * 1.15))


func _rang(s: Soldat) -> int:
	return 0 if s.but.demi_large <= 0.0 else s.place / maxi(int(s.but.demi_large * 2.0 / ECART), 1)


func _marcher(s: Soldat, delta: float) -> void:
	s.allure = move_toward(s.allure, 1.0, delta * 4.0)
	var vitesse := float(_regles["vitesse_m_s"])
	s.pas += delta * vitesse * 1.75
	var reste := vitesse * delta
	# Le chemin se compte à plat, la hauteur suit à part : un point de la carte au-dessus du sol
	# ne le retient pas, et il ne saute pas jusqu'à lui.
	var haut := s.ou.y
	while reste > 0.0 and s.point < s.route.size():
		var vers := _a_cote(s, s.point) - s.ou
		vers.y = 0.0
		var loin := vers.length()
		if loin > 0.05:
			s.regard = rotate_toward(s.regard, atan2(vers.x, vers.z), delta * 7.0)
		haut = s.route[s.point].y
		if loin <= reste:
			s.ou += vers
			reste -= loin
			s.point += 1
		else:
			s.ou += vers * (reste / loin)
			reste = 0.0
	# La carte des chemins passe parfois un peu au-dessus du sol : dans les cours, le relief fait
	# foi. Plus haut, ce sont des gravats ou des marches : il les monte.
	var sol: float = nuit.hauteur(s.ou.x, s.ou.z)
	if absf(sol - haut) < 1.0 and s.ou.z > 4.0:
		haut = sol
	s.ou.y = move_toward(s.ou.y, haut, vitesse * 1.5 * delta)


# Le point de la route, décalé de sa voie ; jamais dans une pente, un escalier ou un passage étroit.
func _a_cote(s: Soldat, i: int) -> Vector3:
	var p := s.route[i]
	if i == 0 or i >= s.route.size() - 1 or absf(p.y - s.route[i - 1].y) > 0.35:
		return p
	var sens := (s.route[i + 1] - s.route[i - 1]) * Vector3(1, 0, 1)
	if sens.length() < 0.1:
		return p
	var decale := p + Vector3(-sens.z, 0, sens.x).normalized() * s.voie
	return p if nuit.suite.etroit(decale) else decale


func _frapper(s: Soldat, delta: float) -> void:
	s.allure = move_toward(s.allure, 0.0, delta * 5.0)
	var vers: Vector3 = s.but.global_position - s.ou
	var regard := atan2(vers.x, vers.z) if s.but.demi_large <= 0.0 else (0.0 if vers.z > 0.0 else PI)
	s.regard = rotate_toward(s.regard, regard, delta * 6.0)
	if _rang(s) >= RANGS_QUI_FRAPPENT:
		return  # derrière, il attend une place
	s.coup -= delta
	if s.coup <= 0.0:
		s.coup = float(_regles["cadence_s"]) * nuit.hasard.randf_range(0.85, 1.15)
		# Le coup peut l'abattre, et chacun revoit alors son but (revoir) : on garde celui-ci.
		var vise: Node3D = s.but
		vise.recevoir(int(_regles["degats"]), null)
		_noter("%s frappe %s : %d, il lui reste %d sur %d" % [_nom(s), vise.nom, int(_regles["degats"]), vise.pv, vise.pv_max])


# --- Simple ou vrai --------------------------------------------------------------------

# Un échange à la fois : créer un ennemi se paie en une image.
func _echanger() -> void:
	var lui: Node3D = nuit.heros()
	if lui == null or not nuit.en_cours():
		return
	var ici := lui.global_position
	var proche := le_plus_pres(ici, INF)
	var libres: int = int(nuit.reglages["debout_max"]) - nuit.vivants().size()
	# Seulement s'il est vraiment près : au-delà de « vrai_m », il redeviendrait simple aussitôt, et le même homme
	# changeait de corps trois fois par seconde (430 fois dans une nuit).
	if proche != null and libres > int(_regles["gardees"]) and proche.ou.distance_to(ici) <= float(_regles["vrai_m"]):
		_rendre_vrai(proche)
		return
	# Plus de place : le vrai le plus loin la rend, s'il ne se bat pas.
	var loin: CharacterBody3D = null
	for e: CharacterBody3D in nuit.vivants():
		if nuit.est_un_soldat(e) and e.is_physics_processing() and e.marche != null and not e.marche.en_poursuite() \
				and (loin == null or e.global_position.distance_to(ici) > loin.global_position.distance_to(ici)):
			loin = e
	if loin == null:
		return
	var a := loin.global_position.distance_to(ici)
	if a > float(_regles["vrai_m"]) + float(_regles["marge_m"]) and (libres <= int(_regles["gardees"]) \
			or proche != null and a > proche.ou.distance_to(ici) + float(_regles["marge_m"])) \
			or proche != null and libres <= int(_regles["gardees"]) and proche.ou.distance_to(ici) <= float(_regles["vrai_m"]) \
			and a > proche.ou.distance_to(ici) + float(_regles["marge_m"]):
		_rendre_simple(loin)


func _rendre_vrai(s: Soldat) -> void:
	var ennemi: CharacterBody3D = nuit.creer_un_soldat(s.ou + Vector3.UP * 0.05, "le flot")
	ennemi.personnage.definir_pv(maxi(roundi(ennemi.pv_max * s.vie), 1))
	ennemi.modele_racine.rotation.y = s.regard
	if s.point < s.route.size() and s.but == null:  # encore dans les gravats
		ennemi.global_position = s.route[s.route.size() - 1]
	ennemi.poste = ennemi.global_position
	nuit.envoyer(ennemi, null)
	soldats.erase(s)
	_noter("%s devient un vrai ennemi, %s, près du héros" % [_nom(s), get_node("/root/Debug").id_de(ennemi)])


func _rendre_simple(ennemi: CharacterBody3D) -> void:
	if soldats.size() >= PLACES:
		return
	var s := ajouter(PackedVector3Array([ennemi.global_position]))
	entres -= 1
	s.regard = ennemi.modele_racine.rotation.y
	s.vie = float(ennemi.personnage.obtenir_pv()) / ennemi.pv_max
	nuit.oublier(ennemi)
	_noter("%s, loin du héros, redevient %s" % [get_node("/root/Debug").id_de(ennemi), _nom(s)])
	ennemi.queue_free()


# --- Dessiner --------------------------------------------------------------------------

func _process(_delta: float) -> void:
	_tas.visible_instance_count = soldats.size()
	for i in soldats.size():
		var s := soldats[i]
		var chute := clampf(s.mort / CHUTE_S, 0.0, 1.0) if s.mort >= 0.0 else 0.0
		var ou := s.ou
		if s.mort > A_TERRE_S - 1.5:
			ou.y -= (s.mort - A_TERRE_S + 1.5) * 0.4  # il s'enfonce
		_tas.set_instance_transform(i, Transform3D(Basis(Vector3.UP, s.regard), ou))
		var cadence := float(_regles["cadence_s"])
		# L'arme monte lentement, tombe d'un coup, remonte.
		var frappe := clampf(1.0 - (cadence - s.coup) / 0.5, 0.0, 1.0) if s.coup > 0.0 and s.but != null else 0.0
		_tas.set_instance_custom_data(i, Color(fposmod(s.pas, TAU), s.allure, frappe, chute))
