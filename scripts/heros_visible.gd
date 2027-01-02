class_name HerosVisible
extends SkeletonModifier3D
## =============================================================================
## heros_visible.gd — Un autre corps que le chevalier, avec ses mouvements
## =============================================================================
## Le chevalier (nœud « Knight ») reste en place et joue toutes les animations :
## il est le pilote, on ne le dessine plus. Godot (RetargetModifier3D) recopie
## chacune de ses poses sur le corps choisi, quel que soit le clip : il n'y a
## aucune liste d'animations ici, une nouvelle marche sans rien changer.
##
## Ce nœud passe juste après cette copie et règle ce que Godot ne sait pas faire
## entre deux corps de tailles différentes :
## - poser le corps à la même hauteur du sol que le chevalier ;
## - ramener sur ce corps les os où l'on accroche des choses (mains, dos, tête).
##   Un BoneAttachment3D sur « handslot.r » du chevalier se retrouve donc dans la
##   main que l'on voit : ceux qui accrochent une arme n'ont rien à savoir.
##
## Pour lire en script où est un de ces os, passer par HerosVisible.pose().
##
## Choix : le système « heros_rodeur », réservé à la carte d'essai, et « heros_realiste »
## pour le corps à la cape de laine (cape_heros.gd) ; « heros_rodeur » éteint, rien ici
## ne touche au chevalier. Corps : bdd/data/heros.json.

const CapeHeros := preload("res://scripts/cape_heros.gd")
const DOIGTS := ["index", "middle", "ring", "pinky"]
const COTES := ["l", "r"]
const TRONC := ["hips", "chest", "head"]
## Un membre pivote sur son premier os ; les autres ne doivent pas passer sous le sol.
const MEMBRES := [["upperleg.l", "lowerleg.l", "foot.l", "toes.l"], ["upperleg.r", "lowerleg.r", "foot.r", "toes.r"],
	["upperarm.l", "lowerarm.l", "hand.l"], ["upperarm.r", "lowerarm.r", "hand.r"]]
## Le dos est couché en dessous de cette pente (hauteur du buste pour 1 m), debout au-dessus.
const DOS_COUCHE := 0.35
const DOS_DEBOUT := 0.7
## La main du chevalier, sur le corps, quand l'outil frappe et quand il est levé (m).
const OUTIL_BAS := 0.8
const OUTIL_LEVE := 1.3
## Écart entre les mains du chevalier : sur la même arme, puis chacune de son côté (m).
const MAINS_JOINTES := 0.6
const MAINS_ECARTEES := 0.8
## Le temps de passer d'une prise à l'autre : arme portée, en joue, sort (s).
const FONDU_DES_PRISES := 0.12

## Seuls les tests le changent.
static var chemin_fiches := "res://scripts/bdd/data/heros.json"

var _corps: Skeleton3D
var _fiche: Dictionary
var _echelle := 1.0
var _bassins := Vector2i(-1, -1)  # os du bassin : chevalier, corps
var _appuis_pilote: Array = []    # [os, distance au bord du corps]
var _appuis_corps: Array = []
var _appuis_tronc: Array = []
var _membres: Array = []          # [os du pivot, ses appuis]
var _prises := {}   # comment il tient chaque arme : la même table pour tous les corps
var _etats := {"repos": 0.0, "visee": 0.0, "sort": 0.0, "garde": 0.0}  # AnimationChevalier.etat_de_l_arme(), adouci
var _animations: Node
var _mains := {}    # "l"/"r" -> ce qui ne change pas d'une image à l'autre
var _places := {}   # os du chevalier -> sa place sur le corps visible
var _serrees := {}  # "l"/"r" -> la main tient quelque chose
var _poings := false  # les deux mains serrées sur ce qui n'est pas accroché à elles


## Habille [param chevalier] du rôdeur. Système éteint, ou modèle introuvable : il
## reste tel quel. Renvoie le nœud ajouté, ou null.
static func habiller(chevalier: Node3D) -> HerosVisible:
	if not Catalogue.systeme_actif("heros_rodeur"):
		return null
	var fiches := _lire_fiches()
	var fiche: Dictionary = fiches["rodeur"]
	if Catalogue.systeme_actif("heros_realiste"):
		var realiste: Dictionary = fiches[fiches["realiste"]]
		if ResourceLoader.exists(realiste["modele"]):
			fiche = realiste
	var modele: String = fiche["modele"]
	var scene := load(modele) as PackedScene if ResourceLoader.exists(modele) else null
	var pilotes := chevalier.find_children("*", "Skeleton3D", true, false)
	if scene == null or pilotes.is_empty():
		push_warning("heros_visible.gd : corps « %s » introuvable" % modele)
		_noter(chevalier, "corps « %s » introuvable : le chevalier reste" % modele)
		return null
	var heros := HerosVisible.new()
	heros.name = "HerosVisible"
	heros._prises = fiches.get("prises", {})
	heros._installer(pilotes[0], scene.instantiate(), fiche, fiches["chevalier"]["appuis"])
	_noter(chevalier, "corps visible : %s" % fiche["nom"])
	return heros


static func _lire_fiches() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin_fiches))
	return lu if lu is Dictionary else {}


## La place de l'os [param os] sur le corps que l'on voit, dans le repère du
## squelette [param pilote]. Avec le chevalier, c'est la pose de l'os.
static func pose(pilote: Skeleton3D, os: String) -> Transform3D:
	var heros := pilote.get_node_or_null("HerosVisible") as HerosVisible
	if heros != null and heros._places.has(os):
		return heros._places[os]
	return pilote.get_bone_global_pose(pilote.find_bone(os))


## Où se placer pour frapper un tronc : une part de la distance du chevalier,
## dont l'outil est plus long. 1 avec lui.
static func portee_outils(joueur: Node) -> float:
	var heros := joueur.find_child("HerosVisible", true, false) as HerosVisible
	return 1.0 if heros == null else float(heros._fiche["portee_outils"])


## Plus dessiné, ni son ombre, mais toujours là pour qui le cherche.
static func cacher(piece: MeshInstance3D) -> void:
	piece.layers = 0
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Le squelette que l'on voit, et sa fiche dans heros.json.
func corps() -> Skeleton3D:
	return _corps


func fiche_du_corps() -> Dictionary:
	return _fiche


## Vrai si [param joueur] n'est plus le chevalier.
static func habille(joueur: Node) -> bool:
	return joueur.find_child("HerosVisible", true, false) != null


## La place du bouclier rangé dans le dos, sur l'os « chest » : la même quelle que
## soit l'arme. [param du_chevalier] avec lui. [param modele] : son fichier ; un grand
## bouclier s'y range plus bas (« dos » d'une prise, un écart), aussi près du corps.
static func bouclier_au_dos(joueur: Node, du_chevalier: Transform3D, modele := "") -> Transform3D:
	var heros := joueur.find_child("HerosVisible", true, false) as HerosVisible
	if heros == null:
		return du_chevalier
	var fiche: Dictionary = heros._fiche["bouclier_au_dos"]
	var place: Array = fiche["place"]
	var prise: Dictionary = heros._prises.get(modele.get_file().get_basename(), {})
	var ecart: Array = prise.get("dos", [0.0, 0.0, 0.0])
	# Son dos change de courbe avec l'arme : un grand bouclier s'en écarterait, ou y entrerait.
	var arme := heros.get_parent().get_node_or_null("Equipement_arme") as BoneAttachment3D
	if arme != null and arme.get_child_count() > 0 and prise.has("dos_avec"):
		var nom := arme.get_child(0).scene_file_path.get_file().get_basename().trim_suffix("_neant")
		ecart = prise["dos_avec"].get(nom, ecart)
	var degres: Array = fiche["degres"]
	return Transform3D(Basis.from_euler(Vector3(degres[0], degres[1], degres[2]) * PI / 180.0),
		(_vecteur(place) + _vecteur(ecart)) / float(heros._fiche["echelle_objets"]))


## Où toucher le dos avec une arme rangée, sur l'os « chest ». [param du_chevalier] pour
## un corps sans place à lui : la cape de laine, elle, est épaisse.
static func arme_au_dos(joueur: Node, du_chevalier: Vector3) -> Vector3:
	var heros := joueur.find_child("HerosVisible", true, false) as HerosVisible
	if heros == null or not heros._fiche.has("arme_au_dos"):
		return du_chevalier
	var place: Array = heros._fiche["arme_au_dos"]
	return Vector3(place[0], place[1], place[2]) / float(heros._fiche["echelle_objets"])


## Ferme les deux mains sur quelque chose qui n'est pas accroché à elles (la barre
## du planeur), ou les rouvre. Sans effet avec le chevalier, qui n'a pas de doigts.
static func serrer(pilote: Skeleton3D, oui: bool) -> void:
	var heros := pilote.get_node_or_null("HerosVisible") as HerosVisible
	if heros != null:
		heros._poings = oui


static func _noter(noeud: Node, message: String) -> void:
	var debug := noeud.get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("heros", message)


func _installer(pilote: Skeleton3D, scene: Node, fiche: Dictionary, appuis: Dictionary) -> void:
	_fiche = fiche
	_echelle = fiche["echelle"]
	_corps = scene.find_children("*", "Skeleton3D", true, false)[0]
	# Aucune couche : plus dessiné, mais toujours là pour qui le cherche.
	for piece: MeshInstance3D in pilote.find_children("*", "MeshInstance3D", true, false):
		piece.layers = 0
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Les deux squelettes donnent le même nom aux mêmes os.
	var communs := []
	for i in pilote.get_bone_count():
		if _corps.find_bone(pilote.get_bone_name(i)) >= 0:
			communs.append(pilote.get_bone_name(i))
	var profil := SkeletonProfile.new()
	profil.bone_size = communs.size()
	for i in communs.size():
		profil.set_bone_name(i, communs[i])
	var copie := RetargetModifier3D.new()
	copie.name = "CopieDesPoses"
	copie.profile = profil
	copie.use_global_pose = false
	# Les angles seulement : le corps garde ses propres longueurs d'os.
	copie.enable = RetargetModifier3D.TRANSFORM_FLAG_ROTATION
	pilote.add_child(copie)
	_corps.owner = null
	_corps.get_parent().remove_child(_corps)
	scene.free()
	copie.add_child(_corps)
	_corps.name = "Corps"
	_corps.transform = Transform3D(Basis.from_scale(Vector3.ONE * _echelle), Vector3.ZERO)

	_bassins = Vector2i(pilote.find_bone("hips"), _corps.find_bone("hips"))
	_appuis_pilote = _lire_appuis(pilote, appuis)
	_appuis_corps = _lire_appuis(_corps, fiche["appuis"])
	_appuis_tronc = _lire_appuis(_corps, fiche["appuis"], TRONC)
	for membre: Array in MEMBRES:
		_membres.append([_corps.find_bone(membre[0]), _lire_appuis(_corps, fiche["appuis"], membre.slice(1))])
	for cote: String in COTES:
		_preparer_la_main(pilote, cote)
	pilote.add_child(self)
	pilote.child_entered_tree.connect(_sur_nouvel_enfant)
	CapeHeros.poser(_corps, pilote, fiche)


static func _lire_appuis(squelette: Skeleton3D, appuis: Dictionary, choisis: Array = appuis.keys()) -> Array:
	var liste := []
	for os: String in choisis:
		if appuis.has(os) and squelette.find_bone(os) >= 0:
			liste.append([squelette.find_bone(os), float(appuis[os])])
	return liste


# Un autre script peut retoucher la pose du chevalier (un SkeletonModifier3D de
# plus) : la copie doit passer après lui.
func _sur_nouvel_enfant(enfant: Node) -> void:
	if enfant is SkeletonModifier3D and enfant != self and enfant != _corps.get_parent():
		_passer_en_dernier.call_deferred()


func _passer_en_dernier() -> void:
	var pilote := get_parent()
	pilote.move_child(_corps.get_parent(), -1)
	pilote.move_child(self, -1)


func _process_modification_with_delta(delta: float) -> void:
	var pilote := get_skeleton()
	if pilote == null or _corps == null:
		return
	# Un clip d'apparition réduit le chevalier à un point : aucun sens à copier.
	if absf(pilote.get_bone_global_pose(_bassins.x).basis.determinant()) < 0.001:
		return
	_poser_au_sol(pilote)
	var droite := pilote.get_bone_global_pose(_mains["r"]["prise"])
	var gauche := pilote.get_bone_global_pose(_mains["l"]["prise"])
	var outil := _tenu(pilote, "handslot.r")
	var prise := _prise(outil)
	if prise.get("penche", false):
		_se_pencher(droite.origin.y / _echelle)
	_placer(pilote, "chest", _corps.find_bone("chest"), _fiche["echelle_objets"])
	_placer(pilote, "head", _corps.find_bone("head"), _fiche["echelle_tete"])
	_suivre_les_etats(delta)
	for etat: String in ["repos", "visee", "sort"]:
		if prise.has(etat) and _etats[etat] > 0.0:
			_porter(pilote, "r", prise[etat], smoothstep(0.0, 1.0, _etats[etat]))
	var bouclier := _bouclier_en_main(pilote)
	if bouclier.has("garde") and _etats["garde"] > 0.0:
		_porter(pilote, "l", bouclier["garde"], smoothstep(0.0, 1.0, _etats["garde"]))
	_placer_la_main(pilote, "r")
	var aide := _tenir_a_deux_mains(pilote, outil, prise, droite.origin.distance_to(gauche.origin))
	_placer_la_main(pilote, "l", aide > 0.5)


# Debout, accroupi, en roulade, couché ou en l'air : le point le plus bas des deux
# corps est à la même hauteur. Le chevalier a des jambes bien plus courtes. Lui
# s'enfonce de quelques centimètres dans certains clips : ça, on ne le copie pas.
func _poser_au_sol(pilote: Skeleton3D) -> void:
	var voulu := pilote.get_bone_global_pose(_bassins.x).origin / _echelle
	var sol := maxf(_plus_bas(pilote, _appuis_pilote), 0.0) / _echelle
	var buste := _corps.get_bone_global_pose(_appuis_tronc[1][0]).origin
	var dos := buste - _corps.get_bone_global_pose(_bassins.y).origin
	var couche := 1.0 - smoothstep(DOS_COUCHE, DOS_DEBOUT, dos.normalized().y)
	if couche > 0.0:  # le dos à plat, du bassin aux épaules
		_lever(_bassins.y, buste, _bas(_corps, _appuis_tronc[0]) - _bas(_corps, _appuis_tronc[1]), couche)
	var bassin := _corps.get_bone_global_pose(_bassins.y)
	var bas := lerpf(_plus_bas(_corps, _appuis_corps), _plus_bas(_corps, _appuis_tronc), couche)
	_corps.set_bone_pose_position(_bassins.y, _repere_du_parent(_bassins.y).affine_inverse()
		* Vector3(voulu.x, bassin.origin.y + sol - bas, voulu.z))
	if couche > 0.0:
		for membre: Array in _membres:
			_sortir_du_sol(membre[0], membre[1], sol, couche)


# Couché, le dos se pose : ses jambes, bien plus longues que celles du chevalier,
# passeraient alors sous le sol. Elles remontent, comme les bras.
func _sortir_du_sol(pivot: int, appuis: Array, sol: float, part: float) -> void:
	for appui: Array in appuis:
		var manque := sol - _bas(_corps, appui)
		if manque > 0.0:
			_lever(pivot, _corps.get_bone_global_pose(appui[0]).origin, manque, part)


# Tourne [param os] pour que [param point], qu'il porte, monte de [param hauteur].
func _lever(os: int, point: Vector3, hauteur: float, part: float) -> void:
	var place := _corps.get_bone_global_pose(os)
	var bras := point - place.origin
	var axe := bras.cross(Vector3.UP)
	if axe.length_squared() < 0.000001:
		return  # à la verticale : aucun côté où tourner
	var pente := bras.y / bras.length()
	var angle := asin(clampf(pente + hauteur / bras.length(), -1.0, 1.0)) - asin(clampf(pente, -1.0, 1.0))
	_tourner(os, Basis(axe.normalized(), angle * part) * place.basis)


# Seul l'angle est écrit. La copie de Godot le refait à chaque image, mais jamais la
# taille ni la place de l'os : écrites ici aussi, leurs erreurs d'arrondi s'ajouteraient
# d'une image à l'autre, jusqu'à réduire le bras à rien.
func _tourner(os: int, voulu: Basis) -> void:
	_corps.set_bone_pose_rotation(os,
		(_repere_du_parent(os).basis.inverse() * voulu).get_rotation_quaternion())


func _repere_du_parent(os: int) -> Transform3D:
	var parent := _corps.get_bone_parent(os)
	return _corps.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY


static func _plus_bas(squelette: Skeleton3D, appuis: Array) -> float:
	var bas := INF
	for appui: Array in appuis:
		bas = minf(bas, _bas(squelette, appui))
	return bas


static func _bas(squelette: Skeleton3D, appui: Array) -> float:
	return squelette.get_bone_global_pose(appui[0]).origin.y - appui[1]


# Ramène l'os du chevalier sur celui du corps, orienté comme dans son squelette.
func _placer(pilote: Skeleton3D, nom: String, os_corps: int, taille: float) -> void:
	var os := pilote.find_bone(nom)
	var place := _corps.get_bone_global_pose(os_corps)
	var ecart := _corps.get_bone_global_rest(os_corps).basis.inverse() * pilote.get_bone_global_rest(os).basis
	_poser_os(pilote, nom, Transform3D((place.basis * ecart).orthonormalized().scaled(Vector3.ONE * taille),
		place.origin * _echelle))


func _poser_os(pilote: Skeleton3D, nom: String, place: Transform3D) -> void:
	_places[nom] = place
	pilote.set_bone_global_pose(pilote.find_bone(nom), place)


# --- Les mains ----------------------------------------------------------------

func _preparer_la_main(pilote: Skeleton3D, cote: String) -> void:
	var main_pilote := pilote.find_bone("hand." + cote)
	var main_corps := _corps.find_bone("hand." + cote)
	var paume: Array = _fiche["paume"]
	var doigts := []
	for doigt: String in DOIGTS:
		for i in 3:
			var os := _corps.find_bone("%s_0%d_%s" % [doigt, i + 1, cote])
			if os >= 0:
				doigts.append(os)
	_mains[cote] = {
		"pilote": main_pilote, "corps": main_corps,
		"prise": pilote.find_bone("handslot." + cote),
		"repos": pilote.get_bone_rest(pilote.find_bone("handslot." + cote)).origin,
		"ecart": _corps.get_bone_global_rest(main_corps).basis.inverse()
			* pilote.get_bone_global_rest(main_pilote).basis,
		"paume": Vector3(0.0, paume[0], -paume[1]), "doigts": doigts,
	}
	_plier_les_doigts(cote, false)


# L'arme suit les mouvements de la prise du chevalier, mais dans cette paume-ci.
func _dans_la_paume(pilote: Skeleton3D, cote: String) -> Transform3D:
	var fiche: Dictionary = _mains[cote]
	var taille: float = _fiche["echelle_objets"]
	# La main du chevalier n'a pas bougé : seuls son dos et sa tête l'ont fait.
	var prise := pilote.get_bone_pose(fiche["prise"])
	var main := _corps.get_bone_global_pose(fiche["corps"])
	main.basis = (main.basis * fiche["ecart"]).orthonormalized()
	var creux: Vector3 = fiche["paume"] * _echelle + (prise.origin - fiche["repos"]) * taille
	return Transform3D((main.basis * prise.basis.orthonormalized()).scaled(Vector3.ONE * taille),
		main.origin * _echelle + main.basis * creux)


func _placer_la_main(pilote: Skeleton3D, cote: String, serree := false) -> void:
	var objet := _tenu(pilote, "handslot." + cote)
	var place := _dans_la_paume(pilote, cote)
	if objet != null and String(objet.name).containsn("bouclier"):
		var prise := _prise(objet)
		place.basis = _redresser(place.basis, prise)
		# En garde, un grand bouclier glisse vers le bas : on voit par-dessus.
		place.origin -= place.basis.y.normalized() * float(prise.get("garde", {}).get("baisse", 0.0)) \
			* smoothstep(0.0, 1.0, _etats["garde"])
		if prise.has("au_creux"):  # un livre n'a ni poignée ni sangle : sa place dans la main (m, degrés)
			var degres: Array = prise["au_creux"]["degres"]
			place *= Transform3D(Basis.from_euler(Vector3(degres[0], degres[1], degres[2]) * PI / 180.0),
				_vecteur(prise["au_creux"]["place"]) / float(_fiche["echelle_objets"]))
		else:  # le bras derrière lui, au lieu de le traverser
			place.origin += place.basis.z.normalized() * float(_fiche["avance_bouclier"])
	_poser_os(pilote, "handslot." + cote, place)
	var tient := objet != null or serree or _poings
	if tient != _serrees.get(cote, false):
		_plier_les_doigts(cote, tient)


# Comment il tient [param arme] (« prises » de heros.json), {} : comme le chevalier. Un
# outil est cherché par son nom, une arme par son modèle, le même pour celle du Néant.
func _prise(arme: BoneAttachment3D) -> Dictionary:
	if arme == null:
		return {}
	var modele := arme.get_child(0).scene_file_path.get_file().get_basename().trim_suffix("_neant")
	return _prises.get(String(arme.name), _prises.get(modele, {}))


# La prise du bouclier qu'il a au bras, {} sans bouclier.
func _bouclier_en_main(pilote: Skeleton3D) -> Dictionary:
	var objet := _tenu(pilote, "handslot.l")
	return _prise(objet) if objet != null and String(objet.name).containsn("bouclier") else {}


# Un bouclier « debout » reste droit le long du buste, quoi que fasse le poignet : il est
# sanglé au bras. Quand il pare, sa face regarde vers « garde / face ».
func _redresser(base: Basis, prise: Dictionary) -> Basis:
	if not prise.get("debout", false):
		return base
	var face := base.z.normalized()
	if prise.get("garde", {}).has("face"):
		face = face.slerp(_vecteur(prise["garde"]["face"]).normalized(), smoothstep(0.0, 1.0, _etats["garde"]))
	var buste := _corps.get_bone_global_pose(_corps.find_bone("chest")).origin - _corps.get_bone_global_pose(_corps.find_bone("hips")).origin
	var haut := buste.normalized().slide(face)
	var part := smoothstep(0.2, 0.5, haut.length())  # à plat au-dessus de lui, il n'a plus de haut
	if part <= 0.0:
		return base
	haut = haut.normalized()
	var droit := Basis(haut.cross(face), haut, face).get_rotation_quaternion()
	return Basis(base.get_rotation_quaternion().slerp(droit, part)).scaled(base.get_scale())


func _suivre_les_etats(delta: float) -> void:
	if not is_instance_valid(_animations):
		var parent := get_parent()
		while parent != null and _animations == null:
			_animations = parent.get_node_or_null("ArbreAnimation")
			parent = parent.get_parent()
		if _animations == null:
			return
	var voulus: Dictionary = _animations.etat_de_l_arme()
	for etat: String in _etats:
		_etats[etat] = move_toward(_etats[etat], voulus[etat], delta / FONDU_DES_PRISES)


# La main [param cote] va à sa place, l'arme se redresse avec le poignet : [param part] de 0
# (la pose du chevalier) à 1. "main" : depuis l'épaule ; "vers" : où pointe le manche.
func _porter(pilote: Skeleton3D, cote: String, fiche: Dictionary, part: float) -> void:
	var os: int = _mains[cote]["corps"]
	if fiche.has("vers"):
		var manche := _dans_la_paume(pilote, cote).basis.y.normalized()
		var tour := Quaternion(manche, _vecteur(fiche["vers"]).normalized())
		_tourner(os, Basis(Quaternion.IDENTITY.slerp(tour, part)) * _corps.get_bone_global_pose(os).basis)
	if fiche.has("main"):
		var epaule := _corps.get_bone_global_pose(_corps.find_bone("upperarm." + cote)).origin * _echelle
		# Un peu du balancement du bras reste : la main n'est pas clouée.
		_tendre_la_main(pilote, cote, _dans_la_paume(pilote, cote).origin.lerp(
			epaule + _vecteur(fiche["main"]), part * (1.0 - float(fiche.get("balance", 0.0)))))


static func _vecteur(nombres: Array) -> Vector3:
	return Vector3(nombres[0], nombres[1], nombres[2])


# Ses épaules sont plus hautes que celles du chevalier : sans se pencher, il
# frapperait trop haut. Seulement quand l'outil descend, à [param hauteur] du sol.
func _se_pencher(hauteur: float) -> void:
	var main := _corps.get_bone_global_pose(_mains["r"]["corps"]).origin
	var part := 1.0 - smoothstep(OUTIL_BAS, OUTIL_LEVE, hauteur)
	if part > 0.0 and main.y > hauteur:
		_lever(_corps.find_bone("spine"), main, -minf(main.y - hauteur, float(_fiche["penche_max"])), part)


# La main gauche aide la droite tant que celles du chevalier sont proches ([param ecart]
# entre elles, en mètres). Renvoie 1 quand elle tient [param arme], 0 quand elle est libre.
func _tenir_a_deux_mains(pilote: Skeleton3D, arme: BoneAttachment3D, prise: Dictionary, ecart: float) -> float:
	var part := 1.0 - smoothstep(MAINS_JOINTES, MAINS_ECARTEES, ecart)
	if part <= 0.0 or not prise.has("gauche"):
		return 0.0
	var ici := (_places["handslot.r"] as Transform3D).orthonormalized()
	ici.basis *= (arme.get_child(0) as Node3D).basis.orthonormalized()
	if prise.has("paume"):
		_tourner_la_paume("l", ici.basis * _vecteur(prise["paume"]), part)
	_tendre_la_main(pilote, "l", _dans_la_paume(pilote, "l").origin.lerp(ici * _vecteur(prise["gauche"]), part))
	return part


# Tourne le poignet autour de l'avant-bras : le creux de la main regarde vers [param voulu].
func _tourner_la_paume(cote: String, voulu: Vector3, part: float) -> void:
	var main := _corps.get_bone_global_pose(_mains[cote]["corps"])
	var axe := _corps.get_bone_global_pose(_corps.find_bone("lowerarm." + cote)).origin.direction_to(main.origin)
	var creux: Vector3 = -(main.basis * _mains[cote]["ecart"]).z
	_tourner(_mains[cote]["corps"], Basis(axe, creux.slide(axe).signed_angle_to(voulu.slide(axe), axe) * part) * main.basis)


# Plie le bras pour que le creux de la main arrive en [param vise]. TwoBoneIK3D
# (Godot) ferait ce calcul trop tard, une fois les objets déjà placés.
func _tendre_la_main(pilote: Skeleton3D, cote: String, vise: Vector3) -> void:
	var bras := _corps.find_bone("upperarm." + cote)
	var avant_bras := _corps.find_bone("lowerarm." + cote)
	var main: int = _mains[cote]["corps"]
	var epaule := _corps.get_bone_global_pose(bras).origin
	var coude := _corps.get_bone_global_pose(avant_bras).origin
	var depart := _corps.get_bone_global_pose(main)
	var but := depart.origin + (vise - _dans_la_paume(pilote, cote).origin) / _echelle
	var haut := epaule.distance_to(coude)
	var bas := coude.distance_to(depart.origin)
	var loin := clampf(epaule.distance_to(but), absf(haut - bas) + 0.01, haut + bas - 0.01)
	var vers := epaule.direction_to(but)
	var avance := (haut * haut + loin * loin - bas * bas) / (2.0 * loin)
	var pli := (coude - epaule).slide(vers).normalized() * sqrt(maxf(haut * haut - avance * avance, 0.0))
	var nouveau_coude := epaule + vers * avance + pli
	_orienter(bras, coude - epaule, nouveau_coude - epaule)
	_orienter(avant_bras, _corps.get_bone_global_pose(main).origin - nouveau_coude, epaule + vers * loin - nouveau_coude)
	_tourner(main, depart.basis)


func _orienter(os: int, de: Vector3, vers: Vector3) -> void:
	var place := _corps.get_bone_global_pose(os)
	_tourner(os, Basis(Quaternion(de.normalized(), vers.normalized())) * place.basis)


# Ce qui est accroché à [param os] et se voit, ou null.
static func _tenu(pilote: Skeleton3D, os: String) -> BoneAttachment3D:
	for enfant in pilote.get_children():
		if enfant is BoneAttachment3D and enfant.bone_name == os and enfant.visible \
				and enfant.get_child_count() > 0:
			return enfant
	return null


# Le chevalier n'a pas de doigts. Bras en croix, paumes vers le sol, ils se
# plient autour de l'axe avant-arrière du corps.
func _plier_les_doigts(cote: String, tient: bool) -> void:
	_serrees[cote] = tient
	var degres: float = _fiche["doigts_degres"]["arme" if tient else "vide"]
	var angle := deg_to_rad(degres) * (-1.0 if cote == "l" else 1.0)
	for os: int in _mains[cote]["doigts"]:
		var axe := _corps.get_bone_global_rest(os).basis.orthonormalized().inverse() * Vector3.BACK
		_corps.set_bone_pose_rotation(os,
			_corps.get_bone_rest(os).basis.get_rotation_quaternion() * Quaternion(axe.normalized(), angle))
