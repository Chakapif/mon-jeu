extends Node3D
## =============================================================================
## corps_bronze.gd — Le corps de bronze de Talos : son modèle, ses gestes, ses pieds posés là où le combat les met
## =============================================================================
## PAS ENCORE BRANCHÉ, PAS ENCORE ESSAYÉ : le jeu joue toujours corps_talos.gd (les colonnes). Ce fichier prendra sa
## place, sous son nom, quand le modèle sera dans assets/creatures/talos/ et que test_talos l'aura joué.
##
## talos.gd calcule où sont ses pieds, ses mains et son bassin (les champs ci-dessous) ; ce corps n'en fait que l'image,
## et ne change rien au combat : ni durée, ni zone, ni cible. Aucune collision : on passe entre ses jambes.
##
## Le modèle (assets/creatures/talos/talos.glb, fait par outils/talos/) est en seize pièces rigides sur un squelette.
## Le geste joué suit l'état du combat, lu sur le parent : endormi, l'éveil, debout, le pied levé, la frappe des deux
## mains, la chute à genoux, à genoux, le relevé, abattu. Puis pose_talos.gd mène les jambes aux pieds du combat : un
## pied posé ne glisse pas, même quand le geste bouge le bassin. Il n'a pas de clou au talon : le talon découvert
## se voit à son pied, qui luit d'or.
##
## Ce qui se voit en plus : le bronze qui rougit depuis les pieds (chauffer()), la lumière d'or au tibia (dorer()),
## l'œil qui s'allume à l'éveil et pâlit à genoux. Réglages : « corps » et « modele » de talos.json. Journal : [talos].

const MODELE := "res://assets/creatures/talos/talos.glb"
const Pose := preload("res://scripts/mondes/talos/pose_talos.gd")
const LUEURS := preload("res://scripts/mondes/talos/lueurs_talos.gdshader")
const NOM_JOURNAL := "talos"
## Les états de talos.gd (son enum Etat), que ce corps lit sans charger le script du combat.
const ATTEND := 0
const EVEIL := 1
const ANNONCE := 3
const REPRISE := 5
const GENOU := 6
const CHUTE := 7
const MORT := 8
## Les pièces dont la lueur se règle une à une : leur rang dans le modèle (outils/talos/pieces.py).
const PIECES := 16
const JAMBES: Array[int] = [7, 14]
const PIEDS: Array[int] = [8, 15]

var reglages: Dictionary
## Où sont les morceaux, dans le repère du monde (talos.gd les calcule).
var bassin := Vector3.ZERO
var pieds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var mains: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var devant := Vector3.FORWARD
var genoux := 0.0              # 0 debout, 1 à genoux
var penche := 0.0              # 0 droit, 1 penché en avant
## Le geste joué, pour le journal et les essais.
var geste := ""

var _fiche: Dictionary
var _modele: Node3D
var _squelette: Skeleton3D
var _joueur: AnimationPlayer
var _pose: Pose
var _mailles: Array[MeshInstance3D] = []
var _bronze: StandardMaterial3D
var _lueurs: ShaderMaterial
var _suite := ""               # le geste qui vient après celui qui se joue
var _etat_vu := -1
var _attaque_vue := ""
var _colere := 0
var _oeil := 0.0
var _chaleur := 0.0
var _or := -1
var _part_d_or := 0.0
var _luit := false
var _sortie_clou := 0.0
var _place := Vector3.ZERO
var _place_connue := false
var _creux := 0.0              # le bassin qui s'enfonce quand un pied se pose (mètres)
var _vitesse_creux := 0.0
var _leves: Array[float] = [0.0, 0.0]
var _decale_x := 0.0
var _pied_a_voir := false


func _init(fiche: Dictionary) -> void:
	reglages = fiche
	_fiche = fiche.get("modele", {})
	name = "CorpsTalos"


func _ready() -> void:
	if not ResourceLoader.exists(MODELE):
		_noter("corps : le modèle manque (%s), rien ne se voit" % MODELE)
		return
	_modele = (load(MODELE) as PackedScene).instantiate()
	_modele.scale = Vector3.ONE * float(reglages["taille_m"]) / float(_fiche["taille_m"])
	add_child(_modele)
	_modele.top_level = true
	_squelette = _modele.find_children("*", "Skeleton3D", true, false)[0]
	_joueur = _modele.find_children("*", "AnimationPlayer", true, false)[0]
	_pose = Pose.new()
	_pose.name = "PoseDuCombat"
	_pose.penche_bassin_deg = float(_fiche["penche_bassin_deg"])
	_pose.penche_torse_deg = float(_fiche["penche_torse_deg"])
	_squelette.add_child(_pose)
	_lueurs = ShaderMaterial.new()
	_lueurs.shader = LUEURS
	_lueurs.set_shader_parameter("pieces", float(PIECES))
	_lueurs.set_shader_parameter("couleur_chaude", _couleur("cuivre_rouge"))
	_lueurs.set_shader_parameter("couleur_or", _couleur("or"))
	var triangles := 0
	var loin := float(_fiche["loin_m"])
	for maille: MeshInstance3D in _modele.find_children("*", "MeshInstance3D", true, false):
		_mailles.append(maille)
		# De près le maillage entier, au-delà de « loin_m » sa version légère : un seul des deux est dessiné.
		if str(maille.name).begins_with("TalosLoin"):
			maille.visibility_range_begin = loin
			maille.visibility_range_begin_margin = 6.0
		else:
			maille.visibility_range_end = loin
			maille.visibility_range_end_margin = 6.0
			triangles = _triangles(maille.mesh)
			if _bronze == null and maille.mesh.get_surface_count() > 0:
				_bronze = (maille.mesh.surface_get_material(0) as StandardMaterial3D).duplicate()
	# Sa matière est copiée : l'éclat de l'œil se règle sur ce Talos-ci, pas sur le fichier.
	for maille in _mailles:
		if _bronze != null:
			maille.set_surface_override_material(0, _bronze)
	for nom: String in _joueur.get_animation_list():
		if _fiche["boucles"].has(nom):
			_joueur.get_animation(nom).loop_mode = Animation.LOOP_LINEAR
	_joueur.animation_finished.connect(_sur_geste_fini)
	_jouer("endormi", 0.0)
	_noter("corps : le modèle de bronze, %d triangles de près, %d os, %d gestes" % [triangles, _squelette.get_bone_count(), _joueur.get_animation_list().size()])


## Vrai si le modèle est là, avec son squelette et ses gestes.
func complet() -> bool:
	return _squelette != null and _joueur != null and _joueur.has_animation("tombe_a_genoux")


## Le bronze rougit depuis les pieds : 0 froid, 1 au plus chaud.
func chauffer(part: float) -> void:
	_chaleur = clampf(part, 0.0, 1.0)


## La lumière d'or au tibia de [param jambe] (0 ou 1) ; -1 : aucune.
func dorer(jambe: int, part: float) -> void:
	_or = jambe
	_part_d_or = clampf(part, 0.0, 1.0) if jambe >= 0 else 0.0


## Le talon découvert : son pied luit. Il n'y a plus de clou à voir ; [param sortie] ne sert qu'à la place de la cible.
func clou(luit: bool, sortie: float) -> void:
	_luit = luit
	_sortie_clou = sortie


## Où sont les talons (pour la cible) : la même place qu'avec l'ancien corps, le combat n'en change pas.
func talon(i: int) -> Vector3:
	var arriere := -devant.lerp(Vector3.DOWN, genoux * 0.8).normalized()
	return pieds[i] + Vector3.UP * 0.3 + arriere * (float(reglages["pied"][2]) / 2.0 + 0.4 * _sortie_clou)


func hauteur_totale() -> float:
	return _place.y + float(reglages["taille_m"])


## Vrai si le pied [param i] du combat est le pied gauche du modèle.
func est_gauche(i: int) -> bool:
	var cote := _gauche()
	return (pieds[i] - pieds[1 - i]).dot(cote) > 0.0


func _process(delta: float) -> void:
	if _squelette == null:
		return
	var combat := get_parent()
	if combat == null or not ("etat" in combat and "attaque" in combat):
		return
	_suivre_le_combat(combat)
	# Le modèle se tient entre ses pieds, au sol, et regarde devant lui. Il y glisse doucement : quand le combat déplace
	# d'un coup son milieu (un pied vient de tomber loin), c'est le poids qui passe, les pieds posés ne bougent pas.
	var sol := minf(pieds[0].y, pieds[1].y)
	var milieu := (pieds[0] + pieds[1]) / 2.0
	var but := Vector3(milieu.x, sol, milieu.z)
	if not _place_connue or _place.distance_to(but) > float(_fiche["saut_m"]):
		_place = but
		_place_connue = true
	else:
		_place = _place.lerp(but, 1.0 - exp(-delta * float(_fiche["suit_par_s"])))
	var face := Vector3(devant.x, 0.0, devant.z)
	if face.length() < 0.01:
		face = Vector3.FORWARD
	_modele.global_transform = Transform3D(Basis.looking_at(face.normalized(), Vector3.UP, true).scaled(_modele.scale), _place)
	_poser_les_jambes(delta, sol)
	_poser_les_bras(combat)
	_eclairer(delta, combat)


# --- Le geste suit le combat ---------------------------------------------------------------

func _suivre_le_combat(combat: Node) -> void:
	var etat: int = combat.etat
	var attaque: String = combat.attaque
	if etat != _etat_vu:
		var avant := _etat_vu
		_etat_vu = etat
		match etat:
			ATTEND:
				_jouer("endormi")
			EVEIL:
				_jouer("eveil", 0.15, "debout")
			GENOU, CHUTE:
				_jouer("tombe_a_genoux", 0.12, "a_genoux")
			MORT:
				_jouer("abattu", 0.3)
			_:
				if avant == GENOU and int(combat.phase) < 2:
					_colere += 1
					_jouer("se_releve", 0.1, "debout")
				elif avant == ATTEND or avant == -1:
					_jouer(_repos(combat))
		# Le pied est tombé : le corps revient sur ses deux pieds, là où le combat les a mis.
		if etat == REPRISE and geste.begins_with("lever_pied"):
			_jouer(_repos(combat), 0.5)
	if attaque != _attaque_vue:
		_attaque_vue = attaque
		_pied_a_voir = etat == ANNONCE and attaque == "ecrasement" and int(combat.phase) < 2
		if etat == ANNONCE and attaque == "main" and int(combat.phase) < 2:
			_jouer("frappe_mains", 0.2, "debout", true)
	# Le pied qui monte pour écraser : on sait lequel dès qu'il quitte le sol.
	if _pied_a_voir:
		for i in 2:
			if _leves[i] > 0.05:
				_pied_a_voir = false
				_jouer("lever_pied_" + ("g" if est_gauche(i) else "d"), 0.15, "debout", true)
				break
	if geste in ["debout", "a_genoux"] and geste != _repos(combat) and etat not in [GENOU, CHUTE, MORT, ATTEND, EVEIL]:
		_jouer(_repos(combat), 0.4)


func _repos(combat: Node) -> String:
	return "a_genoux" if int(combat.phase) >= 2 else "debout"


# [param recommence] : même si ce geste se joue déjà, il repart du début.
func _jouer(nom: String, fondu := 0.3, ensuite := "", recommence := false) -> void:
	_suite = ensuite
	if not _joueur.has_animation(nom) or (nom == geste and not recommence):
		return
	if nom == geste:
		_joueur.stop()
	geste = nom
	_joueur.play(nom, fondu)
	_noter("geste : %s" % nom)


func _sur_geste_fini(_nom: StringName) -> void:
	if _suite != "":
		var suite := _suite
		if suite == "debout":
			suite = _repos(get_parent())
		_jouer(suite, 0.35)


# --- Les jambes et les bras ----------------------------------------------------------------

func _poser_les_jambes(delta: float, sol: float) -> void:
	var base := _modele.global_transform.basis.orthonormalized()
	var cheville: Array = _fiche["cheville_m"]
	var echelle := _modele.scale.x
	var max_leve := float(_fiche["leve_max_m"])
	var part_leve := float(_fiche["leve_part"])
	_pose.jambes = true
	var porte := 0.0
	for i in 2:
		var gauche := est_gauche(i)
		var rang := 0 if gauche else 1
		# Le combat lève le pied plus haut que la jambe ne monte : on en garde une part, la même pour tous les pas.
		var leve := maxf(pieds[i].y - sol, 0.0)
		if _leves[i] > 0.25 and leve <= 0.02:
			_vitesse_creux -= float(_fiche["choc_m_s"])  # le pied vient de se poser : le bassin s'enfonce
		_leves[i] = leve
		var vu := minf(leve * part_leve, max_leve)
		var ecart := Vector3(float(cheville[0]) * (1.0 if gauche else -1.0), float(cheville[1]), float(cheville[2])) * echelle
		_pose.chevilles[rang] = Vector3(pieds[i].x, sol + vu, pieds[i].z) + base * ecart
		_pose.pointes[rang] = deg_to_rad(float(_fiche["pointe_deg"])) * clampf(vu / max_leve, 0.0, 1.0)
		porte += (1.0 if gauche else -1.0) * clampf(vu / max_leve, 0.0, 1.0)
	# Le poids passe sur la jambe qui porte : le bassin s'écarte du pied levé. Et il s'enfonce à chaque pose, puis remonte.
	if geste.begins_with("lever_pied"):
		porte = 0.0  # ce geste porte déjà le bassin sur l'autre jambe
	_decale_x = lerpf(_decale_x, -porte * float(_fiche["appui_m"]), 1.0 - exp(-delta * 6.0))
	_vitesse_creux += (-_creux * float(_fiche["ressort"]) - _vitesse_creux * float(_fiche["frein"])) * delta
	_creux = clampf(_creux + _vitesse_creux * delta, -0.5, 0.2)
	_pose.decale = Vector3(_decale_x, _creux, 0.0)


func _poser_les_bras(combat: Node) -> void:
	var libre := geste in ["debout", "a_genoux"]
	_pose.penche = penche if libre else 0.0
	var attaque: String = combat.attaque
	for i in 2:
		var rang := 0 if _main_gauche(i) else 1
		_pose.poignets[rang] = mains[i] + Vector3.UP * float(_fiche["poignet_m"])
		var veut := 0.0
		if libre:
			veut = smoothstep(0.05, 0.5, penche)
			if i == 0 and int(combat.etat) == ANNONCE and attaque in ["paume", "rocher"]:
				veut = 1.0
		_pose.suit[rang] = move_toward(_pose.suit[rang], veut, get_process_delta_time() * 3.0)


# --- Ce qui luit ---------------------------------------------------------------------------

func _eclairer(delta: float, combat: Node) -> void:
	var etat: int = combat.etat
	var voulu := float(_fiche["oeil"]["eveille"]) + float(_fiche["oeil"]["par_colere"]) * minf(_colere, 3)
	if etat == ATTEND or etat == MORT:
		voulu = 0.0
	elif etat == GENOU or etat == CHUTE or geste == "a_genoux":
		voulu = float(_fiche["oeil"]["a_genoux"]) * (0.6 + 0.4 * sin(Time.get_ticks_msec() / 90.0))
	elif geste == "se_releve":
		voulu = float(_fiche["oeil"]["colere"])
	_oeil = move_toward(_oeil, voulu, delta * 4.0)
	if _bronze != null:
		_bronze.emission_energy_multiplier = _oeil
	var talon_ouvert: int = combat.talon_ouvert
	var ors: Array[float] = [0.0, 0.0, 0.0, 0.0]  # jambe gauche, jambe droite, pied gauche, pied droit
	for i in 2:
		var rang := 0 if est_gauche(i) else 1
		if i == _or:
			ors[rang] = _part_d_or
		if _luit and (talon_ouvert == i or talon_ouvert == 2):
			ors[2 + rang] = 0.75 + 0.25 * sin(Time.get_ticks_msec() / 160.0)
	var actif := _chaleur > 0.005 or ors.max() > 0.005
	if actif:
		_lueurs.set_shader_parameter("chaleur", _chaleur)
		_lueurs.set_shader_parameter("or_jambes", Vector2(ors[0], ors[1]))
		_lueurs.set_shader_parameter("or_pieds", Vector2(ors[2], ors[3]))
		_lueurs.set_shader_parameter("rang_jambes", Vector2(JAMBES[0], JAMBES[1]))
		_lueurs.set_shader_parameter("rang_pieds", Vector2(PIEDS[0], PIEDS[1]))
	for maille in _mailles:
		maille.material_overlay = _lueurs if actif else null


# --- Outils ---------------------------------------------------------------------------------

# La gauche de Talos, dans le monde.
func _gauche() -> Vector3:
	var face := Vector3(devant.x, 0.0, devant.z)
	if face.length() < 0.01:
		face = Vector3.FORWARD
	return Basis.looking_at(face.normalized(), Vector3.UP, true).x


func _main_gauche(i: int) -> bool:
	return (mains[i] - mains[1 - i]).dot(_gauche()) > 0.0


func _triangles(maillage: Mesh) -> int:
	var total := 0
	for s in maillage.get_surface_count():
		var tableaux := maillage.surface_get_arrays(s)
		var indices: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
		total += indices.size() / 3 if not indices.is_empty() else (tableaux[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _couleur(cle: String) -> Color:
	var c: Array = reglages[cle]
	return Color(c[0], c[1], c[2])


func _noter(message: String) -> void:
	if is_inside_tree() and has_node("/root/Debug"):
		get_node("/root/Debug").noter(NOM_JOURNAL, message)
