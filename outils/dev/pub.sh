#!/bin/bash
# Vidéo de présentation.
#   pub.sh reperes                      : lit les morceaux du film sans image, pour caler la musique
#   pub.sh tourner <partie> [taille] [images/s] : epave atelier peinture tetes route boulots livraison amis fin
#                                          (SCENE=_pub2 : les vidéos de la 1.1 ; une taille plus haute que large donne la version verticale)
#   pub.sh monter <fichier.mp4> [images/s]      : met tout bout à bout, avec la musique
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
O=${SORTIE:-$S/pub}; mkdir -p $O
PARTIES="epave atelier peinture tetes route boulots livraison amis fin"
maison() { h=$S/home_pub_$1; mkdir -p $h; export HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h; }
case $1 in
reperes)
  for p in epave route fin; do (maison r_$p; PUB=$p REPERES=$O/rep_$p.json timeout 200 $G --headless --fixed-fps 30 --path $P res://tests/_pub.tscn > $O/rep_$p.log 2>&1; grep -aE "SCRIPT|ERROR.*gd" $O/rep_$p.log | sort | uniq -c | head -5) & done; wait
  python3 -I - $O <<'PY'
import json,sys
o=sys.argv[1]; BAR=60/126*4
plans,chocs,t=[],[],0.0
for p,bars in (("epave",None),("atelier",3.5),("peinture",4.0),("tetes",2.0),("route",None),("boulots",2.0),("amis",2.0),("fin",None)):
    first=True
    if bars is None:
        m=json.load(open(f"{o}/rep_{p}.json"))
        for a,n in m["plans"]:
            name={"brume":"epave","roue":"route","epingle":"col","entree":"drift","orage":"survie"}.get(n,n)
            plans.append([t+a,name])
        t0=m["plans"][0][0]
        chocs+=[[t+c[0],c[1],c[2],c[3]] for c in m["chocs"]]
        t+=m["duree"]
    else:
        plans.append([t,{"boulots":"amis","amis":"copains"}.get(p,p)]); t+=bars*BAR
json.dump({"plans":plans,"chocs":chocs,"duree":t},open(f"{o}/reperes_pub.json","w"),ensure_ascii=False)
print("durée %.1f s, %d plans, %d chocs"%(t,len(plans),len(chocs))); print([(n,round(a/BAR,2)) for a,n in plans])
PY
  ;;
tourner)
  maison $2; rm -f $O/$2.avi
  t=${3:-1280x720}   # la vidéo a la taille écrite dans override.cfg (fichier à part, jamais livré avec le jeu)
  printf '[display]\n\nwindow/size/viewport_width=%s\nwindow/size/viewport_height=%s\nwindow/size/mode=0\n\n[editor]\n\nmovie_writer/video_quality=0.95\n' ${t%x*} ${t#*x} > $P/override.cfg
  PUB=$2 QUALITE=${QUALITE:-0} timeout ${LIMITE:-7000} xvfb-run -a -s "-screen 0 1920x1920x24" $G --rendering-driver vulkan --write-movie $O/$2.avi --fixed-fps ${4:-24} --resolution ${3:-1280x720} --path $P res://tests/${SCENE:-_pub}.tscn > $O/$2.log 2>&1
  grep -aE "SCRIPT|SHADER|extrait" $O/$2.log | sort | uniq -c | head -12 ;;
monter)
  python3 -I - $O "$2" ${3:-24} $PARTIES <<'PY'
import re,subprocess,sys
o,out,fps=sys.argv[1:4]; fps=float(fps); parts=sys.argv[4:]
inputs,chain=[],""
for k,p in enumerate(parts):
    log=open(f"{o}/{p}.log",errors="ignore").read()
    a=int(re.search(r"départ à l'image (\d+)",log).group(1)); b=int(re.search(r"fin à l'image (\d+)",log).group(1))
    inputs+=["-i",f"{o}/{p}.avi"]
    chain+=f"[{k}:v]trim=start_frame={a}:end_frame={b},setpts=PTS-STARTPTS,fps={fps:g},format=yuv420p[v{k}];[{k}:a]atrim={a/fps}:{b/fps},asetpts=PTS-STARTPTS,aresample=48000,afade=t=in:d=0.02,volume=0.8[a{k}];"
n=len(parts)
chain+="".join(f"[v{k}][a{k}]" for k in range(n))+f"concat=n={n}:v=1:a=1[v][jeu];[{n}:a]aresample=48000,volume=0.85[zik];[jeu][zik]amix=inputs=2:duration=longest:normalize=0,alimiter=limit=0.84:level=disabled[a]"
subprocess.run(["ffmpeg","-y","-loglevel","error",*inputs,"-i",f"{o}/pub.ogg","-filter_complex",chain,"-map","[v]","-map","[a]","-c:v","libx264","-preset","slow","-crf","18","-pix_fmt","yuv420p","-c:a","aac","-b:a","192k","-movflags","+faststart",out],check=True)
print(subprocess.run(["ffprobe","-v","error","-show_entries","format=duration,size:stream=codec_name,width,height,avg_frame_rate","-of","default=nw=1",out],capture_output=True,text=True).stdout)
PY
  ;;
esac
