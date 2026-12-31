extends SceneTree
## =============================================================================
## test_lieux_poses.gd — Les lieux vivants dans la vraie carte d'essai
## =============================================================================
##   godot --headless --path . -s res://scripts/test_lieux_poses.gd
## Chacun est posé sur le sol, et « Y aller » (F2) mène devant lui, pas dessous ni dedans.

const Cartes := preload("res://scripts/cartes.gd")
const FICHES := "res://scripts/bdd/data/fiches_essais/%s.json"
## nœud sous Essais -> sa fiche
const POSES := {
	"RetourDuSorcier": "retour_du_sorcier",
	"CercleDesOrages": "cercle_des_orages",
	"EssaiGarm": "essai_garm",
	"DuellisteDuPont": "duelliste_pont",
}

var _echecs := 0
var _verifs := 0


func _initialize() -> void:
	create_timer(400.0).timeout.connect(quit.bind(1))  # jamais bloqué sans fin
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les lieux dans la carte d'essai ===")
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	for i in 30:
		await physics_frame
	for nom: String in POSES:
		var lieu: Node = current_scene.get_node_or_null("Essais/" + nom)
		_verifier(lieu != null, "%s est posé" % nom)
		var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHES % POSES[nom]))
		if lieu == null or not lieu.has_method("sol"):
			continue
		var la: Vector3
		var y: Variant
		if fiche.get("lieu") is Array:
			la = Vector3(fiche["lieu"][0], fiche["lieu"][1], fiche["lieu"][2])
			y = lieu.sol(la)
		else:  # « /lieu » : la place vient de ses propres réglages
			var ecart: Array = lieu.fiche["arrivee_m"]
			la = lieu.to_global(Vector3(ecart[0], 0.0, ecart[2]))
			y = lieu.sol(la)
			la.y = y if y != null else la.y
		_verifier(y != null and absf(la.y - y) < 0.6, "%s : « Y aller » mène sur le sol (fiche %.1f, sol %s)" % [nom, la.y, y])
		var chez_lui: Variant = lieu.sol(lieu.global_position)
		# Un pont est au-dessus du sol de ses rives.
		_verifier(chez_lui != null and chez_lui > lieu.global_position.y - 0.6 and chez_lui < lieu.global_position.y + 3.0, "%s : posé à %s, sol à %s" % [nom, lieu.global_position, chez_lui])
		var loin := Vector2(la.x - lieu.global_position.x, la.z - lieu.global_position.z).length()
		_verifier(loin > 5.0 and loin < 60.0, "%s : on arrive à %.0f m" % [nom, loin])
	print("=== %d vérifications, %d échec(s) ===" % [_verifs, _echecs])
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, quoi: String) -> void:
	_verifs += 1
	_echecs += 0 if ok else 1
	print("[OK] " if ok else "[ECHEC] ", quoi)
