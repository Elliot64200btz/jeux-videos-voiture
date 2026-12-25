"""Fabrique les personnages (homme et femme) du jeu avec MakeHuman (module MPFB, éléments CC0)
et leur donne des mouvements captés sur de vraies personnes (base Carnegie Mellon).

Usage : python3 make_people.py <éléments MakeHuman> <dossier BVH CMU> <dossier de sortie>
        [--preview <dossier>] [--only male|female]

Le module MPFB doit être installé comme extension Blender « user_default.mpfb ».
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

import peau

ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
ASSETS, BVH_DIR, OUT = ARGS[0], ARGS[1], ARGS[2]
FABRICS = os.path.join(os.path.dirname(os.path.dirname(ASSETS.rstrip("/"))), "tissus_ph")     # trames Poly Haven
PREVIEW = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else None
ONLY = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else None

# tenue -> (dossier MakeHuman, chaussures)
OUTFITS = {                                  # même ordre que dans scripts/people/humanoid.gd
    "male": {"tshirt": ("male_casualsuit06", "shoes02"), "chemise": ("male_casualsuit01", "shoes04"),
             "veste": ("male_casualsuit05", "shoes04"), "salopette": ("male_worksuit01", "shoes03"),
             "rayee": ("male_casualsuit03", "shoes01"), "manches": ("male_casualsuit02", "shoes01"),
             "costume": ("male_elegantsuit01", "shoes04")},
    "female": {"tshirt": ("female_casualsuit01", "shoes05"), "chemise": ("female_elegantsuit01", "shoes04"),
               "veste": ("male_casualsuit05", "shoes06"), "salopette": ("male_worksuit01", "shoes03"),
               "sport": ("female_sportsuit01", "shoes05"), "short": ("female_casualsuit02", "shoes05"),
               "costume": ("male_elegantsuit01", "shoes06")},
}
HAIRS = {"male": ["short01", "short02", "short04", "afro01", "long01", "ponytail01"],
         "female": ["short03", "bob01", "long01", "ponytail01", "afro01", "braid01"]}
BROWS = {"male": ["eyebrow001", "eyebrow009", "eyebrow010", "eyebrow008"],
         "female": ["eyebrow006", "eyebrow010", "eyebrow008", "eyebrow004"]}
FPS = 30.0
TARGETS = os.path.expanduser("~/.config/blender/5.3/extensions/user_default/mpfb/data/targets/head")

# os de la capture -> os du squelette
BONE_MAP_EXTRA = {"LeftHandFinger1": "LeftHandIndex1", "RightHandFinger1": "RightHandIndex1"}
# os dont l'orientation de repos doit être alignée sur la pose en T de la capture
ALIGN = {"LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg"}
# doigts : la capture ne les enregistre pas, ils suivent la main
FINGERS = {"LeftFingerBase", "LeftHandFinger1", "LThumb", "RightFingerBase", "RightHandFinger1", "RThumb"}

CLIPS = {
    # nom : (fichier, type, réglages)
    "walk": ("07_01", "cycle", {"min_gap": 0.7}),
    "walk_slow": ("07_04", "cycle", {"min_gap": 0.8}),
    "run": ("09_01", "cycle", {"min_gap": 0.45}),
    "idle": ("77_02", "still", {"seconds": 6.0}),
    "idle2": ("18_08", "still", {"seconds": 5.5, "start": 300}),
    "talk": ("18_08", "busy", {"seconds": 6.0, "start": 1290}),     # gestes à hauteur de poitrine, buste stable
    "wave": ("141_16", "full", {}),
}


def log(*a):
    print("[gens]", *a, flush=True)


def enable_addons():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
    bpy.ops.preferences.addon_enable(module="io_anim_bvh")


# ---------------------------------------------------------------------------
# Mouvements
# ---------------------------------------------------------------------------

def import_bvh(name):
    bpy.ops.import_anim.bvh(filepath=f"{BVH_DIR}/{name}.bvh", global_scale=0.056444, axis_forward="-Z",
                            axis_up="Y", rotate_mode="QUATERNION", update_scene_fps=False,
                            update_scene_duration=False)
    return bpy.context.object


class Clip:
    """Échantillons d'une capture : rotations monde de chaque os et position du bassin."""

    def __init__(self, name):
        src = import_bvh(name)
        act = src.animation_data.action
        first, last = int(act.frame_range[0]), int(act.frame_range[1])
        scene = bpy.context.scene
        mw = src.matrix_world
        names = [b.name for b in src.pose.bones]
        self.rot, self.hips, self.feet = [], [], []
        for f in range(first, last + 1):
            scene.frame_set(f)
            self.rot.append({n: (mw @ src.pose.bones[n].matrix).to_quaternion() for n in names})
            self.hips.append(mw @ src.pose.bones["Hips"].head)
            self.feet.append(((mw @ src.pose.bones["LeftFoot"].head).copy(),
                              (mw @ src.pose.bones["RightFoot"].head).copy()))
        dirs = {}
        scene.frame_set(first)
        for n in names:
            pb = src.pose.bones[n]
            dirs[n] = ((mw @ pb.tail) - (mw @ pb.head)).normalized()
        self.ref_dirs = dirs
        self.ref_rot = self.rot[0]
        # le coude se plie toujours autour du même axe : on le retrouve dans la capture elle-même
        self.hinge = {}
        for side in ("Left", "Right"):
            arm, fore = side + "Arm", side + "ForeArm"
            total = Vector((0, 0, 0))
            for rot in self.rot[::6]:
                turned = rot[arm] @ self.ref_rot[arm].inverted()
                bent = rot[fore] @ self.ref_rot[fore].inverted()
                total += turned.inverted() @ (turned @ dirs[arm]).cross(bent @ dirs[fore])
            self.hinge[side] = total.normalized()
        self.ref_hips = self.hips[0].copy()
        bpy.data.objects.remove(src, do_unlink=True)

    def facing_fix(self, a, b):
        """Comme yaw_fix, pour une pose sur place : orientation moyenne du bassin."""
        total = Vector((0, 0, 0))
        for i in range(a, b, 10):
            d = self.rot[i]["Hips"] @ self.ref_rot["Hips"].inverted() @ Vector((0, -1, 0))
            total += Vector((d.x, d.y, 0)).normalized()
        return total.normalized().rotation_difference(Vector((0, -1, 0)))

    def yaw_fix(self, a, b):
        """Rotation qui ramène le déplacement moyen vers l'avant du personnage (-Y)."""
        d = self.hips[b] - self.hips[a]
        d.z = 0.0
        if d.length < 0.3:
            # personnage immobile : on utilise l'orientation du bassin
            hips = self.rot[a]["Hips"] @ self.ref_rot["Hips"].inverted()
            d = hips @ Vector((0, -1, 0))
            d.z = 0.0
        return d.normalized().rotation_difference(Vector((0, -1, 0)))


def motion_energy(clip, i):
    total = 0.0
    for n in ("LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftUpLeg", "RightUpLeg", "Spine", "Head"):
        total += clip.rot[i][n].rotation_difference(clip.rot[i - 1][n]).angle
    return total


def posture_penalty(clip, i):
    """0 pour une attente naturelle : bras le long du corps, tête droite."""
    down = Vector((0, 0, -1))
    total = 0.0
    for n in ("LeftArm", "RightArm", "LeftForeArm", "RightForeArm"):
        delta = clip.rot[i][n] @ clip.ref_rot[n].inverted()
        total += 1.0 - (delta @ clip.ref_dirs[n]).dot(down)
    hips = clip.rot[i]["Hips"] @ clip.ref_rot["Hips"].inverted()
    head = clip.rot[i]["Head"] @ clip.ref_rot["Head"].inverted()
    forward = Vector((0, -1, 0))
    total += 2.0 * (1.0 - (hips @ forward).dot(head @ forward))
    return total


def pick_frames(clip, kind, opts):
    """Renvoie (début, fin, fondu) en images de la capture (120 images par seconde)."""
    n = len(clip.rot)
    if kind == "full":
        return 1, n - 1, 0
    if kind == "cycle":
        fix = clip.yaw_fix(1, n - 1)
        gap = int(opts["min_gap"] * 120)
        # appuis : instants où un pied est le plus en avant du bassin (gauche, sinon droit)
        for foot in (0, 1):
            fwd = [-(fix @ (clip.feet[i][foot] - clip.hips[i])).y for i in range(n)]
            smooth = [sum(fwd[max(0, i - 4):i + 5]) / len(fwd[max(0, i - 4):i + 5]) for i in range(n)]
            peaks = []
            for i in range(8, n - 8):
                if smooth[i] >= max(smooth[i - 8:i + 9]) and smooth[i] > 0.15:
                    if not peaks or i - peaks[-1] > gap:
                        peaks.append(i)
            log("  appuis aux images", peaks, "(pied droit)" if foot else "(pied gauche)")
            if len(peaks) < 2:
                continue
            for k in range(len(peaks) - 1):
                a, b = peaks[k], peaks[k + 1]
                blend = min(12, n - 1 - b)
                if blend >= 6:
                    return a, b, blend
            return peaks[-2], peaks[-1], 0
        raise RuntimeError("pas de cycle de marche")
    length = int(opts["seconds"] * 120)
    blend = 60
    if "start" in opts:
        return opts["start"], opts["start"] + length, blend
    if kind == "still":
        length = min(length, n - 200)
    energy = [0.0] + [motion_energy(clip, i) for i in range(1, n)]
    prefix = [0.0]
    for e in energy:
        prefix.append(prefix[-1] + e)
    best, best_score = 120, None
    for a in range(120, n - length - blend - 1, 15):
        total = prefix[a + length] - prefix[a]
        # « still » : la fenêtre la plus calme et la plus naturelle ; « busy » : la plus animée sans excès
        if kind == "still":
            penalties = [posture_penalty(clip, i) for i in range(a, a + length, 20)]
            score = total * 0.05 + sum(penalties) / len(penalties) + max(penalties) * 0.7
        else:
            score = abs(total - 2.2 * opts["seconds"] * 120 * 0.01)
        if best_score is None or score < best_score:
            best, best_score = a, score
    return best, best + length, blend


def extract(clip, kind, opts):
    """Liste d'échantillons (rotations, position du bassin) à 30 images par seconde."""
    a, b, blend = pick_frames(clip, kind, opts)
    frames = []
    step = 120.0 / FPS
    count = max(2, int(round((b - a) / step)))
    step = (b - a) / count
    in_place = kind == "cycle"
    if kind == "cycle":
        fix = clip.yaw_fix(a, b)
    else:
        fix = clip.facing_fix(a, b)
    travel = clip.hips[b] - clip.hips[a]
    speed = Vector((travel.x, travel.y, 0)).length / ((b - a) / 120.0)
    for k in range(count):
        t = k * step
        i = a + t
        rot, hips, feet = sample(clip, i)
        if blend and t < blend * 1.0:
            w = t / blend
            w = w * w * (3 - 2 * w)
            rot2, hips2, feet2 = sample(clip, b + t)
            rot = {n: rot2[n].slerp(rot[n], w) for n in rot}
            hips2 = hips2 - travel if in_place else hips2
            hips = hips2.lerp(hips, w)
            feet = [f2 - travel if in_place else f2 for f2 in feet2]
        if in_place:
            hips = hips - travel * (t / (b - a))
        frames.append((rot, hips))
    mean = Vector((0, 0, 0))
    for _, h in frames:
        mean += h
    mean /= len(frames)
    out = []
    for rot, h in frames:
        offset = fix @ Vector((h.x - mean.x, h.y - mean.y, 0))
        offset.z = h.z - clip.ref_hips.z
        out.append(({n: fix @ q for n, q in rot.items()}, offset))
    return out, speed


def sample(clip, i):
    i0 = int(math.floor(i))
    i1 = min(i0 + 1, len(clip.rot) - 1)
    f = i - i0
    rot = {n: clip.rot[i0][n].slerp(clip.rot[i1][n], f) for n in clip.rot[i0]}
    hips = clip.hips[i0].lerp(clip.hips[i1], f)
    feet = [clip.feet[i0][k].lerp(clip.feet[i1][k], f) for k in range(2)]
    return rot, hips, feet


def axes(direction, side):
    """Orientation d'un repère : le long de l'os, puis vers un côté donné."""
    d = Vector(direction).normalized()
    s = Vector(side)
    s = (s - d * s.dot(d)).normalized()
    return Matrix((d, s, d.cross(s))).transposed().to_quaternion()


class Retarget:
    def __init__(self, rig, palms):
        self.rig = rig
        self.palms = palms                   # côté -> (direction de la main, direction de la paume)
        self.order = []

        def walk(bone):
            self.order.append(bone.name)
            for c in bone.children:
                walk(c)

        for b in rig.data.bones:
            if b.parent is None:
                walk(b)
        self.rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
        self.rest_rot = {n: m.to_quaternion() for n, m in self.rest.items()}
        self.leg = rig.data.bones["Hips"].head_local.z
        head = lambda n: rig.data.bones[n].head_local
        self.way = {}
        for side in ("Left", "Right"):
            self.way[side + "Arm"] = (head(side + "ForeArm") - head(side + "Arm")).normalized()
            self.way[side + "ForeArm"] = (head(side + "Hand") - head(side + "ForeArm")).normalized()

    def lower_body(self, name):
        bone = self.rig.data.bones[name]
        while bone is not None:
            if bone.name in ("LHipJoint", "RHipJoint"):
                return True
            bone = bone.parent
        return name == "Hips"

    def target_refs(self, clip):
        refs = {}
        for n in self.order:
            src = BONE_MAP_EXTRA.get(n, n)
            q = self.rest_rot[n]
            if n in ALIGN and src in clip.ref_dirs:
                b = self.rig.data.bones[n]
                d = (b.tail_local - b.head_local).normalized()
                q = d.rotation_difference(clip.ref_dirs[src]) @ q
            refs[n] = q
        # bras : l'acteur est en T, les coudes se plient vers l'avant et les paumes regardent le sol
        for side in ("Left", "Right"):
            arm, fore, hand = side + "Arm", side + "ForeArm", side + "Hand"
            self.aim(refs, arm, clip.ref_dirs[arm], clip.hinge[side])
            self.aim(refs, fore, clip.ref_dirs[fore], clip.hinge[side])
            self.aim(refs, hand, clip.ref_dirs[fore], (0, 0, -1))
        return refs

    def aim(self, world, name, direction, side):
        """Oriente un os du bras : sa direction, et l'axe du coude ou la paume."""
        which = "Left" if name.startswith("Left") else "Right"
        if name.endswith("Hand"):
            rest = axes(*self.palms[which])
        else:
            rest = axes(self.way[name], self.way[which + "Arm"].cross(self.way[which + "ForeArm"]))
        world[name] = axes(direction, side) @ rest.inverted() @ self.rest_rot[name]

    def loosen_shoulders(self, world):
        """Clavicules : basses quand les bras pendent, elles montent quand le bras se lève."""
        chest = world["Spine1"] @ self.rest_rot["Spine1"].inverted()
        for side, s in (("Left", 1.0), ("Right", -1.0)):
            arm = chest.inverted() @ world[side + "Arm"] @ self.rest_rot[side + "Arm"].inverted() @ self.way[side + "Arm"]
            raised = math.degrees(math.acos(max(-1.0, min(1.0, -arm.z))))
            t = max(0.0, min(1.0, (raised - 15.0) / 110.0))
            drop = 8.0 - 30.0 * t * t * (3.0 - 2.0 * t)
            world[side + "Shoulder"] = chest @ Quaternion((0, 1, 0), math.radians(drop) * s) @ self.rest_rot[side + "Shoulder"]

    def settle_stance(self, frames):
        """Debout sur place : pieds à la largeur du bassin et sous le corps, sans changer le mouvement."""
        bones = self.rig.data.bones
        gap, lean = 0.0, 0.0
        for world, _offset in frames:
            total = bones["LeftUpLeg"].head_local - bones["RightUpLeg"].head_local
            for side, s in (("Left", 1.0), ("Right", -1.0)):
                for a, b in (("UpLeg", "Leg"), ("Leg", "Foot")):
                    step = world[side + a] @ self.rest_rot[side + a].inverted() @ (bones[side + b].head_local - bones[side + a].head_local)
                    total += s * step
                    lean -= step.y / len(frames) * 0.5
            gap += abs(total.x) / len(frames)
        inward = math.atan(max(0.0, gap / self.leg - 0.28) * 0.5)
        forward = math.atan(max(-0.12, min(0.12, -0.035 - lean / self.leg)))          # chevilles 3 cm derrière les hanches
        log("  écart des pieds %.2f m (%.1f° par jambe), pieds %.2f m devant les hanches (%.1f°)" % (gap, math.degrees(inward), lean, math.degrees(forward)))
        for world, _offset in frames:
            for side, s in (("Left", 1.0), ("Right", -1.0)):
                for n in (side + "UpLeg", side + "Leg"):
                    world[n] = Quaternion((1, 0, 0), -forward) @ Quaternion((0, 1, 0), inward * s) @ world[n]

    def world_from_clip(self, clip, frames):
        refs = self.target_refs(clip)
        ratio = self.leg / max(clip.ref_hips.z, 0.5)
        out = []
        for rot, offset in frames:
            world = {}
            for n in self.order:
                src = BONE_MAP_EXTRA.get(n, n)
                if src in rot and n not in FINGERS:
                    delta = rot[src] @ clip.ref_rot[src].inverted()
                    world[n] = delta @ refs[n]
                else:
                    world[n] = None
            self.loosen_shoulders(world)
            out.append((world, offset * ratio))
        return out

    def basis(self, world, offset):
        """Convertit les orientations monde voulues en rotations locales des os."""
        pose = {}
        local = {}
        hips_loc = Vector((0, 0, 0))
        for n in self.order:
            bone = self.rig.data.bones[n]
            if bone.parent is None:
                parent_pose = None
                base = self.rest_rot[n]
            else:
                p = bone.parent.name
                base = pose[p] @ self.rest_rot[p].inverted() @ self.rest_rot[n]
            want = world.get(n)
            if want is None:
                want = base
            q = base.inverted() @ want
            q.normalize()
            local[n] = q
            pose[n] = want
            if n == "Hips" and parent_pose is None:
                hips_loc = self.rest_rot[n].inverted() @ offset
        return local, hips_loc, pose

    def places(self, pose, offset):
        """Position de chaque articulation pour une pose (cinématique directe)."""
        pos = {}
        for n in self.order:
            bone = self.rig.data.bones[n]
            if bone.parent is None:
                pos[n] = bone.head_local + offset
            else:
                p = bone.parent.name
                rel = self.rest_rot[p].inverted() @ (bone.head_local - self.rig.data.bones[p].head_local)
                pos[n] = pos[p] + pose[p] @ rel
        return pos

    def foot_height(self, pose, offset):
        """Hauteur du pied le plus bas."""
        pos = self.places(pose, offset)
        return min(pos["LeftFoot"].z, pos["RightFoot"].z)

    def plant_feet(self, frames):
        """Debout sur place : les deux semelles sur le même sol, genoux pliés juste ce qu'il faut."""
        rest_h = self.rig.data.bones["LeftFoot"].head_local.z
        rows, ground = [], None
        for world, offset in frames:
            pos = self.places(self.basis(world, offset)[2], offset)
            row = {}
            for side in ("Left", "Right"):
                hip, knee, ankle = pos[side + "UpLeg"], pos[side + "Leg"], pos[side + "Foot"]
                toes = world[side + "Foot"] @ self.rest_rot[side + "Foot"].inverted() @ Vector((0, -1, 0))
                want = rest_h + (-0.14 * toes.z if toes.z < 0 else 0.05 * toes.z)          # talon levé, ou pointe levée
                reach = ((knee - hip).length + (ankle - knee).length) * 0.998
                flat = Vector((ankle.x - hip.x, ankle.y - hip.y, 0)).length
                lowest = hip.z - math.sqrt(max(reach * reach - flat * flat, 0.0))
                ground = lowest - want if ground is None else max(ground, lowest - want)
                row[side] = (hip, knee, ankle, want, reach)
            rows.append(row)
        moved = 0.0
        for (world, _offset), row in zip(frames, rows):
            ahead = world["Hips"] @ self.rest_rot["Hips"].inverted() @ Vector((0, -1, 0))
            for side, (hip, knee, ankle, want, reach) in row.items():
                goal = Vector((ankle.x, ankle.y, ground + want))
                moved = max(moved, abs(goal.z - ankle.z))
                a, b = (knee - hip).length, (ankle - knee).length
                old, new = (ankle - hip).normalized(), (goal - hip).normalized()
                d = min((goal - hip).length, reach)
                bend = (knee - hip) - old * old.dot(knee - hip)
                if bend.length < 0.004 or bend.dot(ahead) < 0:
                    bend = ahead.copy()
                bend = (bend - new * new.dot(bend)).normalized()
                c = max(-1.0, min(1.0, (a * a + d * d - b * b) / (2 * a * d)))
                knee2 = hip + new * (a * c) + bend * (a * math.sqrt(1 - c * c))
                ankle2 = hip + new * d
                world[side + "UpLeg"] = (knee - hip).rotation_difference(knee2 - hip) @ world[side + "UpLeg"]
                world[side + "Leg"] = (ankle - knee).rotation_difference(ankle2 - knee2) @ world[side + "Leg"]
        log("  semelles posées : chevilles déplacées de %.1f cm au plus" % (moved * 100))

    def write_action(self, name, world_frames, ground=True):
        rig = self.rig
        rest_foot = min(rig.data.bones["LeftFoot"].head_local.z, rig.data.bones["RightFoot"].head_local.z)
        solved = [self.basis(w, o) + (o,) for w, o in world_frames]
        lift = 0.0
        if ground:
            lows = sorted(self.foot_height(pose, off) for _, _, pose, off in solved)
            lift = rest_foot - lows[int(len(lows) * 0.08)]
        action = bpy.data.actions.new(name)
        if rig.animation_data is None:
            rig.animation_data_create()
        rig.animation_data.action = action
        previous = {}
        hips = rig.pose.bones["Hips"]
        for k, (local, hips_loc, _pose, _off) in enumerate(solved):
            for n, q in local.items():
                pb = rig.pose.bones[n]
                pb.rotation_mode = "QUATERNION"
                if n in previous and q.dot(previous[n]) < 0:
                    q.negate()
                previous[n] = q.copy()
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=k + 1)
            hips.location = hips_loc + self.rest_rot["Hips"].inverted() @ Vector((0, 0, lift))
            hips.keyframe_insert("location", frame=k + 1)
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 1, action)
        rig.animation_data.action = None
        for pb in rig.pose.bones:
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)

    def pose_from_directions(self, directions):
        """Construit une pose à partir de directions voulues (repère Blender, avant = -Y)."""
        world = {}
        for n in self.order:
            if n not in directions:
                world[n] = None
            elif n.endswith("Hand"):
                self.aim(world, n, *directions[n])
            elif n.endswith("Arm"):
                side = n[:4] if n.startswith("Left") else n[:5]
                self.aim(world, n, directions[n], Vector(directions[side + "Arm"]).cross(Vector(directions[side + "ForeArm"])))
            else:
                bone = self.rig.data.bones[n]
                d = (bone.tail_local - bone.head_local).normalized()
                world[n] = d.rotation_difference(Vector(directions[n]).normalized()) @ self.rest_rot[n]
        self.loosen_shoulders(world)
        return world


def sitting_directions(hand_drop):
    """Position assise au volant : jambes vers les pédales, bras vers le volant."""
    d = {}
    for side, s in (("Left", 1.0), ("Right", -1.0)):
        d[side + "UpLeg"] = (0.14 * s, -0.97, 0.2)
        d[side + "Leg"] = (0.02 * s, -0.62, -0.78)
        d[side + "Foot"] = (0.04 * s, -0.95, -0.3)
        d[side + "Arm"] = (0.22 * s, -0.55, -0.80 - hand_drop)
        d[side + "ForeArm"] = (-0.22 * s, -0.95, 0.22)
        d[side + "Hand"] = ((-0.3 * s, -0.9, 0.25), (-1.0 * s, 0.1, -0.25))     # la main, puis la paume : tournée vers le volant
    d["LowerBack"] = (0.0, 0.26, 0.97)
    d["Spine"] = (0.0, 0.2, 0.98)
    d["Spine1"] = (0.0, 0.1, 0.99)
    d["Neck"] = (0.0, -0.12, 0.99)
    return d


def hand_frames(body):
    """Direction de chaque main et de sa paume, mesurées sur la peau (silhouette réglée, avant tout mouvement)."""
    import numpy as np
    keys = body.data.shape_keys.key_blocks
    n = len(body.data.vertices)

    def points(key):
        co = np.empty(n * 3)
        key.data.foreach_get("co", co)
        return co.reshape(-1, 3)

    co = points(keys[0])
    for key in keys[1:]:
        if key.value:
            co = co + key.value * (points(key) - points(key.relative_key))
    names = {g.index: g.name for g in body.vertex_groups if g.name.startswith("joint-") and ("finger" in g.name or "hand" in g.name)}
    cubes = {}
    for v in body.data.vertices:
        for g in v.groups:
            if g.group in names and g.weight > 0.5:
                cubes.setdefault(names[g.group], []).append(v.index)
    joint = lambda name: Vector(co[cubes["joint-" + name]].mean(0))
    out = {}
    for side, tag in (("Left", "l"), ("Right", "r")):
        middle = (joint(tag + "-finger-3-1") - joint(tag + "-hand")).normalized()
        palm = (joint(tag + "-finger-5-1") - joint(tag + "-finger-2-1")).cross(middle).normalized()
        if palm.dot((joint(tag + "-finger-3-4") - joint(tag + "-finger-3-1")).normalized() - middle) < 0:      # les doigts se plient vers la paume
            palm = -palm
        out[side] = (middle, palm)
        log("  main", side, [round(c, 2) for c in middle], "paume", [round(c, 2) for c in palm])
    return out


def animate(rig, gender, palms):
    ret = Retarget(rig, palms)
    speeds = {}
    for name, (file, kind, opts) in CLIPS.items():
        log(gender, "mouvement", name, file)
        clip = Clip(file)
        frames, speed = extract(clip, kind, opts)
        world = ret.world_from_clip(clip, frames)
        if kind in ("still", "busy"):
            ret.settle_stance(world)
            ret.plant_feet(world)
        if kind == "still":
            # au repos on regarde plutôt devant soi que ses pieds
            refs = ret.target_refs(clip)
            for pose, _offset in world:
                for n in ("Neck", "Neck1", "Head"):
                    if pose.get(n) is not None:
                        pose[n] = pose[n].slerp(refs[n], 0.65)
        if name == "idle":
            standing = world
        if name == "wave":
            # on garde les jambes de l'attente : seul le haut du corps fait signe
            world = [({n: (standing[k % len(standing)][0][n] if ret.lower_body(n) else q)
                       for n, q in pose.items()}, standing[k % len(standing)][1])
                     for k, (pose, _offset) in enumerate(world)]
        ret.write_action(name, world)
        speeds[name] = round(float(speed * ret.leg / max(clip.ref_hips.z, 0.5)), 3)
        log(gender, name, len(frames), "images, vitesse", speeds[name])
    drive = ret.pose_from_directions(sitting_directions(0.0))
    ret.write_action("drive", [(drive, Vector((0, 0, 0))), (drive, Vector((0, 0, 0)))], ground=False)
    return speeds


# ---------------------------------------------------------------------------
# Corps, vêtements, cheveux
# ---------------------------------------------------------------------------

def role_material(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    colors = {"skin": (0.6, 0.4, 0.3, 1), "eyes": (0.9, 0.9, 0.9, 1), "brows": (0.1, 0.07, 0.05, 1),
              "lashes": (0.05, 0.03, 0.02, 1), "hair": (0.12, 0.08, 0.05, 1), "cap": (0.1, 0.1, 0.3, 1)}
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = colors.get(name, (0.5, 0.5, 0.5, 1))
    return m


def set_material(ob, name):
    ob.data.materials.clear()
    ob.data.materials.append(role_material(name))
    for p in ob.data.polygons:
        p.material_index = 0


def islands(mesh):
    """Morceaux séparés d'un maillage (listes d'indices de faces)."""
    parent = list(range(len(mesh.vertices)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for p in mesh.polygons:
        root = find(p.vertices[0])
        for v in p.vertices[1:]:
            parent[find(v)] = root
    groups = {}
    for p in mesh.polygons:
        groups.setdefault(find(p.vertices[0]), []).append(p.index)
    return list(groups.values())


def uv_pieces(mesh, faces):
    """Pièces de tissu séparées sur la texture, comme sur un patron de couture."""
    uv = mesh.uv_layers.active.data
    parent = {i: i for i in faces}

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    seen = {}
    for i in faces:
        for li in mesh.polygons[i].loop_indices:
            key = (mesh.loops[li].vertex_index, round(uv[li].uv.x, 4), round(uv[li].uv.y, 4))
            if key in seen:
                parent[find(i)] = find(seen[key])
            else:
                seen[key] = i
    out = {}
    for i in faces:
        out.setdefault(find(i), []).append(i)
    return list(out.values())


def split_outfit_materials(ob, outfit, waist, texture):
    """Haut et bas du vêtement : deux matières, pour choisir les couleurs séparément."""
    from PIL import Image
    mesh = ob.data
    mesh.materials.clear()
    mesh.materials.append(role_material(f"top_{outfit}"))
    mesh.materials.append(role_material(f"bottom_{outfit}"))
    if outfit == "costume":
        mesh.materials.append(role_material("plain_costume"))
    img = Image.open(texture).convert("RGB")
    uv = mesh.uv_layers.active.data

    def color(face):
        us = [uv[i].uv for i in face.loop_indices]
        u = sum(c.x for c in us) / len(us) % 1.0
        v = sum(c.y for c in us) / len(us) % 1.0
        return Vector(img.getpixel((int(u * (img.width - 1)), int((1.0 - v) * (img.height - 1)))))

    def mean_color(faces):
        total, area = Vector((0, 0, 0)), 0.0
        for i in faces:
            total += color(mesh.polygons[i]) * mesh.polygons[i].area
            area += mesh.polygons[i].area
        return total / max(area, 1e-9)

    parts = []
    for faces in islands(mesh):
        zs = [mesh.vertices[v].co.z for i in faces for v in mesh.polygons[i].vertices]
        parts.append((faces, min(zs), max(zs)))
    # références : les jambes (sous les genoux) et le buste
    legs = [i for faces, low, high in parts if low < waist - 0.5 for i in faces]
    chest = [i for faces, low, high in parts if low >= waist - 0.5 and high > waist + 0.25 for i in faces]
    leg_color = mean_color(legs) if legs else None
    chest_color = mean_color(chest) if chest else None
    for faces, low, high in parts:
        if outfit != "salopette" and low < waist - 0.5 and high > waist + 0.25:
            # haut et bas cousus d'un seul tenant : on suit les pièces du patron (morceaux de texture)
            for piece in uv_pieces(mesh, faces):
                area = sum(mesh.polygons[i].area for i in piece)
                middle = sum((mesh.polygons[i].center * mesh.polygons[i].area for i in piece), Vector()) / max(area, 1e-9)
                lowest = min(mesh.polygons[i].center.z for i in piece)
                sleeve = abs(middle.x) > 0.24
                slot = 0 if sleeve or (middle.z > waist - 0.02 and lowest > waist - 0.42) else 1
                for i in piece:
                    mesh.polygons[i].material_index = slot
            continue
        if low < waist - 0.5:
            slot = 1
        elif high > waist + 0.1 or leg_color is None or chest_color is None:
            slot = 0 if high > waist + 0.1 else 1
        else:
            # petite pièce (poche, ourlet, ceinture) : on la rattache à la couleur la plus proche
            c = mean_color(faces)
            slot = 0 if (c - chest_color).length < (c - leg_color).length else 1
        for i in faces:
            mesh.polygons[i].material_index = slot
    if outfit == "costume":
        plain = 0
        for piece in uv_pieces(mesh, range(len(mesh.polygons))):
            us = [uv[i].uv for f in piece for i in mesh.polygons[f].loop_indices]
            left, right = min(c.x for c in us) % 1.0, max(c.x for c in us) % 1.0
            tie = 0.335 < left and right < 0.499 and 1.0 - min(c.y for c in us) % 1.0 < 0.20          # la pièce du col et de la cravate
            for f in piece:
                face = mesh.polygons[f]
                if tie or sum(color(face)) / 3 > 95:
                    face.material_index = 2
                    plain += 1
        log("costume : chemise et cravate", plain, "faces")


def bake_shape_keys(ob):
    if ob.data.shape_keys:
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)


def apply_masks(ob, keep):
    bpy.context.view_layer.objects.active = ob
    for mod in [m for m in ob.modifiers if m.type == "MASK"]:
        if mod.name in keep:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        else:
            ob.modifiers.remove(mod)


def copy_object(ob, name):
    c = ob.copy()
    c.data = ob.data.copy()
    c.name = name
    c.data.name = name
    bpy.context.scene.collection.objects.link(c)
    return c


def cover(body, gender, deletes, objects, gap=0.0035):
    """Pour chaque point de peau : tenues qui le cachent, tenues sous lesquelles il faut le rentrer, et de combien."""
    import numpy as np
    from mathutils.bvhtree import BVHTree
    n = len(body.data.vertices)
    groups = {g.name: g.index for g in body.vertex_groups}
    inside = {}
    for name in groups:
        if name.startswith("Delete."):
            k = groups[name]
            inside[name] = np.array([any(g.group == k and g.weight > 0.5 for g in v.groups) for v in body.data.vertices])
    hidden, tucked, depth = np.zeros(n, int), np.zeros(n, int), np.zeros(n)
    a, b = np.array([e.vertices for e in body.data.edges]).T
    for bit, (outfit, (folder, shoes)) in enumerate(OUTFITS[gender].items()):
        off = inside.get(deletes[outfit], np.zeros(n, bool)).copy()
        for _ in range(3):                                   # sous une manche, un col, un ourlet : la peau continue un peu
            edge = off[a] != off[b]
            off[a[edge]] = False
            off[b[edge]] = False
        if "Delete." + shoes in inside:
            off |= inside["Delete." + shoes]
        hidden[off] |= 1 << bit
        worn = [o for o in objects if o.name == "outfit_" + outfit][0]
        bake_shape_keys(worn)
        tree = BVHTree.FromPolygons([v.co for v in worn.data.vertices], [tuple(p.vertices) for p in worn.data.polygons])
        moved = 0
        for v in body.data.vertices:
            if off[v.index]:
                continue
            at, normal, _, distance = tree.find_nearest(v.co, 0.022)
            if at is None or normal.dot(v.normal) < 0.3:                  # bouchon au bout d'une manche : il ne couvre rien
                continue
            out = (v.co - at).dot(normal)
            if distance > 1e-6 and abs(out) < 0.75 * distance:
                continue
            if out > -gap:
                tucked[v.index] |= 1 << bit
                depth[v.index] = max(depth[v.index], out + gap)
                moved += 1
        log("tenue", bit, outfit, ":", int(off.sum()), "points cachés,", moved, "rentrés")
    return hidden, tucked, depth


def cover_shoes(gender, objects, gap=0.004):
    """Chaussettes et tiges des chaussures : rentrées sous le bas des pantalons qui les recouvrent."""
    import numpy as np
    from mathutils.bvhtree import BVHTree
    for shoe in [o for o in objects if o.name.startswith("shoes_")]:
        bake_shape_keys(shoe)
        n = len(shoe.data.vertices)
        tucked, depth = np.zeros(n, int), np.zeros(n)
        for bit, (outfit, (folder, shoes)) in enumerate(OUTFITS[gender].items()):
            if "shoes_" + shoes != shoe.name:
                continue
            worn = [o for o in objects if o.name == "outfit_" + outfit][0]
            tree = BVHTree.FromPolygons([v.co for v in worn.data.vertices], [tuple(p.vertices) for p in worn.data.polygons])
            low = min(v.co.z for v in worn.data.vertices)
            moved = 0
            for v in shoe.data.vertices:
                if v.co.z < low + 0.004:
                    continue
                at, normal, _, distance = tree.find_nearest(v.co, 0.03)
                if at is None or abs(normal.z) > 0.8:                      # dessous de l'ourlet
                    continue
                out = (v.co - at).dot(normal)
                if out < -gap or (distance > 1e-6 and abs(out) < 0.6 * distance):
                    continue
                tucked[v.index] |= 1 << bit
                depth[v.index] = max(depth[v.index], out + gap)
                moved += 1
            log("chaussures", shoe.name, "sous", outfit, ":", moved, "points sur", n, "rentrés, jusqu'à %.1f mm" % (depth.max() * 1000))
        layer = shoe.data.color_attributes.new("tenues", "FLOAT_COLOR", "POINT")
        for v in shoe.data.vertices:
            layer.data[v.index].color = (0.0, tucked[v.index] / 255.0, min(1.0, depth[v.index] / 0.02), 1.0)
        shoe.data.color_attributes.active_color = layer


def paint_cover(body, hidden, tucked, depth, ao):
    """Range ces informations dans la couleur des points (rouge, vert, bleu), et l'ombre des creux (alpha)."""
    origin = body.data.attributes["origine"].data
    layer = body.data.color_attributes.new("tenues", "FLOAT_COLOR", "POINT")
    for v in body.data.vertices:
        k = origin[v.index].value
        layer.data[v.index].color = (hidden[k] / 255.0, tucked[k] / 255.0, min(1.0, depth[k] / 0.02), float(ao[v.index]))
    body.data.color_attributes.active_color = layer


HEAD = (0.630, 0.170, 1.000, 0.860)          # place de la tête sur la texture MakeHuman (y vers le bas)
ATLAS = (2048, 1408)                          # nouvelle texture : tête à gauche, reste du corps à droite
HEAD_W, BODY_W = 768, 1280
RELIEF = (1152, 2112)                         # relief et poils de la tête : 0,2 mm par point
SKIN = {}                                     # cartes de positions, gardées jusqu'aux textures


def head_atlas(body, marks):
    """La tête garde toute sa finesse, le reste du corps tient dans un petit coin."""
    uv = body.data.uv_layers.active.data
    low = float(marks["chin"][2]) - 0.16
    count = 0
    for poly in body.data.polygons:
        pts = [(uv[li].uv.x, 1.0 - uv[li].uv.y) for li in poly.loop_indices]
        head = poly.center.z > low and all(HEAD[0] - 0.002 <= x <= HEAD[2] + 0.002 and HEAD[1] - 0.002 <= y <= HEAD[3] + 0.002 for x, y in pts)
        count += head
        for li, (x, y) in zip(poly.loop_indices, pts):
            share = HEAD_W / ATLAS[0]
            if head:
                nx, ny = (x - HEAD[0]) / (HEAD[2] - HEAD[0]) * share, (y - HEAD[1]) / (HEAD[3] - HEAD[1])
            else:
                nx, ny = share + x * (1.0 - share), y * BODY_W / ATLAS[1]
            uv[li].uv = (nx, 1.0 - ny)
    log("tête :", count, "faces sur", len(body.data.polygons))


def skin_maps(full, marks):
    """Où se trouve, sur le corps, chaque point de la texture de peau (avant le rangement de l'atlas)."""
    import numpy as np
    mesh = full.data
    co = np.array([v.co for v in mesh.vertices], np.float32)
    origin = [d.value for d in mesh.attributes["origine"].data]
    scalp = np.array([[1.0 if o in marks["scalp"] else 0.0] for o in origin], np.float32)
    uv = mesh.uv_layers.active.data
    low = float(marks["chin"][2]) - 0.16
    head_f, head_uv, body_f, body_uv = [], [], [], []
    for poly in mesh.polygons:
        pts = [(uv[li].uv.x, 1.0 - uv[li].uv.y) for li in poly.loop_indices]
        ids = list(poly.vertices)
        if poly.center.z > low and all(HEAD[0] - 0.002 <= x <= HEAD[2] + 0.002 and HEAD[1] - 0.002 <= y <= HEAD[3] + 0.002 for x, y in pts):
            head_f.append(ids)
            head_uv.append([((x - HEAD[0]) / (HEAD[2] - HEAD[0]), (y - HEAD[1]) / (HEAD[3] - HEAD[1])) for x, y in pts])
        else:
            body_f.append(ids)
            body_uv.append(pts)
    scaled = lambda uvs, w, h: [[(x * w, y * h) for x, y in pts] for pts in uvs]
    out = {"marks": marks}
    out["fin"] = peau.raster(co, head_f, scaled(head_uv, *RELIEF), *RELIEF, extra=scalp)
    out["tete"] = peau.raster(co, head_f, scaled(head_uv, HEAD_W, ATLAS[1]), HEAD_W, ATLAS[1], extra=scalp)
    out["corps"] = peau.raster(co, body_f, scaled(body_uv, BODY_W, BODY_W), BODY_W, BODY_W, extra=scalp)
    return out


def shade_points(full, eyes, marks):
    """Ombre logée dans les creux du visage et entre les doigts."""
    import numpy as np
    from mathutils.bvhtree import BVHTree
    n = len(full.data.vertices)
    verts = [v.co for v in full.data.vertices] + [v.co for v in eyes.data.vertices]
    polys = [tuple(q.vertices) for q in full.data.polygons] + [tuple(i + n for i in q.vertices) for q in eyes.data.polygons]
    tree = BVHTree.FromPolygons(verts, polys)
    ao = peau.occlusion([v.co for v in full.data.vertices], [v.normal for v in full.data.vertices], tree, range(n))
    log("ombres de la peau : de %.2f à %.2f" % (ao.min(), ao.max()))
    return ao


EYE_BOX = (0.004, 0.414, 0.580)              # place de l'œil gauche sur la planche MakeHuman : x, y (vers le bas), côté


def tidy_eyes(eyes, full):
    """Une seule image d'œil pour les deux, sans la coque transparente ; ombre des paupières calculée à part."""
    import bmesh
    import numpy as np
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new()
    bm.from_mesh(eyes.data)
    layer = bm.loops.layers.uv.active
    clear = []
    for q in bm.faces:
        u = sum(l[layer].uv.x for l in q.loops) / len(q.loops)
        v = 1.0 - sum(l[layer].uv.y for l in q.loops) / len(q.loops)
        if u > 0.86 and v > 0.86:
            clear.append(q)
            continue
        second = u - v > 0.0
        for l in q.loops:
            x, y = l[layer].uv.x, 1.0 - l[layer].uv.y
            if second:
                x, y = x - 0.4125, y + 0.4055
            l[layer].uv = ((x - EYE_BOX[0]) / EYE_BOX[2], 1.0 - (y - EYE_BOX[1]) / EYE_BOX[2])
    bmesh.ops.delete(bm, geom=clear, context="FACES")
    bm.to_mesh(eyes.data)
    bm.free()
    log("yeux :", len(eyes.data.polygons), "faces,", len(clear), "transparentes retirées")
    size = 96
    mesh = eyes.data
    uv = mesh.uv_layers.active.data
    tree = BVHTree.FromPolygons([v.co for v in full.data.vertices], [tuple(q.vertices) for q in full.data.polygons])
    co = np.array([v.co for v in mesh.vertices], np.float32)
    nor = np.array([v.normal for v in mesh.vertices], np.float32)
    total, weight = np.zeros((size, size)), np.zeros((size, size))
    for side in (1, -1):
        faces = [q for q in mesh.polygons if q.center.x * side > 0]
        pos, seen, normal = peau.raster(co, [list(q.vertices) for q in faces],
                                        [[(uv[l].uv.x * size, (1.0 - uv[l].uv.y) * size) for l in q.loop_indices] for q in faces], size, size, extra=nor)
        ys, xs = np.nonzero(seen)
        shade = peau.occlusion(pos[ys, xs], normal[ys, xs], tree, range(len(ys)), 48, 0.030, 0.0004)
        total[ys, xs] += shade
        weight[ys, xs] += 1
    ao = np.where(weight > 0, total / np.maximum(weight, 1), 0.0)
    return Image.fromarray((np.clip(ao, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)).resize((192, 192), Image.BICUBIC)


def make_cap(body, rig, name, marks):
    """Casquette : six panneaux cousus, un bouton sur le dessus et une visière galbée.
    Renvoie l'objet et, pour chaque point, l'endroit de la peau qu'il doit suivre."""
    import bmesh
    import numpy as np
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    TAU = 2 * math.pi
    verts = [body.matrix_world @ v.co for v in body.data.vertices]
    tree = BVHTree.FromPolygons(verts, [tuple(q.vertices) for q in body.data.polygons])
    eye = float(marks["eye_l"][2])
    skull = [v for v in verts if v.z > eye + 0.045]
    cy = (min(v.y for v in skull) + max(v.y for v in skull)) / 2
    top = max(v.z for v in skull)
    center = Vector((0.0, cy, eye + 0.040))
    N, M = 48, 9
    theta = np.arange(N) / N * TAU                     # 0 devant, puis vers la gauche du personnage
    front = np.cos(theta)
    rim = eye + 0.030 + 0.024 * front + 0.004 * np.cos(2 * theta)
    rad = np.zeros((M + 1, N))
    grid = np.zeros((M + 1, N, 3))
    for r in range(M + 1):
        for c in range(N):
            flat = Vector((math.sin(theta[c]), -math.cos(theta[c]), 0.0))
            low = math.atan2(rim[c] - center.z, 0.10)
            e = low + (math.pi / 2 - low) * r / M
            d = flat * math.cos(e) + Vector((0, 0, 1)) * math.sin(e)
            hit = tree.ray_cast(center + d * 0.4, -d)[0]
            rad[r, c] = (hit - center).length if hit else 0.10
            grid[r, c] = d
    # forme régulière : on lisse le crâne, sans jamais passer dessous
    shape = rad.copy()
    for _ in range(10):
        up = np.vstack([shape[:1], shape[:-1]])
        down = np.vstack([shape[1:], shape[-1:]])
        shape = 0.4 * shape + 0.15 * (np.roll(shape, 1, 1) + np.roll(shape, -1, 1) + up + down)
    shape = np.maximum(shape, rad + 0.002) + 0.007
    t = np.arange(M + 1)[:, None] / M
    shape += 0.011 * np.sin(t * math.pi * 0.5) ** 1.5 * (0.75 + 0.25 * front[None, :])      # calotte bombée
    seam = np.min([np.abs((theta - k * TAU / 6 + math.pi) % TAU - math.pi) for k in range(6)], axis=0)
    shape -= 0.0016 * np.exp(-((seam / 0.07) ** 2))[None, :] * (1 - t)
    shape[M] = shape[M].mean()
    bm = bmesh.new()
    anchors = []

    def point(co, anchor=None):
        anchors.append(Vector(anchor if anchor is not None else co))
        return bm.verts.new(co)

    def shell(r, c, extra=0.0):
        return center + Vector(grid[r, c]) * (shape[r, c] + extra)

    inner = [point(shell(0, c, -0.006) + Vector((0, 0, 0.004)), shell(0, c)) for c in range(N)]
    rows = [inner] + [[point(shell(r, c)) for c in range(N)] for r in range(M)]
    for a, b in zip(rows, rows[1:]):
        for c in range(N):
            k = (c + 1) % N
            bm.faces.new((a[c], a[k], b[k], b[c]))
    peak = point(shell(M, 0))
    for c in range(N):
        bm.faces.new((rows[-1][c], rows[-1][(c + 1) % N], peak))
    # bouton
    knob = shell(M, 0)
    ring = [point(knob + Vector((math.cos(a) * 0.0065, math.sin(a) * 0.0065, -0.001)), knob) for a in np.arange(10) / 10 * TAU]
    high = [point(knob + Vector((math.cos(a) * 0.0045, math.sin(a) * 0.0045, 0.0028)), knob) for a in np.arange(10) / 10 * TAU]
    for c in range(10):
        k = (c + 1) % 10
        bm.faces.new((ring[c], ring[k], high[k], high[c]))
    bm.faces.new(high)
    # visière : part du bord avant, avance de sept centimètres et retombe sur les côtés
    span, cols, steps = math.radians(62), 16, 5
    sheets = []
    brim = {}
    for lift in (0.0, -0.0032):
        sheet = []
        for r in range(steps + 1):
            row = []
            for c in range(cols + 1):
                u = c / cols * 2 - 1
                a = u * span
                x = a / TAU * N
                c0 = int(math.floor(x)) % N
                f = x - math.floor(x)
                base = shell(0, c0, -0.002).lerp(shell(0, (c0 + 1) % N, -0.002), f)
                reach = 0.074 * (1 - 0.80 * abs(u) ** 2.3) * r / steps
                out = Vector((math.sin(a) * 0.25, -1.0, 0.0)).normalized()
                drop = -reach * 0.20 - 0.010 * (u * u) * (r / steps) - 0.05 * reach * (r / steps)
                row.append(point(base + out * reach + Vector((0, 0, 0.004 + lift + drop)), base))
                brim[row[-1]] = (2.0 + c / cols, r / steps + (2.0 if lift < 0 else 0.0))       # la visière a son propre repère
            sheet.append(row)
        sheets.append(sheet)
    upper, lower = sheets
    for r in range(steps):
        for c in range(cols):
            bm.faces.new((upper[r][c], upper[r + 1][c], upper[r + 1][c + 1], upper[r][c + 1]))
            bm.faces.new((lower[r][c], lower[r][c + 1], lower[r + 1][c + 1], lower[r + 1][c]))
    for c in range(cols):
        bm.faces.new((upper[steps][c], lower[steps][c], lower[steps][c + 1], upper[steps][c + 1]))
    for r in range(steps):
        bm.faces.new((upper[r][0], lower[r][0], lower[r + 1][0], upper[r + 1][0]))
        bm.faces.new((upper[r][cols], upper[r + 1][cols], lower[r + 1][cols], lower[r][cols]))
    bm.normal_update()
    out_dir = sum((q.normal.dot(q.calc_center_median() - center) for q in bm.faces if q.calc_center_median().z > eye + 0.09), 0.0)
    if out_dir < 0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
        bm.normal_update()
    # la visière : dessus vers le haut, dessous vers le bas
    layer = bm.loops.layers.uv.new("UVMap")
    for q in bm.faces:
        spots = [math.atan2(loop.vert.co.x - center.x, -(loop.vert.co.y - center.y)) / TAU + 0.5 for loop in q.loops]
        wraps = max(spots) - min(spots) > 0.5
        for loop, turn in zip(q.loops, spots):
            if loop.vert in brim:
                loop[layer].uv = brim[loop.vert]
                continue
            co = loop.vert.co - center
            loop[layer].uv = (turn + (1.0 if wraps and turn < 0.5 else 0.0), co.z * 5.0)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(role_material("cap"))
    for q in mesh.polygons:
        q.use_smooth = True
        q.material_index = 0
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    group = ob.vertex_groups.new(name="Head")
    group.add(range(len(mesh.vertices)), 1.0, "REPLACE")
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    ob.parent = rig
    log("casquette :", len(mesh.polygons), "faces")
    return ob, anchors


def both(name, w=1.0):
    return [(name.replace("*", "l"), w), (name.replace("*", "r"), w)]


MORPHS = [
    ("visage_large", [("head/head-scale-horiz-incr", 1.0)], [("head/head-scale-horiz-decr", 1.0)]),
    ("visage_long", [("head/head-scale-vert-incr", 1.0)], [("head/head-scale-vert-decr", 1.0)]),
    ("visage_carre", [("head/head-square", 1.0)], [("head/head-oval", 1.0)]),
    ("joues", both("cheek/*-cheek-volume-incr") + [("head/head-fat-incr", 0.7)], both("cheek/*-cheek-volume-decr") + [("head/head-fat-decr", 0.7)]),
    ("pommettes", both("cheek/*-cheek-bones-incr"), both("cheek/*-cheek-bones-decr")),
    ("machoire", [("chin/chin-width-incr", 0.8), ("chin/chin-bones-incr", 1.0)], [("chin/chin-width-decr", 0.8), ("chin/chin-bones-decr", 1.0)]),
    ("menton", [("chin/chin-prominent-incr", 1.0)], [("chin/chin-prominent-decr", 1.0)]),
    ("menton_haut", [("chin/chin-height-incr", 1.0)], [("chin/chin-height-decr", 1.0)]),
    ("front", [("forehead/forehead-scale-vert-incr", 1.0)], [("forehead/forehead-scale-vert-decr", 1.0)]),
    ("nez_long", [("nose/nose-scale-depth-incr", 1.0), ("nose/nose-scale-vert-incr", 0.5)], [("nose/nose-scale-depth-decr", 1.0), ("nose/nose-scale-vert-decr", 0.5)]),
    ("nez_large", [("nose/nose-scale-horiz-incr", 0.7), ("nose/nose-nostrils-width-incr", 0.7)], [("nose/nose-scale-horiz-decr", 0.7), ("nose/nose-nostrils-width-decr", 0.7)]),
    ("nez_bosse", [("nose/nose-hump-incr", 1.0)], [("nose/nose-hump-decr", 0.6), ("nose/nose-curve-concave", 0.6)]),
    ("nez_pointe", [("nose/nose-point-up", 1.0)], [("nose/nose-point-down", 1.0)]),
    ("yeux_taille", both("eyes/*-eye-scale-incr"), both("eyes/*-eye-scale-decr")),
    ("yeux_ecart", both("eyes/*-eye-trans-out"), both("eyes/*-eye-trans-in")),
    ("yeux_amande", both("eyes/*-eye-corner2-up") + both("eyes/*-eye-corner1-down", 0.4), both("eyes/*-eye-corner2-down") + both("eyes/*-eye-corner1-up", 0.4)),
    ("paupieres", both("eyes/*-eye-epicanthus-in") + both("eyes/*-eye-eyefold-down", 0.5), both("eyes/*-eye-epicanthus-out") + both("eyes/*-eye-eyefold-up", 0.5)),
    ("sourcils", [("eyebrows/eyebrows-trans-up", 1.0)], [("eyebrows/eyebrows-trans-down", 1.0)]),
    ("bouche_large", [("mouth/mouth-scale-horiz-incr", 1.0)], [("mouth/mouth-scale-horiz-decr", 1.0)]),
    ("levres", [("mouth/mouth-upperlip-volume-incr", 1.0), ("mouth/mouth-lowerlip-volume-incr", 1.0), ("mouth/mouth-scale-vert-incr", 0.4)],
     [("mouth/mouth-upperlip-volume-decr", 1.0), ("mouth/mouth-lowerlip-volume-decr", 1.0), ("mouth/mouth-scale-vert-decr", 0.4)]),
    ("oreilles", both("ears/*-ear-scale-incr", 0.8) + both("ears/*-ear-wing-incr", 0.8), both("ears/*-ear-scale-decr", 0.8) + both("ears/*-ear-wing-decr", 0.8)),
    ("age", [("head/head-age-incr", 1.0), ("neck/neck-double-incr", 0.3)], None),
    # expressions, animées par le jeu
    ("cligne", [("expression/units/caucasian/eye-left-closure", 1.0), ("expression/units/caucasian/eye-right-closure", 1.0)], None),
    ("parle", [("expression/units/caucasian/mouth-open", 1.0)], None),
    ("sourire", [("expression/units/caucasian/mouth-corner-puller", 1.0)], None),
    ("epaules", [("torso/measure-shoulder-dist-incr", 1.0)], [("torso/measure-shoulder-dist-decr", 1.0)]),
    ("ventre", [("stomach/stomach-pregnant-incr", 0.55), ("stomach/stomach-tone-decr", 0.8)], [("stomach/stomach-tone-incr", 1.0)]),
]
BODY_MORPHS = {"poids_plus": {"weight": 1.0}, "poids_moins": {"weight": 0.12}, "muscles": {"muscle": 1.0}}


def read_target(path, count):
    import gzip
    import numpy as np
    out = np.zeros((count, 3))
    with gzip.open(f"{os.path.dirname(TARGETS)}/{path}.target.gz", "rt") as f:
        for line in f:
            q = line.split()
            if len(q) == 4 and not q[0].startswith("#") and int(q[0]) < count:
                x, y, z = (float(v) for v in q[1:])
                out[int(q[0])] = (x * 0.1, -z * 0.1, y * 0.1)
    return out


def body_deltas(macro):
    """Déplacement de chaque point du corps pour chaque curseur poussé à fond."""
    import numpy as np
    from bl_ext.user_default.mpfb.services.humanservice import HumanService

    def coords(changes):
        ob = HumanService.create_human(macro_detail_dict={**macro, **changes})
        bake_shape_keys(ob)
        co = np.empty(len(ob.data.vertices) * 3)
        ob.data.vertices.foreach_get("co", co)
        bpy.data.objects.remove(ob, do_unlink=True)
        return co.reshape(-1, 3)

    base = coords({})
    n = len(base)
    out = {}
    for name, plus, minus in MORPHS:
        d = sum(read_target(t, n) * w for t, w in plus)
        if minus is not None:
            d = (d - sum(read_target(t, n) * w for t, w in minus)) / 2
        out[name] = d
    feet = base[:13380, 2] < base[:13380, 2].min() + 0.04
    for name, changes in BODY_MORPHS.items():
        d = coords(changes) - base
        d -= np.array([0, 0, d[:13380][feet][:, 2].mean()])
        # le squelette ne bouge pas : la tête garde sa hauteur, la différence se répartit le long du corps
        head = base[:13380, 2] > base[:13380, 2].max() - 0.12
        lift = d[:13380][head][:, 2].mean()
        d[:, 2] -= lift * np.clip((base[:, 2] - base[:13380, 2].min()) / (base[:13380, 2].max() - base[:13380, 2].min()), 0, 1)
        out[name] = d
        log(name, "écart de hauteur corrigé", round(lift * 1000, 1), "mm")
    return out


def cloth_map(path):
    """Points du corps qui portent chaque point d'un vêtement : indices et poids."""
    import numpy as np
    idx, w, on = [], [], False
    for line in open(path, encoding="utf-8", errors="ignore"):
        q = line.split()
        if not q or q[0].startswith("#"):
            continue
        if on and q[0] in ("material", "obj_file", "z_depth", "weights"):
            continue
        if q[0] == "verts":
            on = True
            continue
        if on:
            try:
                nums = [float(v) for v in q]
            except ValueError:
                on = len(idx) == 0
                continue
            if len(nums) == 1:
                idx.append((int(nums[0]),) * 3)
                w.append((1.0, 0.0, 0.0))
            elif len(nums) >= 6:
                idx.append(tuple(int(v) for v in nums[:3]))
                w.append(tuple(nums[3:6]))
    return np.array(idx), np.array(w)


def number_points(ob):
    a = ob.data.attributes.new("origine", "INT", "POINT")
    a.data.foreach_set("value", list(range(len(ob.data.vertices))))


def add_morphs(ob, deltas):
    import numpy as np
    n = len(ob.data.vertices)
    attribute = ob.data.attributes.get("origine")
    index = np.empty(n, dtype=np.int32)
    attribute.data.foreach_get("value", index)
    co = np.empty(n * 3)
    ob.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    kept = []
    for name, d in deltas.items():
        move = d[index]
        if np.abs(move).max() < 0.0006:
            continue
        if not ob.data.shape_keys:
            ob.shape_key_add(name="Basis", from_mix=False)
        key = ob.shape_key_add(name=name, from_mix=False)
        key.data.foreach_set("co", (co + move).ravel())
        key.value = 0.0
        kept.append(name)
    ob.data.attributes.remove(ob.data.attributes["origine"])
    log(ob.name, n, "points,", len(kept), "curseurs")


# ---------------------------------------------------------------------------
# Lunettes, barbes et cheveux rasés
# ---------------------------------------------------------------------------
def landmarks(body):
    """Repères du visage : yeux, bouche, menton, nez, oreilles."""
    import numpy as np
    co = np.array([v.co for v in body.data.vertices])
    groups = {g.name: g.index for g in body.vertex_groups}

    def of(name):
        k = groups[name]
        return np.array([v.index for v in body.data.vertices if any(g.group == k and g.weight > 0.5 for g in v.groups)])

    skin = of("body")
    m = {"eye_l": co[of("joint-l-eye")].mean(0), "eye_r": co[of("joint-r-eye")].mean(0)}
    m["ear"] = co[of("ears")]
    m["lips"] = co[of("lips")]
    m["scalp"] = set(of("scalp").tolist())
    head = co[skin][co[skin][:, 2] > m["lips"][:, 2].min() - 0.09]
    mid = head[np.abs(head[:, 0]) < 0.006]
    eye_z = m["eye_l"][2]
    bridge = mid[(np.abs(mid[:, 2] - eye_z - 0.004) < 0.008)]
    m["bridge"] = bridge[bridge[:, 1].argmin()]
    lip_z = m["lips"][:, 2].mean()
    under = mid[(mid[:, 2] < lip_z - 0.012) & (mid[:, 2] > lip_z - 0.075)]
    front = under[:, 1] < m["lips"][:, 1].min() + 0.035
    m["chin"] = under[front][under[front][:, 2].argmin()]
    nose = mid[(mid[:, 2] < eye_z - 0.005) & (mid[:, 2] > lip_z)]
    m["nose"] = nose[nose[:, 1].argmin()]
    top = m["lips"][:, 2].max()
    base = mid[(mid[:, 2] < m["nose"][2] - 0.001) & (mid[:, 2] > top + 0.002)]
    m["nose_base"] = float(base[base[:, 1].argmax()][2]) if len(base) else float(top + 0.45 * (m["nose"][2] - top))
    log("repères", {k: np.round(v, 3).tolist() for k, v in m.items() if k not in ("ear", "lips", "scalp")},
        "lèvres", np.round(m["lips"].min(0), 3).tolist(), np.round(m["lips"].max(0), 3).tolist(),
        "oreilles", np.round(m["ear"].min(0), 3).tolist(), np.round(m["ear"].max(0), 3).tolist())
    return m


def make_glasses(full, rig, marks, kind):
    """Monture et verres posés sur le nez, branches jusqu'aux oreilles."""
    import bmesh
    import numpy as np
    bm = bmesh.new()
    eye = marks["eye_l"]
    ear = marks["ear"][marks["ear"][:, 0] > 0]
    root_x = float(np.percentile(ear[:, 0], 12))
    top_z = float(np.percentile(ear[:, 2], 80))
    ear_y = float(np.percentile(ear[:, 1], 45))
    front = float(marks["bridge"][1]) - 0.006
    cx, cz = float(eye[0]) + 0.0015, float(eye[2]) - 0.004
    half_w, half_h, power = (0.0225, 0.0215, 2.0) if kind == "rondes" else (0.0262, 0.0182, 4.2)
    if cx - half_w < 0.0075:
        half_w = cx - 0.0075
    steps = 36
    thick = 0.0011 if kind == "rondes" else 0.0019

    def rim_point(side, a, grow=0.0):
        c, q = math.cos(a), math.sin(a)
        x = math.copysign(abs(c) ** (2 / power), c) * (half_w + grow)
        z = math.copysign(abs(q) ** (2 / power), q) * (half_h + grow)
        if kind == "carrees" and z < 0:
            x *= 1.0 - 0.10 * (z / half_h) ** 2
        wrap = ((cx + x) / 0.06) ** 2 * 0.006
        return Vector((side * (cx + x), front + wrap, cz + z))

    def tube(points, r, closed, flat=1.0):
        rings = []
        n = len(points)
        for i, p0 in enumerate(points):
            a = points[(i - 1) % n] if closed or i > 0 else p0
            b = points[(i + 1) % n] if closed or i < n - 1 else p0
            t = (b - a).normalized()
            up = Vector((0, -1, 0)) if abs(t.y) < 0.8 else Vector((0, 0, 1))
            s = t.cross(up).normalized()
            u = s.cross(t).normalized()
            rings.append([bm.verts.new(p0 + s * math.cos(k * math.tau / 6) * r * flat + u * math.sin(k * math.tau / 6) * r) for k in range(6)])
        for i in range(n if closed else n - 1):
            for k in range(6):
                f = bm.faces.new((rings[i][k], rings[i][(k + 1) % 6], rings[(i + 1) % n][(k + 1) % 6], rings[(i + 1) % n][k]))
                f.material_index = 0
        if not closed:
            for ring in (rings[0], rings[-1]):
                bm.faces.new(ring).material_index = 0

    for side in (1, -1):
        rim = [rim_point(side, k * math.tau / steps) for k in range(steps)]
        tube(rim, thick, True, 1.0 if kind == "rondes" else 1.35)
        center = bm.verts.new(rim_point(side, 0) * 0.5 + rim_point(side, math.pi) * 0.5 + Vector((0, -0.0022, 0)))
        edge = [bm.verts.new(p0) for p0 in rim]
        for k in range(steps):
            f = bm.faces.new((center, edge[k], edge[(k + 1) % steps]))
            f.material_index = 1
        hinge = rim_point(side, 0.42)
        out = Vector((side * max(abs(hinge.x) + 0.004, root_x + 0.001), front + 0.017, hinge.z))
        near = Vector((side * (root_x + 0.0035), ear_y - 0.028, top_z + 0.001))
        over = Vector((side * (root_x + 0.0015), ear_y - 0.004, top_z - 0.001))
        end = Vector((side * (root_x - 0.001), ear_y + 0.012, top_z - 0.022))
        line = [hinge, out]
        for k in range(1, 9):
            line.append(out.lerp(near, k / 8))
        line += [near.lerp(over, 0.5) + Vector((0, 0, 0.001)), over, over.lerp(end, 0.5) + Vector((0, 0.002, 0.002)), end]
        tube(line, 0.0011 if kind == "rondes" else 0.0017, False)
    a, b = rim_point(1, math.pi * 0.80), rim_point(-1, math.pi * 0.80)
    arc = [a.lerp(b, k / 8) + Vector((0, -0.0015, 0.0035)) * math.sin(k / 8 * math.pi) for k in range(9)]
    tube(arc, thick, False)
    bm.normal_update()
    layer = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        for loop in face.loops:
            loop[layer].uv = (loop.vert.co.x * 4 + loop.vert.co.y * 0.7, loop.vert.co.z * 4 + loop.vert.co.y * 0.7)
    name = "glasses_" + kind
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(role_material("glasses_frame"))
    mesh.materials.append(role_material("glasses_lens"))
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    group = ob.vertex_groups.new(name="Head")
    group.add(range(len(mesh.vertices)), 1.0, "REPLACE")
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    ob.parent = rig
    # tout suit l'arête du nez, d'un seul bloc
    bridge = Vector(marks["bridge"])
    nearest = min(full.data.vertices, key=lambda v: (v.co - bridge).length)
    origin = full.data.attributes["origine"].data[nearest.index].value
    mark = mesh.attributes.new("origine", "INT", "POINT")
    mark.data.foreach_set("value", [origin] * len(mesh.vertices))
    return ob


def save_head(img, path):
    """Garde seulement la place de la tête."""
    w, h = img.size
    img.crop((int(HEAD[0] * w), int(HEAD[1] * h), int(HEAD[2] * w), int(HEAD[3] * h))).resize(
        RELIEF, Image.LANCZOS).save(path, optimize=True)


def hair_masks(full, marks, gender, size=3072):
    """Barbes et cheveux rasés : poils dessinés un par un sur la texture de peau."""
    import numpy as np
    uv = full.data.uv_layers.active.data
    lip = marks["lips"]
    lip_c, lip_lo, lip_hi = lip.mean(0), lip.min(0), lip.max(0)
    low = float(marks["chin"][2]) - 0.075
    pos = np.zeros((size, size, 3), np.float32)
    seen = np.zeros((size, size), bool)
    scalp = np.zeros((size, size), np.float32)
    origin = [d.value for d in full.data.attributes["origine"].data]
    for poly in full.data.polygons:
        co = [full.data.vertices[i].co for i in poly.vertices]
        if min(c.z for c in co) < low:
            continue
        on = [1.0 if origin[i] in marks["scalp"] else 0.0 for i in poly.vertices]
        pt = [(uv[li].uv.x * size, (1.0 - uv[li].uv.y) * size) for li in poly.loop_indices]
        for k in range(1, len(pt) - 1):
            tri = (0, k, k + 1)
            (ax, ay), (bx, by), (cx, cy) = (pt[t] for t in tri)
            det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(det) < 1e-9:
                continue
            x0, x1 = int(max(0, min(ax, bx, cx) - 1)), int(min(size - 1, max(ax, bx, cx) + 1))
            y0, y1 = int(max(0, min(ay, by, cy) - 1)), int(min(size - 1, max(ay, by, cy) + 1))
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / det
            w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / det
            w2 = 1.0 - w0 - w1
            inside = (w0 > -0.02) & (w1 > -0.02) & (w2 > -0.02)
            p3 = sum(w[..., None] * np.array(co[t]) for w, t in zip((w0, w1, w2), tri))
            sub = pos[y0:y1 + 1, x0:x1 + 1]
            sub[inside] = p3[inside]
            sc = sum(w * on[t] for w, t in zip((w0, w1, w2), tri))
            scalp[y0:y1 + 1, x0:x1 + 1][inside] = sc[inside]
            seen[y0:y1 + 1, x0:x1 + 1] |= inside

    def smooth(a, b, x):
        t = np.clip((x - a) / (b - a), 0, 1)
        return t * t * (3 - 2 * t)

    X, Y, Z = np.abs(pos[..., 0]), pos[..., 1], pos[..., 2]
    ear = marks["ear"]
    ear_y, ear_top, ear_low = np.percentile(ear[:, 1], 12), ear[:, 2].max(), ear[:, 2].min()
    front = lip_lo[1]
    t = np.clip((Y - front) / (ear_y - front), 0, 1.2)
    lz = lip_c[2]
    chin = float(marks["chin"][2])
    tragus = (ear_top + ear_low) / 2
    line = lz + 0.004 + (tragus - lz) * np.clip(t, 0, 1) ** 2.4 + 0.02 * smooth(0.84, 1.0, t)
    neck = chin - 0.024 + (lz - chin + 0.004) * smooth(0.35, 1.0, t)
    side = (1 - smooth(line - 0.004, line + 0.004, Z)) * smooth(neck - 0.010, neck + 0.006, Z) * (1 - smooth(ear_y - 0.006, ear_y + 0.002, Y))
    half = (lip_hi[0] - lip_lo[0]) / 2
    in_lips = peau.lip_mask(pos, marks, -0.0024) > 0.5                                    # le groupe « lèvres » déborde sur la peau
    lobe = np.array(ear[ear[:, 0] > 0].mean(0))
    on_ear = ((X - lobe[0]) / 0.013) ** 2 + ((Y - lobe[1] - 0.004) / 0.020) ** 2 + ((Z - lobe[2]) / 0.036) ** 2 < 1.0
    nose_z = float(marks["nose_base"])
    crest = nose_z + 0.0005 - 0.42 * np.maximum(0, X - half * 0.30)                    # la moustache s'amincit vers les coins de la bouche
    stache = smooth(lz - 0.0020, lz + 0.0010, Z + 0.004 * smooth(half * 0.7, half * 1.2, X)) * (1 - smooth(crest - 0.0030, crest + 0.0016, Z)) * (1 - smooth(half * 0.90, half + 0.0085, X)) * (Y < front + 0.03)
    chin_zone = (1 - smooth(half * 0.86, half * 1.05, X)) * (1 - smooth(lip_lo[2] - 0.006, lip_lo[2] - 0.002, Z)) * smooth(chin - 0.016, chin - 0.004, Z) * (Y < front + 0.045)
    links = smooth(half * 0.92, half * 1.04, X) * (1 - smooth(half * 1.16, half * 1.34, X)) * (1 - smooth(lz + 0.004, lz + 0.008, Z)) * smooth(chin - 0.004, chin + 0.006, Z) * (Y < front + 0.04)
    full_beard = np.maximum(np.maximum(side, stache), links * 0.85) * ~on_ear
    scale = seen & ~in_lips
    ragged = peau.fractal(pos, 0.0042, 77, 3) - 0.5                                     # aucun bord n'est tracé à la règle
    fringe = lambda z: np.clip(smooth(0.06, 0.94, z + ragged * 1.1 * (z > 0.01) * (1 - z * 0.55)), 0, 1)
    zones = {"3jours": (full_beard, 26000, (2, 4), 0.60, 0.17), "moustache": (stache, 9000, (8, 13), 0.95, 0.40),
             "bouc": (np.maximum(np.maximum(stache, chin_zone), links), 16000, (7, 12), 0.92, 0.36),
             "barbe": (full_beard, 42000, (7, 13), 0.92, 0.42)}
    if gender != "male":
        zones = {}
    zones["ras"] = (scalp * (1.0), 60000, (2, 4), 0.62, 0.34)
    gy, gx = np.gradient(Z)
    rng = np.random.default_rng(7)
    drawn = {}
    os.makedirs(f"{OUT}/textures", exist_ok=True)
    for name, (zone, count, length, strength, base) in zones.items():
        zone = np.where(scale if name != "ras" else seen, fringe(zone), 0.0)
        ys, xs = np.nonzero(zone > 0.03)
        img = Image.fromarray((np.clip(zone * base, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.4))
        strokes, shine = Image.new("L", (size, size), 0), Image.new("L", (size, size), 96)
        draw, gleam = ImageDraw.Draw(strokes), ImageDraw.Draw(shine)
        pick = rng.integers(0, len(ys), int(count * 1.6))
        for i in pick:
            y, x = int(ys[i]), int(xs[i])
            if rng.random() > zone[y, x]:
                continue
            d = np.array([gx[y, x], gy[y, x]])
            m = np.hypot(*d)
            d = -d / m if m > 1e-7 else np.array([1.0, 0.0])
            turn = rng.normal(0, 0.35)
            d = np.array([d[0] * math.cos(turn) - d[1] * math.sin(turn), d[0] * math.sin(turn) + d[1] * math.cos(turn)])
            n = rng.uniform(*length) * size / 2048.0
            draw.line((x, y, x + d[0] * n, y + d[1] * n), fill=int(255 * strength * rng.uniform(0.55, 1.0)), width=1)
            gleam.line((x, y, x + d[0] * n, y + d[1] * n), fill=int(np.clip(rng.normal(150, 52), 40, 255)), width=1)
        out = np.maximum(np.asarray(img), np.asarray(strokes.filter(ImageFilter.GaussianBlur(0.45))))
        out = (out * np.where(in_lips & (name != "ras"), 0.0, 1.0)).astype(np.uint8)
        log("poils", name, "zone", len(ys))
        drawn[name] = (out, np.asarray(shine.filter(ImageFilter.GaussianBlur(0.4))))
    # rouge : poils, vert : clarté de chaque poil. Le crâne porte toujours des racines, sous les cheveux comme rasé.
    cut, cut_light = drawn["ras"]
    for name, (out, light) in drawn.items():
        both_ = np.maximum(out, cut)
        light = np.where(out >= cut, light, cut_light)
        save_head(Image.fromarray(np.dstack([both_, light, np.zeros_like(both_)])), f"{OUT}/textures/poils_{gender}_{name}.png")


# Main au repos : flexion de chaque phalange, en degrés, du pouce à l'auriculaire.
RELAXED = {1: (9, 10, 20), 2: (15, 28, 15), 3: (21, 34, 18), 4: (27, 38, 20), 5: (31, 36, 20)}


def relax_hands(body):
    """Doigts détendus et rapprochés : la capture de mouvement ne les enregistre pas."""
    import json
    import numpy as np
    folder = os.path.expanduser("~/.config/blender/5.3/extensions/user_default/mpfb/data/rigs/standard")
    weights = json.load(open(f"{folder}/weights.default.json"))["weights"]
    n = len(body.data.vertices)
    co = np.empty(n * 3)
    body.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    names = {g.index: g.name for g in body.vertex_groups if g.name.startswith("joint-") and ("finger" in g.name or "hand" in g.name)}
    cubes = {}
    for v in body.data.vertices:
        for g in v.groups:
            if g.group in names and g.weight > 0.5:
                cubes.setdefault(names[g.group], []).append(v.index)

    def turn(axis, degrees, at):
        a = np.asarray(axis) / np.linalg.norm(axis)
        c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
        k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
        m = np.eye(4)
        m[:3, :3] = np.eye(3) * c + s * k + (1 - c) * np.outer(a, a)
        m[:3, 3] = at - m[:3, :3] @ at
        return m

    unit = lambda x: x / np.linalg.norm(x)
    moved = np.zeros((n, 3))
    for side, tag in (("l", "L"), ("r", "R")):
        joint = lambda f, k: co[cubes[f"joint-{side}-finger-{f}-{k}"]].mean(0)
        wrist = co[cubes[f"joint-{side}-hand"]].mean(0)
        middle = unit(joint(3, 1) - wrist)
        palm = unit(np.cross(joint(5, 1) - joint(2, 1), middle))
        if np.dot(palm, unit(joint(3, 4) - joint(3, 1)) - middle) < 0:                 # les doigts se plient vers la paume
            palm = -palm
        across = unit(joint(5, 1) - joint(2, 1))
        reach = unit(joint(3, 2) - joint(3, 1))
        for f, bends in RELAXED.items():
            m = np.eye(4)
            way = unit(joint(f, 2) - joint(f, 1))
            if f == 1:
                m = turn(np.cross(way, unit(across * 0.4 + palm)), 9, joint(f, 1))        # le pouce rentre un peu
                toward = unit(across * 0.8 + palm * 0.5)
            else:
                flat = lambda d: unit(d - palm * np.dot(d, palm))
                spread = math.degrees(math.atan2(np.dot(np.cross(flat(reach), flat(way)), palm), np.dot(flat(reach), flat(way))))
                m = turn(palm, -spread * 0.62, joint(f, 1))
                toward = palm
            for k, bend in enumerate(bends, 1):
                if f == 1 and k == 1:
                    bend = 0
                d = unit(joint(f, k + 1) - joint(f, k))
                m = m @ turn(np.cross(d, toward), bend, joint(f, k))
                for v, w in weights[f"finger{f}-{k}.{tag}"]:
                    if v < n:
                        moved[v] += w * (m[:3, :3] @ co[v] + m[:3, 3] - co[v])
    body.data.vertices.foreach_set("co", (co + moved).ravel())
    body.data.update()
    log("mains détendues :", int((np.abs(moved).max(1) > 1e-5).sum()), "points, au plus", round(float(np.linalg.norm(moved, axis=1).max()), 3), "m")


def build_character(gender):
    enable_addons()
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService
    macro = TargetService.get_default_macro_info_dict()
    macro["gender"] = 1.0 if gender == "male" else 0.0
    macro["age"] = 0.5
    macro["muscle"] = 0.55 if gender == "male" else 0.5
    macro["weight"] = 0.52 if gender == "male" else 0.47
    macro["height"] = 0.55 if gender == "male" else 0.53
    macro["race"] = {"asian": 0.2, "caucasian": 0.6, "african": 0.2}
    body = HumanService.create_human(macro_detail_dict=macro)
    body.name = "basemesh"
    rig = HumanService.add_builtin_rig(body, "cmu_mb")
    rig.name = "Armature"
    speeds = animate(rig, gender, hand_frames(body))
    moves = body_deltas(macro)
    cloth_moves = {}
    number_points(body)

    def add(kind, path):
        ob = HumanService.add_mhclo_asset(f"{ASSETS}/{path}", body, asset_type=kind, subdiv_levels=0,
                                          material_type="GAMEENGINE")
        idx, w = cloth_map(f"{ASSETS}/{path}")
        assert len(idx) == len(ob.data.vertices), (path, len(idx), len(ob.data.vertices))
        number_points(ob)
        cloth_moves[ob.as_pointer()] = {k: (d[idx] * w[:, :, None]).sum(1) for k, d in moves.items()}
        return ob

    keep_objects = []
    eyes = add("Eyes", "eyes/low-poly/low-poly.mhclo")
    eyes.name = "eyes"
    set_material(eyes, "eyes")
    for i, brow in enumerate(BROWS[gender]):
        brows = add("Eyebrows", f"eyebrows/{brow}/{brow}.mhclo")
        brows.name = f"brows_{i}"
        set_material(brows, f"brows_{i}")
        keep_objects.append(brows)
    hat = add("Clothes", "clothes/fedora01/fedora01.mhclo")
    hat.name = "hat"
    set_material(hat, "hat")
    keep_objects.append(hat)
    lashes = add("Eyelashes", "eyelashes/eyelashes01/eyelashes01.mhclo")
    lashes.name = "lashes"
    set_material(lashes, "lashes")
    keep_objects += [eyes, lashes]
    for hair in HAIRS[gender]:
        h = add("Hair", f"hair/{hair}/{hair}.mhclo")
        h.name = "hair_" + hair
        set_material(h, "hair_" + hair)
        keep_objects.append(h)

    waist = rig.data.bones["Spine"].head_local.z + 0.02
    deletes = {}
    shoe_meshes = {}
    for outfit, (folder, shoes) in OUTFITS[gender].items():
        o = add("Clothes", f"clothes/{folder}/{folder}.mhclo")
        o.name = "outfit_" + outfit
        split_outfit_materials(o, outfit, waist, mh_texture("clothes", folder, f"{folder}_diffuse.png"))
        deletes[outfit] = "Delete." + folder
        if shoes not in shoe_meshes:
            s = add("Clothes", f"clothes/{shoes}/{shoes}.mhclo")
            s.name = "shoes_" + shoes
            set_material(s, "shoes_" + shoes)
            shoe_meshes[shoes] = s
        keep_objects.append(o)
    keep_objects += list(shoe_meshes.values())
    masks = [m.name for m in body.modifiers if m.type == "MASK"]
    log(gender, "masques", masks)

    bake_shape_keys(body)
    relax_hands(body)
    set_material(body, "skin")
    marks = landmarks(body)
    full = copy_object(body, "body")
    hidden, tucked, depth = cover(full, gender, deletes, keep_objects)
    cover_shoes(gender, keep_objects)
    apply_masks(full, {"Hide helpers"})
    bake_shape_keys(eyes)
    SKIN[gender] = skin_maps(full, marks)
    SKIN[gender]["oeil"] = tidy_eyes(eyes, full)
    paint_cover(full, hidden, tucked, depth, shade_points(full, eyes, marks))
    hair_masks(full, marks, gender)
    head_atlas(full, marks)
    cap, anchors = make_cap(full, rig, "cap", marks)
    # la casquette suit la peau la plus proche
    from mathutils.kdtree import KDTree
    tree = KDTree(len(full.data.vertices))
    for v in full.data.vertices:
        tree.insert(v.co, v.index)
    tree.balance()
    origin = full.data.attributes["origine"].data
    if cap.data.attributes.get("origine"):
        cap.data.attributes.remove(cap.data.attributes["origine"])
    mark = cap.data.attributes.new("origine", "INT", "POINT")
    for v in cap.data.vertices:
        mark.data[v.index].value = origin[tree.find(anchors[v.index])[1]].value
    glasses = [make_glasses(full, rig, marks, kind) for kind in ("rondes", "carrees")]
    bpy.data.objects.remove(body, do_unlink=True)
    keep_objects += [full, cap] + glasses
    for ob in keep_objects:
        bake_shape_keys(ob)
        apply_masks(ob, set())
        for p in ob.data.polygons:
            p.use_smooth = True
        add_morphs(ob, cloth_moves.get(ob.as_pointer(), moves))
    return rig, keep_objects, speeds


# ---------------------------------------------------------------------------
# Textures (peaux, yeux, cheveux, vêtements recolorables)
# ---------------------------------------------------------------------------
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

# zones des logos de démonstration à effacer (coordonnées sur une image de 512 px,
# puis décalage de la zone de tissu propre qui les remplace)
LOGOS = {
    "male_casualsuit02": [((244, 44, 330, 130), (-203, 0))],
    "female_casualsuit02": [((350, 62, 462, 176), (-250, 0))],
    "female_casualsuit01": [((350, 62, 462, 176), (-250, 0))],
    "male_casualsuit06": [((84, 46, 166, 98), (0, 50)), ((212, 46, 335, 121), (0, 76)),
                          ((364, 68, 398, 102), (30, 4))],
}


def mh_texture(*parts):
    return f"{ASSETS}/" + "/".join(parts)


def erase_logos(img, folder):
    k = img.width / 512.0
    for (box, shift) in LOGOS.get(folder, []):
        x0, y0, x1, y1 = [int(v * k) for v in box]
        dx, dy = int(shift[0] * k), int(shift[1] * k)
        patch = img.crop((x0 + dx, y0 + dy, x1 + dx, y1 + dy))
        mask = Image.new("L", patch.size, 0)
        ImageDraw.Draw(mask).rectangle((int(8 * k), int(8 * k), patch.width - int(8 * k), patch.height - int(8 * k)), fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(4 * k))
        img.paste(patch, (x0, y0), mask)
    return img


def uv_mask(ob, slot, size):
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    uv = ob.data.uv_layers.active.data
    for poly in ob.data.polygons:
        if poly.material_index != slot:
            continue
        pts = [(uv[li].uv.x % 1.0 * size, (1.0 - uv[li].uv.y % 1.0) * size) for li in poly.loop_indices]
        draw.polygon(pts, fill=255, outline=255)
    return mask.filter(ImageFilter.MaxFilter(7))


def normalized_gray(gray, mask, target):
    """Ramène la luminance moyenne sous le masque à « target » : la teinte choisie reste juste."""
    hist = gray.histogram(mask)
    total = sum(hist)
    if total == 0:
        return gray
    mean = sum(i * h for i, h in enumerate(hist)) / total
    factor = target / max(mean, 8.0)
    return gray.point([min(255, int(i * factor)) for i in range(256)])


def normal_from(gray, strength, soft=0.8):
    """Relief déduit des ombres fines d'une photo, quand l'objet n'a pas de carte de relief."""
    import numpy as np
    from scipy.ndimage import gaussian_filter
    g = np.asarray(gray, np.float32) / 255.0
    h = gaussian_filter(g, soft) - gaussian_filter(g, 22)
    gy, gx = np.gradient(h)
    return Image.fromarray((np.clip(np.dstack([0.5 - gx * strength, 0.5 + gy * strength, np.full_like(g, 1.0)]), 0, 1) * 255).astype(np.uint8))


def smooth_step(a, b, x):
    import numpy as np
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def soften_hair(path):
    """Les mèches sont des rubans plats : on les éclaire comme une boule de cheveux, sinon chaque ruban se voit."""
    import json
    import struct
    import numpy as np
    raw = bytearray(open(path, "rb").read())
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    base = 20 + size + 8

    def view(k):
        a = doc["accessors"][k]
        b = doc["bufferViews"][a["bufferView"]]
        assert a["componentType"] == 5126 and a["type"] == "VEC3" and b.get("byteStride", 12) == 12
        return np.frombuffer(raw, np.float32, a["count"] * 3, base + b.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, 3)

    nodes = {n["name"]: doc["meshes"][n["mesh"]]["primitives"] for n in doc["nodes"] if "mesh" in n}
    skull = np.concatenate([view(p["attributes"]["POSITION"]) for p in nodes["cap"]])
    middle = (skull.min(0) + skull.max(0)) / 2
    eyes = np.concatenate([view(p["attributes"]["POSITION"]) for p in nodes["eyes"]]).mean(0)
    middle = np.array([0.0, eyes[1] + 0.012, eyes[2] * 0.35 + middle[2] * 0.65], np.float32)
    for name, prims in nodes.items():
        if not name.startswith("hair_"):
            continue
        for p in prims:
            pos, nor = view(p["attributes"]["POSITION"]), view(p["attributes"]["NORMAL"])
            out = pos - middle
            out[:, 1] = np.maximum(out[:, 1], -0.09)                                    # les longueurs tombent droit
            out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-9
            keep = 0.12 if "afro" in name else 0.38
            side = np.where((nor * out).sum(1, keepdims=True) < 0, -1.0, 1.0)
            new = nor * side * keep + out * (1 - keep)
            nor[:] = new / (np.linalg.norm(new, axis=1, keepdims=True) + 1e-9)
    open(path, "wb").write(raw)


# Morceaux de chemise cousus sous la veste, sur la planche d'origine (millièmes de la largeur).
SHIRTS = {"male_casualsuit05": [(4, 112, 160, 172), (4, 178, 210, 224), (576, 2, 694, 308), (834, 248, 962, 558), (606, 552, 802, 634)]}


def undershirt(path, folder, size):
    """Chemise claire sous la veste, cravate du costume : (chemise, cravate, clarté), ou rien."""
    import numpy as np
    from scipy.ndimage import binary_dilation, gaussian_filter
    if folder not in SHIRTS and folder != "male_elegantsuit01":
        return None
    a = np.asarray(Image.open(path).convert("RGB").resize((size, size), Image.LANCZOS), np.float32) / 255.0
    v = a.max(axis=2)
    if folder in SHIRTS:
        shirt = np.zeros((size, size), bool)
        for x0, y0, x1, y1 in SHIRTS[folder]:
            shirt[int(y0 * size / 1000):int(y1 * size / 1000), int(x0 * size / 1000):int(x1 * size / 1000)] = True
        lines = np.clip((v - 0.28) / 0.35, 0, 1)                                        # les fines rayures de la photo
        return shirt, np.zeros_like(shirt), 0.92 - 0.26 * lines
    tie_blue = np.clip((a[..., 2] - a[..., 1] - 0.045) / 0.03, 0, 1)
    box = np.zeros((size, size), bool)                                                  # col, plastron et cravate ; puis les poignets
    box[int(0.004 * size):int(0.188 * size), int(0.348 * size):int(0.492 * size)] = True
    box[int(0.100 * size):int(0.470 * size), int(0.325 * size):int(0.392 * size)] = True
    tie = binary_dilation(gaussian_filter(tie_blue, 2) > 0.30, iterations=int(size / 340)) & box
    tie &= np.arange(size)[:, None] > 0.080 * size
    shirt = binary_dilation(v > 0.42, iterations=2) & box & ~tie
    return shirt, tie, np.where(tie, 0.42 + 0.55 * np.clip((v - 0.35) / 0.4, 0, 1), 0.35 + 0.62 * np.clip((v - 0.2) / 0.6, 0, 1))


def outfit_texture(ob, outfit, folder, size=2048):
    """Vêtement recolorable : clarté du tissu (rouge), ombre des plis (vert),
    parties qui gardent leur couleur ou qui sont délavées (bleu)."""
    import numpy as np
    from scipy.ndimage import gaussian_filter
    src = Image.open(mh_texture("clothes", folder, f"{folder}_diffuse.png")).convert("RGB")
    src = erase_logos(src.resize((size, size), Image.LANCZOS), folder)
    gray = src.convert("L")
    top, bottom = uv_mask(ob, 0, size), uv_mask(ob, 1, size)
    out = gray.copy()
    out.paste(normalized_gray(gray, top, 205), (0, 0), top)
    out.paste(normalized_gray(gray, bottom, 176), (0, 0), bottom)
    lum = np.array(out, np.float32) / 255.0
    rgb = np.asarray(src, np.float32) / 255.0
    shade = mh_texture("clothes", folder, f"{folder}_ao.png")
    ao = np.asarray(Image.open(shade).convert("RGB").convert("L").resize((size, size), Image.LANCZOS), np.float32) / 255.0 if os.path.exists(shade) else np.ones_like(lum)
    low = np.asarray(bottom) > 128
    lining = smooth_step(0.16, 0.05, gaussian_filter(ao, 3)) * (np.asarray(top) > 128)   # doublure : on garde la teinte, pas les rayures noires
    lum = lum * (1 - lining) + (0.80 + (lum - gaussian_filter(lum, 30)) * 0.55) * lining
    ao = np.maximum(ao, 0.42 + 0.28 * lining)
    extra = np.zeros_like(lum)
    under = undershirt(mh_texture("clothes", folder, f"{folder}_diffuse.png"), folder, size)
    if under is not None:                                                            # ce qui dépasse dessous : une chemise claire
        shirt, tie, tone = under
        lum = np.where(shirt | tie, tone, lum)
        ao = np.where(shirt | tie, np.maximum(ao, 0.55), ao)
        extra = np.where(shirt, 0.505, np.where(tie, 0.80, 0.0))
    extra = np.where(low & (extra == 0), 0.22, extra)                                  # toile ni usée ni foncée
    if low.any() and rgb[low][:, 2].mean() > rgb[low][:, 0].mean() * 1.25:          # un vrai jean
        soft = gaussian_filter(lum, 9)
        mid = float(np.median(soft[low]))
        worn = np.clip(soft - mid, -0.30, 0.30)                                         # cuisses et genoux délavés, coutures foncées
        warm = np.clip((rgb[..., 0] - rgb[..., 2] * 1.04) * 9.0, 0, 1)                 # surpiqûres, étiquette de cuir, rivets
        lum = np.where(low & (warm <= 0.12), lum - worn * 0.85, lum)                     # la matière du jeu le rajoute (« fade »)
        extra = np.where(low, 0.22 + worn * 0.60, extra)
        extra = np.where(low & (warm > 0.12), 0.64 + 0.36 * warm, extra)
    img = np.dstack([lum, ao, extra])
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/textures/cloth_{outfit}.jpg", quality=86, subsampling=0)
    normal = mh_texture("clothes", folder, f"{folder}_normal.png")
    if os.path.exists(normal):
        n = np.array(erase_logos(Image.open(normal).convert("RGB").resize((size, size), Image.LANCZOS), folder), np.float32) / 255.0
        n[(n[..., 0] > 0.93) & (n[..., 1] > 0.93)] = (0.5, 0.5, 1.0)                # zones blanches : cuisson ratée, on aplatit
        slope = np.hypot(n[..., 0] - 0.5, n[..., 1] - 0.5)[..., None]
        n[..., :2] = 0.5 + (n[..., :2] - 0.5) * np.minimum(1.0, 0.36 / np.maximum(slope, 1e-4))
        nor = Image.fromarray((np.clip(n, 0, 1) * 255 + 0.5).astype(np.uint8))
    else:
        nor = normal_from(gray, 5.0, 1.4)
    nor.save(f"{OUT}/textures/cloth_{outfit}_nor.jpg", quality=84, subsampling=0)


def density(ob):
    """Mètres de tissu par unité de texture, pour le haut et le bas."""
    out = []
    uv = ob.data.uv_layers.active.data
    for slot in (0, 1):
        real, flat = 0.0, 0.0
        for poly in ob.data.polygons:
            if poly.material_index != slot:
                continue
            pts = [uv[l].uv for l in poly.loop_indices]
            real += poly.area
            flat += abs(sum(pts[i].x * pts[(i + 1) % len(pts)].y - pts[(i + 1) % len(pts)].x * pts[i].y for i in range(len(pts)))) / 2
        out.append(round(math.sqrt(real / flat), 3) if flat > 1e-6 else 1.0)
    return out


def eye_texture(name):
    """Œil : iris naturel, cerne sombre autour, blanc jamais tout à fait blanc."""
    import numpy as np
    from scipy.ndimage import gaussian_filter
    src = Image.open(mh_texture("eyes", "materials", f"{name}_eye.png")).convert("RGB")
    w = src.width
    x0, y0, side = int(EYE_BOX[0] * w), int(EYE_BOX[1] * w), int(EYE_BOX[2] * w)
    a = np.asarray(src.crop((x0, y0, x0 + side, y0 + side)).resize((512, 512), Image.LANCZOS), np.float32) / 255.0
    lum = a.mean(axis=2)
    y, x = np.mgrid[0:512, 0:512].astype(np.float32)
    cx, cy, edge = 256.0, 255.0, 107.0                                                 # toutes les planches ont le même dessin
    r = np.hypot(x - cx, y - cy)
    iris = np.clip((edge - r) / 3.0, 0, 1)
    fibre = np.clip((lum - 0.06) / 0.42, 0, 1) ** 0.85
    tones = {"brown": ((0.045, 0.018, 0.008), (0.36, 0.185, 0.075)), "blue": ((0.045, 0.085, 0.14), (0.46, 0.60, 0.68)),
             "green": ((0.040, 0.060, 0.030), (0.42, 0.45, 0.25)), "grey": ((0.070, 0.085, 0.095), (0.55, 0.60, 0.62))}
    lo, hi = (np.array(c, np.float32) for c in tones[name])
    color = lo + (hi - lo) * fibre[..., None]
    amber = np.exp(-((r / edge - 0.42) / 0.13) ** 2)[..., None] * (0.0 if name == "brown" else 0.42)
    color = color * (1 - amber) + color.mean(axis=2, keepdims=True) * np.array([1.75, 1.05, 0.42], np.float32) * amber
    color *= (1.0 - 0.80 * np.clip((r / edge - 0.80) / 0.20, 0, 1) ** 1.5)[..., None]     # cerne de l'iris
    pupil = np.clip((r - edge * 0.33) / 3.0, 0, 1)[..., None]
    color = color * pupil + 0.004 * (1 - pupil)
    grey = lum[..., None]
    white = (a * 0.55 + grey * 0.45) * np.array([0.90, 0.865, 0.84], np.float32)
    far = np.clip((r / edge - 1.25) / 1.1, 0, 1)[..., None]
    white = white * (1 - far * np.array([0.05, 0.15, 0.16], np.float32))
    white *= (1.0 - 0.45 * np.exp(-((r - edge) / 7.0) ** 2))[..., None]
    out = white * (1 - iris[..., None]) + color * iris[..., None]
    Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/textures/eye_{name}.jpg", quality=92, subsampling=0)


def alpha_texture(path, out, size, gray_target=None, soften=1.0):
    img = Image.open(path).convert("RGBA")
    if max(img.size) > size:
        img = img.resize((size, size), Image.LANCZOS)
    if gray_target is None:
        img.save(out, optimize=True)
        return
    alpha = img.getchannel("A")
    gray = img.convert("RGB").convert("L")
    mask = alpha.point(lambda a: 255 if a > 128 else 0)
    gray = normalized_gray(gray, mask, gray_target)
    if soften < 1.0:
        gray = gray.point(lambda v: int(max(0, min(255, gray_target + (v - gray_target) * soften))))
    Image.merge("LA", (gray, alpha)).save(out, optimize=True)


def skin_textures(gender):
    """Six carnations à trois âges, la tête en grand, avec le relief et les rougeurs qui vont avec."""
    import numpy as np
    maps = SKIN[gender]
    marks = maps["marks"]
    pos, seen, more = maps["tete"]
    zones = peau.face_zones(pos, marks)
    bpos, bseen, bmore = maps["corps"]
    bzones = peau.face_zones(bpos, marks)
    for name in bzones:
        bzones[name] = bzones[name] * 0.0
    dots, bdots = peau.speckle(pos), peau.speckle(bpos)

    def load(folder):
        base = f"{ASSETS}/skins/{folder}"
        png = [f for f in os.listdir(base) if f.endswith(".png")][0]
        return Image.open(f"{base}/{png}").convert("RGB").resize((2048, 2048), Image.LANCZOS)

    head_box = lambda img: img.crop((int(HEAD[0] * 2048), int(HEAD[1] * 2048), int(HEAD[2] * 2048), int(HEAD[3] * 2048)))
    for a, age in enumerate(("young", "middleage", "old")):
        light, dark, gold = (load(f"{age}_{people}_{gender}") for people in ("caucasian", "african", "asian"))
        shade = np.asarray(head_box(light).convert("L").resize(RELIEF, Image.LANCZOS), np.float32) / 255.0
        fpos, fseen, fmore = maps["fin"]
        bumps, _ = peau.relief(fpos, fseen, fmore[..., 0], marks, shade, a)
        Image.fromarray(bumps).save(f"{OUT}/textures/relief_{gender}_{a}.jpg", quality=88, subsampling=0)
        tones = [ImageEnhance.Color(ImageEnhance.Brightness(light).enhance(1.07)).enhance(0.92), light,
                 Image.blend(light, dark, 0.30), Image.blend(light, dark, 0.66), dark, gold]
        for i, img in enumerate(tones):
            sheet = Image.new("RGB", ATLAS)
            whole = peau.complexion(img.resize((BODY_W, BODY_W), Image.LANCZOS), bpos, bseen, bzones, gender, a, bmore[..., 0], bdots)
            sheet.paste(whole, (HEAD_W, 0))
            sheet.paste(whole.crop((0, BODY_W * 2 - ATLAS[1], BODY_W, BODY_W)).transpose(Image.FLIP_TOP_BOTTOM), (HEAD_W, BODY_W))
            head = head_box(img).resize((HEAD_W, ATLAS[1]), Image.LANCZOS)
            sheet.paste(peau.complexion(head, pos, seen, zones, gender, a, more[..., 0], dots), (0, 0))
            sheet.save(f"{OUT}/textures/skin_{gender}_{i}_{a}.jpg", quality=88)


def shoe_texture(shoes, size=1024):
    src = Image.open(mh_texture("clothes", shoes, f"{shoes}_diffuse.png")).convert("RGB").resize((size, size), Image.LANCZOS)
    src.save(f"{OUT}/textures/{shoes}.jpg", quality=88)
    path = mh_texture("clothes", shoes, f"{shoes}_normal.png")
    nor = Image.open(path).convert("RGB").resize((size, size), Image.LANCZOS) if os.path.exists(path) else normal_from(src.convert("L"), 4.0)
    nor.save(f"{OUT}/textures/{shoes}_nor.jpg", quality=86, subsampling=0)


def cap_badge():
    """Écusson brodé de la casquette : une clé plate et une roue dentée."""
    n = 512
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    c = n / 2
    for k in range(12):
        a = k * math.tau / 12
        d.polygon([(c + math.cos(a + t) * r, c + math.sin(a + t) * r) for t, r in ((-0.15, 170), (-0.10, 214), (0.10, 214), (0.15, 170))], fill=255)
    d.ellipse((c - 178, c - 178, c + 178, c + 178), fill=255)
    d.ellipse((c - 142, c - 142, c + 142, c + 142), fill=0)
    key = Image.new("L", (n, n), 0)
    k = ImageDraw.Draw(key)
    k.rounded_rectangle((c - 26, c - 96, c + 26, c + 96), 20, fill=255)
    for y in (-104, 104):
        k.ellipse((c - 58, c + y - 58, c + 58, c + y + 58), fill=255)
        k.rectangle((c - 23, c + y + (-70 if y < 0 else -8), c + 23, c + y + (8 if y < 0 else 70)), fill=0)
    img = ImageChops.lighter(img, key.rotate(38, resample=Image.BICUBIC))
    img.filter(ImageFilter.GaussianBlur(1.5)).resize((256, 256), Image.LANCZOS).save(f"{OUT}/textures/ecusson.png", optimize=True)


def textures(gender, objects):
    os.makedirs(f"{OUT}/textures", exist_ok=True)
    skin_textures(gender)
    by_name = {o.name: o for o in objects}
    cloth = {}
    for outfit, (folder, shoes) in OUTFITS[gender].items():
        outfit_texture(by_name["outfit_" + outfit], f"{gender}_{outfit}", folder)
        cloth[outfit] = density(by_name["outfit_" + outfit])
        shoe_texture(shoes)
    for hair in HAIRS[gender]:
        folder = f"{ASSETS}/hair/{hair}"
        diffuse = [f for f in os.listdir(folder) if f.endswith("diffuse.png")][0]
        peau.strands(Image.open(f"{folder}/{diffuse}"), 1536).save(f"{OUT}/textures/hair_{hair}.webp", quality=88, alpha_quality=95, method=4)
    for i, brow in enumerate(BROWS[gender]):
        alpha_texture(mh_texture("eyebrows", brow, f"{brow}.png"), f"{OUT}/textures/brows_{gender}_{i}.png", 512, gray_target=110)
    Image.open(mh_texture("clothes", "fedora01", "fedora_diffuse.png")).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(
        f"{OUT}/textures/hat.jpg", quality=88)
    Image.open(mh_texture("clothes", "fedora01", "fedora_normal.png")).convert("RGB").save(f"{OUT}/textures/hat_nor.jpg", quality=90, subsampling=0)
    Image.open(mh_texture("clothes", "male_elegantsuit01", "male_elegantsuit01_diffuse.png")).convert("RGB").resize(
        (1024, 1024), Image.LANCZOS).save(f"{OUT}/textures/costume.jpg", quality=90)
    alpha_texture(mh_texture("eyelashes", "eyelashes01", "eyelashes01.png"), f"{OUT}/textures/lashes.png", 512)
    SKIN[gender]["oeil"].save(f"{OUT}/textures/eye_ombre_{gender}.png", optimize=True)
    for eye in ("brown", "blue", "green", "grey"):
        eye_texture(eye)
    if gender == "male" or ONLY:
        peau.micro(f"{OUT}/textures/peau_grain.jpg")
        cap_badge()
        for name, source, contrast in (("denim", "denim_fabric_03", 1.0), ("jersey", "cotton_jersey", 1.0), ("popeline", "rough_linen", 0.9),
                                       ("laine", "poly_wool_herringbone", 1.0), ("sweat", "jogging_melange", 1.0)):
            peau.weave(FABRICS, source, f"{OUT}/textures/trame_{name}.jpg", contrast)
    return cloth


def export(gender, rig, objects):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = rig
    path = f"{OUT}/{gender}.glb"
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False,
                              export_yup=True, export_animation_mode="NLA_TRACKS", export_image_format="NONE",
                              export_materials="EXPORT", export_morph=True, export_morph_normal=True, export_morph_tangent=False,
                              export_morph_animation=False, export_vertex_color="ACTIVE")
    soften_hair(path)
    tris = {ob.name: sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob in objects}
    log(gender, "->", path, os.path.getsize(path) // 1024, "Ko", tris)


def preview(gender, rig, objects):
    scene = bpy.context.scene
    hidden = {o.name for o in objects if o.name.startswith(("outfit_", "shoes_", "hair_", "cap", "hat", "glasses", "brows"))}
    shown = {"brows_0", "outfit_tshirt", "shoes_" + OUTFITS[gender]["tshirt"][1],
             "hair_" + HAIRS[gender][1]}
    for o in objects:
        o.hide_render = o.name in hidden and o.name not in shown
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.62, 0.75, 1)
    sun = bpy.data.lights.new("s", "SUN")
    sun.energy = 3.0
    so = bpy.data.objects.new("s", sun)
    so.rotation_euler = (math.radians(45), math.radians(25), 0)
    scene.collection.objects.link(so)
    cam = bpy.data.cameras.new("c")
    cam.lens = 60
    co = bpy.data.objects.new("c", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    scene.cycles.device = "CPU"
    scene.render.resolution_x = 500
    scene.render.resolution_y = 700
    tracks = rig.animation_data.nla_tracks
    for name, frames in (("walk", (1, 9, 17)), ("run", (1, 6)), ("idle", (1,)), ("wave", (30, 60)),
                         ("talk", (40,)), ("drive", (1,))):
        for t in tracks:
            t.mute = t.name != name
        for f in frames:
            scene.frame_set(f)
            pos = (5.0, -1.4, 1.1) if name in ("walk", "run", "drive") else (1.2, -4.8, 1.2)
            co.location = pos
            co.rotation_euler = (Vector((0, 0, 0.9)) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = f"{PREVIEW}/{gender}_{name}_{f}.png"
            bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    meta_path = f"{OUT}/anim_speeds.json"
    meta = json.load(open(meta_path)) if os.path.exists(meta_path) else {}
    for gender in ("male", "female"):
        if ONLY and gender != ONLY:
            continue
        rig, objects, speeds = build_character(gender)
        meta[gender] = speeds
        export(gender, rig, objects)
        cloth_path = f"{OUT}/tissus.json"
        cloth = json.load(open(cloth_path)) if os.path.exists(cloth_path) else {}
        cloth[gender] = textures(gender, objects)
        json.dump(cloth, open(cloth_path, "w"), indent=1)
        if PREVIEW:
            preview(gender, rig, objects)
    with open(meta_path, "w") as f:
        json.dump(meta, f, indent=1)


if __name__ == "__main__":
    main()
