extends "res://scripts/test_dragons_a_leur_quete.gd"
## =============================================================================
## test_force_des_dragons.gd — Pendant l'histoire, leur force ne dépend pas du nombre de venues
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_force_des_dragons.gd
## La vie et les coups de Cethiel, de Vorndrak et des gardiens des îles, lus sur eux, au lac :
## 1. à leur première venue ; 2. repartis sans combat, puis rappelés ; 3. dans une partie d'avant cette
## règle, écrite en plein combat avec la force d'une deuxième venue ; 4. l'histoire finie, la première
## venue a la même force, la suivante est plus forte.
## Fabriqué : les quêtes d'avant sont passées par /histoire, le temps du monde est poussé à la main, et
## la partie 3 est réécrite sur le disque comme l'ancienne version la laissait. Code 1 si échec.

const AU_MOINS := 30


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	print("\n-- 1. La première venue --")
	await _neuve(13, "cethiel")
	await _venir(1)
	var premiere := await _mesurer()

	print("\n-- 2. Repartis sans combat, puis rappelés --")
	await _neuve(13, "cethiel")
	await _venir(1)
	var attendu := 0.0
	while attendu < 1500.0 and _horloge.etat("dragons") != Horloge.ATTENTE:
		_horloge.avancer(0.5)
		attendu += 0.5
		if int(attendu * 2.0) % 20 == 0:
			await _secondes(0.1)  # les îles montent sans lui : cela prend des images
	await _secondes(1.0)
	_verifier(_horloge.etat("dragons") == Horloge.ATTENTE, "personne au lac : ils repartent (%.0f s)" % attendu)
	await _venir(2)
	_pareils(await _mesurer(), premiere, "rappelés")

	print("\n-- 3. Une partie d'avant, fermée en plein combat --")
	await _quitter()
	_comme_avant(premiere)
	await _rouvrir()
	await _secondes(3.0)
	_verifier(_horloge.etat("dragons") == Horloge.LA and _horloge.rang("dragons") == 2, "rouverte : ils sont là, venue n° %d" % _horloge.rang("dragons"))
	var rouverte := await _mesurer()
	_pareils(rouverte, premiere, "rouverte")
	_verifier(absf(rouverte["part_de_vorndrak"] - 0.5) < 0.05, "Vorndrak était à la moitié de sa vie, il l'est toujours (%d %%)" % roundi(rouverte["part_de_vorndrak"] * 100.0))

	print("\n-- 4. L'histoire finie, dans une partie d'avant : deux venues déjà comptées --")
	await _neuve(13, "cethiel")
	_joueur.histoire.noter(FIN)
	_horloge.memoire["evenements"]["dragons"]["rang"] = 2
	_horloge.memoire["evenements"]["dragons"].erase("sans_force")
	await _quitter()
	await _rouvrir()
	await _secondes(1.0)
	await _venir(3)
	var apres := await _mesurer()
	_pareils(apres, premiere, "première venue d'après la fin")
	_evenement().arreter_la_venue()
	await _secondes(1.0)
	await _venir(4)
	var suivante := await _mesurer()
	for quoi: String in ["vie_de_cethiel", "vie_de_vorndrak", "vie_des_gardiens"]:
		_verifier(absf(_rapport(suivante, quoi, apres) - 2.0) < 0.02, "la suivante : %s x %.2f" % [quoi, _rapport(suivante, quoi, apres)])
	for quoi: String in ["coups_de_cethiel", "coups_de_vorndrak", "coups_des_gardiens"]:
		_verifier(absf(_rapport(suivante, quoi, apres) - 1.5) < 0.02, "la suivante : %s x %.2f" % [quoi, _rapport(suivante, quoi, apres)])

	_verifier(_nb >= AU_MOINS, "tout a été vérifié : %d sur %d au moins" % [_nb, AU_MOINS])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


# Appelés comme le fait l'histoire, le héros loin du lac : la scène ne part pas encore.
func _venir(rang: int) -> void:
	_placer(LOIN)
	Horloge.imposee = 1
	if _horloge.etat("dragons") == Horloge.ATTENTE:
		_horloge.memoire["repit_s"] = 0.0
		var refus: String = _horloge.appeler("dragons")
		_verifier(refus == "", "ils sont appelés%s" % (" (%s)" % refus if refus != "" else ""))
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 400.0)
	Horloge.imposee = -1
	await _secondes(1.0)
	_verifier(_horloge.etat("dragons") == Horloge.LA and _horloge.rang("dragons") == rang, "ils sont là, venue n° %d" % _horloge.rang("dragons"))


# Au bord du lac, la scène finie : ce qu'ils ont vraiment.
func _mesurer() -> Dictionary:
	var ev := _evenement()
	_placer(LAC)
	for i in 240:
		var corps: Node3D = ev._corps_du_boss()
		if int(ev.memoire.etat.get("etape", 0)) >= 2 and not ev._en_cours and corps != null and corps.has_meta("vie_reglee"):
			break
		await _secondes(0.5)
	await _secondes(1.0)
	var cethiel: Node3D = ev._corps_du_boss()
	var vorndrak: Node = ev._acteur("dragon_volant").get_node("Combat")
	var gardiens: Node = ev._acteur("iles").get_node("Gardiens")
	var vie: int = vorndrak.cible.personnage.obtenir_pv_max()
	var lues := {"vie_de_cethiel": cethiel.pv_max, "coups_de_cethiel": cethiel.force, "vie_de_vorndrak": vie, "coups_de_vorndrak": vorndrak.force,
		"vie_des_gardiens": gardiens.renfort_vie, "coups_des_gardiens": gardiens.force}
	print("    %s" % lues)
	lues["part_de_vorndrak"] = float(vorndrak.cible.personnage.obtenir_pv()) / vie
	return lues


func _rapport(l_une: Dictionary, quoi: String, l_autre: Dictionary) -> float:
	return snappedf(float(l_une[quoi]) / float(l_autre[quoi]), 0.001)


func _pareils(l_une: Dictionary, l_autre: Dictionary, quand: String) -> void:
	for quoi: String in l_autre:
		if quoi != "part_de_vorndrak":
			_verifier(absf(_rapport(l_une, quoi, l_autre) - 1.0) < 0.01, "%s : %s comme à la première venue (x %.2f)" % [quand, quoi, _rapport(l_une, quoi, l_autre)])


# La partie telle que l'ancienne version l'écrivait : la manche de la deuxième venue, Vorndrak à la moitié
# d'une vie doublée, et rien de ce que cette règle ajoute.
func _comme_avant(premiere: Dictionary) -> void:
	var partie: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	var fiche: Dictionary = partie.get("partie", partie)["lieux"]["horloge_du_monde"]["memoire"]["evenements"]["dragons"]
	fiche.erase("sans_force")
	fiche["garde"]["manche"] = 20
	fiche["garde"]["etat"].erase("vie_dragon_renfort")
	fiche["garde"]["etat"]["vie_dragon"] = [int(premiere["vie_de_vorndrak"]), 0]
	var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(partie))
	fichier.close()
	DirAccess.remove_absolute(CHEMIN + ".precedent")
