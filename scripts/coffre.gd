extends StaticBody3D
## =============================================================================
## coffre.gd — Un coffre à ouvrir (touche F ou clic droit, comme un corps)
## =============================================================================
## Contenu et délai de remplissage : data/coffres.json. Placés par
## scenes/coffres.tscn, que main.gd pose quand le système "coffres" est allumé, et
## par tour_du_dome.gd (système "coffres_des_tours").
## Avec les modèles réalistes (système "objets_realistes"), son couvercle se lève quand on
## l'ouvre. Il reste levé tant qu'il y a du butin dedans, puis vide, et retombe quand le
## coffre se remplit. Un coffre vidé l'est encore quand on rouvre la partie.

const Butin := preload("res://scripts/butin.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const Tenues := preload("res://scripts/tenues.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Calques := preload("res://scripts/calques.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")

## Plus haut ou plus bas que cela (m), il est à un autre étage : hors de portée.
const ETAGE := 3.0
const COUVERCLE_OUVERT := -105.0  # degrés
const DUREE_COUVERCLE := 0.35
## Contre un mur, il s'ouvre moins : de tant de degrés en tant, jamais moins que ça.
const PAS_DU_COUVERCLE := 5.0
const COUVERCLE_AU_MOINS := -55.0

signal butin_pris

## Une des « sortes » de data/coffres.json ("tour"), vide pour un coffre ordinaire.
@export var sorte := ""

## Demi-largeur : on le clique sur toute sa largeur, comme un gros corps.
var rayon_corps := 0.6

## Ce que le coffre contient ({id, rarete, quantite}), {} une fois vidé.
var butin := {}
## Commun à tous les coffres ; les tests en fixent la graine.
static var tirage := RandomNumberGenerator.new()
## Le dernier coffre ouvert, sur toute la carte, n'avait rien qui s'équipe.
static var dernier_sans_equipement := false

var _restes: Array = []  # sans hasard : ce qui attend sous le premier objet
var _couvercle: Node3D  # null : un ancien modèle, qui ne bouge pas
var _ferme := 0.0       # son angle, fermé
var _ouvert := false
var _mouvement: Tween


func _enter_tree() -> void:
	ObjetsRealistes.remplacer(self, ObjetsRealistes.coffre_de(sorte if sorte != "" else String(name)))
	if _couvercle == null and has_node("Modele") and ObjetsRealistes.actif():
		_couvercle = $Modele.find_child("couvercle", true, false)
		_ferme = _couvercle.rotation_degrees.x


func _ready() -> void:
	add_to_group("coffres")
	var attente: float = get_node("/root/Sauvegarde").coffres.get(_cle(), 0.0) if _couvercle != null else 0.0
	if attente > 0.0 and not GainsFixes.actif():
		_lever(true, 0.0)
		_attendre(attente)
	else:
		remplir()
	_poser_au_sol()


# Le décor doit exister pour trouver le sol sous le coffre.
func _poser_au_sol() -> void:
	await get_tree().physics_frame
	var rayon := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 4.0, global_position + Vector3.DOWN * 20.0, 1, [get_rid()])
	var touche := get_world_3d().direct_space_state.intersect_ray(rayon)
	if not touche.is_empty():
		global_position = touche["position"]
	if _ouvert:  # la partie rouverte : le mur de derrière n'était pas encore là
		_couvercle.rotation_degrees.x = angle_libre(self, _couvercle)


# Son nom dans la partie enregistrée.
func _cle() -> String:
	return str(get_path())


func remplir() -> void:
	SigneButin.retirer(self)
	_lever(false)
	if _couvercle != null:
		get_node("/root/Sauvegarde").coffres.erase(_cle())
	if GainsFixes.actif():
		_remplir_sans_hasard()
		return
	butin = Tenues.ailleurs(get_node("/root/Joueur"), tirage, "coffre")
	if butin.is_empty():
		butin = Butin.butin_de_coffre(tirage, false, sorte)
		if est_sans_equipement() and _un_de_trop():
			butin = Butin.butin_de_coffre(tirage, true, sorte)
	if not butin.is_empty():
		SigneButin.poser(self, butin["rarete"], ToucheFouiller.invite("ouvrir"), 1.3)


## Sans hasard (gains_fixes.gd) : son nom dans ce que le héros a gagné.
## « coffre:CoffreDepart », ou « coffre:tour:<la tour> » pour un coffre de tour.
func source() -> String:
	return "coffre:" + (sorte + ":" + String(get_parent().get_parent().name) if sorte != "" else String(name))


# Son contenu écrit dans butin.json (« coffre:tour » pour les quatre tours), une fois par
# héros, jamais rempli de nouveau. Déjà ouvert par ce héros : vide, le couvercle levé.
func _remplir_sans_hasard() -> void:
	_restes = GainsFixes.contenu(get_node("/root/Joueur"), source(), "coffre:" + sorte if sorte != "" else "")
	butin = {} if _restes.is_empty() else _restes.pop_front()
	var debug := get_node("/root/Debug")
	debug.noter("coffre", "%s, sans hasard : %s" % [debug.id_et_lieu(self),
		"déjà ouvert par ce héros, vide" if butin.is_empty() else "contient " + GainsFixes.decrire([butin] + _restes)])
	if butin.is_empty():
		_lever(true, 0.0)
	else:
		SigneButin.poser(self, butin["rarete"], ToucheFouiller.invite("ouvrir"), 1.3)


func est_sans_equipement() -> bool:
	return not butin.is_empty() and str(Catalogue.obtenir_objet(butin["id"]).get("emplacement", "")) == ""


# Jamais deux d'affilée sans équipement, dans n'importe quel ordre : un seul de ces
# coffres à la fois sur la carte, et aucun juste après en avoir ouvert un.
func _un_de_trop() -> bool:
	if not Catalogue.reglages_coffres().get("jamais_deux_sans_equipement", false):
		return false
	return dernier_sans_equipement or get_tree().get_nodes_in_group("coffres").any(
		func(c: Node) -> bool: return c != self and c.est_sans_equipement())


## Comme un corps (butin_joueur.gd) : un coffre n'a pas de rayon, on compte depuis son centre.
func distance_bord(point: Vector3) -> float:
	return Bulle.distance_a_plat(global_position, point) if absf(point.y - global_position.y) < ETAGE else INF


## Jamais : butin_joueur.gd traite coffres et corps de la même façon.
func est_vivant() -> bool:
	return false


func signaler_butin(a_portee: bool) -> void:
	SigneButin.montrer_portee(self, a_portee)


func est_ouvert() -> bool:
	return _ouvert


## Fouillé par [param joueur], sac plein compris : le couvercle se lève, et il fait le geste.
func s_ouvrir(joueur: Node3D) -> void:
	if _couvercle == null:
		return
	var arbre := joueur.get_node_or_null("ArbreAnimation")
	if arbre != null:
		arbre.montrer("ouvrir")
	_lever(true)


func _lever(oui: bool, duree := DUREE_COUVERCLE) -> void:
	if _couvercle == null or _ouvert == oui:
		return
	_ouvert = oui
	if _mouvement != null:
		_mouvement.kill()
	var angle := angle_libre(self, _couvercle) if oui else _ferme
	if duree > 0.0:
		_mouvement = create_tween()
		_mouvement.tween_property(_couvercle, "rotation_degrees:x", angle, duree) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT if oui else Tween.EASE_IN)
	else:
		_couvercle.rotation_degrees.x = angle
	var debug := get_node("/root/Debug")
	debug.noter("coffre", "%s : %s" % [debug.id_et_lieu(self), "ouvert" if oui else "refermé"])


## Le plus grand angle (degrés) où ce couvercle n'entre pas dans le mur derrière [param coffre],
## ni à moins de [param marge] mètres de lui. Sert aussi au coffre personnel.
static func angle_libre(coffre: CollisionObject3D, couvercle: Node3D, marge := 0.0) -> float:
	var charniere := couvercle.global_position
	var arriere := -coffre.global_basis.z.normalized()
	var libre := INF  # m, de la charnière au mur
	for cote: float in [-0.4, 0.0, 0.4]:
		for haut: float in [0.1, 0.3, 0.5]:
			var depart := charniere + coffre.global_basis.x.normalized() * cote + Vector3.UP * haut
			var rayon := PhysicsRayQueryParameters3D.create(depart - arriere * 0.3, depart + arriere, Calques.OBSTACLES, [coffre.get_rid()])
			var touche := coffre.get_world_3d().direct_space_state.intersect_ray(rayon)
			if not touche.is_empty():
				libre = minf(libre, (touche["position"] - depart).dot(arriere))
	if libre == INF:
		return COUVERCLE_OUVERT
	var points := PackedVector3Array()
	for maille: MeshInstance3D in [couvercle] + couvercle.find_children("*", "MeshInstance3D", true, false):
		var vers := couvercle.global_transform.affine_inverse() * maille.global_transform
		var faces := maille.mesh.get_faces()
		for i in range(0, faces.size(), 7):
			points.append(vers * faces[i])
	var echelle := (couvercle.get_parent() as Node3D).global_basis.get_scale().z
	var angle := COUVERCLE_OUVERT
	while angle < COUVERCLE_AU_MOINS:
		var tourne := Basis(Vector3.RIGHT, deg_to_rad(angle))
		var recul := 0.0
		for point in points:
			recul = minf(recul, (tourne * point).z)
		if -recul * echelle < libre - marge:
			break
		angle += PAS_DU_COUVERCLE
	return angle


func prendre_butin() -> void:
	if butin.is_empty():
		return
	if GainsFixes.actif():
		_prendre_sans_hasard()
		return
	dernier_sans_equipement = est_sans_equipement()
	butin = {}
	SigneButin.retirer(self)
	butin_pris.emit()
	_lever(true)
	var delai := float(Catalogue.reglages_coffres(sorte).get("remplissage_s", 0.0))
	if delai > 0.0:
		if _couvercle != null:
			get_node("/root/Sauvegarde").coffres[_cle()] = delai
		_attendre(delai)


# La partie rouverte, l'attente reprend du début : jamais deux butins pour une seule.
func _attendre(delai: float) -> void:
	get_tree().create_timer(delai, false).timeout.connect(remplir)


# Une fois par héros : chaque objet est noté quand il est pris (butin_joueur.gd) ; ce qui
# reste dedans y reste, même la partie rouverte. Vidé, il ne se remplit plus.
func _prendre_sans_hasard() -> void:
	var debug := get_node("/root/Debug")
	debug.noter("coffre", "%s : %s pris, %d objet(s) encore dedans" % [debug.id_et_lieu(self), GainsFixes.decrire([butin]), _restes.size()])
	SigneButin.retirer(self)
	butin = {} if _restes.is_empty() else _restes.pop_front()
	_lever(true)
	if butin.is_empty():
		butin_pris.emit()
	else:
		SigneButin.poser(self, butin["rarete"], ToucheFouiller.invite("ouvrir"), 1.3)
