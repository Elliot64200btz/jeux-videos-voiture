"""iphone.py <dossier du projet Xcode écrit par Godot> : le prépare pour un compte Apple gratuit.

Enlève le compte fictif que Godot exige à l'export (on choisit le sien dans Xcode, « Signing & Capabilities », « Team ») et ce qui ne sert
qu'aux simulateurs et à un autre appareil : le projet pèse 200 Mo de moins. À relancer sans danger."""
import glob, os, plistlib, re, shutil, sys

d = sys.argv[1]
p = glob.glob(glob.escape(d) + "/*.xcodeproj/project.pbxproj")
assert len(p) == 1, "pas de projet Xcode dans " + d
s = open(p[0], encoding="utf-8").read()
s = re.sub(r"^[ \t]*(DEVELOPMENT_TEAM|DevelopmentTeam) = [^;]*;\n", "", s, flags=re.M)
open(p[0], "w", encoding="utf-8").write(s)
for f in glob.glob(glob.escape(d) + "/*/*-Info.plist"):       # caméra, photos, micro : le jeu ne s'en sert pas, et Apple refuse une raison vide
    t = open(f, encoding="utf-8").read()
    t, n = re.subn(r"[ \t]*<key>NS\w+UsageDescription</key>\s*<string></string>[ \t]*\n?", "", t)
    open(f, "w", encoding="utf-8").write(t)
    plistlib.loads(t.encode("utf-8"))
    print("autorisations sans raison enlevées :", n)
for f in glob.glob(glob.escape(d) + "/*visionos*.xcframework"):
    if os.path.basename(f) not in s:
        shutil.rmtree(f)
for f in glob.glob(glob.escape(d) + "/*.xcframework"):
    info = plistlib.load(open(f + "/Info.plist", "rb"))
    garde = [x for x in info["AvailableLibraries"] if x["LibraryIdentifier"] == "ios-arm64"]
    for x in info["AvailableLibraries"]:
        if x not in garde:
            shutil.rmtree(f + "/" + x["LibraryIdentifier"], ignore_errors=True)
    info["AvailableLibraries"] = garde
    plistlib.dump(info, open(f + "/Info.plist", "wb"))
    print(os.path.basename(f), [x["LibraryIdentifier"] for x in garde])
print("compte fictif restant :", len(re.findall("ABCDE12345", s)))
