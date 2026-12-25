"""Tombé des vêtements : le tissu est simulé dans Blender sur le corps du personnage (col et ceinture tenus, le reste
libre, un peu plus de tissu que la peau n'en demande), puis plis.py cuit cherche les plis et les range dans les modèles.

  python3 plis.py simule <dossier des personnages> <sexe:tenue> <dossier des simulations>
  python3 plis.py cuit <dossier d'origine (sorti de make_people.py)> <dossier des personnages> <dossier des simulations>
"""
import ctypes
import json
import os
import struct
import subprocess
import sys
import tempfile
import time

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.spatial import cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cheveux as ch

# tenue : (masse au m², raideur, raideur en flexion, tissu en trop en haut, tissu en trop en bas)
CLOTH = {"tshirt": (0.17, 11, 0.10, 0.050, 0.034), "sport": (0.16, 9, 0.10, 0.045, 0.030), "short": (0.17, 11, 0.10, 0.050, 0.030),
         "manches": (0.26, 12, 0.30, 0.055, 0.036), "chemise": (0.18, 15, 0.20, 0.050, 0.034), "rayee": (0.18, 15, 0.20, 0.050, 0.034),
         "veste": (0.40, 18, 0.9, 0.040, 0.034), "salopette": (0.35, 16, 0.7, 0.040, 0.036), "costume": (0.32, 18, 1.0, 0.024, 0.030),
         "pilote": (0.34, 16, 0.55, 0.050, 0.045)}

# tenues à plusieurs épaisseurs : leurs points ne bougent pas (la chemise traverserait la veste), seules les cartes changent
LAYERED = ("veste", "costume", "salopette")


def weld(X):
    """Sommets confondus (coutures de la texture) : un seul point de tissu."""
    _, first, inv = np.unique(np.round(X, 5), axis=0, return_index=True, return_inverse=True)
    return first, inv.ravel()


def pieces(count, tri):
    """Numéro de morceau (haut, pantalon, boutons…) de chaque point."""
    e = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]]])
    return connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (count, count)), directed=False)[1]


def simulate(folder, gender, outfit, dest, frames=30, g=None):
    import bpy
    import bmesh
    t0 = time.time()
    model = ch.Model(f"{folder}/{gender}.glb")
    g, body = g or model.mesh("outfit_" + outfit), model.mesh("body")
    to_b = lambda X: np.stack([X[:, 0], -X[:, 2], X[:, 1]], 1)          # y en haut -> z en haut (Blender)
    from_b = lambda X: np.stack([X[:, 0], X[:, 2], -X[:, 1]], 1)
    size = model.mesh("eyes")["X"].mean(0)[1] / 1.675                   # échelle du corps

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    first, inv = weld(body["X"])
    t = inv[body["T"]]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    me = bpy.data.meshes.new("corps")
    me.from_pydata(to_b(body["X"][first]).tolist(), [], t.tolist())
    corps = bpy.data.objects.new("corps", me)
    scene.collection.objects.link(corps)

    first, inv = weld(g["X"])
    X0 = g["X"][first]
    tri = inv[g["T"]]
    ok = (tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])
    tri, uvt = tri[ok], g["UV"][g["T"][ok]]
    part = pieces(len(X0), tri)
    me = bpy.data.meshes.new("tenue")
    me.from_pydata(to_b(X0).tolist(), [], tri.tolist())
    flat = uvt.reshape(-1, 2).astype(np.float32)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.stack([flat[:, 0], 1 - flat[:, 1]], 1).ravel())
    me.attributes.new("piece", "INT", "POINT").data.foreach_set("value", part.astype(np.int32))
    ob = bpy.data.objects.new("tenue", me)
    scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.tris_convert_to_quads(face_threshold=1.2, shape_threshold=1.2, uvs=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    faces = len(ob.data.polygons)
    levels = 2 if faces < 2600 else 1
    sub = ob.modifiers.new("fin", "SUBSURF")
    sub.subdivision_type = "SIMPLE"
    sub.levels = sub.render_levels = levels
    sub.uv_smooth = "PRESERVE_CORNERS"
    bpy.ops.object.modifier_apply(modifier="fin")
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    start = co.copy()
    piece = np.empty(n, np.int32)
    me.attributes["piece"].data.foreach_get("value", piece)
    print(gender, outfit, "faces", faces, "->", len(me.polygons), "points", n, "%.1f s" % (time.time() - t0), flush=True)

    # bords libres, puis ce qui tient chaque morceau : col d'un haut, ceinture d'un bas ; aux ourlets, pas de tissu en trop
    bm = bmesh.new()
    bm.from_mesh(me)
    rim = np.zeros(n, bool)
    for e in bm.edges:
        if e.is_boundary:
            rim[e.verts[0].index] = rim[e.verts[1].index] = True
    bm.free()
    near = cKDTree(co[rim]).query(co)[0] if rim.any() else np.full(n, 1.0)
    Y = co[:, 2]
    pin, slack = np.zeros(n), np.zeros(n)
    mass, tension, bend, upper, lower = CLOTH.get(outfit, CLOTH["veste"])
    most = max(upper, lower)
    for k in np.unique(piece):
        own = piece == k
        high, low = Y[own].max(), Y[own].min()
        small = high - low < 0.10 * size and own.sum() < n * 0.08            # bouton, boucle, poche : suit sans bouger
        if small:
            pin[own] = 1.0
            continue
        hold = np.exp(-(np.maximum(high - Y, 0) / (0.030 * size)) ** 2)       # le haut du morceau
        if high > 1.25 * size:
            hold = np.maximum(hold, 0.25 * ch.smooth(1.36 * size, 1.42 * size, Y))  # les épaules portent
        if outfit == "pilote":                                                # ceinture élastique
            hold = np.maximum(hold, 0.75 * np.exp(-((Y - 1.035 * size) / (0.020 * size)) ** 2) * (np.abs(co[:, 0]) < 0.22 * size))
        hem = np.exp(-(near / 0.012) ** 2)
        foot = low < 0.25 * size
        hold = np.maximum(hold, hem * np.where(foot & (Y < 0.4 * size), 0.75, 0.30))
        pin = np.where(own, np.maximum(pin, hold), pin)
        room = np.where(Y > 1.0 * size, upper, lower) if high > 1.25 * size else np.full(n, lower)
        slack = np.where(own, room / most * ch.smooth(0.008, 0.050, near) * (1 - np.clip(hold * 1.6 - 0.5, 0, 1)), slack)
    tied = ob.vertex_groups.new(name="tenu")
    loose = ob.vertex_groups.new(name="ampleur")
    for v in range(n):
        tied.add([v], float(pin[v]), "REPLACE")
        loose.add([v], float(slack[v]), "REPLACE")

    corps.modifiers.new("heurt", "COLLISION")
    corps.collision.thickness_outer = 0.0025
    corps.collision.thickness_inner = 0.02
    corps.collision.cloth_friction = 12.0
    cloth = ob.modifiers.new("tissu", "CLOTH")
    s = cloth.settings
    s.quality = 6
    s.mass = mass
    s.tension_stiffness = s.compression_stiffness = tension
    s.shear_stiffness = 4
    s.bending_model = "ANGULAR"
    s.bending_stiffness = bend
    s.tension_damping = s.compression_damping = s.shear_damping = 5
    s.bending_damping = 0.5
    s.air_damping = 2.0
    s.vertex_group_mass = "tenu"
    s.pin_stiffness = 1.2
    s.vertex_group_shrink = "ampleur"
    s.shrink_min = 0.0
    s.shrink_max = -most
    c = cloth.collision_settings
    c.distance_min = 0.0035
    c.friction = 10
    c.collision_quality = 3
    c.use_self_collision = False
    cloth.point_cache.frame_start, cloth.point_cache.frame_end = 1, frames
    scene.frame_start, scene.frame_end = 1, frames
    scene.gravity = (0, 0, -9.81)
    for f in range(1, frames + 1):
        scene.frame_set(f)
        if f % 10 == 0:
            print("  image", f, "%.1f s" % (time.time() - t0), flush=True)
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    out = np.empty(n * 3)
    ev.vertices.foreach_get("co", out)
    out = out.reshape(-1, 3)
    move = np.linalg.norm(out - start, axis=1)
    print("  déplacement : médian %.1f mm, 95 %% %.1f mm, max %.1f mm" % tuple(np.percentile(move, [50, 95, 100]) * 1000))
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    quads = np.array([list(q.vertices) + [-1] * (4 - len(q.vertices)) for q in me.polygons])
    loops = np.array([[q.loop_start + k if k < len(q.vertices) else -1 for k in range(4)] for q in me.polygons])
    os.makedirs(dest, exist_ok=True)
    np.savez_compressed(f"{dest}/{gender}_{outfit}.npz", start=from_b(start), out=from_b(out), quads=quads, loops=loops,
                        uv=np.stack([uv[:, 0], 1 - uv[:, 1]], 1), pin=pin, slack=slack, near=near, piece=piece, inv=inv, low=len(X0))
    print("fini", gender, outfit, "%.1f s" % (time.time() - t0), flush=True)


# ---------------------------------------------------------------------------
# Des plis simulés aux cartes de relief et d'ombre
# ---------------------------------------------------------------------------
C_CODE = """
#include <math.h>
void etale(int nt, const int *T, const float *P, int k, const float *A, int W, int H, float *out, unsigned char *seen) {
  for (int t = 0; t < nt; t++) {
    int i0 = T[3*t], i1 = T[3*t+1], i2 = T[3*t+2];
    const float *a = P + 2*i0, *b = P + 2*i1, *c = P + 2*i2;
    float det = (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0]);
    if (fabsf(det) < 1e-9f) continue;
    int x0 = (int)floorf(fminf(a[0], fminf(b[0], c[0]))), x1 = (int)ceilf(fmaxf(a[0], fmaxf(b[0], c[0])));
    int y0 = (int)floorf(fminf(a[1], fminf(b[1], c[1]))), y1 = (int)ceilf(fmaxf(a[1], fmaxf(b[1], c[1])));
    if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > W-1) x1 = W-1; if (y1 > H-1) y1 = H-1;
    for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) {
      int q = y*W + x;
      if (seen[q]) continue;
      float px = x + .5f, py = y + .5f;
      float w0 = ((b[0]-px)*(c[1]-py) - (b[1]-py)*(c[0]-px)) / det, w1 = ((c[0]-px)*(a[1]-py) - (c[1]-py)*(a[0]-px)) / det, w2 = 1 - w0 - w1;
      if (w0 < -1e-3f || w1 < -1e-3f || w2 < -1e-3f) continue;
      seen[q] = 1;
      for (int j = 0; j < k; j++) out[q*k+j] = w0*A[k*i0+j] + w1*A[k*i1+j] + w2*A[k*i2+j];
    }
  }
}
"""
_lib = None


def spread(T, UV, A, size):
    """Étale des valeurs de sommets dans l'image de la texture. Renvoie (image, texels touchés)."""
    global _lib
    if _lib is None:
        d = tempfile.mkdtemp()
        open(d + "/r.c", "w").write(C_CODE)
        subprocess.run(["gcc", "-O3", "-shared", "-fPIC", d + "/r.c", "-o", d + "/r.so", "-lm"], check=True)
        _lib = ctypes.CDLL(d + "/r.so")
    T, P, A = np.ascontiguousarray(T, np.int32), np.ascontiguousarray(UV * size, np.float32), np.ascontiguousarray(A, np.float32)
    out, seen = np.zeros((size, size, A.shape[1]), np.float32), np.zeros((size, size), np.uint8)
    ptr = lambda a, t: a.ctypes.data_as(ctypes.POINTER(t))
    _lib.etale(len(T), ptr(T, ctypes.c_int), ptr(P, ctypes.c_float), A.shape[1], ptr(A, ctypes.c_float), size, size, ptr(out, ctypes.c_float), ptr(seen, ctypes.c_ubyte))
    return out, seen > 0


def bleed(img, mask, far=14):
    """La couleur déborde autour des morceaux : pas de liseré quand la texture est réduite."""
    d, i = distance_transform_edt(~mask, return_indices=True)
    out = img[i[0], i[1]]
    return np.where((d < far)[..., None], out, img) if img.ndim == 3 else np.where(d < far, out, img)


def triangles(quads):
    return np.concatenate([quads[:, [0, 1, 2]], quads[quads[:, 3] >= 0][:, [0, 2, 3]]])


def normals(X, T):
    n = np.cross(X[T[:, 1]] - X[T[:, 0]], X[T[:, 2]] - X[T[:, 0]])
    N = np.zeros_like(X)
    for k in range(3):
        np.add.at(N, T[:, k], n)
    return ch.unit(N)


def relax(X, T, times, fixed=None):
    """Lissage : chaque point rejoint ses voisins ; un bord ne suit que le bord."""
    e = np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]])
    e = np.sort(e, 1)
    u, c = np.unique(e, axis=0, return_counts=True)
    rim = np.zeros(len(X), bool)
    rim[u[c == 1].ravel()] = True
    edge = np.concatenate([np.c_[u, c], np.c_[u[:, ::-1], c]])
    edge = edge[~rim[edge[:, 0]] | (edge[:, 2] == 1)]
    W = coo_matrix((np.ones(len(edge)), (edge[:, 0], edge[:, 1])), (len(X), len(X))).tocsr()
    many = np.maximum(np.asarray(W.sum(1)).ravel(), 1)[:, None]
    alone = np.asarray(W.sum(1)).ravel() == 0
    for _ in range(times):
        Y = X * 0.5 + (W @ X) / many * 0.5
        Y[alone] = X[alone]
        if fixed is not None:
            Y = Y + (X - Y) * fixed[:, None]
        X = Y
    return X


def tangents(X, N, UV, T):
    e1, e2 = X[T[:, 1]] - X[T[:, 0]], X[T[:, 2]] - X[T[:, 0]]
    d1, d2 = UV[T[:, 1]] - UV[T[:, 0]], UV[T[:, 2]] - UV[T[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    k = np.sign(det)[:, None]
    du, dv = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * k, (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * k
    A, B = np.zeros_like(X), np.zeros_like(X)
    for j in range(3):
        np.add.at(A, T[:, j], du)
        np.add.at(B, T[:, j], dv)
    A = ch.unit(A - N * ch.dot(A, N))
    return A, -ch.unit(B - N * ch.dot(B, N))           # Godot : le second axe monte dans l'image


def bake(sim, g, size, scale):
    """Points du vêtement déplacés, pentes des plis dans le repère de la texture, ombre des creux. « scale » : mètres par unité."""
    low, inv = int(sim["low"]), sim["inv"]
    quads, loops = sim["quads"], sim["loops"]
    TH = triangles(quads)
    rough = sim["out"].astype(float)
    calm = relax(rough, TH, 14, np.clip(sim["pin"], 0, 1) * (sim["near"] < 0.02))
    calm += normals(calm, TH) * np.maximum(((rough - calm) * normals(calm, TH)).sum(1), 0)[:, None] * 0.5      # lisser ne doit pas rentrer dans la peau
    L = calm[:low][inv]
    t = inv[g["T"]]
    good = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])
    N = normals(calm[:low], t[good])[inv]
    A, B = tangents(L, N, g["UV"], g["T"])
    base, seen = spread(g["T"], g["UV"], np.concatenate([L, N, A, B], 1), size)
    corners = triangles(loops)
    vertex = np.zeros(int(loops.max()) + 1, int)
    vertex[loops[loops >= 0]] = quads[loops >= 0]
    NH = normals(sim["out"], TH)
    fine, seen2 = spread(corners, sim["uv"], np.concatenate([sim["out"][vertex], NH[vertex]], 1), size)
    mask = seen & seen2
    n = ch.unit(fine[..., 3:6])
    part = lambda k: (n * base[..., k:k + 3]).sum(2)
    deep = np.maximum(part(3), 0.30)
    slope = np.stack([part(6) / deep, part(9) / deep], 2) * mask[..., None]
    h = ((fine[..., :3] - base[..., :3]) * base[..., 3:6]).sum(2) * mask
    shade = np.ones((size, size), np.float32)
    for wide, most in ((0.010, 0.0035), (0.030, 0.0080)):
        q = wide / scale * size
        soft = gaussian_filter(h, q) / np.maximum(gaussian_filter(mask.astype(np.float32), q), 1e-3)
        shade *= 1 - 0.42 * np.clip((soft - h) / most, 0, 1)
    return L, N, np.clip(slope, -1.6, 1.6), np.where(mask, shade, 1.0), mask


class Patch:
    """Retouche un modèle déjà fabriqué : mêmes points, valeurs changées ou ajoutées."""

    def __init__(self, path):
        raw = open(path, "rb").read()
        n = struct.unpack_from("<I", raw, 12)[0]
        self.doc, self.blob = json.loads(raw[20:20 + n]), bytearray(raw[28 + n:])

    def put(self, i, a):
        q = self.doc["accessors"][i]
        v = self.doc["bufferViews"][q["bufferView"]]
        at = v.get("byteOffset", 0) + q.get("byteOffset", 0)
        data = np.ascontiguousarray(a, ch.TYPES[q["componentType"]]).tobytes()
        self.blob[at:at + len(data)] = data
        if "min" in q:
            q["min"], q["max"] = a.min(0).tolist(), a.max(0).tolist()

    def add(self, a, kind):
        self.blob += b"\0" * (-len(self.blob) % 4)
        data = np.ascontiguousarray(a, np.float32).tobytes()
        self.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(self.blob), "byteLength": len(data)})
        self.blob += data
        self.doc["accessors"].append({"bufferView": len(self.doc["bufferViews"]) - 1, "componentType": 5126, "count": len(a), "type": kind,
                                      "min": a.min(0).tolist(), "max": a.max(0).tolist()})
        return len(self.doc["accessors"]) - 1

    def save(self, path):
        self.blob += b"\0" * (-len(self.blob) % 4)
        self.doc["buffers"][0]["byteLength"] = len(self.blob)
        text = json.dumps(self.doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(self.blob)) + struct.pack("<II", len(text), 0x4E4F534A) + text
                    + struct.pack("<II", len(self.blob), 0x004E4942) + bytes(self.blob))


def joints(model):
    """Place de chaque os, au repos."""
    skin = model.doc["skins"][0]
    m = model.read(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    return {model.doc["nodes"][j]["name"]: np.linalg.inv(m[i])[:3, 3] for i, j in enumerate(skin["joints"])}


def weights(model, name):
    """Poids de chaque os sur chaque point (tableau plein)."""
    out = []
    for p in model.doc["meshes"][model.nodes[name]]["primitives"]:
        J, W = model.read(p["attributes"]["JOINTS_0"]).astype(int), model.read(p["attributes"]["WEIGHTS_0"]).astype(float)
        w = np.zeros((len(J), len(model.doc["skins"][0]["joints"])))
        for k in range(4):
            np.add.at(w, (np.arange(len(J)), J[:, k]), W[:, k])
        out.append(w)
    return np.concatenate(out)


def limbs(model):
    """Second jeu de coordonnées de la peau : le long de l'avant-bras (0 au coude, 1 au poignet, au-delà sur la main), puis la minceur
    (oreilles, ailes du nez, doigts : la lumière les traverse)."""
    body, bone = model.mesh("body"), joints(model)
    X = body["X"]
    w = weights(model, "body")
    names = [model.doc["nodes"][j]["name"] for j in model.doc["skins"][0]["joints"]]
    arm = np.zeros(len(X))
    thin = np.zeros(len(X))
    for side in ("Left", "Right"):
        elbow, wrist = bone[side + "ForeArm"], bone[side + "Hand"]
        d = wrist - elbow
        own = w[:, [names.index(side + b) for b in ("ForeArm", "Hand", "FingerBase", "HandFinger1")] + [names.index(side[0] + "Thumb")]].sum(1) > 0.45
        arm = np.where(own, np.clip(((X - elbow) @ d) / (d @ d), 0, 1.7), arm)
        thin = np.maximum(thin, 0.55 * np.clip(w[:, [names.index(side + "HandFinger1"), names.index(side[0] + "Thumb")]].sum(1), 0, 1))
    eyes = model.mesh("eyes")["X"]
    eye = eyes[eyes[:, 0] > 0].mean(0)
    size = eye[1] / 1.675
    head = X[:, 1] > eye[1] - 0.14 * size
    wide = np.abs(X[:, 0])
    ear = head * ch.smooth(0.074, 0.086, wide / size) * ch.smooth(0.075, 0.050, np.abs(X[:, 1] - eye[1] + 0.015) / size) * ch.smooth(0.03, 0.00, X[:, 2] - eye[2] + 0.075)
    tip = X[head & (wide < 0.01)]
    tip = tip[tip[:, 2].argmax()]
    nose = np.exp(-(np.linalg.norm((X - tip) * np.array([1.0, 1.0, 0.8]), axis=1) / (0.020 * size)) ** 2) * 0.6
    return np.stack([arm, np.clip(np.maximum(np.maximum(thin, ear), nose * head), 0, 1)], 1)


def face(model, source, dest, gender, patch, mesh):
    """Zones du visage (rouge : sang sous la peau, vert : peau grasse, bleu : ombre bleutée de la barbe et des cernes), et deux
    curseurs d'expression : sourcils froncés, sourcils inquiets. Transparence de l'image : où poussent les cheveux."""
    body, eyes = model.mesh("body"), model.mesh("eyes")["X"]
    X, UV, T = body["X"], body["UV"].astype(float), body["T"]
    eye = eyes[eyes[:, 0] > 0].mean(0)
    k = eye[1] / 1.675
    p = (X - eye * np.array([0, 1, 1])) / k
    p[:, 0] = np.abs(p[:, 0])
    spot = lambda x, y, rx, ry: np.exp(-((p[:, 0] - x) / rx) ** 2 - ((p[:, 1] - y) / ry) ** 2) * ch.smooth(-0.080, -0.035, p[:, 2])
    middle = np.nonzero((p[:, 0] < 0.01) & (p[:, 1] < 0.0) & (p[:, 1] > -0.07))[0]
    tip = p[middle[p[middle, 2].argmax()]]
    nose = np.exp(-(np.linalg.norm((p - tip) * np.array([1, 1, 0.7]), axis=1) / 0.018) ** 2)
    ear = limbs(model)[:, 1] * (p[:, 0] > 0.06) * (p[:, 1] > -0.12)
    blood = 0.80 * spot(0.048, -0.046, 0.022, 0.018) + 0.90 * nose + 0.85 * ear + 0.35 * spot(0.0, -0.135, 0.020, 0.012)
    oil = spot(0.0, 0.058, 0.036, 0.024) + nose + spot(0.0, -0.018, 0.009, 0.030) + 0.7 * spot(0.0, -0.135, 0.018, 0.014)
    tired = 0.9 * spot(0.031, -0.020, 0.016, 0.0065)
    own = (UV[T][:, :, 0] < 0.375).all(1)
    size = 512
    img, mask = spread(T[own], UV / np.array([0.375, 1.0]), np.stack([blood, oil, tired], 1), size)
    if gender == "male":
        beard = np.asarray(Image.open(f"{source}/textures/poils_male_barbe.png").convert("RGB").resize((size, size), Image.BOX), np.float32)[..., 0] / 255
        img[..., 2] += 0.60 * np.clip(gaussian_filter(beard, 5) * 1.6, 0, 1)
    hair = np.asarray(Image.open(f"{source}/textures/poils_{gender}_ras.png").convert("RGB").resize((size, size), Image.BOX), np.float32)[..., 0] / 255
    img = np.dstack([gaussian_filter(bleed(img, mask), (1.5, 1.5, 0)), np.clip(gaussian_filter(hair, 4) * 3.2 - 0.12, 0, 1)])
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(f"{dest}/textures/zones_{gender}.png", optimize=True)
    s = np.sign(X[:, 0]) * ch.smooth(0.0, 0.006, p[:, 0])
    inner = spot(0.017, 0.022, 0.013, 0.013)
    moves = {"fronce": np.stack([-s * 0.0032 * inner, -0.0046 * inner - 0.0024 * spot(0.036, 0.024, 0.014, 0.011), 0 * inner], 1),
             "inquiet": np.stack([-s * 0.0014 * inner, 0.0068 * inner - 0.0024 * spot(0.048, 0.024, 0.013, 0.012), 0 * inner], 1)}
    for name, d in moves.items():
        mesh["primitives"][0]["targets"].append({"POSITION": patch.add((d * k).astype(np.float32), "VEC3"), "NORMAL": patch.add(np.zeros_like(X, np.float32), "VEC3")})
        mesh["extras"]["targetNames"].append(name)
        if "weights" in mesh:
            mesh["weights"].append(0.0)


def cook(source, dest, sims):
    """Range les plis dans les modèles et les textures des tenues."""
    density = json.load(open(f"{source}/tissus.json"))
    for gender in ("male", "female"):
        model, patch = ch.Model(f"{source}/{gender}.glb"), Patch(f"{source}/{gender}.glb")
        prim = patch.doc["meshes"][model.nodes["body"]]["primitives"]
        assert len(prim) == 1
        prim[0]["attributes"]["TEXCOORD_1"] = patch.add(limbs(model).astype(np.float32), "VEC2")
        face(model, source, dest, gender, patch, patch.doc["meshes"][model.nodes["body"]])
        for outfit in density[gender]:
            sim = np.load(f"{sims}/{gender}_{outfit}.npz")
            g = model.mesh("outfit_" + outfit)
            color, relief = (Image.open(f"{source}/textures/cloth_{gender}_{outfit}{k}.jpg").convert("RGB") for k in ("", "_nor"))
            size = color.size[0]
            L, N, slope, shade, mask = bake(sim, g, size, float(np.mean(density[gender][outfit])))
            at = 0
            for p in patch.doc["meshes"][model.nodes["outfit_" + outfit]]["primitives"]:
                a = p["attributes"]
                count = patch.doc["accessors"][a["POSITION"]]["count"]
                if outfit not in LAYERED:
                    patch.put(a["POSITION"], L[at:at + count].astype(np.float32))
                    patch.put(a["NORMAL"], N[at:at + count].astype(np.float32))
                at += count
            c = np.asarray(color, np.float32) / 255
            r = np.asarray(relief.resize((size, size)), np.float32) / 255 * 2 - 1
            slope, shade = bleed(slope, mask), bleed(shade, mask)
            r[..., :2] = np.clip(r[..., :2] * 0.9 + slope * 1.3 / 1.25, -0.99, 0.99)
            c[..., 1] *= shade ** 1.3
            Image.fromarray((np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8)).save(f"{dest}/textures/cloth_{gender}_{outfit}.jpg", quality=93)
            r[..., 2] = np.sqrt(np.clip(1 - (r[..., :2] ** 2).sum(2), 0.05, 1))
            Image.fromarray(((r * 0.5 + 0.5) * 255 + 0.5).clip(0, 255).astype(np.uint8)).save(f"{dest}/textures/cloth_{gender}_{outfit}_nor.jpg", quality=93)
            print("[plis]", gender, outfit, size, "pente moyenne %.2f, ombre %.2f" % (np.abs(slope[mask]).mean(), shade[mask].mean()), flush=True)
        patch.save(f"{dest}/{gender}.glb")


if __name__ == "__main__":
    if sys.argv[1] == "simule":
        for name in sys.argv[3].split(","):
            simulate(sys.argv[2].rstrip("/"), *name.split(":"), sys.argv[4])
    elif sys.argv[1] == "cuit":
        cook(*[a.rstrip("/") for a in sys.argv[2:5]])
