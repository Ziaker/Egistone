extends Node
## Languages. Reads locale/strings.csv (columns keys,en,pt_BR) at startup and registers one Translation per
## column, so the CSV works the same in the editor, in headless tests and in exported builds (the CSV is kept
## as a plain file, see strings.csv.import). English is the source language and the fallback.

signal changed(locale: String)

const CSV_PATH := "res://locale/strings.csv"
const SUPPORTED := ["en", "pt_BR"]
## Names shown in the language picker, always in their own language.
const NATIVE_NAMES := {"en": "English", "pt_BR": "Português (Brasil)"}

var current := "en"
var _translations := {}
var _keys: Array = []


func _ready() -> void:
	_load_csv()


func _load_csv() -> void:
	var f := FileAccess.open(CSV_PATH, FileAccess.READ)
	if f == null:
		push_error("missing " + CSV_PATH)
		return
	var head := f.get_csv_line()
	for i in range(1, head.size()):
		var t := Translation.new()
		t.locale = head[i]
		_translations[head[i]] = t
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2 or row[0] == "":
			continue
		_keys.append(row[0])
		for i in range(1, mini(row.size(), head.size())):
			if row[i] != "":
				_translations[head[i]].add_message(row[0], row[i])
	for loc in _translations:
		TranslationServer.add_translation(_translations[loc])
	ProjectSettings.set_setting("internationalization/locale/fallback", "en")


## "auto" follows the device: exact match first (pt_BR), then the language alone (pt -> pt_BR), else English.
func resolve(choice: String) -> String:
	if choice != "auto" and choice in SUPPORTED:
		return choice
	var os_locale := OS.get_locale()
	if os_locale in SUPPORTED:
		return os_locale
	var lang := OS.get_locale_language()
	for s in SUPPORTED:
		if s.split("_")[0] == lang:
			return s
	return "en"


func apply(choice: String) -> void:
	current = resolve(choice)
	TranslationServer.set_locale(current)
	changed.emit(current)


## Keys present in the CSV (for tests).
func keys() -> Array:
	return _keys


## Text of `key` in a given locale, without changing the current one (for tests).
func text_in(locale: String, key: String) -> String:
	var t: Translation = _translations.get(locale)
	return "" if t == null else String(t.get_message(key))
