extends RefCounted
## =============================================================================
## passage_libre.gd — Le héros et les personnages se traversent, comme dans WoW
## =============================================================================
## Système « traverser_personnages ». Entouré, le héros sort toujours en
## marchant. Seul le choc entre leurs corps disparaît : viser, cliquer, tirer et
## fouiller passent par des rayons et des distances, qui ne le regardent pas.
## Vaut pour tout ce qui part de pnj.gd : ennemis, gardiens, marchands, Maëlle.
## Cethiel et le dragon volant règlent la chose eux-mêmes (boss.gd,
## dragon_combat.gd).

const SYSTEME := "traverser_personnages"
const DEDANS := 0.5     # mètres entre les centres : le héros est dans le corps
const DEHORS := 1.2
const ENTRE_DEUX_LIGNES := 5000  # ms, dans le fichier de partie

static var _derniere_ligne := -ENTRE_DEUX_LIGNES


static func ouvert() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## À appeler une fois les joueurs entrés dans la carte.
static func ouvrir(pnj: PhysicsBody3D) -> void:
	if not ouvert() or not pnj.is_inside_tree():
		return
	for joueur in pnj.get_tree().get_nodes_in_group("joueur"):
		if joueur is PhysicsBody3D:
			pnj.add_collision_exception_with(joueur)
			(joueur as PhysicsBody3D).add_collision_exception_with(pnj)
			_oublier_au_depart(pnj, joueur)


# Un corps disparu restait dans la liste du héros jusqu'à la fin de la partie. S'il quitte
# la carte un instant (un archer qui descend de sa nacelle), il y revient avec elle.
static func _oublier_au_depart(pnj: PhysicsBody3D, joueur: PhysicsBody3D) -> void:
	pnj.tree_exiting.connect(func() -> void:
		if is_instance_valid(joueur):
			joueur.remove_collision_exception_with(pnj))
	pnj.tree_entered.connect(func() -> void:
		if is_instance_valid(joueur):
			joueur.add_collision_exception_with(pnj))


## Vrai tant que [param joueur] est dans le corps de [param pnj]. Son entrée est
## notée dans le fichier de partie, une ligne toutes les 5 s au plus :
##   [INFO] [passage] le héros traverse squelette_guerrier#37 en (x, y, z)
static func traverse(pnj: Node3D, joueur: Node3D, avant: bool) -> bool:
	var ecart := joueur.global_position - pnj.global_position
	var dedans := absf(ecart.y) < 2.0 \
		and Vector2(ecart.x, ecart.z).length() < (DEHORS if avant else DEDANS)
	if dedans and not avant and Time.get_ticks_msec() - _derniere_ligne >= ENTRE_DEUX_LIGNES:
		_derniere_ligne = Time.get_ticks_msec()
		var debug := pnj.get_node("/root/Debug")
		debug.noter("passage", "le héros traverse %s en %s" % [
			debug.id_de(pnj), debug.lieu(joueur.global_position)])
	return dedans
