import numpy as np, json, os
A=os.path.join(os.path.dirname(os.path.abspath(__file__)),"../../projet/assets/region/"); S=os.environ.get("ATELIER","/home/user/atelier")+"/"
d=json.load(open(A+"region.json")); n=int(d["n"]); cell=d["cell"]; x0,z0=d["x0"],d["z0"]
H=np.fromfile(A+"relief.bin",np.float32).reshape(n,n)
P=np.fromfile(A+"plantes.bin",np.float32).reshape(-1,16)
trees=P[:,[3,7,11,13,15]]
cars=[np.fromfile(S+"col_%d.bin"%i,np.float32).reshape(-1,36)[:,:3] for i in range(2)]
t0,t1=9.4,9.4+1.5*60/126*4
k=np.arange(int(t0*60),int(t1*60)+1,6)
path=[c[k] for c in cars]
for i,p in enumerate(path): print("voiture",i,p[0].round(1),p[len(p)//2].round(1),p[-1].round(1))
def ground(x,z):
    u=(x-x0)/cell; v=(z-z0)/cell; i=np.floor(u).astype(int); j=np.floor(v).astype(int); fu=u-i; fv=v-j
    i=np.clip(i,0,n-2); j=np.clip(j,0,n-2)
    return (H[j,i]*(1-fu)+H[j,i+1]*fu)*(1-fv)+(H[j+1,i]*(1-fu)+H[j+1,i+1]*fu)*fv
c=np.concatenate(path).mean(0); near=trees[np.hypot(trees[:,0]-c[0],trees[:,2]-c[2])<150]
print("centre",c.round(1),len(near),"arbres proches ; sortes",np.unique(near[:,3],return_counts=True), "tailles",near[:,4].min(),near[:,4].max())
crown={0:3.2,1:3.0,2:2.2,3:3.0,4:1.2}
def cost(cam):
    bad=0.0; tot=0
    for p in path:
        for q in p[::2]:
            tot+=1
            tgt=q+np.array([0,0.6,0]); v=tgt-cam; L=np.linalg.norm(v)
            s=np.linspace(0.02,0.97,40)[:,None]; pts=cam+v*s
            if (ground(pts[:,0],pts[:,2])>pts[:,1]-0.05).any(): bad+=1; continue
            # arbres : distance horizontale au rayon, sous la cime
            ab=v[[0,2]]; m=near[:,[0,2]]-cam[[0,2]]; u=np.clip((m@ab)/(ab@ab),0,0.985); dist=np.hypot(*(m-u[:,None]*ab).T)
            y=cam[1]+v[1]*u
            r=np.vectorize(crown.get)(near[:,3].astype(int))*near[:,4]*0.9; h=near[:,1]+np.where(near[:,3]==4,1.2,9.0)*near[:,4]
            hit=(dist<r)&(y<h)&(y>near[:,1]-0.5)&(u>0.0)
            if hit.any(): bad+=1
    return bad/tot
old=np.array([-414,13.0+ground(np.array([-414.]),np.array([-552.]))[0],-552]); print("ancienne place :",cost(old))
rng=np.random.default_rng(1); best=[]
for _ in range(2500):
    a=rng.uniform(0,2*np.pi); r=rng.uniform(12,60); x=c[0]+r*np.cos(a); z=c[2]+r*np.sin(a); up=rng.uniform(1.2,14)
    y=ground(np.array([x]),np.array([z]))[0]+up
    if np.hypot(near[:,0]-x,near[:,2]-z).min()<3.5: continue
    cam=np.array([x,y,z]); k2=cost(cam)
    dmin=min(np.linalg.norm(p-cam,axis=1).min() for p in path); dmax=max(np.linalg.norm(p-cam,axis=1).max() for p in path)
    if dmin<5: continue
    best.append((k2+0.004*dmax+0.0*up,k2,round(x,1),round(up,1),round(z,1),round(dmin,1),round(dmax,1),round(y-c[1],1)))
best.sort()
for b in best[:14]: print([round(float(v),3) for v in b])
