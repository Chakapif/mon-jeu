extends Node3D
## =============================================================================
## oeuf_de_la_carte.gd — L'œuf de dragon : trouvé, couvé, puis une monture
## =============================================================================
## Système « oeuf_dragon » (data/systemes.json), créé par main.gd. Le dragon volant laisse
## un œuf là où il s'écrase, si le héros n'en a pas déjà un ni de dragon. Clic droit pour
## le prendre, puis pour le poser devant un feu de camp : il chauffe, et il éclot. Le petit
## suit le héros, grandit, puis se laisse monter (dragon_allie.gd).
## Avec « nid » dans les réglages, et des îles volantes sur la carte : l'œuf n'est plus laissé
## où le dragon tombe, il attend dans son nid au sommet des îles (nid_de_l_oeuf.gd) tant que le
## héros n'a ni œuf ni dragon. On ne le voit qu'une fois les îles montées. Avant la quête
## « se_prend_des », il y reste : le clic droit dit pourquoi. Sans l'histoire, il se prend tout de
## suite.
##
## Où il en est est dans la partie (joueur.gd, « dragon ») : on le retrouve en rouvrant le
## jeu. La mort du héros l'efface avec tout le reste.
##
## « /oeuf » dans le terminal fait passer à l'étape suivante. Réglages : oeuf_dragon.json.

signal eclos
signal grandi

const Allie := preload("res://scripts/dragon_allie.gd")
const Oeuf := preload("res://scripts/oeuf_dragon.gd")
const Feu := preload("res://scripts/feu_de_camp.gd")
const Prise := preload("res://scripts/prise_oeuf.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Nid := preload("res://scripts/nid_de_l_oeuf.gd")
const Histoire := preload("res://scripts/histoire/histoire.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const COULEUR := Color(0.86, 0.74, 0.58)
const ATTENTE_CHEMINS_S := 20.0
const NOTER_TOUTES_LES_S := 5.0
const ECART_DU_CORPS := 5.0      # m : l'œuf roule à côté du dragon tombé
const ECART_DU_FEU := 1.35
const VEILLE_DU_NID_S := 1.0

var dragon: Node3D          # le sien, dès l'éclosion
var oeuf: Node3D            # celui qu'on voit, par terre ou devant un feu
var feux: Array[Node3D] = []
var nid: Node3D             # son nid au sommet des îles (« nid » des réglages) ; null : il est laissé où le dragon tombe

var _prise: Node3D          # ce qui répond au clic droit : l'œuf par terre, ou les feux
var _a_noter := NOTER_TOUTES_LES_S
var _navigation: Node
var _pret := false
var _au_nid := false        # l'œuf qu'on voit est dans son nid…
var _nid_ouvert := false    # … et le clic droit l'emporte
var _veille_du_nid := 0.0

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	name = "OeufDeLaCarte"
	add_to_group("oeuf_de_la_carte")
	Commandes.ajouter("oeuf", "un œuf de dragon, puis l'étape suivante à chaque fois ; « /oeuf grand » : tout de suite un dragon à monter", _commande)
	_navigation = Navigation.pour(self)
	var limite := Time.get_ticks_msec() + int(ATTENTE_CHEMINS_S * 1000.0)
	while not _navigation.est_prete() and Time.get_ticks_msec() < limite:
		await get_tree().physics_frame
	_allumer_les_feux()
	if Allie.reglages().has("nid"):
		nid = Nid.new(Allie.reglages()["nid"])
		add_child(nid)
	_ecouter_le_dragon_volant()
	_pret = true
	_reprendre()


func _etat() -> Dictionary:
	return _joueur.dragon


func _allumer_les_feux() -> void:
	for lieu: Array in Allie.reglages()["feux"]:
		var feu := Feu.new()
		feu.position = _au_sol(Vector3(lieu[0], lieu[1], lieu[2]))
		add_child(feu)
		feux.append(feu)


# La carte des chemins dit où l'on va à pied, mais passe au-dessus du sol : la hauteur est celle du terrain.
func _au_sol(point: Vector3) -> Vector3:
	var ou: Vector3 = _navigation.point_praticable(point)
	var y: Variant = PlaceDeCombat.terrain(get_parent() as Node3D, ou + Vector3.UP * 2.0)
	return ou if y == null else Vector3(ou.x, y, ou.z)


# --- Le trouver ---------------------------------------------------------------

func _ecouter_le_dragon_volant() -> void:
	for combat: Node in get_tree().get_nodes_in_group("dragon_combat"):
		if not combat.dragon_tue.is_connected(_sur_dragon_tue):
			combat.dragon_tue.connect(_sur_dragon_tue.bind(combat))


func _sur_dragon_tue(combat: Node) -> void:
	# Le lieu de la chute est choisi juste après le signal ; il s'écrase plus tard.
	await get_tree().create_timer(float(combat.reglages["chute_s"]) + 0.3, false).timeout
	if not is_instance_valid(combat):
		return
	if nid != null and get_tree().get_first_node_in_group("iles_volantes") != null:
		_noter("pas d'œuf où il tombe : il attend dans son nid%s" % ("" if a_un_nid() else ", les îles pas encore montées"))
		if _etat().is_empty() and a_un_nid():
			_dire(str(Allie.reglages()["nid"].get("dit_a_sa_mort", "")))
		return
	if not _etat().is_empty() or is_instance_valid(oeuf):
		_noter("pas d'œuf : le héros en a déjà un, ou un dragon")
		return
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var vers: Vector3 = (heros.global_position - combat._sol_chute).slide(Vector3.UP).normalized()
	laisser(combat._sol_chute + vers * ECART_DU_CORPS)


## Un œuf par terre, à prendre d'un clic droit.
func laisser(ou: Vector3) -> void:
	_montrer_l_oeuf(_au_sol(ou), 0.0)
	_poser_la_prise(oeuf.global_position, "prendre l'œuf de dragon", _prendre)
	_dire("Le dragon laisse un œuf.")
	_noter("œuf laissé en %s" % oeuf.global_position.snappedf(0.1))


func _prendre() -> void:
	oeuf.queue_free()
	oeuf = null
	_changer({"etape": "porte"})
	_dire("Un œuf de dragon. Il lui faut un feu.")


# --- Son nid ------------------------------------------------------------------

## Vrai si le nid est là, sur son île montée : c'est là que l'œuf attend.
func a_un_nid() -> bool:
	return nid != null and nid.pret and nid.is_visible_in_tree()


# Ni œuf ni dragon : l'œuf est dans son nid. Un œuf à prendre ailleurs y reste ; un œuf que rien ne
# permet plus de prendre laisse la place à celui du nid.
func _tenir_le_nid() -> void:
	if not a_un_nid():
		return
	if not _etat().is_empty():
		if _au_nid and is_instance_valid(oeuf):  # pris ou donné autrement : il n'est plus au nid
			oeuf.queue_free()
			oeuf = null
		_au_nid = false
		return
	var ouvert := _le_nid_est_ouvert()
	if is_instance_valid(oeuf) and is_instance_valid(_prise) and (not _au_nid or ouvert == _nid_ouvert):
		return
	_montrer_l_oeuf(nid.oeuf_ou(), 0.0)
	_au_nid = true
	_nid_ouvert = ouvert
	if is_instance_valid(_prise):
		_prise.queue_free()
		_prise = null
	if ouvert:
		_poser_la_prise(oeuf.global_position, "prendre l'œuf de dragon", _prendre)
		_noter("œuf dans son nid, en %s : il se prend" % oeuf.global_position.snappedf(0.1))
		return
	_prise = Prise.new(str(Allie.reglages()["nid"]["garde"]), float(Allie.reglages()["oeuf"]["portee_m"]))
	_prise.lieux.append(oeuf)
	_prise.prise.connect(func(_quoi: Node3D) -> void: _refuser())
	add_child(_prise)
	_prise.global_position = oeuf.global_position
	_noter("œuf dans son nid, en %s : il y reste jusqu'à la quête %s" % [oeuf.global_position.snappedf(0.1),
		Allie.reglages()["nid"]["se_prend_des"]])


func _refuser() -> void:
	_dire(str(Allie.reglages()["nid"]["refus"]))
	_noter("refusé : l'œuf reste dans son nid jusqu'à la quête %s" % Allie.reglages()["nid"]["se_prend_des"])


# « se_prend_des » : la quête de l'histoire à partir de laquelle on l'emporte. Sans l'histoire, tout de suite.
func _le_nid_est_ouvert() -> bool:
	var des := str(Allie.reglages()["nid"].get("se_prend_des", ""))
	var histoire := Histoire.ici(self)
	if des == "" or not Histoire.actif() or histoire == null or histoire.deroulement == null:
		return true
	var fiche: Dictionary = Recit.quete(des, histoire.deroulement.dossier)
	return fiche.is_empty() or histoire.deroulement.situation(fiche) != "a_venir"


# --- Le couver ----------------------------------------------------------------

func _poser_devant(feu: Node3D) -> void:
	_changer({"etape": "couve", "reste_s": float(Allie.reglages()["oeuf"]["attente_devant_le_feu_s"]),
		"feu": float(feux.find(feu))})
	_dire("L'œuf chauffe. Il va éclore.")


# Toujours du même côté, hors des pierres : on l'y retrouve en rouvrant le jeu.
func _devant_le_feu(feu: Node3D) -> Vector3:
	return _au_sol(feu.global_position + Vector3(0.6, 0.0, 0.8) * ECART_DU_FEU)


func _montrer_l_oeuf(ou: Vector3, chaleur: float) -> void:
	if is_instance_valid(oeuf):
		oeuf.queue_free()
	_au_nid = false
	oeuf = Oeuf.new(Allie.reglages()["oeuf"])
	oeuf.position = ou
	add_child(oeuf)
	oeuf.chaleur = chaleur


func _eclore() -> void:
	var ou := oeuf.global_position
	oeuf.eclore()
	oeuf = null
	_changer({"etape": "petit", "reste_s": float(Allie.reglages()["grandit"]["dure_s"])})
	dragon.global_position = ou + Vector3.UP * 0.8
	dragon.reset_physics_interpolation()
	_dire("L'œuf éclot. Le petit dragon te suit.")
	eclos.emit()


func _finir_de_grandir() -> void:
	_changer({"etape": "grand"})
	_dire("Ton dragon est assez grand pour te porter.")
	grandi.emit()


# --- Suivre l'étape -----------------------------------------------------------

func _changer(etat: Dictionary) -> void:
	_joueur.dragon = etat
	_noter("étape : %s" % etat["etape"])
	_reprendre()
	get_node("/root/Sauvegarde").demander_sauvegarde()


## Montre ce que dit la partie : après une étape, ou en rouvrant le jeu.
func _reprendre() -> void:
	if is_instance_valid(_prise):
		_prise.queue_free()
		_prise = null
	match _etat().get("etape", ""):
		"porte":
			_prise = Prise.new(ToucheFouiller.invite("poser l'œuf devant le feu"), float(Allie.reglages()["oeuf"]["portee_m"]))
			_prise.lieux.assign(feux)
			_prise.prise.connect(_poser_devant)
			add_child(_prise)
		"couve":
			_montrer_l_oeuf(_devant_le_feu(feux[clampi(int(_etat().get("feu", 0)), 0, feux.size() - 1)]), _chaleur())
		"petit", "grand":
			if not is_instance_valid(dragon):
				dragon = Allie.new()
				dragon.croissance = _croissance()
				add_child(dragon)
			dragon.croissance = _croissance()


func _poser_la_prise(ou: Vector3, action: String, fait: Callable) -> void:
	_prise = Prise.new(ToucheFouiller.invite(action), float(Allie.reglages()["oeuf"]["portee_m"]))
	_prise.lieux.append(oeuf)
	_prise.prise.connect(func(_quoi: Node3D) -> void: fait.call())
	add_child(_prise)
	_prise.global_position = ou


func _chaleur() -> float:
	return 1.0 - clampf(_reste() / float(Allie.reglages()["oeuf"]["attente_devant_le_feu_s"]), 0.0, 1.0)


func _croissance() -> float:
	return 1.0 if _etat()["etape"] == "grand" else 1.0 - clampf(_reste() / float(Allie.reglages()["grandit"]["dure_s"]), 0.0, 1.0)


# Un temps effacé du fichier : l'étape reprend du début.
func _reste() -> float:
	var debut: float = Allie.reglages()["oeuf"]["attente_devant_le_feu_s"] if _etat()["etape"] == "couve" \
		else Allie.reglages()["grandit"]["dure_s"]
	return minf(_etat().get("reste_s", debut), debut)


func _process(delta: float) -> void:
	if not _pret:
		return
	var etape: String = _etat().get("etape", "")
	if etape == "" and is_instance_valid(dragon):
		_perdre()  # le héros est mort, ou la partie a été effacée
	if etape in ["couve", "petit"]:
		_joueur.dragon["reste_s"] = maxf(_reste() - delta, 0.0)
		if etape == "couve":
			oeuf.chaleur = _chaleur()
		else:
			dragon.croissance = _croissance()
		if _reste() <= 0.0:
			if etape == "couve":
				_eclore()
			else:
				_finir_de_grandir()
	if _au_nid and is_instance_valid(oeuf) and a_un_nid():
		oeuf.global_position = nid.oeuf_ou()  # les îles montent : il monte avec elles
	_veille_du_nid -= delta
	if _veille_du_nid <= 0.0:
		_veille_du_nid = VEILLE_DU_NID_S
		_tenir_le_nid()
	_a_noter -= delta
	if _a_noter <= 0.0:
		_a_noter = NOTER_TOUTES_LES_S
		if etape in ["couve", "petit"]:
			_noter("%s : encore %d s" % [etape, int(_reste())])


func _perdre() -> void:
	if dragon.en_selle:
		dragon._vol.arreter("dragon perdu")
	dragon.queue_free()
	dragon = null
	_noter("perdu avec le héros")
	_reprendre()


# --- Le terminal --------------------------------------------------------------

func _commande(arguments: PackedStringArray) -> String:
	if not _pret or not _joueur.personnage.est_vivant():
		return "Pas maintenant."
	if "grand" in arguments and _etat().get("etape", "") != "grand":
		if is_instance_valid(oeuf):
			oeuf.queue_free()
			oeuf = null
		_changer({"etape": "grand"})
		return "Ton dragon est grand. Clic droit sur lui pour monter."
	match _etat().get("etape", ""):
		"":
			if is_instance_valid(oeuf):
				oeuf.queue_free()
				oeuf = null
			_changer({"etape": "porte"})
			return "Un œuf de dragon. Pose-le devant un feu de camp."
		"porte":
			_poser_devant(_feu_le_plus_proche())
			return "L'œuf est posé devant le feu. Il va éclore."
		"couve":
			_joueur.dragon["reste_s"] = 0.0
			return "L'œuf éclot."
		"petit":
			_joueur.dragon["reste_s"] = 0.0
			return "Ton dragon est grand."
	return "Ton dragon est grand. Clic droit sur lui pour monter."


func _feu_le_plus_proche() -> Node3D:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var pres: Node3D = feux[0]
	for feu in feux:
		if feu.global_position.distance_to(heros.global_position) < pres.global_position.distance_to(heros.global_position):
			pres = feu
	return pres


## Le bouton du panneau F1.
func essayer() -> void:
	_dire(_commande(PackedStringArray()))


func _dire(texte: String) -> void:
	var butin := get_parent().get_node_or_null("ButinJoueur")
	if butin != null:
		butin.message(texte, COULEUR)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("œuf de dragon", message)
