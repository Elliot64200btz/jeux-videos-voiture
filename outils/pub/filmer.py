#!/usr/bin/env python3
"""filmer.py : tourne une vidéo de présentation sur cet ordinateur, puis la monte avec la musique.

    python3 filmer.py --moteur <Godot> --jeu <jeu.pck complet> --film bande-annonce --travail <dossier> --video <fichier.mp4>

--film : une des vidéos de videos.py. Les scènes déjà tournées dans le même dossier et à la même taille servent aux suivantes.
<jeu.pck complet> : tout le jeu en un seul fichier, mises à jour comprises (outils/dev/pack_unique.py).

Le jeu et la partie du joueur ne sont pas touchés : le tournage a son propre dossier, et les scènes de la vidéo
(scenes.pck, fabriqué par fabrique.py) se posent par-dessus le jeu le temps du tournage.
Une partie déjà réussie n'est pas retournée : on peut relancer la même commande après une coupure. Pour en refaire une
exprès : --refaire choc. --leger <fichier.mp4> écrit aussi une copie légère, facile à envoyer par message."""
import argparse, os, re, shlex, shutil, subprocess, sys, time

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ICI)
from videos import BAR, VIDEOS
a = argparse.ArgumentParser()
a.add_argument("--moteur", required=True)
a.add_argument("--jeu", required=True)
a.add_argument("--travail", required=True)
a.add_argument("--video", required=True)
a.add_argument("--film", required=True, choices=list(VIDEOS))
a.add_argument("--taille", default="", help="autre taille que celle prévue")
a.add_argument("--images", type=int, default=60)
a.add_argument("--qualite", default="0")
a.add_argument("--finesse", default="1.5")
a.add_argument("--parties", default="", help="quelques scènes seulement, pour un essai")
a.add_argument("--refaire", default="", help="parties à retourner même si elles sont réussies")
a.add_argument("--leger", default="", help="copie légère de la vidéo, 720 points de petit côté, 30 images par seconde")
a.add_argument("--caches", default="", help="dossier du jeu où reprendre les images déjà préparées")
a.add_argument("--devant", default="", help="commande à mettre devant le moteur, par exemple un écran virtuel")
o = a.parse_args()
T = os.path.abspath(o.travail)
os.makedirs(T, exist_ok=True)


def dit(texte):
    print(time.strftime("%H:%M:%S"), texte, flush=True)


film = VIDEOS[o.film]
o.taille = o.taille or film["taille"]
if not os.path.lexists(f"{T}/jeu.pck"):
    os.symlink(os.path.realpath(o.jeu), f"{T}/jeu.pck")
projet = open(f"{ICI}/../../projet/project.godot", encoding="utf-8").read()
version = re.search(r'^config/version="([^"]+)"', projet, re.M).group(1)
shutil.copyfile(f"{ICI}/scenes.pck", f"{T}/correctif-{version}.pck")
large, haut = o.taille.split("x")
with open(f"{T}/override.cfg", "w") as f:       # lu par le moteur parce qu'il est à côté de jeu.pck
    f.write(f"[display]\n\nwindow/size/viewport_width={large}\nwindow/size/viewport_height={haut}\nwindow/size/mode=0\nwindow/size/borderless=true\n\n"
            "[editor]\n\nmovie_writer/video_quality=0.95\n")
prive = f"{T}/donnees_du_tournage"
nous = f"{prive}/" + ("Library/Application Support/Godot" if sys.platform == "darwin" else "godot") + "/app_userdata/Rouille et Gomme"
os.makedirs(nous, exist_ok=True)
for d in ("shader_cache", "vulkan"):
    if o.caches and os.path.isdir(f"{o.caches}/{d}") and not os.path.isdir(f"{nous}/{d}"):
        shutil.copytree(f"{o.caches}/{d}", f"{nous}/{d}")
env = dict(os.environ, RG_DOSSIER=T, QUALITE=o.qualite, FINESSE=o.finesse,
           HOME=prive, XDG_DATA_HOME=prive, XDG_CONFIG_HOME=prive, XDG_CACHE_HOME=prive)


def nom(partie):
    """Les scènes verticales et horizontales portent le même nom dans le jeu, mais pas sur le disque."""
    return f"{partie.split(':')[0]}_{o.taille}"


def bornes(partie):
    """Première et dernière images utiles, ou rien si la partie est ratée (fenêtre cachée pendant le tournage comprise)."""
    try:
        t = open(f"{T}/{nom(partie)}.log", errors="ignore").read()
    except OSError:
        return None
    d, f = re.search(r"départ à l'image (\d+)", t), re.search(r"fin à l'image (\d+)", t)
    perdues = re.search(r"(\d+) images non dessinées", t)
    if not (d and f and perdues) or int(perdues.group(1)) > 2:
        return None
    d, f = int(d.group(1)), int(f.group(1))
    if ":" in partie:
        de, a_ = (float(v) * BAR * o.images for v in partie.split(":")[1:])
        d, f = d + round(de), min(f, d + round(a_))
    return d, f


def chaud():
    if sys.platform != "darwin":
        return False
    t = subprocess.run(["pmset", "-g", "therm"], capture_output=True, text=True).stdout
    limite = re.search(r"CPU_Speed_Limit\s*=\s*(\d+)", t)
    return bool(limite and int(limite.group(1)) < 80) or bool(re.search(r"[Ww]arning level (?:is|set|=)\D*[1-9]", t))


voulues = o.parties.split(",") if o.parties else film["parties"]
for p in filter(None, o.refaire.split(",")):
    for fin in ("avi", "log"):
        if os.path.exists(f"{T}/{nom(p)}.{fin}"):
            os.remove(f"{T}/{nom(p)}.{fin}")
for p in voulues:
    if bornes(p) and os.path.exists(f"{T}/{nom(p)}.avi"):
        dit(f"{p} : déjà tourné")
        continue
    if os.path.exists(f"{T}/{nom(p)}.avi"):
        os.remove(f"{T}/{nom(p)}.avi")
    for _ in range(6):                            # jamais deux efforts de suite sur un ordinateur trop chaud
        if not chaud():
            break
        dit("l'ordinateur est chaud : une minute de pause")
        time.sleep(60)
    commande = shlex.split(o.devant) + [o.moteur, "--always-on-top", "--main-pack", f"{T}/jeu.pck", "--write-movie", f"{T}/{nom(p)}.avi",
        "--fixed-fps", str(o.images), "--resolution", o.taille, f"res://tests/{film['scene']}.tscn"]
    for essai in (1, 2, 3):
        debut = time.time()
        with open(f"{T}/{nom(p)}.log", "w") as log:
            try:
                subprocess.run(commande, env=dict(env, PUB=p.split(":")[0]), stdout=log, stderr=subprocess.STDOUT, timeout=5400)
            except subprocess.TimeoutExpired:
                pass
        b = bornes(p)
        if b is not None:
            break
        dit(f"{p} : essai {essai} raté (fenêtre cachée ou erreur)")
        time.sleep(5)
    if b is None:
        dit(f"{p} : RATÉ, voir {T}/{nom(p)}.log")
        sys.exit(1)
    dit(f"{p} : réussi, {b[1] - b[0]} images utiles en {time.time() - debut:.0f} s")

def dure(fichier):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", fichier],
        capture_output=True, text=True, check=True).stdout)


# Les images du moteur ont les couleurs d'une photo (toute la plage, bt601) : on les passe à celles d'une vidéo, comprises partout.
COULEURS = "scale=in_range=pc:in_color_matrix=bt601:out_range=tv:out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p"
entrees, chaine, total = [], "", 0
for k, p in enumerate(voulues):
    d, f = bornes(p)
    total += f - d
    entrees += ["-i", f"{T}/{nom(p)}.avi"]
    chaine += (f"[{k}:v]trim=start_frame={d}:end_frame={f},setpts=PTS-STARTPTS,fps={o.images},{COULEURS}[v{k}];"
               f"[{k}:a]atrim={d / o.images}:{f / o.images},asetpts=PTS-STARTPTS,aresample=48000,afade=t=in:d=0.02,volume=0.72[a{k}];")
n = len(voulues)
entier = voulues == film["parties"]
musique = f"{ICI}/{film['musique']}.ogg"
# La musique finit de résonner sur du noir : deux secondes au plus, une seule pour une vidéo courte, qui repart aussitôt en boucle.
noir = min(2.0 if int(large) > int(haut) else 1.0, max(0.0, dure(musique) - total / o.images)) if entier else 0.0
fin = total / o.images + noir
chaine += "".join(f"[v{k}][a{k}]" for k in range(n)) + f"concat=n={n}:v=1:a=1[vv][jeu];[vv]tpad=stop_mode=add:stop_duration={noir:.3f}[v];"
chaine += f"[{n}:a]aresample=48000,volume=0.76[zik];[jeu][zik]amix=inputs=2:duration=" + ("longest" if entier else "first") + ":normalize=0,alimiter=limit=0.63:level=disabled"
chaine += f",atrim=end={fin:.3f},afade=t=out:st={fin - 1.4:.3f}:d=1.4[a]" if entier else "[a]"
FIN = ["-pix_fmt", "yuv420p", "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+faststart"]
dit("montage")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *entrees, "-i", musique, "-filter_complex", chaine, "-map", "[v]", "-map", "[a]",
    "-c:v", "libx264", "-preset", "medium", "-crf", "17", "-c:a", "aac", "-b:a", "320k", *FIN, o.video], check=True)
faits = [o.video]
if o.leger:
    dit("copie légère")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", o.video, "-vf", "fps=30,scale='if(gt(iw,ih),-2,720)':'if(gt(iw,ih),720,-2)':flags=lanczos", "-c:v", "libx264",
        "-preset", "slow", "-crf", "24", "-c:a", "aac", "-b:a", "192k", *FIN, o.leger], check=True)
    faits.append(o.leger)
for fichier in faits:
    print(fichier)
    print(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration,size:stream=codec_name,width,height,avg_frame_rate,color_range,color_space,duration",
        "-of", "default=nw=1", fichier], capture_output=True, text=True).stdout)
dit("vidéo terminée")
