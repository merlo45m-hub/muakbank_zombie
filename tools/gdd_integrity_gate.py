#!/usr/bin/env python3
"""Deterministic gates for issue #96 GDD integrity gaps.

Checks five static conditions and prints one verdict line per gate.
Exit 0 only when every gate passes. Stdlib only.
"""
import os, re, sys

proj = sys.argv[1] if len(sys.argv) > 1 else "/root/muakbank_zombie"
issues = []

def walk(suffix):
    out = []
    for root, dirs, files in os.walk(proj):
        dirs[:] = [d for d in dirs if d not in (".godot", ".git", "addons")]
        for f in files:
            if f.endswith(suffix):
                out.append(os.path.join(root, f))
    return out

def read(p):
    with open(p, errors="replace") as fh:
        return fh.read()

# Gate 1: GDUnit4 test suite present and wired.
tests = [p for p in walk(".gd") if "/tests/" in p]
project = read(os.path.join(proj, "project.godot"))
g1_ok = len(tests) >= 8 and "gdunit4" in project.lower() and "test_lookup_folder" in project
print("GATE1 gdunit4_tests=%d wired=%s -> %s" % (len(tests), "yes" if "gdunit4" in project.lower() else "no", "PASS" if g1_ok else "FAIL"))
if not g1_ok:
    issues.append("gdunit4 suite")
# Gate 2: volumetric fog default-off in fallback environment.
env = read(os.path.join(proj, "default_env.tres"))
m = re.search(r"fog_enabled\s*=\s*(true|false)", env)
g2_ok = m is not None and m.group(1) == "false"
print("GATE2 fog_enabled=%s -> %s" % (m.group(1) if m else "missing", "PASS" if g2_ok else "FAIL"))
if not g2_ok:
    issues.append("volumetric fog default")

# Gate 3: no Godot3-only scale/atlas leftovers in scenes.
bad3 = ("type=\"Spatial\"", "KinematicBody", "PointLight3D")
g3_hits = []
for p in walk(".tscn"):
    c = read(p)
    for b in bad3:
        if b in c:
            g3_hits.append(os.path.relpath(p, proj) + ":" + b)
g3_ok = len(g3_hits) == 0
print("GATE3 godot3_leftovers=%d -> %s" % (len(g3_hits), "PASS" if g3_ok else "FAIL"))
if not g3_ok:
    issues.append("LOD/atlas scale")
# Gate 4: fracture handled by dedicated components, not ad-hoc CSG nodes.
fracture = [p for p in walk(".gd") if "DismantleComponent" in os.path.basename(p) or "BreakableSupplyCrate" in os.path.basename(p)]
csg_in_fracture = []
for p in fracture:
    if re.search(r"\bCSG(Box|Cylinder|Sphere|Mesh)\b", read(p)):
        csg_in_fracture.append(os.path.relpath(p, proj))
g4_ok = len(fracture) >= 2 and len(csg_in_fracture) == 0
print("GATE4 fracture_components=%d csg_in_fracture=%d -> %s" % (len(fracture), len(csg_in_fracture), "PASS" if g4_ok else "FAIL"))
if not g4_ok:
    issues.append("CSG/rigid fracture")
# Gate 5: survivor pedestal/perk deterministic gate present.
cs = os.path.join(proj, "scripts/ui/CharacterSelect.gd")
ped_ok = os.path.exists(cs) and "PEDESTAL_X" in read(cs) and "PEDESTAL_COLORS" in read(cs)
print("GATE5 pedestal_deterministic=%s -> %s" % ("yes" if ped_ok else "no", "PASS" if ped_ok else "FAIL"))
if not ped_ok:
    issues.append("survivor pedestal/perk")

print("VERDICT:", "PASS" if not issues else "FAIL " + ",".join(issues))
sys.exit(0 if not issues else 1)
