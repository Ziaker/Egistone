"""The gate of the Duat (Journey map and the screen where the player picks who enters), modelled in hand-cut blocks.

Renders four passes per view (light on clay, normals, flat colour, depth), all with alpha; tools/art/duat_gate_paint.py
turns them into the ink-and-wash pictures of the game.
  blender -b --factory-startup -P tools/art/duat_gate_blender.py -- <out_dir> [frame|steps|pylon|door ...]

Units: 1 = 100 px of the 720 px layout. X to the right, Z up, the viewer looks along +Y.
"""
import math
import random
import sys

import bpy
from mathutils import Vector, noise

args = sys.argv[sys.argv.index("--") + 1:]
OUT = args[0]
VIEWS = args[1:] or ["frame", "steps", "pylon", "door"]
STONE = (0.76, 0.47, 0.33)
STONE2 = (0.70, 0.42, 0.33)
LAPIS = (0.16, 0.30, 0.52)
RED = (0.66, 0.20, 0.14)
OCHRE = (0.86, 0.64, 0.30)
GOLD = (0.93, 0.70, 0.30)
SNAKE = (0.17, 0.46, 0.42)
SCALE = (0.80, 0.66, 0.36)
MAST = (0.62, 0.40, 0.28)
FLAG = (0.48, 0.16, 0.34)
BRONZE = (0.50, 0.33, 0.22)
WOOD = (0.30, 0.20, 0.24)
rng = random.Random(7)


def add_mesh(name, verts, faces, col, smooth=False):
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], faces)
	me.update()
	if smooth:
		me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
	ob = bpy.data.objects.new(name, me)
	ob["col"] = col
	bpy.context.scene.collection.objects.link(ob)
	return ob


def tint(col, amount=0.07):
	k = 1.0 + rng.uniform(-amount, amount)
	d = rng.uniform(-0.03, 0.03)
	return (col[0] * k + d, col[1] * k, col[2] * k - d)


def block(x0, x1, z0, z1, y0, y1, col, n=14, rough=0.012, bevel=0.035, chips=None, shear=None):
	"""A hand-cut block: rounded edges, a wavy face, and now and then a corner or an edge broken off."""
	verts, faces, idx = [], [], {}
	sx, sz = x1 - x0, z1 - z0
	nx = max(3, min(40, int(sx * n)))
	nz = max(3, min(40, int(sz * n)))
	chips = chips if chips is not None else (1 if rng.random() < 0.34 else 0)
	spots = []
	for _ in range(chips):
		ex = rng.choice([x0, x1]) if rng.random() < 0.6 else rng.uniform(x0, x1)
		spots.append((Vector((ex, y0, rng.choice([z0, z1]))), rng.uniform(0.12, 0.30) * min(1.0, sz / 0.6)))
	seed = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))

	def front(i, j):
		u, v = i / nx, j / nz
		x, z, y = x0 + sx * u, z0 + sz * v, y0
		e = min(min(u, 1 - u) * sx, min(v, 1 - v) * sz)
		if e < bevel:
			y += bevel * (1 - math.sqrt(max(0.0, 1 - (1 - e / bevel) ** 2)))
		p = Vector((x, y, z))
		y += noise.noise(p * 2.3 + seed) * rough * 2.0 + noise.noise(p * 7.0 + seed) * rough
		# the outline is not ruler-straight either
		x += noise.noise(Vector((z * 3.1, x0, 1.7)) + seed) * rough * 1.4 * (abs(u - 0.5) * 2) ** 6
		z += noise.noise(Vector((x * 3.1, z0, 4.2)) + seed) * rough * 1.4 * (abs(v - 0.5) * 2) ** 6
		for c, r in spots:
			jag = 1.0 + 0.35 * noise.noise(Vector((x, 0, z)) * 9.0 + seed)
			d = (Vector((x, y0, z)) - c).length / (r * jag)
			if d < 1.0:
				y += (0.10 + 0.05 * noise.noise(Vector((x, 0, z)) * 6.0 + seed)) * min(1.0, (1 - d) * 5.0)
		if shear:
			x, y = shear(x, y, z)
		return (x, y, z)

	for j in range(nz + 1):
		for i in range(nx + 1):
			idx[i, j] = len(verts)
			verts.append(front(i, j))
	for j in range(nz):
		for i in range(nx):
			faces.append((idx[i, j], idx[i + 1, j], idx[i + 1, j + 1], idx[i, j + 1]))
	rim = [(i, 0) for i in range(nx)] + [(nx, j) for j in range(nz)] + [(i, nz) for i in range(nx, 0, -1)] + [(0, j) for j in range(nz, 0, -1)]
	back = []
	for r in rim:
		p = verts[idx[r]]
		back.append(len(verts))
		verts.append((p[0], y1, p[2]))
	for k in range(len(rim)):
		a, b = rim[k], rim[(k + 1) % len(rim)]
		faces.append((idx[a], back[k], back[(k + 1) % len(rim)], idx[b]))
	return add_mesh("block", verts, faces, tint(col), True)


def wall(x0, x1, z0, z1, y0, y1, course=0.5, length=1.0, col=STONE, shear=None, gap=0.008, chips=None):
	"""Courses of masonry with staggered joints."""
	z = z0
	k = 0
	while z < z1 - 0.05:
		h = min(course * rng.uniform(0.86, 1.14), z1 - z)
		if z1 - (z + h) < course * 0.4:
			h = z1 - z
		x = x0
		first = True
		while x < x1 - 0.05:
			w = length * rng.uniform(0.75, 1.25)
			if first and k % 2:
				w *= 0.55
			first = False
			if x1 - (x + w) < length * 0.4:
				w = x1 - x
			block(x + gap, x + w - gap, z + gap, z + h - gap, y0 + rng.uniform(-0.012, 0.012), y1, col if rng.random() < 0.8 else STONE2, shear=shear, chips=chips)
			x += w
		z += h
		k += 1


def cornice(x0, x1, z0, z1, y, depth, leaf=0.17):
	"""Cavetto: painted leaves that bend forward and a square lip above."""
	h = z1 - z0
	lip = h * 0.17
	n = max(4, int((x1 - x0) / leaf))
	w = (x1 - x0) / n
	for i in range(n):
		col = [LAPIS, OCHRE, RED, OCHRE][i % 4]
		verts, faces = [], []
		m = 14
		for a in range(m + 1):
			t = a / m
			zz = (h - lip) * t
			yy = y - depth * (1 - math.sqrt(max(0.0, 1 - t * t)))
			for b in range(7):
				u = b / 6
				top = 1.0 - max(0.0, (t - 0.86) / 0.14) ** 2 * (abs(u - 0.5) * 2) ** 2 * 0.4
				verts.append((x0 + w * (i + 0.05 + 0.9 * u), yy - 0.022 * math.sin(math.pi * u), z0 + zz * top))
		for a in range(m):
			for b in range(6):
				q = a * 7 + b
				faces.append((q, q + 1, q + 8, q + 7))
		add_mesh("leaf", verts, faces, tint(col, 0.10), True)
	block(x0, x1, z0, z1 - lip, y + 0.03, y + 0.6, STONE2, chips=0)          # what shows between the leaves
	x = x0
	while x < x1 - 0.05:
		ww = min(rng.uniform(0.9, 1.5), x1 - x)
		if x1 - x - ww < 0.4:
			ww = x1 - x
		block(x + 0.006, x + ww - 0.006, z1 - lip, z1, y - depth - 0.03, y + 0.6, STONE, chips=1 if rng.random() < 0.5 else 0)
		x += ww


def tube(path, radius, col, flat=0.6, y=0.0, rings=0.0, sides=18):
	"""A body along `path` ([(x, z)]), `radius` a function of 0..1; `rings` = length of one belly scale (inked later)."""
	pts = [Vector((p[0], 0, p[1])) for p in path]
	run = [0.0]
	for a, b in zip(pts, pts[1:]):
		run.append(run[-1] + (b - a).length)
	verts, faces = [], []
	for i, p in enumerate(pts):
		t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		n = Vector((-t.z, 0, t.x))
		r = radius(run[i] / run[-1])
		if rings > 0:
			r *= 0.90 + 0.17 * ((run[i] / rings) % 1.0)
		for s in range(sides):
			a = math.tau * s / sides
			q = p + n * (math.cos(a) * r)
			verts.append((q.x, (y(p.z) if callable(y) else y) - math.sin(a) * r * flat, q.z))
	for i in range(len(pts) - 1):
		for s in range(sides):
			a, b = i * sides + s, i * sides + (s + 1) % sides
			faces.append((a, b, b + sides, a + sides))
	faces.append(tuple(range(sides)))
	faces.append(tuple((len(pts) - 1) * sides + s for s in range(sides)))
	return add_mesh("tube", verts, faces, col, True)


def dome(cx, cz, rx, rz, y, h, col, n=40, m=8):
	"""A low disc in relief."""
	verts = [(cx, y - h, cz)]
	faces = []
	for a in range(1, m + 1):
		t = a / m
		for b in range(n):
			ang = math.tau * b / n
			verts.append((cx + math.cos(ang) * rx * t, y - h * math.sqrt(max(0.0, 1 - t ** 6)), cz + math.sin(ang) * rz * t))
	for b in range(n):
		faces.append((0, 1 + b, 1 + (b + 1) % n))
	for a in range(m - 1):
		for b in range(n):
			p, q = 1 + a * n + b, 1 + a * n + (b + 1) % n
			faces.append((p, p + n, q + n, q))
	return add_mesh("dome", verts, faces, col, True)


def snake(path, radius, y, flat, rings):
	"""The body in bands: long green stretches and short pale ones, every scale of the belly a ring."""
	n = len(path)
	i, k = 0, 0
	while i < n - 1:
		j = min(n - 1, i + (18 if k % 2 == 0 else 7))
		if n - 1 - j < 6:
			j = n - 1
		a, b = i / (n - 1), j / (n - 1)
		tube(path[i:j + 1], lambda t, a=a, b=b: radius(a + (b - a) * t), tint(SNAKE if k % 2 == 0 else SCALE, 0.03), flat, y, rings)
		i = j
		k += 1


def head(hx, hz, side, r, y):
	"""The open mouth of the serpent: two jaws and an eye."""
	r *= 1.25
	for up in (1, -1):
		p = []
		for i in range(26):
			t = i / 25
			p.append((hx - side * r * 0.9 + side * t * r * 3.4, hz + up * (r * 0.30 + t * t * r * 1.5)))
		tube(p, lambda t: r * 1.15 * ((0.78 - 0.60 * t) if t > 0.12 else (0.5 + 1.7 * t)), tint(SNAKE, 0.02), 0.8, y)
	dome(hx + side * r * 0.35, hz + r * 0.62, r * 0.30, r * 0.26, y - r * 0.72, r * 0.22, GOLD, 16, 4)


def serpent(x_tail, x_head, zc, amp, y, r=0.10, waves=3.5, rings=0.075):
	"""Apep in relief, from the tail to the open mouth that reaches for the sun."""
	side = 1.0 if x_head > x_tail else -1.0
	path = []
	n = 260
	for i in range(n + 1):
		t = i / n
		k = amp * (0.35 + 0.65 * min(1.0, t * 2.2)) * (1.0 - 0.55 * max(0.0, (t - 0.86) / 0.14))
		path.append((x_tail + (x_head - x_tail) * t, zc + math.sin(t * waves * math.tau) * k))
	snake(path, lambda t: r * min(1.0, 0.16 + 1.5 * t) * (1.0 - 0.25 * max(0.0, (t - 0.9) / 0.1)), y, 0.75, rings)
	head(path[-1][0], path[-1][1], side, r, y)


def lights():
	w = bpy.data.worlds.new("w")
	bpy.context.scene.world = w
	w.use_nodes = True
	bg = next((n for n in w.node_tree.nodes if n.type == "BACKGROUND"), None)
	if bg is None:
		bg = w.node_tree.nodes.new("ShaderNodeBackground")
		o = w.node_tree.nodes.new("ShaderNodeOutputWorld")
		w.node_tree.links.new(bg.outputs[0], o.inputs[0])
	bg.inputs[0].default_value = (0.55, 0.58, 0.70, 1)
	bg.inputs[1].default_value = 0.55
	s = bpy.data.lights.new("sun", "SUN")
	s.energy = 3.4
	s.angle = 0.02
	o = bpy.data.objects.new("sun", s)
	o.rotation_euler = (math.radians(48), math.radians(-26), math.radians(-20))
	bpy.context.scene.collection.objects.link(o)


def camera(cx, cz, w, h, tilt=0.0, k=2.0):
	sc = bpy.context.scene
	c = bpy.data.cameras.new("cam")
	c.type = "ORTHO"
	c.ortho_scale = max(w, h)
	c.clip_end = 200
	o = bpy.data.objects.new("cam", c)
	a = math.radians(tilt)
	o.location = (cx, -40 * math.cos(a), cz + 40 * math.sin(a))
	o.rotation_euler = (math.radians(90) - a, 0, 0)
	sc.collection.objects.link(o)
	sc.camera = o
	sc.render.resolution_x = int(round(w * 100 * k))
	sc.render.resolution_y = int(round(h * 100 * k))


def emission(name, build):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	nt.nodes.clear()
	out = nt.nodes.new("ShaderNodeOutputMaterial")
	em = nt.nodes.new("ShaderNodeEmission")
	nt.links.new(em.outputs[0], out.inputs[0])
	build(nt, em)
	return m


def nrm(nt, em):
	g = nt.nodes.new("ShaderNodeNewGeometry")
	v = nt.nodes.new("ShaderNodeVectorMath")
	v.operation = "MULTIPLY_ADD"
	v.inputs[1].default_value = (0.5, 0.5, 0.5)
	v.inputs[2].default_value = (0.5, 0.5, 0.5)
	nt.links.new(g.outputs["Normal"], v.inputs[0])
	nt.links.new(v.outputs[0], em.inputs[0])


def flat(nt, em):
	a = nt.nodes.new("ShaderNodeAttribute")
	a.attribute_type = "OBJECT"
	a.attribute_name = "col"
	nt.links.new(a.outputs["Color"], em.inputs[0])


def dep(nt, em):
	# world Y, 0..1 over -6..2
	g = nt.nodes.new("ShaderNodeNewGeometry")
	s = nt.nodes.new("ShaderNodeSeparateXYZ")
	m = nt.nodes.new("ShaderNodeMapRange")
	m.inputs[1].default_value = -6
	m.inputs[2].default_value = 2
	nt.links.new(g.outputs["Position"], s.inputs[0])
	nt.links.new(s.outputs[1], m.inputs[0])
	nt.links.new(m.outputs[0], em.inputs[0])


def render(name):
	sc = bpy.context.scene
	sc.render.engine = "CYCLES"
	sc.cycles.device = "CPU"
	sc.render.film_transparent = True
	sc.render.image_settings.file_format = "PNG"
	sc.render.image_settings.color_mode = "RGBA"
	clay = bpy.data.materials.new("clay")
	clay.use_nodes = True
	for n in clay.node_tree.nodes:
		if n.type == "BSDF_PRINCIPLED":
			n.inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1)
			n.inputs["Roughness"].default_value = 1.0
	passes = {"light": (clay, 40, "Standard", "8"), "normal": (emission("n", nrm), 4, "Raw", "8"),
		"flat": (emission("f", flat), 4, "Raw", "8"), "depth": (emission("d", dep), 4, "Raw", "16")}
	for p, (mat, spp, view, depth) in passes.items():
		for ob in sc.objects:
			if ob.type == "MESH":
				ob.data.materials.clear()
				ob.data.materials.append(mat)
		sc.cycles.samples = spp
		sc.cycles.use_denoising = p == "light"
		sc.view_settings.view_transform = view
		sc.render.image_settings.color_depth = depth
		sc.render.filepath = "%s/%s_%s.png" % (OUT, name, p)
		bpy.ops.render.render(write_still=True)
	print("RESULT", name, sum(len(o.data.polygons) for o in sc.objects if o.type == "MESH"), "faces")


def frame():
	"""The doorway around the two painted leaves: 720 px wide, the lintel with Apep reaching for the sun."""
	cornice(-3.72, 3.72, -0.64, 0.0, 0.0, 0.34, 0.186)
	roll = [(-3.8 + 7.6 * i / 400, -0.715) for i in range(401)]
	tube(roll, lambda t: 0.066, tint(OCHRE), 1.0, -0.02, 0.12)
	wall(-3.75, 3.75, -1.62, -0.79, 0.0, 0.8, 0.83, 1.35)
	dome(0.0, -1.20, 0.36, 0.36, 0.0, 0.13, STONE2)
	dome(0.0, -1.20, 0.30, 0.30, -0.10, 0.08, RED)
	serpent(-3.45, -0.78, -1.20, 0.19, -0.03, 0.10, 2.5)
	serpent(3.45, 0.78, -1.20, 0.19, -0.03, 0.10, 2.5)
	for s in (-1, 1):
		wall(min(s * 3.20, s * 3.72), max(s * 3.20, s * 3.72), -17.0, -1.62, 0.02, 0.8, 0.74, 3.0)
		block(min(s * 3.10, s * 3.21), max(s * 3.10, s * 3.21), -17.0, -1.62, 0.22, 0.8, STONE2, chips=0)      # the reveal
	block(-3.2, 3.2, -1.74, -1.60, 0.20, 0.8, STONE2, chips=0)
	lights()
	camera(0, -8.0, 7.2, 16.0, 0, 1.5)
	render("frame")


def steps():
	"""The stairs under the gate, going down towards the player."""
	z, y = 0.0, 0.0
	for i in range(7):
		x = -4.2 - rng.uniform(0, 0.6)
		while x < 4.0:
			w = rng.uniform(1.3, 2.1)
			block(x + 0.01, x + w - 0.01, z - 0.52, z, y, y + 1.6, STONE if i % 2 else STONE2, rough=0.014, bevel=0.05)
			x += w
		z -= 0.52
		y -= 0.74
	lights()
	camera(0, -2.6, 7.2, 5.6, 24, 1.5)
	render("steps")


def pylon():
	"""The whole gate, for the map: two leaning towers and the portal between them."""
	top = 4.3
	for s in (-1, 1):
		def lean(x, y, z, s=s):
			t = z / top
			return (x - s * (abs(x) - 0.95) * 0.16 * t, y + 0.30 * t)
		x0, x1 = (0.95, 3.05) if s > 0 else (-3.05, -0.95)
		wall(x0, x1, 0, top, -0.10, 1.4, 0.43, 0.82, shear=lean)
		t0, t1 = (0.93, 2.74) if s > 0 else (-2.74, -0.93)
		roll = [(t0 - 0.04 + (t1 - t0 + 0.08) * i / 120, top + 0.05) for i in range(121)]
		tube(roll, lambda t: 0.07, tint(OCHRE), 1.0, 0.16, 0.12)
		cornice(t0 - 0.02, t1 + 0.02, top + 0.11, top + 0.62, 0.20, 0.26, 0.152)
		path = []          # Apep climbs each tower and turns to the portal
		for i in range(241):
			t = i / 240
			path.append((s * (1.95 + math.sin(t * math.tau * 1.6 + 0.9) * 0.55 * (0.55 + 0.45 * t) - 0.16 * t), 0.30 + 3.05 * t))
		face = lambda z: -0.12 + 0.30 * z / top          # noqa: E731
		snake(path, lambda t: 0.14 * min(1.0, 0.15 + 1.6 * t), face, 0.95, 0.10)
		head(path[-1][0], path[-1][1] + 0.04, -s, 0.14, face(path[-1][1]) - 0.04)
		mx = s * 2.86          # a mast with its pennant on the outer side of each tower
		tube([(mx, 0.0), (mx, 5.55)], lambda t: 0.055 - 0.02 * t, tint(MAST), 1.0, -0.42)
		for z in (0.5, 2.2, 3.9):
			tube([(mx, z), (mx, z + 0.09)], lambda t: 0.075, GOLD, 1.0, -0.42)
		verts, faces = [], []
		for i in range(25):
			t = i / 24
			dz = math.sin(t * 5.2) * 0.07 - 0.10 * t
			hw = 0.17 * (1 - t) + 0.015
			for q in (hw, 0.0, -hw):
				verts.append((mx + s * t * -1.15, -0.44 - math.sin(t * 7.0) * 0.12 * t, 5.32 + dz + q))
		for i in range(24):
			for q in (0, 1):
				a = i * 3 + q
				faces.append((a, a + 3, a + 4, a + 1))
		add_mesh("flag", verts, faces, tint(FLAG), True)
		a, b = sorted((s * 0.72, s * 1.02))
		block(a, b, 0, 2.75, -0.24, 1.0, STONE)
		a, b = sorted((s * 0.62, s * 0.735))
		block(a, b, 0, 2.62, -0.02, 1.0, STONE2, chips=0)
	wall(-1.02, 1.02, 2.62, 3.12, -0.24, 1.0, 0.5, 1.1)
	roll = [(-1.08 + 2.16 * i / 120, 3.18) for i in range(121)]
	tube(roll, lambda t: 0.06, tint(OCHRE), 1.0, -0.24, 0.11)
	cornice(-1.10, 1.10, 3.23, 3.68, -0.18, 0.24, 0.157)
	dome(0, 2.87, 0.20, 0.20, -0.24, 0.10, RED)
	for i, w in enumerate([1.25, 1.55, 1.85]):
		x = -w
		while x < w - 0.05:
			ww = min(rng.uniform(0.9, 1.3), w - x)
			if w - x - ww < 0.4:
				ww = w - x
			block(x + 0.008, x + ww - 0.008, -0.17 * (i + 1), -0.17 * i, -0.50 - 0.34 * i, 0.6, STONE if i % 2 else STONE2, bevel=0.03)
			x += ww
	lights()
	camera(0, 2.42, 6.4, 6.6, 9, 2.0)
	render("pylon")


def door():
	"""One leaf of the map's gate: planks, three bronze bands with studs and the ring."""
	for i in range(4):
		block(0.004 + i * 0.158, 0.154 + i * 0.158, 0, 2.62, 0, 0.1, WOOD, rough=0.008, bevel=0.018, chips=0)
	for z in (0.30, 1.28, 2.26):
		block(0.0, 0.636, z - 0.09, z + 0.09, -0.05, 0.05, BRONZE, bevel=0.02, chips=0)
		for i in range(4):
			dome(0.08 + i * 0.158, z, 0.038, 0.038, -0.05, 0.035, GOLD, 16, 4)
	ring = [(0.50 + math.cos(math.tau * i / 40) * 0.075, 1.02 + math.sin(math.tau * i / 40) * 0.09) for i in range(41)]
	tube(ring, lambda t: 0.018, GOLD, 1.0, -0.07)
	lights()
	camera(0.318, 1.31, 0.636, 2.62, 0, 3.0)
	render("door")


for v in VIEWS:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	rng.seed(11)
	{"frame": frame, "steps": steps, "pylon": pylon, "door": door}[v]()
