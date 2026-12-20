"""Builds the exercise clips with a muscle-highlight intro pause."""
import bpy, sys, importlib, json, os
import fitform_pose as fp, fitform_squat as fs, fitform_bicep as fb, fitform_moves as fm

FPS = 30
SETUP_SEC = 1.0                # lunge step / press lift, before the rep and (reversed) after it
INTRO = (0.15, 1.1, 0.15)     # glow switch-on, hold, switch-off while standing still (short switches: no streaks)

def ease(t): return t * t * (3 - 2 * t)

def timeline(phases):
    vals = []
    for sec, a, b in phases:
        n = round(sec * FPS); vals += [a + (b - a) * ease(i / n) for i in range(n)]
    return vals

def intro_glow():
    fi, hold, fo = (round(s * FPS) for s in INTRO)
    return [ease(i / fi) for i in range(fi)] + [1.0] * hold + [1 - ease(i / fo) for i in range(fo)]

def build(exercise):
    intro = intro_glow(); n0 = len(intro)
    setup, names = None, None
    if exercise == "bicep_curl":
        rep = timeline([(1.6, 0, 1), (0.6, 1, 1), (2.0, 1, 0)]); action_name, pose = "BicepCurl", lambda c: (fp.reset(), fp.curl_pose(c), fp.grip(1.0, "X", 1))
        shape = {("FitForm_Human", "BicepFlex"): lambda f, c: c,
                 ("BicepGlow", "Flex"): lambda f, c: c,
                 ("BicepGlow", "Glow"): lambda f, c: intro[f] if f < n0 else fb.glow_value(c)}
    elif exercise == "squat":
        rep = timeline([(1.8, 0, 1), (0.8, 1, 1), (1.8, 1, 0)]); action_name, pose = "Squat", fs.squat_pose
        shape = {("LegGlow", "Glow"): lambda f, c: intro[f] if f < n0 else fb.glow_value(c)}
    elif exercise == "lunge":
        rep = timeline([(1.8, 0, 1), (0.6, 1, 1), (1.8, 1, 0)]); action_name, pose = "Lunge", fm.lunge_pose
        shape = {("LegGlow", "Glow"): lambda f, c: intro[f] if f < n0 else fb.glow_value(c)}
        setup = (SETUP_SEC, fm.lunge_step_pose)
        names = ["Rest", "Step forward", "Lower", "Hold", "Push up", "Step back"]
    elif exercise in ("shoulder_press", "lateral_raise"):
        rep = timeline([(1.4, 0, 1), (0.4, 1, 1), (2.0, 1, 0)])
        action_name, pose = {"shoulder_press": ("ShoulderPress", fm.press_pose),
                             "lateral_raise": ("LateralRaise", fm.raise_pose)}[exercise]
        shape = {("DeltGlow", "Glow"): lambda f, c: intro[f] if f < n0 else fb.glow_value(c)}
        if exercise == "shoulder_press":
            setup = (SETUP_SEC, fm.press_setup_pose)
            names = ["Rest", "Lift to shoulders", "Press up", "Hold", "Lower", "Arms down"]
    else:
        raise ValueError(exercise)
    # frames: (pose function, its argument, rep progress for the glow)
    if setup is None:
        frames = [(pose, 0.0, 0.0)] * n0 + [(pose, v, v) for v in rep]
        names = names or ["Rest", "Down", "Hold", "Up"]
        phase_frames = [n0] + _phase_lengths(exercise)
    else:
        sec, spose = setup
        into, out = timeline([(sec, 0, 1)]), timeline([(sec, 1, 0)])
        frames = ([(spose, 0.0, 0.0)] * n0 + [(spose, v, 0.0) for v in into]
                  + [(pose, v, v) for v in rep] + [(spose, v, 0.0) for v in out])
        phase_frames = [n0, len(into)] + _phase_lengths(exercise) + [len(out)]
    N = len(frames)
    rig = fp.rig()
    old = bpy.data.actions.get(action_name)
    if old: bpy.data.actions.remove(old)
    act = bpy.data.actions.new(action_name); act.use_fake_user = True
    rig.animation_data.action = act
    prev = {}
    for f in list(range(0, N, 3)) + [N - 1, N]:
        fn, arg, _ = frames[f % N]; fn(arg)
        for pb in rig.pose.bones:
            q = pb.rotation_quaternion
            if pb.name in prev and prev[pb.name].dot(q) < 0:    # same rotation, nearer sign: no spin between keys
                pb.rotation_quaternion = -q
            prev[pb.name] = pb.rotation_quaternion.copy()
            pb.keyframe_insert("rotation_quaternion", frame=f); pb.keyframe_insert("location", frame=f)
    for (obj, key), fn in shape.items():
        sk = bpy.data.objects[obj].data.shape_keys
        if sk.animation_data is None: sk.animation_data_create()
        sk.animation_data.action = act
        kb = sk.key_blocks[key]
        for f in range(N + 1):                      # every frame: no overshoot on the glow ramps
            kb.value = fn(f % N, frames[f % N][2]); kb.keyframe_insert("value", frame=f)
    _write_segments(exercise, names, phase_frames, N)
    return action_name, N

def _phase_lengths(exercise):
    """Frame counts of the rep phases, same numbers as the timelines above."""
    secs = {"bicep_curl": (1.6, 0.6, 2.0), "squat": (1.8, 0.8, 1.8), "lunge": (1.8, 0.6, 1.8),
            "shoulder_press": (1.4, 0.4, 2.0), "lateral_raise": (1.4, 0.4, 2.0)}[exercise]
    return [round(s * FPS) for s in secs]

SEGMENTS = os.path.join(os.path.dirname(__file__), "tutorial_segments.json")

def _write_segments(exercise, names, phase_frames, n):
    """Phase start/end seconds per clip, for the app's step-by-step player."""
    assert sum(phase_frames) == n, (phase_frames, n)
    segs, t = [], 0
    for name, k in zip(names, phase_frames):
        segs.append({"name": name, "start": round(t / FPS, 3), "end": round((t + k) / FPS, 3)}); t += k
    data = json.load(open(SEGMENTS)) if os.path.exists(SEGMENTS) else {}
    data[exercise] = {"loopSeconds": round(n / FPS, 3), "segments": segs}
    json.dump(data, open(SEGMENTS, "w"), indent=2)
    print("segments", exercise, segs)
