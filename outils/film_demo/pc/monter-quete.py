"""monter-quete.py <ffmpeg> <journal> <brut> <sortie.mp4> [--mo 9.6] [--gamma 1.25] [--de s] [--a s] : la vidéo d'une quête.
Garde les passages « GARDER de a » s'il y en a, sinon « MOMENT debut … / MOMENT fin … » (images du film, 60 par seconde), les fond l'un dans l'autre,
éclaircit un peu la nuit, règle le son, et vise la taille voulue en deux passes. Par le temps, jamais par le rang."""
import argparse, os, re, subprocess, sys
a = argparse.ArgumentParser()
for m in ("ff", "journal", "brut", "sortie"): a.add_argument(m)
a.add_argument("--mo", type=float, default=9.6); a.add_argument("--gamma", type=float, default=1.0)
a.add_argument("--de", type=float, default=0); a.add_argument("--a", type=float, default=0); a.add_argument("--ips", type=int, default=60)
o = a.parse_args()
t = open(o.journal, errors="replace").read()
debuts = [int(x) for x in re.findall(r"^MOMENT debut (\d+)", t, re.M)]; fins = [int(x) for x in re.findall(r"^MOMENT fin (\d+)", t, re.M)]
gardes = re.findall(r"^GARDER (\d+) (\d+)", t, re.M)
if gardes: debuts, fins = [int(x) for x, _ in gardes], [int(y) for _, y in gardes]
elif len(fins) == len(debuts) - 1: fins += [int(x) for x in re.findall(r"^FILM fin (\d+)", t, re.M)][:1]
if not debuts or len(debuts) != len(fins): sys.exit(f"repères incomplets : {debuts} {fins}")
p = [[x / o.ips, y / o.ips] for x, y in zip(debuts, fins)]
p[0][0] += o.de
if o.a: p[-1][1] = min(p[-1][1], p[-1][0] + o.a)
F = 0.5
v, duree = "", 0.0
for i, (x, y) in enumerate(p):
    v += f"[0:v]fps=30,trim=start={x}:end={y},setpts=PTS-STARTPTS,settb=AVTB[v{i}];[0:a]atrim=start={x}:end={y},asetpts=PTS-STARTPTS[a{i}];"
iv, ia, duree = "v0", "a0", p[0][1] - p[0][0]
for i in range(1, len(p)):
    v += f"[{iv}][v{i}]xfade=transition=fade:duration={F}:offset={duree - F}[x{i}];[{ia}][a{i}]acrossfade=d={F}[y{i}];"
    iv, ia, duree = f"x{i}", f"y{i}", duree + p[i][1] - p[i][0] - F
v += f"[{iv}]eq=gamma={o.gamma},fade=t=in:d=0.4,fade=t=out:st={duree - 1.2}:d=1.2[v];[{ia}]loudnorm=I=-16:TP=-1.5:LRA=11,afade=t=in:d=0.4,afade=t=out:st={duree - 1.5}:d=1.5[a]"
debit = int(o.mo * 8000 / duree - 130)
base = [o.ff, "-hide_banner", "-loglevel", "error", "-y"]
net = o.sortie[:-4] + "-net.mkv"
def faire(*c): r = subprocess.run([*base, *c]).returncode; r and sys.exit(r)
faire("-i", o.brut, "-filter_complex", v, "-map", "[v]", "-map", "[a]", "-r", "30", "-c:v", "libx264", "-preset", "veryfast", "-crf", "12", "-pix_fmt", "yuv420p", "-c:a", "aac", "-ar", "48000", "-b:a", "192k", net)
passe = o.sortie + ".passe"
x264 = ["-i", net, "-c:v", "libx264", "-preset", "slower", "-tune", "film", "-b:v", f"{debit}k", "-passlogfile", passe, "-pix_fmt", "yuv420p"]
faire(*x264, "-pass", "1", "-an", "-f", "null", "/dev/null")
faire(*x264, "-pass", "2", "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", o.sortie)
for f in os.listdir(os.path.dirname(passe) or "."):
    if f.startswith(os.path.basename(passe)): os.remove(os.path.join(os.path.dirname(passe), f))
print(f"{o.sortie} : {duree:.1f} s, {os.path.getsize(o.sortie) / 1e6:.1f} Mo, image {debit} kb/s, passages {[[round(x, 1), round(y, 1)] for x, y in p]}")

# Ce qui se vérifie sans regarder ; le reste se regarde sur les planches.
s = subprocess.run([o.ff, "-hide_banner", "-i", o.sortie, "-vf", "blackdetect=d=1.5:pix_th=0.05,freezedetect=n=-55dB:d=4", "-af", "silencedetect=n=-50dB:d=5", "-f", "null", "-"], capture_output=True, text=True, errors="replace").stderr
dedans = lambda i: any(x * o.ips <= i <= y * o.ips for x, y in p)
rouges = [f"{nom} à {x} s" for nom, motif in (("noir", r"black_start:([\d.]+)"), ("image figée", r"freeze_start: ([\d.]+)"), ("muet", r"silence_start: ([\d.]+)")) for x in re.findall(motif, s)]
rouges += sorted(set(re.findall(r"^GARDE \| [\d.]+ \| (.*)", t, re.M)))
if "règles privées lues" not in t: rouges.append("règles privées pas lues")
if os.path.getsize(o.sortie) >= 10e6: rouges.append("plus de 10 Mo")
print(f"sons joués : {len(re.findall(r'^SON ', t, re.M)) - 1}, sans nom : {re.findall(r'^SON . (sans fichier.*)', t, re.M)}, voix : {re.findall(r'^SON . (.*/voix/.*)', t, re.M)}")
print("À REGARDER : " + " ; ".join(rouges) if rouges else "RIEN DE ROUGE")
v = o.sortie[:-4]
faire("-i", o.sortie, "-vf", "fps=1,scale=640:-1,tile=5x6", "-q:v", "3", v + "-planche-%d.jpg")
