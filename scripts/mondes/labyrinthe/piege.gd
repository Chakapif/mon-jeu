extends Node3D
## =============================================================================
## piege.gd — Un piège du labyrinthe : ce que les cinq ont en commun
## =============================================================================
## Un piège est une ligne de « sortes » (data/mondes/labyrinthe/pieges.json) plus une scène,
## dont le script hérite de celui-ci et dit seulement à quoi ressemble son mécanisme
## (_batir), ce qui change quand on l'arme (_armer) et ce qui part (_partir). pieges.gd les
## pose pendant la chasse de Talos (chasse.gd).
##
##   à armer   le mât porte un disque de bronze nu. Au mécanisme, clic droit : un geste de
##             deux secondes, à la main, qu'un coup reçu interrompt.
##   armé      le disque luit, turquoise, et le cadre de la dalle aussi : c'est elle qui
##             déclenche, sous un pied de Talos comme sous le héros.
##   parti     ce qui part est en route.
##   usé       le mât est brisé, la dalle enfoncée : il ne sert qu'une fois.
##
## Le piège s'oriente le long de son couloir : +z va du mécanisme vers la dalle. Tant qu'il
## n'a pas servi, les murs de ses cases ne bougent plus (« cases »).
## Au journal, « [piege] … » : dévoilé, armé, parti sous qui, ce qu'il a pris, usé.

signal arme
signal parti(sous: String)
signal use(a_pris_talos: bool)

enum Etat { A_ARMER, ARME, PARTI, USE }

const Geste := preload("res://scripts/mondes/labyrinthe/geste_de_piege.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const JOURNAL := "piege"

var etat := Etat.A_ARMER
var sorte := ""
var fiche: Dictionary
var commun: Dictionary
## Les cases dont les murs ne bougent pas tant qu'il n'a pas servi.
var cases: Array[int] = []
## Les cases où il est posé, même usé.
var place: Array[int] = []
## Sous qui il est parti : « Talos », « le héros », ou rien encore.
var parti_sous := ""
var combat: Node
var monde: Node3D
var geste: Geste
## Depuis quand il est usé, en secondes.
var use_depuis := 0.0
var a_pris_talos := false

var _metal: StandardMaterial3D
var _cadre: StandardMaterial3D
var _pierre: StandardMaterial3D
var _mat: MeshInstance3D
var _disque: MeshInstance3D
var _lampe: OmniLight3D
var _dalle: MeshInstance3D


## [param au_fond] et [param a_la_dalle] : le milieu de la case du mécanisme et de celle de la
## dalle, au sol, dans le repère du monde.
func poser(le_monde: Node3D, le_combat: Node, la_sorte: String, tout: Dictionary, au_fond: Vector3, a_la_dalle: Vector3, ses_cases: Array[int]) -> void:
	monde = le_monde
	combat = le_combat
	sorte = la_sorte
	commun = tout
	fiche = tout["sortes"][la_sorte]
	cases = ses_cases
	place = ses_cases.duplicate()
	name = "Piege"
	monde.add_child(self, true)
	var sens := (a_la_dalle - au_fond) * Vector3(1, 0, 1)
	transform = Transform3D(Basis.looking_at(-sens.normalized(), Vector3.UP), au_fond)
	$Dalle.position = Vector3(0.0, a_la_dalle.y - au_fond.y, sens.length())
	$Mecanisme.position = Vector3.ZERO
	$Signe.position = Vector3(3.0, 0.0, 1.6)
	_dresser_le_signe()
	_poser_la_dalle()
	_batir()
	geste = Geste.new(nom(), str(fiche["action"]), float(commun["geste_s"]), float(commun["portee_m"]), Vector3(2.4, 2.2, 2.4))
	geste.piege = self
	$Mecanisme.add_child(geste)
	geste.position = _ou_est_le_geste()
	geste.fait.connect(_sur_geste_fait)
	_montrer()
	_noter("%s se dévoile en %s, à armer" % [nom(), _lieu()])


func nom() -> String:
	return str(fiche["nom"])


func texte(cle: String) -> String:
	return str(commun["textes"][cle])


## Neuf : il peut encore servir.
func neuf() -> bool:
	return etat == Etat.A_ARMER or etat == Etat.ARME


## Pourquoi un clic de plus sur le mécanisme ne fait rien (refus.gd).
func raison_du_refus() -> String:
	return texte({Etat.ARME: "deja_arme", Etat.PARTI: "parti", Etat.USE: "use"}.get(etat, "use"))


## Le sens du couloir, du mécanisme vers la dalle, dans le monde.
func sens() -> Vector3:
	return global_basis.z.normalized()


## Vrai si ce point du monde est sur la dalle, à [param marge] m près.
func sur_la_dalle(point: Vector3, marge := 0.0) -> bool:
	var ici: Vector3 = $Dalle.to_local(point)
	var taille: Array = commun["dalle"]["taille"]
	return absf(ici.x) <= float(taille[0]) / 2.0 + marge and absf(ici.z) <= float(taille[1]) / 2.0 + marge and absf(ici.y) < 1.5


## Rentre sous terre : un piège usé qui laisse la place, ou la fin du combat.
func retirer() -> void:
	if is_inside_tree():
		Poussiere.souffler(monde, position + Vector3.UP * 0.5, Vector3(2.5, 0.4, 2.5), 14, 2.0)
	queue_free()


# --- Ce que chaque sorte de piège dit ---------------------------------------------------

## Son mécanisme, à bâtir sous $Mecanisme.
func _batir() -> void:
	pass


## Où se fait le geste, dans le repère du mécanisme.
func _ou_est_le_geste() -> Vector3:
	return Vector3.ZERO


## Le geste est fait : ce qui change dans son mécanisme.
func _armer() -> void:
	pass


## La dalle s'enfonce sous [param sous] (« Talos » ou « le héros ») : ce qui part. Le piège
## appelle prendre_talos() s'il l'atteint, puis finir().
func _partir(_sous: String) -> void:
	finir()


# --- Armer, partir, s'user -------------------------------------------------------------

func _sur_geste_fait() -> void:
	if etat != Etat.A_ARMER:
		return
	etat = Etat.ARME
	_armer()
	_montrer()
	_sonner("rune_allumee")
	_noter("%s est armé en %s : la dalle partira sous Talos comme sous le héros" % [nom(), _lieu()])
	arme.emit()


func _physics_process(delta: float) -> void:
	if etat == Etat.USE:
		use_depuis += delta
	if etat != Etat.ARME:
		return
	for pied: Vector3 in combat.pieds_poses():
		if sur_la_dalle(pied, 0.6):
			_declencher("Talos")
			return
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		if sur_la_dalle(heros.global_position) and (not heros is CharacterBody3D or heros.is_on_floor()):
			_declencher("le héros")
			return


func _declencher(sous: String) -> void:
	etat = Etat.PARTI
	parti_sous = sous
	_dalle.position.y -= float(commun["dalle"]["haut_m"]) + 0.06
	_sonner("pierre_fendille")
	_noter("%s part sous %s, en %s" % [nom(), sous, _lieu()])
	parti.emit(sous)
	_partir(sous)


## Ce qui est parti a atteint Talos : il tombe à genoux. Faux s'il ne pouvait pas tomber.
func prendre_talos() -> bool:
	if a_pris_talos or not combat.mettre_a_genoux(nom()):
		return false
	a_pris_talos = true
	_noter("%s a pris Talos" % nom())
	return true


## Il a servi : le mât se brise, ses cases retrouvent des murs qui bougent.
func finir() -> void:
	if etat == Etat.USE:
		return
	etat = Etat.USE
	cases = []
	_montrer()
	Poussiere.souffler(self, $Signe.position + Vector3.UP * float(commun["signe"]["brise_m"]), Vector3(0.6, 1.0, 0.6), 10, 1.6)
	_sonner("rune_eteinte")
	_noter("%s est usé%s" % [nom(), "" if a_pris_talos else ", sans avoir pris Talos"])
	use.emit(a_pris_talos)


# --- Ce qui se lit de loin, et au sol ------------------------------------------------------

func _dresser_le_signe() -> void:
	var signe: Dictionary = commun["signe"]
	_metal = StandardMaterial3D.new()
	_metal.metallic = 0.8
	_metal.roughness = 0.4
	_metal.emission_enabled = true
	_mat = MeshInstance3D.new()
	_mat.mesh = CylinderMesh.new()
	_mat.material_override = _metal
	$Signe.add_child(_mat)
	_disque = MeshInstance3D.new()
	var rond := CylinderMesh.new()
	rond.top_radius = float(signe["disque_m"]) / 2.0
	rond.bottom_radius = rond.top_radius
	rond.height = 0.22
	_disque.mesh = rond
	_disque.rotation.x = PI / 2.0  # ses deux faces regardent le long du couloir
	_disque.position.y = float(signe["haut_m"]) + rond.top_radius * 0.7
	_disque.material_override = _metal
	$Signe.add_child(_disque)
	_lampe = OmniLight3D.new()
	_lampe.light_color = _couleur(signe["arme"])
	_lampe.omni_range = float(signe["lampe_m"])
	_lampe.shadow_enabled = false
	_lampe.position.y = float(signe["haut_m"]) - 1.0
	$Signe.add_child(_lampe)


func _poser_la_dalle() -> void:
	var dalle: Dictionary = commun["dalle"]
	var taille := Vector2(dalle["taille"][0], dalle["taille"][1])
	var haut := float(dalle["haut_m"])
	_pierre = StandardMaterial3D.new()
	_pierre.roughness = 0.9
	_dalle = MeshInstance3D.new()
	var plaque := BoxMesh.new()
	plaque.size = Vector3(taille.x, haut, taille.y)
	_dalle.mesh = plaque
	_dalle.position.y = haut / 2.0
	_dalle.material_override = _pierre
	$Dalle.add_child(_dalle)
	_cadre = StandardMaterial3D.new()
	_cadre.metallic = 0.8
	_cadre.roughness = 0.4
	_cadre.emission_enabled = true
	var bord := float(dalle["cadre_m"])
	for cote: Array in [[Vector3(0, 0, taille.y / 2.0), Vector3(taille.x + bord, haut + 0.06, bord)], [Vector3(0, 0, -taille.y / 2.0), Vector3(taille.x + bord, haut + 0.06, bord)],
			[Vector3(taille.x / 2.0, 0, 0), Vector3(bord, haut + 0.06, taille.y + bord)], [Vector3(-taille.x / 2.0, 0, 0), Vector3(bord, haut + 0.06, taille.y + bord)]]:
		var barre := MeshInstance3D.new()
		var boite := BoxMesh.new()
		boite.size = cote[1]
		barre.mesh = boite
		barre.position = cote[0] + Vector3.UP * (haut + 0.06) / 2.0
		barre.material_override = _cadre
		_dalle.add_child(barre)
		barre.position.y -= haut / 2.0


# Les trois états, d'un coup d'œil : bronze nu, turquoise qui luit, mât brisé.
func _montrer() -> void:
	var signe: Dictionary = commun["signe"]
	var luit := etat == Etat.ARME or etat == Etat.PARTI
	var debout := etat != Etat.USE
	var teinte := _couleur(signe["bronze"] if debout else signe["use"])
	_metal.albedo_color = teinte
	_metal.emission = _couleur(signe["arme"]) * float(signe["eclat"]) if luit else Color.BLACK
	_cadre.albedo_color = teinte
	_cadre.emission = _metal.emission
	_pierre.albedo_color = _couleur(commun["dalle"]["pierre"]) * (1.0 if debout else 0.45)
	_lampe.light_energy = 2.2 if luit else 0.0
	_disque.visible = debout
	var haut := float(signe["haut_m"] if debout else signe["brise_m"])
	var fut := _mat.mesh as CylinderMesh
	fut.top_radius = 0.16 if debout else 0.2
	fut.bottom_radius = 0.24
	fut.height = haut
	_mat.position.y = haut / 2.0
	_mat.rotation.z = 0.0 if debout else deg_to_rad(9.0)


static func _couleur(c: Array) -> Color:
	return Color(c[0], c[1], c[2])


func _lieu() -> String:
	return "(%.0f, %.0f)" % [position.x, position.z]


func _sonner(son: String) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(son, global_position)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter(JOURNAL, message)
