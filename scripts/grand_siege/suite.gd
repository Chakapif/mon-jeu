extends Node3D
## =============================================================================
## suite.gd — Quand le mur ne suffit plus : la mine, le repli, le parvis, l'aube (actes 4 à 7)
## =============================================================================
## Tenir le mur ne gagne pas la nuit : une mine le fait tomber, posée par des porteurs qu'on
## abat depuis le rempart (mine.gd). Ensuite, on recule. Trois arrêts :
## la barricade (si elle est dressée), la herse (herse.gd), la porte de la grande salle.
## La porte de la salle enfoncée, tout est perdu. L'aube arrive à heure fixe, plus tôt si le feu
## du signal brûle : c'est elle qu'on attend.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const Herse := preload("res://scripts/grand_siege/herse.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Mission := preload("res://scripts/mission.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const Mine := preload("res://scripts/grand_siege/mine.gd")

var nuit: Node3D
var mur_tombe := false
var herse: Node3D
## Les porteurs de la mine et la brèche qui avance.
var mine: Node3D
var cible_salle: Node3D
var cible_barricade: Node3D
var seigneur: CharacterBody3D
## Pour un essai : la part de vie qu'il a encore en arrivant.
var chef_entame := 1.0

var _regles: Dictionary
var _feux: Array[Node3D] = []       # devant la grande salle : ce qu'il reste à sa porte
var _aube := 0.0
var _seigneur_venu := false
var _previent := false              # le pan de la mine tremble déjà
var _grain_dans := 0.0


func _ready() -> void:
	name = "Suite"
	_regles = nuit.reglages["suite"]
	herse = Herse.new()
	herse.nuit = nuit
	herse.bougee.connect(_revoir_les_buts)
	add_child(herse)
	var salle: Dictionary = _regles["salle"]
	cible_salle = CibleDeMission.poser(_repere(_point(salle["ou"])), "la porte de la grande salle", int(salle["vie"]), 1.0)
	cible_salle.demi_large = float(salle["demi_large"])
	cible_salle.touchee.connect(func(_pv: int, _de: Node3D) -> void: _montrer_la_salle())
	cible_salle.detruite.connect(func(_de: Node3D) -> void: nuit.perdre("la porte de la grande salle cède"))
	for p: Array in salle["feux"]:
		var brasero := Forteresse.poser(self, "brasero", _point(p))
		_feux.append(Flamme.poser(brasero, Vector3(0, 0.72, 0), 1.15, 12.0))
	_remettre_le_pan()
	mine = Mine.new()
	mine.nuit = nuit
	mine.suite = self
	add_child(mine)


func _point(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


func _repere(ou: Vector3) -> Node3D:
	var repere := Node3D.new()
	repere.position = ou
	add_child(repere)
	return repere


## À appeler à chaque image des actes 4 à 7.
func pas(delta: float) -> void:
	herse.pas(delta)
	var la_mine: Dictionary = _regles["mine"]
	nuit.sol.set_shader_parameter("mine", 0.0 if mur_tombe else maxf(0.5 * mine.part(), clampf(
		(nuit.heure - chute_s() + float(la_mine["tremble_avant_s"])) / 25.0, 0.0, 1.0)))
	_prevenir_de_la_chute(delta)
	if not mur_tombe and nuit.heure >= chute_s():
		_faire_tomber_le_mur()
	if _ouvert() and not est_l_aube() and not nuit.charge.a_choque:
		nuit.flot.verser(delta, "breche" if mur_tombe else "porte")
	if attend_le_seigneur():  # il n'attend pas qu'une place se libère : sans lui, l'aube ne finirait rien
		_envoyer_le_seigneur()
	if nuit.ciel != null:
		nuit.ciel.palir(clampf(1.0 - (aube_s() - nuit.heure) / float(_regles["palit_avant_s"]), 0.0, 1.0))


func attend_le_seigneur() -> bool:
	return not _seigneur_venu and mur_tombe and nuit.heure >= aube_s() - float(_regles["seigneur"]["avant_l_aube_s"])


## L'heure où la mine saute : selon les charges posées (mine.gd), plus tard après une sortie réussie.
func chute_s() -> float:
	return mine.chute_s()


func aube_s() -> float:
	return float(_regles["aube_s"]) - (float(nuit.reglages["preparatifs"]["signal"]["aube_plus_tot_s"]) if nuit.preparatifs.fait("signal") else 0.0)


# --- La mine ---------------------------------------------------------------------------

func pan() -> Node3D:
	return _pan()


func _pan() -> Node3D:
	return nuit.forteresse.get_node(NodePath(_regles["mine"]["pan"]))


# Les torches accrochées à ce pan partent avec lui.
func _torches_du_pan() -> Array:
	return nuit.forteresse.get_children().filter(func(o: Node3D) -> bool:
		return o.has_meta("torche") and absf(o.position.x - _pan().position.x) < 6.0 and o.position.z < 6.0)


func _remettre_le_pan() -> void:
	var pan := _pan()
	pan.visible = true
	for torche: Node3D in _torches_du_pan():
		torche.visible = true
	pan.get_node("Modele").transform = Transform3D.IDENTITY
	for forme: CollisionShape3D in pan.find_children("*", "CollisionShape3D", true, false):
		forme.disabled = false


# Le pan descend d'un bloc, se penche dehors, et la poussière cache le reste.
func _faire_tomber_le_mur() -> void:
	mur_tombe = true
	nuit.flot.attendre(float(_regles["mine"]["repit_s"]))
	var pan := _pan()
	var ou := pan.global_position
	for torche: Node3D in _torches_du_pan():
		torche.visible = false
	for forme: CollisionShape3D in pan.find_children("*", "CollisionShape3D", true, false):
		forme.set_deferred("disabled", true)
	var modele: Node3D = pan.get_node("Modele")
	var chute := create_tween()
	chute.tween_property(modele, "position:y", -11.0, 1.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.parallel().tween_property(modele, "rotation:x", deg_to_rad(-9.0), 1.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.tween_callback(func() -> void: pan.visible = false)
	var tas := Forteresse.poser(self, "eboulis/eboulis_1", ou + Vector3(0, -6.5, -1.6))
	tas.scale.x = 1.35
	chute.parallel().tween_property(tas, "position:y", -1.7, 0.5)
	for cote: Array in [[-3.9, 3.5, 0.4], [4.1, 3.9, 2.1]]:  # sans collision : le pied des escaliers reste libre
		var petit := Forteresse.vue("gravats_petit")
		petit.position = ou + Vector3(cote[0], -1.6, cote[1])
		petit.rotation.y = cote[2]
		add_child(petit)
		create_tween().tween_property(petit, "position:y", 0.0, 0.6).set_delay(1.1)
	_poussiere(ou + Vector3(0, 1.0, 0))
	var heros: CharacterBody3D = nuit.heros()
	get_node("/root/Debug").annoncer_attaque("mine", "souffle")
	if heros != null and heros.global_position.distance_to(ou + Vector3(0, 4.0, 0)) < float(_regles["mine"]["souffle_m"]):
		heros.get_node("CombatJoueur").recevoir_part_de_vie(float(_regles["mine"]["souffle_part"]), "le souffle de la mine")
		nuit.noter("le souffle de la mine a pris le héros")
	nuit.armee.avancer(float(_regles["mine"]["foule_m"]), 14.0)
	for homme: Node3D in nuit.defenseurs:
		homme.se_replier()
	nuit.noter("le mur tombe : %s" % mine.pourquoi())
	mine.finir()
	nuit.son("mur_tombe", ou)


# Le nuage de tout le pan, puis celui qui roule au pied, vers la cour.
func _poussiere(ou: Vector3) -> void:
	Poussiere.souffler(self, ou + Vector3(0, 3.0, 0), Vector3(6.0, 3.5, 1.6), 40, 5.0, Vector3(0, 0, 1.5), 6.5)
	Poussiere.souffler(self, ou + Vector3(0, 0.8, 2.5), Vector3(6.0, 0.6, 1.5), 26, 4.2, Vector3(0, 0, 4.0), 5.0)


# Les dernières secondes : le pan tremble et perd son mortier. C'est le moment de s'en écarter.
func _prevenir_de_la_chute(delta: float) -> void:
	var la_mine: Dictionary = _regles["mine"]
	var reste: float = chute_s() - nuit.heure
	if mur_tombe or reste > float(la_mine["annonce_s"]) or reste <= 0.0:
		return
	if not _previent:
		_previent = true
		_grain_dans = 0.0
		nuit.noter("le pan de la mine tremble, il tombe dans %.1f s" % reste)
		nuit.son("mur_tremble", _pan().global_position)
	var force: float = 0.05 * (1.0 - 0.6 * reste / float(la_mine["annonce_s"]))
	_pan().get_node("Modele").position = Vector3(sin(nuit.heure * 61.0), 0.0, sin(nuit.heure * 47.0)) * force
	_grain_dans -= delta
	if _grain_dans <= 0.0:
		_grain_dans = 0.45
		var x: float = nuit.hasard.randf_range(-5.0, 5.0)
		Poussiere.souffler(self, _pan().global_position + Vector3(x, 6.5, 2.3), Vector3(0.8, 1.5, 0.1), 7, 1.1, Vector3.DOWN * 1.5, 1.8)


# --- Ceux qui entrent ------------------------------------------------------------------

func _ouvert() -> bool:
	return mur_tombe or nuit.porte.est_tombee() or nuit.postes_pris() == nuit.postes.size()


## Les premiers pas de celui qui entre, [param file] de -1 à 1 : ils sont trois de front. Par la
## brèche, il grimpe les gravats ; par la porte, il passe la tour ; par le mur, il est déjà en haut.
func passage(par: String, file: int) -> PackedVector3Array:
	var hasard: RandomNumberGenerator = nuit.hasard
	if par == "breche" and mur_tombe:
		var x: float = _pan().global_position.x + file * 1.7 + hasard.randf_range(-0.5, 0.5)
		return PackedVector3Array([Vector3(x, -4.0, -7.5), Vector3(x, 0.75, -1.8), Vector3(x, 0.1, 3.4)])
	if nuit.porte.est_tombee():
		var x: float = nuit.porte.position.x + file * 1.1 + hasard.randf_range(-0.2, 0.2)
		return PackedVector3Array([Vector3(x, nuit.hauteur(x, -13.0), -13.0), Vector3(x, 0.1, -7.0), Vector3(x, 0.1, 3.0)])
	var poste: Node3D = nuit.postes[hasard.randi() % nuit.postes.size()]
	return PackedVector3Array([poste.global_position + Vector3(0, 0.05, -0.7), poste.global_position + Vector3(file, 0.05, 0.3)])


## Vrai là où l'on ne passe pas de front : la grande porte, la herse et sa rampe.
func etroit(ici: Vector3) -> bool:
	return ici.z < 4.5 or ici.z > 41.0 and ici.z < 63.0 and absf(ici.x + 12.0) < 9.0


## Vrai quand la herse n'arrête plus personne pour de bon.
func herse_perdue() -> bool:
	return herse.etat == Herse.Etat.ENFONCEE


## Pour un essai : le mur est tombé, la herse aussi, ils sont devant et leur brute arrive.
func ouvrir_sur_la_herse() -> void:
	_faire_tomber_le_mur()
	herse.lacher()
	for i in 16:
		nuit.flot.ajouter(PackedVector3Array([Vector3(-16.0 + (i % 8) * 1.2, 0.1, 40.0 - (i / 8) * 1.6)]))
	herse.appeler_la_brute(Vector3(-12.0, 0.1, 22.0))


## Où arrivent ceux qui n'ont pas à grimper : juste derrière la brèche, ou la porte tombée.
func entree() -> Vector3:
	if mur_tombe:
		return Vector3(_pan().global_position.x, 0.2, 3.6)
	return Vector3(nuit.porte.position.x, 0.2, -3.0)


## Ce qu'il lui reste à prendre, de l'endroit où il est.
func but_de(ici: Vector3) -> Node3D:
	if ici.z < 46.0:
		if is_instance_valid(cible_barricade) and cible_barricade.est_debout():
			return cible_barricade
		# Soulevée par la brute, elle les retient encore tous, simples compris, jusqu'à ce qu'elle
		# cède (choix provisoire du 31/12 : une seule règle pour tous).
		if herse.barre() or herse.soulevee():
			return herse.cible
	elif ici.z > 62.0:  # sur le parvis, ceux des nôtres qui le barrent d'abord
		var homme := _homme_devant(ici)
		if homme != null:
			return homme.cible
	return cible_salle


# Le plus proche des nôtres qui se bat devant la salle, s'il n'a pas déjà trois ennemis sur lui.
func _homme_devant(ici: Vector3) -> Node3D:
	var choisi: Node3D = null
	var loin := 9.0
	for homme: Node3D in nuit.defenseurs:
		if homme.etat in [homme.Etat.DEBOUT, homme.Etat.A_LA_SALLE] and homme.cible.est_debout() and homme.global_position.z > 60.0:
			var a := homme.global_position.distance_to(ici)
			if a < loin and nuit.flot.pres_de(homme.global_position, 1.9) < 3:
				loin = a
				choisi = homme
	return choisi


# La herse a bougé : chacun revoit où il va.
func _revoir_les_buts() -> void:
	for ennemi: CharacterBody3D in nuit.vivants():
		if ennemi.marche != null and ennemi.is_physics_processing() and ennemi != herse.brute:
			ennemi.marche.viser(but_de(ennemi.global_position))
	nuit.flot.revoir()
	if herse_perdue():
		for homme: Node3D in nuit.defenseurs:
			homme.se_replier()


## Le seigneur draugr s'il est dans le jeu ; sinon son remplaçant (« sinon »).
func fiche_du_seigneur() -> Dictionary:
	var s: Dictionary = _regles["seigneur"]
	return s["sinon"] if Catalogue.obtenir_pnj(s["pnj"]).is_empty() else s


func _envoyer_le_seigneur() -> void:
	var s := fiche_du_seigneur()
	_seigneur_venu = true
	seigneur = nuit.creer(s["pnj"], entree(), "le seigneur des morts")
	seigneur.renforcer(float(s["vie"]), float(s["degats"]))
	if chef_entame < 1.0:
		seigneur.personnage.definir_pv(maxi(roundi(seigneur.pv_max * chef_entame), 1))
	seigneur.modele_racine.scale *= float(s["echelle"])
	seigneur.inebranlable = true
	seigneur.distance_abandon = 0.0
	seigneur.distance_detection = 300.0  # c'est le héros qu'il veut, pas la porte
	seigneur.mort.connect(func() -> void: nuit.noter("le seigneur des morts est tombé"))
	nuit.noter("le seigneur des morts entre")
	nuit.son("cor_des_morts")


# --- La salle et l'aube ----------------------------------------------------------------

## Un des nôtres est arrivé : la porte tient mieux.
func accueillir() -> void:
	if not cible_salle.est_debout():
		return
	var de_plus := int(nuit.reglages["defenseurs"]["salle_vie_chacun"])
	cible_salle.pv_max += de_plus
	cible_salle.pv += de_plus
	_montrer_la_salle()
	nuit.noter("un défenseur rejoint la grande salle")


func _montrer_la_salle() -> void:
	var part: float = float(cible_salle.pv) / cible_salle.pv_max
	nuit.etat_porte.montrer(part)
	for i in _feux.size():  # ils s'éteignent un à un
		_feux[i].force = clampf(part * _feux.size() - i, 0.0, 1.0)


func chef_abattu() -> bool:
	return _seigneur_venu and not (is_instance_valid(seigneur) and seigneur.est_vivant())


## Vrai quand l'aube est là. À appeler après pas().
func est_l_aube() -> bool:
	return nuit.heure >= aube_s()


## Secondes écoulées depuis que la nuit est tenue.
func depuis_l_aube() -> float:
	return _aube


## Le jour monte, ils brûlent, l'armée s'en va.
func faire_lever_le_jour(delta: float) -> void:
	if _aube == 0.0:
		for i in nuit.defenseurs.size():
			nuit.defenseurs[i].voir_l_aube(_point(nuit.reglages["defenseurs"]["aube"]) + Vector3((i % 10) * 3.1, 0, 0.7 * (i % 2) + 1.6 * (i / 10)))
	_aube += delta
	if nuit.ciel != null:
		var part := clampf(maxf(_aube / 22.0, nuit.charge.jour()), 0.0, 1.0)
		nuit.ciel.aube(part)
		nuit.armee.eclairer(part)
		nuit.flot.eclairer(part)
		nuit.traces.eclairer(part)
		nuit.sol.set_shader_parameter("reflet", Color(0.34, 0.42, 0.52).lerp(Color(0.85, 0.62, 0.45), part))
	var restent: Array[CharacterBody3D] = nuit.vivants()
	# La débandade d'abord (charge.gd) : le jour n'achève que ceux qu'elle a laissés, vrais et simples.
	if _aube > 2.0 and nuit.charge.fuite_finie() and fmod(_aube, 0.7) < delta:
		if not restent.is_empty():
			Mission.blesser(restent[0], 100000000, "aube", "la lumière du jour")
		for i in 3:
			var simple: Variant = nuit.flot.le_plus_pres(nuit.heros().global_position, INF)
			if simple != null:
				nuit.flot.blesser(simple, 10.0, "l'aube", "la lumière du jour")
