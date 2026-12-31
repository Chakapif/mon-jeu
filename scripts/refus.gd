extends RefCounted
## =============================================================================
## refus.gd — Un clic droit ou F qui ne fait rien dit pourquoi, près du héros
## =============================================================================
##     Refus.dire(self, "le mur", "il te faut 3 pierres, tu en as 0")
##     Refus.du_clic(objet)   # la raison de l'objet : raison_du_refus(), sinon « rien ne se passe »
## Une seule ligne, au-dessus de la tête du héros : la nouvelle remplace l'ancienne, et
## s'efface après « refus_duree_s » (reglages.json). Au journal (« refus ») : l'objet et
## la raison. Un objet qui a déjà parlé dans l'image n'est pas répété par butin_joueur.gd.
##
## Un objet du clic droit (touche_fouiller.gd) peut donner raison_du_refus() -> String :
## pourquoi son clic ne ferait rien maintenant, "" s'il ferait quelque chose.

const NOM := "LigneDeRefus"
const COULEUR := Color(1.0, 0.55, 0.45)
const RIEN := "rien ne se passe ici pour l'instant"


## Montre [param raison] près du héros et l'écrit au journal avec [param objet] (un nœud,
## ou son nom). [param en_detail] : ce que le journal écrit à sa place (« trop loin, à
## 4.1 m (3.0 au plus) » quand l'écran dit « Trop loin »). Rien si la raison est vide.
static func dire(depuis: Node, objet: Variant, raison: String, en_detail := "") -> void:
	if raison == "" or depuis == null or not depuis.is_inside_tree():
		return
	var debug := depuis.get_node_or_null("/root/Debug")
	var ecrit := en_detail if en_detail != "" else raison
	if debug != null:
		debug.noter("refus", "%s : %s" % [_nom(debug, objet), ecrit.left(1).to_lower() + ecrit.substr(1)])
	var ligne := _ligne(depuis)
	if ligne == null:
		return
	ligne.text = raison.left(1).to_upper() + raison.substr(1)
	ligne.position.y = float(Catalogue.reglage("refus_hauteur_m"))
	ligne.font_size = int(Catalogue.reglage("refus_taille"))
	ligne.visible = true
	ligne.set_meta("image", Engine.get_process_frames())
	if ligne.has_meta("fin"):
		(ligne.get_meta("fin") as Tween).kill()
	var fin := ligne.create_tween()
	fin.tween_callback(ligne.hide).set_delay(float(Catalogue.reglage("refus_duree_s")))
	ligne.set_meta("fin", fin)


## Le clic (ou F) sur [param objet] n'a rien fait : sa raison, s'il ne l'a pas déjà dite.
static func du_clic(objet: Node) -> void:
	if not deja_dit(objet):
		dire(objet, objet, raison_de(objet))


## Pourquoi un clic sur [param objet] ne ferait rien : la sienne, celle de son parent
## (une porte et sa zone), ou [param sinon] : « rien ne se passe ici pour l'instant ».
static func raison_de(objet: Node, sinon := RIEN) -> String:
	for qui: Node in [objet, objet.get_parent()]:
		if qui != null and qui.has_method("raison_du_refus"):
			var raison := str(qui.raison_du_refus())
			if raison != "":
				return raison
	return sinon


## Ce que la ligne montre, "" si elle est cachée.
static func texte(depuis: Node) -> String:
	var ligne := _ligne(depuis, false)
	return ligne.text if ligne != null and ligne.visible else ""


## Vrai si une raison a déjà été dite dans cette image : un seul refus par clic.
static func deja_dit(depuis: Node) -> bool:
	var ligne := _ligne(depuis, false)
	return ligne != null and ligne.visible and int(ligne.get_meta("image", -1)) == Engine.get_process_frames()


static func _ligne(depuis: Node, creer := true) -> Label3D:
	if depuis == null or not depuis.is_inside_tree():
		return null
	var heros := depuis.get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null:
		return null
	var ligne := heros.get_node_or_null(NOM) as Label3D
	if ligne == null and creer:
		ligne = Label3D.new()
		ligne.name = NOM
		ligne.pixel_size = 0.001
		ligne.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ligne.no_depth_test = true
		ligne.fixed_size = true
		ligne.outline_size = 10
		ligne.modulate = COULEUR
		ligne.visible = false
		heros.add_child(ligne)
	return ligne


static func _nom(debug: Node, objet: Variant) -> String:
	if objet is Node3D and (objet as Node3D).is_inside_tree():
		return debug.id_et_lieu(objet)
	return str(objet.name) if objet is Node else str(objet)
