extends Node3D
## =============================================================================
## chutes_ventre.gd — Pendant la montée : des pierres qui dévalent, de l'acide qui goutte
## =============================================================================
## Une chose à éviter toutes les « toutes_les_s » secondes, dans l'ordre de
## « ordre » (terre.json, « ventre », « chutes ») :
##   pierre        elle dévale un côté de la pente ; ce côté s'éclaire devant elle.
##                 On passe de l'autre.
##   goutte        la chair se fend et fume, puis l'acide y tombe du plafond. On la contourne
##                 ou on l'attend.
##   les_deux      la pierre d'un côté, l'acide de l'autre : on recule d'un pas
##                 ou deux, le temps que l'acide tombe.
## Un héros qui court croise la pierre au moment du temps suivant. Elles ne font que
## du mal : ni étourdi, ni repoussé.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const Gerbe := preload("res://scripts/boss_final/terre/coup_gerbe.gd")
const EBOULIS := preload("res://scripts/boss_final/terre/eboulis.gdshader")
const Fondu := preload("res://scripts/fondu_arbres.gd")
const PIERRE := "res://assets/boss_final/ver/rocher_b.glb"
const MODELE_DIAMETRE := 2.3
const MODELE_MILIEU := Vector3(-0.08, 0.92, 0.21)

## {avance, cote, noeud, boule, marque, touches}
var pierres: Array = []
## {point, avance, ecart, reste, ancre, goutte, depuis}
var gouttes: Array = []

var _phase: Node3D  # phase_ventre.gd
var _pente: Node3D
var _reglages: Dictionary
var _depuis := 0.0
var _rang := 0
var _dernier_cote := 0
var _de_suite := 0
var _marques := {}
var _habit_eboulis: ShaderMaterial
var _avances := {}  # héros -> où il était à l'image d'avant
var _allures := {}  # héros -> à quelle allure il monte, lissée


func preparer(phase: Node3D, pente: Node3D) -> void:
	_phase = phase
	_pente = pente
	_reglages = phase.reglages["chutes"]


func commencer() -> void:
	arreter()
	# La première au milieu du premier temps : l'œil a le temps de se poser.
	_depuis = float(_reglages["toutes_les_s"]) / 2.0
	_rang = 0


func arreter() -> void:
	for pierre in pierres:
		pierre["noeud"].queue_free()
	for goutte in gouttes:
		goutte["sol"].queue_free()
		goutte["ancre"].queue_free()
	pierres.clear()
	gouttes.clear()
	_avances.clear()
	_allures.clear()


## [param encore] : faux dès que le cœur est ouvert, plus rien ne part.
func avancer(delta: float, encore: bool) -> void:
	_mesurer(delta)
	if encore:
		_depuis += delta
		if _depuis >= float(_reglages["toutes_les_s"]):
			_depuis = 0.0
			_lancer(str(_reglages["ordre"][_rang % _reglages["ordre"].size()]))
			_rang += 1
	_rouler(delta)
	_goutter(delta)


func _mesurer(delta: float) -> void:
	for joueur in _phase.joueurs():
		var ici: float = _pente.avance_de(joueur.global_position)
		var allure: float = (ici - _avances.get(joueur, ici)) / delta
		_allures[joueur] = lerpf(_allures.get(joueur, 0.0), clampf(allure, -10.0, 25.0), minf(delta * 5.0, 1.0))
		_avances[joueur] = ici


func _lancer(quoi: String) -> void:
	var cote := _un_cote()
	var libre := float(_reglages["pierre"]["ecart"]) * -cote
	if quoi != "goutte":
		_lancer_une_pierre(cote)
	if quoi != "pierre":
		for joueur in _phase.exposes():
			_poser_une_goutte(joueur, libre if quoi == "les_deux" else _pente.ecart_de(joueur.global_position))


# Au hasard, mais jamais trois fois le même.
func _un_cote() -> int:
	var cote := 1 if randf() < 0.5 else -1
	if cote == _dernier_cote and _de_suite >= 2:
		cote = -cote
	_de_suite = _de_suite + 1 if cote == _dernier_cote else 1
	_dernier_cote = cote
	return cote


# --- Les pierres ------------------------------------------------------------------------

func _lancer_une_pierre(cote: int) -> void:
	if _avances.is_empty():
		return
	var fiche: Dictionary = _reglages["pierre"]
	var avance: float = _avances.values().max() + float(fiche["distance"])
	if avance > _pente.longueur - 2.0:
		return  # le dernier bout, sous la salle
	var rayon := float(fiche["rayon"])
	var noeud := Node3D.new()
	add_child(noeud)
	var boule := Node3D.new()
	boule.position.y = rayon
	noeud.add_child(boule)
	# Deux fois le même rocher, l'un tourné dans l'autre : seul, il a l'air d'un cube.
	for tour: float in [0.0, PI / 3.0]:
		var moitie := Node3D.new()
		moitie.basis = Basis(Vector3.ONE.normalized(), tour)
		boule.add_child(moitie)
		var modele: Node3D = (load(PIERRE) as PackedScene).instantiate()
		modele.scale = Vector3.ONE * 2.0 * rayon / MODELE_DIAMETRE
		modele.position = -MODELE_MILIEU * modele.scale
		moitie.add_child(modele)
	# Elle passe entre la caméra et le héros.
	Fondu.effacer_aussi(boule, float(Formes.reglages()["ver"]["opacite_devant"]))
	var marque := _marque(cote)
	noeud.add_child(marque)
	var pierre := {"avance": avance, "cote": cote, "noeud": noeud, "boule": boule, "marque": marque, "touches": []}
	pierres.append(pierre)
	_placer(pierre)
	noeud.reset_physics_interpolation()
	Formes.nuage(self, noeud.global_position, rayon)
	_phase.plateforme.son("pierre", noeud.global_position)


func ecart_de_la_pierre(pierre: Dictionary) -> float:
	return pierre["cote"] * float(_reglages["pierre"]["ecart"])


## En deçà, elle touche.
func portee_pierre() -> float:
	return float(_reglages["pierre"]["rayon"]) + float(_reglages["pierre"]["corps_m"])


func _placer(pierre: Dictionary) -> void:
	pierre["noeud"].transform = _pente.repere_a(pierre["avance"], ecart_de_la_pierre(pierre))


func _rouler(delta: float) -> void:
	var fiche: Dictionary = _reglages["pierre"]
	var pas := float(fiche["allure"]) * delta
	for pierre in pierres.duplicate():
		pierre["avance"] -= pas
		pierre["boule"].rotation.z += pas / float(fiche["rayon"])
		_placer(pierre)
		var ici: Vector3 = pierre["noeud"].position
		for joueur in _phase.exposes():
			var la: Vector3 = _pente.to_local(joueur.global_position)
			if not joueur in pierre["touches"] and absf(la.y - ici.y) < 4.0 \
					and Vector2(la.x - ici.x, la.z - ici.z).length() < portee_pierre() \
					and not _phase.gestes().esquive(joueur):
				pierre["touches"].append(joueur)
				_phase.plateforme.blesser(joueur, float(fiche["part"]), "pierre qui dévale")
				_phase.plateforme.son("pierre", joueur.global_position)
		# Passée loin derrière tout le monde, ou arrivée dans l'acide.
		var derriere: bool = not _avances.is_empty() and pierre["avance"] < _avances.values().min() - float(fiche["oubli_m"])
		if derriere or ici.y < _phase.acide:
			pierres.erase(pierre)
			pierre["noeud"].queue_free()
	_eclairer_les_cotes()


# Seule la prochaine pierre de chacun éclaire son côté : jamais les deux à la fois.
func _eclairer_les_cotes() -> void:
	for pierre in pierres:
		pierre["marque"].visible = false
	for ici: float in _avances.values():
		var prochaine := {}
		for pierre in pierres:
			if pierre["avance"] > ici - portee_pierre() \
					and (prochaine.is_empty() or pierre["avance"] < prochaine["avance"]):
				prochaine = pierre
		if not prochaine.is_empty():
			prochaine["marque"].visible = true


# Une bande posée sur la pente, de la pierre vers le bas. La pente est une vis : la
# même maille convient partout, il suffit de la tourner avec la pierre.
func _marque(cote: int) -> MeshInstance3D:
	if not _marques.has(cote):
		var outil := SurfaceTool.new()
		outil.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ecart := cote * float(_reglages["pierre"]["ecart"])
		var origine: Transform3D = _pente.repere_a(0.0, ecart)
		var bords := _bords_de_la_marque(cote)
		var bas := -(float(_reglages["pierre"]["distance"]) + 6.0)
		while bas < 0.0:
			var coins: Array[Vector3] = []
			for coin: Array in [[bas, 0], [bas + 1.0, 0], [bas + 1.0, 1], [bas, 1]]:
				coins.append(origine.affine_inverse() * (_pente.repere_a(coin[0], bords[coin[1]]).origin + Vector3.UP * 0.08))
			for i in [0, 1, 2, 0, 2, 3]:
				outil.set_uv(Vector2(1.0 if i > 1 else 0.0, -(bas + (1.0 if i in [1, 2] else 0.0))))
				outil.add_vertex(coins[i])
			bas += 1.0
		_marques[cote] = outil.commit()
	if _habit_eboulis == null:
		_habit_eboulis = ShaderMaterial.new()
		_habit_eboulis.shader = EBOULIS
		Annonces.teinter(_habit_eboulis, "esquiver")
		_habit_eboulis.set_shader_parameter("part", 1.0)
		var bords := _bords_de_la_marque(cote)
		_habit_eboulis.set_shader_parameter("large_m", bords[1] - bords[0])
		_habit_eboulis.set_shader_parameter("long_m", float(_reglages["pierre"]["distance"]) + 6.0)
	var bande := Formes.maille(_marques[cote], _habit_eboulis)
	bande.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return bande


func _bords_de_la_marque(cote: int) -> Array[float]:
	var ecart := cote * float(_reglages["pierre"]["ecart"])
	return [maxf(ecart - portee_pierre(), 0.1 - _pente.demi_largeur), minf(ecart + portee_pierre(), _pente.demi_largeur - 0.1)]


# --- L'acide du plafond ----------------------------------------------------------------------

# Devant celui qui court, là où il sera ; sous celui qui s'est arrêté.
func _poser_une_goutte(joueur: Node3D, ecart: float) -> void:
	var fiche: Dictionary = _reglages["goutte"]
	var avance: float = _avances.get(joueur, 0.0) + maxf(_allures.get(joueur, 0.0), 0.0) * float(fiche["devance_s"])
	var rayon := float(fiche["rayon"])
	if avance > _pente.longueur - rayon - 1.0:
		return
	ecart = clampf(ecart, rayon * 0.6 - _pente.demi_largeur, _pente.demi_largeur - rayon * 0.6)
	var ancre := Node3D.new()
	add_child(ancre)
	ancre.position = _pente.repere_a(avance, ecart).origin
	var sol := Annonces.rond(self, ancre.global_position, rayon, "esquiver", "ventre", _sol_autour(avance, ecart))
	var depuis: float = _pente.plafond_a(avance)
	var goutte := Formes.goutte(1.1)
	Fondu.effacer_aussi(goutte, float(Formes.reglages()["ver"]["opacite_devant"]))
	ancre.add_child(goutte)
	goutte.position.y = depuis
	gouttes.append({"point": ancre.position, "avance": avance, "ecart": ecart, "reste": float(fiche["annonce_s"]),
		"ancre": ancre, "sol": sol, "goutte": goutte, "depuis": depuis})


# La hauteur de la pente près de cet endroit : à cette échelle, un plan incliné.
func _sol_autour(avance: float, ecart: float) -> Callable:
	var ici: Vector3 = _pente.place(avance, ecart)
	var pente: Vector3 = _pente.place(avance + 1.0, ecart) - ici
	var a_plat := Vector3(pente.x, 0.0, pente.z)
	var monte := pente.y / maxf(a_plat.length_squared(), 0.01)
	return func(ou: Vector3) -> float: return ici.y + (ou - ici).dot(a_plat) * monte


# Elle enfle au plafond, se décroche, et touche à la fin de l'annonce.
func _goutter(delta: float) -> void:
	var fiche: Dictionary = _reglages["goutte"]
	var chute := float(fiche["chute_s"])
	for goutte in gouttes.duplicate():
		goutte["reste"] -= delta
		var reste: float = goutte["reste"]
		var enfle := clampf(1.0 - (reste - chute) / (float(fiche["annonce_s"]) - chute), 0.15, 1.0)
		var tombe := clampf(1.0 - reste / chute, 0.0, 1.0)
		goutte["goutte"].scale = Vector3(enfle, enfle * (1.0 + 0.9 * tombe), enfle)
		goutte["goutte"].position.y = lerpf(goutte["depuis"], 0.6, tombe * tombe)
		goutte["sol"].suivre(clampf(1.0 - reste / float(fiche["annonce_s"]), 0.0, 1.0))
		if reste > 0.0:
			continue
		for joueur in _phase.exposes():
			var la: Vector3 = _pente.to_local(joueur.global_position)
			var ici: Vector3 = goutte["point"]
			if absf(la.y - ici.y) < 4.0 and Vector2(la.x - ici.x, la.z - ici.z).length() < float(fiche["rayon"]) \
					and not _phase.gestes().esquive(joueur):
				_phase.plateforme.blesser(joueur, float(fiche["part"]), "acide du plafond")
		_phase.plateforme.son("sable", goutte["ancre"].global_position)
		Gerbe.lancer(self, goutte["ancre"].global_position, float(fiche["rayon"]), 2.8, "acide")
		gouttes.erase(goutte)
		goutte["sol"].frapper()
		goutte["ancre"].queue_free()
