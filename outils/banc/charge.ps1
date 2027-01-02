# charge.ps1 : la charge de Windows, une ligne par seconde, hors du jeu (lancé par banc_windows.sh).
#   ms_unix;processeur_total_%;processeur_jeu_%;carte_3d_total_%;carte_3d_jeu_%
# Le jeu : les processus Godot dont la ligne de commande contient banc_pose/banc_image.gd.
# Classes WMI (mêmes noms dans toutes les langues de Windows). Carte : « ? » si Windows ne la donne pas.
# S'arrête quand le fichier <Arret> existe, ou au bout de <MaxS> secondes.
param([string]$Fichier, [string]$Arret, [int]$MaxS = 1200)
$n = [Environment]::ProcessorCount
$debut = Get-Date
$jeu = @()
$avant = @{}
$tAvant = Get-Date
"ms_unix;processeur_total;processeur_jeu;carte_3d_total;carte_3d_jeu" | Set-Content -Encoding ascii $Fichier
while (-not (Test-Path $Arret) -and ((Get-Date) - $debut).TotalSeconds -lt $MaxS) {
	$t0 = Get-Date
	try {
		if ($jeu.Count -eq 0 -or ($jeu | Where-Object { $_.HasExited }).Count -gt 0) {
			$ids = @(Get-CimInstance Win32_Process -Filter "Name like 'Godot%'" -ErrorAction SilentlyContinue |
				Where-Object { $_.CommandLine -like '*banc_pose/banc_image.gd*' } | ForEach-Object { $_.ProcessId })
			$jeu = @($ids | ForEach-Object { Get-Process -Id $_ -ErrorAction SilentlyContinue })
			$avant = @{}
		}
		$total = (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop).PercentProcessorTime
		$maintenant = Get-Date
		$dt = ($maintenant - $tAvant).TotalSeconds
		$tAvant = $maintenant
		$cpuJeu = 0.0
		foreach ($p in $jeu) {
			$p.Refresh()
			$c = $p.TotalProcessorTime.TotalSeconds
			if ($avant.ContainsKey($p.Id) -and $dt -gt 0) { $cpuJeu += ($c - $avant[$p.Id]) / $dt / $n * 100.0 }
			$avant[$p.Id] = $c
		}
		$gTotal = '?'; $gJeu = '?'
		$moteurs = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -Filter "Name like '%engtype_3D'" -ErrorAction SilentlyContinue)
		if ($moteurs.Count -gt 0) {
			$gTotal = ($moteurs | Measure-Object -Property UtilizationPercentage -Sum).Sum
			$gJeu = 0
			foreach ($p in $jeu) { $gJeu += ($moteurs | Where-Object { $_.Name -like "pid_$($p.Id)_*" } | Measure-Object -Property UtilizationPercentage -Sum).Sum }
		}
		$ms = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
		# Point décimal quelle que soit la langue de Windows : le jeu lit « 12.5 », pas « 12,5 ».
		$ligne = [string]::Format([Globalization.CultureInfo]::InvariantCulture, "{0};{1};{2:F1};{3};{4}", $ms, $total, $cpuJeu, $gTotal, $gJeu)
		Add-Content -Encoding ascii $Fichier $ligne
	} catch {
		Add-Content -Encoding ascii $Fichier ("# erreur {0}" -f $_.Exception.Message)
	}
	$reste = 1000 - ((Get-Date) - $t0).TotalMilliseconds
	if ($reste -gt 0) { Start-Sleep -Milliseconds ([int]$reste) }
}
