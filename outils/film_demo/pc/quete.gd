extends "res://outils/film_demo/film_quete.gd"
## Une quête jouée par le pilote, filmée sur le PC (outils/film_demo/film_quete.gd). Les mots viennent de FILM_ARGS.

func _initialize() -> void:
	if OS.get_name() == "Windows":
		var dit: Array = []
		OS.execute("powershell.exe", ["-NoProfile", "-Command", "$p=Get-Process -Id %d; $p.PriorityClass='BelowNormal'; $p.PriorityClass" % OS.get_process_id()], dit)
		print("PRIORITÉ : %s" % "".join(dit).strip_edges())
	super()
