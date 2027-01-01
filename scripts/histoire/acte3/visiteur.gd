extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## visiteur.gd — Quête 12 : Morvan dans la cour vide, puis ses portails
## =============================================================================
## Étape « visiteur » de 12_le_visiteur.json. Un vieil homme paraît devant le héros. Il
## parle quand on s'approche, puis attend. Pas de menu : rester sans rien faire, ou lui
## tourner le dos, c'est refuser ; la mémoire retient comment (« choix:visiteur » : « reste »
## ou « dos »). Il lève les bras, trois portails de pierre s'ouvrent derrière lui, il s'efface.
## Les portails sont à portails_de_morvan.gd : ils restent quand la scène s'en va.
## Réglages : « visiteur », data/essai/histoire/acte3/scenes.json.
## Au journal : paraît, parle, refus, portails, entrée dans un portail, portail sombre.

const Sorcier := preload("res://scripts/sorcier.gd")
const PortailsDeMorvan := preload("res://scripts/histoire/acte3/portails_de_morvan.gd")

enum Temps { PARAIT, PARLE, ATTEND, GESTE, PORTAILS, PARTI }

var morvan: Node3D
var portes: Node3D  # portails_de_morvan.gd, à côté de la scène : il reste quand elle s'en va
var temps := Temps.PARAIT
var refus := ""
var _depuis := 0.0


func _init() -> void:
	nom_scene = "visiteur"


func _debuter() -> void:
	noter("scène visiteur : il attend que le héros soit dans la cour de la carte d'essai")


# Il ne paraît que sur la carte d'essai, le héros dans la cour.
func _paraitre() -> bool:
	var corps := heros()
	if corps == null or carte() not in ["", "essai"]:
		return false
	var cour: Array = reglages.get("cour", [66.5, -8.0])
	var loin := Vector2(corps.global_position.x - float(cour[0]), corps.global_position.z - float(cour[1])).length()
	if loin > float(reglages.get("cour_m", 30.0)):
		return false
	var devant_lui := devant(float(reglages.get("devant_m", 9.0)))
	var trouve: Variant = place_a_pied(devant_lui, corps.global_position, 1.2, 2.5)
	var place: Vector3 = trouve if trouve != null else devant_lui
	morvan = Sorcier.creer("lac")
	morvan.name = "Morvan"
	add_child(morvan)
	morvan.global_position = place
	var voulu := float(reglages.get("taille_m", 2.1))
	var taille := float(morvan.get("taille")) if morvan.get("taille") != null else voulu
	morvan.scale = Vector3.ONE * (voulu / maxf(taille, 0.1))
	_tourner_vers(corps.global_position)
	noter("Morvan paraît dans la cour, %s, à %.0f m du héros%s" % [place.snappedf(0.1), corps.global_position.distance_to(place),
		"" if trouve != null else ", faute d'une place à pied devant lui"])
	_depuis = 0.0
	return true


func _tourner_vers(point: Vector3) -> void:
	var vers := point - morvan.global_position
	vers.y = 0.0
	if vers.length() > 0.1:
		morvan.rotation.y = atan2(vers.x, vers.z)


func _distance() -> float:
	var corps := heros()
	if corps == null or morvan == null:
		return 0.0
	return Vector2(corps.global_position.x - morvan.global_position.x, corps.global_position.z - morvan.global_position.z).length()


func _vivre(delta: float) -> void:
	_depuis += delta
	if morvan == null and not _paraitre():
		return
	match temps:
		Temps.PARAIT:
			if heros() != null:
				_tourner_vers(heros().global_position)
			if _distance() <= float(reglages.get("parle_m", 7.0)) or _depuis >= float(reglages.get("parle_au_plus_tard_s", 12.0)):
				dire(reglages.get("phrases", []), float(reglages.get("entre_phrases_s", 4.5)))
				noter("Morvan parle, héros à %.0f m" % _distance())
				_passer(Temps.PARLE)
		Temps.PARLE:
			if heros() != null:
				_tourner_vers(heros().global_position)
			if not encore_a_dire():
				_passer(Temps.ATTEND)
		Temps.ATTEND:
			if _distance() >= float(reglages.get("dos_m", 26.0)):
				_refuser("dos")
			elif _depuis >= float(reglages.get("attend_s", 25.0)):
				_refuser("reste")
		Temps.GESTE:
			if _depuis >= float(reglages.get("geste_s", 3.0)):
				_ouvrir_les_portails()
				_passer(Temps.PORTAILS)
		Temps.PORTAILS:
			if _depuis >= float(reglages.get("apres_portails_s", 4.0)) and not encore_a_dire():
				_s_effacer()
				_passer(Temps.PARTI)
		Temps.PARTI:
			if not est_finie() and not encore_a_dire() and _depuis >= float(reglages.get("disparait_s", 2.5)):
				noter("passage : portails")
				finir()


func _passer(suivant: Temps) -> void:
	temps = suivant
	_depuis = 0.0


func _refuser(comment: String) -> void:
	refus = comment
	var memoire = deroulement.memoire() if deroulement != null else null
	if memoire != null:
		memoire.noter("choix:visiteur", comment)
	noter("choix visiteur : %s (héros à %.0f m de Morvan)" % [comment, _distance()])
	dire(reglages.get(comment, []), float(reglages.get("entre_phrases_s", 4.5)))
	if morvan.has_method("tenir_le_geste"):
		morvan.tenir_le_geste()
	_passer(Temps.GESTE)


func _ouvrir_les_portails() -> void:
	var corps := heros()
	var dos := morvan.global_position - (corps.global_position if corps != null else morvan.global_position + Vector3.BACK)
	dos.y = 0.0
	dos = dos.normalized() if dos.length() > 0.1 else Vector3.FORWARD
	portes = PortailsDeMorvan.poser(get_parent(), deroulement, morvan.global_position, dos, Vector3.INF, true)
	dire(reglages.get("portails_ouverts", []), float(reglages.get("entre_phrases_s", 4.5)))


func _s_effacer() -> void:
	noter("Morvan s'efface entre ses portails")
	var fondu := create_tween()
	fondu.tween_property(morvan, "scale", morvan.scale * 0.05, float(reglages.get("disparait_s", 2.5)))
	fondu.tween_callback(morvan.hide)
	dire(reglages.get("parti", []), float(reglages.get("entre_phrases_s", 4.5)))
