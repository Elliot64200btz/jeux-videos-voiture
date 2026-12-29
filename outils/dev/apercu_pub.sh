#!/bin/bash
# apercu_pub.sh <partie>… : tourne une partie de la vidéo en petit, à la vraie cadence, la 3D redessinée une image sur SAUTE, et range ses images dans une planche
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; export SORTIE=$S/pub/apercu SAUTE=${SAUTE:-16}; mkdir -p $SORTIE
for p in "$@"; do (QUALITE=${QUALITE:-1} LIMITE=900 GO=${GO:-5} $DEV/file.sh photo $DEV/pub.sh tourner $p ${TAILLE:-960x540} 24
 python3 -I - $SORTIE $p $SAUTE <<'PY'
import re,subprocess,sys,glob,os
from PIL import Image
o,p,skip=sys.argv[1:4]; skip=int(skip)
log=open(f"{o}/{p}.log",errors="ignore").read()
m=re.search(r"départ à l'image (\d+)",log); n=re.search(r"fin à l'image (\d+)",log)
if not m or not n: print(p,"INCOMPLET",log[-600:]); sys.exit()
a,b=int(m.group(1)),int(n.group(1))
d=f"{o}/{p}_images"; os.makedirs(d,exist_ok=True)
for f in glob.glob(d+"/*.jpg"): os.remove(f)
subprocess.run(["ffmpeg","-y","-loglevel","error","-i",f"{o}/{p}.avi","-vf",f"trim=start_frame={a}:end_frame={b},setpts=PTS-STARTPTS",f"{d}/%04d.jpg"],check=True)
fs=sorted(glob.glob(d+"/*.jpg"))[:b-a]; k=max(skip,-(-len(fs)//12)); fs=fs[skip//2::k][:12]
ims=[Image.open(f).convert("RGB") for f in fs]; w,h=ims[0].size
c=3 if w>h else 6; W=1920//c; H=W*h//w
s=Image.new("RGB",(W*c,H*-(-len(ims)//c)))
for i,im in enumerate(ims): s.paste(im.resize((W,H)),((i%c)*W,(i//c)*H))
s.save(f"{o}/{p}.jpg",quality=86); print(p,":",b-a,"images")
PY
) ; done
