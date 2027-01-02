extends Node
## =============================================================================
## journal_des_coups.gd — Ce que le héros encaisse, au journal de la partie
## =============================================================================
## Posé sur les vagues par une carte qui le veut (mines/manches.gd). N'écrit que dans
## le journal, comme journal_objets.gd, pour régler les combats avec de vrais chiffres. Rien
## à chaque image : une ligne par coup qui blesse, une quand la porte cède.
##   [partie] 14:16:34 coup reçu : Troll, 880, vie 220 sur 1100, manche 3
##   [partie] 14:16:52 porte : elle cède après 41 s, manche 3

const INCONNU := "origine inconnue"

var _heros: Node3D
var _vagues: Node


func _init(heros: Node3D, vagues: Node) -> void:
	name = "JournalDesCoups"
	_heros = heros
	_vagues = vagues


func _ready() -> void:
	_heros.get_node("StatsVitales").blesse.connect(_sur_blesse)
	var herse := _vagues.get_node_or_null("Herse")
	if herse != null:
		herse.cassee.connect(_sur_porte_cassee)


func _sur_blesse(perdu: int) -> void:
	var qui: String = _heros.get_node("CombatJoueur").derniere_attaque
	var stats: Node = _heros.get_node("StatsVitales")
	_ecrire("coup reçu : %s, %d, vie %d sur %d" % [qui if qui != "" else INCONNU, perdu, stats.pv_courants, stats.pv_max])


func _sur_porte_cassee() -> void:
	_ecrire("porte : elle cède après %d s" % roundi(_vagues.depuis_l_alerte()))


func _ecrire(quoi: String) -> void:
	print("[partie] %s %s%s" % [Time.get_time_string_from_system(), quoi,
		", manche %d" % _vagues.numero if _vagues.en_cours() else ""])
