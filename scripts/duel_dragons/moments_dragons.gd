extends Node
## =============================================================================
## moments_dragons.gd — Les moments de Cethiel, dans un seul long combat
## =============================================================================
## Un moment est une part de sa vie. Il dit quelles attaques elle a, ce que fait Vorndrak,
## et surtout ce qui ouvre sa roche : c'est ce que le joueur doit faire. Aucun ne revient.
## Rien ne s'écrit à l'écran : à chaque passage elle se dresse et rugit, Vorndrak ferme au
## même instant, et une fente de braise de plus reste ouverte dans son dos.
## Réglages : « moments » de duel_dragons.json, dans l'ordre.
##
##   moments.fiche()          le moment en cours
##   moments.garder(liste)    les attaques de la liste permises en ce moment
##   moments.ouvre("mur")     cet événement ouvre-t-il sa roche en ce moment ?

signal passe(rang: int, nom: String)

const FEU := preload("res://scenes/effets/feu.tscn")

var duel: Node                # duel_dragons.gd
var rang := 0
var tirage := RandomNumberGenerator.new()  ## deux parties ne se ressemblent pas
var _fentes: Array[Node3D] = []
var _seule := {}


func _ready() -> void:
	name = "Moments"
	tirage.randomize()


func tous() -> Array:
	return permis(duel.reglages["moments"])


## Un moment qui dépend d'un système éteint n'existe pas : le suivant prend sa part de vie.
static func permis(liste: Array) -> Array:
	return liste.filter(func(moment: Dictionary) -> bool:
		return not moment.has("systeme") or Catalogue.systeme_actif(moment["systeme"]))


## Le moment où elle en est, même seule.
func en_cours() -> Dictionary:
	return tous()[rang]


## Vorndrak retiré ou mort, elle est seule : ce qu'elle fait de pire, celui de la fin, où rien ne
## demande Vorndrak pour ouvrir sa roche. Les seuils de vie ne changent pas.
func fiche() -> Dictionary:
	if not duel.seule():
		return tous()[rang]
	if _seule.is_empty() or _seule["jusqu_a"] != tous()[rang]["jusqu_a"]:
		_seule = tous().back().merged({"jusqu_a": tous()[rang]["jusqu_a"], "pique": false}, true)
	return _seule


## Part de sa vie au début du moment [param lequel] (0 : le premier).
func debut(lequel: int) -> float:
	return 1.0 if lequel <= 0 else float(tous()[lequel - 1]["jusqu_a"])


## Le combat commence ou reprend : le moment est celui de la vie qui lui reste.
func reprendre() -> void:
	rang = 0
	while rang < tous().size() - 1 and _part() <= float(fiche()["jusqu_a"]) + 0.0005:
		rang += 1
	_fendre()
	duel.noter("moment %d sur %d : %s" % [rang + 1, tous().size(), fiche()["nom"]])
	passe.emit(rang, fiche()["nom"])


func suivre() -> void:
	if rang >= tous().size() - 1 or _part() > float(fiche()["jusqu_a"]) + 0.0005:
		return
	rang += 1
	_fendre()
	duel.noter("moment %d sur %d : %s, vie de Cethiel %d %%" % [rang + 1, tous().size(), fiche()["nom"], roundi(_part() * 100.0)])
	passe.emit(rang, fiche()["nom"])
	duel.changer_de_moment()


## Un gros coup ne saute pas un moment : il s'arrête au seuil.
func retenir(degats: int) -> int:
	if rang >= tous().size() - 1:
		return degats
	var seuil := floori(float(fiche()["jusqu_a"]) * duel.cethiel.pv_max)
	return clampi(degats, 1, maxi(int(duel.cethiel.personnage.obtenir_pv()) - seuil, 1))


func _part() -> float:
	return float(duel.cethiel.personnage.obtenir_pv()) / maxf(duel.cethiel.pv_max, 1.0)


# --- Ce qu'il permet ------------------------------------------------------------

## Celles de [param voulues] que ce moment permet, dans l'ordre, les deux premières parfois
## échangées. Si aucune ne l'est, toutes celles du moment.
func garder(voulues: Array) -> Array:
	var permises: Array = fiche()["attaques"]
	var liste := voulues.filter(func(nom: String) -> bool: return nom in permises)
	if liste.is_empty():
		liste = permises.duplicate()
	if liste.size() > 1 and tirage.randf() < float(duel.reglages["choix"]["surprise"]):
		liste.push_back(liste.pop_front())
	return liste


## Un coup à deux de ce moment, au hasard parmi ceux que la distance et la place permettent
## ([param voulus]), jamais deux fois de suite le même s'il y en a un autre.
func coup_a_deux(voulus: Array, dernier: String) -> String:
	var permis: Array = fiche()["ensemble"]
	var liste := permis.filter(func(nom: String) -> bool: return nom in voulus)
	if liste.is_empty():
		liste = permis.duplicate()
	if liste.size() > 1:
		liste.erase(dernier)
	return liste[tirage.randi_range(0, liste.size() - 1)]


func ouvre(evenement: String) -> bool:
	return evenement in fiche()["ouvre"] or evenement in tous()[rang]["ouvre"] or evenement == "charge rageuse"


## Vorndrak plonge-t-il en ce moment ?
func pique() -> bool:
	return fiche()["pique"]


# --- Ce qu'on voit -----------------------------------------------------------------

# Une fente de braise par moment passé, le long de son dos : on lit où elle en est.
func _fendre() -> void:
	for fente in _fentes:
		if is_instance_valid(fente):
			fente.queue_free()
	_fentes.clear()
	for i in rang:
		var fente := Node3D.new()
		var lueur := OmniLight3D.new()
		lueur.light_color = Color(1.0, 0.4, 0.1)
		lueur.light_energy = 1.5
		lueur.omni_range = 5.0
		fente.add_child(lueur)
		fente.top_level = true
		add_child(fente)
		var effets: GDScript = duel.effets_dragons("plaie")
		if effets != null:
			effets.plaie(fente, "cethiel", Vector3.ZERO, 3600.0, 0.5)
		else:
			var feu := FEU.instantiate() as Node3D
			feu.scale = Vector3.ONE * 2.2
			fente.add_child(feu)
		_fentes.append(fente)


func _process(_delta: float) -> void:
	var la: bool = is_instance_valid(duel.cethiel) and duel.cethiel.est_vivant() and duel.mene_cethiel()
	var hauteurs: Array = duel.reglages["fentes_part"]
	for i in _fentes.size():
		_fentes[i].visible = la
		if la:
			var boss: Node3D = duel.cethiel
			var cote := 0.45 if i % 2 == 0 else -0.45
			_fentes[i].global_position = boss.global_position + Vector3.UP * boss.hauteur_visee * float(hauteurs[mini(i, hauteurs.size() - 1)]) \
					+ boss.avant() * lerpf(boss.reglages["corps_arriere"], boss.reglages["corps_avant"], (i + 0.5) / tous().size()) \
					+ boss.avant().cross(Vector3.UP) * boss.rayon_corps * cote
