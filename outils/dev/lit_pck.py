import struct, sys, collections
f = open(sys.argv[1], "rb"); b = f.read(4 + 4 * 4 + 4 + 8 + 8 + 64)
magic, ver, maj, mnr, pat, flags, base = struct.unpack("<4sIIIIIQ", b[:32]); print(magic, ver, (maj, mnr, pat), "drapeaux", flags, "base", base)
pos = 32
if ver >= 3: diro, = struct.unpack("<Q", b[32:40]); pos = diro
else: pos = 32 + 64
f.seek(pos); n, = struct.unpack("<I", f.read(4)); fam = collections.Counter(); num = collections.Counter(); all_ = []
for i in range(n):
    l, = struct.unpack("<I", f.read(4)); p = f.read(l).rstrip(b"\0").decode(); o, s = struct.unpack("<QQ", f.read(16)); f.read(16); f.read(4)
    e = ".".join(p.split("/")[-1].split(".")[-2:]) if "ctex" in p else p.split(".")[-1]
    if "ctex" in e and "-" in e: e = "ctex simple"
    fam[e] += s; num[e] += 1; all_.append((s, p))
print(n, "fichiers")
for e, s in fam.most_common(24): print("%8.1f Mo  %4d  %s" % (s / 1048576, num[e], e))
for s, p in sorted(all_, reverse=True)[:int(sys.argv[2]) if len(sys.argv) > 2 else 12]: print("%7.1f Mo %s" % (s / 1048576, p))
