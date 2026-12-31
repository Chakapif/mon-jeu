extends Node3D
## =============================================================================
## gobelin_voleur.gd — Quand vient le voleur, et ce que le joueur en sait
## =============================================================================
## Système « gobelin_voleur » (data/systemes.json), éteint par défaut. Réglages :
## data/gobelin_voleur.json. Le voleur lui-même : voleur.gd. Ici : dans quelle vague il
## vient et où, ses terriers, les messages, la prime, l'historique des objets et la
## sauvegarde. Il ne compte pas parmi les ennemis de la vague : elle le ramènerait près
## du héros, mais elle attend qu'il soit parti ou mort pour finir.
##
## Pour l'essayer : /voleur au terminal, ou F1.

const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Larcin := preload("res://scripts/larcin.gd")
const Butin := preload("res://scripts/butin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const Terrier := preload("res://scripts/terrier.gd")
const OrAuSol := preload("res://scripts/or_au_sol.gd")
const SignesVoleur := preload("res://scripts/signes_voleur.gd")
const Vagues := preload("res://scripts/vagues.gd")
const Calques := preload("res://scripts/calques.gd")
const Commandes := "res://scripts/commandes_terminal.gd"

const ID := "gobelin_voleur"
const CLE_VAGUE := &"gobelin_voleur"
const HAUT := 60.0                  # m : plus haut que tout relief, pour chercher le sol
const YEUX := Vector3(0.0, 1.5, 0.0)
const DENIVELE := 4.0               # m entre le héros et l'endroit où il arrive
const ESSAIS_DE_CHEMIN := 6
const MALUS := Color(1.0, 0.5, 0.4)
const ALERTE := Color(1.0, 0.72, 0.35)

## Les tests en fixent la graine.
var tirage := RandomNumberGenerator.new()
var terriers: Array[Vector3] = []
## Celui qui est là en ce moment, ou null.
var voleur: CharacterBody3D

var _reglages: Dictionary
var _vagues: Node
var _composition: Array = []
var _arrive_dans := -1.0
var _corps := {}  # voleur mort -> secondes avant de le retirer

@onready var _joueur: Node = get_node("/root/Joueur")
@onready var _debug: Node = get_node("/root/Debug")


func _ready() -> void:
	name = "GobelinVoleur"
	add_to_group("gobelin_voleur")
	tirage.randomize()
	_reglages = Catalogue.reglages_voleur()
	_rendre_ce_qui_reste()
	_joueur.personnage.pv_change.connect(_sur_pv_joueur)
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("voleur", "fait venir le gobelin voleur", commande)
	_vagues = get_tree().get_first_node_in_group("vagues")
	if _vagues != null:
		_vagues.vague_preparee.connect(_sur_vague_preparee)
		_vagues.vague_commencee.connect(_sur_vague_commencee)
		_vagues.vague_finie.connect(func(_n: int) -> void: _arrive_dans = -1.0)
		_vagues.serie_arretee.connect(_sur_serie_arretee)
	# Les collisions du terrain n'existent qu'après une image de physique.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_creuser_les_terriers()


func _creuser_les_terriers() -> void:
	for place: Dictionary in _reglages["terriers"]:
		var sol: Variant = PlaceDeCombat.terrain(self, Vector3(place["x"], HAUT, place["z"]))
		if sol == null:
			push_warning("gobelin_voleur.gd : aucun sol pour le terrier %s" % place)
			continue
		var point := Vector3(place["x"], sol, place["z"])
		terriers.append(point)
		var terrier := Terrier.new()
		terrier.position = point
		add_child(terrier)


# --- Quand il vient -----------------------------------------------------------------

# La liste peut encore changer après nous : elle est relue quand la vague commence.
func _sur_vague_preparee(_numero: int, composition: Array) -> void:
	_composition = composition


func _sur_vague_commencee(numero: int) -> void:
	_arrive_dans = -1.0
	if numero < int(_reglages["des_la_vague"]) \
			or _reglages["jamais_avec"].any(func(id: String) -> bool: return id in _composition):
		return
	if tirage.randf() < float(_reglages["part_des_vagues"]):
		_arrive_dans = tirage.randf_range(_reglages["arrive_apres_s"][0], _reglages["arrive_apres_s"][1])


func _physics_process(delta: float) -> void:
	for corps: Variant in _corps.keys():
		if is_instance_valid(corps) and corps.garde_l_objet_vole():
			continue  # il attend, aussi longtemps qu'il faut
		_corps[corps] -= delta
		if _corps[corps] <= 0.0:
			_corps.erase(corps)
			if is_instance_valid(corps):
				corps.queue_free()
	if _arrive_dans < 0.0:
		return
	_arrive_dans -= delta
	if _arrive_dans > 0.0:
		return
	_arrive_dans = -1.0
	if not _joueur.larcin.est_vide():
		_debug.noter("voleur", "ne vient pas : le dernier larcin attend encore sur un corps")
	elif not _a_de_quoi_voler():
		_debug.noter("voleur", "ne vient pas : rien à voler dans le sac")
	elif envoyer() == null:
		_arrive_dans = 1.0  # pas de place où apparaître : il réessaie


func _a_de_quoi_voler() -> bool:
	if _reglages["prend"] == "or":
		return _joueur.inventaire.pieces > 0
	return Larcin.le_plus_cher(_joueur, _reglages["rarete_min"]) != ""


## Fait venir le voleur près du héros, tout de suite. Celui qui est déjà là, s'il y en a
## un. null s'il n'a nulle part où apparaître.
func envoyer() -> CharacterBody3D:
	if is_instance_valid(voleur):
		return voleur
	if _joueur.larcin.corps != 0:  # un seul larcin à la fois
		_dire("Fouille d'abord le dernier gobelin : il a encore %s" % (
			_nommer(_joueur.larcin.cle) if _joueur.larcin.cle != "" else "ton or"), ALERTE)
		return null
	var lieu: Variant = _lieu_d_arrivee()
	if lieu == null:
		return null
	var nouveau := Apparition.creer(ID)
	nouveau.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	nouveau.set_meta("origine", "vague %d" % _vagues.numero if _en_vague() else "appelé")
	nouveau.position = lieu
	add_child(nouveau)
	if _en_vague():
		nouveau.renforcer(Vagues.renfort("vie_par_vague", _vagues.numero), 1.0)
	return nouveau


func _en_vague() -> bool:
	return _vagues != null and _vagues.en_cours()


## Réponse à /voleur.
func commande(_arguments: PackedStringArray) -> String:
	if is_instance_valid(voleur):
		return "Le gobelin voleur est déjà là."
	if _joueur.larcin.corps != 0:
		return "Fouille d'abord le corps du dernier gobelin."
	if envoyer() == null:
		return "Il n'a pas la place d'apparaître ici."
	return "Le gobelin voleur arrive." if _a_de_quoi_voler() \
		else "Le gobelin voleur arrive, mais ton sac n'a rien d'assez précieux pour lui."


# Devant le héros de préférence, pour qu'on le voie, et là d'où un chemin mène à lui.
func _lieu_d_arrivee() -> Variant:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var navigation := Navigation.pour(self)
	if heros == null or not navigation.est_prete():
		return null
	var ici := heros.global_position
	var camera := get_viewport().get_camera_3d()
	var devant := -camera.global_basis.z if camera != null else Vector3.FORWARD
	devant = Vector3(devant.x, 0.0, devant.z).normalized()
	var chemins := 0
	for i in 24:
		var angle := ceilf(i / 2.0) * (TAU / 24.0) * (1.0 if i % 2 == 0 else -1.0)
		var voulu := ici + devant.rotated(Vector3.UP, angle) * float(_reglages["distance_m"])
		var point: Vector3 = navigation.point_praticable(voulu)
		if Vector2(point.x - voulu.x, point.z - voulu.z).length() > 3.0 or absf(point.y - ici.y) > DENIVELE:
			continue
		var sol: Variant = PlaceDeCombat.terrain(self, point + Vector3.UP * 2.0)
		if sol == null or not _voit(ici, Vector3(point.x, sol, point.z)):
			continue
		chemins += 1
		if navigation.mene_a(point, ici):
			return Vector3(point.x, sol + 0.05, point.z)
		if chemins >= ESSAIS_DE_CHEMIN:
			break
	return null


func _voit(de: Vector3, a: Vector3) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(de + YEUX, a + YEUX, Calques.OBSTACLES)
	var heros: Array[RID] = []
	for corps: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		heros.append(corps.get_rid())
	rayon.exclude = heros
	return get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


# --- Ce qui lui arrive ---------------------------------------------------------------

## Appelé par tout voleur qui apparaît, même par un autre chemin (actions_essai.gd).
func suivre(nouveau: CharacterBody3D) -> void:
	voleur = nouveau
	voleur.terriers = terriers
	voleur.a_vole.connect(_sur_vol)
	voleur.a_manque.connect(func() -> void: _dire("Vol raté ! Il repart les mains vides"))
	voleur.or_tombe.connect(_sur_or_tombe)
	voleur.fini.connect(_sur_fin.bind(voleur))
	SignesVoleur.poser(voleur)
	if _en_vague():
		_vagues.retenir_fin(CLE_VAGUE)
	_debug.noter("voleur", "arrive : %s" % _debug.id_et_lieu(voleur))
	_dire("Un gobelin voleur guette ton sac", ALERTE)


func _sur_vol(prise: Dictionary) -> void:
	if prise["cle"] != "":
		_debug.noter_objet("volé", prise["cle"], 1, "par %s" % _debug.id_de(voleur))
		_dire("Le gobelin a pris : %s !" % _nommer(prise["cle"]), MALUS)
	else:
		_dire("Le gobelin a pris : %s !" % prise.get("histoire", Butin.texte_monnaie(prise["pieces"])), MALUS)
	_sauver()


func _sur_or_tombe(lieu: Vector3) -> void:
	var tas := OrAuSol.new()
	tas.montant = tirage.randi_range(_reglages["or_en_route"][0], _reglages["or_en_route"][1])
	tas.position = lieu
	tas.ramasse.connect(func(montant: int) -> void: _dire("+ " + Butin.texte_monnaie(montant)))
	add_child(tas)


func _sur_fin(comment: String, prise: Dictionary, lui: CharacterBody3D) -> void:
	voleur = null
	if _vagues != null:
		_vagues.liberer_fin(CLE_VAGUE)
	var cle: String = prise.get("cle", "")
	if prise.has("ou"):
		_dire_le_retour(prise)
	elif cle != "":
		_debug.noter_objet("vendu", cle, 1, "au marchand par le voleur, à racheter %s" % Butin.texte_monnaie(prise["prix"]))
		_dire("Il s'est échappé. Gaspard te revend %s pour %s" % [_nommer(cle), Butin.texte_monnaie(prise["prix"])], MALUS)
	elif prise.get("pieces", 0) > 0:
		_debug.noter("butin", "perdu : %s, emporté par le voleur" % Butin.texte_monnaie(prise["pieces"]))
		_dire("Il s'est échappé avec %s" % Butin.texte_monnaie(prise["pieces"]), MALUS)
	if comment == "tue":
		_dire("Fouille son corps pour reprendre : %s" % (_nommer(_joueur.larcin.cle) if _joueur.larcin.cle != "" else "ton or")
			if lui.garde_l_objet_vole() else "Fouille son corps : il a une bourse", ALERTE)
		# Son corps reste le temps d'être fouillé.
		lui.butin_pris.connect(func() -> void: _corps[lui] = minf(_corps.get(lui, 0.0), lui.duree_cadavre))
		_corps[lui] = lui.duree_cadavre
	_sauver()


# [param rendu] : voir larcin.gd, rendre().
func _dire_le_retour(rendu: Dictionary) -> void:
	if rendu["pieces"] > 0:
		_dire("Tu récupères : %s" % Butin.texte_monnaie(rendu["pieces"]))
	var cle: String = rendu["cle"]
	if cle == "":
		return
	_debug.noter_objet("rendu", cle, 1, "par le voleur, au %s" % rendu["ou"])
	JournalObjets.noter({cle: 1}, "repris au voleur")
	var couleur := Color(Catalogue.obtenir_rarete(Catalogue.obtenir_objet(cle)["rarete"])["couleur"])
	if rendu["ou"] == Larcin.SAC:
		_dire("Tu récupères : %s" % _nommer(cle), couleur)
	else:
		_dire("Sac plein : %s t'attend chez Gaspard, gratuit" % _nommer(cle), couleur)


# La série s'arrête (/vague stop, ou la mort du héros) : il s'en va, sans rien garder.
func _sur_serie_arretee(_numero: int) -> void:
	_arrive_dans = -1.0
	if is_instance_valid(voleur):
		var lui := voleur
		lui.congedier()
		lui.queue_free()


# Mort pendant la fuite : ce qu'il a pris est perdu. Sur le corps d'un voleur tué, non.
func _sur_pv_joueur(pv: int, _pv_max: int) -> void:
	if pv > 0 or _joueur.larcin.est_vide() or _joueur.larcin.corps != 0:
		return
	var perdu: Dictionary = _joueur.larcin.perdre()
	if perdu["cle"] != "":
		_debug.noter_objet("perdu", perdu["cle"], 1, "mort pendant la fuite du voleur")


# Une carte rechargée sans être relue du disque : le voleur n'existe plus.
func _rendre_ce_qui_reste() -> void:
	if not _joueur.larcin.est_vide():
		_dire_le_retour.call_deferred(_joueur.larcin.rendre(_joueur))


func _sauver() -> void:
	get_node("/root/Sauvegarde").demander_sauvegarde()


static func _nommer(cle: String) -> String:
	return "%s (%s)" % [Butin.nom(cle), Catalogue.obtenir_rarete(Catalogue.obtenir_objet(cle)["rarete"])["nom"].to_lower()]


func _dire(texte: String, couleur := Color.WHITE) -> void:
	var messages := get_parent().get_node_or_null("ButinJoueur")
	if messages != null:
		messages.message(texte, couleur)
