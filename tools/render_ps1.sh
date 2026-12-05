#!/bin/bash
# PS1 rail render: headless frame of any GLB with the PS1 post style applied.
# Usage: render_ps1.sh <glb_res_path> <out_png>
set -e
cd /root/muakbank_zombie || exit 1
export HOME=/root
G=/root/Godot_v4.7-stable_linux.x86_64
export LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe GODOT_SILENCE_ROOT_WARNING=1
GLB="${1:-res://assets/models/cc0/animals/bear_grizzly.glb}"
OUT="${2:-/root/muakbank_zombie/ps1_preview.png}"
pkill -x Xvfb 2>/dev/null || true
sleep 1
Xvfb :98 -screen 0 540x960x24 >/tmp/ps1_xvfb.log 2>&1 &
sleep 3
export DISPLAY=:98
rm -f "$OUT"
PS1_GLB="$GLB" PS1_OUT="$OUT" timeout 240 "$G" \
  --rendering-method gl_compatibility --rendering-driver opengl3 \
  --resolution 540x960 res://tools/ps1_probe.tscn >/tmp/ps1_probe.log 2>&1 || true
grep -E "PS1_PROBE:" /tmp/ps1_probe.log | tail -3
ls -l "$OUT" 2>/dev/null || echo "MISSING: $OUT"
pkill -x Xvfb 2>/dev/null || true
