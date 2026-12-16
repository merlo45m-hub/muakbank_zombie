#!/usr/bin/env bash
# ============================================================================
# regression_smoke.sh — Muakbank Zombie CANONICAL regression smoke gate
# ----------------------------------------------------------------------------
# WHAT THIS IS
#   A single, deterministic, machine-parseable smoke suite that proves the game
#   machinery (script compilation, scene boots, player food API + GLoot wiring,
#   all SEVEN embedded mini-game WIN states) is sound after ANY change.
#
# HOW TO RUN (human or CI — identical command, identical verdict)
#       bash tools/regression_smoke.sh
#
# ACCEPTANCE RULE
#   Exit code 0  AND final stdout line "REGRESSION: PASS (N checks, M errors)"
#                                                          == GATE GREEN.
#   Exit code !=0 / final line "REGRESSION: FAIL (...)"    == GATE RED.
#   In CI: run the same command; the exit code IS the gate.
#
# CHECKS (in order — 23 checks total)
#   * cure_persistence: supplementary (not counted above) — fresh-process
#     save→reload persistence proof for GDD Issue #28 cure state.
#   * secret_transport_trigger: supplementary (not counted above) — SceneTree probe
#     asserting per-region secret-transport trigger behavior for GDD Issue #25 /
#     issue #83 (target correctness, unreachable no-hop, single hop, no double
#     fire). Stub WorldProgression + spy WorldHopManager; no game scene boot.
#   * boss_catalyst_probe: supplementary (not counted above) — SceneTree probe
#     proving GitHub Issue #86 boss catalyst tier gate: loot tier vs world level
#     boss spawn gate, catalyst grant on boss defeat, catalyst-gated cure
#     synthesis with exactly-once consume, and no-crash without managers.
#   1. import            : headless engine import with a FRESH .godot cache
#                          (rm -rf .godot), run in up to 3 passes until one pass is
#                          CLEAN, gated on that pass. Multiple passes are required
#                          because Godot's FIRST cold pass can transiently fail to
#                          resolve resources whose import remap artifacts are built in
#                          the SAME pass (observed on this tip: main_theme.tres
#                          ->assets/fonts/*.ttf 'Cannot open file
#                          res://.godot/imported/...' / 'referenced non-existent
#                          resource' — the files exist and pass 2-3 import clean; the
#                          Godot editor does the same repeated-pass import on first
#                          open). Any GENUINE defect (script parse error, missing or
#                          un-importable asset, broken theme) re-fails every retry
#                          pass and is caught when no pass goes clean.
#                          NOTE: --import exits 0 even when scripts fail to parse
#                          (verified), so this gate is log-based, not exit-code-based.
#   3. boot_dev          : boots res://scenes/dev/test_zombie.tscn headless for
#                          BOOT_FRAMES_DEV frames under xvfb-run.
#                          FAIL on 'Animation.*not found' / 'SCRIPT ERROR' /
#                          non-allowlisted 'ERROR:' line, or nonzero exit.
#   4. boot_game         : boots res://scenes/main/game.tscn (real game scene, level 1
#                          old_town) headless for BOOT_FRAMES_GAME frames under xvfb.
#                          Same failure criteria as check 2.
#   5. player_api        : runs the EXISTING probe tools/addon_probe.tscn (reused, not
#                          duplicated). Instantiates the real Player and asserts the
#                          public food API (get_food_count / has_food / add_food /
#                          consume_food_type / get_food_heal) against the GLoot-backed
#                          GootInventory, plus the DialogueManager resource parse.
#                          PASS = probe prints 'PROBE_RESULT: PASS' and exits 0.
#   6. minigames         : runs the EXISTING probe tools/minigame_win_probe.tscn
#                          (reused, not duplicated). Instantiates each REAL controller
#                          (BioGenerator / SpoilAndSurvive / LastStandStation /
#                          TriageRoundup / QuarantineBreach / ArmoryLockdown /
#                          EndgameExtraction) and drives each state machine to its
#                          WIN state within a bounded simulation.
#                          PASS = probe exits 0 AND prints exactly
#                          MINIGAME_COUNT 'WON=true' lines AND 'ALL WIN REACHABLE'.
#   7. scale_contract    : locked GLB + live gameplay AABB drift guard (verifier + in-engine).
#   8. scale_perf        : FpsMonitor sampling with GLB instanced.
#   9. strict_typing     : explicit return types + typed params (Issue #32).
#   10. dismantle_playtest: GDD Issue #26 full-chain dismantling regression (tool-tier gate
#                          -> joint disconnect -> loot -> sole-writer registries -> debris cap -> recycle).
#                          Lightweight: no scene load, all nodes created programmatically.
#   11. cure_endgame_playtest: GDD Issue #28 Cure synthesis, majority achievement threshold,
#                          and post-cure open world state verification.
#                          Lightweight: AchievementManager instantiated programmatically.
#   12. save_migration_playtest: SaveManager v5->v6 migration roundtrip. Writes v5-shaped payload
#                          via SaveSystem, loads through SaveManager._load_game(), asserts all
#                          C1-C4 default keys backfilled and version==6.
#                          Lightweight: SaveManager instantiated programmatically.
#   13. perf_control_path_playtest: control-path perf correctness — spawns 12 zombies via
#                          the real spawner, asserts separation still resolves overlaps,
#                          an attack still damages the enemy in front, and the cached
#                          live-enemy list matches live instances after killing 3 and
#                          recycling them. PASS = prints PERF_PATH_PASS=true.
#   14. glb_contract    : GLB asset contract gate (tools/verify_glb_assets.py) - orientation,
#                          bounds vs tools/glb_asset_contract.json, VXZ part/emissive schema.
#                          Stdlib-only; independent trimesh cross-check confirmed agreement.
#   15. perf_control_path : control-path perf correctness — 12 zombies via the real
#                          spawner; separation resolves overlaps, attack still damages,
#                          live-enemy cache == live-tree count after deaths.
#                          PASS = 'PERF_PATH_PASS=true'.
#   16. triage_l2_probe : Industrial Triage Roundup full win via the REAL controller with
#                          can_hop(2) gate open and tier-2 loot at completion.
#                          PASS = 'TRIAGE_L2_PASS=true' (task 6a).
#   17. quarantine_l2_probe : Industrial Quarantine Breach full win via the REAL controller
#                          (can_hop(2) gate, brace discovery, tier-2 loot). PASS =
#                          'QUARANTINE_L2_PASS=true' (task 6b).
#   18. quarantine_l3_probe : Bio-Lab Quarantine Breach full win (can_hop(3), real seal
#                          mechanics, tier-3 read). PASS = 'QUARANTINE_L3_PASS=true' (L3).
#   19. armory_l3_probe : Bio-Lab Armory full win (can_hop(3) ready+interact guards,
#                          checkpoint terminal, tier-3 roll via roll_loot sink,
#                          non-collision vs rooftop finale). PASS = 'ARMORY_L3_PASS=true'.
#   20. triage_l3_probe : Bio-Lab cryo-pod recovery full win (ready+interact can_hop(3)
#                          guards, dwell capture, escape penalty, tier-3 at win).
#                          PASS = 'TRIAGE_L3_PASS=true' (L3 family 3/3).
#   22. visual_assets : pre-build presentation gate — placeholder primitives,
#                          missing textures/sidecars on presentation surfaces,
#                          ledger-tracked via tools/visual_assets_exceptions.json (#63).
#   23. scene_resolves : engine-level reference-resolution validator — loads AND
#                          instantiates every presentation scene, counts resolved
#                          meshes (graveyard floor >=25). Catches static-invisible
#                          resource-type failures (#63 directive). PASS =
#                          'SCENE_RESOLVES_PASS=true'
# ALLOWLIST — the EXPLICIT set of tolerated lifecycle noise lines (only these
#   'ERROR'/warning lines may appear; anything else fails the gate):
#     - 'resources still in use at exit'                 Godot exit-time orphaned-resource report (fires on any heavy headless quit)
#     - 'RID allocations of type ... were leaked at exit'  dummy-renderer RID leak report emitted at exit
#     - 'Pages in use exist at exit in PagedAllocator:'    dummy-renderer / VariantPool allocator report at exit
#     - 'ObjectDB instances were leaked at exit'            object leak notice at exit (WARNING in 4.7; allowlisted for robustness)
#     - 'cannot connect to daemon tcp:5037'                adb/daemon probe noise on CI images — unrelated to game code
#     - 'llvmpipe' / 'libGL error' / 'Mesa'                software-GL driver chatter under xvfb-run
#     - 'GODOT_SILENCE_ROOT_WARNING'                       root-user boot notice (also suppressed via env)
#
# CONFIG (env overrides, all optional)
#   GODOT_BIN  engine binary      (default: /root/Godot_v4.7.2-stable_linux.x86_64)
#   TIMEOUT_S  per-step timeout s (default: 420; the fresh import is the slowest)
#   REUSE_IMPORT=1  keep .godot and skip the destructive fresh-import reset
#                   for LOCAL retry runs; CI default remains a clean import.
#   FAST_PROBE_TIMEOUT  fast preflight per-probe timeout s (default: 120)
# ============================================================================

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/root/Godot_v4.7.2-stable_linux.x86_64}"
TIMEOUT_S="${TIMEOUT_S:-420}"
FAST_PROBE_TIMEOUT="${FAST_PROBE_TIMEOUT:-120}"
XVFB_RUN="${XVFB_RUN:-xvfb-run -a}"

BOOT_FRAMES_DEV=180
BOOT_FRAMES_GAME=240
MINIGAME_COUNT=7
MINIGAME_SUMMARY="MINIWIN RESULT ALL WIN REACHABLE"

ALLOWED='resources still in use at exit|RID allocations of type .* were leaked at exit|RID allocations leaked|Pages in use exist at exit in PagedAllocator|ObjectDB instances were leaked at exit|cannot connect to daemon tcp:5037|llvmpipe|libGL error|Mesa|GODOT_SILENCE_ROOT_WARNING'

CHECK=0
FAST_DONE=()
ERRORS=0
PYTHON_BIN="${PYTHON_BIN:-python3}"
DETAILS=""
WORKDIR="$(mktemp -d /tmp/regression_smoke.XXXXXX)"

log()  { printf '%s\n' "$*"; }
# Fire a standardized telemetry webhook (type/severity/name/value/ts) on any
# regression failure. The notifier is fail-open: a webhook outage must NEVER
# break the build. Value is passed as a plain string; the notifier stores it as
# the event value. Non-blocking (>/dev/null 2>&1 || true).
notify_failure() {
    if [ -f "${PROJECT_ROOT}/tools/asset_registry_notify.py" ]; then
        "${PYTHON_BIN}" "${PROJECT_ROOT}/tools/asset_registry_notify.py" \
            --severity error --name "regression_failure" --value "$1" >/dev/null 2>&1 || true
    fi
}
bad()  { ERRORS=$((ERRORS + 1)); DETAILS="${DETAILS}${DETAILS:+; }$1"; log "  FAIL [$1]"; notify_failure "$1"; }

probe_done() { local n; for n in "${FAST_DONE[@]}"; do [ "$n" = "$1" ] && return 0; done; return 1; }

# scan_errors <logfile> <check_name> — the fixed error criteria for a run log:
# any animation-not-found, script error / parse error, or non-allowlisted ERROR.
scan_errors() {
    local logf="$1" name="$2" badline script_anim

    script_anim="$(grep -iE "animation[^.]*not found|not found[^.]*animation|SCRIPT ERROR|Parse Error" "$logf" || true)"
    if [ -n "$script_anim" ]; then
        bad "${name}: script/animation error present: $(printf '%s\n' "$script_anim" | head -1)"
        return
    fi

    badline="$(grep -E "^ERROR:|^SCRIPT ERROR:| ERROR:" "$logf" | grep -Ev "$ALLOWED" || true)"
    if [ -n "$badline" ]; then
        bad "${name}: non-allowlisted ERROR: $(printf '%s\n' "$badline" | head -1)"
        return
    fi
}

# run_scene <tscn> <check_name> <quit_after> <expected_marker> <expected_count>
run_scene() {
    local tscn="$1" name="$2" frames="$3" marker="$4" want="$5" rc got logf
    logf="${WORKDIR}/${name}.log"
    CHECK=$((CHECK + 1))
    log "[check ${CHECK}/23] ${name}: ${tscn} (${frames} frames max, xvfb)"
    # shellcheck disable=SC2086
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 $XVFB_RUN "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" "$tscn" --quit-after "$frames" > "$logf" 2>&1
    rc=$?
    if [ "$rc" -ne 0 ]; then
        [ "$rc" -eq 124 ] && bad "${name}: TIMEOUT after ${TIMEOUT_S}s" \
                          || bad "${name}: engine exited rc=${rc}"
        return
    fi
    scan_errors "$logf" "$name"
    if [ -n "$marker" ]; then
        got="$(grep -c "$marker" "$logf" || true)"
        if [ "$got" -ne "$want" ]; then
            bad "${name}: expected ${want}x '${marker}' in log, found ${got}"
        fi
    fi
}

# ---------------------------------------------------------------------------
log "=== Muakbank Zombie regression smoke gate ==="
log "project : ${PROJECT_ROOT}"
log "engine  : ${GODOT_BIN}"
log "logs    : ${WORKDIR}"

# --- pre-build asset registry gate (check 0/14) ------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] asset_registry: pre-build referenced-model path integrity"
REG_LOG="${WORKDIR}/asset_registry.log"
if [ -f "${PROJECT_ROOT}/tools/check_asset_registry.py" ]; then
    (cd "$PROJECT_ROOT" && "${PYTHON_BIN}" tools/check_asset_registry.py --no-notify) > "$REG_LOG" 2>&1 || true
    if grep -q "ASSET_REGISTRY_OK True" "$REG_LOG"; then
        log "  asset_registry: OK ($(grep 'ASSET_REGISTRY_REFS' "$REG_LOG" | tail -1))"
    else
        bad "asset_registry: broken reference ($(grep -E 'ASSET_REGISTRY_BROKEN|ASSET_REGISTRY_SIDECARS_MISSING' "$REG_LOG" | head -1))"
    fi
else
    bad "asset_registry: check_asset_registry.py missing"
fi

# --- 2/21 fresh headless import (regenerates .godot) ------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] import: fresh headless import until stable (max 3 passes)"
# REUSE_IMPORT=1 keeps .godot for LOCAL retry runs; CI default is clean import.
if [ "${REUSE_IMPORT:-0}" != "1" ]; then
    rm -rf "${PROJECT_ROOT}/.godot"
fi
# gitignored cache dir: worktree/CI checkouts may miss it; editor_doc_cache write fails
# inside import when absent, making the stability loop spin 3 passes for nothing.
mkdir -p "${PROJECT_ROOT}/godot/cache"

IMPORT_PASS=""
for p in 1 2 3; do
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --import > "${WORKDIR}/import${p}.log" 2>&1
    rc=$?
    if [ "$rc" -ne 0 ]; then
        [ "$rc" -eq 124 ] && bad "import: pass ${p} TIMEOUT after ${TIMEOUT_S}s" \
                          || bad "import: pass ${p} engine exited rc=${rc}"
        continue
    fi
    # A pass is 'clean' when it contains no script/animation/parse error and no
    # non-allowlisted ERROR line. Pass 1 of a cold cache is expected to be
    # racy (import remaps built in-pass); the first clean pass is the gate.
    _bad="$(grep -iE "animation[^.]*not found|not found[^.]*animation|SCRIPT ERROR|Parse Error|^ERROR:|^SCRIPT ERROR:| ERROR:" "${WORKDIR}/import${p}.log" \
        | grep -Ev "$ALLOWED" || true)"
    if [ -z "$_bad" ]; then
        IMPORT_PASS="$p"
        log "  import: pass ${p} clean (stable)"
        break
    fi
done
if [ -z "$IMPORT_PASS" ]; then
    _last="$(grep -iE "SCRIPT ERROR|Parse Error|^ERROR:" "${WORKDIR}/import3.log" | grep -Ev "$ALLOWED" | head -1 || true)"
    bad "import: never stable after 3 passes; last error: ${_last:-see import3.log}"
fi
unset _bad _last

# --- fast preflight: supplementary probes (manifest-driven, fail-fast) -------
# Runs after the import gate, before the expensive scene/engine checks.
# First failure exits FAIL immediately, before the slow numbered checks.
# Completed probe names are recorded so their duplicate supplementary blocks
# at the end are skipped while their PASS lines still print.
MANIFEST="${PROJECT_ROOT}/tools/fast_probe_manifest.json"
if [ -f "$MANIFEST" ]; then
    while IFS=$'\t' read -r fname fscript fmarker; do
        [ -n "$fname" ] || continue
        plog="${WORKDIR}/fast_${fname}.log"
        if timeout "${FAST_PROBE_TIMEOUT}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
            --headless --path "$PROJECT_ROOT" --script "$fscript" > "$plog" 2>&1; then
            if grep -q "$fmarker" "$plog"; then
                log "  preflight: $fname: $fmarker"
                FAST_DONE+=("$fname")
            else
                bad "fast preflight: $fname: PASS marker '$fmarker' missing"
                log "REGRESSION: FAIL (fast preflight: $fname)"
                exit 1
            fi
        else
            frc=$?
            if [ "$frc" -eq 124 ]; then
                bad "fast preflight: $fname: TIMEOUT after ${FAST_PROBE_TIMEOUT}s"
            else
                bad "fast preflight: $fname: engine exited rc=${frc}"
            fi
            log "REGRESSION: FAIL (fast preflight: $fname)"
            exit 1
        fi
    done < <(python3 - "$MANIFEST" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
for p in m.get("probes", []):
    print(f"{p['name']}\t{p['script']}\t{p['marker']}")
PY
    )
fi


# --- + 3/5 scene boots --------------------------------------------------
run_scene "res://scenes/dev/test_zombie.tscn"  "boot_dev"  "${BOOT_FRAMES_DEV}"  "" 0
run_scene "res://scenes/main/game.tscn"        "boot_game" "${BOOT_FRAMES_GAME}" "" 0

# --- player food API + GLoot wiring (existing probe, reused) ------------
run_scene "res://tools/addon_probe.tscn" "player_api" 3000 "PROBE_RESULT: PASS" 1

# --- mini-game WIN states (existing probe, reused) ----------------------
run_scene "res://tools/minigame_win_probe.tscn" "minigames_win" 3000 "WON=true" "${MINIGAME_COUNT}"
if ! grep -q "${MINIGAME_SUMMARY}" "${WORKDIR}/minigames_win.log" 2>/dev/null; then
    bad "minigames_win: summary line '${MINIGAME_SUMMARY}' missing from log"
fi

# --- scale-lock drift guard: GLB verifier + in-engine live AABB ----------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] scale_contract: locked GLB + live gameplay AABB drift guard"
SCALE_LOG="${WORKDIR}/scale_contract.log"
if [ -f "${PROJECT_ROOT}/tools/blender/verify_scale_contract.py" ]; then
    (cd "$PROJECT_ROOT" && python3 tools/blender/verify_scale_contract.py) > "$SCALE_LOG" 2>&1 || true
    if grep -q "VERIFY_OK True" "$SCALE_LOG"; then
        log "  scale_contract: GLB lock OK"
    else
        bad "scale_contract: verifier did not report VERIFY_OK True ($(grep VERIFY_OK "$SCALE_LOG" | tail -1))"
    fi
else
    bad "scale_contract: verify_scale_contract.py missing"
fi
# in-engine: instance the GLB and assert live world AABBs match locked dims
RUNTIME_LOG="${WORKDIR}/scale_runtime.log"
if [ -f "${PROJECT_ROOT}/tools/tests/scale_runtime_playtest.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/scale_runtime_playtest.gd > "$RUNTIME_LOG" 2>&1
    if grep -q "RUNTIME_PASS=true" "$RUNTIME_LOG"; then
        _drift="$(grep 'LIVE_AABB' "$RUNTIME_LOG" | tail -1)"
        log "  scale_runtime: live AABB guard OK (${_drift})"
    else
        bad "scale_runtime: RUNTIME_PASS=true missing ($(grep -E 'RUNTIME_FAIL|drift=' "$RUNTIME_LOG" | tail -1)"
    fi
else
    bad "scale_runtime: playtest missing"
fi
unset _drift

# --- runtime perf monitoring with the asset resident --------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] scale_perf: FpsMonitor sampling with GLB instanced"
PERF_LOG="${WORKDIR}/scale_perf.log"
if [ -f "${PROJECT_ROOT}/tools/tests/scale_perf_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/scale_perf_probe.gd > "$PERF_LOG" 2>&1
    if grep -q "PERF_MONITORED=true" "$PERF_LOG"; then
        log "  scale_perf: FpsMonitor OK ($(grep 'FPSMON_AVG_FPS' "$PERF_LOG" | tail -1))"
    else
        bad "scale_perf: PERF_MONITORED=true missing ($(grep -E 'PERF_FAIL|SCRIPT ERROR' "$PERF_LOG" | tail -1)"
    fi
else
    bad "scale_perf: probe missing"
fi

# --- 8/21 strict typing gate (Issue #32) -------------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] strict_typing: explicit return types + typed params"
STRICT_LOG="${WORKDIR}/strict_typing.log"
if (cd "$PROJECT_ROOT" && "${PYTHON_BIN}" tools/check_gdscript_strict.py --gate .) > "$STRICT_LOG" 2>&1; then
    log "  strict_typing: OK ($(grep 'STRICT_GATE' "$STRICT_LOG" | tail -1))"
else
    bad "strict_typing: $(grep -E 'STRICT_GATE|  FIX' "$STRICT_LOG" | head -1)"
fi

# --- 9/21 dismantle playtest (GDD Issue #26) ----------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] dismantle_playtest: GDD26 full-chain dismantling regression"
DISMANTLE_LOG="${WORKDIR}/dismantle_playtest.log"
if [ -f "${PROJECT_ROOT}/tools/tests/dismantle_playtest.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 $XVFB_RUN "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/dismantle_playtest.gd > "$DISMANTLE_LOG" 2>&1
    if grep -q "GDD26_PASS=true" "$DISMANTLE_LOG"; then
        log "  dismantle_playtest: GDD26_PASS=true"
    else
        bad "dismantle_playtest: GDD26_PASS=true missing ($(grep -E 'GDD26_FAIL|SCRIPT ERROR' "$DISMANTLE_LOG" | tail -1))"
    fi
else
    bad "dismantle_playtest: playtest missing"
fi

# --- 10/21 cure endgame playtest (GDD Issue #28) --------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] cure_endgame_playtest: GDD28 cure synthesis & post-cure"
CURE_LOG="${WORKDIR}/cure_endgame_playtest.log"
if [ -f "${PROJECT_ROOT}/tools/tests/cure_endgame_playtest.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 $XVFB_RUN "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/cure_endgame_playtest.gd > "$CURE_LOG" 2>&1
    CURE_RC=$?
    if [ "$CURE_RC" -ne 0 ]; then
        if [ "$CURE_RC" -eq 124 ]; then
            bad "cure_endgame_playtest: TIMEOUT after ${TIMEOUT_S}s"
        else
            bad "cure_endgame_playtest: engine exited rc=${CURE_RC}"
        fi
    elif grep -q "GDD28_CURE_PASS=true" "$CURE_LOG"; then
        log "  cure_endgame_playtest: GDD28_CURE_PASS=true"
    else
        bad "cure_endgame_playtest: GDD28_CURE_PASS=true missing ($(grep -E 'GDD28_CURE_FAIL|SCRIPT ERROR' "$CURE_LOG" | tail -1))"
    fi
else
    bad "cure_endgame_playtest: playtest missing"
fi

# --- 11/21 save migration roundtrip (v5 -> v6) ----------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] save_migration_playtest: SaveManager v5->v6 migration roundtrip"
MIGRATE_LOG="${WORKDIR}/save_migration_playtest.log"
if [ -f "${PROJECT_ROOT}/tools/tests/save_migration_playtest.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 $XVFB_RUN "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/save_migration_playtest.gd > "$MIGRATE_LOG" 2>&1
    if grep -q "MIGRATION_ROUNDTRIP_PASS=true" "$MIGRATE_LOG"; then
        log "  save_migration_playtest: MIGRATION_ROUNDTRIP_PASS=true"
    else
        bad "save_migration_playtest: MIGRATION_ROUNDTRIP_PASS=true missing ($(grep -E 'FAIL:|MIGRATION_ROUNDTRIP_FAIL|SCRIPT ERROR' "$MIGRATE_LOG" | tr '\n' ' | '))"
    fi
else
    bad "save_migration_playtest: playtest missing"
fi

# --- 12/21 world_hop_bidirectional playtest (GDD Issue #25 / C1) ---------------
# Heavy: instantiates full game.tscn + WorldProgression + WorldHopManager + waits for hops.
# Belongs in nightly-regression.yml, not the fast PR gate. NOT counted as a check.
log "[skip] world_hop_bidirectional_playtest: gated in nightly-regression.yml (heavy multi-scene boot: game.tscn + 3x secret hops, up to 1800 frames)"

# --- 14/21 GLB asset contract (orientation/bounds/parts, Issue #14 automation) -----
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] glb_contract: GLB orientation + locked dims + VXZ part schema"
if python3 tools/verify_glb_assets.py "$PROJECT_ROOT" > "$WORKDIR/glb_contract.log" 2>&1; then
    log "  glb_contract: $(grep 'GLB_CONTRACT:' "$WORKDIR/glb_contract.log" | tail -1)"
else
    bad "glb_contract: $(grep -E 'VIOLATION|CONTRACT MISSING|GLB_CONTRACT:' "$WORKDIR/glb_contract.log" | head -4 | tr '\n' ' ')"
fi

# --- 14/21 asset contract (in-engine gate, Issue #14 automation) ----------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] asset_contract: engine-side GLB contract gate"
ASSET_LOG="${WORKDIR}/asset_contract.log"
if [ -f "${PROJECT_ROOT}/tools/tests/asset_contract_playtest.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN"         --headless --path "$PROJECT_ROOT" --script tools/tests/asset_contract_playtest.gd > "$ASSET_LOG" 2>&1
    if grep -q "ASSET_CONTRACT_PASS=true" "$ASSET_LOG"; then
        log "  asset_contract: ASSET_CONTRACT_PASS=true"
    else
        bad "asset_contract: ASSET_CONTRACT_PASS=true missing ($(grep -E 'ASSET_CONTRACT_FAIL|SCRIPT ERROR' "$ASSET_LOG" | tail -1))"
    fi
else
    bad "asset_contract: playtest missing"
fi


# --- 15/21 perf control-path playtest (control-path performance fixes) --------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] perf_control_path_playtest: control-path perf correctness"
PERF_LOG="${WORKDIR}/perf_control_path.log"
if [ -f "${PROJECT_ROOT}/tools/tests/perf_control_path_playtest.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 $XVFB_RUN "$GODOT_BIN"         --headless --path "$PROJECT_ROOT" --script tools/tests/perf_control_path_playtest.gd > "$PERF_LOG" 2>&1
    if grep -q "PERF_PATH_PASS=true" "$PERF_LOG"; then
        log "  perf_control_path_playtest: PERF_PATH_PASS=true"
    else
        bad "perf_control_path_playtest: PERF_PATH_PASS=true missing ($(grep -E 'PERF_PATH_FAIL|SCRIPT ERROR|FAIL:' "$PERF_LOG" | tr '\n' ' | '))"
    fi
else
    bad "perf_control_path_playtest: playtest missing"
fi

# --- 14/21 GLB asset contract (orientation/bounds/parts, Issue #14 automation) -----
CHECK=$((CHECK + 1))

# --- 16/21 Industrial triage round-up full-win probe (task 6a) --------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] triage_l2_probe: Industrial triage win + tier-2 loot"
L2_LOG="${WORKDIR}/triage_l2.log"
if [ -f "${PROJECT_ROOT}/tools/tests/triage_l2_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/triage_l2_probe.gd > "$L2_LOG" 2>&1
    if grep -q "TRIAGE_L2_PASS=true" "$L2_LOG"; then
        log "  triage_l2_probe: TRIAGE_L2_PASS=true"
    else
        bad "triage_l2_probe: TRIAGE_L2_PASS=true missing ($(grep -E 'TRIAGE_L2_PROBE|SCRIPT ERROR' "$L2_LOG" | tail -1))"
    fi
else
    bad "triage_l2_probe: probe file missing"
fi

# --- 17/21 Industrial quarantine breach full-win probe (task 6b) -------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] quarantine_l2_probe: Industrial breach win + tier-2 loot"
QL2_LOG="${WORKDIR}/quarantine_l2.log"
if [ -f "${PROJECT_ROOT}/tools/tests/quarantine_l2_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/quarantine_l2_probe.gd > "$QL2_LOG" 2>&1
    if grep -q "QUARANTINE_L2_PASS=true" "$QL2_LOG"; then
        log "  quarantine_l2_probe: QUARANTINE_L2_PASS=true"
    else
        bad "quarantine_l2_probe: QUARANTINE_L2_PASS=true missing ($(grep -E 'QUARANTINE_L2|SCRIPT ERROR' "$QL2_LOG" | tail -1))"
    fi
else
    bad "quarantine_l2_probe: probe file missing"
fi

# --- 18/21 Bio-Lab quarantine breach full-win probe ------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] quarantine_l3_probe: Bio-Lab breach win + tier-3"
Q3_LOG="${WORKDIR}/quarantine_l3.log"
if [ -f "${PROJECT_ROOT}/tools/tests/quarantine_l3_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/quarantine_l3_probe.gd > "$Q3_LOG" 2>&1
    if grep -q "QUARANTINE_L3_PASS=true" "$Q3_LOG"; then
        log "  quarantine_l3_probe: QUARANTINE_L3_PASS=true"
    else
        bad "quarantine_l3_probe: QUARANTINE_L3_PASS=true missing ($(grep -E 'QUARANTINE_L3|SCRIPT ERROR' "$Q3_LOG" | tail -1))"
    fi
else
    bad "quarantine_l3_probe: probe file missing"
fi

# --- 19/21 Bio-Lab armory lockdown full-win probe ---------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] armory_l3_probe: Bio-Lab armory win + tier-3 roll"
A3_LOG="${WORKDIR}/armory_l3.log"
if [ -f "${PROJECT_ROOT}/tools/tests/armory_l3_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/armory_l3_probe.gd > "$A3_LOG" 2>&1
    if grep -q "ARMORY_L3_PASS=true" "$A3_LOG"; then
        log "  armory_l3_probe: ARMORY_L3_PASS=true"
    else
        bad "armory_l3_probe: ARMORY_L3_PASS=true missing ($(grep -E 'ARMORY_L3|SCRIPT ERROR' "$A3_LOG" | tail -1))"
    fi
else
    bad "armory_l3_probe: probe file missing"
fi

# --- Bio-Lab cryo triage full-win probe -------------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] triage_l3_probe: Bio-Lab cryo recovery win + tier-3"
T3_LOG="${WORKDIR}/triage_l3.log"
if [ -f "${PROJECT_ROOT}/tools/tests/triage_l3_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/triage_l3_probe.gd > "$T3_LOG" 2>&1
    if grep -q "TRIAGE_L3_PASS=true" "$T3_LOG"; then
        log "  triage_l3_probe: TRIAGE_L3_PASS=true"
    else
        bad "triage_l3_probe: TRIAGE_L3_PASS=true missing ($(grep -E 'TRIAGE_L3|SCRIPT ERROR' "$T3_LOG" | tail -1))"
    fi
else
    bad "triage_l3_probe: probe file missing"
fi

# --- 22/22 visual assets gate ----------------------------------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] visual_assets: presentation placeholder/texture scan"
VA_LOG="${WORKDIR}/visual_assets.log"
timeout 180 python3 "${PROJECT_ROOT}/tools/verify_visual_assets.py" > "$VA_LOG" 2>&1
VA_RC=$?
if [ "$VA_RC" -eq 0 ]; then
    log "  visual_assets: $(grep -o 'VISUAL_ASSETS: PASS.*' "$VA_LOG" | tail -1)"
else
    bad "visual_assets: gate rc=${VA_RC} ($(grep -E 'VISUAL_ASSETS: (FAIL|SCOPE)' "$VA_LOG" | tail -1))"
    grep "  ISSUE " "$VA_LOG" | head -6
fi

# --- 23/23 scene reference resolution (engine validator) -------------------------
CHECK=$((CHECK + 1))
log "[check ${CHECK}/23] scene_resolves: presentation scenes instantiate with resolved meshes"
SR_LOG="${WORKDIR}/scene_resolves.log"
timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
    --headless --path "$PROJECT_ROOT" --script tools/tests/verify_scene_resolves.gd > "$SR_LOG" 2>&1
if grep -q "SCENE_RESOLVES_PASS=true" "$SR_LOG"; then
    log "  scene_resolves: $(grep -o 'SCENE_RESOLVES_PASS=true.*' "$SR_LOG" | tail -1)"
else
    bad "scene_resolves: PASS marker missing ($(grep -m1 'SCENE_RESOLVES_FAIL' "$SR_LOG" || tail -1 "$SR_LOG"))"
fi

# --- supplementary: GDD Issue #28 cure save→reload persistence (fresh process) --
# Clearly labeled supplementary check — NOT part of the numbered 23; the
# denominator stays 23 and no existing label is renumbered.
PERSIST_LOG="${WORKDIR}/cure_persistence.log"
if [ -x "${PROJECT_ROOT}/tools/tests/cure_persistence_harness.sh" ]; then
    "${PROJECT_ROOT}/tools/tests/cure_persistence_harness.sh" > "$PERSIST_LOG" 2>&1
    PERSIST_RC=$?
    if [ "$PERSIST_RC" -eq 0 ]; then
        log "  cure_persistence: fresh-process save→reload cure persistence OK"
    else
        bad "cure_persistence: fresh-process save→reload failed (rc=${PERSIST_RC})"
        tail -n 5 "$PERSIST_LOG" | while IFS= read -r persist_line; do log "  | $persist_line"; done
    fi
else
    bad "cure_persistence: harness missing or not executable"
fi

# --- supplementary: GDD Issue #25 secret transport trigger probe (#83) ------
# Lightweight SceneTree probe: stub WorldProgression + spy WorldHopManager;
# trigger helper instantiated per region, no game scene boot.
# Clearly labeled supplementary check — NOT part of the numbered 23; the
# denominator stays 23 and no existing label is renumbered.
TRIGGER_LOG="${WORKDIR}/secret_transport_trigger.log"
if probe_done secret_transport_trigger; then
    log "  secret_transport_trigger: SECRET_TRANSPORT_TRIGGER_PASS=true (fast preflight)"
elif [ -f "${PROJECT_ROOT}/tools/tests/secret_transport_trigger_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/secret_transport_trigger_probe.gd > "$TRIGGER_LOG" 2>&1
    TRIGGER_RC=$?
    if [ "$TRIGGER_RC" -ne 0 ]; then
        if [ "$TRIGGER_RC" -eq 124 ]; then
            bad "secret_transport_trigger: TIMEOUT after ${TIMEOUT_S}s"
        else
            bad "secret_transport_trigger: engine exited rc=${TRIGGER_RC}"
        fi
    elif grep -q "SECRET_TRANSPORT_TRIGGER_PASS=true" "$TRIGGER_LOG"; then
        log "  secret_transport_trigger: SECRET_TRANSPORT_TRIGGER_PASS=true"
    else
        bad "secret_transport_trigger: PASS marker missing ($(grep -E 'SECRET_TRANSPORT_TRIGGER_FAIL|SCRIPT ERROR' "$TRIGGER_LOG" | tail -1))"
    fi
else
    bad "secret_transport_trigger: probe file missing"
fi

# --- supplementary: GDD Issue #84 collection bonus probe ---------------------
# SceneTree probe (_initialize(), no get_tree()): stub CollectionManager and
# prove zero-bonus baseline vs nonzero bonus at the effect sink (get_bonuses)
# for both player damage and dismantle loot yield.
# Clearly labeled supplementary check — NOT part of the numbered 23; the
# denominator stays 23 and no existing label is renumbered.
BONUS_LOG="${WORKDIR}/collection_bonus_probe.log"
if probe_done collection_bonus; then
    log "  collection_bonus: COLLECTION_BONUS_PROBE_PASS=true (fast preflight)"
elif [ -f "${PROJECT_ROOT}/tools/tests/collection_bonus_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN"         --headless --path "$PROJECT_ROOT" --script tools/tests/collection_bonus_probe.gd > "$BONUS_LOG" 2>&1
    BONUS_RC=$?
    if [ "$BONUS_RC" -ne 0 ]; then
        if [ "$BONUS_RC" -eq 124 ]; then
            bad "collection_bonus_probe: TIMEOUT after ${TIMEOUT_S}s"
        else
            bad "collection_bonus_probe: engine exited rc=${BONUS_RC}"
        fi
    elif grep -q "COLLECTION_BONUS_PROBE_PASS=true" "$BONUS_LOG"; then
        log "  collection_bonus_probe: COLLECTION_BONUS_PROBE_PASS=true"
    else
        bad "collection_bonus_probe: PASS marker missing ($(grep -E 'COLLECTION_BONUS_PROBE_FAIL|SCRIPT ERROR' "$BONUS_LOG" | tail -1))"
    fi
else
    bad "collection_bonus_probe: probe file missing"
fi

# --- supplementary: GDD Issue #85 registry record probe --------------------
# SceneTree probe (_initialize(), no get_tree()): stub a registry manager and
# prove dismantle loot ids (string drops) reach record_item() and boss/wave
# kill ids reach record_defeat() at the CollectionManager API sink; the
# no-manager case proves no crash.
# Clearly labeled supplementary check — NOT part of the numbered 23; the
# denominator stays 23 and no existing label is renumbered.
REGISTRY_LOG="${WORKDIR}/registry_record_probe.log"
if probe_done registry_record; then
    log "  registry_record: REGISTRY_RECORD_PROBE_PASS=true (fast preflight)"
elif [ -f "${PROJECT_ROOT}/tools/tests/registry_record_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN"         --headless --path "$PROJECT_ROOT" --script tools/tests/registry_record_probe.gd > "$REGISTRY_LOG" 2>&1
    REGISTRY_RC=$?
    if [ "$REGISTRY_RC" -ne 0 ]; then
        if [ "$REGISTRY_RC" -eq 124 ]; then
            bad "registry_record_probe: TIMEOUT after ${TIMEOUT_S}s"
        else
            bad "registry_record_probe: engine exited rc=${REGISTRY_RC}"
        fi
    elif grep -q "REGISTRY_RECORD_PROBE_PASS=true" "$REGISTRY_LOG"; then
        log "  registry_record_probe: REGISTRY_RECORD_PROBE_PASS=true"
    else
        bad "registry_record_probe: PASS marker missing ($(grep -E 'REGISTRY_RECORD_PROBE_FAIL|SCRIPT ERROR' "$REGISTRY_LOG" | tail -1))"
    fi
else
    bad "registry_record_probe: probe file missing"
fi

# --- supplementary: GitHub Issue #86 boss catalyst tier gate probe ----------
# SceneTree probe (_initialize(), no get_tree()): stub CollectionManager via
# tools/tests/stubs/mock_catalyst_collection.gd, drive production
# AchievementManager / WorldProgression / WaveManager / CureCatalysts by path
# plus call(), and prove (a) the boss gate blocks spawn when active loot tier
# < world level and allows when >=, (b) record_boss_defeat grants one catalyst
# via CollectionManager, (c) can_synthesize_cure fails without catalysts,
# succeeds with catalysts, and synthesize_cure consumes them exactly once, and
# (d) no manager/gate node => no crash.
# Clearly labeled supplementary check — NOT part of the numbered 23; the
# denominator stays 23 and no existing label is renumbered.
CATALYST_LOG="${WORKDIR}/boss_catalyst_probe.log"
if probe_done boss_catalyst; then
    log "  boss_catalyst: BOSS_CATALYST_PROBE_PASS=true (fast preflight)"
elif [ -f "${PROJECT_ROOT}/tools/tests/boss_catalyst_probe.gd" ]; then
    timeout "${TIMEOUT_S}" env GODOT_SILENCE_ROOT_WARNING=1 "$GODOT_BIN" \
        --headless --path "$PROJECT_ROOT" --script tools/tests/boss_catalyst_probe.gd > "$CATALYST_LOG" 2>&1
    CATALYST_RC=$?
    if [ "$CATALYST_RC" -ne 0 ]; then
        if [ "$CATALYST_RC" -eq 124 ]; then
            bad "boss_catalyst_probe: TIMEOUT after ${TIMEOUT_S}s"
        else
            bad "boss_catalyst_probe: engine exited rc=${CATALYST_RC}"
        fi
    elif grep -q "BOSS_CATALYST_PROBE_PASS=true" "$CATALYST_LOG"; then
        log "  boss_catalyst_probe: BOSS_CATALYST_PROBE_PASS=true"
    else
        bad "boss_catalyst_probe: PASS marker missing ($(grep -E 'BOSS_CATALYST_PROBE_FAIL|SCRIPT ERROR' "$CATALYST_LOG" | tail -1))"
    fi
else
    bad "boss_catalyst_probe: probe file missing"
fi

# ---------------------------------------------------------------------------
# Verdict — MUST be the last stdout line (machine-parseable).
if [ "${ERRORS}" -eq 0 ]; then
    log "REGRESSION: PASS (${CHECK} checks, 0 errors)"
    exit 0
else
    log "REGRESSION: FAIL (${DETAILS})"
    exit 1
fi
