extends Node
## =============================================================================
## etape_jouee.gd — Le socle des étapes « script » des quêtes 7 à 9 (acte 2)
## =============================================================================
## histoire.gd crée ce nœud et appelle commencer(deroulement, etape) ; il peut le refaire à
## chaque carte ouverte. À chaque carte qu'il voit s'ouvrir, _poser(carte) refait ce qu'il
## met dans le monde. Il s'en va quand l'histoire a passé son étape (et celles de
## « vit_aussi_pendant »).
## Tout ce qu'il dit vient de la fiche : « suite » ([{"apres_s", "qui", "texte", "voix"}]).
## Tout ce qu'il fait est au journal de partie, catégorie « histoire ».
## Mode d'emploi de l'histoire : scripts/bdd/data/essai/histoire/LISEZMOI.md.

const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const CARTE := "essai"  # la carte de l'histoire
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const HAUT := 60.0  # m : plus haut que tout relief, pour chercher le sol

var deroulement
var etape: Dictionary = {}
var id_etape := ""
var id_quete := ""
var _carte: Node = null
var _fini := false
var _suite: Array = []
var _avant_suivante := 0.0


func commencer(le_deroulement, l_etape: Dictionary) -> void:
	deroulement = le_deroulement
	etape = l_etape
	id_etape = str(etape.get("id", ""))
	id_quete = str(deroulement.quete_en_cours().get("id", ""))
	process_mode = Node.PROCESS_MODE_PAUSABLE
	noter("script de l'étape %s (%s) : il commence" % [id_etape, id_quete])
	if not get_node("/root/Debug").ligne_notee.is_connected(_sur_ligne):
		get_node("/root/Debug").ligne_notee.connect(_sur_ligne)
	_au_debut()


func _process(delta: float) -> void:
	if deroulement == null:
		return
	if not encore_la():
		noter("script de l'étape %s (%s) : il s'en va" % [id_etape, id_quete])
		_a_la_fin()
		queue_free()
		return
	var carte := get_tree().current_scene
	if carte != _carte and carte != null and heros() != null:
		_carte = carte
		_poser(carte)
	if carte == null or not sur_la_carte():
		return
	_dire_la_suite(delta)
	_vivre(delta)


# --- À redéfinir --------------------------------------------------------------

func _au_debut() -> void:
	pass


## La carte vient de s'ouvrir : y remettre ce que l'étape y montre.
func _poser(_la_carte: Node) -> void:
	pass


func _vivre(_delta: float) -> void:
	pass


## Une ligne du journal de partie.
func _sur_ligne(_texte: String) -> void:
	pass


func _a_la_fin() -> void:
	pass


# --- À appeler ----------------------------------------------------------------

## Son étape, ou une de « vit_aussi_pendant », est encore celle de l'histoire.
func encore_la() -> bool:
	if str(deroulement.quete_en_cours().get("id", "")) != id_quete:
		return false
	var en_cours := str(deroulement.etape_en_cours().get("id", ""))
	return en_cours == id_etape or en_cours in etape.get("vit_aussi_pendant", [])


## Son étape à elle est en cours (pas une de celles d'après).
func a_son_tour() -> bool:
	return encore_la() and str(deroulement.etape_en_cours().get("id", "")) == id_etape


## L'étape est faite : une ligne « passage », puis l'histoire avance.
func finir(passage := "") -> void:
	if _fini or not a_son_tour():
		return
	_fini = true
	if passage != "":
		noter("passage : %s" % passage)
	deroulement.finir_etape(id_etape)


## La mémoire du monde, selon ce qui est déjà su : [{"si": {...}, "memoire": {...}}].
func appliquer_si(regles: Array) -> void:
	for regle: Dictionary in regles:
		if deroulement._verifie(regle.get("si", {})):
			deroulement.memoire().appliquer(regle.get("memoire", {}))
			noter("mémoire du monde : %s" % JSON.stringify(regle.get("memoire", {})))


func noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)


## Dire des phrases, comme le fait l'histoire (journal, sous-titre, mémoire « si »).
func dire(phrases: Array) -> void:
	deroulement._dire(phrases)


## Dire ces phrases une à une, chacune « apres_s » secondes après la précédente.
## Celles dont « si » ne tient pas (mémoire du monde) sont laissées de côté, leur attente aussi.
func lancer_la_suite(phrases: Array) -> void:
	_suite = phrases.filter(func(p: Dictionary) -> bool: return deroulement._verifie(p.get("si", {})))
	_avant_suivante = float(_suite[0].get("apres_s", 0.0)) if not _suite.is_empty() else 0.0


func suite_finie() -> bool:
	return _suite.is_empty()


## La suite attend (le héros est parti) : elle reprendra où elle en était.
var suite_en_pause := false


func _dire_la_suite(delta: float) -> void:
	if _suite.is_empty() or suite_en_pause:
		return
	_avant_suivante -= delta
	if _avant_suivante > 0.0:
		return
	var phrase: Dictionary = _suite.pop_front()
	dire([phrase])
	_sur_phrase_dite(phrase)
	if not _suite.is_empty():
		_avant_suivante = float(_suite[0].get("apres_s", 0.0))


func _sur_phrase_dite(_phrase: Dictionary) -> void:
	pass


func heros() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D


## Sur la carte d'essai même, pas dans un autre monde ni au grand siège.
func sur_la_carte() -> bool:
	var h := heros()
	if h == null or str(get_node("/root/Sauvegarde").carte) != CARTE:
		return false
	return not PassageMonde.de(h).ailleurs()


func lieu_vivant(nom: String) -> Node3D:
	return LieuVivant.trouver(get_tree(), nom)


## Distance à plat du héros à ce point ; INF sans héros.
func distance_a(point: Vector3) -> float:
	var h := heros()
	if h == null:
		return INF
	return Vector2(h.global_position.x - point.x, h.global_position.z - point.z).length()


## La hauteur du sol à cette place de la carte (0 si rien dessous).
func sol(x: float, z: float) -> float:
	var carte := get_tree().current_scene as Node3D
	if carte == null:
		return 0.0
	var y: Variant = PlaceDeCombat.terrain(carte, Vector3(x, HAUT, z))
	return 0.0 if y == null else float(y)


static func vecteur(tableau: Variant, defaut := Vector3.ZERO) -> Vector3:
	if tableau is Array and tableau.size() >= 3:
		return Vector3(float(tableau[0]), float(tableau[1]), float(tableau[2]))
	if tableau is Array and tableau.size() == 2:
		return Vector3(float(tableau[0]), 0.0, float(tableau[1]))
	return defaut
