extends "res://scripts/infernal.gd"
## =============================================================================
## infernal_de_cethiel.gd — Un infernal sorti d'un cratère de Cethiel, avec un rôle à lui
## =============================================================================
## Deux seulement, solides, le temps d'un moment du combat (couvee.gd). C'est l'infernal de la
## carte, son corps, ses flammes et son coup annoncé ; ne changent que ses nombres et :
##   GARDIEN  tant qu'il vit, la roche de Cethiel ne s'ouvre pas ;
##   VOLEUR   sa lave attire les runes de Cethiel, une à une. À « runes_max », il les lui rend
##            toutes. Abattu près d'elle, elles éclatent sur elle.
## Ni butin ni niveau. Réglages : « dragonnets » de duel_dragons.json, et « infernaux » dedans.

const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Dragonnet := preload("res://scripts/dragonnet.gd")
const RunesVolees := preload("res://scripts/duel_dragons/runes_volees.gd")
const Role := Dragonnet.Role
const SCENE := "res://scenes/infernal.tscn"
const PARTOUT := 1000.0  # m : le temps du combat, il ne le perd jamais de vue
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")

var duel: Node         # duel_dragons.gd
var role: int = Role.GARDIEN
var reglage: Dictionary
var portees: int:      ## runes volées, encore sur lui
	get: return _butin.nombre
	set(valeur): _butin.nombre = valeur
var _butin := RunesVolees.new()
var _but := Vector3.ZERO   # le milieu de son dernier rond de braise
var _attente := 2.0        # avant la prochaine rune


static func faire_surgir(le_duel: Node, le_role: int, ou: Vector3) -> Node3D:
	var lui: Node3D = (load(SCENE) as PackedScene).instantiate()
	lui.set_script(load("res://scripts/duel_dragons/infernal_de_cethiel.gd"))
	lui.id_pnj = "infernal"
	lui.duel = le_duel
	lui.role = le_role
	lui.reglage = le_duel.reglages["dragonnets"].merged(le_duel.reglages["dragonnets"]["infernaux"], true)
	lui.set_meta("origine", "cethiel")     # la couleur de son feu (infernal_feu.gd)
	lui.set_meta("poste_bulle", true)      # il ne revient pas
	var parent: Node3D = le_duel.cethiel.get_parent()
	lui.position = parent.global_transform.affine_inverse() * ou
	parent.add_child(lui, true)
	lui.sortir()
	return lui


func _ready() -> void:
	super()
	_joueur = duel.joueur
	infernal = infernal.merged({"rayon_m": reglage["rayon_m"], "part_de_vie": reglage["morsure_part"], "chaleur_m": reglage["chaleur_m"]}, true)
	delai_impact = float(reglage["annonce_s"])
	cadence_attaque = float(reglage["repos_s"])
	vitesse = float(reglage["vitesse_m_s"])
	distance_detection = PARTOUT
	distance_abandon = 0.0
	niveaux_donnes = 0
	experience_donnee = 0
	_attente = float(reglage["vole_tous_les_s"])
	_butin.preparer(self, duel, reglage)
	# On passe à côté de lui. Sinon, il retiendrait le joueur dans une zone de feu, ou sa mère dans sa charge.
	for corps: Variant in [_joueur, duel.cethiel]:
		if corps is PhysicsBody3D:
			add_collision_exception_with(corps)
			corps.add_collision_exception_with(self)
	pv_max = roundi(VieSelonNiveau.vie_pour(_joueur, float(reglage["vie_s"][_nom_du_role()]), rarete_de_reference())
		* VieSuitLesSorts.facteur_du_heros(get_node("/root/Joueur")))
	personnage.definir_pv_max(pv_max)
	personnage.definir_pv(pv_max)
	coup_annonce.connect(duel.couvee.a_frappe)
	coup_annonce.connect(func(ici: Dictionary) -> void: _but = ici["centre"])


func _nom_du_role() -> String:
	return "gardien" if role == Role.GARDIEN else "voleur"


func _physics_process(delta: float) -> void:
	super(delta)
	if role != Role.VOLEUR or not est_sorti() or not est_vivant():
		return
	_attente -= delta
	if _attente <= 0.0:
		_attente = float(reglage["vole_tous_les_s"]) + float(reglage["prend_s"])
		_butin.prendre()
	_butin.tourner(delta)


## Un rond de braise est-il au sol ? Le pilote et le juge s'en servent.
func menace() -> bool:
	return not zone.is_empty()


func dans_combien() -> float:
	return maxf(_impact_dans, 0.0)


func _peut_frapper(vers_joueur: Vector3) -> bool:
	return duel.couvee.a_son_tour() and super(vers_joueur)


# Une part de la vie du héros, comme tout coup de ce combat.
func _blesser(cible: Node3D, part: float, avec: String) -> void:
	var combat := cible.get_node_or_null("CombatJoueur")
	if combat == null or not combat.est_vivant() or MurEntre.arrete(self, cible):
		return
	get_node("/root/Debug").annoncer_attaque(self, avec)
	combat.recevoir_part_de_vie(part, "les poings d'un infernal")


# --- La fin ------------------------------------------------------------------------------

## La charge de Cethiel les fauche : une grosse part de leur vie, une fois par charge.
func fauche() -> void:
	subir_degats(maxi(roundi(pv_max * float(reglage["fauche_part"])), 1))


## Le moment est passé : il retombe en pierre, sans rien donner.
func partir() -> void:
	_butin.vider()
	if est_vivant():
		_mourir()


func _mourir() -> void:
	super()
	duel.couvee.tombe(self)
	_butin.vider()


func _laisser_butin() -> void:
	get_tree().create_timer(duree_cadavre, false).timeout.connect(queue_free)
