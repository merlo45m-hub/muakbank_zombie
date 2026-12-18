extends SceneTree
"""Generic frame capture for any Godot 4 project.

Runs under a virtual display (xvfb-run). Loads a scene (default: the project
main scene), waits N frames, grabs the viewport as PNG, optionally grabs a
second frame after M more frames and reports a pixel diff.

Args (after --):
  --scene  res://path/to/scene.tscn   (default: application/run/main_scene)
  --wait   frames before the first shot (default 30)
  --out    PNG path for the first frame (default /tmp/cap_1.png)
  --wait2  frames before the second shot (default 0 = no diff)
  --out2   PNG path for the second frame
"""

var wait_frames := 30
var wait2 := 0
var out := "/tmp/cap_1.png"
var out2 := "/tmp/cap_2.png"
var scene_path := ""
var frames := 0
var phase := 0
var img1: Image = null


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    var i := 0
    while i < args.size():
        match args[i]:
            "--scene":
                i += 1
                if i < args.size():
                    scene_path = args[i]
            "--wait":
                i += 1
                if i < args.size():
                    wait_frames = int(args[i])
            "--out":
                i += 1
                if i < args.size():
                    out = args[i]
            "--wait2":
                i += 1
                if i < args.size():
                    wait2 = int(args[i])
            "--out2":
                i += 1
                if i < args.size():
                    out2 = args[i]
        i += 1

    if scene_path == "":
        scene_path = String(ProjectSettings.get_setting(
            "application/run/main_scene", "res://"))
    var packed = load(scene_path)
    if packed == null or not (packed is PackedScene):
        print("CAPTURE_JSON:" + JSON.stringify({
            "ok": false, "error": "cannot load scene: " + scene_path}))
        quit(1)
        return
    get_root().add_child(packed.instantiate())
    print("CAPTURE_JSON:" + JSON.stringify({
        "ok": true, "scene": scene_path, "wait_frames": wait_frames, "wait2": wait2}))


func _process(_delta: float) -> bool:
    frames += 1
    if phase == 0 and frames >= wait_frames:
        var img := get_root().get_viewport().get_texture().get_image()
        if img == null:
            print("CAPTURE_JSON:" + JSON.stringify({"ok": false, "error": "no viewport image"}))
            quit(1)
            return true
        var saved := img.save_png(out)
        img1 = img
        if saved != OK:
            print("CAPTURE_JSON:" + JSON.stringify({
                "ok": false, "error": "save_png failed: " + str(saved), "out": out}))
            quit(1)
            return true
        if wait2 <= 0 or out2 == "":
            print("CAPTURE_JSON:" + JSON.stringify({
                "ok": true, "scene": scene_path, "png": out, "wait_frames": wait_frames}))
            quit(0)
            return true
        phase = 1
        frames = 0
    elif phase == 1 and frames >= wait2:
        var img2 := get_root().get_viewport().get_texture().get_image()
        if img2 == null:
            print("CAPTURE_JSON:" + JSON.stringify({"ok": false, "error": "no viewport image"}))
            quit(1)
            return true
        var saved2 := img2.save_png(out2)
        var diff := 0
        var w: int = min(img1.get_width(), img2.get_width())
        var h: int = min(img1.get_height(), img2.get_height())
        var total: int = w * h
        for y in range(h):
            for x in range(w):
                var a := img1.get_pixel(x, y)
                var b := img2.get_pixel(x, y)
                var dr: float = abs(a.r - b.r)
                var dg: float = abs(a.g - b.g)
                var db: float = abs(a.b - b.b)
                diff += 1 if max(dr, max(dg, db)) > 0.08 else 0
        diff += (img1.get_width() * img1.get_height() - total) + (img2.get_width() * img2.get_height() - total)
        var pct: float = (float(diff) / float(total) * 100.0) if total > 0 else 0.0
        print("CAPTURE_JSON:" + JSON.stringify({
            "ok": saved2 == OK, "scene": scene_path, "png": out, "png2": out2,
            "diff_pixels": diff, "diff_pct": pct, "wait_frames": wait_frames, "wait2": wait2}))
        quit(0 if saved2 == OK else 1)
        return true
    return false
