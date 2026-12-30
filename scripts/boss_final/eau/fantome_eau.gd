extends Fantome
## =============================================================================
## fantome_eau.gd — Le Kraken, avec le Sorcier : il surgit au bord et frappe
## =============================================================================
## Il vient en personne : le Kraken entier (eau/kraken.gd, ses huit bras) monte du vide
## au bord de la dalle, du côté du joueur, et l'une de ses propres tentacules s'abat.
## Le sol givre et se fend dans la bande où elle va tomber, avec un liseré de braise au
## bord exact (matière « kraken » de scripts/effets_zone/). La bande suit le joueur, puis
## se fixe « verrou_s » avant le coup. On en sort au dash, ou d'un pas de côté. Puis il
## replonge. Seule la bande blesse : le bord dessiné est le bord qui blesse.
##
## Sans dalle autour de lui (un test), il surgit là où il est posé.

const Kraken := preload("res://scripts/boss_final/eau/kraken.gd")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const HAUTEUR_TOUCHEE := 3.0  # un saut n'évite rien

var _fiche: Dictionary
var _kraken: Kraken
var _bras: Node3D  # la tentacule qui frappe, une des siennes ; null : aucune
var _bande := Transform3D.IDENTITY  # au milieu de la zone, la longueur le long de Z
var _zone: Annonce
var _mouvement: Tween  # il monte, ou il replonge
var _sol := 0.0        # la hauteur du sol où il surgit


func _ready() -> void:
	super()
	_fiche = ReglagesBossFinal.lire("eau")["fantome"]
	_kraken = Kraken.new()
	_kraken.top_level = true
	add_child(_kraken)
	_kraken.preparer(ReglagesBossFinal.lire("eau")["kraken"])


## Vrai si [param point] (monde) est sous la tentacule.
func sous_la_tentacule(point: Vector3) -> bool:
	var ici := _bande.affine_inverse() * point
	return absf(ici.x) <= float(_fiche["largeur_m"]) / 2.0 \
		and absf(ici.z) <= float(_fiche["longueur_m"]) / 2.0 and absf(ici.y) <= HAUTEUR_TOUCHEE


func _annoncer(joueur: Node3D) -> void:
	_arreter_le_mouvement()
	_surgir(joueur)
	_viser(joueur)
	_zone = ANNONCE.instantiate()
	_zone.boss = "kraken"
	_zone.geste = "esquiver"
	_zone.top_level = true
	add_child(_zone)
	var long := float(_fiche["longueur_m"])
	var zone := Annonce.bande(Vector3.BACK * -long / 2.0, Vector3.BACK, float(_fiche["largeur_m"]), long)
	_zone.annoncer(_bande, zone[0], zone[1], _kraken.global_position)
	# Le bout de la tentacule tombe au bout de la bande : son dernier tiers la couvre.
	_bras = _kraken.attaquer(_bout_de_la_bande, _duree_annonce(), "ecraser",
		{"couleur": ReglagesBossFinal.lire("eau")["coups"]["couleur_rouge"]})
	if _bras == null:
		Punitions.noter("fantôme eau : aucune tentacule n'atteint le joueur")
	get_node("/root/Debug").noter_attaque(self, "tentacule", _duree_annonce() + float(_fiche["balayage_s"]))


# La même qu'attaquer(), qui ne la fixe qu'après l'annonce.
func _duree_annonce() -> float:
	return annonce_s if annonce_s > 0.0 else float(ReglagesBossFinal.lire("commun")["fantome"]["annonce_s"])


# Au bord de la dalle, du côté du joueur, puis il monte du vide.
func _surgir(joueur: Node3D) -> void:
	var dalle := _dalle()
	var ici := global_position
	_sol = global_position.y
	if dalle != null:
		var centre := dalle.global_position
		var vers := (joueur.global_position - centre) * Vector3(1, 0, 1)
		if vers.length() < 1.0:
			vers = (global_position - centre) * Vector3(1, 0, 1)
		vers = vers.normalized() if vers.length() > 0.01 else Vector3.BACK
		var bord := float(ReglagesBossFinal.lire("ossature")["dalle"]["diametre"]) / 2.0
		ici = centre + vers * (bord + float(_fiche["ecart_du_bord_m"]))
		_sol = centre.y
	var haut := Vector3(ici.x, _sol + float(_fiche["sort_m"]), ici.z)
	_kraken.global_position = haut + Vector3.DOWN * float(ReglagesBossFinal.lire("eau")["kraken"]["hauteur_m"])
	_kraken.regarder(joueur.global_position)
	_kraken._corps.rotation.y = _kraken._regard  # il monte déjà tourné vers lui
	_kraken.yeux_allumes = true
	_kraken.reset_physics_interpolation()
	_mouvement = _kraken.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_mouvement.tween_property(_kraken, "global_position", haut, float(_fiche["monte_s"])) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_kraken.crier()


# La dalle du Néant : ses fantômes sont posés sur elle (combat_final.gd).
func _dalle() -> Node3D:
	var groupe := get_parent()
	var dalle := groupe.get_parent() if groupe != null else null
	return dalle if dalle is Node3D and dalle.has_method("lieu") else null


# La bande est centrée sur le joueur, dans l'axe qui vient du Kraken.
func _viser(joueur: Node3D) -> void:
	var vers := joueur.global_position - _kraken.global_position
	vers.y = 0.0
	vers = vers.normalized() if vers.length() > 0.5 else Vector3.FORWARD
	_bande = Transform3D(Basis.looking_at(-vers), joueur.global_position)


func _bout_de_la_bande() -> Vector3:
	return _bande * Vector3(0.0, 0.0, float(_fiche["longueur_m"]) / 2.0)


func _physics_process(delta: float) -> void:
	if _attente > 0.0 and is_instance_valid(cible):
		if _attente > float(_fiche["verrou_s"]):
			_viser(cible)
			_kraken.regarder(cible.global_position)
		if is_instance_valid(_zone):
			_zone.global_transform = _bande
			_zone.suivre(clampf(1.0 - _attente / _duree_annonce(), 0.0, 1.0))
	super(delta)


func _frapper(_joueur: Node3D) -> void:
	var rang := _attaque
	if is_instance_valid(_zone):
		if _bras != null:
			_zone.frapper()
		else:
			_zone.annuler()
	if _bras != null:
		for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
			if sous_la_tentacule(joueur.global_position):
				get_node("/root/Debug").noter_touche(self, "tentacule")
				Punitions.pour(self).appliquer(joueur, "eau", "fantome_kraken")
	await get_tree().create_timer(float(_fiche["balayage_s"]), false, true).timeout
	if rang != _attaque:
		return  # coupé : il est déjà ailleurs
	# Il replonge dans le vide, sa tentacule avec lui.
	_kraken.yeux_allumes = false
	_mouvement = _kraken.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_mouvement.tween_property(_kraken, "global_position", _kraken.global_position
		+ Vector3.DOWN * float(ReglagesBossFinal.lire("eau")["kraken"]["hauteur_m"]) * 1.2,
		float(_fiche["plonge_s"])).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await _mouvement.finished


func _effacer() -> void:
	_arreter_le_mouvement()
	_ranger_les_bras()
	_kraken.yeux_allumes = false
	if is_instance_valid(_zone) and _zone.age < 0.0:
		_zone.annuler()


func _arreter_le_mouvement() -> void:
	if _mouvement != null:
		_mouvement.kill()
	_mouvement = null


# Toutes ses tentacules au repos, tout de suite : aucune ne reste tendue vers un point.
func _ranger_les_bras() -> void:
	_bras = null
	for tentacule in _kraken._tentacules:
		if not tentacule.libre():
			tentacule._au_repos()


# Le Kraken entier, réduit à « silhouette_m ».
func _silhouette() -> Node3D:
	_arreter_le_mouvement()
	_ranger_les_bras()
	_kraken.scale = Vector3.ONE
	var taille := _taille_du_kraken()
	if taille > 0.01:
		_kraken.scale = Vector3.ONE * float(_fiche["silhouette_m"]) / taille
	return _kraken


# Le plus grand côté de ce qu'on voit de lui.
func _taille_du_kraken() -> float:
	var boite := AABB()
	var repere := _kraken.global_transform.affine_inverse()
	for maille: MeshInstance3D in _kraken.find_children("*", "MeshInstance3D", true, false):
		var morceau := repere * maille.global_transform * maille.get_aabb()
		boite = morceau if boite.size == Vector3.ZERO else boite.merge(morceau)
	return boite.get_longest_axis_size()
