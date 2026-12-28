"""Plan de la casse : vérifie que rien ne se touche et qu une voiture peut sortir de chaque cachette, puis tire les carcasses isolées,
les emplacements des pièces et ceux du tri des métaux (à recopier dans scrapyard.gd, story.gd et scrap_job.gd).
Usage : python3 plan_casse.py [plan.png]"""
import math, sys
from PIL import Image, ImageDraw
X0,Z0,X1,Z1=68,200,248,344
M=[(88,315,12,8),(117,320,14,11),(148,322,15,12),(179,316,13,9),(208,322,15,12.5),(235,313,10.5,7),
   (113,285,11,8),(141,287,12,9.5),(170,282,13,11),(201,285,12,9),(230,280,13,10.5),
   (99,236,13,10),(131,240,14,12),(162,238,13,10),(193,244,14,11.5),(226,241,14,12.5),
   (82,211,8.5,6),(116,210,8,5.5),(147,212,9.5,7),(178,211,8.5,6),(209,213,10,7.5),(238,211,8,5.5)]
H=[(100,260,4.6),(95,281,4.4),(77,254,4.2),(127,264,4.6),(154,262,4.4),(185,266,4.6)]
C=[("citadine",109,256,2.4),("fourgon",122,300,0.5),("berline",146,260+10,1.9),("moineau",172,259,-0.6),("coupe",213,264,2.2),
   ("kompakt",192,303,-1.1),("griffe",116,225,0.9),("levant",179,227,2.7),("sechs",242,262,0.2)]
COURT=[(70,257,94,291)]
def free(x,z,rad,cars=True,me=None):
    if not (X0+rad<x<X1-rad and Z0+rad<z<Z1-rad) and not (x<=X0+rad and 267.5+rad*0.5<z<276.5-rad*0.5): return False
    for a,b,r,_ in M:
        if math.hypot(x-a,z-b)<r+0.4+rad: return False
    for a,b,r in H:
        if math.hypot(x-a,z-b)<r+rad: return False
    if 71<x+rad and x-rad<79 and z+rad>288.5 and z-rad<292.5: return False
    if 83<x+rad and x-rad<92.5 and z+rad>290: return False
    if cars:
        for n,a,b,_ in C:
            if n!=me and math.hypot(x-a,z-b)<1.9+rad: return False
    return True
if __name__=="__main__":
    for i,a in enumerate(M):
        if not(X0+a[2]<=a[0]<=X1-a[2] and Z0+a[2]<=a[1]<=Z1-a[2]): print("montagne hors",a)
        for b in M[i+1:]:
            d=math.hypot(a[0]-b[0],a[1]-b[1])-a[2]-b[2]
            if d<-1: print("recouvre",a,b,round(d,1))
    for n,x,z,y in C:
        if not free(x,z,2.6,True,n): print("place serrée",n)
        # sortie : largeur 2 m
        seen={(round(x),round(z))}; q=[(round(x),round(z))]; ok=False
        while q:
            p=q.pop(0)
            if p[0]<=69 and abs(p[1]-272)<4: ok=True; break
            for d in((1,0),(-1,0),(0,1),(0,-1)):
                e=(p[0]+d[0],p[1]+d[1])
                if e not in seen and e[0]>=66 and free(e[0],e[1],1.35,True,n): seen.add(e); q.append(e)
        print(n,"sortie",ok,len(seen))
    k=5; im=Image.new("RGB",((X1-X0+16)*k,(Z1-Z0+8)*k),(150,140,120)); d=ImageDraw.Draw(im)
    P=lambda x,z:((x-X0+12)*k,(z-Z0+4)*k)
    d.rectangle([P(X0,Z0),P(X1,Z1)],outline=(0,0,0),width=3); d.line([P(X0,267),P(X0,277)],fill=(0,255,0),width=5)
    for a,b,r,h in M: d.ellipse([P(a-r,b-r),P(a+r,b+r)],fill=(120,70,40)); d.text(P(a,b),str(h),fill=(255,255,255))
    for a,b,r in H: d.ellipse([P(a-r,b-r),P(a+r,b+r)],fill=(60,60,140))
    for n,x,z,y in C:
        c,s=math.cos(y),math.sin(y); pts=[P(x+u*c+v*s,z-u*s+v*c) for u,v in((-.85,-2.1),(.85,-2.1),(.85,2.1),(-.85,2.1))]; d.polygon(pts,fill=(255,220,0)); d.text(P(x,z),n,fill=(0,0,0))
    d.rectangle([P(72,289.2),P(78,291.8)],fill=(40,80,180)); d.rectangle([P(83.4,290.4),P(92,291.6)],fill=(40,120,60))
    im.save(sys.argv[1] if len(sys.argv) > 1 else "plan_casse.png")
    import random; random.seed(5)
    L=[]
    def exits():
        for n,x,z,y in C:
            seen={(round(x),round(z))}; q=[(round(x),round(z))]; ok=False; i=0
            while i<len(q):
                p=q[i]; i+=1
                if p[0]<=71 and abs(p[1]-272)<4: ok=True; break
                for dd in((1,0),(-1,0),(0,1),(0,-1)):
                    e=(p[0]+dd[0],p[1]+dd[1])
                    if e not in seen and free(e[0],e[1],1.35,True,n) and all(math.hypot(e[0]-a,e[1]-b)>3.2 for a,b,_ in L): seen.add(e); q.append(e)
            if not ok: return False
        return True
    for t in range(4000):
        x,z=random.uniform(X0+3,X1-3),random.uniform(Z0+3,Z1-3)
        if x<95 and 252<z<294 or 95<=x<112 and 265<z<278: continue
        if free(x,z,1.7) and all(math.hypot(x-a,z-b)>7 for a,b,_ in L) and all(math.hypot(x-a,z-b)>6 for _,a,b,_ in C):
            L.append((round(x,1),round(z,1),round(random.uniform(0,6.28),2)))
            if not exits(): L.pop()
        if len(L)>=34: break
    print("LOOSE",len(L),L)
    fr=lambda x,z,r: free(x,z,r) and all(math.hypot(x-a,z-b)>2.2+r for a,b,_ in L)
    P_=[]
    for a,b,r in H:
        got=[]
        for k in range(36):
            u=k*math.tau/36; x,z=a+math.cos(u)*(r+0.75),b+math.sin(u)*(r+0.75)
            if all(math.hypot(x-m[0],z-m[1])>m[2]+1.6 for m in M) and all(math.hypot(x-m[0],z-m[1])>3.4 for m in L) and all(math.hypot(x-q[0],z-q[1])>1.9 for q in got): got.append((round(x,2),round(z,2)))
        random.shuffle(got); P_.append(got[:4])
    print("SLOTS",P_)
    Q=[]
    for t in range(9000):
        x,z=random.uniform(X0+2,150),random.uniform(Z0+30,Z1-20)
        if x<92 and 282<z<293: continue
        if fr(x,z,0.9) and all(math.hypot(x-a,z-b)>6 for a,b in Q) and all(math.hypot(x-a,z-b)>1.8 for g in P_ for a,b in g): Q.append((round(x,1),round(z,1)))
        if len(Q)>=24: break
    print("SPOTS",len(Q),[list(q) for q in Q])
