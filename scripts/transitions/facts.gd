extends RefCounted
## Real photographs of Egypt for the waits, each with one curiosity and where it comes from. Every photo is public domain
## (The Met Open Access, CC0; NASA) and every sentence was checked against the page named in `url`.
## cut = the piece or monument is cut out of its background; false = the photograph itself, whole or cropped.

const DIR := "res://assets/art/curiosidades/"

const ALL := {
	"memnon": {
		"cut": false,
		"pt": ["Colosso de Mêmnon, Luxor", "A estátua que cantava",
			"Rachada por um terremoto, ela soava ao nascer do sol. Consertada, talvez por um imperador romano, nunca mais cantou.",
			"Foto: Maxime Du Camp, 1849–50 · The Met", "Fonte: Universidade de Memphis"],
		"en": ["Colossus of Memnon, Luxor", "The statue that sang",
			"Cracked by an earthquake, it sounded at sunrise. Repaired, perhaps by a Roman emperor, it never sang again.",
			"Photo: Maxime Du Camp, 1849–50 · The Met", "Source: University of Memphis"],
		"url": "https://www.memphis.edu/egypt/resources/colortour/westbank2.php", "photo_url": "https://www.metmuseum.org/art/collection/search/287139",
	},
	"dunas": {
		"cut": false,
		"pt": ["Grande Mar de Areia, Egito", "As dunas também cantam",
			"No Deserto Ocidental, Ralph Bagnold ouviu a areia roncar por mais de cinco minutos, tão alto que precisou gritar.",
			"Foto: Estação Espacial Internacional, 2012 · NASA", "Fonte: Scientific American"],
		"en": ["Great Sand Sea, Egypt", "Dunes sing too",
			"In the western desert Ralph Bagnold heard the sand boom for over five minutes, so loud that he had to shout.",
			"Photo: International Space Station, 2012 · NASA", "Source: Scientific American"],
		"url": "https://www.scientificamerican.com/article/what-are-quotbooming-sand/", "photo_url": "https://science.nasa.gov/earth/earth-observatory/linear-dunes-great-sand-sea-egypt-78151/",
	},
	"caes_chacais": {
		"cut": false,
		"pt": ["Cães e Chacais, c. 1814–1805 a.C.", "Um jogo sem manual",
			"São 58 furos e dez pinos com cabeça de cão e de chacal. Ninguém sabe ao certo como se jogava.",
			"Foto: The Met, 26.7.1287", "Fonte: The Met"],
		"en": ["Hounds and Jackals, c. 1814–1805 BC", "A game without a rulebook",
			"It has 58 holes and ten pins with the heads of hounds and jackals. Nobody knows exactly how it was played.",
			"Photo: The Met, 26.7.1287", "Source: The Met"],
		"url": "https://www.metmuseum.org/art/collection/search/561802", "photo_url": "https://www.metmuseum.org/art/collection/search/543867",
	},
	"esfinge": {
		"cut": true, "sink": 92.0,
		"pt": ["Grande Esfinge, Gizé", "Tire a areia e seja rei",
			"Conta uma estela que um príncipe dormiu ao lado da Esfinge. Em sonho, ela lhe ofereceu o trono se ele a livrasse da areia.",
			"Foto: Maxime Du Camp, 1849 · The Met", "Fonte: Museu Nacional da Civilização Egípcia"],
		"en": ["Great Sphinx, Giza", "Clear the sand, be king",
			"A stela tells how a prince fell asleep by the Sphinx. In his dream it offered him the throne if he freed it from the sand.",
			"Photo: Maxime Du Camp, 1849 · The Met", "Source: National Museum of Egyptian Civilization"],
		"url": "https://nmec.gov.eg/mummies-hall/Thutmose-iv", "photo_url": "https://www.metmuseum.org/art/collection/search/287084",
	},
	"ramses": {
		"cut": true, "sink": 36.0,
		"pt": ["Colosso de Ramsés II, Abu Simbel", "Há um homem na coroa",
			"Em 1850, o fotógrafo mandou desenterrar a parte de baixo do rosto e pôs o ajudante lá no alto, para mostrar o tamanho.",
			"Foto: Maxime Du Camp, 1850 · The Met", "Fonte: The Met, 2005.100.376.149"],
		"en": ["Colossus of Ramesses II, Abu Simbel", "There is a man on the crown",
			"In 1850 the photographer had the lower part of the face dug out and sent his assistant up there to show the scale.",
			"Photo: Maxime Du Camp, 1850 · The Met", "Source: The Met, 2005.100.376.149"],
		"url": "https://www.metmuseum.org/art/collection/search/283143", "photo_url": "https://www.metmuseum.org/art/collection/search/283143",
	},
	"anubis": {
		"cut": true,
		"pt": ["Anúbis, Saqqara, 343–30 a.C.", "Ele perdeu a cor",
			"O calcário desta estátua era pintado de preto. Anúbis era o deus do embalsamamento.",
			"Foto: The Met, 69.105", "Fonte: The Met"],
		"en": ["Anubis, Saqqara, 343–30 BC", "He lost his colour",
			"The limestone of this statue was painted black. Anubis was the god of embalming.",
			"Photo: The Met, 69.105", "Source: The Met"],
		"url": "https://www.metmuseum.org/art/collection/search/544075", "photo_url": "https://www.metmuseum.org/art/collection/search/544075",
	},
	"hipopotamo": {
		"cut": true,
		"pt": ["Hipopótamo de faiança, c. 1961–1878 a.C.", "Companhia para a outra vida",
			"Posto numa tumba, devia garantir por magia o renascimento do morto. O museu o chama de William.",
			"Foto: The Met, 17.9.1", "Fonte: The Met"],
		"en": ["Faience hippopotamus, c. 1961–1878 BC", "Company for the next life",
			"Placed in a tomb, it was meant to guarantee by magic the rebirth of the deceased. The museum calls him William.",
			"Photo: The Met, 17.9.1", "Source: The Met"],
		"url": "https://www.metmuseum.org/en/perspectives/how-william-hippo-got-his-name", "photo_url": "https://www.metmuseum.org/art/collection/search/544227",
	},
	"paleta": {
		"cut": true,
		"pt": ["Paleta de marfim, c. 1386–1347 a.C.", "A tinta ainda está aqui",
			"Seis poços guardam pigmento de 3.400 anos. O nome gravado é o do faraó Amenhotep III, “amado de Rá”.",
			"Foto: The Met, 26.7.1294", "Fonte: The Met"],
		"en": ["Ivory palette, c. 1386–1347 BC", "The paint is still here",
			"Six wells still hold pigment 3,400 years old. The name carved on it is Amenhotep III, “beloved of Re”.",
			"Photo: The Met, 26.7.1294", "Source: The Met"],
		"url": "https://www.metmuseum.org/art/collection/search/544518", "photo_url": "https://www.metmuseum.org/art/collection/search/544518",
	},
	"nauny": {
		"cut": false,
		"pt": ["Livro dos Mortos de Nauny, c. 1050 a.C.", "Um coração na balança",
			"De um lado, o coração de Nauny. Do outro, Maat, a verdade. Anúbis se ajoelha para conferir o peso.",
			"Foto: The Met, 30.3.31", "Fonte: The Met"],
		"en": ["Book of the Dead of Nauny, c. 1050 BC", "A heart on the scale",
			"On one side, the heart of Nauny. On the other, Maat, the truth. Anubis kneels to read the weight.",
			"Photo: The Met, 30.3.31", "Source: The Met"],
		"url": "https://www.metmuseum.org/art/collection/search/548344", "photo_url": "https://www.metmuseum.org/art/collection/search/548344",
	},
	"abu_fachada": {
		"cut": false,
		"pt": ["Templo de Abu Simbel", "O sol tem hora marcada",
			"Em 22 de fevereiro e 22 de outubro, a luz entra até o fundo e ilumina três estátuas. Ptá fica no escuro.",
			"Foto: Maxime Du Camp, 1850 · The Met", "Fonte: Ministério do Turismo e Antiguidades do Egito"],
		"en": ["Temple of Abu Simbel", "The sun keeps an appointment",
			"On 22 February and 22 October light reaches the back wall and falls on three statues. Ptah stays in the dark.",
			"Photo: Maxime Du Camp, 1850 · The Met", "Source: Egyptian Ministry of Tourism and Antiquities"],
		"url": "https://egymonuments.gov.eg/events/the-unique-biannual-solar-alignment-phenomenon-at-the-temple-of-ramses-ii-in-abu-simbel/", "photo_url": "https://www.metmuseum.org/art/collection/search/287207",
	},
	"peitoral": {
		"cut": true,
		"pt": ["Peitoral de Sithathoryunet, c. 1887–1878 a.C.", "O anel que virou cartucho",
			"Cada falcão segura um anel, o sinal de “cercado”. Esticado, o mesmo sinal vira o cartucho em volta do nome do rei.",
			"Foto: The Met, 16.1.3", "Fonte: The Met, 16.1.3"],
		"en": ["Pectoral of Sithathoryunet, c. 1887–1878 BC", "The ring that became a cartouche",
			"Each falcon holds a ring, the sign for “encircled”. Stretched, the same sign becomes the cartouche round the king’s name.",
			"Photo: The Met, 16.1.3", "Source: The Met, 16.1.3"],
		"url": "https://www.metmuseum.org/art/collection/search/544232", "photo_url": "https://www.metmuseum.org/art/collection/search/544232",
	},
	"sandalias": {
		"cut": true,
		"pt": ["Sandálias de ouro, c. 1479–1425 a.C.", "Sapatos para a eternidade",
			"A folha de ouro não aguentaria o dia a dia. As sandálias foram feitas só para o enterro de uma esposa de Tutmés III.",
			"Foto: The Met, 26.8.146", "Fonte: The Met"],
		"en": ["Gold sandals, c. 1479–1425 BC", "Shoes for eternity",
			"The gold sheet would not stand everyday wear. The sandals were made only for the burial of a wife of Thutmose III.",
			"Photo: The Met, 26.8.146", "Source: The Met"],
		"url": "https://www.metmuseum.org/art/collection/search/547647", "photo_url": "https://www.metmuseum.org/art/collection/search/547647",
	},
}


## Which curiosity goes with each transition: opening of the app, run with Ra, run with Anubis.
const CAST := {
	"grains": ["memnon", "dunas", "caes_chacais"],
	"desert": ["esfinge", "ramses", "anubis"],
	"marble": ["hipopotamo", "paleta", "nauny"],
	"suns": ["abu_fachada", "peitoral", "sandalias"],
}

static var _asked := {}      # id -> [task, holder]: decoded in the background while the menu is on screen
static var _empty_tex: ImageTexture = null


static func empty_photo() -> ImageTexture:
	if _empty_tex == null:
		var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 0))
		_empty_tex = ImageTexture.create_from_image(im)
	return _empty_tex


static func photo_at(path: String) -> ImageTexture:
	if path == "":
		return empty_photo()
	var glob := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(glob):
		var im := Image.load_from_file(glob)
		if im != null:
			im.generate_mipmaps()
			return ImageTexture.create_from_image(im)
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			return ImageTexture.create_from_image((t as Texture2D).get_image())
	return empty_photo()


static func prefetch(id: String) -> void:
	ResourceLoader.load_threaded_request(DIR + id + ".png")


## The texture, with mipmaps. It goes through the resource loader: the .png itself is not in an exported game.
static func photo(id: String) -> ImageTexture:
	var path := DIR + id + ".png"
	# a prefetched one is taken from its request, which would otherwise keep the picture in memory for good
	var asked := ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	var im := ((ResourceLoader.load_threaded_get(path) if asked else load(path)) as Texture2D).get_image()
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


## The narrowest width that keeps the number of lines, so that no word is left alone on the last one.
static func _even(f: Font, text: String, fs: int, width: float) -> float:
	var flags := TextServer.BREAK_WORD_BOUND | TextServer.BREAK_MANDATORY
	var full := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, fs, -1, flags).y
	var lo := width * 0.4
	var hi := width
	for i in 9:
		var m := (lo + hi) * 0.5
		if f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, m, fs, -1, flags).y > full + 1.0:
			lo = m
		else:
			hi = m
	return minf(ceilf(hi) + 2.0, width)


## The words of a fact as a picture (drawn once, at twice the size), so each transition can treat them as sand, ink or paper.
## `cols` = [kicker, title, body, credits]. Returns the viewport; its size / 2 is the size on the 720-wide layout.
static func words(host: Node, id: String, lang: String, width: float, cols: Array, centred := true) -> SubViewport:
	var t: Array = ALL[id][lang]
	return _render_words(host, t, width, cols, centred)


static func words_from_entry(host: Node, entry: Dictionary, lang: String, width: float, cols: Array, centred := true) -> SubViewport:
	var p := "pt" if lang.begins_with("pt") else "en"
	var kind := String(entry.get(p + "_kind", ""))
	var title := String(entry.get(p + "_title", ""))
	var body := String(entry.get(p + "_body", ""))
	var credit := String(entry.get(p + "_credit", ""))
	var links: Array = entry.get("links", [])
	var src := ""
	if not links.is_empty():
		var first_lbl := String((links[0] as Dictionary).get("label", ""))
		if first_lbl != "":
			src = ("Fonte: " if p == "pt" else "Source: ") + first_lbl
	return _render_words(host, [kind, title, body, credit, src], width, cols, centred)


static func _render_words(host: Node, t: Array, width: float, cols: Array, centred := true) -> SubViewport:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.custom_minimum_size = Vector2(width, 0)
	vp.add_child(box)
	var spec := [[String(t[0]).to_upper(), "num", 23, 0, 3], [String(t[1]), "head", 50, 0, 0], [String(t[2]), "body", 28, 8, 0], [String(t[3]), "body", 20, 14, 0], [String(t[4]), "body", 20, 0, 0]]
	var tall := 0.0
	for i in spec.size():
		var s: Array = spec[i]
		if String(s[0]) == "":
			continue
		if s[3] > 0:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, s[3])
			box.add_child(gap)
		var l := Label.new()
		l.text = s[0]
		var f: Font = Ui.font(s[1])
		if s[4] > 0:
			var fv := FontVariation.new()
			fv.base_font = f
			fv.spacing_glyph = s[4]
			f = fv
		l.add_theme_font_override("font", f)
		l.add_theme_font_size_override("font_size", s[2])
		l.add_theme_color_override("font_color", cols[mini(i, 3)])
		l.add_theme_constant_override("line_spacing", 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(_even(f, s[0], s[2], width), 0)
		l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if centred else Control.SIZE_SHRINK_BEGIN
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centred else HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(l)
	host.add_child(vp)
	box.size = Vector2(width, 0)
	box.reset_size()
	tall = box.get_combined_minimum_size().y
	# word wrapping settles only after a layout pass, so the height is measured by hand
	tall = 0.0
	for c in box.get_children():
		if c is Label:
			var l := c as Label
			var f: Font = l.get_theme_font("font")
			tall += f.get_multiline_string_size(l.text, l.horizontal_alignment, width, l.get_theme_font_size("font_size"), -1, TextServer.BREAK_WORD_BOUND | TextServer.BREAK_MANDATORY).y
		else:
			tall += (c as Control).custom_minimum_size.y
	vp.size = Vector2i(int(width * 2.0), int(ceil(tall + 10.0) * 2.0))
	vp.size_2d_override = Vector2i(int(width), int(ceil(tall + 10.0)))
	vp.size_2d_override_stretch = true
	return vp
