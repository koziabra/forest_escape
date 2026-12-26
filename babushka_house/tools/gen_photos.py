"""Старые семейные фотографии: люди из human.py -> Blender Cycles -> состаривание.
Нужен bpy (pip install bpy). python gen_photos.py [кадр ...] [--fast] [--atlas]; результат: textures/photos.png"""
import bpy, sys, os, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.ndimage import gaussian_filter as gf
import human as H
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
OUT = os.environ.get("PHOTO_TMP", "/tmp"); FAST = "--fast" in sys.argv; TEX = H.A + "/textures/"
SUIT = "outfit_male_elegantsuit01"

def mat(name, img=None, col=(1, 1, 1), rough=.6, sss=0., alpha=False, bump=0., gray=None, noise=0., spec=.4, nscale=60.):
    m = bpy.data.materials.new(name); m.use_nodes = True; N, L = m.node_tree.nodes, m.node_tree.links; b = N["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough; b.inputs["Specular IOR Level"].default_value = spec; b.inputs["Base Color"].default_value = (*col, 1)
    h = None
    if img:
        t = N.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(TEX + img, check_existing=True); c = t.outputs["Color"]
        mx = N.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.inputs[0].default_value = 1; L.new(c, mx.inputs[6]); mx.inputs[7].default_value = (*col, 1); L.new(mx.outputs[2], b.inputs["Base Color"])
        if alpha: L.new(t.outputs["Alpha"], b.inputs["Alpha"])
        h = c
    if sss: b.inputs["Subsurface Weight"].default_value = sss; b.inputs["Subsurface Radius"].default_value = (.36, .14, .07); b.inputs["Subsurface Scale"].default_value = .10
    if bump:
        bp = N.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = bump; bp.inputs["Distance"].default_value = .02
        if h: L.new(h, bp.inputs["Height"]); L.new(bp.outputs[0], b.inputs["Normal"])
        if noise:
            n = N.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = nscale; n.inputs["Detail"].default_value = 6; b2 = N.new("ShaderNodeBump"); b2.inputs["Strength"].default_value = noise; b2.inputs["Distance"].default_value = .015
            L.new(n.outputs[0], b2.inputs["Height"]); L.new(bp.outputs[0], b2.inputs["Normal"]); L.new(b2.outputs[0], b.inputs["Normal"])
    return m

def add(name, v, uv, f, ft, m, off, sub=1, smooth=True):
    v = np.asarray(v); me = bpy.data.meshes.new(name); me.from_pydata([(p[0], -p[2], p[1]) for p in v.tolist()], [], [list(map(int, q)) for q in f])     # y вверх -> z вверх, лицо смотрит в -Y
    if uv is not None:
        l = me.uv_layers.new(); l.data.foreach_set("uv", np.array([uv[i] for q in ft for i in q], float).ravel())
    me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons)); me.materials.append(m); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o.location = off
    if sub: s = o.modifiers.new("s", "SUBSURF"); s.levels = 0; s.render_levels = sub
    return o

def scarf(V, f, off, col, seed):
    """платок: звёздчатая поверхность вокруг головы с овальным вырезом для лица"""
    bvh = BVHTree.FromPolygons([tuple(p) for p in V], f); hd = V[[5399, 11998]].mean(0); C = np.array([0, hd[1] + .05, hd[2] - .10]); nt, nr = 180, 70; r = np.random.default_rng(seed)
    R = np.zeros((nr, nt)); Dr = np.zeros((nr, nt, 3))
    for j in range(nt):
        t = 2 * math.pi * j / nt; up = math.sin(t); p0 = math.radians(54 + (-21 * up if up > 0 else -1 * up))
        for i in range(nr):
            ph = p0 + (math.pi - p0) * (i / (nr - 1)) ** .9; d = np.array([math.cos(t) * math.sin(ph), math.sin(t) * math.sin(ph), math.cos(ph)]); Dr[i, j] = d
            h = bvh.ray_cast(Vector(C + d * 6), Vector(-d)); dist = 6 - h[3] if h[0] else 1.0; R[i, j] = min(dist, 1.75)
    R = np.maximum(gf(R, (4, 5), mode=("nearest", "wrap")), 0); T = np.arange(nt) / nt * 2 * math.pi; ii = np.arange(nr)[:, None] / nr
    down = np.exp(-((np.angle(np.exp(1j * (T + math.pi / 2)))) / .9) ** 2)
    fold = sum(a * np.sin(k * T + q + 3 * ii * s) for a, k, q, s in ((.010, 17, 1, 1), (.012, 9, 4, -1.5), (.007, 29, 2, 2)))
    R = R + .075 + fold * (.35 + 1.6 * down) + .012 * gf(r.standard_normal((nr, nt)), (3, 8), mode=("nearest", "wrap")) * 5
    ed = np.exp(-np.arange(nr) / 1.6)[:, None]; R = R - (.075 + .012) * ed - fold * .25 * ed; P = (C + Dr * R[..., None]).reshape(-1, 3); fc = [[i * nt + j, i * nt + (j + 1) % nt, (i + 1) * nt + (j + 1) % nt, (i + 1) * nt + j] for i in range(nr - 1) for j in range(nt)]
    uv = np.stack([np.tile(np.arange(nt) / nt * 6, nr), np.repeat(np.arange(nr) / nr * 4, nt)], 1); m = mat("scarf", col=col, rough=.95, bump=.0, spec=.15); N, L = m.node_tree.nodes, m.node_tree.links; b = N["Principled BSDF"]
    n = N.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 38; n.inputs["Detail"].default_value = 9; bp = N.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = .5; bp.inputs["Distance"].default_value = .03; L.new(n.outputs[0], bp.inputs["Height"]); L.new(bp.outputs[0], b.inputs["Normal"])
    b.inputs["Sheen Weight"].default_value = .4; o = add("scarf", P, uv, fc, fc, m, off, 1); s = o.modifiers.new("t", "SOLIDIFY"); s.thickness = .035
    # узел и концы под подбородком
    kn = C + np.array([0, -1.30, .78])
    def end(sx, l, q):      # свисающий кончик платка
        n = 14; w = 9; P = []
        for i in range(n):
            u = i / (n - 1)
            for j in range(w): v = j / (w - 1) * 2 - 1; wd = (.05 + .16 * math.sin(min(u * 1.25, 1) * math.pi * .5)) * (1 - .55 * max(0, u - .7) / .3); P.append(kn + [sx * u * l + v * wd, -u * l * (1 - .10 * abs(v)), .05 * math.sin(v * 7 + q) * (1 - .4 * u) + .10 * math.sin(u * 2.6) - .10 * u])
        fc = [[i * w + j, i * w + j + 1, (i + 1) * w + j + 1, (i + 1) * w + j] for i in range(n - 1) for j in range(w - 1)]; o = add("end", P, None, fc, fc, m, off, 2); s = o.modifiers.new("t", "SOLIDIFY"); s.thickness = .03
    end(.55, .52, 0); end(-.50, .46, 2)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, location=(off[0] + kn[0], off[1] - kn[2] - .02, off[2] + kn[1])); q = bpy.context.object; q.scale = (.12, .10, .095); q.data.materials.append(m); bpy.ops.object.shade_smooth()

def person(sex, age, skin, off, outfit, hair=None, hcol=(1, 1, 1), brows="eyebrow002", eyes="brown", weight="averageweight", det={}, young=0., cloth=(.25, .25, .25), kerchief=None, seed=1, bcol=(.6, .6, .6), ctex="_solid", arm=38):
    assert outfit, "одежда обязательна"
    V, vt, f, ft = H.shape(sex, age, weight, details=det, young=young); V = H.pose(V, {"upperarm01.L": H.rot((0, 0, 1), -arm), "upperarm01.R": H.rot((0, 0, 1), arm)}); hid = set(); off = Vector(off); y = V[[5399, 11998]].mean(0)[1]; off.z -= y     # голова на высоте off.z
    parts = []
    for o in [outfit]:
        parts.append((o, H.fit(o, V)))
    for _, p in parts: hid |= set(p[5].tolist())
    keep = [i for i, q in enumerate(f) if not all(k in hid for k in q)]
    add("body", V, vt, [f[i] for i in keep], [ft[i] for i in keep], mat("skin", skin, rough=.50, sss=.22, bump=.55, noise=.12, nscale=9, spec=.35), off, 2)
    for n, p in parts: add(n, p[1], p[2], p[3], p[4], mat(n, n + ctex + ".jpg", col=cloth, rough=.9, bump=.25, spec=.2), off, 1)
    e = H.fit("eyes_high-poly", V); em = mat("eye", f"eyes_{eyes}.png", rough=.04, spec=.6, alpha=True); add("eyes", *e[1:3], *e[3:5], em, off, 1)
    b = H.fit("eyebrows_" + brows, V); add("brow", *b[1:3], *b[3:5], mat("brow", f"eyebrows_{brows}.png", col=bcol, alpha=True, rough=.8), off, 0)
    if sex == "female" and age != "child": b = H.fit("eyelashes_eyelashes01", V); add("lash", *b[1:3], *b[3:5], mat("lash", "eyelashes_eyelashes01.png", alpha=True, rough=.8), off, 0)
    if hair: b = H.fit("hair_" + hair, V); add("hair", *b[1:3], *b[3:5], mat("hair", b[0]["material"]["diffuse"], col=hcol, alpha=True, rough=.55, spec=.3, bump=.3), off, 0)
    if kerchief: scarf(V, f, off, kerchief, seed)

def studio(cx, cz, h, w=1.0, key=1.0, dist=13., side=-1, dep=0.):
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24 if FAST else 72; sc.cycles.use_denoising = True; q = 360 if FAST else 900; sc.render.resolution_x = q; sc.render.resolution_y = q; sc.render.threads_mode = "AUTO"; sc.cycles.transparent_max_bounces = 24
    sc.view_settings.view_transform = "Standard"; W = bpy.data.worlds.new("w"); sc.world = W; W.use_nodes = True; W.node_tree.nodes["Background"].inputs[0].default_value = (.16, .16, .16, 1)
    c = bpy.data.cameras.new("c"); c.lens_unit = "FOV"; c.angle = 2 * math.atan(h / 2 / dist); co = bpy.data.objects.new("c", c); bpy.context.collection.objects.link(co); co.location = (cx, -dist, cz); co.rotation_euler = (math.pi / 2, 0, 0); sc.camera = co
    c.dof.use_dof = True; c.dof.focus_distance = dist - .95 - dep; c.dof.aperture_fstop = .35
    def area(p, tgt, sz, e):
        l = bpy.data.lights.new("a", "AREA"); l.size = sz; l.energy = e; o = bpy.data.objects.new("a", l); bpy.context.collection.objects.link(o); o.location = p; o.rotation_euler = (Vector(tgt) - Vector(p)).to_track_quat("-Z", "Y").to_euler()
    t = (cx, 0, cz); area((cx + side * 6, -7.5, cz + 4.5), t, 3.2, 1500 * key); area((cx - side * 7, -7, cz + .5), t, 6, 260 * key); area((cx - side * 3, 4.2, cz + 5), t, 2, 420 * key); area((cx, 1.5, cz - 4), (cx, 5.5, cz + .5), 4, 520 * key)
    bm = mat("bg", col=(.30, .30, .30), rough=1); bpy.ops.mesh.primitive_plane_add(size=60, location=(cx, 6, cz), rotation=(math.pi / 2, 0, 0)); bpy.context.object.data.materials.append(bm)

def shot(name, fn):
    bpy.ops.wm.read_factory_settings(use_empty=True); fn(); bpy.context.scene.render.filepath = f"{OUT}/{name}.png"; bpy.ops.render.render(write_still=True); print("готово", name, flush=True)

GR = "skin_old_caucasian_female_bare.jpg"; GM = "skin_old_caucasian_male_bare.jpg"
def gran():
    person("female", "old", GR, (0, 0, 0), "outfit_female_elegantsuit01", brows="eyebrow006", eyes="grey", cloth=(.10, .10, .10), ctex="", kerchief=(.085, .08, .075), bcol=(1.6, 1.6, 1.6),
           det={"head/head-fat-incr": .3, "head/head-age-incr": .6, "nose/nose-volume-incr": .4, "nose/nose-hump-incr": .3, "mouth/mouth-angles-down": .5, "cheek/*-cheek-inner-decr": .6, "eyes/*-eye-bag-incr": .7, "eyes/*-eye-scale-decr": .3, "mouth/mouth-upperlip-volume-decr": .7, "mouth/mouth-lowerlip-volume-decr": .5, "eyebrows/eyebrows-angle-up": .3, "forehead/forehead-scale-vert-decr": .4, "eyes/*-eye-eyefold-down": .5}); studio(0, -.45, 3.9, key=.8)
def grandad():
    person("male", "old", GM, (0, 0, 0), SUIT, hair="short02", hcol=(2.2, 2.2, 2.2), brows="eyebrow010", eyes="brownlight", cloth=(.5, .5, .5), weight="minweight", bcol=(1.3, 1.3, 1.3), ctex="",
           det={"head/head-age-incr": .6, "nose/nose-scale-vert-incr": .3, "nose/nose-hump-incr": .5, "cheek/*-cheek-bones-incr": .6, "cheek/*-cheek-inner-decr": .8, "chin/chin-width-incr": .3, "mouth/mouth-angles-down": .2, "ears/*-ear-scale-incr": .5, "eyebrows/eyebrows-trans-down": .3, "mouth/mouth-upperlip-volume-decr": .6, "eyes/*-eye-bag-incr": .6, "eyes/*-eye-eyefold-down": .4}); studio(0, -.45, 3.9, side=1, key=.8)
def wedding():
    person("male", "young", "skin_young_caucasian_male_bare.jpg", (-.98, .5, .36), SUIT, hair="short04", hcol=(.5, .5, .5), brows="eyebrow002", eyes="brownlight", cloth=(.4, .4, .4), bcol=(.8, .8, .8), weight="minweight", ctex="", det={"nose/nose-hump-incr": .5, "cheek/*-cheek-bones-incr": .5, "ears/*-ear-scale-incr": .6, "nose/nose-scale-vert-incr": .3, "eyebrows/eyebrows-trans-down": .2, "chin/chin-width-decr": .3})
    person("female", "young", "skin_young_caucasian_female_bare.jpg", (.88, 0, -.34), "outfit_female_elegantsuit01", hair="rehmanpolanski_hair_bun_brown", hcol=(1.3, 1.3, 1.3), brows="eyebrow006", eyes="grey", cloth=(1.0, 1.0, 1.0), bcol=(.9, .9, .9), det={"nose/nose-volume-incr": .4, "head/head-round": .6, "eyes/*-eye-scale-incr": .1, "head/head-fat-incr": .3}); studio(0, -.75, 5.2, key=.85)
def family():
    person("male", "old", "skin_middleage_caucasian_male_bare.jpg", (-1.0, 1.1, 1.2), SUIT, hair="short02", hcol=(.8, .8, .8), brows="eyebrow002", eyes="brownlight", young=.45, cloth=(.45, .45, .45), bcol=(.7, .7, .7), weight="minweight", ctex="", det={"nose/nose-hump-incr": .5, "cheek/*-cheek-bones-incr": .5, "ears/*-ear-scale-incr": .6, "nose/nose-scale-vert-incr": .3})
    person("female", "old", "skin_middleage_caucasian_female_bare.jpg", (1.0, 1.0, .85), "outfit_female_elegantsuit01", brows="eyebrow006", eyes="grey", young=.45, cloth=(.5, .5, .5), kerchief=(.55, .54, .52), bcol=(.8, .8, .8), det={"nose/nose-volume-incr": .4, "head/head-round": .5, "head/head-fat-incr": .3})
    person("male", "child", "skin_young_caucasian_male_bare.jpg", (-.95, -.6, -1.2), "outfit_male_casualsuit04", hair="short04", hcol=(1.4, 1.4, 1.4), brows="eyebrow006", eyes="blue", cloth=(.16, .16, .16), det={"ears/*-ear-scale-incr": .6})
    person("female", "child", "skin_young_caucasian_female_bare.jpg", (.9, -.6, -1.4), "outfit_female_elegantsuit01", kerchief=(.42, .41, .39), seed=3, brows="eyebrow006", eyes="grey", cloth=(.30, .30, .30)); studio(0, -.35, 6.4, key=.95, side=1)

def age(im, seed, tone):
    """старый заброшенный отпечаток: зерно, выцветание, потёки воды, плесень, грязь, потёртости до бумаги, сгибы, оторванный угол"""
    r = np.random.default_rng(seed); n = im.shape[0]; y, x = np.mgrid[0:n, 0:n] / n; k = n / 512
    g = (im / 255) ** 2.2 @ np.array([.22, .62, .16]); g = np.clip(g, 0, 1) ** (1 / 2.2)                     # ортохром: губы темнее, глаза светлее
    g = g * .97 + .22 * np.clip(gf(g, 9 * k) - .55, 0, 1); g = gf(g, .55 * k); g = np.clip((g - .06) * 1.08, 0, 1); g = g * g * (3 - 2 * g) * .55 + g * .45
    oval = np.hypot((x - .5) / .62, (y - .48) / .70); g = g + (.80 - g) * np.clip((oval - .78) / .34, 0, 1) ** 1.6 * .55 if tone else g * (1 - .55 * np.clip(oval - .55, 0, 1))
    g += gf(r.standard_normal((n, n)), .8 * k) * .055 * (.4 + 1.6 * g * (1 - g) * 2)
    f = gf(r.standard_normal((n, n)), 60 * k); f /= f.std(); s = gf(r.standard_normal((n, n)), 14 * k); s /= s.std(); g = .11 + g * .76 + f * .018; edge = np.clip(np.hypot((x - .5) * 1.5, (y - .5) * 1.5) - .55, 0, 1); stain = np.clip(gf(s, 6 * k) * .5 + f * .6 + edge * 2.2 - 1.1, 0, 1) * .5
    c = np.stack([g ** .93, g * .955, g ** 1.12 * .86], -1); c *= 1 - stain[..., None] * np.array([.10, .20, .34])
    from PIL import Image, ImageDraw, ImageFilter
    N = lambda q: (lambda a: a / a.std())(gf(r.standard_normal((n, n)), q * k)); A = lambda a, lo, hi: np.clip((a - lo) / (hi - lo), 0, 1); mixc = lambda c, col, m: c * (1 - m[..., None]) + np.array(col) * m[..., None]
    n60, n25, n9, n3, n1 = N(60), N(25), N(9), N(3), N(1); ex = np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y))                       # ex — расстояние до края
    face = np.clip(1 - np.hypot((x - .5) / .30, (y - .42) / .34), 0, 1) ** .5                                                          # лица портим меньше, чтобы остались узнаваемы
    # выгорание полосами и пожелтение
    fade = A(n60 + .8 * (x if seed % 2 else 1 - x), .3, 2.2) * .38; c = mixc(c, (.60, .53, .39), fade); c = c * np.array([1., .93, .78])
    # потёки воды: пятна с тёмной каймой
    for _ in range(4):
        cx, cy = r.uniform(.05, .95), r.choice([r.uniform(-.05, .15), r.uniform(.75, 1.05)]); q = np.hypot((x - cx) / r.uniform(.16, .34), (y - cy) / r.uniform(.14, .30)) + n25 * .10 + n9 * .03; rim = np.exp(-((q - 1) / .035) ** 2) * A(n25, -1.2, .6); c = mixc(c, (.30, .20, .10), rim * .60); c = mixc(c, (.42, .31, .17), (q < 1) * .26)
    # плесень и рыжие точки
    mold = A(n9 * .6 + n3 * .55 + n60 * .5 + A(.16 - ex, 0, .16) * 1.9, 1.75, 2.6) * (1 - .75 * face); c = mixc(c, (.075, .075, .055), mold * .80); fox = A(n3 + n25 * .7, 2.35, 2.9) * (1 - .5 * face); c = mixc(c, (.34, .17, .06), fox * .7)
    # въевшаяся грязь к краям, пыль, жирные следы пальцев
    grime = A(n25 * .30 + n9 * .22 + A(.24 - ex, 0, .24) * 1.7, .25, 1.6); c = c * (1 - .72 * grime[..., None] * np.array([.86, .93, 1.])); c *= 1 - .10 * A(n1, .8, 2.2)[..., None]
    for _ in range(3):
        a, b = r.uniform(.12, .88), r.choice([r.uniform(.08, .2), r.uniform(.7, .9)]); u = r.uniform(0, 3); px, py = (x - a) * math.cos(u) + (y - b) * math.sin(u), -(x - a) * math.sin(u) + (y - b) * math.cos(u); m = np.clip(1 - np.hypot(px / .032, py / .046), 0, 1) ** .5 * A(n3, -1.5, .5); c = mixc(c, (.16, .12, .08), m * .42)
    # потёртости: эмульсия стёрлась до бумаги — по краям, углам, сгибам
    d = Image.new("L", (n, n)); q = ImageDraw.Draw(d)
    for _ in range(90):
        a, b = r.uniform(0, n, 2); l, t = r.uniform(.01, .16) * n, r.normal(1.2, .8); p = [(a, b)]
        for _ in range(4): t += r.normal(0, .06); a += math.cos(t) * l / 4; b += math.sin(t) * l / 4; p.append((a, b))
        q.line(p, fill=int(r.uniform(40, 200)), width=int(r.choice([1, 1, 2])))
    for _ in range(170): a, b = r.uniform(0, n, 2); w = r.uniform(.3, 1.6) * k; q.ellipse([a - w, b - w, a + w * r.uniform(.6, 2), b + w], fill=int(r.uniform(60, 230)))
    sc = np.asarray(d.filter(ImageFilter.GaussianBlur(.5)), float) / 255 * .62
    fold = np.zeros((n, n)); dark = np.zeros((n, n))
    for cx, cy, u, ln in ([(.5, .985 - .42 * (seed % 2), .02, 9)] if seed in (1, 2) else [(.30 + .4 * (seed % 2), .5, 1.55, 9)]) + [((.93, .90, .8, .30), (.06, .92, 2.3, .34), (.94, .07, 2.4, .32), (.05, .08, .75, .36))[(seed + j) % 4] for j in range(2)]:
        e = (x - cx) * math.sin(u) - (y - cy) * math.cos(u) + .0022 * n9 + .001 * n3; m = np.clip(1 - np.hypot(x - cx, y - cy) / ln, 0, 1) ** .4; fold = np.maximum(fold, (np.exp(-(e / .0030) ** 2) * A(n9, -1.8, .6) + np.exp(-(e / .012) ** 2) * A(n3 + n9 * .5, .5, 1.6)) * m); dark = np.maximum(dark, np.exp(-((e - .009) / .010) ** 2) * m)
    c *= 1 - .45 * dark[..., None]; rub = A(.030 - ex + n9 * .010 + n3 * .006, .004, .016); rub = np.maximum(rub, A(n25 * .7 + n3 * .55 + n1 * .25, 2.05, 2.5) * (1 - .8 * face)); w = np.clip(np.maximum(np.maximum(sc, fold * .92), rub * .9), 0, 1); c = mixc(c, (.60, .535, .415), w * (.72 + .12 * np.clip(n3, -1, 1)))
    # оторванный уголок
    if seed in (0, 3):
        cx, cy = ((0, 1), None, None, (1, 0))[seed]; e = np.abs(x - cx) * .9 + np.abs(y - cy) + n9 * .006 + n3 * .003; c = mixc(c, (.64, .57, .45), A(.150 - e, 0, .004)); c = mixc(c, (.085, .065, .045), A(.128 - e, 0, .003))
    return (np.clip(c * .94, 0, 1) * 255).astype(np.uint8)
def atlas():
    from PIL import Image
    o = Image.new("RGB", (2048, 2048))
    for i, (n, t) in enumerate((("gran", 1), ("grandad", 1), ("wedding", 0), ("family", 0))): o.paste(Image.fromarray(age(np.asarray(Image.open(f"{OUT}/{n}.png").convert("RGB").resize((1024, 1024)), float), i, t)), (i % 2 * 1024, i // 2 * 1024))
    o.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../textures/photos.png")); print("атлас готов")
if __name__ == "__main__":
    F = dict(gran=gran, grandad=grandad, wedding=wedding, family=family); a = [x for x in sys.argv[1:] if x in F] or ([] if "--atlas" in sys.argv else ["gran", "grandad", "wedding", "family"])
    for n in a: shot(n, F[n])
    if "--atlas" in sys.argv: atlas()
