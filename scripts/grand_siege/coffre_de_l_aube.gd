extends StaticBody3D
## =============================================================================
## coffre_de_l_aube.gd — La nuit tenue, un coffre attend au pied de la grande salle
## =============================================================================
## Posé par nuit.gd, à l'aube, près des défenseurs. Clic droit ou F : plusieurs pièces
## d'équipement au niveau du héros, il en garde une. Leur rareté vient de ce qu'il a fait : les
## défenseurs encore debout, pour moitié ; l'autre moitié est acquise, la grande charge venant à
## chaque aube (elle valait les sept feux d'alarme d'avant, qui ne comptent plus au siège).
## Réglages : « recompense » dans nuit.json.

const Butin := preload("res://scripts/butin.gd")
const Calques := preload("res://scripts/calques.gd")
const Fenetre := preload("res://scripts/fenetre_fantome.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const COUVERCLE_OUVERT := -105.0  # degrés
const DUREE_COUVERCLE := 0.35
const ESSAIS := 60  # tirages, pour trouver des pièces toutes différentes

var fenetre: Fenetre
var objets: Array[String] = []

var _couvercle: Node3D
var _ferme := 0.0
var _vide := false
var _f_a_servi := false


## Ce que vaut la nuit, de 0 à 1.
static func merite(debout: int, defenseurs: int) -> float:
	return (float(debout) / maxi(defenseurs, 1) + 1.0) / 2.0


## Les chances de chaque rareté pour une nuit qui vaut [param part].
static func raretes(part: float, regles: Dictionary) -> Dictionary:
	var choisies := {}
	for palier: Dictionary in regles["paliers"]:
		if part >= float(palier["au_moins"]):
			choisies = palier["raretes"]
	return choisies


func _ready() -> void:
	name = "CoffreDeLAube"
	collision_layer = Calques.DECOR
	collision_mask = 0
	var modele := ObjetsRealistes.decor("coffre_fer")
	add_child(modele)
	_couvercle = modele.find_child("couvercle", true, false)
	_ferme = _couvercle.rotation_degrees.x
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(1.2, 0.9, 0.9)
	forme.position.y = 0.45
	add_child(forme)
	fenetre = Fenetre.new()
	fenetre.titre = "Le coffre de l'aube"
	fenetre.phrase = "Un seul est pour toi."
	fenetre.pris.connect(func(_personne: Dictionary, cle: String) -> void: _donner(cle))
	add_child(fenetre)
	add_to_group(ToucheFouiller.GROUPE)


## Tire ce qu'il propose. À appeler une fois dans la carte.
func remplir(combien: int, chances: Dictionary, hasard: RandomNumberGenerator) -> void:
	var joueur := get_node("/root/Joueur")
	if GainsFixes.actif():  # sans hasard : sa pièce fixe, en trois versions, une fois par héros
		objets = GainsFixes.choix_de_l_aube(joueur)
		_vide = objets.is_empty()
		if not _vide:
			SigneButin.poser(self, Butin.objet_possede(objets[0])["rarete"], ToucheFouiller.invite("ouvrir le coffre"), 1.3)
		return
	var ids := {}
	var meilleure := 0
	var ordre: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	for _essai in ESSAIS:
		if objets.size() >= combien:
			break
		var tire := Butin.tirer(Butin.lignes(Butin.EQUIPEMENTS), hasard, chances)
		if tire.is_empty():
			break
		var id := Butin.piece_pour(joueur, tire["id"], hasard, tire["rarete"])
		if id == "":
			id = tire["id"]  # tout est au mieux : il choisit quand même
		if ids.has(id):
			continue
		ids[id] = true
		objets.append(Butin.au_niveau(joueur, id, tire["rarete"]))
		meilleure = maxi(meilleure, ordre.find(tire["rarete"]))
	SigneButin.poser(self, ordre[meilleure], ToucheFouiller.invite("ouvrir le coffre"), 1.3)


func _process(_delta: float) -> void:
	if _vide:
		return
	var proche := a_portee()
	SigneButin.montrer_portee(self, proche and not fenetre.est_ouverte())
	if not proche and fenetre.est_ouverte():
		fenetre.fermer()


func _shortcut_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("fouiller"):
		return
	_f_a_servi = fenetre.est_ouverte() or a_portee()
	if fenetre.est_ouverte():
		fenetre.fermer()
	elif a_portee():
		clic_droit()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


## Même portée que les coffres de butin. Faux pour un héros mort, et une fois vidé.
func a_portee() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	return not _vide and joueur != null and get_node("/root/Joueur").personnage.est_vivant() \
		and joueur.global_position.distance_to(global_position) <= float(Catalogue.reglages_butin()["portee_fouille"])


## Pourquoi il ne s'ouvre pas (refus.gd), "" s'il s'ouvre.
func raison_du_refus() -> String:
	return "le coffre est vide" if _vide else ""


func clic_droit() -> bool:
	if _vide:
		return false
	var arbre := get_tree().get_first_node_in_group("joueur").get_node_or_null("ArbreAnimation")
	if arbre != null:
		arbre.montrer("ouvrir")
	create_tween().tween_property(_couvercle, "rotation_degrees:x", _ferme + COUVERCLE_OUVERT, DUREE_COUVERCLE)
	fenetre.montrer(objets)
	return true


func _donner(cle: String) -> void:
	var inventaire: Inventaire = get_node("/root/Joueur").inventaire
	if not inventaire.peut_recevoir(cle):
		fenetre.dire("Ton sac est plein : fais de la place, il t'attend.")
		return
	inventaire.ajouter(cle)
	if GainsFixes.actif():
		GainsFixes.noter(get_node("/root/Joueur"), GainsFixes.SOURCE_AUBE)
	get_node("/root/Debug").noter_objet("reçu", cle, 1, "coffre de l'aube")
	JournalObjets.noter({cle: 1}, "coffre de l'aube")
	_vide = true
	remove_from_group(ToucheFouiller.GROUPE)
	SigneButin.retirer(self)
	fenetre.fermer()
	get_node("/root/Sauvegarde").demander_sauvegarde()
