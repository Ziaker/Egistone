extends Node
## Player settings (docs/settings-and-app-basics.md §3). Stored apart from the profile in user://settings.cfg,
## written atomically. Every change is applied at once and announced with `changed`.

const Cli = preload("res://scripts/util/cli.gd")
signal changed(key: String)

const DEFAULTS := {
	# audio
	"volume_master": 0.8, "volume_music": 0.7, "volume_sfx": 0.8, "mute": false, "keep_other_music": true,
	# advanced sound options (scripts/sound_mix.gd): one 0..1 gain per in-game sound channel, 1.0 = its base mix
	"snd_match_notes": 1.0, "snd_swap": 1.0, "snd_land": 1.0, "snd_raise": 1.0, "snd_impact": 1.0,
	"snd_shatter": 1.0, "snd_slam": 1.0, "snd_heart": 1.0, "snd_coin_ching": 1.0, "snd_coin_clink": 1.0,
	"snd_divine_light": 1.0, "snd_phase": 1.0, "snd_sun_full": 1.0, "snd_sun_ding": 1.0, "snd_cutin": 1.0,
	"snd_sun_beam_charge": 1.0, "snd_sun_beam_fire": 1.0, "snd_sun_beam_impact": 1.0,
	"snd_grade_perfect": 1.0, "snd_grade_good": 1.0, "snd_grade_nice": 1.0, "snd_grade_miss": 1.0,
	"snd_anubis_mummy_aim": 1.0, "snd_anubis_mummy_pick": 1.0, "snd_anubis_mummy_wrap": 1.0,
	"snd_anubis_mummy_ready": 1.0, "snd_anubis_mummy_step": 1.0,
	"snd_anubis_linen_aim": 1.0, "snd_anubis_linen_cast": 1.0, "snd_anubis_linen_loop": 1.0,
	"snd_anubis_linen_tick": 1.0, "snd_anubis_linen_end": 1.0,
	"snd_anubis_ankh_aim": 1.0, "snd_anubis_ankh_cast": 1.0, "snd_anubis_ankh_pick": 1.0,
	"snd_anubis_ankh_place": 1.0, "snd_anubis_ankh_warn": 1.0, "snd_anubis_ankh_expire": 1.0,
	"snd_anubis_duat_aim": 1.0, "snd_anubis_duat_cast": 1.0, "snd_anubis_duat_loop": 1.0,
	"snd_anubis_duat_detonate": 1.0, "snd_anubis_duat_out": 1.0,
	"snd_voice_ra": 1.0, "snd_voice_anubis": 1.0, "snd_voice_set": 1.0, "snd_ui_charge": 1.0, "snd_ui_stroke": 1.0, "snd_ui_ready": 1.0,
	"snd_ui_chain_end": 1.0, "snd_ui_cards": 1.0, "snd_ui_pause": 1.0, "snd_ui_resume": 1.0,
	"snd_ui_settings": 1.0, "snd_ui_control": 1.0,
	# shop (Feira do Nilo, Endless mode): scripts/ui/shop_feira_fx.gd
	"snd_shop_open": 1.0, "snd_shop_enter": 1.0, "snd_shop_card": 1.0, "snd_shop_select": 1.0, "snd_shop_buy": 1.0,
	"snd_shop_tick": 1.0, "snd_shop_reroll": 1.0, "snd_shop_deny": 1.0, "snd_shop_exit": 1.0,
	"snd_music_run": 1.0, "snd_music_calm": 1.0, "snd_music_boss": 1.0,
	"snd_gameover": 1.0,
	"snd_transition": 1.0, "snd_countdown": 1.0,
	# gameplay and accessibility
	"shake": 1.0, "reduce_motion": "auto", "reduce_flashes": false, "flash_mode": "normal", "haptics": false, "colorblind": false,
	"text_size": 0, "infinite_loading": false,
	# night mode of the paper screens (scripts/ui/night.gd): the half moon of the header, and its colour (purple | blue | brown)
	"night_mode": false, "night_color": "purple",
	# performance
	"fps": 60, "battery_saver": false, "keep_awake": true,
	# graphics (creator: options that lower the game's load). The preset sets the individual switches below.
	"gfx_quality": "high", "render_scale": 1.0, "gfx_shadows": true, "gfx_aa": true, "gfx_glow": true, "gfx_ambient": true,
	# the graphics question of the very first opening: asked once, then never again
	"gfx_asked": false,
	# model detail (level of detail of the 3D pillars) and the pillar the player picked (creator, 2026-12-18; kept, 2026-12-22)
	"gfx_detail": "high", "pillar_style": "rock", "map_style": "deserto",
	# animated relic badges (creator: the relic icons are GIF loops, with an option to turn them off)
	"relic_anim": true,
	# notifications (placeholder until export)
	"daily_reminder": false,
	# language: "auto" follows the device
	"language": "auto",
	# privacy (placeholders until the ad SDK exists)
	"personalized_ads": false, "consent_asked": false, "birth_year": 0,
}
const TEXT_SCALES := [1.0, 1.15, 1.3]
## Graphics presets: what each one switches. Low is for the weakest phones.
const GFX_PRESETS := {
	"low": {"render_scale": 0.7, "gfx_shadows": false, "gfx_aa": false, "gfx_glow": false, "gfx_ambient": false, "gfx_detail": "low"},
	"medium": {"render_scale": 0.85, "gfx_shadows": true, "gfx_aa": false, "gfx_glow": true, "gfx_ambient": true, "gfx_detail": "medium"},
	"high": {"render_scale": 1.0, "gfx_shadows": true, "gfx_aa": true, "gfx_glow": true, "gfx_ambient": true, "gfx_detail": "high"},
}
const BUSES := ["Music", "SFX"]

var path := "user://settings.cfg"
var values := {}
var _playing := false


func _ready() -> void:
	values = DEFAULTS.duplicate(true)
	if "--fresh" in Cli.user_args():
		path = "user://test_settings.cfg"
		Save.remove_file(path)
	else:
		_load()
	_ensure_buses()
	apply_all()


func get_value(key: String):
	return values.get(key, DEFAULTS.get(key))


func set_value(key: String, v) -> void:
	if key == "flash_mode":
		var mode := String(v)
		if not (mode in ["normal", "reduced", "off"]):
			mode = "normal"
		values["flash_mode"] = mode
		values["reduce_flashes"] = mode != "normal"
	elif key == "gfx_quality":
		var q := String(v)
		if not (GFX_PRESETS.has(q) or q == "custom"):
			q = "high"
		values["gfx_quality"] = q
		for k in (GFX_PRESETS[q] if GFX_PRESETS.has(q) else {}):
			values[k] = GFX_PRESETS[q][k]
			_apply(k)
			changed.emit(k)
	elif key == "reduce_flashes":
		var rf := bool(v)
		values["reduce_flashes"] = rf
		if rf:
			if String(values.get("flash_mode", "normal")) == "normal":
				values["flash_mode"] = "reduced"
		else:
			values["flash_mode"] = "normal"
	else:
		values[key] = v
		if key in ["render_scale", "gfx_shadows", "gfx_aa", "gfx_glow", "gfx_ambient", "gfx_detail"]:
			values["gfx_quality"] = "custom"   # a switch changed by hand leaves the preset
			changed.emit("gfx_quality")
	_apply(key)
	save()
	changed.emit(key)


func reset_to_defaults() -> void:
	values = DEFAULTS.duplicate(true)
	apply_all()
	save()
	changed.emit("")


## The graphics question of the very first opening (menu.gd ask_graphics): true only for a player who was never asked; a
## settings file from before the key already counts as asked. reset_to_defaults() (delete all data) asks again next opening.
func needs_graphics_question() -> bool:
	return not bool(get_value("gfx_asked"))


func apply_all() -> void:
	for k in values:
		_apply(k)


func _apply(key: String) -> void:
	match key:
		"volume_master", "volume_music", "volume_sfx", "mute":
			_apply_audio()
		"fps", "battery_saver":
			Engine.max_fps = 30 if bool(get_value("battery_saver")) else int(get_value("fps"))
		"keep_awake":
			_apply_keep_awake()
		"render_scale", "gfx_aa":
			_apply_viewport()
		"language":
			Locale.apply(String(get_value("language")))


## Resolution of the 3D render and multisampling are viewport-wide; shadows, glow and ambient effects are read
## by the run (game_3d.gd) through gfx(), which follows `changed`.
func _apply_viewport() -> void:
	if not is_inside_tree():
		return   # _ready() applies everything once the autoload is in the tree
	var vp := get_tree().root
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = clampf(float(get_value("render_scale")), 0.5, 1.0)
	vp.msaa_3d = Viewport.MSAA_2X if bool(get_value("gfx_aa")) else Viewport.MSAA_DISABLED


func gfx(key: String) -> bool:
	return bool(get_value(key))


func _ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")


func _apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, float(get_value("volume_master")))))
	AudioServer.set_bus_mute(0, bool(get_value("mute")))
	for pair in [["Music", "volume_music"], ["SFX", "volume_sfx"]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i >= 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, float(get_value(pair[1])))))


## Called by the game when a run starts or stops: the screen stays awake only while playing.
## Phones: no sound while another app has the focus (call, notification shade); it returns with the game.
func _notification(what: int) -> void:
	if not OS.has_feature("mobile"):
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_apply("mute")


func set_playing(on: bool) -> void:
	_playing = on
	_apply_keep_awake()


func _apply_keep_awake() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.screen_set_keep_on(_playing and bool(get_value("keep_awake")))


## "auto" follows the system "reduce motion" setting.
func reduce_motion() -> bool:
	var v = get_value("reduce_motion")
	if v is bool:
		return v
	if String(v) == "on":
		return true
	if String(v) == "off":
		return false
	return DisplayServer.accessibility_should_reduce_animation() == 1   # -1 = the system does not say: full motion


func flash_mode() -> String:
	var mode := String(get_value("flash_mode"))
	if mode in ["normal", "reduced", "off"]:
		return mode
	return "reduced" if bool(get_value("reduce_flashes")) else "normal"


func flash_scale() -> float:
	match flash_mode():
		"off":
			return 0.0
		"reduced":
			return 0.35
	return 1.0


func reduce_flashes() -> bool:
	return flash_mode() != "normal"


## Multiplier for screen shake (0 when motion is reduced).
func shake_scale() -> float:
	return 0.0 if reduce_motion() else clampf(float(get_value("shake")), 0.0, 1.0)


func text_scale() -> float:
	return TEXT_SCALES[clampi(int(get_value("text_size")), 0, TEXT_SCALES.size() - 1)]


func battery_saver() -> bool:
	return bool(get_value("battery_saver"))


## Short vibration for significant moments only (Apple HIG: sparingly). `strength` 0..1.
func haptic(ms: int, strength: float = 0.6) -> void:
	if not bool(get_value("haptics")) or not OS.has_feature("mobile"):
		return
	Input.vibrate_handheld(ms, clampf(strength, 0.0, 1.0))


func _load() -> void:
	var cf := ConfigFile.new()
	var loaded := false
	for c in Save.candidates(path):
		cf.clear()
		if cf.load(c) == OK and cf.has_section("settings"):
			loaded = true
			break
	if not loaded:
		return
	for k in DEFAULTS:
		if cf.has_section_key("settings", k):
			values[k] = cf.get_value("settings", k)
	if not cf.has_section_key("settings", "gfx_asked"):
		values["gfx_asked"] = true   # a file from before the question belongs to a player who already chose
	if not cf.has_section_key("settings", "flash_mode") and bool(values.get("reduce_flashes", false)):
		values["flash_mode"] = "reduced"
	values["reduce_flashes"] = flash_mode() != "normal"


func save() -> void:
	if Save.read_only:
		return
	var cf := ConfigFile.new()
	for k in values:
		cf.set_value("settings", k, values[k])
	var tmp := path + ".tmp"
	if cf.save(tmp) == OK:
		Save.replace_file(tmp, path)
