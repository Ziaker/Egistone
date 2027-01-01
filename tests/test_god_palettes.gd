extends SceneTree
## Loading palettes per god (creator, 2026-12-23; scripts/transitions/inks.gd, docs/decisions.md §23): every playable god
## other than Ra (the default of the shaders) has its own non-empty palette for the four loadings, its word colours stay
## at a WCAG contrast of 4.5 or more over the grounds they sit on, and Set is coloured only with the §23 colours.
## Run: godot --headless --path . -s res://tests/test_god_palettes.gd -- --fresh

const Inks = preload("res://scripts/transitions/inks.gd")
const DataScript = preload("res://scripts/data.gd")
const KINDS := ["desert", "marble", "suns", "grains"]
const SET_COLOURS := ["f1946b", "6f6795", "6fa698", "d35b3b", "c8795a", "fadab0", "fde3be", "723d33", "845551", "593d37"]
const MIN_CONTRAST := 4.5

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _lin(x: float) -> float:
	return x / 12.92 if x <= 0.04045 else pow((x + 0.055) / 1.055, 2.4)


func _lum(c: Color) -> float:
	return 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b)


func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _too_low(p: Dictionary, key: String, grounds: Array) -> Array:
	var bad := []
	for c in (p[key] as Array):
		for g in grounds:
			var r := _contrast(c, g)
			if r < MIN_CONTRAST:
				bad.append("%s %s on %s %.2f" % [key, (c as Color).to_html(false), (g as Color).to_html(false), r])
	return bad


func _colours(v, out: Array) -> void:
	if v is Color:
		out.append((v as Color).to_html(false))
	elif v is Dictionary:
		for k in v:
			_colours(v[k], out)
	elif v is Array:
		for e in v:
			_colours(e, out)


func _run() -> void:
	await process_frame
	var gods := []
	for god in DataScript.ACTIVE_GOD_IDS:
		if god != "ra":
			gods.append(god)
	check(not gods.is_empty(), "there are playable gods besides Ra to check (%s)" % str(gods))
	for god in gods:
		for kind in KINDS:
			var p: Dictionary = Inks.of(god, kind)
			check(not p.is_empty(), "%s/%s has a palette of its own" % [god, kind])
			if not (p.has("words") and p.has("words_page")):
				continue
			check(not (p["words"] as Array).is_empty() and not (p["words_page"] as Array).is_empty(),
				"%s/%s word colours are not empty" % [god, kind])
			var dark: Array = [p["ink_night"]]
			for k in ["deep", "ground"]:
				if p.has(k):
					dark.append(p[k])
			var low := _too_low(p, "words", dark)
			check(low.is_empty(), "%s/%s words contrast >= %.1f over ink_night (and deep/ground) %s"
				% [god, kind, MIN_CONTRAST, str(low)])
			var light: Array = [p["ink_paper"]]
			if kind == "desert":
				for k in ["sand_hot", "sand_lit"]:
					if p.has(k):
						light.append(p[k])
			low = _too_low(p, "words_page", light)
			check(low.is_empty(), "%s/%s words_page contrast >= %.1f over ink_paper (and sand_hot/sand_lit) %s"
				% [god, kind, MIN_CONTRAST, str(low)])
	var found := []
	_colours(Inks.SET, found)
	_colours(Inks.SET_BY, found)
	var outside := []
	for h in found:
		if not (h in SET_COLOURS):
			outside.append(h)
	check(outside.is_empty(), "every colour of SET and SET_BY is one of the ten colours of §23 %s" % str(outside))
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
