extends "res://scripts/main.gd"
## =============================================================================
## carte_monde.gd — Une carte faite avec les données d'un monde
## =============================================================================
## Racine de scenes/mondes/<nom>.tscn, qui hérite de la carte d'essai : systèmes,
## réglages, forteresse et essais viennent d'elle, sans copie. Avant que rien ne
## démarre, on change ce qui est sous leurs pieds :
##   - l'ancien terrain, ses arbres et ses ennemis partent, avec « retirer » ;
##   - le terrain, les arbres et les lieux du monde arrivent ;
##   - « deplacer » (monde.json) emmène chaque nœud de l'essai avec son groupe de
##     lieux.json : { "Essais/IlesVolantes": "lac" }.

const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const DecorMonde := preload("res://scripts/monde/decor_monde.gd")
const PoserLieux := preload("res://scripts/monde/poser_lieux.gd")
const Monde := preload("res://scripts/monde/monde.gd")
## Le terrain de la carte d'essai et ce qui l'entoure ; ce qui n'y est pas (encore) ne gêne pas.
const ANCIEN := ["Terrain", "Decors", "DecorsForest", "ForestFar", "DecorsCollines", "Essais/Rochers",
	"Essais/Muraille"]


func _enter_tree() -> void:
	Monde.ouvert = carte
	super()
	var debut := Time.get_ticks_msec()
	var fiche := Monde.reglages(carte)
	for chemin: String in ANCIEN + fiche.get("retirer", []):
		if has_node(chemin):
			get_node(chemin).free()
	for ennemi in $Ennemis.get_children():
		ennemi.free()  # ceux du monde sont dans son postes_ennemis.json
	var terrain := TerrainMonde.construire(self, carte)
	# En tête, comme l'ancien terrain : ce qui l'habille le lit en entrant dans la carte.
	move_child(terrain, 0)
	move_child(DecorMonde.semer(self, carte), 1)
	PoserLieux.poser(self, carte)
	var deplacements: Dictionary = fiche.get("deplacer", {})
	for chemin: String in deplacements:
		if has_node(chemin):
			_deplacer(get_node(chemin), Monde.lieu(carte, deplacements[chemin]))
	for fiche_depart: Dictionary in Monde.lieux(carte):
		if fiche_depart["genre"] == "depart":
			_tourner_le_heros(fiche_depart.get("cap_deg", 180.0))
	get_node("/root/Debug").noter("monde", "%s : terrain en %d ms, monde en %d ms, %d lieux" % [
		carte, terrain.duree_ms, Time.get_ticks_msec() - debut, Monde.lieux(carte).size()])


func _exit_tree() -> void:
	super()
	Monde.ouvert = ""


func _deplacer(noeud: Node3D, groupe: Dictionary) -> void:
	noeud.position += Monde.ecart_du_groupe(carte, groupe)
	# Un trajet écrit en coordonnées de la carte (boss.gd) ne suit pas son nœud.
	for element: Node in [noeud] + noeud.find_children("*", "", true, false):
		if "circuit" in element and element.circuit is PackedVector3Array:
			var trajet: PackedVector3Array = element.circuit
			for i in trajet.size():
				trajet[i] = Monde.ici(trajet[i])
				trajet[i].y = Monde.hauteur(carte, trajet[i].x, trajet[i].z)
			element.circuit = trajet


# Le premier regard du joueur. Comme pour tout lieu, un cap de 0 regarde vers le sud ; la
# caméra et le héros de la carte d'essai regardent vers le nord. Le corps, lui, ne tourne jamais.
func _tourner_le_heros(cap_deg: float) -> void:
	for chemin in ["Player/CameraPivot", "Player/Knight"]:
		get_node(chemin).rotation.y += deg_to_rad(cap_deg - 180.0)


## Ce que main.gd pose après coup avec des places de la carte d'essai (les coffres).
func _ajouter_au_decor(ajout: Node3D) -> void:
	for element: Node3D in ajout.get_children():
		element.position = Monde.ici(element.position)
	super(ajout)
