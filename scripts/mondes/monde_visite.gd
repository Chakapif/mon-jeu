extends Node3D
## =============================================================================
## monde_visite.gd — Ce qu'ont en commun les mondes atteints par un portail
## =============================================================================
## Un monde hérite de ce script, donne son nom et ajoute sa règle :
##
##     extends "res://scripts/mondes/monde_visite.gd"
##     func _init() -> void: nom = "gnipa"
##
## Ses données sont au format commun (data/mondes/LISEZMOI.md). monde.json a en plus :
## « message », dit à l'arrivée ; « zone_des_chemins », où marchent les ennemis (coin
## x, y, z puis largeur, hauteur, longueur) ; « ennemis » ; « boss ».
## passage_monde.gd appelle entrer(), sortir() et retour_permis().
##
## Le combat du boss est un script à part, nommé par « boss » : installer(monde, anneau,
## place, pierres) à l'arrivée, sortir(heros) au départ. Il appelle retenir() quand il
## commence et liberer() quand il est gagné : entre les deux, le portail de retour est
## éteint. Vide : personne n'attend.

const Monde := preload("res://scripts/monde/monde.gd")
const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Chemins := preload("res://scripts/mondes/chemins_du_monde.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")

var nom := ""
## Les lieux de lieux.json qui sont aussi un nœud de la scène : identifiant -> chemin.
var reperes := {"arrivee": "Arrivee", "retour": "Retour"}
var terrain: TerrainMonde
var navigation: Node
var ennemis: Array = []
var chutes := 0               # combien de fois le héros est tombé dans le combat, depuis qu'il est entré
var combat: Node = null       # celui du boss, s'il y en a un

var _donnees: Dictionary
var _heros: CharacterBody3D
var _retient := false
var _sur := Vector3.INF       # dernier endroit solide du héros
var _groupes := {}            # groupe d'ennemis -> combien restent


## À appeler au début de _ready : le sol, et les repères posés dessus.
func batir_le_sol() -> void:
	_donnees = Monde.reglages(nom)
	terrain = TerrainMonde.construire(self, nom)
	for id: String in reperes:
		var lieu := Monde.lieu(nom, id)
		var repere := get_node(reperes[id]) as Node3D
		repere.position = Vector3(lieu["x"], terrain.hauteur(lieu["x"], lieu["z"]) + float(lieu.get("y", 0.0)), lieu["z"])
		repere.rotation_degrees.y = lieu.get("cap_deg", 0.0)


## À appeler à la fin de _ready, quand tout ce qui bloque est posé.
func tracer_les_chemins() -> void:
	var zone: Array = _donnees["zone_des_chemins"]
	navigation = Chemins.new(self, AABB(Vector3(zone[0], zone[1], zone[2]), Vector3(zone[3], zone[4], zone[5])))
	add_child(navigation)


# --- Ce que passage_monde.gd appelle --------------------------------------------

func entrer(heros: CharacterBody3D) -> void:
	_heros = heros
	_sur = heros.global_position
	_faire_naitre_les_ennemis()
	_accueillir_le_boss()
	heros.get_node("Ciblage").message(str(_donnees["message"]), 7.0)


func sortir(qui: CharacterBody3D) -> void:
	_heros = null
	if combat != null:
		combat.sortir(qui)


func retour_permis() -> bool:
	return not _retient


# --- Pour le combat du boss -----------------------------------------------------

## Sauf si le héros y est déjà tombé (heros_tombe) : il n'est plus retenu.
func retenir() -> void:
	_retient = not peut_repartir()


## Le héros est à bout dans le combat, qui recommence : le portail du retour se rouvre. Une
## faute ou un combat trop dur ne le retient jamais ; il repart, et revient quand il veut.
func heros_tombe() -> void:
	chutes += 1
	if chutes != int(Catalogue.reglage("monde_retour_apres_chutes")):
		return
	liberer()
	noter("le portail du retour se rouvre : le héros est tombé %d fois, il peut repartir et revenir" % chutes)
	if _heros != null and _heros.has_node("Ciblage"):
		_heros.get_node("Ciblage").message("Le portail du retour s'est rouvert.", 6.0)


## Vrai une fois le héros tombé (reglages.json, « monde_retour_apres_chutes »).
func peut_repartir() -> bool:
	return chutes >= int(Catalogue.reglage("monde_retour_apres_chutes"))


func liberer() -> void:
	_retient = false


## Ce que le monde donne au combat : l'anneau, la place du boss, les pierres.
func arene() -> Array:
	return []


func _accueillir_le_boss() -> void:
	var chemin := str(_donnees.get("boss", ""))
	if chemin == "":
		return
	combat = load(chemin).new()
	add_child(combat)
	combat.callv("installer", [self] + arene())


# --- Le héros tombé dans un trou ------------------------------------------------

## Remis au dernier endroit solide. [param part] : ce que ça coûte de sa vie ; jamais au
## point d'en mourir. [param cause] : pour le journal.
func repecher(part: float, cause: String) -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	var perte := clampi(roundi(personnage.obtenir_pv_max() * part), 0, personnage.obtenir_pv() - 1)
	noter("le héros tombe dans %s : %d PV, remis au bord" % [cause, -perte])
	OutilsJoueur.poser(_heros, Transform3D(_heros.camera_rig.global_basis.orthonormalized(), _sur))
	if perte > 0:
		debug().annoncer_attaque("trou", cause)
		personnage.modifier_pv(-perte)


# --- Les ennemis ----------------------------------------------------------------

func _faire_naitre_les_ennemis() -> void:
	for fiche: Dictionary in _donnees["ennemis"]:
		var ennemi := _creer(fiche["id"])
		var x: float = fiche["x"]
		var z: float = fiche["z"]
		ennemi.position = Vector3(x, hauteur(x, z) + 0.1, z)
		add_child(ennemi)
		ennemi._navigation = navigation
		ennemi.renforcer(float(fiche["vie"]), float(fiche["force"]))
		ennemi.reapparition = 0.0
		ennemis.append(ennemi)
		var groupe: String = fiche["groupe"]
		_groupes[groupe] = int(_groupes.get(groupe, 0)) + 1
		ennemi.mort.connect(_sur_mort.bind(groupe))
		_ennemi_ne(ennemi)


## Pour un monde qui a ses propres ennemis.
func _creer(id: String) -> CharacterBody3D:
	return Apparition.creer(id)


## Là où l'on marche, à cet endroit du monde. Un monde qui a un pont y répond autrement.
func hauteur(x: float, z: float) -> float:
	return terrain.hauteur(x, z)


## Pour la règle du lieu.
func _ennemi_ne(_ennemi: CharacterBody3D) -> void:
	pass


func _sur_mort(groupe: String) -> void:
	_groupes[groupe] -= 1
	if _groupes[groupe] == 0:
		noter("le groupe « %s » est vaincu" % groupe)


# --- Le journal -----------------------------------------------------------------

func debug() -> Node:
	return get_node("/root/Debug")


func noter(texte: String) -> void:
	debug().noter(nom, texte)
