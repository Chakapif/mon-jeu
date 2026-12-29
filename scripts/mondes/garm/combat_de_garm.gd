extends Node
## =============================================================================
## combat_de_garm.gd — Le combat de Garm, à poser dans n'importe quelle cour
## =============================================================================
##     var combat := CombatDeGarm.new()
##     monde.add_child(combat)
##     combat.installer(monde, anneau, boss, pierres)   deux repères, et les pierres levées
##     combat.sortir(heros)                             il quitte ce monde
##
## Ce qu'il demande : au monde, retenir() et liberer() (son portail de retour) ; à chaque
## pierre, un mètre de rayon et tomber(vers), qui la couche en 0,7 s dans cette direction.
## Il pose Garm au repère [param boss], tient sa barre de vie, la durée et le journal.

const GarmScene := preload("res://scenes/mondes/garm.tscn")
const BarreBoss := preload("res://scripts/barre_boss.gd")

var garm: CharacterBody3D
var barre: BarreBoss
var duree := 0.0
var comptes := {}

var _monde: Node3D
var _fini := false


func installer(monde: Node3D, anneau: Node3D, boss: Node3D, pierres: Array) -> void:
	_monde = monde
	garm = GarmScene.instantiate()
	monde.add_child(garm)
	garm.global_transform = boss.global_transform
	garm.reset_physics_interpolation()
	garm.enchainer(anneau.global_position, pierres)
	garm.fait.connect(_noter_le_fait)
	garm.vaincu.connect(_sur_victoire)
	garm.recouche.connect(_sur_abandon)
	garm.personnage.pv_change.connect(func(pv: int, _maximum: int) -> void: barre.actualiser(pv))
	barre = BarreBoss.new()
	add_child(barre)


func _physics_process(delta: float) -> void:
	if garm == null or not garm.en_combat():
		return
	if duree == 0.0:
		_monde.retenir()
		barre.definir(garm.personnage.obtenir_nom(), garm.pv_max)
		barre.actualiser(garm.personnage.obtenir_pv())
		barre.visible = true
		_noter("engagé")
	duree += delta


## Il repart : vaincu, mort, ou par la commande.
func sortir(_heros: Node3D) -> void:
	if duree > 0.0 and not _fini:
		_noter("perdu en %.0f s, il lui restait %d %% (%s)" % [duree, garm.vie_restante(), resume()])


func _noter_le_fait(quoi: String, coup: String) -> void:
	var nom := quoi if coup == "" or quoi in ["etrangle", "arrache", "phase"] else "%s %s" % [coup, quoi]
	comptes[nom] = comptes.get(nom, 0) + 1


func _sur_victoire() -> void:
	_fini = true
	barre.visible = false
	_noter("gagné en %.0f s (%s)" % [duree, resume()])
	_monde.liberer()


# Le héros s'est enfui trop loin : tout est à refaire, sauf les pierres tombées.
func _sur_abandon() -> void:
	_noter("il se recouche au bout de %.0f s : plus personne à sa portée (%s)" % [duree, resume()])
	barre.visible = false
	duree = 0.0
	comptes.clear()
	_monde.liberer()


## Tout ce qui s'est passé, compté.
func resume() -> String:
	var mots := PackedStringArray()
	for nom: String in comptes:
		mots.append("%s %d" % [nom, comptes[nom]])
	return ", ".join(mots)


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("garm", quoi)
