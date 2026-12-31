extends "res://scripts/boss_final/terre/phase_ver.gd"
## =============================================================================
## phase_sol.gd — SOUS NOS PIEDS : « un, deux, trois, soleil » avec un aveugle
## =============================================================================
## Le Ver chasse au bruit. Un tour :
##   GRONDE   le sol tremble, il se déplace : on court. Rester sur place, des
##            racines agrippent. Une attaque par tour : sable (à fuir) ou queue
##            (à parer).
##   ECOUTE   plus un bruit, sa tête sort : on ne bouge plus. C'est le moment
##            d'incanter ou de frapper, ça ne s'entend pas.
##   TRAQUE   quelqu'un a bougé : une ligne de sable vient vers lui (sillon.gd) ; tout
##            près, le sable s'ouvre, et il jaillit. Il laisse un trou.
## Le piège : la guider sur une colonne. Il s'y assomme. On
## brûle ses racines en faisant le tour de lui (« noeuds ») ; l'assommage d'après,
## c'est l'examen des dégâts.

signal etape_change(etape: Etape)
signal bruit_entendu(joueur: Node3D)
signal jailli(point: Vector3)
signal assomme(noeuds_restants: int)

enum Etape { ATTEND, ENTREE, GRONDE, ECOUTE, TRAQUE, REPOS, ASSOMME, EXAMEN }

const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const RUINES := "res://assets/boss_final/ver/"
const Corps := preload("res://scripts/boss_final/terre/corps_ver.gd")
const Gerbe := preload("res://scripts/boss_final/terre/coup_gerbe.gd")
const Fondu := preload("res://scripts/fondu_arbres.gd")
const Noeud := preload("res://scripts/boss_final/terre/noeud_racines.gd")
const Sillon := preload("res://scripts/boss_final/terre/sillon.gd")
const Monde := preload("res://scripts/boss_final/terre/monde/monde_terre.gd")
## Le bord de l'île : [modèle, taille, enfoncé de tant de mètres]. Des rochers, et de temps en
## temps ce qui reste d'une colonne.
const BORD := [[RUINES + "rocher_a.glb", 1.5, 0.3], [RUINES + "rocher_b.glb", 1.4, 0.2], [RUINES + "colonne_basse.glb", 1.1, 0.0],
	[RUINES + "rocher_c.glb", 2.4, 0.1], [RUINES + "rocher_a.glb", 1.1, 0.2], [RUINES + "tambour.glb", 1.1, -0.55], [RUINES + "rocher_b.glb", 1.8, 0.4]]
const GROUPES := 11  # tas de rochers sur le bord
const COLONNES := [RUINES + "colonne_a.glb", RUINES + "colonne_b.glb"]
const HAUTEUR_TOUCHEE := 3.0
const AU_SOL := 0.25  # plus haut, il est en l'air : ni trou ni sable
const ALLURE_SOUS_TERRE := 9.0
## Part de l'attente à partir de laquelle les racines se montrent.
const POUSSE_VISIBLE := 0.4
const TRACE_S := 2.5     # après le coup, le sable reste creusé
const QUEUE_TOMBE := 0.93  # la queue s'abat pendant la toute fin de l'annonce

var etape := Etape.ATTEND
var corps: Node3D
## Chaque trou : {centre, noeud}.
var trous: Array = []
## Chaque colonne : {place, noeud, debout}.
var colonnes: Array = []
## Chaque flaque : {centre, reste, noeud, tombee}.
var flaques: Array = []
## Racines à brûler avant que cet assommage compte (0 : le prochain est l'examen).
var noeuds_restants := 0

var _temps := 0.0
var _tour := -1
var _sans_assommage := 0         # tours depuis le dernier
var _manche := 0                 # assommages déjà payés de ses racines
var _attaque := "rien"
var _vise: Node3D
var _sous_terre := Vector3.ZERO  # où il est quand on ne le voit pas
var _point := Vector3.ZERO       # où il va jaillir
var _fige := false
var _tombes := {}                # héros tombé -> son trou
var _pousses := {}               # héros -> racines qui montent à ses pieds
var _noeuds: Array = []
var _ile: StaticBody3D
var _murs: Node3D
var _grains: CPUParticles3D      # le sol gronde : les grains sautent...
var _brume: CPUParticles3D       # ...et la poussière flotte
var sillon: Node3D               # la ligne : il rampe sous le sable
var _rond: Node3D                # le sable se creuse, sans bouger : il va jaillir là
var _queue: Node3D
var _dore: ShaderMaterial        # elle s'allume à mesure qu'elle va s'abattre
var _sous_la_queue: Node3D       # le sable où elle va s'abattre, bordé d'or
var _centre_queue := Vector3.ZERO
var _enfouit: Tween              # après son coup, elle s'enfonce dans le sable
var _depuis_fige := 0.0


func _ready() -> void:
	reglages = Formes.reglages()["sol"]
	_construire_l_ile()
	for place: Array in reglages["colonnes"]:
		var colonne := {"place": Vector3(place[0], 0.0, place[1]), "noeud": null, "debout": false}
		colonnes.append(colonne)
		_dresser(colonne)
	corps = Corps.new(float(Formes.reglages()["ver"]["rayon"]))
	Fondu.effacer_aussi(corps, float(Formes.reglages()["ver"]["opacite_devant"]))
	add_child(corps)
	sillon = Sillon.new()
	add_child(sillon)
	sillon.preparer(reglages["ligne"])
	_queue = Formes.queue(1.0, 7.0)
	Fondu.effacer_aussi(_queue, float(Formes.reglages()["ver"]["opacite_devant"]))
	add_child(_queue)
	_dore = Annonces.lisere(_queue, "parer")  # paré ou non : Gestes.pare(), par CoupDore
	_queue.visible = false


func commencer() -> void:
	super()
	_manche = 0
	noeuds_restants = _racines_de(_manche)
	for joueur: CharacterBody3D in plateforme.joueurs:
		joueur.collision_mask |= Calques.FEU  # le mur du bord n'arrête qu'eux
	_passer(Etape.ENTREE)
	plateforme.son("cri", global_position)


func arreter() -> void:
	super()
	corps.cacher()
	_ranger_les_annonces()
	_grains.emitting = false
	_brume.emitting = false
	sillon.cacher()
	for flaque in flaques:
		flaque["noeud"].queue_free()
	flaques.clear()
	for noeud in _noeuds:
		if is_instance_valid(noeud):
			noeud.queue_free()
	_noeuds.clear()
	for joueur in _pousses:
		_pousses[joueur].queue_free()
	_pousses.clear()
	for joueur in _tombes:
		if is_instance_valid(joueur):
			joueur.remove_collision_exception_with(_ile)
	_tombes.clear()
	plateforme.son_continu("grondement", false)


## L'île se cache quand le Ver nous emporte (phase « dos »), et revient à la fin.
func montrer_l_ile(visible_ou_non: bool) -> void:
	visible = visible_ou_non
	_ile.collision_layer = Calques.DECOR if visible_ou_non else 0
	_murs.process_mode = Node.PROCESS_MODE_INHERIT
	for mur: StaticBody3D in _murs.get_children():
		mur.collision_layer = Calques.FEU if visible_ou_non else 0
	for colonne in colonnes:
		if colonne["noeud"] != null:
			colonne["noeud"].collision_layer = Calques.ARBRES if visible_ou_non else 0


func _avancer(delta: float) -> void:
	_temps += delta
	_surveiller_les_trous()
	_surveiller_les_flaques(delta)
	match etape:
		Etape.ENTREE:
			if _temps >= float(reglages["entree_s"]):
				_gronder()
		Etape.GRONDE:
			_pendant_le_grondement(delta)
		Etape.ECOUTE:
			_pendant_l_ecoute()
		Etape.TRAQUE:
			_pendant_la_traque(delta)
		Etape.REPOS:
			if _temps >= float(reglages["repos_s"]):
				_gronder()
		Etape.ASSOMME:
			if noeuds_restants <= 0 or _temps >= float(reglages["assomme_s"]):
				_se_reveiller()


## Celui qui tombe dans un trou a déjà sa punition : il ne s'entend plus.
func exposes() -> Array:
	return super().filter(func(j) -> bool: return not _tombes.has(j))


func _passer(suivante: Etape) -> void:
	etape = suivante
	_temps = 0.0
	etape_change.emit(suivante)


# --- Il gronde : on court ----------------------------------------------------------

func _gronder() -> void:
	_tour += 1
	_sans_assommage += 1
	if _sans_assommage > int(reglages["conseil_apres_tours"]):
		_sans_assommage = 0
		plateforme.conseiller("colonne")
	_attaque = str(reglages["attaques"][_tour % reglages["attaques"].size()])
	var presents := joueurs()
	_vise = presents[_tour % presents.size()] if not presents.is_empty() else null
	for joueur in presents:
		gestes().remettre_a_zero(joueur)
	ver.touchable = false
	corps.rentrer()
	_grains.emitting = true
	_brume.emitting = true
	plateforme.son_continu("grondement", true)
	if _vise != null and _attaque == "sable":
		_cracher(_vise.global_position)
	elif _vise != null and _attaque == "queue":
		if _enfouit != null:
			_enfouit.kill()
		_queue.visible = true
	_passer(Etape.GRONDE)


func _pendant_le_grondement(delta: float) -> void:
	if Gestes.vivant(_vise):
		# Trop profond pour qu'on le voie : il s'approche.
		_sous_terre = _sous_terre.move_toward(_au_sol(_vise.global_position), ALLURE_SOUS_TERRE * delta)
		if _attaque == "queue":
			_centre_queue = _au_sol(_vise.global_position)
			_lever_la_queue(_temps / float(reglages["gronde_s"]))
	_faire_pousser_les_racines()
	if _temps < float(reglages["gronde_s"]):
		return
	if _attaque == "queue":
		_balayer()
	_se_taire()


# Le grondement veut qu'on coure : sur place, les racines montent puis agrippent.
func _faire_pousser_les_racines() -> void:
	var limite := float(reglages["immobile_s"])
	for joueur in plateforme.joueurs:
		var part := 0.0
		if Gestes.vivant(joueur) and joueur in exposes():
			part = gestes().immobile_depuis(joueur) / limite
		_montrer_les_pousses(joueur, part)
		if part >= 1.0:
			gestes().remettre_a_zero(joueur)
			if punir(joueur, "feu", "racines"):
				plateforme.son("racines", joueur.global_position)


func _montrer_les_pousses(joueur: Node3D, part: float) -> void:
	if part < POUSSE_VISIBLE:
		if _pousses.has(joueur):
			_pousses[joueur].queue_free()
			_pousses.erase(joueur)
		return
	if not _pousses.has(joueur):
		_pousses[joueur] = Formes.racines(0.35, 1.2)
		add_child(_pousses[joueur])
	_pousses[joueur].global_position = _au_sol(joueur.global_position)
	_pousses[joueur].scale = Vector3.ONE * lerpf(0.3, 1.3, minf(part, 1.0))


func _cracher(point: Vector3) -> void:
	for i in int(reglages["sable_nombre"]):
		var centre := point
		if i > 0:
			centre += Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) \
				* randf_range(0.5, 1.0) * float(reglages["sable_dispersion"])
		centre = _dans_l_arene(centre)
		var rond := Annonces.rond(self, _au_sol(centre) + Vector3.UP * 0.02 * i, float(reglages["sable_rayon"]))
		var boule := Formes.paquet_de_sable(1.3)
		add_child(boule)
		boule.global_position = _sous_terre + Vector3.UP * 2.0
		boule.reset_physics_interpolation()
		var vol := boule.create_tween()
		vol.tween_property(boule, "global_position", centre + Vector3.UP * 18.0, float(reglages["gronde_s"]) * 0.6) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		vol.tween_property(boule, "global_position", centre, float(reglages["gronde_s"]) * 0.4) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		vol.tween_callback(boule.queue_free)
		flaques.append({"centre": centre, "noeud": rond, "tombee": false,
			"reste": float(reglages["gronde_s"]) + float(reglages["sable_reste_s"])})


func _surveiller_les_flaques(delta: float) -> void:
	for flaque: Dictionary in flaques.duplicate():
		flaque["reste"] -= delta
		if not flaque["tombee"]:
			flaque["noeud"].suivre(minf(1.0 - (flaque["reste"] - float(reglages["sable_reste_s"])) / float(reglages["gronde_s"]), 1.0))
		if not flaque["tombee"] and flaque["reste"] <= float(reglages["sable_reste_s"]):
			# Tombé, il brûle encore : le sol reste creusé et son bord allumé jusqu'à la fin.
			flaque["tombee"] = true
			Gerbe.lancer(self, flaque["centre"], float(reglages["sable_rayon"]), 2.6)
			plateforme.son("sable", flaque["centre"])
		var bue: bool = flaque["reste"] <= 0.0
		if flaque["tombee"] and not bue:
			for joueur in exposes():
				if _pose(joueur) and not gestes().esquive(joueur) \
						and a_plat(joueur.global_position, flaque["centre"]) < float(reglages["sable_rayon"]) \
						and punir(joueur, "eau", "sable"):
					bue = true  # l'Esprit de l'eau la rince
		if bue:
			flaque["noeud"].frapper()  # tout retombe
			flaques.erase(flaque)


func _lever_la_queue(part: float) -> void:
	var pied := _au_sol(_vise.global_position + Vector3(4.0, 0.0, 0.0))
	# Dressée, puis abattue d'un coup en travers du rond.
	var tombe := pow(clampf((part - QUEUE_TOMBE) / (1.0 - QUEUE_TOMBE), 0.0, 1.0), 2.0)
	var vers := Vector3(-0.35, 1.0, 0.0).normalized().slerp(Vector3(-1.0, 0.03, 0.0).normalized(), tombe)
	_queue.global_transform = Transform3D(Basis.looking_at(-vers, Vector3.BACK),
		pied + Vector3.DOWN * 7.0 * (1.0 - minf(part / QUEUE_TOMBE, 1.0)) + Vector3.UP * 0.45 * tombe)
	_dore.set_shader_parameter("force", smoothstep(0.3, 0.8, part))
	if _sous_la_queue == null:
		_sous_la_queue = Annonces.rond(self, _centre_queue, float(reglages["queue_rayon"]), "parer", "ver", Callable(), TRACE_S)
	_sous_la_queue.global_position = _centre_queue
	_sous_la_queue.suivre(minf(part, 1.0))


func _balayer() -> void:
	plateforme.son("queue", _centre_queue)
	Gerbe.lancer(self, _centre_queue, float(reglages["queue_rayon"]), 3.2)
	_enfouir_la_queue()
	_retomber("_sous_la_queue")
	for joueur in exposes():
		if a_plat(joueur.global_position, _centre_queue) > float(reglages["queue_rayon"]):
			continue
		if Gestes.pare(joueur):
			plateforme.punitions.payer_la_parade(joueur, "air", "queue", plateforme.ver)
		else:
			punir(joueur, "air", "queue")


func _enfouir_la_queue() -> void:
	_dore.set_shader_parameter("force", 0.0)
	_enfouit = create_tween()
	_enfouit.tween_interval(0.35)
	_enfouit.tween_property(_queue, "global_position:y", _queue.global_position.y - 2.6, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_enfouit.tween_callback(_queue.hide)


# --- Il écoute : on ne bouge plus ------------------------------------------------------

func _se_taire() -> void:
	_ranger_les_annonces()
	_grains.emitting = false
	_brume.emitting = false
	plateforme.son_continu("grondement", false)
	if Gestes.vivant(_vise):
		# Assez loin pour que la ligne ait du chemin à faire : c'est là qu'on la guide.
		var vers := _vise.global_position - _sous_terre
		vers.y = 0.0
		var cote := vers.normalized() if vers.length() > 0.5 else Vector3.BACK
		_sous_terre = _place_pour_ecouter(_vise.global_position, cote)
		corps.ecouter(_sous_terre, _vise.global_position)
		_montrer_la_cible(_sous_terre)
	_passer(Etape.ECOUTE)


func _place_pour_ecouter(point: Vector3, cote: Vector3) -> Vector3:
	var ecart := float(reglages["tete_ecoute_m"])
	# Loin des colonnes, la ligne a du chemin à faire : on a le temps de la guider.
	for loin: float in [float(reglages["tete_des_colonnes_m"]), 2.5]:
		for i in 16:
			var place := _au_sol(point - cote.rotated(Vector3.UP, i * TAU / 16.0) * ecart)
			if a_plat(place, global_position) < float(reglages["rayon_arene"]) - 2.0 \
					and _colonne_pres(place, loin).is_empty():
				return place
	return _au_sol(point - cote * ecart)


func _montrer_la_cible(point: Vector3) -> void:
	ver.global_position = point
	ver.reset_physics_interpolation()
	ver.touchable = true


func _pendant_l_ecoute() -> void:
	if _temps >= float(reglages["tolerance_s"]):
		for joueur in exposes():
			if gestes().bruyant(joueur):
				_entendre(joueur)
				return
	if _temps >= float(reglages["ecoute_s"]):
		_gronder()


# --- Il a entendu ------------------------------------------------------------------------

func _entendre(joueur: Node3D) -> void:
	_vise = joueur
	_fige = false
	ver.touchable = false
	corps.rentrer()
	sillon.partir(_sous_terre, joueur.global_position)
	Formes.nuage(self, _sous_terre, 3.0)
	plateforme.son("entendu", _sous_terre)
	bruit_entendu.emit(joueur)
	_passer(Etape.TRAQUE)


# Le temps de s'enfoncer, puis la ligne avance. Sur une colonne, il s'assomme ; tout
# près d'un héros, il ne le lâche plus et jaillit. Perdu, il ressort là où il est.
func _pendant_la_traque(delta: float) -> void:
	var fiche: Dictionary = reglages["ligne"]
	if _temps < float(fiche["plonge_s"]):
		return
	var avant: Vector3 = sillon.tete
	if _fige:
		_depuis_fige += delta
		_rond.suivre(Annonces.court(_depuis_fige / float(reglages["verrou_s"])))
		sillon.aller(_point, sillon.allure, delta)
	else:
		sillon.avancer(delta, _bruit_le_plus_proche())
	_sous_terre = sillon.tete
	for colonne in colonnes:
		if colonne["debout"] and sillon.passe_sur(to_global(colonne["place"]),
				float(reglages["colonne_rayon"]) + float(fiche["corps_m"]), avant):
			_s_assommer(colonne)
			return
	if _fige:
		if _depuis_fige >= float(reglages["verrou_s"]):
			_jaillir()
		return
	for joueur in exposes():
		if a_plat(joueur.global_position, sillon.tete) <= float(fiche["frappe_m"]):
			_viser(joueur.global_position)
			return
	if a_plat(sillon.tete, global_position) > float(reglages["rayon_arene"]) - 1.5 \
			or _temps > float(fiche["perdu_s"]):
		plateforme.noter("ligne perdue après %.1f s" % _temps)
		_point = _au_sol(sillon.tete)
		_jaillir()


# Il suit celui qui court le plus près. Personne ne bouge : null, tout droit.
func _bruit_le_plus_proche() -> Variant:
	var bruit: Variant = null
	for joueur in exposes():
		if gestes().bruyant(joueur) and (bruit == null \
				or a_plat(joueur.global_position, sillon.tete) < a_plat(bruit, sillon.tete)):
			bruit = joueur.global_position
	return bruit


# Le sable se creuse, bordé de braise, et ne bouge plus : un dash en sort.
func _viser(point: Vector3) -> void:
	_fige = true
	_depuis_fige = 0.0
	_point = _dans_l_arene(point)
	_annuler("_rond")
	_rond = Annonces.rond(self, _point, float(reglages["jaillir_rayon"]), "esquiver", "ver", Callable(), TRACE_S)
	_rond.suivre(Annonces.court(0.0))


func _jaillir() -> void:
	_retomber("_rond")
	sillon.finir()
	_sous_terre = _point
	plateforme.son("jaillit", _point)
	Gerbe.lancer(self, _point, float(reglages["jaillir_rayon"]), 6.5)
	for joueur in exposes():
		if a_plat(joueur.global_position, _point) <= float(reglages["jaillir_rayon"]) \
				and joueur.global_position.y - global_position.y < HAUTEUR_TOUCHEE \
				and not gestes().esquive(joueur):
			punir(joueur, "air", "jaillissement")
	jailli.emit(_point)
	corps.jaillir(_point)
	_creuser(_point)
	_passer(Etape.REPOS)


# --- Les trous ---------------------------------------------------------------------------

func _creuser(centre: Vector3) -> void:
	if a_plat(centre, global_position) > float(reglages["rayon_arene"]) - 1.0:
		return
	var noeud: Node3D = plateforme.monde.creuser(centre, float(reglages["trou_rayon"]))
	trous.append({"centre": centre, "noeud": noeud})
	if trous.size() > int(reglages["trous_max"]):
		_reboucher(trous[0])


func _reboucher(trou: Dictionary) -> void:
	for joueur in _tombes:
		if is_same(_tombes[joueur], trou):
			return  # quelqu'un est dedans : sa colonne le rebouchera
	trous.erase(trou)
	if is_instance_valid(trou["noeud"]):
		trou["noeud"].combler()


func _surveiller_les_trous() -> void:
	for joueur in _tombes.keys():
		_pendant_la_chute(joueur)
	for joueur in joueurs():
		if _tombes.has(joueur) or plateforme.porte(joueur) or not _pose(joueur) \
				or gestes().esquive(joueur):
			continue
		for trou: Dictionary in trous.duplicate():
			if a_plat(joueur.global_position, trou["centre"]) >= float(reglages["trou_rayon"]) - 0.3:
				continue
			if plateforme.occupe(joueur) or plateforme.punitions.protege(joueur):
				_reboucher(trou)  # il paie déjà : l'Esprit de la terre le lui épargne
				continue
			_tombes[joueur] = trou
			joueur.add_collision_exception_with(_ile)  # le sol s'ouvre pour lui seul
			break


func _pendant_la_chute(joueur) -> void:
	if not is_instance_valid(joueur):
		_tombes.erase(joueur)
		return
	var trou: Dictionary = _tombes[joueur]
	var ici: Vector3 = joueur.global_position
	# Sous la surface, il ne sort pas du trou par les côtés.
	var ecart := Vector3(ici.x - trou["centre"].x, 0.0, ici.z - trou["centre"].z)
	joueur.global_position = trou["centre"] + ecart.limit_length(float(reglages["trou_rayon"]) - 0.4) \
		+ Vector3.UP * (ici.y - trou["centre"].y)
	if ici.y > global_position.y - float(reglages["chute_m"]):
		return
	# L'Esprit de la terre fait monter une colonne sous lui et rebouche le trou.
	_tombes.erase(joueur)
	punir(joueur, "terre", "trou")
	plateforme.porter(joueur, trou["centre"], joueur.remove_collision_exception_with.bind(_ile))
	_reboucher(trou)


func _pose(joueur: Node3D) -> bool:
	return joueur.global_position.y - global_position.y < AU_SOL


# --- Les colonnes et le piège ------------------------------------------------------------------

func _dresser(colonne: Dictionary) -> void:
	var rayon := float(reglages["colonne_rayon"])
	var hauteur := float(reglages["colonne_hauteur"])
	var forme := CylinderShape3D.new()
	forme.radius = rayon
	forme.height = hauteur
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position.y = hauteur / 2.0
	var noeud := StaticBody3D.new()
	noeud.collision_layer = Calques.ARBRES  # la caméra la traverse, sinon elle colle au héros
	noeud.collision_mask = 0
	noeud.add_child(collision)
	var rang := colonnes.find(colonne)
	var pierre := Formes.ruine(COLONNES[rang % COLONNES.size()])
	pierre.rotation.y = rang * 1.7
	Monde.ensabler(pierre)
	Fondu.effacer_aussi(pierre)
	noeud.add_child(pierre)
	add_child(noeud)
	noeud.position = colonne["place"]
	colonne["noeud"] = noeud
	colonne["debout"] = true


func _colonne_pres(point: Vector3, rayon: float) -> Dictionary:
	for colonne in colonnes:
		if colonne["debout"] and a_plat(point, to_global(colonne["place"])) <= rayon + float(reglages["colonne_rayon"]):
			return colonne
	return {}


func _s_assommer(colonne: Dictionary) -> void:
	var pied: Vector3 = to_global(colonne["place"])
	_annuler("_rond")
	sillon.finir()
	_sans_assommage = 0
	colonne["debout"] = false
	colonne["noeud"].queue_free()
	colonne["noeud"] = null
	plateforme.son("pierre", pied)
	Formes.nuage(self, pied, 6.0)
	corps.se_coucher(pied, pied + (pied - global_position),
		float(reglages["assomme_s"]) if noeuds_restants > 0 else float(plateforme.reglages["ver"]["examen_s"]))
	_sous_terre = pied
	_montrer_la_cible(pied)
	plateforme.noter("assommé, %d racines à brûler" % noeuds_restants)
	assomme.emit(noeuds_restants)
	if noeuds_restants > 0:
		_poser_les_noeuds(pied)
		_passer(Etape.ASSOMME)
	else:
		_passer(Etape.EXAMEN)
		plateforme.ouvrir_examen(corps)


# Autour de lui : pour les brûler tous, il faut en faire le tour.
func _poser_les_noeuds(pied: Vector3) -> void:
	for i in noeuds_restants:
		var noeud := Noeud.new(0.8, 1.4)
		add_child(noeud)
		noeud.global_position = _dans_l_arene(pied + Vector3.FORWARD.rotated(Vector3.UP,
			i * TAU / noeuds_restants) * float(reglages["noeuds_distance"]))
		noeud.brule.connect(_sur_noeud_brule)
		_noeuds.append(noeud)
	plateforme.son("racines", pied)


func _sur_noeud_brule(degats: int) -> void:
	noeuds_restants -= 1
	plateforme.son("brule", ver.global_position)
	ver.encaisser(degats)  # ses racines, c'est lui


func _racines_de(manche: int) -> int:
	var nombres: Array = reglages["noeuds"]
	return int(nombres[manche]) if manche < nombres.size() else 0


func _se_reveiller() -> void:
	if etape == Etape.ASSOMME and noeuds_restants <= 0:
		_manche += 1
		noeuds_restants = _racines_de(_manche)
	for noeud in _noeuds:
		if is_instance_valid(noeud):
			noeud.queue_free()
	_noeuds.clear()
	plateforme.son("cri", ver.global_position)
	_redresser_une_colonne()
	_gronder()


func _redresser_une_colonne() -> void:
	var tombees := colonnes.filter(func(c) -> bool: return not c["debout"])
	if colonnes.size() - tombees.size() >= int(reglages["colonnes_reviennent_sous"]) or tombees.is_empty():
		return
	_dresser(tombees[0])


func examen_fini(reussi: bool) -> void:
	if reussi:
		finie.emit()
		return
	_se_reveiller()


# --- Le décor ----------------------------------------------------------------------------------

func _au_sol(point: Vector3) -> Vector3:
	return Vector3(point.x, global_position.y + 0.04, point.z)


func _dans_l_arene(point: Vector3) -> Vector3:
	var ecart := point - global_position
	ecart.y = 0.0
	return _au_sol(global_position + ecart.limit_length(float(reglages["rayon_arene"]) - 2.0))


# Le coup est tombé : l'annonce de ce nom s'efface toute seule.
func _retomber(nom: String) -> void:
	if get(nom) != null:
		get(nom).frapper()
		set(nom, null)


func _annuler(nom: String) -> void:
	if get(nom) != null:
		get(nom).annuler()
		set(nom, null)


func _ranger_les_annonces() -> void:
	_annuler("_rond")
	_annuler("_sous_la_queue")
	if _enfouit == null or not _enfouit.is_running():
		_queue.visible = false


func _construire_l_ile() -> void:
	var rayon := float(reglages["rayon_arene"])
	var forme := CylinderShape3D.new()
	forme.radius = rayon + 3.0
	forme.height = 4.0
	var collision := CollisionShape3D.new()
	collision.shape = forme
	_ile = StaticBody3D.new()
	_ile.name = "Ile"
	_ile.collision_mask = 0
	_ile.add_child(collision)
	_ile.position.y = -2.0
	add_child(_ile)
	# Le bord : le sable qui remonte (monde_terre.gd), des rochers, et un mur haut qui
	# n'arrête que les héros (on peut être lancé à 9 m).
	_murs = Node3D.new()
	add_child(_murs)
	var pans := 32
	var hauteur := float(reglages["mur_hauteur"])
	for i in pans:
		var angle := i * TAU / pans
		var mur := boite(Vector3(TAU * rayon / pans + 0.6, hauteur, 1.0), Calques.FEU)
		mur.position = Vector3(sin(angle), 0.0, cos(angle)) * (rayon + 0.5) + Vector3.UP * hauteur / 2.0
		mur.rotation.y = angle
		_murs.add_child(mur)
	_poser_les_rochers(rayon)
	_grains = CPUParticles3D.new()
	_grains.emitting = false
	_grains.amount = 160
	_grains.lifetime = 0.5
	_grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_grains.emission_box_extents = Vector3(rayon * 0.75, 0.05, rayon * 0.75)
	_grains.direction = Vector3.UP
	_grains.spread = 15.0
	_grains.initial_velocity_min = 1.5
	_grains.initial_velocity_max = 3.0
	_grains.mesh = Formes.grain(0.11, Formes.couleur("sable").darkened(0.25))
	add_child(_grains)
	_brume = Formes.poussiere(rayon * 0.75, 40, 5.0)
	_brume.position.y = 0.4
	add_child(_brume)


# Par groupes, jamais en rang : un gros, et les siens autour, à demi pris dans le sable.
func _poser_les_rochers(rayon: float) -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 31
	var rang := 0
	for groupe in GROUPES:
		var angle := (groupe + hasard.randf_range(-0.32, 0.32)) * TAU / GROUPES
		for i in hasard.randi_range(1, 4):
			var modele: Array = BORD[rang % BORD.size()]
			rang += 1
			var petit := 1.0 if i == 0 else hasard.randf_range(0.35, 0.7)
			var la := angle + (0.0 if i == 0 else hasard.randf_range(0.03, 0.11) * (1.0 if i % 2 == 0 else -1.0))
			var loin := rayon + 1.9 + hasard.randf_range(0.0, 1.0 if i == 0 else 3.2)
			var taille := float(modele[1]) * petit * hasard.randf_range(0.9, 1.35)
			var rocher := Formes.ruine(modele[0])
			rocher.position = Vector3(sin(la) * loin, -float(modele[2]) - 0.22 * taille * hasard.randf(), cos(la) * loin)
			rocher.rotation = Vector3(hasard.randf_range(-0.2, 0.2), hasard.randf() * TAU, hasard.randf_range(-0.2, 0.2))
			rocher.scale = Vector3.ONE * taille
			Monde.ensabler(rocher)
			Fondu.effacer_aussi(rocher)
			add_child(rocher)
