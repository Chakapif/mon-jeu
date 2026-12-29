extends SceneTree
## Test automatique : ce que le héros et ce qui l'entoure ne calculent plus sans raison. Rien
## ne doit changer à l'écran ni dans les règles. Se lance avec :
##   godot --headless --fixed-fps 60 -s res://scripts/test_heros_leger.gd

const Geant := preload("res://scripts/geant_transparent.gd")
const PLACES := 40000

var echecs := 0


class Debout extends Node3D:
	var donnees := {"taille_m": 6.0}


class Long extends Node3D:
	func axe_visee() -> PackedVector3Array:
		var dos := global_position + Vector3.UP * 2.0
		return PackedVector3Array([dos - global_basis.z * 3.0, dos + global_basis.z * 4.0])


func _initialize() -> void:
	_go()


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	if not condition:
		echecs += 1


func _go() -> void:
	await process_frame
	seed(7)
	_le_geant("debout", Debout.new())
	_le_geant("allongé", Long.new())
	_la_mana()
	print("TOUT EST OK" if echecs == 0 else "%d ECHEC(S)" % echecs)
	quit(mini(echecs, 1))


# Écarté d'avance, il ne cachait vraiment rien ; et on en écarte assez pour que ça serve.
func _le_geant(nom: String, corps: Node3D) -> void:
	root.add_child(corps)
	var vue := Geant.new()
	corps.add_child(vue)
	vue.set_process(false)
	var ecartes := 0
	var oublies := 0
	var caches := 0
	for i in PLACES:
		corps.global_position = Vector3(randf_range(-40.0, 40.0), randf_range(-3.0, 3.0), randf_range(-40.0, 40.0))
		corps.rotation.y = randf() * TAU
		var heros := Vector3(0.0, randf_range(-2.0, 2.0), 0.0)
		var oeil := heros + Vector3(randf_range(-9.0, 9.0), randf_range(0.0, 7.0), randf_range(-9.0, 9.0))
		var cache := Geant.POINTS.any(func(h: float) -> bool: return vue._devant(oeil, heros + Vector3.UP * h))
		var loin: bool = vue._trop_loin(oeil, heros)
		ecartes += int(loin)
		caches += int(cache)
		oublies += int(loin and cache)
	_verifier(caches > 100 and oublies == 0, "géant %s : devant le héros %d fois, jamais oublié (%d)" % [nom, caches, oublies])
	_verifier(ecartes > PLACES / 2, "géant %s : le plus souvent écarté d'un seul calcul (%d %%)" % [nom, ecartes * 100 / PLACES])
	corps.free()


# La mana revient comme avant : le compte des deux vitesses, ajouté à chaque pas.
func _la_mana() -> void:
	var regen: Node = load("res://scripts/regeneration.gd").new()
	regen.personnage = Personnage.depuis_classe("Essai", Personnage.CLASSE_PAR_DEFAUT)
	regen.personnage.definir_mana(1)
	var attendue := 0.0
	var calme := 0.0
	var ecart := 0.0
	regen.signaler_combat()
	for i in 600:
		var hors := maxf(calme + 1.0 / 60.0 - maxf(calme, regen.DELAI_SANS_COMBAT), 0.0)
		attendue += hors * regen._vitesse_mana("") + (1.0 / 60.0 - hors) * regen._vitesse_mana("_en_combat")
		calme += 1.0 / 60.0
		regen.avancer_temps(1.0 / 60.0)
		ecart = maxf(ecart, absf(attendue - (regen._cumul_mana + regen.personnage.obtenir_mana() - 1)))
	_verifier(attendue > 2.0 and ecart < 0.001, "dix secondes, en combat puis au calme : même mana qu'avant (%.2f points, écart %.4f)" % [attendue, ecart])
	regen.free()
