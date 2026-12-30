extends Node3D
## =============================================================================
## batiment_ouvert.gd — Un bâtiment du château s'ouvre : on entre et on monte
## =============================================================================
## Base commune du donjon (donjon_ouvert.gd), de la tour de guet (tour_ouverte.gd)
## et des quatre tours du dôme (tour_du_dome.gd). La scène est posée par main.gd, ou
## dome_magique.gd, sous le bâtiment, dont le
## modèle KayKit est plein ou creux mais sans entrée : on le perce au chargement,
## la scène apporte murs, escalier, lumières et collisions. chateau.tscn ne
## change pas. Un bâtiment dessiné creux (métadonnée « deja_creux »,
## chateau_nord.tscn) garde son modèle et ses collisions ; sa métadonnée « interieur »
## dit ce qui remplace, dedans, les pièces KayKit.
##
## Repère : celui du bâtiment. Ce qui est sous Salle n'est dessiné que de près.
##
## Les ennemis n'entrent pas : la carte des chemins est lue avant l'ouverture,
## comme pour les îles volantes (iles_volantes.gd), et porte() les fait renoncer.
## Avec le système « ennemis_dans_les_tours », ils entrent chercher le héros : l'intérieur
## reçoit sa propre carte, et ils forcent la porte (porte_battante.gd). Seuls les gros
## restent dehors : laisse_entrer().
##
## Ce que la scène ajoute dehors (un perron) doit donc être rangé sous Dehors : un
## corps, où les ennemis montent, et des NavigationObstacle3D là où ils ne passent pas
## (un flanc trop haut). Elle lit les deux. Le bâtiment fermé est creux pour elle : un
## NavigationObstacle3D bouche le sol qu'il cache, sinon un ennemi entré s'y croirait.

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Bousculade := preload("res://scripts/bousculade.gd")

enum Etage { DEHORS, DEDANS, EN_HAUT }

## Un ennemi plus large ne passe pas la porte (m).
const RAYON_MAX := 0.8
## Secondes entre deux regards sur le héros et les ennemis.
const PAS_DU_GUET := 0.25
## Ce qu'un ennemi de mêlée atteint depuis le bout de sa route (m), à plat et en hauteur.
const PORTEE_DES_COUPS := 2.0
const HAUTEUR_DES_COUPS := 2.0
const GLISSE_AU_PLUS_S := 3.0

## Rotation du bâtiment entier.
@export var orientation_degres := 0.0
## Ce qu'on retire du modèle.
@export var ouvertures: Array[AABB] = []
## Ce qui se voit mais n'arrête personne (dalles du chemin).
@export var sans_collision: Array[AABB] = []
## Collisions de chateau.tscn qui restent (un socle plein sert de sol).
@export var collisions_gardees: Array[String] = []
## Vrai : de l'intérieur ou du toit, le héros ne blesse pas les ennemis, qui n'y entrent
## pas (coup_donne.gd). Faux : il les tue de là sans qu'ils se défendent.
@export var abri_sans_tirs := false
## Où marchent les ennemis qui entrent, et les deux côtés de l'entrée, là où cette carte
## rejoint celle du dehors (repère du bâtiment ; navigation_ennemis.gd).
@export var zone_des_ennemis := AABB()
@export var entree_dehors := Vector3.ZERO
@export var entree_dedans := Vector3.ZERO
## Au-delà de cette distance, l'intérieur n'est plus dessiné (m).
@export var distance_interieur := 70.0

## Dans le fichier de partie : « donjon ».
@export var nom := ""

## Vrai quand on peut entrer.
var ouvert := false
## Les ennemis viennent chercher le héros jusqu'ici.
var ennemis_entrent := false

var _etage := Etage.DEHORS   # où est le joueur, pour le fichier de partie
var _entree_ms := 0
var _calques := {}  # corps de la scène -> son calque, rendu une fois ouvert
var _entres := {}   # ennemis déjà notés dans le fichier de partie
var _deja_creux := false
var _perche_s := 0.0  # depuis quand le héros est là où personne ne peut le frapper

@onready var _batiment: StaticBody3D = get_parent()


# Avant que la porte et l'escalier se construisent : leurs matières se choisissent ici.
func _enter_tree() -> void:
	if get_parent().has_meta("interieur") and not has_node("Salle/Habillage"):
		_rhabiller(get_parent().get_meta("interieur"))


func _ready() -> void:
	add_to_group("batiments_ouverts")
	ennemis_entrent = Catalogue.systeme_actif("ennemis_dans_les_tours")
	_batiment.rotation_degrees.y = orientation_degres
	_deja_creux = _batiment.has_meta("deja_creux")
	_amenager()
	if not _deja_creux:
		_percer(_batiment.get_node("Mesh"), _volumes())
	for piece: GeometryInstance3D in $Salle.find_children("*", "GeometryInstance3D", true, false):
		piece.visibility_range_end = distance_interieur
	# Le dragon mène le joueur au premier nœud de ce groupe : celui des îles.
	for zone in find_children("*", "Area3D"):
		zone.remove_from_group(&"tremplin")
	for corps: StaticBody3D in find_children("*", "StaticBody3D", true, false):
		if $Dehors.is_ancestor_of(corps):
			continue
		_calques[corps] = corps.collision_layer
		corps.collision_layer = 0
	# Elle lit les collisions dès son arrivée ; les nôtres changent juste après.
	Navigation.pour(self)
	_changer_les_collisions.call_deferred()


## Vrai si ce point est dans le bâtiment ou sur son toit : les ennemis qui n'entrent
## pas rentrent alors chez eux (ennemi.gd, vagues.gd).
func porte(_point: Vector3) -> bool:
	return false


## Vrai si [param ennemi] vient chercher le héros jusqu'ici.
func laisse_entrer(ennemi: Node3D) -> bool:
	return ennemis_entrent and ennemi.rayon_corps <= RAYON_MAX


## Devant l'entrée (repère du monde).
func devant() -> Vector3:
	return _batiment.to_global(entree_dehors)


## Vrai si ce point, déjà dans le bâtiment, est tout en haut.
func au_sommet(_point: Vector3) -> bool:
	return false


# Quatre fois par seconde, et seulement les pieds au sol : passer au-dessus en
# planant n'est pas monter.
func _suivre_le_joueur() -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur == null or not joueur.is_on_floor():
		return
	var ici := joueur.global_position
	var etage := Etage.DEHORS
	if porte(ici):
		etage = Etage.EN_HAUT if au_sommet(ici) else Etage.DEDANS
	if ennemis_entrent:
		_faire_glisser(joueur, etage == Etage.EN_HAUT)
	if etage == _etage:
		return
	var debug := get_node("/root/Debug")
	if etage == Etage.DEDANS and _etage == Etage.DEHORS:
		_entree_ms = Time.get_ticks_msec()
		debug.noter("tour", "entré : " + nom)
	elif etage == Etage.EN_HAUT:
		debug.noter("tour", "arrivé en haut : %s, %s" % [nom, "par les airs" if _etage == Etage.DEHORS
			else "%d s après l'entrée" % roundi((Time.get_ticks_msec() - _entree_ms) / 1000.0)])
	elif etage == Etage.DEHORS:
		debug.noter("tour", "sorti : " + nom)
	_etage = etage


# Aucun abri : là où la route des ennemis s'arrête trop loin ou trop bas pour frapper (un
# créneau, le toit d'une tourelle), le héros ne tient pas. Passé « glisse_des_toits_s »
# secondes (reglages.json ; 0 : jamais), il glisse vers le bout de cette route, de plus en
# plus vite. S'il est encore retenu, il y est posé.
func _faire_glisser(joueur: CharacterBody3D, en_haut: bool) -> void:
	var delai := Catalogue.reglage("glisse_des_toits_s")
	var navigation := Navigation.pour(self)
	if delai <= 0.0 or not en_haut or not navigation.batiments_prets():
		_perche_s = 0.0
		return
	var ici := joueur.global_position
	var route: PackedVector3Array = navigation.chemin(_batiment.to_global(entree_dedans), ici)
	if route.is_empty():
		return
	var vers := route[-1] - ici
	if Vector2(vers.x, vers.z).length() <= PORTEE_DES_COUPS and -vers.y < HAUTEUR_DES_COUPS:
		_perche_s = 0.0
		return
	_perche_s += PAS_DU_GUET
	if _perche_s < delai:
		return
	var debug := get_node("/root/Debug")
	if _perche_s < delai + PAS_DU_GUET:
		debug.noter("tour", "perché hors d'atteinte, il glisse : %s, à %.1f m du sol" % [nom, _batiment.to_local(ici).y])
	if _perche_s > delai + GLISSE_AU_PLUS_S:
		joueur.global_position = route[-1] + Vector3.UP * 0.1
		joueur.velocity = Vector3.ZERO
		joueur.reset_physics_interpolation()
		_perche_s = 0.0
		debug.noter("tour", "retenu, ramené sur le toit : " + nom)
		return
	Bousculade.bousculer(joueur, vers, 1.2 + (_perche_s - delai) * 0.8)


func _suivre_les_ennemis() -> void:
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		var dedans: bool = ennemi.est_vivant() and porte(ennemi.global_position)
		if dedans and not _entres.has(ennemi):
			var debug := get_node("/root/Debug")
			debug.noter("tour", "ennemi entré : %s, %s" % [nom, debug.id_de(ennemi)])
			_entres[ennemi] = true
		elif not dedans:
			_entres.erase(ennemi)


# Leur carte est lue comme si la porte était ouverte, et sans les obstacles posés autour
# du bâtiment fermé.
func _laisser_entrer_les_ennemis() -> void:
	var entree: StaticBody3D = $PorteBattante
	entree.a_forcer = true
	var caches := _batiment.find_children("*", "NavigationObstacle3D", true, false).filter(
		func(o: NavigationObstacle3D) -> bool: return o.affect_navigation_mesh)
	for obstacle: NavigationObstacle3D in caches:
		obstacle.affect_navigation_mesh = false
	entree.cacher_aux_chemins(true)
	Navigation.pour(self).ouvrir_batiment(_batiment, scene_file_path, zone_des_ennemis, entree_dehors, entree_dedans)
	entree.cacher_aux_chemins(false)
	for obstacle: NavigationObstacle3D in caches:
		obstacle.affect_navigation_mesh = true


# Seul le dessin change : murs, pentes et portes gardent les collisions de la scène.
# [param habits] : « battant » de la porte (et « teinte_battant »), « torche », et s'il le faut « scene » à poser
# dans Salle, « matieres » {chemin d'un nœud : {propriété : matière}} et « tremplin », sa place
# sur le toit : assez loin de ce qui y dépasse pour ne rien toucher en montant.
func _rhabiller(habits: Dictionary) -> void:
	for piece: Node3D in find_children("*", "Node3D", true, false):
		if piece.owner == self and "/kaykit/" in piece.scene_file_path:  # pas le tremplin
			piece.visible = false
	var habillage: Node3D = load(habits.scene).instantiate() if habits.has("scene") else Node3D.new()
	habillage.name = "Habillage"
	$Salle.add_child(habillage)
	var modele: Node = load(habits.battant).instantiate()
	$PorteBattante.battant = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	$PorteBattante.epaisseur = 1.0
	modele.free()
	if habits.has("teinte_battant"):
		$PorteBattante.battant = _teint($PorteBattante.battant, habits.teinte_battant)
	# Une flamme par torche, du même nom : FlammeFond1 et TorcheFond1.
	for lumiere: Node3D in $Lumieres.get_children():
		lumiere.get_node("Flamme").visible = false
		var ancienne: Node3D = $Salle/Decor.get_node(NodePath(String(lumiere.name).replace("Flamme", "Torche")))
		if ancienne.scene_file_path == habits.torche:  # la scène la porte déjà
			continue
		var torche: Node3D = load(habits.torche).instantiate()
		torche.transform = Transform3D(ancienne.basis.orthonormalized(), lumiere.position)
		habillage.add_child(torche)
	if habits.has("tremplin"):
		$Haut/Tremplin.position = habits.tremplin
	for chemin: String in habits.get("matieres", {}):
		for propriete: String in habits.matieres[chemin]:
			get_node(chemin).set(propriete, load(habits.matieres[chemin][propriete]))


# Une copie du maillage, aux matières plus claires ou plus sombres.
func _teint(maillage: Mesh, teinte: Array) -> Mesh:
	var copie: Mesh = maillage.duplicate()
	for s in copie.get_surface_count():
		var matiere: BaseMaterial3D = copie.surface_get_material(s).duplicate()
		matiere.albedo_color = Color(teinte[0], teinte[1], teinte[2])
		copie.surface_set_material(s, matiere)
	return copie


# Ce qui est propre à ce bâtiment, avant de le percer.
func _amenager() -> void:
	pass


# Ce qu'on retire du modèle, dans le repère du bâtiment (decoupe_maillage.gd).
func _volumes() -> Array[Array]:
	return _boites(ouvertures)


func _boites(liste: Array[AABB]) -> Array[Array]:
	var volumes: Array[Array] = []
	for ici in liste:
		volumes.append(Decoupe.boite(ici))
	return volumes


# [param volumes] : dans le repère du bâtiment, ou du modèle si [param au_batiment]
# est faux.
func _percer(modele: Node3D, volumes: Array[Array], au_batiment := true) -> void:
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var vers := (_batiment.global_transform.affine_inverse() * maille.global_transform).affine_inverse()
		maille.mesh = Decoupe.retirer(maille.mesh, _deplacer(volumes, vers) if au_batiment else volumes)


func _deplacer(volumes: Array[Array], vers: Transform3D) -> Array[Array]:
	var ici: Array[Array] = []
	for plans in volumes:
		ici.append(plans.map(func(plan: Plane) -> Plane: return vers * plan))
	return ici


# Les blocs pleins du bâtiment laissent la place à la coque percée : ce que l'on
# voit est ce que l'on touche, créneaux et terrasse compris.
func _changer_les_collisions() -> void:
	if not _deja_creux:
		_prendre_la_coque()
	for corps: StaticBody3D in _calques:
		corps.collision_layer = _calques[corps]
	ouvert = true
	var guet := Timer.new()
	guet.wait_time = PAS_DU_GUET
	guet.timeout.connect(_suivre_le_joueur)
	if ennemis_entrent:
		guet.timeout.connect(_suivre_les_ennemis)
		_laisser_entrer_les_ennemis.call_deferred()
	add_child(guet)
	guet.start()


func _prendre_la_coque() -> void:
	for forme: CollisionShape3D in _batiment.find_children("*", "CollisionShape3D", false, false):
		forme.disabled = String(forme.name) not in collisions_gardees
	for maille: MeshInstance3D in _batiment.get_node("Mesh").find_children("*", "MeshInstance3D", true, false):
		# Agrandir une forme de collision est déconseillé : ses points le sont ici.
		var vers := _batiment.global_transform.affine_inverse() * maille.global_transform
		var solide := maille.mesh
		if not sans_collision.is_empty():
			solide = Decoupe.retirer(solide, _deplacer(_boites(sans_collision), vers.affine_inverse()))
		var forme := ConcavePolygonShape3D.new()
		forme.set_faces(vers * solide.get_faces())
		var coque := CollisionShape3D.new()
		coque.name = "CollisionCoque"
		coque.shape = forme
		_batiment.add_child(coque)
