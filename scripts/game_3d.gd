extends Control
## Promoted 3D Egistone run (Ra-focused overhaul base).
## Integrates: 3D stone well & pieces, unified single-pass clear into 3D chunks (Item 10),
## 3-mode flash accessibility (Item 2), Chain x15 Ink & Papyrus filter (Item 3),
## localized & centered banners (Item 6), top Ra nameplate (Item 8), Apep forecast without impact frame (Item 11),
## colored soul orbs flying to 4 left-pillar spells (Items 5 & 12), 4s slow-mo gesture aiming + 10s fail cooldown,
## and 5,000-point Mythic spell upgrades (Items 14-17).

signal back_to_menu
signal play_again(god_id: String, is_daily: bool)
signal open_event                 # the results of an event that has closed: show the new one
signal play_stage(stage_id: String, god_id: String)
signal set_fx_ready
signal set_kit_ready

const StoneBoard = preload("res://scripts/stone_board.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
const DrawBox = preload("res://scripts/draw_box.gd")
const SpellFx = preload("res://scripts/fx/spell_fx.gd")
const MummyBandFx = preload("res://scripts/fx/mummy_band_fx.gd")
const InkBanner = preload("res://scripts/fx/ink_banner.gd")
const BurnBanner = preload("res://scripts/fx/burn_banner.gd")
const ResultsBoard = preload("res://scripts/ui/results_board.gd")
const RunRewards = preload("res://scripts/modes/run_rewards.gd")
const FairDraw = preload("res://scripts/modes/fair_draw.gd")
const WallCarving = preload("res://scripts/ui/wall_carving.gd")
const SeqReflection = preload("res://scripts/ui/seq_reflection.gd")
const MetalFx = preload("res://scripts/fx/metal_fx.gd")
const TapFractureFx = preload("res://scripts/fx/tap_fracture_fx.gd")
const ChameleonFx = preload("res://scripts/fx/chameleon_fx.gd")
const ChameleonBanner = preload("res://scripts/fx/chameleon_banner.gd")
const ChoiceBoard = preload("res://scripts/ui/choice_board.gd")
const RunState = preload("res://scripts/run_state.gd")
const EventRun = preload("res://scripts/modes/event_run.gd")
const Modifiers = preload("res://scripts/modes/modifiers.gd")
const SoundMix = preload("res://scripts/sound_mix.gd")
const BossMusic = preload("res://scripts/boss_music.gd")
const RunMusic = preload("res://scripts/run_music.gd")
const ResultsAchievementsScript = preload("res://scripts/ui/results_achievements.gd")
const Cli = preload("res://scripts/util/cli.gd")
const CodexData = preload("res://scripts/ui/codex_data.gd")
const ShopEffects = preload("res://scripts/modes/shop_effects.gd")
const CardEffects = preload("res://scripts/modes/card_effects.gd")
const RewardQueue = preload("res://scripts/modes/reward_queue.gd")
const RunTally = preload("res://scripts/modes/run_tally.gd")

const PIECE_SHADER = preload("res://prototypes/egistone/stone_piece.gdshader")
const GHOST_SHADER = preload("res://prototypes/egistone/stone_ghost.gdshader")
const GHOST_RAW_SHADER = preload("res://prototypes/egistone/ghost_raw.gdshader")
const STONE_NOISE = preload("res://assets/art/vfx/vfx_erosion.png")   # break / crack noise (no sin-hash)
const OUTLINE_SHADER = preload("res://prototypes/egistone/ink_outline.gdshader")
const TowerAlarm = preload("res://scripts/fx/tower_alarm.gd")
const ApepAlarm = preload("res://scripts/fx/apep_alarm.gd")
const BrimFrieze = preload("res://scripts/fx/brim_frieze.gd")
const ROCK_SHADER = preload("res://prototypes/egistone/well_rock.gdshader")
const SAND_SHADER = preload("res://prototypes/egistone/well_sand.gdshader")
const SAND_FRONT_SHADER = preload("res://prototypes/egistone/sand_front.gdshader")
const SKY_SHADER = preload("res://prototypes/egistone/wash_sky.gdshader")
const GLOW_SHADER = preload("res://prototypes/egistone/glow.gdshader")
const SHARD_SHADER = preload("res://prototypes/egistone/shard.gdshader")
const IMPACT_SHADER = preload("res://prototypes/egistone/impact.gdshader")
const INK_FILTER_SHADER = preload("res://assets/shaders/ink_papyrus_filter.gdshader")

const BOARD_POS := Vector2(120, 210)
## Tall phones: the 720x1280 composition is kept; `layout_y` moves the board, pillars and spell cards down as one
## block and `safe_top` moves the score / portrait / phase cards clear of the camera cutout. On every screen the block
## starts at least BOARD_DROP lower than in the study (creator, 2026-12-22): room for the two portraits of a fight, taken
## from the sand at the foot.
const DESIGN_H := 1280.0
const BOARD_DROP := 60.0
const ScreenFit = preload("res://scripts/ui/screen_fit.gd")
var layout_y := 0.0
var safe_top := 0.0
var hud_top: Control
var hudb_strip: ColorRect        # night band behind the camera cutout
const PX := 80.0
const Z_PIECE := 0.3
const Z_MAP := 0.4
const FOV_H := 34.0
const NAMES := ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
const SYM_COLORS := [Color("e2603c"), Color("f2b04a"), Color("62b071"), Color("45c2b9"), Color("4f86e3"), Color("f3ead6")]
## Colour-blind palette (Okabe-Ito based), used when Settings "colorblind" is on (_sym_color).
const SYM_COLORS_CB := [Color("d55e00"), Color("f0e442"), Color("009e73"), Color("56b4e9"), Color("0072b2"), Color("f5f0e6")]
const PHASE_POINTS := [0, 2500, 6500, 12000, 19000, 28000, 40000, 55000]
## Background effect prototype (2026-12-20): the lab's animated distortion/filter shader applied to the painted
## backdrop only (nile_bg); stones, well and HUD are untouched. Optional no-pillars layout for the showcase.
const BG_FX_SHADER = preload("res://prototypes/bg_lab/bg_lab.gdshader")
const HALFTONE_SHADOW_SHADER = preload("res://scripts/fx/halftone_shadow.gdshader")
const BG_FX_ARTS := {
	"nilo": "res://assets/ui/nilo/bg_game.webp",
	"nilo_title": "res://assets/ui/nilo/bg_title.webp",
	"nilo_journey": "res://assets/ui/nilo/bg_journey.webp",
	"foto_1": "res://prototypes/bg_lab/photos/foto_1.png",
	"foto_2": "res://prototypes/bg_lab/photos/foto_2.png",
	"foto_3": "res://prototypes/bg_lab/photos/foto_3.jpg",
	"areia": "res://prototypes/bg_lab/photos/areia.png",
	"sky": "res://assets/art/maps/sky_clean.webp",
}
const SAND_OPTION_ALPHA := 0.45        # sand option 1: 3D front sand dune translucency over the backdrop
const SAND_OPTION_PATTERN_MIX := 0.50  # sand option 3: sand pattern blended inside the filter over the photo
const SAND_REF_Z := 6.6                # sand reference A: in front of the sand_front mesh (z max 6.5)
const SAND_REF_DEFAULT := 2            # creator's pick (2026-12-21): reference B, vulto/silhueta through the dune
const SAND_REF_ICONS := ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
const BG_FX_NEUTRAL := {
	"wave_x": 0.0, "wave_y": 0.0, "wave_freq_x": 2.0, "wave_freq_y": 2.0, "wave_speed": 1.0, "wave_diag": 0.0,
	"swirl": 0.0, "swirl_radius": 0.55, "swirl_speed": 0.0, "ripple": 0.0, "ripple_freq": 14.0, "ripple_speed": 1.0,
	"pixel": 1.0, "zoom": 1.0, "pan_x": 0.0, "pan_y": 0.0, "shake": 0.0,
	"saturation": 1.0, "hue": 0.0, "hue_cycle": 0.0, "contrast": 1.0, "brightness": 0.0, "posterize": 0.0,
	"dither": 0.0, "dither_px": 1.0, "tint_strength": 0.0, "tint_hue": 0.09, "invert": 0.0,
	"scanlines": 0.0, "scan_density": 220.0, "scan_speed": 0.0, "curvature": 0.0, "chroma": 0.0, "noise": 0.0,
	"vignette": 0.0, "sand_mix": 0.0,
}
const BG_FX_PRESETS := {
	"limpo": {},
	"coffee": {
		"wave_x": 0.035, "wave_y": 0.02, "wave_freq_x": 2.2, "wave_freq_y": 1.5, "wave_speed": 0.9, "wave_diag": 0.8,
		"ripple": 0.005, "ripple_freq": 9.0, "ripple_speed": 0.5, "swirl": 0.35, "swirl_radius": 0.7, "swirl_speed": 0.25,
		"zoom": 1.04, "saturation": 1.7, "hue_cycle": 0.12, "contrast": 1.1, "posterize": 8.0, "dither": 0.25,
		"dither_px": 2.0, "tint_strength": 0.45, "tint_hue": 0.08, "scanlines": 0.15, "scan_density": 180.0,
		"curvature": 0.3, "chroma": 0.35, "noise": 0.06, "vignette": 0.4},
	"swirl": {
		"swirl": 2.4, "swirl_radius": 0.62, "swirl_speed": 0.7, "wave_x": 0.02, "wave_y": 0.025, "wave_freq_x": 3.0,
		"wave_freq_y": 2.4, "wave_speed": 1.1, "wave_diag": 0.9, "ripple": 0.007, "ripple_freq": 8.0, "ripple_speed": 0.7,
		"zoom": 1.06, "saturation": 1.5, "hue_cycle": 0.09, "contrast": 1.12, "posterize": 10.0, "dither": 0.3,
		"dither_px": 2.0, "tint_strength": 0.35, "tint_hue": 0.52, "vignette": 0.42, "chroma": 0.25, "noise": 0.05},
	"melt": {
		"wave_x": 0.012, "wave_y": 0.055, "wave_freq_x": 1.3, "wave_freq_y": 2.6, "wave_speed": 0.65, "wave_diag": 1.0,
		"ripple": 0.012, "ripple_freq": 6.0, "ripple_speed": 0.45, "swirl": 0.2, "swirl_speed": 0.15, "zoom": 1.07,
		"saturation": 1.35, "hue_cycle": 0.15, "contrast": 1.06, "posterize": 6.0, "dither": 0.4, "dither_px": 3.0,
		"tint_strength": 0.55, "tint_hue": 0.93, "curvature": 0.35, "scanlines": 0.12, "vignette": 0.45,
		"chroma": 0.4, "noise": 0.07},
	"dither": {
		"pixel": 5.0, "dither": 1.0, "dither_px": 5.0, "posterize": 5.0, "tint_strength": 0.9, "tint_hue": 0.09,
		"hue_cycle": 0.035, "contrast": 1.18, "brightness": 0.02, "scanlines": 0.2, "scan_density": 240.0,
		"curvature": 0.22, "chroma": 0.15, "noise": 0.08, "vignette": 0.32, "wave_x": 0.006, "wave_freq_x": 1.6,
		"wave_speed": 0.5, "zoom": 1.03},
	"crt": {
		"pixel": 2.0, "dither": 0.45, "dither_px": 2.0, "posterize": 12.0, "scanlines": 0.6, "scan_density": 300.0,
		"scan_speed": 0.25, "curvature": 0.6, "chroma": 0.9, "noise": 0.14, "vignette": 0.55, "contrast": 1.12,
		"saturation": 1.25, "hue_cycle": 0.02, "tint_strength": 0.25, "tint_hue": 0.35, "zoom": 1.05, "shake": 0.12,
		"wave_x": 0.004, "wave_y": 0.003, "wave_freq_x": 2.0, "wave_freq_y": 2.0, "wave_speed": 1.5},
}
const PIECE_SCALE := 0.9
const SUN_ENERGY := 1.6
const MAX_SHARDS := 384
const MAX_GLOWS := 256
const MAX_SAND_GRAINS := 200
const CAM_D := 30.0
const EYE_Y := -1.6
const LADDER := [0, 2, 4, 5, 7, 9, 10, 11]
## Per-character signature vocalization lives in SoundMix.CHARACTER_VOICES (one entry per character, each gets its
## own "voice_<id>" channel in the advanced sound options).
const GOD_VOICE_MIN_CHAIN := 4   # creator: plays when the chain counter reaches 4 and on every level above
const CHAIN_END_MIN_CHAIN := 2   # creator: the chain-finished sound plays for every real chain (2+)
const GOD_VOICE_DB := 0.0        # unattenuated; relative level vs. stone notes (-3 dB) still awaits the creator
## Base match note level: creator, 2026-12-19: 30% quieter than the old -3.0 dB (x0.70 amplitude = -3.1 dB).
const MATCH_NOTE_DB := -6.1
const SEQ_WINDOW := 2.0          # seconds to make the next match and keep the sequence (creator, 2026-12-16)
const AIM_SLOW := 0.25           # speed of the game while a spell is being aimed
const RISE_SPR_P1 := 14.0        # seconds per row to rise at phase 1
const RISE_SPR_P8 := 2.5         # seconds per row to rise at phase 8 and after
const BANNER_READ := {"inkwave": 2.3, "mummyblue": 2.5, "chameleonwave": 2.3, "set_drum": 1.7, "set_signal": 1.7, "set_mallet": 1.7, "set_order": 1.7}   # s these stay on screen; every other ribbon: PHASE_HOLD
const StageGoal = preload("res://scripts/ui/stage_goal.gd")
const PauseScreen := preload("res://scripts/ui/pause_base.gd")
const COUNT_BACK_DB := -6.0        # the bell of the 3-2-1 after a choice: its last toll is no louder than the pick of the card, so it does not startle
const PHASE_HOLD := 1.35           # the phase banner is read whole (0.25 in, 1.0 still) before the relic choice opens
const BOSS_NOTICE_FOR := 5.0       # s the notice before an Endless boss lasts (scripts/ui/boss_notice.gd FOR)
const SHOP_EVERY := 5
const RISE_FAST_PHASE := 8
const RISE_ABOVE_8_FACTOR := 0.94   # seconds per row x0.94 per phase above 8 (creator, 2026-12-21)
const RISE_FLOOR := 1.3             # fastest rise: 1.3 s per row (reached at phase 19)
## Coin block: about one coin every N incoming rows; each Nub Purse card moves one step (creator, 2026-12-19).
const COIN_EVERY := [15, 12, 8, 5]
const GOLD_PER_BLOCK := 10         # gold paid by one gold block
const COIN_STREAKS := 12        # streaks of a sum paid by a card
const COIN_MIN := 2                # coins paid by one coin block, random in [COIN_MIN, COIN_MAX]
const COIN_MAX := 15       # phase where the rise reaches its fastest rate

var god_id := "ra"
var daily := false
var event_id := 0                # daily event this run was started for (0 = the one open now)
var event_mods: Array = []       # modifiers of the daily event (ids of the GDD §8.2 table), empty in any other run
var tutorial: Node = null        # scripts/modes/tutorial.gd, only in the first lesson (main.gd puts it there)
var modifiers: Node = null       # scripts/modes/modifiers.gd, only while event_mods is not empty
var event_run: Node = null       # scripts/modes/event_run.gd, only in the daily event
var stage := {}
var stage_symbols := 0
var chains_made := 0
var scales_run := 0
var ad_continue_used := false
var continue_offer := false       # Endless: the stack fell and the continue is on the screen (the run is not paid yet)
var gold_doubled := false
var upgrade_owed: Array = []      # spells left out of the last upgrade offer: they are in the next one
var pending_run: Dictionary = {}

var board
var spells: SpellCtrl
var world: Node3D
var cam: Camera3D
var env: Environment
var sky_mat: ShaderMaterial
var sun_light: DirectionalLight3D
var well_mats: Array = []   # rock, back, sand (dusk uniform)
var far_mats: Array = []
var drift_mats: Array = []   # spindrift grains: tinted with the dusk so they never read as stars
const BaseSurfaceLoader = preload("res://scripts/fx/base_surface_loader.gd")
var sand_front_mat: ShaderMaterial
var base_surface_id := ""        # "" = default sand_front.glb; --base=<id of BaseSurfaceLoader.IDS> forces one
var base_surface_mats: Array = []
var base_surface_fx: Array = []
var base_surface_clock := 0.0
var base_surface_locked_t := -1.0
var nile_dusk: ColorRect      # Nilo: multiplies the painted backdrop toward night (kit: rgba(13,13,68,day*.79))
var spindrifts: Array = []
var mats := {}
var piece_mesh: Mesh
var meshes := {}
var pieces := {}
var free_mis: Array = []
var next_mis: Array = []

# fx
var shard_mm: MultiMesh
var glow_mm: MultiMesh
var shards: Array = []
var glows: Array = []
var sand_mm: MultiMesh
var sand_grains: Array = []     # negative sand block particles: {p, v, life, max, s, c}
var sand_break_cells := {}      # cell -> frame until which a crumbled sand block plays the sand dissolve break
var seal_mm: MultiMesh
var seal_chips: Array = []      # negative seal block particles: tumbling clay/stone crumbs {p, v, life, max, s, c}
var souls: Array = []
var chunk_src := {}
var chunks: Array = []        # live breaking fragments (Item 1): {mi, style, t, dur, ...}
var chunk_pool: Array = []
var ghost_mats := {}           # transparent twins of the stone materials, fragments only
var raw_ghosts := {}
var last_break := -1
var spell_fx                   # scripts/fx/spell_fx.gd
var mummy_fx                   # scripts/fx/mummy_band_fx.gd: crimson bands thrown before a mummy swap
var _frame_throws: Array = []  # throws handed to mummy_fx this frame
var _throw_p := {}             # mummy cell -> p (0..1) inside its MUMMY_THROW window this frame
var _throw_dir := {}           # mummy cell -> unit world direction toward the locked partner
var _throw_to := {}            # target cell -> p of the throw lashing it this frame
var break_plan := {}           # cell -> {style, delay, ...}: how a spell's stones break (set by spell_fx)
var new_clears: Array = []     # cells that entered CLEAR this frame (Divine Light catches true matches)
const BREAK_STYLES := ["chunks_burst", "split_cleave", "crumble_fall", "shader_sand", "shader_vaporize"]
var raw_mat: StandardMaterial3D
var impact_rect: ColorRect
var impact_mat: ShaderMaterial
var impact_frames := 0
var filter_rect: ColorRect
var filter_force := false      # probes: show the filter layer without touching the save
var trauma := 0.0
var noise := FastNoiseLite.new()
var fov_kick := 0.0
var cam_offset := Vector3.ZERO
var hitstop_until := 0
var hitstop_id := 0

# run state
var accent := Color("e07a2f")
var score := 0
var draw_misses := 0
var shown_score := 0.0
var phase := 1
var chain_peak := 1
var max_combo := 0
# Sequence (creator, 2026-12-16): consecutive matches in the window after the player's move double the points (x1, x2, x4, ...).
var seq_level := 0               # 0 = no sequence; n = consecutive matches; multiplier = Data.seq_mult(n)
var seq_timer := 0.0             # seconds left to make the next matching move
var seq_forgiven := false        # Echo Sistrum: this Sequence already used its second chance
var seq_pop := 0.0               # HUD bump after each sequence step
var danger := 0.0
var tower_alarm := TowerAlarm.new() # how high the tower stands (scripts/fx/tower_alarm.gd)
var brim_frieze: BrimFrieze      # where the top of the tower is, always on the screen (scripts/fx/brim_frieze.gd)
var apep_alarm: ApepAlarm        # the serpent that comes down when it is tall (scripts/fx/apep_alarm.gd)
var time := 0.0
var run_time := 0.0
var stall_time := 0.0
var time_logged := 0.0       # the part of run_time that Save.stats already counts
var run_id := 0              # this run in Save.history, also after it is resumed
var ascension := 0           # Ascension of this run (GDD §8.1): the level chosen when it started, Endless only
var asc_opened := Vector2i.ZERO   # levels open before this run and after it
var frame := 0
var intro := 1.0
# Entrance of the run (creator's pick, 2026-12-18: "Vento do Nilo" with halftone, scripts/ui/intro_wind.gd): a
# 2D/3D choreography that ends with the settled board and the HUD B in place; tap anywhere skips it and nothing
# persists after it ends.
var intro_active := false            # entrance playing: HUD/board input blocked, tap skips
# Behind the loading screen (scripts/transitions/transition_host.gd) the run is put together a little per frame, so that the picture of the
# loading never freezes. Everywhere else `staged` is false and _ready() builds it whole at once, as always.
signal built
const BREATH_US := 9000              # work of one frame while `staged`
var staged := false                  # set before it enters the tree; off when the entrance starts (enter_play)
var is_built := false
var _breath_us := 0
var intro_ctrl = null                # active entrance controller Node (scripts/ui/intro_wind.gd)
var intro_blocker: Control           # full-screen tap catcher over the HUD while the entrance plays
var intro_piece_hook := Callable()   # optional per-piece pose hook (unused by the current entrance)
var hour := 0.0
var sky_night := false            # period the sky shows (scripts/run_music.gd sets it)
var sky_tween: Tween = null       # the 2.5 s tween that moves hour when the period changes
var game_over := false
var paused := false
var pause_after_intro := false   # the app lost the focus during the entrance: the pause menu opens when it ends
var live_mode := false           # livestream / autoplay: the window is often unfocused, it never pauses the run
var choosing_upgrade := false
# Run relics (roguelite layer): one relic choice at every phase-up; every 5,000 points offers a spell upgrade.
var relics: Array = []
var relic_mods := {}
var shop: ShopEffects = null              # the cards of the Feira do Nilo in this run (scripts/modes/shop_effects.gd)
var cards: CardEffects = null             # the reward cards held in this run (scripts/modes/card_effects.gd)
var rewards: RewardQueue = null           # the ribbon and accumulated rewards of this run (scripts/modes/reward_queue.gd)
var shop_pending := false                 # the Feira do Nilo waits for its turn in the stops of a new phase (_try_open_choices)
var phase_hold := 0.0                     # s the phase banner still has before the first stop of the phase opens
var phase_banner_due := false             # the phase banner waits for the ribbon already on screen to be read
var upgrade_due := false                  # a spell upgrade was earned while words were on screen: it opens once they were read
var news_due: Array[String] = []          # news with no hurry (a filter unlocked): each waits for a free ribbon
var banner_left := 0.0                    # s until the ribbon on screen was read
var callout_left := 0.0                   # s until the callout slab on screen was read
var goal_ui: Node = null                   # scripts/ui/stage_goal.gd: the goal of the stage in words, only in Journey stages
var counting := false                     # the 3-2-1 is on screen: the board and its clocks wait
var count_layer: CanvasLayer = null       # the 3-2-1 itself, while it is on screen
var count_back := DisplayServer.get_name() != "headless" and not "--no-countdown" in Cli.user_args()   # a 3-2-1 after the choices too
var relic_offers_pending := 0
var chain_gold := 0             # gold from "+1 gold per chain" relics
var tile_gold := 0              # gold from cleared gold tiles (10 each)
var run_coins := 0              # coins paid by coin blocks this run (free run: shop coins; journey: gold coins)
var coin_shown := 0             # what the counter shows: climbs one coin per landed ribbon
var coin_fx: CoinFx
var metal_fx: MetalFx
var tap_fx: TapFractureFx
var chameleon_fx: ChameleonFx
var set_sounds = null             # the sounds of Set (scripts/fx/set_sounds.gd), built with set_fx
var set_fx = null                 # effects of Set (scripts/fx/set_fx.gd): in a run with him, and from the first fight against him on
var set_kit = null                # [set_fx, set_sounds] made ready while the run loads; they sleep until he comes
var _set_kit_busy := false
var sobek_fx = null               # the look of the curses of Sobek (scripts/fx/sobek_fx.gd) or of his spells (sobek_spell_fx.gd): made while the run loads, when he can come
var sobek_sounds = null           # their sounds (scripts/fx/sobek_sounds.gd)
var _set_fx_busy := false
var coin_card: Control
var coin_lbl: Label
var coin_pop := 0.0
var free_retries := 0
var run_tally: Node                       # lifetime counters of the run (scripts/modes/run_tally.gd)
const RELIC_RNG_SALT := 7919
const COIN_RNG_SALT := 15485863
const CURSE_RNG_SALT := 32452843
var rng_relics := RandomNumberGenerator.new()
var rng_coins := RandomNumberGenerator.new()    # what each coin block pays, and the curses of the boss:
var rng_curses := RandomNumberGenerator.new()   # the same for everyone in the daily event, free in any other run
var finalized := false
var probe_lock := false      # set by probe_scenario: recordings ignore OS back requests
var run_gold := 0            # gold this run earned (shown on the results slab)
var prev_best := 0           # best score before this run (results: "new record")
var collapse := false
var board_seed := 0

# Apep forecast (Item 11)
var apep_timer := 30.0
var apep_interval := 36.0
var apep_next_count := 1
var apep_armed := false       # free run: first live frame rolls the first wave count for the current phase

# Red mummy forecast and waves (values/curves documented in scripts/data.gd)
var mummy_timer := 22.0
var mummy_interval := 30.0
var mummy_next_count := 1

# Negative sand block forecast and waves (values/curves documented in scripts/data.gd); burnt-yellow card
var sand_timer := 30.0
var sand_interval := 32.0
var sand_next_count := 1
var sand_armed := false       # first live frame rolls the first wave count (random 1-5)

# Negative seal block forecast and waves (values/curves documented in scripts/data.gd). While the creator picks the
# visuals, the three options of each choice are selectable: --seal-color=0|1|2, --seal-glyph=0|1|2, --seal-spellfx=0|1|2
var seal_timer := 38.0
var seal_interval := 46.0
var seal_next_count := 1
var seal_opt_color := 2      # creator's pick (2026-12-20): C "Pedra cinza"
var seal_opt_glyph := 0      # creator's pick (2026-12-20): A "Lacre de argila"
var seal_opt_spellfx := 2    # creator's pick (2026-12-20): C "Ícone petrificado"
# Special ink block (creator, 2026-12-21; values in scripts/data.gd and Board.INK_*). Card colour / glyph options are
# provisional until the creator picks: --ink-color=0|1|2, --ink-glyph=0|1|2
var ink_timer := 40.0
var ink_interval := 50.0
var ink_next_count := 1
var ink_opt_color := 2       # creator's pick (2026-12-21): C "Índigo-carvão"
var ink_opt_glyph := 2       # creator's pick (2026-12-21): C "Mancha com respingos", redrawn without looking like an eye
var ink_recoil := 0.0
# Negative metal block (creator, 2026-12-21; values in scripts/data.gd and Board.METAL_*). The count of a wave is rolled
# when its card appears (last 10 s), so it always follows the phase the wave really falls in; 0 = not rolled yet.
var metal_timer := 60.0
var metal_interval := 60.0
var metal_next_count := 0
var metal_recoil := 0.0
var metal_widget: Control
var metal_crush_style := 2       # creator's pick (2026-12-21): C "Moído a Pó"; --metal-crush=A|B|C
var ink_widget: Control
# Special chameleon block (creator, 2026-12-22; values in scripts/data.gd and Board.CHAMELEON_*). --chameleon-look=A|B|C shows
# the other two coats of scales (scripts/fx/chameleon_fx.gd)
var chameleon_timer := 36.0
var chameleon_interval := 48.0
var chameleon_next_count := 1
var chameleon_recoil := 0.0
var chameleon_widget: Control
# Boss fight (GDD §8.4, scripts/boss_fight.gd): null outside a fight
var boss: BossFight
var boss_scene = null            # the cutscene of a boss's opening, while it is on screen (scripts/ui/boss_intro.gd)
var boss_scene_fresh := false    # the cutscene restarts the stack (Endless boss of phase 10/20/...)
var boss_curse_t := BossFight.CURSE_EVERY
var boss_last_curse := ""
var boss_last_drawn := ""   # what the dice said, which is not cast when it has nothing to act on (BossFight.next_curse)
var boss_beaten := 0             # Endless: the last boss phase already won
var boss_resume := ""            # Endless: the boss of the saved fight, back after a resume
var boss_notice = null           # the notice before an Endless boss (scripts/ui/boss_notice.gd)
var boss_notice_t := 0.0         # s since the notice started
var boss_next := ""              # the rival already drawn for the notice
var ink_charge_left := 0.0       # s left of the charge before the pulse (INK_CHARGE -> 0)
var ink_shots: Array = []        # ink drops flying from an ink block to a neighbour {from, to, delay, dur, t, c}
var seal_deny_t := 0.0
var run_save_timer := 0.0       # 16. free-run autosave every 3 s
var _active_power_score_mult := 1.0   # 12. Line Cut level 3 bonus while its clear is scored
# Background effect prototype (off by default; enable_bg_fx / set_bg_fx / set_pillars_visible)
var bg_fx_on := false
var bg_fx_mat: ShaderMaterial
var bg_fx_t := 0.0
var bg_fx_speed := 1.0
var bg_fx_preset := "coffee"
var bg_fx_art := "nilo"
var pillars_hidden := false
var scenery_hidden := false
var well_root: Node3D
var halftone_shadow_layer: CanvasLayer
var halftone_shadow_mat: ShaderMaterial
var sand_option := 0
var sand_ref_mode := 0            # option 1 references: 0 none, 1 row in front of dune, 2 ghost through dune, 3 HUD strip
var sand_ref_layer: CanvasLayer
var sand_ref_strip: Control

# Divine Light & Light Burst cached highlights
var matchable_set := {}
var matchable_refresh_t := 0.0

# audio
var sfx := {}
var sfx_players: Array = []
var sfx_last := {}
var god_voice_player: AudioStreamPlayer   # one dedicated player per run: the same vocalization never overlaps itself
var god_voice_stream: AudioStream         # first variant (kept for probes/reference)
var god_voice_streams: Array = []         # every approved variant for this god (Anubis: 2 howls, 50/50 per play)
var _spell_full := {}          # spell id -> was at 100% last frame (full-charge sound fires on the transition only)
var _spell_cooling := {}       # spell id -> was in its failure cooldown last frame (ready sound fires when it ends)
var _chain_end_pending := false   # ChainEnd waits for Ra's falcon call to finish (creator's order)
var sfx_used := {}              # voice -> [frame, name] of the last sound it was given
var heart_t := 0.0
var run_music = null              # scripts/run_music.gd: songs of the run, day and night (the music turns the sky)
var boss_music = null             # scripts/boss_music.gd: theme of the god being fought
var duck := 0.0

# hud
var hud: CanvasLayer
var score_lbl: Label
var score_cap: Label
var gain_lbl: Label
var gain_y := GAIN_Y                  # where the "+points" start to rise (a boss fight moves it)
var gain_sum := 0
var gain_t := 0.0
var phase_lbl: Label
var phase_cap: Label
var phase_bar: Control
var seq_widget: Control
var apep_widget: Control
var mummy_widget: Control
var sand_widget: Control
var seal_widget: Control
var left_pillar: Control
var right_pillar: Control
var drag_marks: Control
var seq_goal_hud: Control
var aim_overlay: Control
var popups: Control
var callouts: Control
var pause_layer: Control
var upgrade_layer: ChoiceBoard           # the choice of a spell upgrade, while it is open
var relic_layer: ChoiceBoard             # the choice of a relic, while it is open
var reward_layer = null                  # the single screen of every reward of the run, while it is open
var reward_meteors = null                # the notice of a reward on the board (scripts/ui/reward_meteors.gd)
var reward_ribbon = null                 # the ribbon of rewards and of the fair (scripts/ui/reward_ribbon.gd)
var results: Control
var pylon_glow := 0.0
var spell_pulse := [0.0, 0.0, 0.0, 0.0]
var spell_ready_burst := [0.0, 0.0, 0.0, 0.0]   # 1 → 0: the ring that opens when a spell becomes ready
var spell_tilt := [0.0, 0.0, 0.0, 0.0]          # ±1 → 0: the elastic lean of the card at that moment
var apep_recoil := 0.0                          # 1 → 0 after an Apep drop: the threat card jumps back
var mummy_recoil := 0.0
var sand_recoil := 0.0
var seal_recoil := 0.0
# Threat announcement state (creator, 2026-12-20): cards only appear in the last 10 s before their wave drops, one
# per wave that is really about to fall, with a countdown in seconds; never all parked on the HUD at once.
var _threat_on := {"sand": false, "apep": false, "mummy": false, "seal": false, "ink": false, "metal": false}
var _threat_secs := {"sand": 0, "apep": 0, "mummy": 0, "seal": 0, "ink": 0, "metal": 0}
var _threat_count := {"sand": 0, "apep": 0, "mummy": 0, "seal": 0, "ink": 0, "metal": 0}   # count shown while announced (kept during the linger)
var _threat_pop := {"sand": 1.0, "apep": 1.0, "mummy": 1.0, "seal": 1.0, "ink": 1.0, "metal": 1.0}
var _threat_linger := {"sand": 0.0, "apep": 0.0, "mummy": 0.0, "seal": 0.0, "ink": 0.0, "metal": 0.0}
var last_move := 0.0
var hint_cells: Array = []
var hint_check := 0.0
var _score_text_cached := ""    # 17. the score label is re-fitted only when its text changes
var wall_carving: WallCarving   # 14. achievements unlocked in play, carved into the right pillar
var run_achievements: Array = []   # achievements unlocked in this run: in-game toasts + results ribbons
var _summary_pending := false   # free run ended: achievements go to the results ribbons, not to toasts
var _ipc := {}

# Aiming gesture state (4s slow-mo)
var aim_points: Array = []
var aim_strokes: Array = []
var aim_drawing := false
var _draw_cast_t := -1.0   # light_burst: pause after the first stroke of the X before casting with one stroke
var _draw_check_t := 0.0   # drawing spells: at least 0.1 s of real time between early perfect-drawing cast checks
var sun_beam_col := 2
var sun_drag_start := Vector2.ZERO
var sun_dragging := false

# Anubis spell flows (2026-12-19)
var mummy_pick: Array = []        # blocks picked during the Wandering Mummy aim (board.grid entries)
var _mummy_step_i := 0            # pitch cycle counter for walking-mummy steps (kit C)
var linen_loop_player: AudioStreamPlayer   # Anubis spell 2: seamless 2.0 s loop bed under the 5/10/15 s wrap
var _linen_was_active := false            # wrap timing/audio tracking (loop, per-second ticks, release)
var _linen_prev_secs := 0
var _ankh_warned := false                 # Ankh picker: warning pulse already played for this 3 s window
var duat_loop_player: AudioStreamPlayer  # Anubis spell 4: seamless 2.0 s flame-bed loop following flame_amt
var _duat_burn_prev := 0                  # Anubis spell 4: burned blocks last frame (out plays when the last one leaves)
var ankh_overlay: DrawBox        # Ankh of Return: destroyed-block picker + board target tap
var ankh_rects: Array = []       # chip rects of the current Ankh offer (filled while drawing)
var wrap_overlay: DrawBox        # Linen Bindings: wrap effect indicator / prototypes (full-screen)
var wrap_fx_style := 7           # 7 = creator's pick "Talismã em Linhas" (Option B 3D pillars + Option C refined blue-fire seals, default); 0 = old discreet strip; 1..6 prototypes (--wrap-fx=N)
var wrap_fx_root: Node3D         # 3D Linen Bindings prototype root (GLB at the top of the well)
var wrap_fx_items: Array = []    # per-mesh animation items {node, role, delay, phase, pos, rot, scale}
var wrap_fx_mat: ShaderMaterial
var wrap_fx_loaded := false
var mummy_fx_style := 3          # Wandering Mummy visual: 3 = Marcha do Guardião (chosen option C, default); 0 = base v3; 1/2 alternates (--mummy-fx=N)
var ankh_fx_style := 1          # Ankh transform: 1 Virada do Ankh (approved A, default) | 2 Areias | 3 Cunhagem; 0 old break+pop
var ankh_fx: Dictionary = {}    # active Ankh transform on the tapped tile {style, uid, old_uid, old_key, new_key, ...}
var ankh_hud_style := 2         # Ankh selection HUD: 2 = Estandarte de Faiência (approved, default) | 1 = Papiro do Escriba | 0 = previous panel; 3 deleted/ignored
var ankh_hud_hover := -1        # mouse-hovered chip index while choosing
var ankh_hud_hover_k: Array = [0.0, 0.0, 0.0, 0.0, 0.0]  # eased hover weight per chip (up to 5 choices)
var ankh_hud_prev_phase := ""   # phase seen last frame (drives the entry/open animation)
var ankh_hud_enter_t := 0.0     # time when the current choose/place phase opened
var _wrap_was_active := false
var flames: MeshInstance3D       # Duat Flames: low-opacity flame field at the foot of the well (in front of blocks, behind the sand)
var flames_mat: ShaderMaterial
var flame_amt := 0.0
var banner_fire := 0.0           # 0..1: the blue mummies' banner is burning (scripts/fx/burn_banner.gd), heard as the Duat flames
var soot_fx: GPUParticles3D      # Duat Flames: black soot particles rising from the foot of the well
var ankh_dim_layer: CanvasLayer  # Ankh of Return: dark halftone overlay over the environment during the 3 s choice
var ankh_dim_rect: ColorRect
var ankh_dim_mat: ShaderMaterial
var ankh_dim_amt := 0.0


func _init(p_god_id: String = "ra", is_daily: bool = false, resume: Dictionary = {}, stage_id: String = "") -> void:
	god_id = p_god_id if p_god_id in ["ra", "anubis", "set", "horus", "sobek"] else "ra"
	daily = is_daily
	pending_run = resume
	stage = Journey.stage(stage_id) if stage_id != "" else {}
	run_id = int(Time.get_unix_time_from_system()) * 1000 + randi() % 1000
	if not daily and stage.is_empty() and resume.is_empty():
		ascension = clampi(Save.ascension, 0, Save.ascension_unlocked)


## Negative seal block visual options (review page bloco-selo-opcoes-2026-12-19; the shipped defaults are the
## creator's picks of 2026-12-20: colour C "Pedra cinza", glyph A "Lacre de argila", spell effect C "Ícone
## petrificado"): `--seal-color=A|B|C`, `--seal-glyph=A|B|C`, `--seal-spellfx=A|B|C` (also 0|1|2).
func _parse_seal_opts() -> void:
	for a in Cli.user_args():
		if a.begins_with("--metal-crush="):
			metal_crush_style = clampi(["a", "b", "c"].find(a.trim_prefix("--metal-crush=").to_lower()), 0, 2)
		for ikey in ["color", "glyph"]:
			if a.begins_with("--ink-%s=" % ikey):
				var iv := a.trim_prefix("--ink-%s=" % ikey).to_lower()
				var iidx: int = int({"a": 0, "b": 1, "c": 2, "d": 3}.get(iv, -1))
				if iidx < 0:
					iidx = clampi(int(iv), 0, 3)
				if ikey == "color":
					ink_opt_color = iidx
				else:
					ink_opt_glyph = iidx
		for key in ["color", "glyph", "spellfx"]:
			if a.begins_with("--seal-%s=" % key):
				var v := a.trim_prefix("--seal-%s=" % key).to_lower()
				var idx: int = int({"a": 0, "b": 1, "c": 2}.get(v, -1))
				if idx < 0:
					idx = clampi(int(v), 0, 2)
				if key == "color":
					seal_opt_color = idx
				elif key == "glyph":
					seal_opt_glyph = idx
				else:
					seal_opt_spellfx = idx


func _ready() -> void:
	await _build_run()
	is_built = true
	built.emit()


## Between two pieces of the build: waits for the next frame when this one has done its share. Not `staged`: no wait at all.
func _breathe() -> void:
	if staged and Time.get_ticks_usec() - _breath_us > BREATH_US:
		await get_tree().process_frame
		_breath_us = Time.get_ticks_usec()


## True when the player may cast the spells of Set in this run: with him, or when modifier 3 draws among all the gods.
func plays_set() -> bool:
	if god_id == "set":
		return true
	if event_mods.any(func(id): return int(id) == 3):
		return true
	if pending_run.has("event_mods"):
		var saved = pending_run.get("event_mods", [])
		if saved is Array and saved.any(func(id): return int(id) == 3):
			return true
	return 3 in Modifiers.from_args()


## The files of the run, read by the loader threads: a slow disk must not stop the picture. What is missing here is read when it is needed.
func _fetch() -> void:
	if not staged or DisplayServer.get_name() == "headless":      # without a screen the engine hands out broken meshes to loader threads
		return
	var files: Array = []
	for f in ResourceLoader.list_directory("res://assets/audio/duat"):
		if f.ends_with(".wav"):
			files.append("res://assets/audio/duat/" + f)
	for n in NAMES + ["scale", "mummy"]:
		files.append("res://assets/art/stones/stone_%s.obj" % n)
		for m in ["albedo", "normal", "fx"]:
			files.append("res://assets/art/stones/stone_%s_%s.png" % [n, m])
			files.append("res://assets/art/stones/coin_%s_%s.png" % [n, m])
	for f in ["stones/coin.obj", "stones/seal.glb", "well/well.glb", "well/chunks.glb", "well/sand_front.glb", "well/sand_front_mask.png", "well/strata_noise.png"]:
		files.append("res://assets/art/" + f)
	for n in _hudb_names():
		files.append("res://assets/ui/hud_b/%s.png" % n)
	files.append_array(PORTRAIT_REACTIONS.get(god_id, {}).values())
	if plays_set() or _may_fight("set"):
		for d in ["res://assets/audio/set/", "res://assets/art/set_fx/"]:
			for f in ResourceLoader.list_directory(d):
				if not f.ends_with("/") and (plays_set() or not f in ["cuts.glb", "hoop.glb"]):
					files.append(d + f)
	var kept: Array = []
	var asked: Array = files.filter(func(p: String) -> bool:
		return ResourceLoader.exists(p) and ResourceLoader.load_threaded_request(p) == OK)
	for p in asked:
		while ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		kept.append(ResourceLoader.load_threaded_get(p))
		await _breathe()
	set_meta("files", kept)      # held until the run has taken them


## The loading is over: the run wakes up under its own entrance.
func enter_play() -> void:
	staged = false
	process_mode = Node.PROCESS_MODE_INHERIT
	Settings.set_playing(not game_over)      # the screen before this one switched it off as it left
	run_music.begin()      # a sleeping node still sounds: the music waits for this moment
	if boss != null:
		boss_music.start(boss.id)


func _build_run() -> void:
	_breath_us = Time.get_ticks_usec()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap_fx_style = _parse_wrap_fx_style()
	mummy_fx_style = _parse_mummy_fx_style()
	ankh_fx_style = _parse_ankh_fx_style()
	ankh_hud_style = _parse_ankh_hud_style()
	_parse_seal_opts()
	spells = SpellCtrl.new(god_id)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	board_seed = int(Data.daily_run().seed) if daily else rng.randi()
	if not stage.is_empty():
		board_seed = hash(stage.id) & 0x7fffffff
		phase = maxi(1, int(stage.level))
	if daily:
		event_run = EventRun.new()
		event_run.setup(self, pending_run)   # seed, modifiers and, on a boss day, the fight as a stage
		add_child(event_run)
	else:
		Data.waves_dice([str(rng.randi())])   # not the dice an event left behind: those are the same for everyone
	noise.seed = 7
	noise.frequency = 0.9
	await _fetch()
	await _build_audio()
	boss_music = BossMusic.new()
	add_child(boss_music)
	run_music = RunMusic.new()
	add_child(run_music)
	_compute_layout()
	await _build_world()
	await _breathe()
	_build_wrap_fx()
	await _breathe()
	_build_board()
	await _build_fx()
	await _breathe()
	shop = ShopEffects.new()
	add_child(shop)
	shop.setup(self)
	cards = CardEffects.new()
	cards.setup(self)
	rewards = RewardQueue.new()
	rewards.setup(self)
	await _breathe()
	await _build_hud()
	if tutorial == null:
		reward_ribbon = load("res://scripts/ui/reward_ribbon.gd").new()
		hud.add_child(reward_ribbon)
		reward_ribbon.setup(self, rewards)
		reward_meteors = load("res://scripts/ui/reward_meteors.gd").new()
		hud.add_child(reward_meteors)
		reward_meteors.setup(self, reward_ribbon)
	apep_alarm = ApepAlarm.new()
	add_child(apep_alarm)
	apep_alarm.setup(self)
	_build_ankh_dim()
	await _breathe()
	if not stage.is_empty():
		add_child(goal_ui)
	if not stage.is_empty() and stage.goal.type == "boss":
		_start_boss(String(stage.goal.boss), 0, int(stage.goal.target))
		boss.waiting = pending_run.is_empty()   # a new fight opens with the cutscene; a resumed one has its own board
	_apply_layout()
	get_viewport().size_changed.connect(_on_screen_resized)
	hud.child_entered_tree.connect(_fit_modal)
	if not stage.is_empty():
		# Journey stages: only Apep trials/duat have Apep attacks; interval and count come from the stage data.
		if stage.has("apep"):
			apep_interval = float(stage.apep)
			apep_timer = apep_interval
			apep_next_count = clampi(1 + (int(stage.level) - Data.APEP_FIRST_LEVEL) / 2, 1, 4)
	if tutorial != null:
		add_child(tutorial)
		tutorial.setup(self)
	_place_camera()
	await _breathe()
	_play_intro(1.8)
	Settings.set_playing(true)
	await _breathe()
	_apply_gfx("")
	_apply_colorblind()
	Settings.changed.connect(_apply_gfx)
	Achievements.unlocked.connect(_on_achievement)
	if event_mods.is_empty():
		event_mods = Modifiers.from_args()
	start_modifiers()
	if event_run != null and pending_run.is_empty():
		event_run.begin()
	if not pending_run.is_empty():
		RunState.restore(self, pending_run)
		board.sobek.set_jaws(spells.is_open_jaws_active(), spells.open_jaws_points())
		_sync_sobek_wave()
		coin_shown = run_coins
		pending_run = {}
		if set_fx == null and set_kit != null and board.weak_count() + board.order_bonus_count() > 0:
			_build_set_fx()      # his marks outlive the fight: they are seen as long as they count
		if stage.is_empty():
			board.types = 6 if phase >= Data.LOTUS_PHASE else 5   # 11. the lotus joins from phase III in free runs
		_spell_audio_watch(true)   # restored charges stay silent
		hour = 1.0 if hour >= 0.5 else 0.0
		sky_night = hour > 0.5
		run_music.prepare(sky_night)
		if not staged:
			run_music.begin()
		_apply_daylight(true)
		if continue_offer:
			RunRewards.reopen(self)
	else:
		run_music.prepare(false)
		if not staged:
			run_music.begin()
	var live_args: PackedStringArray = Cli.args()
	live_args.append_array(Cli.user_args())
	var has_live_ws := false
	for arg in live_args:
		if arg.begins_with("--live-ws="):
			has_live_ws = true
			break
	if "--live" in live_args or "--autoplay" in live_args or has_live_ws:
		live_mode = true
		var live_mvp: Node = preload("res://scripts/live/live_mvp.gd").new()
		live_mvp.call("setup", self, board, "--live" in live_args)
		add_child(live_mvp)
	hud.visible = true
	if has_meta("files"):
		remove_meta("files")


## Daily event: switches its modifiers on. A resumed run calls it again, with the ids it was saved with.
func start_modifiers(resumed := false) -> void:
	if modifiers != null:
		modifiers.leave()
		modifiers.queue_free()
		modifiers = null
	if event_mods.is_empty():
		return
	modifiers = Modifiers.new()
	add_child(modifiers)
	modifiers.setup(self, event_mods, resumed)


func _exit_tree() -> void:
	_clear_boss_notice()
	Engine.time_scale = 1.0
	Settings.set_playing(false)
	if Achievements.unlocked.is_connected(_on_achievement):
		Achievements.unlocked.disconnect(_on_achievement)


func _notification(what: int) -> void:
	if staged:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
			if not (probe_lock or live_mode or game_over or _in_choice() or Engine.get_write_movie_path() != ""):
				pause_after_intro = true
		return             # still behind the loading screen: nothing to save or to pause
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if shop.visiting():
			shop.visit_ui.request_exit()
		elif not game_over and not _in_choice() and not probe_lock:
			if pause_layer != null:
				pause_layer.back()
			else:
				_toggle_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_on_interrupted()


## The app lost the focus (call, notification shade, another app, another window): the run is saved and waits on the
## pause menu; it never resumes by itself (docs/settings-and-app-basics.md §4). Probes, movies and the live mode keep going.
func _on_interrupted() -> void:
	_save_run()
	if pause_layer != null:
		pause_layer.stay()
	if probe_lock or live_mode or paused or game_over or Engine.get_write_movie_path() != "":
		return
	if intro_active or _boss_opening():
		pause_after_intro = true
		return
	if _in_choice():
		return
	_toggle_pause()


## Free runs and Journey stages are both kept (separate files). Nothing is written while a relic / upgrade choice is
## open: the last save still holds the pending choice, so an app killed there offers it again.
func _save_run() -> void:
	if probe_lock or game_over or finalized or (_in_choice() and not _boss_opening()) or spells.ankh_phase != "" or board.move_pending() or not spells._paid.is_empty():
		return
	Save.save_run(RunState.serialize(self))


# =====================================================================================================
# Audio
# =====================================================================================================

func _build_audio() -> void:
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.8
		AudioServer.add_bus_effect(0, lim)
	# ResourceLoader lists the imported resources by their original name in the editor and in an exported build;
	# DirAccess only sees the ".wav.import" files once exported, which left the whole run mute.
	for f in ResourceLoader.list_directory("res://assets/audio/duat"):
		if f.ends_with(".wav"):
			sfx[f.get_basename()] = load("res://assets/audio/duat/" + f)
			await _breathe()
	# Anubis spell 2 "Linen Bindings": seamless 2.0 s loop bed under the wrap (kit B, creator 2026-12-19)
	var linen_st: AudioStreamWAV = sfx.get("anubis_linen_loop")
	if linen_st != null:
		linen_st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		linen_st.loop_begin = 0
		linen_st.loop_end = int(round(linen_st.get_length() * linen_st.mix_rate))
		linen_loop_player = AudioStreamPlayer.new()
		linen_loop_player.stream = linen_st
		if AudioServer.get_bus_index("SFX") >= 0:
			linen_loop_player.bus = "SFX"
		linen_loop_player.volume_db = -80.0
		add_child(linen_loop_player)
	# Anubis spell 4 "Duat Flames": seamless 2.0 s loop bed under the flame field (kit A "Brasa Azul", creator 2026-12-20)
	var duat_st: AudioStreamWAV = sfx.get("anubis_duat_loop")
	if duat_st != null:
		duat_st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		duat_st.loop_begin = 0
		duat_st.loop_end = int(round(duat_st.get_length() * duat_st.mix_rate))
		duat_loop_player = AudioStreamPlayer.new()
		duat_loop_player.stream = duat_st
		if AudioServer.get_bus_index("SFX") >= 0:
			duat_loop_player.bus = "SFX"
		duat_loop_player.volume_db = -80.0
		add_child(duat_loop_player)
	for i in 12:
		var p := AudioStreamPlayer.new()
		if AudioServer.get_bus_index("SFX") >= 0:
			p.bus = "SFX"
		add_child(p)
		sfx_players.append(p)
	god_voice_streams = voices_of(god_id)
	god_voice_stream = god_voice_streams[0] if not god_voice_streams.is_empty() else null
	god_voice_player = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("SFX") >= 0:
		god_voice_player.bus = "SFX"
	god_voice_player.volume_db = GOD_VOICE_DB + SoundMix.db(SoundMix.voice_channel(god_id))
	god_voice_player.stream = god_voice_stream
	add_child(god_voice_player)


## Every approved variant of a god's signature vocalization.
static func voices_of(god: String) -> Array:
	var out := []
	var vdef: Variant = SoundMix.CHARACTER_VOICES.get(god, [])
	for vp in (vdef if vdef is Array else [vdef]):
		var vs: AudioStream = load(String(vp)) as AudioStream
		if vs != null:
			out.append(vs)
	return out


## God signature vocalization on consecutive chains. Played unmodified (pitch 1.0, full length) on the SFX bus.
## Does not play while its previous playback is still running (cooldown = the clip's own length).
## A god with several approved variants (Anubis: A "Uivo do Lobo" / B "Uivo do Guardiao", creator 2026-12-20)
## picks one at random with equal 50% chance on every play.
func _god_voice(chain_level: int) -> void:
	if chain_level < GOD_VOICE_MIN_CHAIN or god_voice_streams.is_empty() or god_voice_player.playing:
		return
	var n: int = god_voice_streams.size()
	var pick: int = 0 if n <= 1 else randi() % n
	god_voice_player.stream = god_voice_streams[pick] as AudioStream
	god_voice_player.volume_db = GOD_VOICE_DB + SoundMix.db(SoundMix.voice_channel(god_id))
	god_voice_player.play()


## Coin payout sound set (audition): `--coin-sfx=a|b|c` picks coin_{a,b,c}_{ching,clink_N}.wav; without the
## flag the shipped coin_ching / coin_clink_N sounds stay.
func _coin_sfx_name(part: String) -> String:
	for a in Cli.user_args():
		if a.begins_with("--coin-sfx="):
			var v := a.trim_prefix("--coin-sfx=").to_lower()
			if v in ["a", "b", "c", "a1", "a2", "a3"] and sfx.has("coin_%s_%s" % [v, part]):
				return "coin_%s_%s" % [v, part]
	return "coin_" + part


## Plays a sound of the run and gives back its voice (null: not played). With every voice busy it takes the one closest to its
## end; a sound of this same frame only as the last resort, and never the note of a match.
func _sfx(name: String, pitch := 1.0, db := 0.0, gap := 0.0) -> AudioStreamPlayer:
	if not sfx.has(name):
		return null
	if gap > 0.0 and time - float(sfx_last.get(name, -10.0)) < gap:
		return null
	var best: AudioStreamPlayer = null
	var most := -2.0
	var now := Engine.get_process_frames()
	for p: AudioStreamPlayer in sfx_players:
		if not p.playing:
			best = p
			break
		var heard := p.get_playback_position() / p.stream.get_length()
		var last: Array = sfx_used.get(p, [-1, ""])
		if last[0] == now:
			heard = -2.0 if String(last[1]).begins_with("note_") else -1.0
		if heard > most:
			most = heard
			best = p
	if best == null:
		return null
	sfx_last[name] = time
	sfx_used[best] = [now, name]
	best.stream = sfx[name]
	best.pitch_scale = pitch
	best.volume_db = db + SoundMix.db(SoundMix.sfx_channel(name))
	best.play()
	return best


# =====================================================================================================
# World & Board
# =====================================================================================================

## Background effect prototype (2026-12-20): animated distortion/filter on the painted backdrop only. The lab
## shader (prototypes/bg_lab/bg_lab.gdshader) runs on nile_bg; stones, well and HUD stay untouched.
func enable_bg_fx(preset: String = "coffee", art: String = "nilo") -> void:
	bg_fx_on = true
	bg_fx_mat = ShaderMaterial.new()
	bg_fx_mat.shader = BG_FX_SHADER
	bg_fx_mat.set_shader_parameter("out_size", Vector2(720, 1280))
	if nile_bg != null:
		# STRETCH_SCALE keeps UV exactly 0..1 over the screen: the shader itself does the cover fit, so the
		# distortion fills the whole screen (KEEP_ASPECT_COVERED would pre-crop UV and leave black corners).
		nile_bg.stretch_mode = TextureRect.STRETCH_SCALE
		nile_bg.material = bg_fx_mat
	set_bg_fx_art(art)
	set_bg_fx_preset(preset)
	bg_fx_mat.set_shader_parameter("t", bg_fx_t)


func set_bg_fx_art(art: String) -> void:
	if not BG_FX_ARTS.has(art):
		return
	bg_fx_art = art
	if nile_bg == null or bg_fx_mat == null:
		return
	var tex: Texture2D = load(String(BG_FX_ARTS[art]))
	if tex == null:
		return
	nile_bg.texture = tex
	bg_fx_mat.set_shader_parameter("tex_size", tex.get_size())


func set_bg_fx_preset(preset: String) -> void:
	if not BG_FX_PRESETS.has(preset) or bg_fx_mat == null:
		return
	bg_fx_preset = preset
	var vals: Dictionary = BG_FX_NEUTRAL.duplicate()
	var pv: Dictionary = BG_FX_PRESETS[preset]
	for k in pv:
		vals[k] = float(pv[k])
	for k in BG_FX_NEUTRAL:
		if k == "pan_x" or k == "pan_y":
			continue
		bg_fx_mat.set_shader_parameter(k, float(vals[k]))
	bg_fx_mat.set_shader_parameter("pan", Vector2(float(vals.pan_x), float(vals.pan_y)))


func set_bg_fx(preset: String, art: String) -> void:
	set_bg_fx_preset(preset)
	set_bg_fx_art(art)


## Hides the pillars for the showcase layout: the two 3D well pillars (well_rocks in the "rock" style, pillar_root
## in the other styles) and the HUD left (spell cards) and right (raise) pillars. Blocks, well floor/sand and top
## HUD cards stay as they are.
func set_pillars_visible(v: bool) -> void:
	pillars_hidden = not v
	var rock_style: bool = _pillar_style() == "rock"
	for r in well_rocks:
		(r as MeshInstance3D).visible = v and rock_style
	if pillar_root != null:
		pillar_root.visible = v
	if left_pillar != null:
		left_pillar.visible = v
	if right_pillar != null:
		right_pillar.visible = v


## Hides every 3D scenery piece of the well for the bare showcase layout: well meshes (rocks, back, sand, far),
## front sand dune, spindrifts, pillars and map diorama. Only the blocks and the backdrop effect remain.
func set_scenery_visible(v: bool) -> void:
	scenery_hidden = not v
	if well_root != null:
		for mi in well_root.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visible = v
	if sand_front_node != null:
		sand_front_node.visible = v
	for sd in spindrifts:
		if sd != null:
			(sd as Node3D).visible = v
	if pillar_root != null:
		pillar_root.visible = v and not pillars_hidden
	if map_root != null:
		map_root.visible = v
	if halftone_shadow_layer != null:
		halftone_shadow_layer.visible = not v


## Sand options prototype (2026-12-20) for the bare showcase layout. Call after set_scenery_visible(false) and,
## when changing option, after set_bg_fx(preset, art):
##   0 = no sand (scenery hidden as before)
##   1 = 3D front sand dune back, translucent (SAND_OPTION_ALPHA) over the distorted backdrop
##   2 = sand as the filter's base art (BG_FX_ARTS["areia"]), full screen, no 3D geometry
##   3 = sand pattern (crest/trough + ripples + streamers) blended inside the filter shader over the photo
func set_sand_option(opt: int) -> void:
	sand_option = opt
	# Option 1 ships with the creator's chosen reference (2026-12-21): B, the incoming blocks show as a ghost
	# through the translucent dune. set_sand_reference() can still override it for the A/B/C comparison probe.
	sand_ref_mode = SAND_REF_DEFAULT if opt == 1 else 0
	# Halftone panel BEHIND the blocks (layer -5: above the animated backdrop, below the 3D world): marks the
	# block field and its top edge (where the top is). It is never drawn over the blocks.
	if halftone_shadow_layer != null:
		halftone_shadow_layer.visible = scenery_hidden
	if sand_front_mat != null:
		sand_front_mat.set_shader_parameter("alpha", SAND_OPTION_ALPHA if opt == 1 else 1.0)
	if sand_front_node != null:
		(sand_front_node as Node3D).visible = opt == 1
	# Option 1: the 3D dune buries the incoming row (as in the normal game); the reference modes bring it back
	# (1 = row drawn in front of the dune, 2 = ghost through the dune) or show it as the HUD strip (3).
	_update_sand_ref()
	for sd in spindrifts:
		if sd != null:
			(sd as Node3D).visible = false
	if bg_fx_mat != null:
		bg_fx_mat.set_shader_parameter("sand_mix", SAND_OPTION_PATTERN_MIX if opt == 3 else 0.0)
	if opt == 2:
		set_bg_fx_art("areia")


## Sand reference for option 1 (the 3 reference variants of the blocks coming from below):
##   0 = none (the dune hides the incoming row)
##   1 = A: the incoming row is drawn in front of the dune, same screen position/size, full colour
##   2 = B (DEFAULT, creator's pick 2026-12-21): the incoming row stays behind the translucent dune and shows as
##           a brighter ghost/silhouette through it ("vulto")
##   3 = C: the dune hides the row and a HUD strip at the bottom shows the icons of the next blocks
func set_sand_reference(mode: int) -> void:
	sand_ref_mode = mode
	_update_sand_ref()


func _update_sand_ref() -> void:
	var show_next: bool = sand_option != 1 or sand_ref_mode == 1 or sand_ref_mode == 2
	for mi in next_mis:
		if mi != null:
			(mi as Node3D).visible = show_next
	if sand_option == 1 and sand_ref_mode == 3 and sand_ref_strip == null:
		_build_sand_ref_strip()
	if sand_ref_strip != null:
		sand_ref_strip.visible = sand_option == 1 and sand_ref_mode == 3


func _build_sand_ref_strip() -> void:
	sand_ref_layer = CanvasLayer.new()
	sand_ref_layer.layer = 6
	add_child(sand_ref_layer)
	var strip: Control = load("res://scripts/fx/sand_ref_strip.gd").new()
	strip.position = Vector2(140, 1176)
	strip.size = Vector2(440, 92)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.board = board
	strip.game = self
	for n in SAND_REF_ICONS:
		strip.icons.append(load("res://prototypes/areia/ref_icons/%s.png" % n))
	sand_ref_strip = strip
	sand_ref_layer.add_child(strip)


func _build_world() -> void:
	world = Node3D.new()
	add_child(world)
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = FOV_H
	cam.near = 0.3
	cam.far = 600.0
	world.add_child(cam)
	cam.current = true

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 1.0
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in 7:
		env.set_glow_level(i, 1.0 if i in [1, 2, 3, 4] else 0.0)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	# Nilo (kit screen 03): the painted Nile is the backdrop. The 3D world (stones, pillars, sand) draws over a canvas
	# layer that sits below it; the old sky dome, back wall and far ridges are hidden (_build_well).
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	var back_layer := CanvasLayer.new()
	back_layer.layer = -10
	add_child(back_layer)
	var nile := TextureRect.new()
	nile_bg = nile
	nile.texture = Nilo.tex("bg_game.webp")
	nile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	nile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	# HUD B has no top bar, so the painting now reaches the top edge (it started under the old 40 px of bar)
	nile.position = Vector2(0, 0)
	nile.size = Vector2(720, 1280)
	nile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_layer.add_child(nile)
	nile_dusk = ColorRect.new()
	var mul := CanvasItemMaterial.new()
	mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	nile_dusk.material = mul
	nile_dusk.color = Color.WHITE
	nile_dusk.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	nile_dusk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_layer.add_child(nile_dusk)
	await _breathe()
	# Halftone panel BEHIND the blocks for the bare showcase layout: a 45-degree halftone dot screen covering the
	# whole block field (board + padding), drawn on a canvas layer below the 3D world (layer -5: above the
	# animated backdrop at -10, behind the blocks and the sand) so it marks the block field and its top edge
	# without ever touching the blocks.
	halftone_shadow_layer = CanvasLayer.new()
	halftone_shadow_layer.layer = -5
	add_child(halftone_shadow_layer)
	var hs := ColorRect.new()
	hs.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hs.color = Color.WHITE
	hs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halftone_shadow_mat = ShaderMaterial.new()
	halftone_shadow_mat.shader = HALFTONE_SHADOW_SHADER
	hs.material = halftone_shadow_mat
	halftone_shadow_layer.add_child(hs)
	halftone_shadow_layer.visible = false

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8378b0")
	env.ambient_light_energy = 0.9
	sun_light = DirectionalLight3D.new()
	sun_light.light_color = Color(1.0, 0.8, 0.6)
	sun_light.light_energy = SUN_ENERGY
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# the shadow map only needs the well (camera → back wall ≈ 31 units): a tighter range and a soft PCF edge stop
	# the ledge shadows on the back wall from stair-stepping (they were shadow-map texels)
	sun_light.directional_shadow_max_distance = 38.0
	sun_light.shadow_blur = 1.6
	sun_light.shadow_bias = 0.03
	sun_light.shadow_normal_bias = 1.0
	world.add_child(sun_light)
	await _breathe()

	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	# Every stone uses its own Blender-baked maps on the shared block cut (the mummy: carved crimson wrap
	# tile baked by tools/art/mummy_stone_blender.py, with the same stone_piece shader + outline pass).
	var stone_names: Array = NAMES + ["scale", "mummy"]
	for i in stone_names.size():
		var n: String = stone_names[i]
		meshes[n] = load("res://assets/art/stones/stone_%s.obj" % n)
		await _breathe()
		var m := ShaderMaterial.new()
		m.shader = PIECE_SHADER
		m.set_shader_parameter("albedo_tex", load("res://assets/art/stones/stone_%s_albedo.png" % n))
		m.set_shader_parameter("normal_tex", load("res://assets/art/stones/stone_%s_normal.png" % n))
		m.set_shader_parameter("fx_tex", load("res://assets/art/stones/stone_%s_fx.png" % n))
		var own: Color = _sym_color(i) if i < 6 else (Color("c83224") if n == "mummy" else Color("8a8a86"))
		m.set_shader_parameter("own_color", own)
		m.set_shader_parameter("noise_tex", STONE_NOISE)
		m.next_pass = outline
		mats[n] = m
		var g := ShaderMaterial.new()
		g.shader = GHOST_SHADER
		for pn in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex"]:
			g.set_shader_parameter(pn, m.get_shader_parameter(pn))
		ghost_mats[n] = g
		var rg := ShaderMaterial.new()
		rg.shader = GHOST_RAW_SHADER
		rg.set_shader_parameter("own_color", m.get_shader_parameter("own_color"))
		raw_ghosts[n] = rg
		await _breathe()
	# Anubis spell 4 (Duat Flames): charred blue-black copy of each symbol's material (material uniform burn=1)
	for i in NAMES.size():
		var bn: String = NAMES[i]
		var bkey := "burn_" + bn
		meshes[bkey] = meshes[bn]
		var bmat := ShaderMaterial.new()
		bmat.shader = PIECE_SHADER
		for pnb in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex"]:
			bmat.set_shader_parameter(pnb, mats[bn].get_shader_parameter(pnb))
		bmat.set_shader_parameter("burn", 1.0)
		bmat.next_pass = outline
		mats[bkey] = bmat
		await _breathe()
	# Anubis spell 1 (Wandering Mummy): the carved bandage cut recoloured to each symbol + white universal
	var mummy_cut: Mesh = load("res://assets/art/stones/stone_mummy.obj")
	for i in NAMES.size():
		var wn: String = NAMES[i]
		var wkey := "mummy_walk_" + wn
		meshes[wkey] = mummy_cut
		var wmat := ShaderMaterial.new()
		wmat.shader = PIECE_SHADER
		for pnw in ["albedo_tex", "normal_tex", "fx_tex", "noise_tex"]:
			wmat.set_shader_parameter(pnw, mats["mummy"].get_shader_parameter(pnw))
		wmat.set_shader_parameter("own_color", _sym_color(i))
		wmat.set_shader_parameter("wrap", 1.0)
		wmat.next_pass = outline
		mats[wkey] = wmat
		await _breathe()
	meshes["mummy_walk_white"] = mummy_cut
	var wwmat := ShaderMaterial.new()
	wwmat.shader = PIECE_SHADER
	for pnww in ["albedo_tex", "normal_tex", "fx_tex", "noise_tex"]:
		wwmat.set_shader_parameter(pnww, mats["mummy"].get_shader_parameter(pnww))
	wwmat.set_shader_parameter("own_color", Color("f4ecd9"))
	wwmat.set_shader_parameter("wrap", 1.0)
	wwmat.next_pass = outline
	mats["mummy_walk_white"] = wwmat
	# boss curse (Anubis): the blue mummy on fire, the same bandage cut in blue linen with the `blaze` branch of stone_common
	meshes["mummy_fire"] = mummy_cut
	var fmat := wwmat.duplicate() as ShaderMaterial
	fmat.set_shader_parameter("own_color", BossFight.BLUE)
	fmat.set_shader_parameter("blaze", 1.0)
	mats["mummy_fire"] = fmat
	await _breathe()
	# negative seal block (creator's pick C "Bulla de Argila", 2026-12-19): custom Blender mesh (3 grey stone pieces
	# + clay bulla + crossed ropes + stamped seal; part ids in vertex colors) drawn by the seal branch of stone_common
	meshes["seal"] = _glb_mesh("res://assets/art/stones/seal.glb")
	# Option C ("Mosaico Radial"): fractured stone & mummy meshes with piece role/direction encoded in vertex colours
	meshes["scale_radial"] = _glb_mesh("res://assets/art/stones/rock_radial.glb")
	meshes["mummy_radial"] = _glb_mesh("res://assets/art/stones/mummy_radial.glb")
	var seal_mat := ShaderMaterial.new()
	seal_mat.shader = PIECE_SHADER
	seal_mat.set_shader_parameter("albedo_tex", load("res://assets/art/stones/stone_sun_albedo.png"))
	seal_mat.set_shader_parameter("normal_tex", load("res://assets/art/stones/stone_sun_normal.png"))
	seal_mat.set_shader_parameter("fx_tex", load("res://assets/art/stones/stone_sun_fx.png"))
	seal_mat.set_shader_parameter("own_color", Color("8a8a86"))
	seal_mat.set_shader_parameter("noise_tex", STONE_NOISE)
	seal_mat.next_pass = outline
	mats["seal"] = seal_mat
	var seal_g := ShaderMaterial.new()
	seal_g.shader = GHOST_SHADER
	for pns in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex"]:
		seal_g.set_shader_parameter(pns, seal_mat.get_shader_parameter(pns))
	ghost_mats["seal"] = seal_g
	raw_ghosts["seal"] = raw_ghosts["sun"]
	await _breathe()
	# special ink block (creator's pick B "Pigmentos em Mancha", 2026-12-21): the plain tile mesh drawn by the ink branch of
	# stone_common (wrap_anim = -2): 12 drifting pigments on neutral limestone, no figure
	meshes["ink"] = meshes["sun"]
	var ink_mat := ShaderMaterial.new()
	ink_mat.shader = PIECE_SHADER
	ink_mat.set_shader_parameter("albedo_tex", load("res://assets/art/stones/stone_sun_albedo.png"))
	ink_mat.set_shader_parameter("normal_tex", load("res://assets/art/stones/stone_sun_normal.png"))
	ink_mat.set_shader_parameter("fx_tex", load("res://assets/art/stones/stone_sun_fx.png"))
	ink_mat.set_shader_parameter("own_color", Color("a23a6b"))
	ink_mat.set_shader_parameter("noise_tex", STONE_NOISE)
	ink_mat.next_pass = outline
	mats["ink"] = ink_mat
	var ink_g := ShaderMaterial.new()
	ink_g.shader = GHOST_SHADER
	for pni in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex"]:
		ink_g.set_shader_parameter(pni, ink_mat.get_shader_parameter(pni))
	ghost_mats["ink"] = ink_g
	raw_ghosts["ink"] = raw_ghosts["sun"]
	await _breathe()
	# negative metal block (creator's pick "Mix D", 2026-12-21): each symbol's own stone and maps, hammered by the `steel`
	# branch of stone_common, inside a thick chamfered steel frame (mesh in scripts/fx/metal_fx.gd)
	var steel_raw := ShaderMaterial.new()
	steel_raw.shader = GHOST_RAW_SHADER
	steel_raw.set_shader_parameter("stone", Color("59626e"))
	steel_raw.set_shader_parameter("own_color", Color("9fb2cc"))
	for i in NAMES.size():
		var sn: String = NAMES[i]
		var skey := "metal_" + sn
		meshes[skey] = MetalFx.block_mesh(meshes[sn])
		var smat := ShaderMaterial.new()
		smat.shader = PIECE_SHADER
		var sg := ShaderMaterial.new()
		sg.shader = GHOST_SHADER
		for pnm in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex"]:
			smat.set_shader_parameter(pnm, mats[sn].get_shader_parameter(pnm))
			sg.set_shader_parameter(pnm, mats[sn].get_shader_parameter(pnm))
		smat.set_shader_parameter("steel", 1.0)
		sg.set_shader_parameter("steel", 1.0)
		smat.next_pass = outline
		mats[skey] = smat
		ghost_mats[skey] = sg
		raw_ghosts[skey] = steel_raw
		await _breathe()
	# coin block: one struck-gold cut, one cloisonné map set per symbol (tools/art/coin_stone_blender.py); it keeps
	# its symbol's own_color so the match light, dissolve edge and ghosts read as that colour
	var coin_mesh: Mesh = load("res://assets/art/stones/coin.obj")
	for i in NAMES.size():
		var n: String = NAMES[i]
		var key := "coin_" + n
		meshes[key] = coin_mesh
		var m := ShaderMaterial.new()
		m.shader = PIECE_SHADER
		for pn in ["albedo", "normal", "fx"]:
			m.set_shader_parameter(pn + "_tex", load("res://assets/art/stones/coin_%s_%s.png" % [n, pn]))
		m.set_shader_parameter("own_color", _sym_color(i))
		m.set_shader_parameter("noise_tex", STONE_NOISE)
		m.set_shader_parameter("metal", 1.0)
		m.next_pass = outline
		mats[key] = m
		var g := ShaderMaterial.new()
		g.shader = GHOST_SHADER
		for pn in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex", "metal"]:
			g.set_shader_parameter(pn, m.get_shader_parameter(pn))
		ghost_mats[key] = g
		raw_ghosts[key] = raw_ghosts[n]
		await _breathe()
	piece_mesh = meshes["sun"]
	await _build_well()
	brim_frieze = BrimFrieze.new()
	world.add_child(brim_frieze)
	brim_frieze.setup(self)
	await _breathe()
	spell_fx = SpellFx.new()
	world.add_child(spell_fx)
	await spell_fx.setup(self)
	await _breathe()
	mummy_fx = MummyBandFx.new()
	world.add_child(mummy_fx)
	await _breathe()
	coin_fx = CoinFx.new()
	world.add_child(coin_fx)
	coin_fx.game = self
	await _breathe()
	metal_fx = MetalFx.new()
	world.add_child(metal_fx)
	metal_fx.setup(self)
	metal_fx.crush_style = metal_crush_style
	await _breathe()
	tap_fx = TapFractureFx.new()
	world.add_child(tap_fx)
	tap_fx.setup(self)
	await _breathe()
	chameleon_fx = ChameleonFx.new()
	world.add_child(chameleon_fx)
	chameleon_fx.setup(self)
	if plays_set():
		await _breathe()
		await _build_set_fx()
	elif _may_fight("set"):
		await _breathe()
		await _make_set_kit()
	if god_id == "sobek" or (_may_fight("sobek") and "sobek" in BossFight.LIVE_BOSSES):
		await _breathe()
		await _build_sobek_fx()


## True when the boss `id` can come in this run: the one of the stage, or any rival in Endless.
func _may_fight(id: String) -> bool:
	if not stage.is_empty():
		return stage.goal.type == "boss" and String(stage.goal.boss) == id
	return tutorial == null and not daily and Journey.boss_trials and id in BossFight.rivals(god_id)


## The look and the sounds of Sobek: his spells when he is the one who plays, his curses when he is the rival.
func _build_sobek_fx() -> void:
	if sobek_fx != null:
		return
	var fx = load("res://scripts/fx/sobek_spell_fx.gd" if god_id == "sobek" else "res://scripts/fx/sobek_fx.gd").new()
	sobek_fx = fx
	world.add_child(fx)
	await fx.setup(self)
	sobek_sounds = load("res://scripts/fx/sobek_sounds.gd").new()
	add_child(sobek_sounds)
	sobek_sounds.setup(self, fx)


## The effects and the sounds of Set, asleep. They take most of a second to read and make: that is spent under the picture of the loading,
## and his entrance in the middle of a run stops nothing.
func _make_set_kit() -> void:
	if set_kit != null:
		return
	if _set_kit_busy:
		await set_kit_ready
		return
	_set_kit_busy = true
	var fx = load("res://scripts/fx/set_fx.gd").new()
	fx.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(fx)
	await fx.setup(self)
	await _breathe()
	var snd = load("res://scripts/fx/set_sounds.gd").new()
	snd.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(snd)
	snd.setup(self, fx)
	set_kit = [fx, snd]
	_set_kit_busy = false
	set_kit_ready.emit()


## His spells in a run that casts them, his curses in a fight against him.
func _build_set_fx() -> void:
	if set_fx != null:
		return
	if _set_fx_busy:
		await set_fx_ready
		return
	_set_fx_busy = true
	if set_kit == null:
		await _make_set_kit()      # no wait at all once the run is on
	var fx = set_kit[0]
	if plays_set() and not fx.cuts_ready:
		await fx.ready_for_play()  # a kit made for the boss only: his own spells need the pieces
	set_fx = fx
	set_sounds = set_kit[1]
	for n in set_kit:
		n.process_mode = Node.PROCESS_MODE_INHERIT
	_set_fx_busy = false
	set_fx_ready.emit()


func _build_well() -> void:
	var scene: PackedScene = load("res://assets/art/well/well.glb")
	var root := scene.instantiate()
	well_root = root
	world.add_child(root)
	await _breathe()
	var lit := ShaderMaterial.new()
	lit.shader = ROCK_SHADER
	# Nilo: only the colours change (creator, 2026-12-18): the coral sandstone of the painted pillars in Partida.png
	lit.set_shader_parameter("light_col", Color("d98a62"))
	lit.set_shader_parameter("band_col", Color("bf6a4a"))
	lit.set_shader_parameter("dark_col", Color("7a3a2b"))
	lit.set_shader_parameter("stipple", 0.1)
	lit.set_shader_parameter("strata_noise", load("res://assets/art/well/strata_noise.png"))
	var back := lit.duplicate()
	back.set_shader_parameter("vertex_tint", false)
	back.set_shader_parameter("light_col", Color("8a7290"))
	back.set_shader_parameter("band_col", Color("7b6585"))
	back.set_shader_parameter("dark_col", Color("4c4060"))
	back.set_shader_parameter("stipple", 0.2)
	back.set_shader_parameter("is_back", true)
	var sand := ShaderMaterial.new()
	sand.shader = SAND_SHADER
	well_mats = [lit, back, sand]
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		var m: Material
		if n.begins_with("rock"):
			well_rocks.append(mi)
			m = lit.duplicate()   # one per side: each carries its own baked relief
			m.set_shader_parameter("use_nmap", true)
			m.set_shader_parameter("normal_tex", load("res://assets/art/well/%s_normal.png" % n))
			well_mats.append(m)
		elif n.begins_with("shadow"):
			# shadow-only proxy of the whole wall: the visible wall is cropped to the frame, the sun is not
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			well_rocks.append(mi)
			continue
		elif n.begins_with("back"):
			mi.visible = false     # Nilo: the painted Nile shows behind the stones
			m = back
			m.set_shader_parameter("use_nmap", true)
			m.set_shader_parameter("normal_tex", load("res://assets/art/well/back_normal.png"))
		elif n.begins_with("sand"):
			m = sand
			mi.visible = false
		elif n.begins_with("far"):
			mi.visible = false     # Nilo: the painting carries the distance
			var f := StandardMaterial3D.new()
			f.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			f.albedo_color = Color("b9a3b5") if n.ends_with("0") else Color("cdbcc6")
			f.set_meta("day", f.albedo_color)
			f.set_meta("night", Color("3a2f55") if n.ends_with("0") else Color("4d3d63"))
			far_mats.append(f)
			m = f
		else:
			var d := StandardMaterial3D.new()
			d.albedo_color = Color("e7c39a")
			d.roughness = 1.0
			m = d
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n.begins_with("back") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		await _breathe()
	_build_pillars()
	await _breathe()
	# Sand at the board's foot (tools/art/sand_front.blend, built in Blender): wind ripples, drifts banked on the
	# rock bases, the incoming row buried under it. It replaces the old well sand, whose front dipped away and let
	# the sky show under the board once Ra's plate moved to the top (item 8).
	var req_base := ""
	for a in Cli.user_args():
		if a.begins_with("--base="):
			req_base = a.trim_prefix("--base=")
		elif a.begins_with("--base-frame="):
			base_surface_locked_t = float(int(a.trim_prefix("--base-frame=")) % 120) / 30.0
	if req_base == "" and get_node_or_null("/root/Save") != null:
		req_base = Save.pick_run_base()
	if BaseSurfaceLoader.is_valid(req_base):
		_install_base_surface(req_base)
	else:
		var front: Node = (load("res://assets/art/well/sand_front.glb") as PackedScene).instantiate()
		world.add_child(front)
		sand_front_node = front
		var fm := ShaderMaterial.new()
		sand_front_mat = fm
		fm.shader = SAND_FRONT_SHADER
		fm.set_shader_parameter("mask", load("res://assets/art/well/sand_front_mask.png"))
		well_mats.append(fm)
		for fmi in front.find_children("*", "MeshInstance3D", true, false):
			fmi.material_override = fm
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		BaseSurfaceLoader.apply_particles(spindrifts, drift_mats, "", smoothstep(0.15, 1.0, hour))
	# Anubis Duat Flames: low-opacity flame field at the foot of the well — in front of the lowest blocks
	# (z > Z_PIECE) but behind the front sand dune, which occludes its base by depth.
	var fq := QuadMesh.new()
	fq.size = Vector2(6.6, 2.2)
	flames = MeshInstance3D.new()
	flames.mesh = fq
	flames.position = Vector3(3.0, -11.06, 0.70)   # bottom two rows only (y -12.16 .. -9.96)
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flames_mat = ShaderMaterial.new()
	flames_mat.shader = preload("res://scripts/fx/duat_flames.gdshader")
	flames_mat.set_shader_parameter("amount", 0.0)
	flames_mat.set_shader_parameter("opacity", 0.52)
	flames.material_override = flames_mat
	world.add_child(flames)
	await _breathe()
	_build_soot_fx()
	await _breathe()
	# spindrift: sand smoking off the two drift crests in gusts, blown downwind (the shader's wind_dir)
	for at in [Vector3(-0.45, -11.55, 1.6), Vector3(6.5, -11.55, 1.6)]:
		var sd := _spindrift(at)
		spindrifts.append(sd)
		world.add_child(sd)
	# the ground was laid before its drifts existed: now they take its material
	BaseSurfaceLoader.apply_particles(spindrifts, drift_mats, base_surface_id, smoothstep(0.15, 1.0, hour))
	await _breathe()
	_build_map()


## Pillar options (creator, 2026-12-18, to compare in play): "rock" keeps the carved sandstone of the well; "papiro",
## "pilone" and "djed" are built in Blender by tools/art/pillars_nilo_blender.py, three levels of detail each (high
## <= 10,000 triangles per pillar, medium ~half, low ~a fifth) picked by Settings "gfx_detail" (the graphics preset).
## `--pillar=NAME` on the command line overrides the setting (probes).
const PILLAR_STYLES := ["rock", "papiro", "pilone", "djed", "nilometro", "naos", "canopos", "anubis", "ra"]
const HUD_PILLARS := ["nilometro", "naos", "canopos", "anubis", "ra"]
## the god pairs have a shader each; the first three share pillar_hud, told apart by "kind" (their place in HUD_PILLARS)
const GOD_PILLARS := ["anubis", "ra"]
var well_rocks: Array = []
var pillar_root: Node3D
var pillar_mats: Array = []
var pillar_hud_mat: ShaderMaterial
var pillar_hud_ready := Vector4.ZERO
var pillar_hud_t := 0.0
var pillar_key := ""


func _pillar_style() -> String:
	for a in Cli.user_args():
		if a.begins_with("--pillar="):
			return a.trim_prefix("--pillar=")
	var st := String(Settings.get_value("pillar_style"))
	return st if (st in PILLAR_STYLES and Save.has_pillar(st)) else "rock"


func _build_pillars() -> void:
	var style := _pillar_style()
	var detail := String(Settings.get_value("gfx_detail"))
	if not (detail in ["low", "medium", "high"]):
		detail = "high"
	var key := style + "_" + detail
	if key == pillar_key:
		return
	pillar_key = key
	_clear_ach_toasts()   # the stone it was carved in is gone
	if pillar_root != null:
		pillar_root.queue_free()
		pillar_root = null
	pillar_mats.clear()
	pillar_hud_mat = null
	for r in well_rocks:
		(r as MeshInstance3D).visible = style == "rock"
	if style == "rock":
		return
	if style in HUD_PILLARS:
		pillar_root = (load("res://assets/art/pillars/%s.glb" % style) as PackedScene).instantiate()
		world.add_child(pillar_root)
		var sm := ShaderMaterial.new()
		sm.shader = load("res://scripts/fx/pillar_%s.gdshader" % (style if style in GOD_PILLARS else "hud"))
		for n in ["albedo", "normal", "fx"]:
			sm.set_shader_parameter(n + "_tex", load("res://assets/art/pillars/%s_%s.png" % [style, n]))
		if not (style in GOD_PILLARS):
			sm.set_shader_parameter("kind", HUD_PILLARS.find(style))
		pillar_hud_mat = sm
		pillar_hud_ready = Vector4.ZERO
		pillar_mats.append(sm)
		for mi in pillar_root.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = sm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_apply_daylight(true)
		return
	pillar_root = (load("res://assets/art/pillars/%s_%s.glb" % [style, detail]) as PackedScene).instantiate()
	world.add_child(pillar_root)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/art/pillars/%s_albedo.png" % style)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if style == "djed":
		m.roughness = 0.3              # glazed faience
		m.metallic_specular = 0.7
	else:
		m.roughness = 0.92             # painted stone
		m.metallic_specular = 0.25
	pillar_mats.append(m)
	for mi in pillar_root.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_apply_daylight(true)


## A light GPU emitter of sand grains lifting off a drift crest and streaming downwind, fading as they thin out.
## Graphics options (Settings > Graphics): shadows, light glow and the ambient motion (rolling sand, wind
## streamers, spindrift) are switched here; 3D resolution and anti-aliasing are viewport-wide (settings.gd).
## Map options (creator, 2026-12-18: "outros mapas, não só ser sempre a areia, mas também o mar do Nilo, uma pirâmide,
## uma vila, outros"): "deserto" keeps the sand front of the Nilo kit; the others are 3D dioramas built in Blender by
## tools/art/maps_nilo_blender.py (every object <= 10,000 triangles). Objects are named by material and get one
## material per prefix here; colour and occlusion come baked in the vertex colours. The Nile map keeps the painted
## river behind its water; the others use the painting's sky alone (assets/art/maps/sky_clean.webp).
## `--map=NAME` on the command line overrides the setting (probes).
const MAP_STYLES := ["deserto", "nilo", "piramide", "vila", "templo", "oasis"]
var map_root: Node3D
var map_mats: Array = []
var map_key := ""
var nile_bg: TextureRect
var sand_front_node: Node


func _install_base_surface(id: String) -> bool:
	var built := BaseSurfaceLoader.build(id)
	if built.is_empty():
		return false
	if sand_front_node != null:
		for m in base_surface_mats:
			well_mats.erase(m)
		if sand_front_mat != null:
			well_mats.erase(sand_front_mat)
		sand_front_node.queue_free()
		sand_front_node = null
		sand_front_mat = null
	base_surface_mats = built.mats
	base_surface_fx = built.get("fx", [])
	base_surface_id = id
	base_surface_clock = 0.0 if base_surface_locked_t < 0.0 else base_surface_locked_t
	var node: Node3D = built.node
	world.add_child(node)
	sand_front_node = node
	sand_front_mat = built.primary
	for m in base_surface_mats:
		well_mats.append(m)
	BaseSurfaceLoader.set_param(base_surface_mats, "wind", 1.0 if _base_moves() else 0.0)
	BaseSurfaceLoader.set_param(base_surface_mats, "use_manual_t", 1.0)
	BaseSurfaceLoader.set_param(base_surface_mats, "manual_t", base_surface_clock)
	BaseSurfaceLoader.set_param(base_surface_mats, "dusk", smoothstep(0.15, 1.0, hour))
	node.visible = _map_style() == "deserto"
	BaseSurfaceLoader.apply_particles(spindrifts, drift_mats, id, smoothstep(0.15, 1.0, hour))
	if get_viewport() != null:
		_extend_sand(get_viewport().get_visible_rect().size.y)
	return true


## The ground moves only with the ambient effects on and without reduced motion.
func _base_moves() -> bool:
	return Settings.gfx("gfx_ambient") and not Settings.reduce_motion()


## Sand spindrift blows only while the ground may move; the pause holds it with the rest of the FX.
func _refresh_spindrifts() -> void:
	var on: bool = _base_moves() and not paused and _map_style() == "deserto" and not scenery_hidden
	for sd in spindrifts:
		(sd as GPUParticles3D).visible = on
		(sd as GPUParticles3D).emitting = on


## Public hook to switch between the surfaces of BaseSurfaceLoader.IDS, or "" for the original sand_front.glb.
func set_base_surface(id: String) -> bool:
	if id == "":
		if base_surface_id == "":
			return true
		for m in base_surface_mats:
			well_mats.erase(m)
		base_surface_mats.clear()
		base_surface_fx.clear()
		base_surface_id = ""
		if sand_front_node != null:
			sand_front_node.queue_free()
		var front: Node = (load("res://assets/art/well/sand_front.glb") as PackedScene).instantiate()
		world.add_child(front)
		sand_front_node = front
		var fm := ShaderMaterial.new()
		sand_front_mat = fm
		fm.shader = SAND_FRONT_SHADER
		fm.set_shader_parameter("mask", load("res://assets/art/well/sand_front_mask.png"))
		fm.set_shader_parameter("wind", 1.0 if _base_moves() else 0.0)
		fm.set_shader_parameter("dusk", smoothstep(0.15, 1.0, hour))
		well_mats.append(fm)
		for fmi in front.find_children("*", "MeshInstance3D", true, false):
			fmi.material_override = fm
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(front as Node3D).visible = _map_style() == "deserto"
		BaseSurfaceLoader.apply_particles(spindrifts, drift_mats, "", smoothstep(0.15, 1.0, hour))
		if get_viewport() != null:
			_extend_sand(get_viewport().get_visible_rect().size.y)
		return true
	return _install_base_surface(id)


func _map_style() -> String:
	for a in Cli.user_args():
		if a.begins_with("--map="):
			return a.trim_prefix("--map=")
	var st := String(Settings.get_value("map_style"))
	return st if st in MAP_STYLES else "deserto"


func _build_map() -> void:
	var style := _map_style()
	if style == map_key:
		return
	map_key = style
	if map_root != null:
		map_root.queue_free()
		map_root = null
	map_mats.clear()
	var desert := style == "deserto"
	if sand_front_node != null:
		(sand_front_node as Node3D).visible = desert
	_refresh_spindrifts()
	if nile_bg != null:
		nile_bg.texture = Nilo.tex("bg_game.webp") if (desert or style == "nilo") else load("res://assets/art/maps/sky_clean.webp")
	if desert:
		return
	map_root = (load("res://assets/art/maps/%s.glb" % style) as PackedScene).instantiate()
	world.add_child(map_root)
	var by_prefix := {}
	for mi in map_root.find_children("*", "MeshInstance3D", true, false):
		var pre := String(mi.name).get_slice("_", 0)
		if not by_prefix.has(pre):
			by_prefix[pre] = _map_material(pre, style)
			map_mats.append(by_prefix[pre])
		mi.material_override = by_prefix[pre]
		var thin := pre in ["leaf", "reed", "cloth", "water"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if pre == "water" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if thin and pre != "water":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_apply_daylight(true)


func _map_material(pre: String, style: String) -> Material:
	if pre == "water":
		var w := ShaderMaterial.new()
		w.shader = load("res://assets/art/maps/map_water.gdshader")
		for slot in ["wave_a", "wave_b"]:
			var nt := NoiseTexture2D.new()
			nt.width = 256
			nt.height = 256
			nt.seamless = true
			nt.as_normal_map = true
			nt.bump_strength = 6.0
			var fn := FastNoiseLite.new()
			fn.frequency = 0.035 if slot == "wave_a" else 0.05
			fn.seed = 7 if slot == "wave_a" else 19
			nt.noise = fn
			w.set_shader_parameter(slot, nt)
		if style == "nilo":
			# melt into the painted river behind: fade out between 45 and 110 units behind the board
			w.set_shader_parameter("fade_start", 45.0)
			w.set_shader_parameter("fade_end", 110.0)
			# the painting's own river: deep blue at the foot (#0b3c5f), lighter teal further (#265d74), the sunset's
			# rose (#b2706b) on the grazing reflection
			w.set_shader_parameter("shallow", Color("0f4366"))
			w.set_shader_parameter("deep", Color("2a6278"))
			w.set_shader_parameter("sky", Color("b2706b"))
			w.set_shader_parameter("depth_span", 60.0)
		else:
			w.set_shader_parameter("depth_span", 18.0)
			w.set_shader_parameter("shallow", Color("4aa39b"))
			w.set_shader_parameter("deep", Color("2d7b7c"))
		return w
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true      # the bake writes the palette's sRGB values
	m.albedo_color = Color.WHITE
	m.roughness = 0.92
	m.metallic_specular = 0.25
	match pre:
		"gold":
			m.metallic = 0.85
			m.roughness = 0.32
			m.metallic_specular = 0.8
		"granite":
			m.roughness = 0.55
			m.metallic_specular = 0.45
		"leaf", "reed", "cloth":
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.8
		"clay", "paint":
			m.roughness = 0.75
	return m


## 13. Symbol colour, swapped for the colour-blind palette when that setting is on.
func _sym_color(idx: int) -> Color:
	var i := clampi(idx, 0, SYM_COLORS.size() - 1)
	return SYM_COLORS_CB[i] if bool(Settings.get_value("colorblind")) else SYM_COLORS[i]


func _apply_colorblind() -> void:
	for i in NAMES.size():
		var n: String = NAMES[i]
		var col := _sym_color(i)
		if mats.has(n):
			(mats[n] as ShaderMaterial).set_shader_parameter("own_color", col)
		if ghost_mats.has(n):
			(ghost_mats[n] as ShaderMaterial).set_shader_parameter("own_color", col)
		if raw_ghosts.has(n):
			(raw_ghosts[n] as ShaderMaterial).set_shader_parameter("own_color", col)
		for d in [mats, ghost_mats]:
			if d.has("coin_" + n):
				(d["coin_" + n] as ShaderMaterial).set_shader_parameter("own_color", col)
	if shop != null:
		shop.blocks.recolor()


func _apply_gfx(key: String) -> void:
	if key == "colorblind":
		_apply_colorblind()
		return
	if key == "pillar_style":
		_build_pillars()
		return
	if key == "map_style":
		_build_map()
		return
	if key == "" or key == "reduce_motion" or key == "gfx_ambient":
		var moves := 1.0 if _base_moves() else 0.0
		if sand_front_mat != null:
			sand_front_mat.set_shader_parameter("wind", moves)
		BaseSurfaceLoader.set_param(base_surface_mats, "wind", moves)
		_refresh_spindrifts()
	if not (key == "" or key.begins_with("gfx_")):
		return
	if world != null and (key == "" or key == "gfx_detail"):
		_build_pillars()
	if sun_light != null:
		sun_light.shadow_enabled = Settings.gfx("gfx_shadows")
	if env != null:
		env.glow_enabled = Settings.gfx("gfx_glow")
	_refresh_spindrifts()


func _spindrift(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 1.8
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -4), Vector3(6, 3, 6))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.6, 0.05, 0.6)
	pm.direction = Vector3(0.86, 0.35, -0.51)
	pm.spread = 14.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.3
	pm.gravity = Vector3(0.0, -0.6, 0.0)
	pm.damping_min = 0.3
	pm.damping_max = 0.6
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 0.55))
	fade.add_point(0.6, Color(1, 1, 1, 0.3))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.035)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.96, 0.8, 0.6)
	drift_mats.append(m)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	p.draw_pass_1 = q
	return p


## Anubis Duat Flames: black soot particles rising from the foot of the well with the blue flames (solid dark
## billboards, not additive), active while flame_amt > 0.
func _build_soot_fx() -> void:
	var p := GPUParticles3D.new()
	p.amount = 54
	p.lifetime = 1.45
	p.randomness = 0.5
	p.position = Vector3(3.0, -11.38, 0.78)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3.6, -1.2, -0.6), Vector3(7.2, 3.4, 1.2))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(3.0, 0.22, 0.04)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 26.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 1.05
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	pm.damping_min = 0.35
	pm.damping_max = 0.8
	pm.scale_min = 0.45
	pm.scale_max = 1.25
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.25))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1.0, 0.35))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.14, Color(1, 1, 1, 0.85))
	fade.add_point(0.62, Color(1, 1, 1, 0.5))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.115, 0.115)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.015, 0.012, 0.018)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	p.draw_pass_1 = q
	p.emitting = false
	world.add_child(p)
	soot_fx = p


func _build_board() -> void:
	board = StoneBoard.new()
	board.position = BOARD_POS + Vector2(0.0, layout_y)
	board.radiant_enabled = true
	if not stage.is_empty():
		board.types = 6 if int(stage.level) >= Data.LOTUS_PHASE else 5
	add_child(board)
	run_tally = RunTally.new()   # connected before the game's own handlers: a match that ends a stage is counted too
	add_child(run_tally)
	run_tally.setup(self)
	if event_run != null:
		board.row_seed = board_seed
	board.setup(board_seed)
	board.rise_speed = Board.CELL / RISE_SPR_P1
	rng_relics.seed = int(board_seed) + RELIC_RNG_SALT
	rng_coins.seed = int(board_seed) + COIN_RNG_SALT
	rng_curses.seed = int(board_seed) + CURSE_RNG_SALT
	if event_run == null:
		rng_coins.randomize()
		rng_curses.randomize()
	_recompute_relic_mods()
	if not stage.is_empty() or ascension > 0:
		_apply_rise()
	board.blocks_cleared.connect(_on_cleared)
	board.drums_matched.connect(_on_drums_matched)
	board.sobek.points_won.connect(_on_sobek_points)
	board.gold_cleared.connect(_on_gold_cleared)
	board.coins_cleared.connect(_on_coins_cleared)
	board.coined.connect(_on_blocks_coined)
	board.shield_used.connect(_on_shield_used)
	board.first_burst.connect(_on_first_burst)
	board.cells_destroyed.connect(_on_cells_destroyed)
	board.chain_finished.connect(_on_chain_finished)
	board.move_failed.connect(_on_move_failed)
	board.scales_cracked.connect(_on_scales_cracked)
	board.rock_hit.connect(_on_rock_hit)
	board.mummy_hit.connect(_on_mummy_hit)
	board.mummy_moved.connect(_on_mummy_moved)
	board.sand_worn.connect(_on_sand_worn)
	board.sand_crumbled.connect(_on_sand_crumbled)
	board.seal_hit.connect(_on_seal_hit)
	board.seal_broken.connect(_on_seal_broken)
	board.ink_charging.connect(_on_ink_charging)
	board.ink_fired.connect(_on_ink_fired)
	board.ink_painted.connect(_on_ink_painted)
	board.ink_cleared.connect(_on_ink_cleared)
	board.metal_crushed.connect(_on_metal_crushed)
	board.metal_landed.connect(_on_metal_landed)
	board.metal_cleared.connect(_on_metal_cleared)
	board.chameleon_changed.connect(_on_chameleon_changed)
	board.chameleon_tapped.connect(_on_chameleon_tapped)
	board.chameleon_cleared.connect(_on_chameleon_cleared)
	board.walker_ready.connect(_on_walker_ready)
	board.walker_stepped.connect(_on_walker_stepped)
	board.topped_out.connect(_on_topped_out)
	for c in Board.COLS:
		var mi := _new_piece_node()
		_ip(mi, "dim", 0.85)
		next_mis.append(mi)


func _new_piece_node() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = piece_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.set_instance_shader_parameter("seed", randf() * 10.0)
	world.add_child(mi)
	return mi


## Mesh of the first MeshInstance3D inside a glTF/GLB scene (the seal block's custom mesh, exported from Blender).
func _glb_mesh(path: String) -> Mesh:
	var root: Node = (load(path) as PackedScene).instantiate()
	var found := root.find_children("*", "MeshInstance3D", true, false)
	var m: Mesh = null
	if not found.is_empty():
		m = (found[0] as MeshInstance3D).mesh
	root.free()
	return m


func _take_piece() -> MeshInstance3D:
	var mi: MeshInstance3D = free_mis.pop_back() if not free_mis.is_empty() else _new_piece_node()
	mi.visible = true
	for p in ["flash", "dim", "gilded", "wild", "crack", "dissolve", "hover", "heat", "glow", "wrap_anim", "wrap_white",
			"sand_film", "sand_wear"]:
		_ip(mi, p, 0.0)
	return mi


func _ip(mi: GeometryInstance3D, n: StringName, v) -> void:
	var key := mi.get_instance_id()
	var d: Dictionary = _ipc.get(key, {})
	if d.has(n) and d[n] == v:
		return
	d[n] = v
	_ipc[key] = d
	mi.set_instance_shader_parameter(n, v)


## Value passed to the bandaging shader uniform `wrap_anim` for bandaging progress 0..1: style 0 (base v3) uses
## 0..1; the prototypes (--mummy-fx=1|2|3) use (1,2] / (2,3] / (3,4] so the shader picks the spiral / criss-cross /
## ritual-strip binding without a new instance uniform (the shader limit of 16 is already reached).
func _wrap_anim_val(wprog: float) -> float:
	if mummy_fx_style >= 1:
		return float(mummy_fx_style) + 0.0001 + clampf(wprog, 0.0, 1.0) * 0.9998
	return clampf(wprog, 0.0, 1.0)


## A coin block, or the universal coin of the cards: the coin cut with the rainbow glyph of the wildcard, for it matches any colour.
static func _is_coin(b) -> bool:
	return b.sp == "coin" or (b.sp == "wild" and bool(b.get("coin", false)))


func _mat_key(b) -> String:
	if b.sp == "scale":
		return "scale"
	if b.sp == "mummy":
		return "mummy_fire" if bool(b.get("fire", false)) else "mummy"
	if b.sp == "seal":
		return "seal"
	if b.sp == "ink":
		return "ink"
	if b.sp == "metal":
		return "metal_" + NAMES[clampi(int(b.t), 0, NAMES.size() - 1)]
	if b.sp == "chameleon":
		return ChameleonFx.key(int(b.t), NAMES)
	var wk := int(b.get("walk", 0))
	if wk == 2:
		return "mummy_walk_white"
	if wk == 1:
		return "mummy_walk_" + NAMES[clampi(int(b.t), 0, NAMES.size() - 1)]
	if _is_coin(b):
		return "coin_" + NAMES[clampi(int(b.t), 0, NAMES.size() - 1)]
	if b.sp in Board.SHOP_SPS:
		return String(b.sp) + "_" + NAMES[clampi(int(b.t), 0, NAMES.size() - 1)]
	var base: String = NAMES[clampi(int(b.t), 0, NAMES.size() - 1)]
	if bool(b.get("burn", false)) and String(b.sp) == "":
		return "burn_" + base
	return base


## Maps the Anubis visual material keys back to an existing chunk / ghost set (burn_* breaks as its symbol,
## walking mummies break as the mummy cut).
func _chunk_kind(kind: String) -> String:
	if kind.begins_with("burn_"):
		return kind.substr(5)
	if kind.begins_with("chameleon_"):
		return kind.substr(10)   # it breaks as its symbol's stone; the scales come from chameleon_fx
	if kind.begins_with("mummy_"):
		return "mummy"
	return kind


func _cell_xy(cell: Vector2i) -> Vector2:
	# centre of a cell on the board plane (world XY, z = Z_PIECE plane)
	return Vector2(cell.x + 0.5, -(cell.y + 0.5) + board.rise_offset / PX)


## Every red mummy inside its MUMMY_THROW window (last 0.45 s before the self-swap) and its locked
## orthogonal partner: fills _throw_p / _throw_dir / _throw_to for the pose reactions and the VFX.
func _scan_mummy_throws() -> void:
	_throw_p.clear()
	_throw_dir.clear()
	_throw_to.clear()
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = board.grid[r][c]
			if b == null or b.sp != "mummy" or b.s != Board.S.IDLE or b.fy < 0.0:
				continue
			if not bool(b.get("throw_armed", false)):
				continue
			var tgt: Vector2i = b.get("mummy_target", Vector2i(-1, -1))
			if tgt.x < 0 or tgt.x >= Board.COLS or tgt.y < 0 or tgt.y >= Board.ROWS:
				continue
			var tb = board.grid[tgt.y][tgt.x]
			if tb == null or tb.s != Board.S.IDLE or tb.fy < 0.0:
				continue
			var mt := float(b.get("mummy_t", 0.0))
			var p := clampf((mt - (board.mummy_cycle(b) - Board.MUMMY_THROW)) / Board.MUMMY_THROW, 0.0, 1.0)
			var cell := Vector2i(c, r)
			_throw_p[cell] = p
			_throw_dir[cell] = Vector2(float(tgt.x - c), -float(tgt.y - r)).normalized()
			_throw_to[tgt] = p


## Packages the live throws for the bandage VFX: cell centres, throw progress, per-piece pose (offset,
## tilt, squash) so the flying bands root on the mummy's face and the wraps ride the lashed block.
func _collect_throws() -> void:
	_frame_throws.clear()
	for cell in _throw_p:
		var b = board.grid[cell.y][cell.x]
		if b == null or b.sp != "mummy":
			continue
		var tgt: Vector2i = b.get("mummy_target", Vector2i(-1, -1))
		if tgt.x < 0 or tgt.x >= Board.COLS or tgt.y < 0 or tgt.y >= Board.ROWS:
			continue
		var tb = board.grid[tgt.y][tgt.x]
		if tb == null:
			continue
		var Pm = pieces.get(b.uid)
		var Pt = pieces.get(tb.uid)
		if Pm == null or Pt == null or not Pm.has("rot") or not Pt.has("rot"):
			continue
		var fc := _cell_xy(cell)
		var tc := _cell_xy(tgt)
		_frame_throws.append({
			"key": cell, "p": _throw_p[cell], "phase": float(Pm.phase), "blue": bool(b.get("fire", false)),
			"from_c": fc, "to_c": tc,
			"from_off": Vector2(Pm.pos.x - fc.x, Pm.pos.y - fc.y), "from_rot": Pm.rot.z,
			"from_sc": Vector2(Pm.sc.x, Pm.sc.y),
			"to_off": Vector2(Pt.pos.x - tc.x, Pt.pos.y - tc.y), "to_rot": Pt.rot.z,
			"to_sc": Vector2(Pt.sc.x, Pt.sc.y),
		})
	if mummy_fx != null:
		mummy_fx.frozen = paused or choosing_upgrade or game_over or spells.ankh_phase != ""
		mummy_fx.set_throws(_frame_throws)


## The automatic swap fires: the wraps snap and their scraps fly off.
func _on_mummy_moved(from: Vector2i, to: Vector2i) -> void:
	if mummy_fx != null:
		var mb = board.grid[to.y][to.x]
		mummy_fx.release_at(_cell_xy(from), _cell_xy(to), mb != null and bool(mb.get("fire", false)))


## Negative sand block: a player swap wore the filter — a puff of sand falls off the block and the wear step
## reaches the shader on the next pose.
func _on_sand_worn(cell: Vector2i, moves: int) -> void:
	var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
	var at := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE + 0.25)
	_sand_burst(at, 7 + moves * 3, 0.85)
	_sfx("sand_wear", 1.0, -3.0)   # option B "Ampulheta" wear (creator's pick, 2026-12-19)
	Settings.haptic(6 + moves * 3, 0.2)


## Negative sand block crumbled (third swap, a falling block crushed it, or a power hit it): sand bursts off the
## cell and the piece's break plays the sand dissolve instead of stone chunks.
func _on_sand_crumbled(cells: Array, _reason: String) -> void:
	for cell in cells:
		sand_break_cells[cell] = frame + 4
		var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
		var at := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE)
		_sand_burst(at, 18, 1.1)
		_shake(0.12)
		_sfx("sand_crumble", 1.0, -1.0, 0.12)   # option B "Ampulheta" crumble (creator's pick, 2026-12-19); blocks that break together share it


func _sand_grain(at: Vector3, v: Vector3, life: float, s: float) -> void:
	if sand_grains.size() >= MAX_SAND_GRAINS:
		return
	var c := Color(0.86, 0.56, 0.28) if randf() < 0.6 else Color(0.62, 0.36, 0.16)
	sand_grains.append({"p": at, "v": v, "life": life, "max": life, "s": s, "c": c})


func _sand_burst(at: Vector3, n: int, power := 1.0) -> void:
	for i in n:
		var a := randf() * TAU
		var d := Vector3(cos(a), sin(a) * 0.7 + 0.45, randf_range(0.25, 0.9))
		_sand_grain(at + Vector3(randf_range(-0.25, 0.25), randf_range(-0.25, 0.25), 0.2),
			d * randf_range(0.8, 2.2) * power, randf_range(0.5, 0.95), randf_range(0.04, 0.085))


# ---------------- Negative seal block: particles, tap and break feedback ----------------

## Negative seal block colour options (visual options page bloco-selo-opcoes-2026-12-19): A argila terracota,
## B barro escuro, C pedra cinza. Card tint, banner slab tint, particle palette [clay, dark clay, stone].
const SEAL_CARD_COLS := [Color("b26a3c"), Color("6e4a30"), Color("8a8a86")]
const SEAL_BANNER_COLS := [Color(0.74, 0.46, 0.26), Color(0.44, 0.30, 0.19), Color(0.56, 0.55, 0.53)]
const SEAL_PART_COLS := [
	[Color(0.76, 0.46, 0.24), Color(0.48, 0.28, 0.15), Color(0.58, 0.56, 0.52)],
	[Color(0.50, 0.34, 0.21), Color(0.33, 0.22, 0.13), Color(0.50, 0.48, 0.45)],
	[Color(0.62, 0.60, 0.56), Color(0.42, 0.41, 0.38), Color(0.76, 0.74, 0.69)]]
const MAX_SEAL_CHIPS := 260


func _seal_chip(at: Vector3, v: Vector3, life: float, s: float, c: Color) -> void:
	if seal_chips.size() >= MAX_SEAL_CHIPS:
		return
	seal_chips.append({"p": at, "v": v, "life": life, "max": life, "s": s, "c": c})


## A burst of solid clay / stone crumbs flying off the seal block face (`power` scales the spread, `n` the count).
func _seal_burst(at: Vector3, n: int, power := 1.0) -> void:
	var cols: Array = SEAL_PART_COLS[seal_opt_color]
	for i in n:
		var a := randf() * TAU
		var d := Vector3(cos(a), sin(a) * 0.7 + 0.35, randf_range(0.3, 1.0))
		var c: Color = cols[0] if randf() < 0.55 else (cols[1] if randf() < 0.6 else cols[2])
		_seal_chip(at + Vector3(randf_range(-0.26, 0.26), randf_range(-0.26, 0.26), 0.24),
			d * randf_range(0.7, 2.0) * power, randf_range(0.45, 0.9), randf_range(0.07, 0.14), c)


## A tap on the seal block: clay grit jumps off the face, the block knocks and the hits are counted by the shader.
func _on_seal_hit(cell: Vector2i, hits: int, broken: bool) -> void:
	var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
	var at := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE + 0.28)
	_seal_burst(at, 5 + hits * 2, 0.7 + 0.12 * hits)
	Settings.haptic(7 + hits * 2, 0.18 + 0.04 * hits)
	if board.chisel_active_for("seal") and tap_fx != null:
		tap_fx.chisel_strike(at + Vector3(0, 0, 0.08), "seal")
		_sfx("chisel_hit_%d" % tap_fx.next_var(), 1.0, -5.0)
	if broken:
		_shake(0.26)
	else:
		_shake(0.035 + 0.012 * hits)
		# Creator's pick 2026-12-20 (option A "Barro Seco"): each tap cracks the block, rising 3% per hit.
		_sfx("seal_tap", 1.0 + 0.03 * float(hits - 1), -3.0)


## The sixth tap broke the seal block: it leaves the board, the 3 stone pieces burst into grey chunks and a cloud of
## clay and stone crumbs falls from the cell.
func _on_seal_broken(cells: Array, _reason: String) -> void:
	if _reason == "tap":
		# Creator's pick 2026-12-20 (option A "Barro Seco"): the sixth tap breaks the seal block.
		_sfx("seal_break", 1.0, -1.0)
	for cell in cells:
		var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
		var at := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE + 0.2)
		_seal_burst(at, 26, 1.25)


# ---------------- Special ink block: pigments, charge, shots, painting ----------------

## The 12 pigments of the ink block (same palette as the shader and the approved Blender prototype).
const INK_PIG_COLS := [Color("a8160f"), Color("2a40a8"), Color("169c4a"), Color("d49a1c"), Color("2aa6b0"), Color("e66a14"),
	Color("7a2a90"), Color("f0ecdf"), Color("d03a6e"), Color("e8b814"), Color("8a4a24"), Color("2a2a30")]
## Card / banner tint options (provisional until the creator picks): A magenta pigment, B Egyptian blue, C indigo charcoal.
const INK_CARD_COLS := [Color("a23a6b"), Color("2f8a94"), Color("3b3f66")]


func _ink_charge_amount() -> float:
	if ink_charge_left <= 0.0:
		return 0.0
	return clampf(1.0 - ink_charge_left / Board.INK_CHARGE, 0.0, 1.0)


func _ink_cell_pos(cell: Vector2i, dz := 0.3) -> Vector3:
	var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
	return Vector3(p2.x / PX, -p2.y / PX, Z_PIECE + dz)


func _ink_burst(at: Vector3, n: int, power := 1.0) -> void:
	for i in n:
		var a := randf() * TAU
		var d := Vector3(cos(a), sin(a) * 0.7 + 0.35, randf_range(0.3, 1.0))
		_seal_chip(at + Vector3(randf_range(-0.26, 0.26), randf_range(-0.26, 0.26), 0.24),
			d * randf_range(0.7, 2.0) * power, randf_range(0.45, 0.9), randf_range(0.07, 0.14), INK_PIG_COLS[randi() % INK_PIG_COLS.size()])


## The ink blocks start charging 0.4 s before the pulse: the faces glow and drops fly out toward every neighbour that
## will be painted (lateral ones arrive at the pulse, diagonal ones a beat later), as in the approved video.
func _on_ink_charging(origins: Array) -> void:
	ink_charge_left = Board.INK_CHARGE
	_sfx("ink_charge", 1.0, -5.0)
	for o in origins:
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var q: Vector2i = o + Vector2i(dx, dy)
				if not board._ink_paintable(q):
					continue
				var diag: bool = dx != 0 and dy != 0
				ink_shots.append({"from": _ink_cell_pos(o, 0.36), "to": _ink_cell_pos(q, 0.36), "delay": 0.20,
					"dur": 0.20 + (Board.INK_DIAG_DELAY if diag else 0.0), "t": 0.0,
					"c": INK_PIG_COLS[randi() % INK_PIG_COLS.size()]})


func _on_ink_fired(_origins: Array, _lateral: Array, _diagonal: Array) -> void:
	ink_recoil = 1.0
	ink_charge_left = 0.0
	_sfx("ink_paint", randf_range(0.97, 1.03), -2.0)
	_shake(0.07)
	Settings.haptic(12, 0.25)


## A neighbour was painted: a pigment splash bursts off it (the block itself changed symbol in the board).
func _on_ink_painted(cell: Vector2i, _from_t: int, _from_sp: String, _to_t: int) -> void:
	_ink_burst(_ink_cell_pos(cell, 0.28), 9, 0.8)


## An ink block left the board (match or power): a cloud of the 12 pigments falls from its cell.
func _on_ink_cleared(cells: Array, _reason: String) -> void:
	_sfx("ink_clear", randf_range(0.97, 1.03), -2.0)
	for cell in cells:
		_ink_burst(_ink_cell_pos(cell, 0.2), 30, 1.2)


# ---------------- Negative metal block: crush, landing, destruction ----------------

const METAL_COL := Color("6b7684")   # card, banner and Ankh badge colour


## Sound of the metal block: kit B "Prensa de Ferro" (creator's pick, 2026-12-21), parts "wave" and "crush".
func _metal_sfx(part: String, pitch := 1.0, db := 0.0, gap := 0.0) -> void:
	_sfx("metal_" + part, pitch, db, gap)


## The block under a falling metal block is crushed: its piece goes to metal_fx, which presses it under the metal.
func _on_metal_crushed(cell: Vector2i, victim: Dictionary) -> void:
	var metal = board.grid[cell.y][cell.x]
	metal_fx.expect(cell, victim, metal if metal != null and metal.sp == "metal" else null)
	if cell in hint_cells:
		hint_cells.clear()   # the hinted block is gone: look for another pair
	_shake(0.26)
	Settings.haptic(26, 0.55)
	_metal_sfx("crush", randf_range(0.97, 1.03), 0.0, 0.08)


func _on_metal_landed(cell: Vector2i, crushed: bool) -> void:
	var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
	metal_fx.impact_lines(Vector3(p2.x / PX, -p2.y / PX, Z_PIECE))
	if not crushed:
		_shake(0.16)
		Settings.haptic(16, 0.35)


## A metal block left the board (match or power): steel splinters and cold sparks over its breaking stone.
func _on_metal_cleared(cells: Array, _reason: String) -> void:
	for cell in cells:
		var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
		metal_fx.shatter(Vector3(p2.x / PX, -p2.y / PX, Z_PIECE))


# ---------------- Special chameleon block: change, tap, end ----------------

func _on_chameleon_changed(cell: Vector2i, from_t: int, to_t: int, made: int) -> void:
	chameleon_fx.change(cell, from_t, to_t, made, false)
	_sfx("chameleon_change", 1.0 + 0.06 * float(made - 1), -2.0)   # a little higher with each change
	Settings.haptic(10 + 3 * made, 0.25)


func _on_chameleon_tapped(cell: Vector2i, from_t: int, to_t: int) -> void:
	chameleon_fx.change(cell, from_t, to_t, 0, true)
	hint_cells.clear()   # the hinted pair may be gone
	_sfx("chameleon_tap", randf_range(0.98, 1.03), -2.0)
	Settings.haptic(14, 0.3)
	Save.stat_add("blocks_chameleon")


## A chameleon left the board (4th match or power): its last scales open in a fan.
func _on_chameleon_cleared(cells: Array, _reason: String) -> void:
	_sfx("chameleon_end", randf_range(0.98, 1.03), -2.0)
	for cell in cells:
		chameleon_fx.fan(cell, _piece_symbol(cell))


## Symbol of the piece that was standing on `cell` (the block itself is already off the grid).
func _piece_symbol(cell: Vector2i) -> int:
	for uid in pieces:
		if pieces[uid].get("cell") == cell and String(pieces[uid].key).begins_with("chameleon_"):
			return int(pieces[uid].t)
	return 2


func _update_ink_shots(delta: float) -> void:
	if ink_charge_left > 0.0:
		ink_charge_left = maxf(0.0, ink_charge_left - delta)
	var i := 0
	while i < ink_shots.size():
		var sh = ink_shots[i]
		sh.t = float(sh.t) + delta
		var k: float = (float(sh.t) - float(sh.delay)) / maxf(0.01, float(sh.dur))
		if k >= 1.0:
			ink_shots.remove_at(i)
			continue
		if k > 0.0:
			var at: Vector3 = (sh.from as Vector3).lerp(sh.to, k * k * (3.0 - 2.0 * k)) + Vector3(0.0, 0.12 * sin(k * PI), 0.0)
			_seal_chip(at, Vector3.ZERO, 0.12, 0.17, sh.c)
		i += 1


## True while at least one negative seal block is on the board: every spell is sealed (blocked) and the spell cards
## carry the seal overlay.
func seal_blocking() -> bool:
	return board != null and board.seal_count() > 0


func _sync_pieces(delta: float) -> void:
	frame += 1
	_scan_mummy_throws()
	var dl_active := spells.divine_light_left > 0.0
	var dl_gilded := spells.is_divine_gilded()
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = board.grid[r][c]
			if b == null:
				continue
			var P = pieces.get(b.uid)
			if P == null:
				P = {"mi": _take_piece(), "key": "", "state": -1, "phase": randf() * TAU, "land": 0.0, "land_amp": 1.0,
					"fall_time": 0.0, "bump": 0.0, "born_total": 0.3, "clear_t": 0.0, "clear_total": 0.0,
					"born": 0.0 if intro_active else 0.3, "t": int(b.t), "pos": Vector3.ZERO,
					"twinkle": randf_range(0.15, 0.7)}
				pieces[b.uid] = P
			P.seen = frame
			_pose_piece(P, b, r, c, delta, dl_active and matchable_set.has(Vector2i(c, r)), dl_gilded)
	_collect_throws()
	if not new_clears.is_empty():
		if spells.divine_light_left > 0.0 and spell_fx != null:
			_apply_plan(spell_fx.divine_match(new_clears, spells.is_divine_gilded()))
		if set_fx != null:
			set_fx.drum.matched(new_clears.filter(func(c): return not set_fx.barrel.is_drum(c)))   # a drum block goes its own way
		new_clears.clear()
	for uid in pieces.keys():
		var P = pieces[uid]
		if P.seen != frame:
			_piece_gone(P, int(uid))
			pieces.erase(uid)
	var rise: float = board.rise_offset / Board.CELL
	for c in Board.COLS:
		var mi: MeshInstance3D = next_mis[c]
		var t: int = board.next_row[c]
		var nk: String = NAMES[clampi(t, 0, NAMES.size() - 1)]
		if c == board.next_coin_col:
			nk = "coin_" + nk   # the coin comes up from below: visible in the incoming row before it enters
			_coin_glint(mi, c * 1.7)
		else:
			_ip(mi, "shine", 0.0)
		_ip(mi, "wild", 1.0 if board.next_specials.get(c, "") == "wild" else 0.0)
		var shop_nk: String = shop.blocks.next_key(c, nk)
		if shop_nk != "":
			nk = shop_nk   # so do the blocks of the shop cards
		mi.material_override = mats[nk]
		mi.mesh = meshes[nk]
		var p2 := Vector2(c * Board.CELL + 40.0, Board.ROWS * Board.CELL - board.rise_offset + 40.0)
		var mi_pos := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE)
		var mi_scale := PIECE_SCALE * 0.96
		var mi_dim := lerpf(0.9, 0.45, rise)
		if sand_option == 1 and sand_ref_mode == 1:
			# reference A: incoming row in front of the dune, same screen position and apparent size. The camera
			# is an off-axis frustum (frustum_offset), so the screen-center world Y depends on depth.
			var vis := get_viewport().get_visible_rect().size
			var cy0 := -((vis.y * 0.5) - BOARD_POS.y - layout_y) / PX
			var d0 := CAM_D + Z_MAP - Z_PIECE
			var d1 := CAM_D + Z_MAP - SAND_REF_Z
			var k := d1 / d0
			var yc0 := EYE_Y + (cy0 - EYE_Y) * (d0 / CAM_D)
			var yc1 := EYE_Y + (cy0 - EYE_Y) * (d1 / CAM_D)
			mi_pos = Vector3(3.0 + (mi_pos.x - 3.0) * k, yc1 + (mi_pos.y - yc0) * k, SAND_REF_Z)
			mi_scale = PIECE_SCALE * 0.96 * k
			mi_dim = 0.05
		elif sand_option == 1 and sand_ref_mode == 2:
			# reference B: ghost/silhouette through the translucent dune (same depth, full brightness)
			mi_dim = 0.0
		mi.position = mi_pos
		mi.scale = Vector3.ONE * mi_scale
		mi.rotation = Vector3.ZERO
		_ip(mi, "dim", mi_dim)
		if c == board.next_coin_col and coin_fx != null and randf() < delta * 2.6:
			coin_fx.coin_twinkle(mi.position + Vector3(randf_range(-0.26, 0.26), randf_range(-0.26, 0.26), 0.38), false)


## Coin block: a glint sweeps the struck gold every ~1.7 s (shader `shine` = band position, 0 = off).
func _coin_glint(mi: GeometryInstance3D, phase_off: float) -> void:
	var k := fmod(time + phase_off * 0.37, 1.7) / 0.5
	_ip(mi, "shine", k + 0.001 if k < 1.0 else 0.0)


func _pose_piece(P: Dictionary, b, r: int, c: int, delta: float, is_divine_lit: bool, dl_gilded: bool) -> void:
	var mi: MeshInstance3D = P.mi
	P.cell = Vector2i(c, r)
	if not ankh_fx.is_empty() and int(ankh_fx.get("uid", -1)) == int(b.uid):
		if _pose_ankh_fx(P, b, r, c, delta):
			return
	if modifiers != null and modifiers.fx.pose_turn(P, b, r, c, delta):
		return
	var key := _mat_key(b)
	if key != P.key:
		if P.key == "scale":
			_shatter(P.pos, Color("a3122a"), 8)
			_sfx("shatter", 0.6, -4.0)
			_shake(0.12)
			P.freed = 0.12
		mi.material_override = mats[key]
		mi.mesh = meshes[key]
		P.key = key
		P.sp = null
	if P.get("sp") != b.sp:   # a new piece, or one that changed its kind
		P.sp = b.sp
		CodexData.note_block(b)   # met: its page opens in the Codex
	_ip(mi, "gilded", 1.0 if (b.sp == "gold" or (is_divine_lit and dl_gilded)) else 0.0)
	_ip(mi, "wild", 1.0 if (b.sp == "wild" and int(b.get("walk", 0)) != 2) else 0.0)
	var wrap_to := int(b.get("wrap_to", 0))
	var is_radial: bool = (b.sp == "scale" or b.sp == "mummy") and int(b.get("hits", 0)) > 0
	if b.sp == "scale" or b.sp == "mummy":
		var want_mesh: Mesh = meshes["mummy_radial" if b.sp == "mummy" else "scale_radial"] if (is_radial and meshes.has("scale_radial")) else meshes[key]
		if mi.mesh != want_mesh:
			mi.mesh = want_mesh
	if wrap_to != 0:
		_ip(mi, "wrap_anim", _wrap_anim_val(clampf(1.0 - float(b.get("wrap_t", 0.0)) / Board.WRAP_TIME, 0.0, 1.0)))
		_ip(mi, "wrap_white", float(maxi(0, wrap_to - 1)))   # 0 own colour, 1 pale (white mummy), 2 crimson (red mummy)
	elif b.sp == "seal":
		# negative seal block: wrap_anim = -1 selects the seal branch of stone_common; wrap_white = hits / SEAL_HITS
		_ip(mi, "wrap_anim", -1.0)
		_ip(mi, "wrap_white", clampf(float(int(b.get("hits", 0))) / float(board.seal_hits), 0.0, 1.0))
	elif b.sp == "ink":
		# special ink block: wrap_anim = -2 selects the ink branch; wrap_white = charge 0..1 before the 8 s pulse
		_ip(mi, "wrap_anim", -2.0)
		_ip(mi, "wrap_white", _ink_charge_amount())
	elif float(b.scorch) > 0.0:
		# boss curse: wrap_anim = -3 selects the burning branch; wrap_white = 0..1 of the 2 s before it becomes metal
		_ip(mi, "wrap_anim", -3.0)
		_ip(mi, "wrap_white", 1.0 - float(b.scorch) / Board.SCORCH_TIME)
	elif is_radial:
		# Option C radial fracture: wrap_anim = -4, wrap_white = hits / max_hits
		var rmax: int = board.rock_hits if b.sp == "scale" else board.mummy_hits
		_ip(mi, "wrap_anim", -4.0)
		_ip(mi, "wrap_white", clampf(float(int(b.get("hits", 0))) / float(maxi(1, rmax)), 0.0, 1.0))
	else:
		_ip(mi, "wrap_anim", 0.0)
		_ip(mi, "wrap_white", 0.0)
	# negative sand block: sand veil filter (creator's pick "Véu de Areia"), worn by each player swap
	var sand_wear := 0.0
	if b.sp == "sand":
		sand_wear = clampf(float(b.get("sand_moves", 0)) / float(Board.SAND_MOVES), 0.0, 1.0)
		_ip(mi, "sand_film", 1.0)
		_ip(mi, "sand_wear", sand_wear)
	elif is_radial:
		_ip(mi, "sand_film", 0.0)
		_ip(mi, "sand_wear", tap_fx.kick_val(int(b.uid)) if tap_fx != null else 0.0)
	else:
		_ip(mi, "sand_film", 0.0)
		_ip(mi, "sand_wear", 0.0)
	if b.sp == "gold":
		# gold special (creator 2026-12-20): a warm glint sweeps the gold leaf every ~2.4 s, staggered per piece
		var gk := fmod(time + float(P.get("phase", 0.0)) * 0.47, 2.4) / 0.52
		_ip(mi, "shine", gk + 0.001 if gk < 1.0 else 0.0)
	elif b.sp == "metal":
		# negative metal block: a cold white glint sweeps the steel every ~3 s, staggered per piece
		var mk := fmod(time + float(P.get("phase", 0.0)) * 0.53, 3.0) / 0.50
		_ip(mi, "shine", mk + 0.001 if mk < 1.0 else 0.0)
	elif not _is_coin(b):
		_ip(mi, "shine", 0.0)
	var p2: Vector2 = board.visual_pos(r, c, b) + Vector2(40, 40)
	var pos := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE)
	var rot := Vector3.ZERO
	var sc := Vector3.ONE * PIECE_SCALE
	var glow := 0.0   # glyph/eye light (declared here so the walk-step prototype pose can flare it)
	var t: float = time + P.phase
	if b.sp == "sand" and randf() < delta * (5.0 + 4.0 * sand_wear + (10.0 if b.s == Board.S.SWAP else 0.0)):
		# negative sand block: grains keep trickling off the face; faster while worn and while being swapped
		var sgp := pos + Vector3(randf_range(-0.34, 0.34), randf_range(-0.34, 0.34), 0.30 + randf_range(0.0, 0.22))
		_sand_grain(sgp, Vector3(randf_range(-0.28, 0.28), randf_range(-0.95, -0.35), randf_range(0.05, 0.32)),
			randf_range(0.45, 0.85), randf_range(0.04, 0.085))
	elif b.sp == "seal" and randf() < delta * (0.7 + 1.9 * float(int(b.get("hits", 0)))):
		# negative seal block: clay/stone crumbs trickle from the cracked face, more with every tap
		var scp := pos + Vector3(randf_range(-0.30, 0.30), randf_range(-0.36, 0.18), 0.30 + randf_range(0.0, 0.08))
		var scols: Array = SEAL_PART_COLS[seal_opt_color]
		var scc: Color = scols[1] if randf() < 0.62 else (scols[0] if randf() < 0.55 else scols[2])
		_seal_chip(scp, Vector3(randf_range(-0.22, 0.22), randf_range(-0.85, -0.35), randf_range(0.04, 0.22)),
			randf_range(0.45, 0.8), randf_range(0.055, 0.10), scc)
	elif b.sp == "ink" and randf() < delta * (1.6 + 5.0 * _ink_charge_amount()):
		# special ink block: wet pigment drops run off the lower face (12 pigments, random colour)
		var icp := pos + Vector3(randf_range(-0.30, 0.30), randf_range(-0.34, -0.10), 0.30 + randf_range(0.0, 0.08))
		_seal_chip(icp, Vector3(randf_range(-0.10, 0.10), randf_range(-0.55, -0.20), randf_range(0.02, 0.12)),
			randf_range(0.5, 0.9), randf_range(0.05, 0.10), INK_PIG_COLS[randi() % INK_PIG_COLS.size()])
	elif b.sp == "radiant" and randf() < delta * 5.0:
		var col_r: Color = _sym_color(int(b.t))
		_spark(P.pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.35, 0.35), 0.25), col_r.lightened(0.35),
			Vector3(0, randf_range(0.4, 0.9), 0.2), 0.45, 0.15)
	elif b.sp == "gold":
		# gold special (creator 2026-12-20): twinkling star glints on the gold leaf + small gold sparkles drifting up
		P.twinkle = float(P.get("twinkle", 0.3)) - delta
		if P.twinkle <= 0.0 and coin_fx != null:
			P.twinkle = 0.62 + randf_range(-0.14, 0.32)
			var goff := Vector3(randf_range(-0.26, 0.26), randf_range(-0.24, 0.26), 0.40)
			coin_fx.coin_twinkle(pos + goff, false)
		if randf() < delta * 3.2:
			_spark(pos + Vector3(randf_range(-0.34, 0.34), randf_range(-0.30, 0.30), 0.38 + randf_range(0.0, 0.14)),
				Color(1.0, 0.86, 0.46) * 1.3, Vector3(randf_range(-0.16, 0.16), randf_range(0.22, 0.55), randf_range(0.05, 0.22)),
				randf_range(0.5, 0.9), randf_range(0.09, 0.15), 0.45)
	elif b.sp == "metal":
		# negative metal block (creator 2026-12-21: "brilho"): cold star glints on the frame + a few silver specks
		P.twinkle = float(P.get("twinkle", 0.4)) - delta
		if P.twinkle <= 0.0 and b.s != Board.S.FALL:   # a glint stays where it is lit: none while the block falls
			P.twinkle = 0.85 + randf_range(-0.2, 0.45)
			var on_side := randf() < 0.5
			var edge := 0.43 * (1.0 if randf() < 0.5 else -1.0)
			var along := randf_range(-0.40, 0.40)
			metal_fx.glint(pos + Vector3(edge if on_side else along, along if on_side else edge, 0.42))
		if b.s != Board.S.FALL and randf() < delta * 2.0:
			_spark(pos + Vector3(randf_range(-0.40, 0.40), randf_range(-0.40, 0.40), 0.38), Color(0.74, 0.86, 1.0) * 1.2,
				Vector3(randf_range(-0.12, 0.12), randf_range(0.10, 0.32), randf_range(0.05, 0.2)), randf_range(0.35, 0.6), randf_range(0.07, 0.12), 0.3)
		if b.s == Board.S.FALL and b.fy < 0.0:
			metal_fx.falling(int(b.uid), pos, delta, bool(b.get("metal_spent", false)))
	elif is_divine_lit and randf() < delta * 2.2:   # divine_motes: the lit stones breathe gold upward
		_spark(P.pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.2, 0.3), 0.3), Color(1.0, 0.78, 0.32),
			Vector3(randf_range(-0.15, 0.15), randf_range(0.7, 1.5), 0.2), randf_range(0.5, 0.9), 0.13)
	elif wrap_to != 0 and mummy_fx_style == 0 and randf() < delta * 12.0:   # bandaging (base v3): linen flecks lift off
		var wcol: Color = Color(0.96, 0.93, 0.86) if wrap_to == 2 else _sym_color(int(b.t)).lightened(0.35)
		_spark(P.pos + Vector3(randf_range(-0.36, 0.36), randf_range(-0.36, 0.36), 0.3), wcol,
			Vector3(randf_range(-0.3, 0.3), randf_range(0.5, 1.1), 0.15), 0.42, 0.13)
	elif bool(b.get("burn", false)) and randf() < delta * 3.2:   # Duat Flames: blue embers lift off the burned block
		_spark(P.pos + Vector3(randf_range(-0.34, 0.34), randf_range(-0.34, 0.34), 0.3), Color(0.22, 0.5, 1.0),
			Vector3(randf_range(-0.12, 0.12), randf_range(0.35, 0.85), 0.12), 0.5, 0.14)
	elif _is_coin(b):
		if b.s == Board.S.CLEAR:
			_ip(mi, "shine", fmod(time * 2.6, 1.0) + 0.001)
		else:
			_coin_glint(mi, P.phase)
		# the coin itself twinkles: a star glint on the struck gold every ~0.7 s idle, faster while clearing
		P.twinkle = float(P.get("twinkle", 0.3)) - delta
		if P.twinkle <= 0.0 and coin_fx != null:
			P.twinkle = (0.26 + randf_range(-0.05, 0.08)) if b.s == Board.S.CLEAR else (0.70 + randf_range(-0.12, 0.26))
			var off := Vector3(randf_range(-0.28, 0.28), randf_range(-0.26, 0.28), 0.38)
			coin_fx.coin_twinkle(pos + off, b.s == Board.S.CLEAR)
		if randf() < delta * (4.0 if b.s == Board.S.CLEAR else 2.6):
			_spark(pos + Vector3(randf_range(-0.36, 0.36), randf_range(-0.36, 0.36), 0.40), Color(1.0, 0.86, 0.45) * 1.4,
				Vector3(randf_range(-0.1, 0.1), randf_range(0.15, 0.45), 0.1), randf_range(0.4, 0.7), randf_range(0.11, 0.17))
	elif b.sp in Board.SHOP_SPS and b.s == Board.S.IDLE:
		shop.blocks.idle(b, pos, delta)
	elif b.sp == "light_burst" and randf() < delta * 6.0:
		_spark(P.pos + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), 0.3), Color(1.0, 0.92, 0.55),
			Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), 0.4), 0.4, 0.2)
	# floating idle wobble of every stone: skipped for the prototype walking mummies (they stay perfectly still
	# outside the match stop - creator 2026-12-20: "eles só se movem durante o meio tempo de um match")
	if not (int(b.get("walk", 0)) != 0 and mummy_fx_style >= 1):
		rot.x = sin(t * 0.9) * 0.035
		rot.y = cos(t * 1.15) * 0.045
	P.born = maxf(0.0, P.born - delta)
	var state: int = b.s
	if state != P.state:
		if state == Board.S.SWAP:
			if board.move_pending():
				last_move = time - stall_time   # only the player's swap: a mummy moving by itself never delays the hint
			hint_cells.clear()
		if state == Board.S.SWAP and (b.sx0 < 0.0 or b.sy0 < 0.0) and (sobek_fx == null or not sobek_fx.rolls(int(b.uid))):
			_sfx("swap", randf_range(0.95, 1.08), -4.0, 0.03)
		if P.state == Board.S.SWAP and state == Board.S.IDLE:
			P.settle = 0.2
		if P.state == Board.S.FALL and state == Board.S.IDLE:
			# landing weight grows with the time spent falling; the stone below takes a small compression
			var ft: float = float(P.get("fall_time", 0.0))
			P.land_amp = clampf(0.8 + ft * 2.5, 0.8, 1.85) if b.sp != "metal" else 1.85
			P.land = 0.28
			P.fall_time = 0.0
			_dust(P.pos, P.land_amp)
			_sfx("land", randf_range(0.88, 1.08), -8.0, 0.06)
			if r + 1 < Board.ROWS:
				var under = board.grid[r + 1][c]
				if under != null and under.s == Board.S.IDLE and pieces.has(under.uid):
					pieces[under.uid]["bump"] = minf(1.0, float(pieces[under.uid].get("bump", 0.0)) + 0.55 * P.land_amp)
		if state == Board.S.CLEAR:
			P.clear_t = 0.0
			P.clear_total = b.timer
			if not break_plan.has(Vector2i(c, r)):
				new_clears.append(Vector2i(c, r))
		P.state = state
	if state == Board.S.SWAP:
		if int(b.get("walk", 0)) != 0 and mummy_fx_style >= 1:
			# Wandering Mummy walk prototypes (--mummy-fx=1|2|3): the mummy's own step instead of the generic spin-hop
			var wk := 1.0 - clampf(float(b.timer) / maxf(0.001, float(b.get("sw_dur", Board.SWAP_TIME))), 0.0, 1.0)
			var wdx := -signf(b.sx0) if b.sx0 != 0.0 else 0.0      # world travel direction of the step
			var wdy := signf(b.sy0) if b.sy0 != 0.0 else 0.0
			var arc := sin(PI * wk)
			if mummy_fx_style == 1:
				# "Casulo do Duat": heavy lurching shamble - leans into the step, low arc, lands with a squash
				var lean := arc * (0.35 + 0.65 * wk)
				pos.z += 0.30 * arc
				rot.z += -wdx * 0.24 * lean
				rot.x += wdy * 0.20 * lean
				rot.y += wdx * 0.10 * sin(wk * TAU)
				sc.x *= 1.0 + 0.042 * arc
				sc.y *= 1.0 - 0.038 * arc
				pos.y -= 0.032 * arc
				var ld := sin(smoothstep(0.72, 1.0, wk) * PI)
				sc.x *= 1.0 + 0.10 * ld
				sc.y *= 1.0 - 0.085 * ld
				pos.y -= 0.020 * ld
			elif mummy_fx_style == 2:
				# "Vórtice de Linho": springy high hop - stretches tall, twists a quarter turn, squashes on landing
				pos.z += 0.54 * arc
				rot.y += (wdx if wdx != 0.0 else wdy) * 0.70 * arc
				rot.z += -wdx * 0.16 * arc
				sc.y *= 1.0 + 0.10 * arc
				sc.x *= 1.0 - 0.06 * arc
				var ld2 := sin(smoothstep(0.66, 1.0, wk) * PI)
				sc.x *= 1.0 + 0.11 * ld2
				sc.y *= 1.0 - 0.10 * ld2
				pos.y -= 0.020 * ld2
				glow = maxf(glow, 0.35 + 0.75 * arc)
			else:
				# "Marcha do Guardião": rises straight up, hangs, slams down with a heavy squash and a golden eye flare
				var up := smoothstep(0.0, 0.42, wk) * (1.0 - smoothstep(0.70, 1.0, wk))
				pos.z += 0.36 * up
				sc.y *= 1.0 + 0.07 * up
				sc.x *= 1.0 - 0.04 * up
				rot.z += -wdx * 0.05 * up
				var slam := sin(clampf((wk - 0.76) / 0.24, 0.0, 1.0) * PI)
				sc.x *= 1.0 + 0.13 * slam
				sc.y *= 1.0 - 0.11 * slam
				pos.y -= 0.022 * slam
				glow = maxf(glow, 0.30 + 1.15 * slam)
		else:
			var k: float = 1.0 - clampf(b.timer / Board.SWAP_TIME, 0.0, 1.0)
			var dir := signf(b.sx0) if b.sx0 != 0.0 else (signf(b.sy0) if b.sy0 != 0.0 else 1.0)
			pos.z += sin(k * PI) * 0.55
			rot.y += sin(k * PI) * 0.55 * -dir
			rot.z += sin(k * PI) * 0.12 * dir
	elif state == Board.S.FALL:
		P.fall_time = minf(0.6, float(P.get("fall_time", 0.0)) + delta)
		var stretch := clampf(float(P.fall_time) * 4.2, 0.0, 1.0) if b.sp != "metal" else 0.0   # steel does not stretch
		sc.y *= 1.0 + 0.14 * stretch
		sc.x *= 1.0 - 0.09 * stretch
	else:
		P.fall_time = 0.0
	if float(P.get("settle", 0.0)) > 0.0:
		P.settle = maxf(0.0, P.settle - delta)
		var k: float = P.settle / 0.2
		sc *= 1.0 + 0.1 * sin(k * PI) * k
		rot.z += sin((1.0 - k) * 18.0) * 0.12 * k
	if P.land > 0.0:
		# damped squash-and-stretch, scaled by the fall height
		P.land = maxf(0.0, P.land - delta)
		var u: float = 1.0 - P.land / 0.28
		var amp: float = float(P.get("land_amp", 1.0)) * (0.5 if Settings.reduce_motion() else 1.0)
		var wave: float = exp(-u * 5.8) * sin(u * PI * 2.4) * amp * (0.22 if b.sp == "metal" else 1.0)
		sc.x *= 1.0 + 0.19 * wave
		sc.y *= 1.0 - 0.16 * wave
		pos.y -= 0.045 * maxf(0.0, wave)
	if float(P.get("bump", 0.0)) > 0.0:
		P.bump = maxf(0.0, float(P.bump) - delta * 5.2)
		var bp: float = sin(float(P.bump) * PI) * (0.4 if Settings.reduce_motion() else 1.0)
		sc.x *= 1.0 + 0.08 * bp
		sc.y *= 1.0 - 0.07 * bp
		pos.y -= 0.025 * bp
	var hover := 0.0
	if board.drag_active and Vector2i(c, r) == board.drag_cell and state == Board.S.IDLE:
		hover = 1.0
		var lean: float = clampf((board.drag_px - (c * Board.CELL + 40.0)) / Board.CELL, -1.0, 1.0)
		pos.z += 0.38
		sc *= 1.1
		rot.y += lean * 0.5
		rot.z -= lean * 0.12
	if b.pop > 0.0 and not (int(b.get("walk", 0)) != 0 and mummy_fx_style >= 1 and state == Board.S.IDLE):
		# (prototype walking mummies: no squash "pop" when the bandaging ends - they are still until a match stop;
		# the pop of a match clear still plays, state is CLEAR then)
		var k: float = clampf(b.pop / Board.POP_TIME, 0.0, 1.0) * (0.45 if b.sp == "metal" and state != Board.S.CLEAR else 1.0)
		sc.x *= 1.0 + 0.24 * k * k
		sc.y *= 1.0 - 0.18 * k * k
	if b.sp == "scale":
		_ip(mi, "crack", 0.0)   # radial 3D fracture replaces the old pale-spot shader crack
	elif b.crack_t > 0.0:
		_ip(mi, "crack", clampf(1.0 - b.crack_t / Board.CRACK_TIME, 0.0, 1.0))
	else:
		_ip(mi, "crack", 0.0)   # a tapped rock that became another block leaves its cracks behind
	if b.sp == "mummy":
		# living wraps, tight inside the same square tile as every stone: slow breathing sway; warning half
		# (2-4 s) adds the restless shiver before the automatic orthogonal swap
		var alive := 0.5 + 0.5 * sin(time * 2.6 + P.phase)
		rot.z += sin(time * 2.1 + P.phase) * 0.014
		pos.x += sin(time * 2.3 + P.phase) * 0.008
		sc *= 1.0 + 0.009 * alive
		if board.mummy_shake(b):
			rot.z += sin(time * 30.0) * 0.08
			pos.x += sin(time * 47.0 + P.phase) * 0.03
			pos.y += cos(time * 39.0 + P.phase) * 0.015
		var tp: float = _throw_p.get(Vector2i(c, r), -1.0)
		if tp >= 0.0:
			# bandage throw: coil back (windup) -> lean and stretch toward the locked partner (lash) ->
			# lean back straining while the partner is bound (tug); returns to rest right at the swap
			var td: Vector2 = _throw_dir[Vector2i(c, r)]
			var wind := sin(PI * clampf(tp / 0.14, 0.0, 1.0))
			var lash := sin(PI * clampf((tp - 0.08) / 0.34, 0.0, 1.0))
			var tug := smoothstep(0.46, 0.92, tp) * (1.0 - smoothstep(0.93, 1.0, tp))
			var push := -0.050 * wind + 0.075 * lash - 0.055 * tug
			pos.x += td.x * push
			pos.y += td.y * push
			rot.z += (0.055 * lash + 0.030 * tug * sin(time * 46.0)) * td.x - 0.045 * lash * td.y
			sc *= 1.0 + 0.030 * lash - 0.016 * tug
	# Target of a bandage throw: jolts as each band lands on its face, then trembles, squeezed,
	# while the crossed wraps cinch (the wraps are drawn from this same pose, so they stay glued).
	var thp: float = _throw_to.get(Vector2i(c, r), -1.0)
	if thp >= 0.0:
		for land_p in [MummyBandFx.P_LAND_A, MummyBandFx.P_LAND_B]:
			var dt_h: float = thp - float(land_p)
			if dt_h >= 0.0 and dt_h < 0.30:
				var dk: float = exp(-dt_h * 10.5)
				sc.x *= 1.0 + 0.050 * dk * cos(dt_h * 26.0)
				sc.y *= 1.0 - 0.062 * dk * cos(dt_h * 26.0)
				rot.z += 0.095 * dk * sin(dt_h * 30.0)
				pos.y -= 0.018 * dk
		var bound := smoothstep(MummyBandFx.P_LAND_A, MummyBandFx.P_WRAP_A, thp) * (1.0 - smoothstep(0.93, 1.0, thp))
		if bound > 0.0:
			sc *= 1.0 - 0.040 * bound
			sc.x *= 1.0 + 0.012 * sin(time * 40.0) * bound
			rot.z += 0.020 * sin(time * 49.0) * bound
			pos.x += 0.006 * sin(time * 45.0) * bound
	if b.sp == "chameleon" or chameleon_fx.changing(int(b.uid)):
		var cp: Array = chameleon_fx.pose(P, b, delta)   # [offset, tilt, scale] of a block that is changing
		if not cp.is_empty():
			pos += cp[0]
			rot.z += cp[1]
			sc *= cp[2]
	if boss != null:
		var bp: Array = boss.fx.pose(P, b, delta)   # [offset, tilt, scale] of a cursed block
		pos += bp[0]
		rot.z += bp[1]
		sc *= bp[2]
	if shop.blocks.posing():
		var lp: Array = shop.blocks.pose(mi, b, r, c)   # Living Ink: [offset, tilt, glow]
		pos += lp[0]
		rot.z += lp[1]
		P.fx_glow = maxf(float(P.get("fx_glow", 0.0)), float(lp[2]) * 0.6)
	# Item 10: Single destruction effect! During S.CLEAR, stone stays solid and lights up (no shader dissolve before chunks).
	var flash := 0.0
	var heat := 0.0
	if b.sp == "radiant":
		glow = 0.75 + 0.25 * sin(time * 6.0 + P.phase)
	elif b.sp == "light_burst":
		glow = 1.35 + 0.45 * sin(time * 8.0 + P.phase)
	elif is_divine_lit:
		glow = 1.1 + 0.35 * sin(time * 7.0)
	if float(P.get("fx_glow", 0.0)) > 0.0:
		glow = maxf(glow, P.fx_glow * 1.6)
		P.fx_glow = maxf(0.0, P.fx_glow - delta * 0.7)
	if b.sp == "mummy":
		# ember eyes smoulder (fx.r mask) and flare restless in the warning half of the cycle
		glow = maxf(glow, (0.20 + 0.10 * sin(time * 3.1 + P.phase)) * (2.1 if board.mummy_shake(b) else 1.0))
	if wrap_to != 0:
		# bandaging: the block itself is being bound for 1.5 s (base v3 wobbles; --mummy-fx=1|2|3 have own motions)
		var wpr := clampf(1.0 - float(b.get("wrap_t", 0.0)) / Board.WRAP_TIME, 0.0, 1.0)
		var wsin := sin(wpr * PI)
		if mummy_fx_style == 0:
			rot.z += sin(time * 30.0 + P.phase) * 0.055 * wsin
			pos.x += sin(time * 37.0 + P.phase) * 0.02 * wsin
			rot.y += (wpr - 0.5) * 0.55 * wsin
			sc *= 1.0 + 0.06 * wsin
		elif mummy_fx_style == 1:
			# Casulo do Duat: the stone is wound like a cocoon - turns as the helix climbs and tightens toward the end
			rot.y += sin(wpr * PI * 2.5) * 0.42 * wsin
			rot.z += (wpr - 0.5) * 0.30 * wsin + sin(time * 9.0 + P.phase) * 0.03 * wsin
			pos.y += 0.02 * wsin
			var tight := wpr * wpr
			sc.x *= 1.0 - 0.075 * tight * (1.0 - 0.4 * wsin)
			sc.y *= 1.0 - 0.055 * tight * (1.0 - 0.4 * wsin)
		elif mummy_fx_style == 2:
			# Vórtice de Linho: rapid shiver while the crossed bands whip down from the top; pulled tall (shiver ends at 0)
			rot.y += sin(time * 37.0 + P.phase) * 0.075 * (1.0 - wpr) * (1.0 - 0.5 * wpr)
			rot.z += sin(time * 29.0 + P.phase) * 0.045 * (1.0 - wpr)
			pos.x += sin(time * 41.0 + P.phase) * 0.022 * (1.0 - wpr)
			sc.y *= 1.0 + 0.11 * wpr + 0.02 * wsin
			sc.x *= 1.0 - 0.06 * wpr
		else:
			# Marcha do Guardião: four ritual pulses - each pass squeezes the stone and the rune flares under the linen
			var pw := sin(wpr * TAU * 4.0 - 0.6)
			rot.z += sin(time * 16.0 + P.phase) * 0.018 * wsin
			sc.x *= 1.0 + 0.085 * pw * wsin
			sc.y *= 1.0 - 0.070 * pw * wsin
			pos.y -= 0.018 * maxf(0.0, pw) * wsin
			glow = maxf(glow, 0.55 * wsin * maxf(0.0, pw))
	if int(b.get("walk", 0)) != 0:
		# Walking mummies ONLY move during the rise stop of the player's match (board.rise_pause > 0): at rest they
		# are perfectly still (creator 2026-12-20: "eles só se movem durante o meio tempo de um match").
		if board.walk_active():
			if mummy_fx_style == 0:
				# base v3: gentle sway while the rise is stopped
				rot.z += sin(time * 3.4 + P.phase) * 0.05
				pos.x += sin(time * 4.2 + P.phase) * 0.02
				sc *= 1.0 + 0.012 * sin(time * 5.0 + P.phase)
			elif mummy_fx_style == 1:
				# Casulo do Duat: tired heavy rocking between steps
				var sw := sin(time * 2.3 + P.phase)
				rot.z += sw * 0.085
				rot.x += sin(time * 1.7 + P.phase * 1.3) * 0.04
				pos.x += sw * 0.028
				sc *= 1.0 + 0.014 * sin(time * 2.3 + P.phase + 0.7)
				glow = maxf(glow, 0.28 + 0.14 * sin(time * 2.8 + P.phase))
			elif mummy_fx_style == 2:
				# Vórtice de Linho: light bobbing on its feet between hops
				var bob := absf(sin(time * 6.2 + P.phase))
				rot.z += sin(time * 6.2 + P.phase) * 0.042
				rot.y += sin(time * 3.1 + P.phase) * 0.05
				pos.z += 0.022 * bob
				sc.y *= 1.0 + 0.018 * (bob - 0.5)
				glow = maxf(glow, 0.42 + 0.30 * bob)
			else:
				# Marcha do Guardião (default): stately sway between the heavy stomps (only during the match stop)
				rot.z += sin(time * 1.7 + P.phase) * 0.028
				sc.y *= 1.0 + 0.010 * sin(time * 1.7 + P.phase)
	if state == Board.S.CLEAR:
		P.clear_t += delta
		var ct: float = P.clear_t
		if break_plan.has(Vector2i(c, r)):
			# a spell's stone: stays put and only warms while the light travels to it (the FX is the hit)
			heat = clampf(ct / 0.12, 0.0, 1.0) * 0.8
		elif ct < 0.06:
			flash = 1.0 * Settings.flash_scale()
			sc *= 1.0 + 0.26 * (ct / 0.06)
		else:
			heat = 0.65 + 0.35 * sin(ct * 38.0)
			hover = 0.35
			sc *= 1.24 - 0.12 * minf(1.0, (ct - 0.06) / 0.12)
			pos.x += sin(ct * 90.0) * 0.015
			rot.z += sin(ct * 70.0) * 0.05
		P.t = int(b.t)
	if float(P.get("freed", 0.0)) > 0.0:
		P.freed = maxf(0.0, P.freed - delta)
		flash = maxf(flash, (P.freed / 0.12) * Settings.flash_scale())
	# idle hint: the two stones of a productive swap glow together and lean toward each other
	if hint_cells.size() == 2 and state == Board.S.IDLE:
		var hi := hint_cells.find(Vector2i(c, r))
		if hi >= 0:
			var hpulse := 0.5 + 0.5 * sin(time * 5.2)
			glow = maxf(glow, 0.35 + 0.45 * hpulse)
			if not Settings.reduce_motion():
				var other: Vector2i = hint_cells[1 - hi]
				var dir_x := signf(float(other.x - c))
				var nudge := maxf(0.0, sin(time * 5.2))
				pos.x += dir_x * 0.055 * nudge
				pos.z += 0.08 * hpulse
				pos.y -= signf(float(other.y - r)) * 0.055 * nudge
				sc *= 1.0 + 0.035 * hpulse
	if modifiers != null:
		var mp: Array = modifiers.fx.pose(P, b, delta)   # [offset, tilt, scale, heat, flash] of a block about to change
		pos += mp[0]
		rot.z += mp[1]
		sc *= mp[2]
		heat = maxf(heat, mp[3])
		flash = maxf(flash, mp[4])
	_ip(mi, "flash", flash)
	_ip(mi, "heat", heat)
	_ip(mi, "glow", glow)
	_ip(mi, "hover", hover)
	_ip(mi, "dissolve", 0.0)
	if boss != null and boss.ra != null:
		var rp: Array = boss.ra.pose(P, b, mi, r, c, delta)   # the light of Ra's curses on the stone: [offset, tilt, scale]
		pos += rp[0]
		rot.z += rp[1]
		sc *= rp[2]
	if set_fx != null:
		var sp: Array = set_fx.pose(P, b, delta)   # the spells of Set: [offset, rotation, scale]
		if not sp.is_empty():
			pos += sp[0]
			rot += sp[1]
			sc *= sp[2]
	if sobek_fx != null:
		var kp: Array = sobek_fx.pose(P, b, delta)   # the curses of Sobek: [offset, rotation, scale]
		if kp.size() > 3:                            # the river has the stone: where it is, not how far from its place
			pos = kp[0]
			rot = kp[1]
			sc = kp[2]
		elif not kp.is_empty():
			pos += kp[0]
			rot += kp[1]
			sc *= kp[2]
	if P.born > 0.0:
		var k: float = P.born / 0.3
		sc *= 1.0 + 0.25 * sin((1.0 - k) * PI) - 0.6 * k * k
		pos.z += 0.6 * k
	P.pos = pos
	P.rot = rot
	P.sc = sc
	if intro_piece_hook.is_valid():
		# Option C ("Despertar dos Blocos"): the controller returns the posed transform of this piece while its
		# wave is running; the logical pose above stays untouched so nothing else reads the intro transform.
		var adj: Array = intro_piece_hook.call(P.cell, pos, rot, sc)
		if adj.size() == 3:
			mi.position = adj[0]
			mi.rotation = adj[1]
			mi.scale = adj[2]
			return
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc


## A tap on a stone: Option C radial fracture opens on the block itself, solid chips fly, escalating radial
## camera shake and percussive rock audio with 4 variations; chisel adds a gold slash + strike sound.
func _on_rock_hit(cell: Vector2i, hits: int, broken: bool) -> void:
	var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
	var at := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE)
	var hit_uid := -1
	for uid in pieces:
		if pieces[uid].get("cell") == cell:
			hit_uid = int(uid)
			break
	var chisel: bool = board.chisel_active_for("scale")
	var frac := clampf(float(hits) / float(maxi(1, board.rock_hits)), 0.0, 1.0)
	var v: int = tap_fx.next_var() if tap_fx != null else (hits % 4)
	if tap_fx != null:
		tap_fx.on_tap(hit_uid, cell, at, "rock", hits, board.rock_hits, broken, chisel)
	Settings.haptic(8 + hits * 2, 0.2 + 0.05 * hits)
	if broken:
		_sfx("rock_break", 1.0, -1.0)
		Save.stat_add("rocks_broken")
	else:
		_sfx(("rock_tap_hi_%d" if frac >= 0.60 else "rock_tap_%d") % v, 1.0, -2.5)
	if chisel:
		_sfx("chisel_hit_%d" % v, 1.0, -4.5)


## Tap feedback on a red or blue mummy: Option C radial fracture, solid chips, escalating radial shake and
## hollow-vessel audio; the final tap breaks red mummies in chunks and blue mummies in rising 3D blue flames.
func _on_mummy_hit(cell: Vector2i, hits: int, broken: bool) -> void:
	var p2 := Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
	var at := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE)
	var fire := false
	var hit_uid := -1
	for uid in pieces:   # the final tap already took the block off the grid, its piece is still here
		if pieces[uid].get("cell") == cell:
			hit_uid = int(uid)
			if pieces[uid].key == "mummy_fire":
				fire = true
			break
	var kind := "blue" if fire else "mummy"
	var chisel: bool = board.chisel_active_for("mummy")
	var frac := clampf(float(hits) / float(maxi(1, board.mummy_hits)), 0.0, 1.0)
	var v: int = tap_fx.next_var() if tap_fx != null else (hits % 4)
	if tap_fx != null:
		tap_fx.on_tap(hit_uid, cell, at, kind, hits, board.mummy_hits, broken, chisel)
	Settings.haptic(8 + hits * 2, 0.2 + 0.05 * hits)
	if broken:
		_sfx("mummy_blue_break" if fire else "mummy_break", 1.0, -1.0)
	else:
		_sfx(("mummy_tap_hi_%d" if frac >= 0.55 else "mummy_tap_%d") % v, 1.0, -2.5)
	if chisel:
		_sfx("chisel_hit_%d" % v, 1.0, -4.5)


func _piece_gone(P: Dictionary, uid: int = -1) -> void:
	var mi: MeshInstance3D = P.mi
	var cell: Vector2i = P.get("cell", Vector2i(-1, -1))
	if not ankh_fx.is_empty() and uid == int(ankh_fx.get("old_uid", -1)) and not bool(ankh_fx.get("old_done", false)):
		# Ankh of Return transform FX: the old stone does not break - the returned tile is taking its place.
		ankh_fx.old_done = true
		mi.visible = false
		free_mis.append(mi)
		return
	if not ankh_fx.is_empty() and uid == int(ankh_fx.get("uid", -1)):
		_ankh_fx_zero(mi)
		_ipc.erase(mi.get_instance_id())
		ankh_fx = {}
	if metal_fx != null and metal_fx.take(uid, P):
		return   # crushed by a metal block: metal_fx presses this same piece under it and returns the mesh to the pool
	if set_fx != null and set_fx.take(uid, P):
		return   # a spell of Set shows how it goes
	if sobek_fx != null and sobek_fx.take(uid, P):
		return   # a curse of Sobek shows how it goes
	var plan: Dictionary = break_plan.get(cell, {})
	break_plan.erase(cell)
	mi.visible = false
	free_mis.append(mi)
	if String(P.key).begins_with("coin_"):
		_coin_burst(mi.transform, P.key)   # the payout (ribbons, counter, ka-ching) comes from board.coins_cleared
		return
	var sand_break := sand_break_cells.has(cell) and int(sand_break_cells[cell]) >= frame
	if sand_break:
		# negative sand block: it does not break into stone chunks — it bursts into a cloud of sand grains
		sand_break_cells.erase(cell)
		_sand_burst(mi.transform.origin, 34, 1.35)
		Settings.haptic(18, 0.35)
		return
	if String(P.key) == "seal":
		# negative seal block: the 3 grey stone pieces burst into grey stone chunks (clay crumbs come from _on_seal_broken)
		_break_stone(mi.transform, "scale", -1, plan)
		return
	if String(P.key) == "ink":
		# special ink block: vanishes like a normal block (grey chunks); the pigment cloud comes from _on_ink_cleared
		_break_stone(mi.transform, "scale", -1, plan)
		_sfx("shatter", randf_range(0.9, 1.15), -9.0, 0.05)
		return
	var tap_kind := tap_fx.consume_tap_break(cell, String(P.key)) if tap_fx != null else ""
	if tap_kind == "blue":
		return   # blue mummy disintegrates into rising 3D blue flames (already spawned in _on_mummy_hit)
	if tap_kind == "rock" or tap_kind == "mummy":
		_break_stone(mi.transform, _chunk_kind(String(P.key)), int(plan.get("style", -1)), plan)
		return   # own Option C break sound already played in _on_rock_hit / _on_mummy_hit
	_break_stone(mi.transform, _chunk_kind(String(P.key)), int(plan.get("style", -1)), plan)
	_sfx("shatter", randf_range(0.9, 1.15), -9.0, 0.05)


## Coin block detonation in 3D: the coin flips on its axis and vaporizes in its symbol's colour edge while a
## crown of gold sparks bursts out (the payout flare, ring, sparkles and streaks are CoinFx in world space).
func _coin_burst(xf: Transform3D, kind: String) -> void:
	var at := xf.origin
	var g := _ghost(meshes.get(kind, piece_mesh), kind, xf)
	_ip(g, "gmode", 2.0)
	_ip(g, "gilded", 0.0)
	chunks.append({"mi": g, "style": "vapor", "t": 0.0, "dur": 0.5, "v": Vector3(0, 0.35, 1.1),
		"w": Vector3(0, 16.0, 0), "g": 0.0, "fade_from": 0.3, "s0": xf.basis.get_scale().x * 1.08})
	for i in 18:
		var a := float(i) / 18.0 * TAU + randf_range(-0.1, 0.1)
		var d := Vector3(cos(a), sin(a), 0.0)
		_spark(at + d * 0.3 + Vector3(0, 0, 0.35), Color(1.0, 0.82, 0.38) if i % 2 == 0 else Color(1.0, 0.95, 0.7),
			d * randf_range(1.6, 3.2) + Vector3(0, 0, randf_range(0.2, 0.8)), randf_range(0.35, 0.6), randf_range(0.1, 0.18))


## A spell's break plan: each listed stone breaks with its style when the light reaches it (its CLEAR timer is
## shortened to the plan's delay, so there is no separate glow-then-break beat for spell kills).
func _apply_plan(plan: Dictionary) -> void:
	for cell in plan:
		break_plan[cell] = plan[cell]
		var b = board.grid[cell.y][cell.x] if cell.y >= 0 and cell.y < Board.ROWS else null
		if b != null and b.s == Board.S.CLEAR:
			b.timer = float(plan[cell].get("delay", 0.0)) + 0.02
			b.pop = 0.0


## Casts a spell's board effect at the impact frame, with its break plan.
func _spell_impact(plan: Dictionary, cast: Callable) -> void:
	for cell in plan:
		break_plan[cell] = plan[cell]
	cast.call()
	_apply_plan(plan)
	for cell in plan.keys():
		var b = board.grid[cell.y][cell.x]
		if b == null or b.s != Board.S.CLEAR:
			break_plan.erase(cell)


func fx_glow_cell(cell: Vector2i, v: float) -> void:
	if cell.y < 0 or cell.y >= Board.ROWS:
		return
	var b = board.grid[cell.y][cell.x]
	if b == null:
		return
	var P = pieces.get(b.uid)
	if P != null:
		P.fx_glow = v


## Item 1 + 10: a cleared stone breaks ONE way (no dissolve-then-chunks), drawn at random per stone and never the
## same style twice in a row, each with its own random angles, speeds and spin. Every fragment loses opacity
## gradually and is gone in about half a second, so the board under it stays readable.
func _break_stone(xf: Transform3D, kind: String, style := -1, opts := {}) -> void:
	if style < 0:
		# creator's choice (2026-12-11): every ordinary match breaks as "estilhaço" (chunks_burst);
		# spells still pass their own style through the break plan
		style = BREAK_STYLES.find("chunks_burst")
	last_break = style
	var at := xf.origin
	match BREAK_STYLES[style]:
		"chunks_burst":
			if opts.get("implode", false):
				_implode_stone(xf, kind)
			else:
				_break_chunks(at, kind, false, float(opts.get("burst", 1.0)), bool(opts.get("light", false)))
			if not opts.get("light", false):
				_stone_dust(at)
		"crumble_fall":
			_break_chunks(at, kind, true)
			for i in 6:
				_spark(at + Vector3(randf_range(-0.4, 0.4), randf_range(-0.45, 0.1), 0.2), Color(0.93, 0.8, 0.6) * 0.5,
					Vector3(randf_range(-0.4, 0.4), randf_range(-1.6, -0.6), randf_range(0.0, 0.4)), randf_range(0.4, 0.6), 0.22, 1.5)
		"split_cleave":
			var a: float = float(opts.get("angle", randf_range(0.0, PI)))
			var n := Vector3(cos(a), sin(a), 0.0)
			for side: float in [-1.0, 1.0]:
				var g := _ghost(meshes.get(kind, piece_mesh), kind, xf)
				_ip(g, "gmode", 3.0)
				_ip(g, "cleave", Vector4(n.x, n.y, n.z, side))
				var wn: Vector3 = xf.basis * n
				chunks.append({"mi": g, "style": "split", "t": 0.0, "dur": randf_range(0.5, 0.62),
					"v": wn * side * randf_range(0.9, 1.5) + Vector3(0, 0, randf_range(0.6, 1.4)),
					"w": Vector3(0, 0, side * randf_range(1.5, 4.0)), "g": 1.5, "fade_from": 0.12})
			var t := Vector3(-n.y, n.x, 0.0)
			for k in 5:
				var u := randf_range(-0.45, 0.45)
				_spark(at + xf.basis * (t * u) + Vector3(0, 0, 0.3), _sym_color(NAMES.find(kind)) if NAMES.has(kind) else Color.WHITE,
					t * signf(u) * randf_range(0.4, 1.2), randf_range(0.2, 0.32), 0.16)
		"shader_sand":
			var g := _ghost(meshes.get(kind, piece_mesh), kind, xf)
			_ip(g, "gmode", 1.0)
			if opts.get("gild", false):
				_ip(g, "gilded", 1.0)
			chunks.append({"mi": g, "style": "sand", "t": 0.0, "dur": randf_range(0.5, 0.62), "v": Vector3(0, 0, 0.3),
				"w": Vector3.ZERO, "g": 0.0, "fade_from": 0.45, "rise": bool(opts.get("rise", false))})
		"shader_vaporize":
			var g := _ghost(meshes.get(kind, piece_mesh), kind, xf)
			_ip(g, "gmode", 2.0)
			chunks.append({"mi": g, "style": "vapor", "t": 0.0, "dur": randf_range(0.42, 0.52), "v": Vector3(0, randf_range(0.2, 0.5), 0.8),
				"w": Vector3(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6), randf_range(-1.2, 1.2)), "g": 0.0, "fade_from": 0.3,
				"s0": xf.basis.get_scale().x})


func _ghost(mesh: Mesh, kind: String, xf: Transform3D) -> MeshInstance3D:
	var mi: MeshInstance3D
	if chunk_pool.is_empty():
		mi = MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(mi)
	else:
		mi = chunk_pool.pop_back()
	mi.mesh = mesh
	for k in mesh.get_surface_count():
		mi.set_surface_override_material(k, ghost_mats.get(kind, ghost_mats["sun"]))
	mi.transform = xf
	mi.visible = true
	for pn in ["flash", "glow", "hover", "dim", "gilded", "wild", "crack", "dissolve", "fade", "prog"]:
		_ip(mi, pn, 0.0)
	_ip(mi, "gmode", 0.0)
	_ip(mi, "heat", 1.0)
	_ip(mi, "seed", randf())
	return mi


# =====================================================================================================
# FX & Colored Souls (Item 12)
# =====================================================================================================

func _build_fx() -> void:
	_load_chunks()
	await _breathe()
	var tri := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.4, 0), Vector3(0.6, -0.3, 0), Vector3(-0.1, 0.6, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)])
	tri.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sm := ShaderMaterial.new()
	sm.shader = SHARD_SHADER
	tri.surface_set_material(0, sm)
	shard_mm = MultiMesh.new()
	shard_mm.transform_format = MultiMesh.TRANSFORM_3D
	shard_mm.use_colors = true
	shard_mm.mesh = tri
	shard_mm.instance_count = MAX_SHARDS
	shard_mm.visible_instance_count = 0
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = shard_mm
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(smi)

	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var gm := ShaderMaterial.new()
	gm.shader = GLOW_SHADER
	quad.material = gm
	glow_mm = MultiMesh.new()
	glow_mm.transform_format = MultiMesh.TRANSFORM_3D
	glow_mm.use_colors = true
	glow_mm.mesh = quad
	glow_mm.instance_count = MAX_GLOWS
	glow_mm.visible_instance_count = 0
	var gmi := MultiMeshInstance3D.new()
	gmi.multimesh = glow_mm
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(gmi)

	# Negative sand block particles: solid sand grains (not additive) falling off the block on screen.
	var grain := SphereMesh.new()
	grain.radius = 0.5
	grain.height = 1.0
	grain.radial_segments = 6
	grain.rings = 3
	var sand_mat := StandardMaterial3D.new()
	sand_mat.albedo_color = Color(1, 1, 1, 1)
	sand_mat.vertex_color_use_as_albedo = true
	sand_mat.roughness = 1.0
	sand_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grain.material = sand_mat
	sand_mm = MultiMesh.new()
	sand_mm.transform_format = MultiMesh.TRANSFORM_3D
	sand_mm.use_colors = true
	sand_mm.mesh = grain
	sand_mm.instance_count = MAX_SAND_GRAINS
	sand_mm.visible_instance_count = 0
	var sand_mi := MultiMeshInstance3D.new()
	sand_mi.multimesh = sand_mm
	sand_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(sand_mi)

	# Negative seal block particles: solid clay / stone crumbs (small cubes, not additive) falling off the block.
	var chip := BoxMesh.new()
	chip.size = Vector3(1, 1, 1)
	var chip_mat := StandardMaterial3D.new()
	chip_mat.albedo_color = Color(1, 1, 1, 1)
	chip_mat.vertex_color_use_as_albedo = true
	chip_mat.roughness = 1.0
	chip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chip.material = chip_mat
	seal_mm = MultiMesh.new()
	seal_mm.transform_format = MultiMesh.TRANSFORM_3D
	seal_mm.use_colors = true
	seal_mm.mesh = chip
	seal_mm.instance_count = MAX_SEAL_CHIPS
	seal_mm.visible_instance_count = 0
	var seal_mi := MultiMeshInstance3D.new()
	seal_mi.multimesh = seal_mm
	seal_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(seal_mi)


func _load_chunks() -> void:
	raw_mat = StandardMaterial3D.new()
	raw_mat.albedo_color = Color("d9c4a0")
	raw_mat.roughness = 0.95
	var root: Node = (load("res://assets/art/well/chunks.glb") as PackedScene).instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var parts := String(mi.name).split("_")
		if parts.size() < 3:
			continue
		var raw := -1
		for k in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(k)
			if m != null and m.resource_name.begins_with("raw"):
				raw = k
		if not chunk_src.has(parts[1]):
			chunk_src[parts[1]] = []
		chunk_src[parts[1]].append([mi.mesh, (mi as Node3D).position, raw])
	root.free()
	# The mummy placeholder reuses the scale stone mesh, so it also breaks with the scale fragments.
	if not chunk_src.has("mummy") and chunk_src.has("scale"):
		chunk_src["mummy"] = chunk_src["scale"]
	# A broken metal block: its symbol's fragments plus the four loose bars of the frame.
	var bars := MetalFx.bar_chunks()
	for sn in NAMES:
		chunk_src["metal_" + sn] = chunk_src.get(sn, []) + bars


var _light_mat: ShaderMaterial


## The whole stone shrinks into a white point (the detonation's flash takes over from there).
func _implode_stone(xf: Transform3D, kind: String) -> void:
	var g := _ghost(meshes.get(kind, piece_mesh), kind, xf)
	for k in g.mesh.get_surface_count():
		g.set_surface_override_material(k, _light_chunk_mat())
	chunks.append({"mi": g, "style": "implode", "t": 0.0, "dur": 0.2, "v": Vector3.ZERO, "w": Vector3.ZERO, "g": 0.0,
		"fade_from": 0.8, "light": true, "s0": xf.basis.get_scale().x})


func _light_chunk_mat() -> ShaderMaterial:
	if _light_mat == null:
		_light_mat = ShaderMaterial.new()
		_light_mat.shader = GHOST_RAW_SHADER
		_light_mat.set_shader_parameter("stone", Color(0.95, 0.62, 0.2))
		_light_mat.set_shader_parameter("own_color", Color(2.4, 1.7, 0.7))
	return _light_mat


func _break_chunks(at: Vector3, kind: String, crumble: bool, burst := 1.0, light := false) -> void:
	var spin := 7.0 if not crumble else 3.0
	for part in chunk_src.get(kind, []):
		var mi := _ghost(part[0], kind, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * PIECE_SCALE), at + part[1] * PIECE_SCALE))
		if light:
			# fragments of light: every surface becomes the same white-gold glow (the heat uniform drives it)
			for k in mi.mesh.get_surface_count():
				mi.set_surface_override_material(k, _light_chunk_mat())
		elif part[2] >= 0:
			mi.set_surface_override_material(part[2], raw_ghosts.get(kind, raw_ghosts["sun"]))
		var off: Vector3 = part[1] * PIECE_SCALE
		var dir := off.normalized() if off.length() > 0.01 else Vector3.UP
		var v: Vector3
		if crumble:
			v = dir * randf_range(0.15, 0.6) + Vector3(0.0, randf_range(-0.4, 0.4), randf_range(0.2, 0.9))
		else:
			var fan := randf_range(0.8, 1.25) * burst
			v = dir * randf_range(1.0, 2.3) * fan + Vector3(0.0, randf_range(0.3, 1.3), randf_range(1.0, 3.2))
		chunks.append({"mi": mi, "style": "crumble" if crumble else "burst", "t": -randf_range(0.0, 0.08) if crumble else 0.0,
			"dur": randf_range(0.5, 0.62) if crumble else randf_range(0.55, 0.75), "v": v,
			"w": Vector3(randf_range(-spin, spin), randf_range(-spin, spin), randf_range(-spin, spin)),
			"g": 16.0 if crumble else (3.0 if light else 9.8), "fade_from": 0.1 if crumble else (0.12 if light else 0.25),
			"light": light})


func _stone_dust(at: Vector3) -> void:
	for i in 5:
		var a := randf() * TAU
		_spark(at + Vector3(cos(a), sin(a), 0.0) * 0.25 + Vector3(0, 0, 0.2), Color(0.93, 0.82, 0.64) * 0.6,
			Vector3(cos(a) * randf_range(0.6, 1.6), sin(a) * randf_range(0.6, 1.6), randf_range(0.3, 1.0)), randf_range(0.35, 0.5), 0.2, 2.0)


func _shatter(at: Vector3, col: Color, n: int) -> void:
	for i in n:
		if shards.size() >= MAX_SHARDS:
			break
		var a := randf() * TAU
		var v := Vector3(cos(a) * randf_range(1.5, 4.0), sin(a) * randf_range(1.5, 4.0) + 1.5, randf_range(1.0, 4.5))
		shards.append({"p": at + Vector3(randf_range(-0.25, 0.25), randf_range(-0.25, 0.25), 0.1), "v": v,
			"r": Vector3(randf() * TAU, randf() * TAU, randf() * TAU), "w": Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)),
			"life": randf_range(0.35, 0.55), "max": 0.55, "s": randf_range(0.1, 0.18), "c": col})


func _spark(at: Vector3, col: Color, v: Vector3, life: float, s: float, grow := 0.0) -> void:
	if glows.size() >= MAX_GLOWS - 32:
		return
	glows.append({"p": at, "v": v, "life": life, "max": life, "s": s, "c": col, "drag": 2.5, "grow": grow})


func _dust(at: Vector3, strength: float) -> void:
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		_spark(at + Vector3(side * randf_range(0.15, 0.35), -0.45, 0.15), Color(0.95, 0.78, 0.55) * 0.55,
			Vector3(side * randf_range(0.6, 1.4), randf_range(0.1, 0.5), 0.3), randf_range(0.35, 0.5), 0.18 * strength, 2.2)


func _spell_world_pos(spell_idx: int) -> Vector3:
	var canvas_p := Vector2(SPELL_X, 220.0 + SPELL_Y0 + float(spell_idx) * SPELL_DY) - BOARD_POS
	return Vector3(canvas_p.x / PX, -canvas_p.y / PX, Z_PIECE + 0.15)


func _soul_to_spell(from_board_px: Vector2, symbol: int, spell_idx: int) -> void:
	var at := Vector3(from_board_px.x / PX, -from_board_px.y / PX, Z_PIECE + 0.2)
	var target := _spell_world_pos(spell_idx)
	var col: Color = _sym_color(symbol)
	var ctrl := at.lerp(target, 0.5) + Vector3(-0.9, 0.35, 0.7)
	souls.append({"a": at, "b": ctrl, "c": target, "t": -randf_range(0.0, 0.1), "dur": randf_range(0.45, 0.65), "col": col, "idx": spell_idx})


func _update_fx(delta: float) -> void:
	var i := 0
	while i < shards.size():
		var s = shards[i]
		s.life -= delta
		if s.life <= 0.0:
			shards.remove_at(i)
			continue
		s.v.y -= 11.0 * delta
		s.v *= 1.0 - 0.6 * delta
		s.p += s.v * delta
		s.r += s.w * delta
		i += 1
	for k in shards.size():
		var s = shards[k]
		var sz: float = s.s * clampf(s.life / s.max * 1.6, 0.0, 1.0)
		shard_mm.set_instance_transform(k, Transform3D(Basis.from_euler(s.r).scaled(Vector3.ONE * sz), s.p))
		shard_mm.set_instance_color(k, s.c)
	shard_mm.visible_instance_count = shards.size()

	i = 0
	while i < chunks.size():
		var c = chunks[i]
		var mi: MeshInstance3D = c.mi
		c.t += delta
		var k: float = clampf(c.t / c.dur, 0.0, 1.0)
		if c.t >= c.dur:
			mi.visible = false
			chunk_pool.append(mi)
			chunks.remove_at(i)
			continue
		if c.t > 0.0:
			c.v.y -= c.g * delta
			c.v *= 1.0 - 0.8 * delta
			mi.position += c.v * delta
			mi.rotate_x(c.w.x * delta)
			mi.rotate_y(c.w.y * delta)
			mi.rotate_z(c.w.z * delta)
		var ff: float = c.fade_from
		_ip(mi, "fade", clampf((k - ff) / (1.0 - ff), 0.0, 1.0))
		if c.get("light", false):
			# a stone that bursts into light: every fragment glows white-hot and sheds sparks as it flies
			_ip(mi, "heat", 3.2 * clampf(1.0 - k * 1.15, 0.0, 1.0))
			_ip(mi, "gilded", 1.0)
			if c.style == "implode":
				mi.scale = Vector3.ONE * float(c.s0) * lerpf(1.0, 0.08, k * k)
			else:
				mi.scale = Vector3.ONE * PIECE_SCALE * lerpf(1.0, 0.35, k)
			if frame % 2 == 0 and c.t > 0.0:
				_spark(mi.position + Vector3(0, 0, 0.2), Color(1.0, 0.85, 0.5), Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), 0.2), 0.3, 0.1)
		else:
			_ip(mi, "heat", clampf(1.0 - k * 2.2, 0.0, 1.0))
		match c.style:
			"sand":
				_ip(mi, "prog", k)
				if frame % 2 == 0:
					var y: float = lerpf(0.45, -0.5, k) * PIECE_SCALE
					var vy := randf_range(0.8, 2.2) if c.get("rise", false) else randf_range(-1.8, -0.8)
					_spark(mi.position + Vector3(randf_range(-0.4, 0.4), y, 0.35), Color(1.0, 0.8, 0.45) * 0.8,
						Vector3(randf_range(-0.5, 0.5), vy, randf_range(0.0, 0.5)), randf_range(0.3, 0.45), 0.12)
			"vapor":
				_ip(mi, "prog", k)
				var s0: float = c.s0
				mi.scale = Vector3.ONE * s0 * (1.0 + 0.18 * k)
		i += 1

	i = 0
	while i < souls.size():
		var s = souls[i]
		s.t += delta
		if s.t >= s.dur:
			var idx: int = int(s.idx)
			if idx >= 0 and idx < spell_pulse.size():
				spell_pulse[idx] = 1.0
			_sfx("sun_ding", 1.1, -12.0, 0.04)
			souls.remove_at(i)
			continue
		if s.t > 0.0:
			var k: float = clampf(s.t / s.dur, 0.0, 1.0)
			var e := k * k * (3.0 - 2.0 * k)
			var p: Vector3 = (s.a as Vector3).lerp(s.b, e).lerp((s.b as Vector3).lerp(s.c, e), e)
			_spark(p, s.col, Vector3.ZERO, 0.25, 0.14)
		i += 1

	i = 0
	while i < sand_grains.size():
		var sg = sand_grains[i]
		sg.life -= delta
		if sg.life <= 0.0:
			sand_grains.remove_at(i)
			continue
		sg.v.y -= 7.5 * delta
		sg.v *= 1.0 - 1.4 * delta
		sg.p += sg.v * delta
		i += 1
	if sand_mm != null:
		var sn := 0
		for sg in sand_grains:
			if sn >= MAX_SAND_GRAINS:
				break
			var ssz: float = float(sg.s) * clampf(float(sg.life) / float(sg.max) * 2.2, 0.0, 1.0)
			sand_mm.set_instance_transform(sn, Transform3D(Basis().scaled(Vector3.ONE * ssz), sg.p))
			sand_mm.set_instance_color(sn, sg.c)
			sn += 1
		sand_mm.visible_instance_count = sn

	# negative seal block crumbs: tumbling clay / stone chips
	i = 0
	while i < seal_chips.size():
		var sc = seal_chips[i]
		sc.life -= delta
		if sc.life <= 0.0:
			seal_chips.remove_at(i)
			continue
		sc.v.y -= 8.5 * delta
		sc.v *= 1.0 - 1.2 * delta
		sc.p += sc.v * delta
		i += 1
	if seal_mm != null:
		var cn := 0
		for sc in seal_chips:
			if cn >= MAX_SEAL_CHIPS:
				break
			var csz: float = float(sc.s) * clampf(float(sc.life) / float(sc.max) * 2.4, 0.0, 1.0)
			var cr := float(sc.max - sc.life) * 11.0 + float(sc.p.x) * 4.0
			seal_mm.set_instance_transform(cn, Transform3D(Basis.from_euler(Vector3(cr, cr * 0.7, cr * 0.45)).scaled(Vector3.ONE * csz), sc.p))
			seal_mm.set_instance_color(cn, sc.c)
			cn += 1
		seal_mm.visible_instance_count = cn

	i = 0
	while i < glows.size():
		var g = glows[i]
		g.life -= delta
		if g.life <= 0.0:
			glows.remove_at(i)
			continue
		g.v *= 1.0 - g.drag * delta
		g.p += g.v * delta
		i += 1
	var n := 0
	for s in souls:
		if s.t <= 0.0 or n >= MAX_GLOWS:
			continue
		var k: float = s.t / s.dur
		var e := k * k * (3.0 - 2.0 * k)
		var p: Vector3 = (s.a as Vector3).lerp(s.b, e).lerp((s.b as Vector3).lerp(s.c, e), e)
		glow_mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * 0.3), p))
		glow_mm.set_instance_color(n, Color(s.col.r, s.col.g, s.col.b, 2.0))
		n += 1
	for g in glows:
		if n >= MAX_GLOWS:
			break
		var k: float = g.life / g.max
		var sz: float = g.s * ((0.4 + 0.6 * k) if g.grow <= 0.0 else (1.0 + g.grow * (1.0 - k)))
		glow_mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * sz), g.p))
		glow_mm.set_instance_color(n, Color(g.c.r, g.c.g, g.c.b, 1.3 * k))
		n += 1
	glow_mm.visible_instance_count = n


func _shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount * Settings.shake_scale())


func _impact(frames: int, strength: float, at_canvas: Vector2 = Vector2(360, 640), sound := true) -> void:
	if set_fx != null and set_fx.copy.keeps(_impact.bind(frames, strength, at_canvas, sound)):
		return   # the X of Set: the blow comes when it goes off, not when the mallet lands
	if Settings.flash_mode() == "normal":
		impact_frames = frames
		impact_mat.set_shader_parameter("center", (at_canvas + Vector2(0.0, layout_y)) / get_viewport().get_visible_rect().size)
		impact_mat.set_shader_parameter("accent", accent)
	_shake(strength)
	if sound:
		_sfx("impact", 1.0 - 0.15 * strength, -2.0 + 4.0 * strength, 0.1)
	duck = maxf(duck, 0.4 + 0.6 * strength)
	_hitstop(0.03 + strength * 0.06)
	if not Settings.reduce_motion():
		fov_kick = -2.2 * strength * maxf(0.35, Settings.flash_scale())
	Settings.haptic(int(20 + strength * 40), strength)


func _hitstop(seconds: float) -> void:
	if Settings.reduce_motion() or spells.aiming_spell != "":
		return
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	if until <= hitstop_until:
		return
	hitstop_until = until
	hitstop_id += 1
	var token := hitstop_id
	Engine.time_scale = 0.05
	await get_tree().create_timer(seconds, true, false, true).timeout
	if token == hitstop_id and spells.aiming_spell == "":
		Engine.time_scale = 1.0
		hitstop_until = 0


## Default entrance of the run: "Vento do Nilo" (creator's pick, 2026-12-18, approved with more halftone).
## Starts with the camera already settled and the HUD B hidden; scripts/ui/intro_wind.gd sweeps a diagonal halftone
## gust from the lower-left to the upper-right carrying the HUD B in. A tap anywhere skips it (see _on_intro_blocker_input).
func _play_intro(dur := 1.8) -> void:
	intro = 0.0                      # settled camera from frame 0: no camera move, no cut blocks, no sand overlap
	intro_active = true
	board.running = false            # frozen stack during the choreography (no rise, no input)
	_place_camera()
	intro_blocker = Control.new()
	intro_blocker.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	intro_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_blocker.gui_input.connect(_on_intro_blocker_input)
	hud.add_child(intro_blocker)
	intro_blocker.position.y = -layout_y
	intro_ctrl = load("res://scripts/ui/intro_wind.gd").new()
	add_child(intro_ctrl)
	intro_ctrl.begin(self)


func _on_intro_blocker_input(ev: InputEvent) -> void:
	if not intro_active:
		return
	var press: bool = (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) \
		or (ev is InputEventScreenTouch and ev.pressed)
	if press:
		intro_blocker.accept_event()
		skip_intro()


## Tap on the screen during the entrance: the controller snaps every element to its final state and ends it.
func skip_intro() -> void:
	if not intro_active or intro_ctrl == null:
		return
	intro_ctrl.skip()


## Called by the entrance controller once every element is in its final place (naturally or by a skip).
func _end_intro_option() -> void:
	if not intro_active:
		return
	intro_active = false
	intro_piece_hook = Callable()
	if intro_blocker != null:
		intro_blocker.queue_free()
		intro_blocker = null
	intro = 0.0
	intro_ctrl = null
	if boss != null and boss.waiting and boss_scene == null:
		_open_boss(boss.id, boss.from_score, boss.target, false)
		return
	_start_run_after_intro()


## The start of the run after the entrance (and after the boss cutscene, in the Journey): the rules of the event, the
## 3-2-1 and the choices that were due when the run opened.
func _start_run_after_intro() -> void:
	var args := Cli.user_args()
	var run_countdown := DisplayServer.get_name() != "headless" and (not ("--no-countdown" in args) or "--countdown" in args) and not paused and not choosing_upgrade and not game_over
	if event_run != null:
		event_run.announce_rules()
	if run_countdown:
		_count_in(func():
			board.rise_pause = 0.35
			board.running = not paused and not choosing_upgrade and not game_over
			if not paused:
				_try_open_choices()
			if pause_after_intro:
				pause_after_intro = false
				if not paused and not choosing_upgrade and not game_over:
					_toggle_pause())
		return
	board.rise_pause = 0.35          # a short beat, then the stack starts its usual slow rise
	board.running = not paused and not choosing_upgrade and not game_over
	_try_open_choices()              # resumed run closed while a choice was open or due (relic, spell upgrade, shop)
	if pause_after_intro:
		pause_after_intro = false
		if not paused and not choosing_upgrade and not game_over:
			_toggle_pause()


## The 3-2-1 over the board, then `done`. The pause menu makes it wait and start again (_toggle_pause).
func _count_in(done: Callable, gain_db := 0.0, disc := true) -> void:
	var layer: CanvasLayer = load("res://scripts/ui/start_countdown.gd").new()
	count_layer = layer
	layer.gain_db = gain_db
	layer.disc = disc
	add_child(layer)
	counting = true
	layer.finished.connect(func() -> void:
		counting = false
		done.call())
	layer.tree_exited.connect(func() -> void:
		if count_layer == layer:
			count_layer = null)


## Tall phones (creator, 2026-12-21, option B): half of the free height goes above the board and half becomes sand.
func _compute_layout() -> void:
	var vis := get_viewport().get_visible_rect().size
	var extra := maxf(0.0, vis.y - DESIGN_H)
	safe_top = ScreenFit.insets(vis).x
	layout_y = safe_top + maxf(BOARD_DROP, (extra - safe_top) * 0.5)


## Safe to run again: the run keeps its layout right when the screen changes size.
func _apply_layout() -> void:
	var vis := get_viewport().get_visible_rect().size
	hud.offset.y = layout_y
	board.position = BOARD_POS + Vector2(0.0, layout_y)
	hud_top.position.y = safe_top - layout_y
	hudb_strip.visible = safe_top > 0.0
	hudb_strip.position = Vector2(0, -safe_top)
	hudb_strip.size = Vector2(720, safe_top + 0.5)
	(hudb_strip.material as ShaderMaterial).set_shader_parameter("h", safe_top)
	for n in [aim_overlay, ankh_overlay]:
		n.size.y = maxf(DESIGN_H, vis.y - layout_y)   # taps on the extra sand also count while aiming
	nile_bg.size = Vector2(720, minf(vis.y, DESIGN_H + layout_y))
	if bg_fx_mat != null:
		bg_fx_mat.set_shader_parameter("out_size", nile_bg.size)
	if ankh_dim_mat != null:   # its clear window stays on the block field
		ankh_dim_mat.set_shader_parameter("screen", vis)
		ankh_dim_mat.set_shader_parameter("block_rect", Vector4(116.0, 207.0 + layout_y, 488.0, 966.0))
	if intro_blocker != null:
		intro_blocker.position.y = -layout_y
	_extend_sand(vis.y)
	_extend_rocks()
	for c in hud.get_children():
		if c.has_meta("modal"):
			_place_modal(c)


func _on_screen_resized() -> void:
	if not is_inside_tree() or hud == null:
		return
	_compute_layout()
	_apply_layout()


## Pause, results and choice screens are laid out on 1280: on a taller screen they sit centred and their veil covers it all.
func _fit_modal(n: Node) -> void:
	if n is Control:
		_fit_modal_late.call_deferred(n)   # a method, not a lambda: a queued lambda reads this node even after it is freed


func _fit_modal_late(c) -> void:
	if not is_instance_valid(c) or c.get_parent() != hud or c.anchor_bottom < 1.0 or c.anchor_right < 1.0 or c.has_meta("modal") or c == intro_blocker or c == boss_notice:
		return
	c.set_meta("modal", 0.0)
	c.child_entered_tree.connect(func(_ch): _place_modal.call_deferred(c))
	_place_modal(c)


func _place_modal(c: Control) -> void:
	if not is_instance_valid(c) or not c.is_inside_tree():
		return
	var extra := maxf(0.0, get_viewport().get_visible_rect().size.y - DESIGN_H)
	var y := extra * 0.5 - layout_y
	c.position.y += y - float(c.get_meta("modal"))
	c.set_meta("modal", y)
	var veils := c.get_children()
	for ch in c.get_children():   # Powers and Settings open as a second page inside the pause sheet, with their own veil
		if ch is Control and not ch is ColorRect and ch.anchor_bottom >= 1.0:
			veils.append_array(ch.get_children())
	for v in veils:
		if v is ColorRect and v.anchor_bottom >= 1.0:
			v.offset_top = -extra
			v.offset_bottom = extra


## The dune's near edge is pushed towards the camera until it leaves the bottom of the screen. Ripples are drawn in
## the space of the mesh, so they keep their size.
func _extend_sand(vis_y: float) -> void:
	var spare := 60.0 if base_surface_id == "" else 50.0   # the bases end 55 px below a 1280 screen, unstretched
	var need := vis_y + spare - layout_y - BOARD_POS.y + EYE_Y * PX   # px below the eye line
	var lie := BaseSurfaceLoader.placement() if base_surface_id != "" else Transform3D.IDENTITY
	var ground_y := (lie * Vector3(0.0, -11.6, 0.0)).y
	var z_need := (Z_MAP + CAM_D) - (EYE_Y - ground_y) * PX * CAM_D / need
	z_need = (lie.affine_inverse() * Vector3(0.0, ground_y, z_need)).z   # in the space of the mesh
	for mi in sand_front_node.find_children("*", "MeshInstance3D", true, false):
		if bool(mi.get_meta("no_extend", false)):
			continue   # keep 05 Cais slabs and 02 Lótus leaves/reeds rigid (never stretched)
		if not mi.has_meta("src"):
			mi.set_meta("src", mi.mesh)
		var src: Mesh = mi.get_meta("src")
		mi.mesh = src
		if z_need <= 6.5:
			continue
		if bool(mi.get_meta("extend_rows", false)):
			mi.mesh = BaseSurfaceLoader.extended(src, z_need)
			continue
		var arr := src.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			if vs[i].z > 1.5:
				vs[i].z = 1.5 + (vs[i].z - 1.5) * (z_need - 1.5) / 5.0
		arr[Mesh.ARRAY_VERTEX] = vs
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mi.mesh = am


func _extend_rocks() -> void:
	if layout_y <= 0.0 or well_rocks.is_empty() or well_rocks[0].has_meta("extended"):
		return
	well_rocks[0].set_meta("extended", true)
	for r in well_rocks.duplicate():
		var proxy := String(r.name).begins_with("shadow")
		# the wall's own section 8 units below, cut on a stratum line and stacked on top
		var src: Mesh = r.mesh
		var arr := src.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		var own := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var top_y := maxf(vs[idx[t]].y, maxf(vs[idx[t + 1]].y, vs[idx[t + 2]].y))
			if top_y + 8.0 > -0.3:
				keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
			if top_y < 0.35:   # the crown ledges of the wall were only ever seen behind the HUD cards
				own.append_array([idx[t], idx[t + 1], idx[t + 2]])
		var arr2 := arr.duplicate()
		arr2[Mesh.ARRAY_INDEX] = own
		var om := ArrayMesh.new()
		om.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
		r.mesh = om
		if proxy:
			continue
		arr[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var c := MeshInstance3D.new()
		c.mesh = am
		c.material_override = r.material_override
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.transform = r.transform
		c.position.y += 8.0
		c.visible = r.visible
		r.get_parent().add_child(c)
		well_rocks.append(c)   # it leaves with the wall when another pillar is chosen


func _place_camera() -> void:
	var vis := get_viewport().get_visible_rect().size
	var centre_y := -((vis.y * 0.5) - BOARD_POS.y - layout_y) / PX
	var s := trauma * trauma
	var shake := Vector3(noise.get_noise_2d(time * 20.0, 0.0), noise.get_noise_2d(0.0, time * 20.0), 0.0) * 0.28 * s
	var k := intro * intro * (3.0 - 2.0 * intro)
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.near = 0.5
	var zoom := 1.0 + (fov_kick + 6.0 * k) / FOV_H
	cam.size = (vis.x / PX) * cam.near / CAM_D * zoom
	cam.frustum_offset = Vector2(0.0, (centre_y - EYE_Y) * cam.near / CAM_D)
	cam.position = Vector3(3.0, EYE_Y, Z_MAP + CAM_D) + cam_offset + shake + (tap_fx.shake_offset if tap_fx != null else Vector3.ZERO) + Vector3(0.0, 10.0, 5.0) * k
	cam.rotation = Vector3(-0.06 * k, 0.0, noise.get_noise_2d(time * 15.0, 9.0) * 0.035 * s)


# =====================================================================================================
# Rules, Spells & Upgrades
# =====================================================================================================

## Set spell 3: drums cleared by a match add their points to the score, shown by the usual points popup.
func _on_drums_matched(points: int, cells: Array) -> void:
	if points <= 0:
		return
	score += points
	_gain(points)
	var at := BOARD_POS
	if not cells.is_empty():
		at += board.cell_center(cells[0]) - Vector2(0, 46)   # above the number of the match itself
	_popup(points, at)


## Sobek's spells: points that the rules give directly, always exact (no Sequence or any other multiplier).
func _on_sobek_points(points: int, count: int, cell: Vector2i) -> void:
	var at: Vector2 = BOARD_POS + board.cell_center(cell)
	if points > 0:
		score += points
		_gain(points)
		_popup(points, at - Vector2(0, 46))
		if boss != null:
			boss.on_player_hit(points, at)
	if count > 0 and run_tally != null:
		run_tally.report("blocks", count)
	_check_phase()
	_check_upgrade_milestone()


func _match_sound(level: int, step: int) -> void:
	_god_voice(level)   # the vocalization leaves BEFORE the stone note (creator's order)
	_sfx("note_%02d" % step, 1.0, MATCH_NOTE_DB)


func _on_cleared(count: int, chain_level: int, from_power: bool, center: Vector2, _symbol: int = 0) -> void:
	if reward_meteors != null:
		reward_meteors.note_clear()
	var duat_blast: bool = board.last_duat_blast
	# Sequence: an open Sequence counts any non-power match; with none open only the player's swap opens it.
	var seq_open := seq_level > 0 and seq_timer > 0.0
	var seq_hit: bool = not from_power and (seq_open or board.last_clear_from_move)
	var seq_mult := 1
	if seq_hit:
		if not (seq_open and board.last_clear_same_move):   # one drag is one move: its next matches keep the xN
			seq_level = (seq_level + 1) if seq_open else 1
			if not seq_open:
				seq_forgiven = false
		Save.stat_max("seq_best", seq_level)
		run_tally.report_best("seq", seq_level)
		seq_timer = _seq_window()
		seq_pop = 1.0
		seq_mult = seq_mult_of(seq_level)
	if seq_hit and seq_level >= 4:
		_portrait_trigger_emotion("advantage", 2.0)
	# The stone note and the god's voice climb the chain ladder with the sequence too: the 1st match plays note_00,
	# the 1st sequence match note_02, then note_04, note_05, note_07... like consecutive chain levels (creator 2026-12-16).
	var sound_level: int = maxi(chain_level, seq_level) if seq_hit else chain_level
	var step: int = LADDER[clampi(sound_level - 1, 0, LADDER.size() - 1)]
	if not from_power and not (set_fx != null and set_fx.copy.keeps(_match_sound.bind(sound_level, step))):   # the X of Set is heard when it goes off
		_match_sound(sound_level, step)
	if duat_blast:
		# Creator's pick 2026-12-20 (kit A "Brasa Azul"): a burned block caught in the match detonates its symbol;
		# its own detonation sound takes the place of the generic combo impact sound below.
		_sfx("anubis_duat_detonate", 1.0, -2.0)
	var pts := float(count * 10)
	if count > 3:
		pts += float((count - 3) * 30) * (1.0 + float(relic_mods.combo_mult))
	if chain_level >= 2:
		var chain_bonus_mult := float(relic_mods.get("chain_bonus_mult", 1.0))
		pts += float(50 * chain_level * chain_level) * (1.0 + float(relic_mods.chain_mult)) * chain_bonus_mult
		chain_gold += int(relic_mods.coin_chain)
	pts *= 1.0 + float(relic_mods.score_mult)
	if from_power:
		pts *= Data.UNIT_DESTROY_SCORE_MULT * _active_power_score_mult
	elif spells.divine_light_left > 0.0:
		pts *= 2.0 if spells.is_divine_gilded() else 1.5
	if not from_power:
		pts *= spells.drumming_mult() * spells.free_strings_mult() * board.last_match_music_mult
	if seq_mult > 1:
		pts *= float(seq_mult)
	if not from_power:
		pts = board.apply_match_bonuses(pts)
	var final_pts := int(round(pts))
	score += final_pts
	_gain(final_pts)
	chain_peak = maxi(chain_peak, chain_level)
	max_combo = maxi(max_combo, count)
	if not from_power:
		Save.stat_max("chain_best_" + god_id, chain_level)
		Save.stat_max("combo_best_" + god_id, count)
	if Save.check_chain_unlocks(chain_level):
		news_due.append(tr("TOAST_FILTER_UNLOCKED"))
	var at := BOARD_POS + center
	_popup(final_pts, at)
	if boss != null:
		boss.on_player_hit(final_pts, at)
	if from_power:
		_shake(0.1)
	elif chain_level >= 2:
		_callout("CHAIN", chain_level, at)
		if chain_level >= 3:
			_impact(2 if chain_level < 5 else 4, 0.2 + 0.1 * chain_level, at, not duat_blast)
		else:
			_shake(0.25)
			_hitstop(0.05)
	elif seq_hit and seq_level >= 2:
		_callout(tr("HUD_SEQUENCE"), seq_mult, at)
		if seq_level >= 4:
			_impact(2, 0.22 + 0.03 * mini(seq_level, 8), at, not duat_blast)
		else:
			_shake(0.25)
			_hitstop(0.05)
	elif count >= 4:
		_callout("COMBO", count, at)
		if count >= 6:
			_impact(2, 0.18 + 0.03 * count, at, not duat_blast)
		else:
			_shake(0.18)
			_hitstop(0.04)
	else:
		_shake(0.12)
	if seq_hit:
		cards.on_seq_step(at)
	cards.on_match(count, from_power, at)
	_check_phase()
	_check_upgrade_milestone()


func _on_cells_destroyed(_count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool, center: Vector2) -> void:
	# one clear can hold several symbols: each stone counts for its own
	for sym in symbol_counts:
		if sym >= 0 and sym < Data.SYMBOLS.size():
			Save.stat_add("cleared_" + Data.SYMBOLS[sym], int(symbol_counts[sym]))
			run_tally.symbol_cleared(Data.SYMBOLS[sym], int(symbol_counts[sym]))
			if not stage.is_empty() and stage.goal.type == "symbol" and int(stage.goal.symbol) == sym:
				stage_symbols += int(symbol_counts[sym])
	var gained := spells.add_charge_from_clear(symbol_counts, radiant_counts, source_spell, is_true_match)
	for sid in gained:
		if float(gained[sid]) <= 0.0:
			continue
		var idx := spells.order.find(sid)
		if idx < 0:
			continue
		var sym := int(Data.spell_def(sid).symbol)
		if source_spell == "drum_block":   # the beat of the drum takes this long to reach the blocks it breaks
			get_tree().create_timer(0.22, false).timeout.connect(_soul_to_spell.bind(center, sym, idx))
			continue
		_soul_to_spell(center, sym, idx)
	if source_spell == "light_burst" and spell_fx != null and not board.last_bursts.is_empty():
		_apply_plan(spell_fx.light_burst_detonate(board.last_bursts))
		board.last_bursts = []


func _on_gold_cleared(count: int) -> void:
	var gained := count * GOLD_PER_BLOCK
	tile_gold += gained
	run_gold += gained
	_popup_text(tr("POPUP_GOLD") % gained, BOARD_POS + Vector2(240, 620))


func _update_coin_counter(delta: float) -> void:
	if coin_lbl == null:
		return
	var txt := str(coin_shown)
	if coin_lbl.text != txt:
		coin_lbl.text = txt
		var sz := 34 if txt.length() <= 3 else 26
		coin_lbl.add_theme_font_size_override("font_size", sz)
	coin_pop = maxf(0.0, coin_pop - delta * 6.0)
	var k := coin_pop * coin_pop
	coin_card.scale = Vector2.ONE * (1.0 + 0.1 * k)
	var ico := coin_card.get_node_or_null("CoinIcon") as Control
	if ico != null:
		ico.rotation = sin(coin_pop * PI) * 0.35


## Coin blocks detonated: each pays COIN_MIN..COIN_MAX coins, flown one ribbon per coin to the counter under the
## score; every landing adds one coin with a slot-machine clink that climbs in pitch (free run: shop coins,
## journey: gold coins, both settled in _finalize_run).
func _on_coins_cleared(cells: Array) -> void:
	for cell: Vector2i in cells:
		var n: int = shop.coins_paid(rng_coins.randi_range(COIN_MIN, COIN_MAX))
		run_coins += n
		Save.stat_add("coin_blocks", 1)
		run_tally.report("coins", 1)
		var at_px := BOARD_POS + Vector2(cell.x * Board.CELL + 40.0, cell.y * Board.CELL + 40.0 - board.rise_offset)
		var from := _coin_fx_world(at_px + Vector2(0.0, layout_y))
		_sfx(_coin_sfx_name("ching"), randf_range(0.98, 1.03), -3.0)
		if coin_fx == null:
			coin_shown += n
			continue
		coin_fx.reduce = Settings.reduce_motion()
		coin_fx.payout(from, _coin_target_world, n, func(i: int) -> void:
			coin_shown = mini(coin_shown + 1, run_coins)
			coin_pop = 1.0
			_sfx(_coin_sfx_name("clink_%d" % (i % 4)), 1.0 + 0.035 * float(mini(i, 14)), -7.0))
		_popup_text("+%d" % n, at_px + Vector2(0, -46), 40, Color("ffd24a"))


## Coins paid by a card, from `at` (HUD pixels) to the counter: a large sum flies in COIN_STREAKS streaks at most, each landing
## with its share.
func _pay_gold(n: int, at := BOARD_POS + Vector2(240, 480)) -> void:
	if n <= 0:
		return
	run_coins += n
	_popup_text("+%d" % n, at + Vector2(0, -46), 52, Color("ffd24a"))
	_sfx(_coin_sfx_name("ching"), 1.0, -2.0)
	if coin_fx == null:
		coin_shown += n
		return
	var k := mini(n, COIN_STREAKS)
	coin_fx.reduce = Settings.reduce_motion()
	coin_fx.payout(_coin_fx_world(at + Vector2(0.0, layout_y)), _coin_target_world, k, func(i: int) -> void:
		coin_shown = mini(coin_shown + (n * (i + 1)) / k - (n * i) / k, run_coins)
		coin_pop = 1.0
		_sfx(_coin_sfx_name("clink_%d" % (i % 4)), 1.0 + 0.035 * float(mini(i, 14)), -7.0))


## Blocks a card turned into coins: a puff of gold on each one as it swells.
func _on_blocks_coined(cells: Array) -> void:
	_sfx(_coin_sfx_name("clink_0"), 0.9, -4.0)
	for cell: Vector2i in cells:
		var p := _cell_xy(cell)
		var at := Vector3(p.x, p.y, Z_PIECE + 0.4)
		if coin_fx != null:
			coin_fx.coin_twinkle(at, true)
		for i in 4 if Settings.reduce_motion() else 12:
			var a := TAU * i / 12.0
			_spark(at + Vector3(cos(a), sin(a), 0.0) * 0.3, Color(1.0, 0.84, 0.42) * 1.4,
				Vector3(cos(a) * 0.9, sin(a) * 0.9 + 0.3, 0.1), randf_range(0.35, 0.6), randf_range(0.10, 0.16))


## The Shield of Neith took a tap: teal sparks in a ring and the name of the card over the block it broke.
func _on_shield_used(cell: Vector2i) -> void:
	var p := _cell_xy(cell)
	for i in 6 if Settings.reduce_motion() else 18:
		var a := TAU * i / 18.0
		_spark(Vector3(p.x + cos(a) * 0.42, p.y + sin(a) * 0.42, Z_PIECE + 0.4), Color(0.36, 0.92, 0.78) * 1.4,
			Vector3(cos(a) * 1.5, sin(a) * 1.5, 0.1), randf_range(0.35, 0.55), randf_range(0.10, 0.16))
	_popup_text(Data.relic_name("shield_of_neith"), BOARD_POS + board.cell_center(cell) + Vector2(0, -46), 30, Color("9ff0dc"))


## The Night Barque sails over the first match of the phase: the detonation itself is the one of the burned blocks.
func _on_first_burst(cell: Vector2i) -> void:
	_popup_text(Data.relic_name("night_barque"), BOARD_POS + board.cell_center(cell) + Vector2(0, -80), 30, Color("9cc4ff"))


func _coin_target() -> Vector2:
	if coin_card == null:
		return Vector2(60, 140)
	return coin_card.get_global_transform_with_canvas() * Vector2(26, 26)


## Canvas pixels -> world on the coin FX plane (in front of the pillars). The camera is calibrated at
## 80 px/world unit on the Z_MAP plane, so the scale grows as the FX plane gets closer to the camera.
func _coin_fx_world(px: Vector2) -> Vector3:
	var vis := get_viewport().get_visible_rect().size
	var centre_y := -((vis.y * 0.5) - BOARD_POS.y - layout_y) / PX
	var z := Z_PIECE + CoinFx.Z_FX
	var px_per_unit := PX * CAM_D / (CAM_D + Z_MAP - z)
	return Vector3(3.0 + (px.x - vis.x * 0.5) / px_per_unit, centre_y + (vis.y * 0.5 - px.y) / px_per_unit, z)


func _coin_target_world() -> Vector3:
	return _coin_fx_world(_coin_target())


func _on_scales_cracked(count: int, _chain_level: int) -> void:
	scales_run += count
	Save.stat_add("scales_cracked", count)
	_shake(0.15 * count)


func _on_chain_finished(lvl: int) -> void:
	if lvl >= 2:
		chains_made += 1
	if lvl >= 3:
		_shake(0.2)
	if lvl >= CHAIN_END_MIN_CHAIN:
		_chain_end_pending = true
		_flush_chain_end()


## ChainEnd never covers Ra's falcon call: if the call is still ringing, it plays the moment the call ends.
func _flush_chain_end() -> void:
	if _chain_end_pending and (god_voice_player == null or not god_voice_player.playing):
		_chain_end_pending = false
		UiSfx.play("chain_end")


func _check_phase() -> void:
	if not stage.is_empty():
		_check_stage()
		return
	if tutorial != null:
		return
	if boss != null:
		return   # the boss phase ends with the defeat scene (BossFight.update)
	if _boss_due():
		return   # the points keep counting, but a fast player would not skip the boss of this phase
	var next := phase
	while score >= Data.phase_start_points(next + 1):
		next += 1
	if next != phase:
		var entered := next - phase      # a huge clear can cross two phases: the stops of both are kept
		phase = next
		if stage.is_empty():
			board.types = 6 if phase >= Data.LOTUS_PHASE else 5   # 11. the lotus joins from phase III in free runs
		_apply_rise()
		relic_offers_pending += entered
		for p in entered:
			if (phase - p) % SHOP_EVERY == 0:
				shop_pending = true
		phase_hold = PHASE_HOLD
		phase_banner_due = true
		if event_run != null:
			event_run.on_phase()
		cards.on_phase()
		_save_run()
		_phase_banner()


## The phase banner, once the ribbon already on screen (a wave that has just dropped) was read.
func _phase_banner() -> void:
	if banner_left > 0.0:
		return
	phase_banner_due = false
	_banner(tr("BANNER_PHASE") % _roman(phase))
	_sfx("phase", 1.0, -3.0)
	_portrait_trigger_emotion("victory", 2.0)


## True while the phase banner has to be read: the stack does not rise and no wave drops. Rewards do not hold the board.
func phase_held() -> bool:
	return phase_hold > 0.0 or phase_banner_due


## True while the stack, the waves and the news wait for the phase banner or the notice before a boss.
func board_held() -> bool:
	return phase_held() or boss_notice != null


## True once the notice ran its time and the run waits for the cutscene: no new drag, swap or spell aim.
func boss_locked() -> bool:
	return boss_notice != null and boss_notice_t >= BOSS_NOTICE_FOR


## Runs with the live board: the phase banner is read whole; the rewards of the run go to their ribbon as soon as they are earned.
func _hold_step(real_delta: float) -> void:
	if phase_banner_due:
		_phase_banner()
	else:
		phase_hold = maxf(0.0, phase_hold - real_delta)
	if intro_active or counting:
		return
	_try_open_choices()
	if not news_due.is_empty() and not rewards.busy() and not board_held() and banner_left <= 0.0:
		_banner(news_due.pop_front())
	board.rise_held = board_held()

## Clock of a wave: one that is due while a ribbon is being read waits for it (its card stays at the last second).
func _wave_clock(t: float, delta: float) -> float:
	return maxf(t - delta, 0.02) if banner_left > 0.0 else t - delta


func _check_upgrade_milestone() -> void:
	if tutorial != null or game_over or finalized:
		return
	if spells.ankh_phase != "":
		if score >= spells.next_upgrade_score and not spells.eligible_upgrades().is_empty():
			upgrade_due = true
		return
	while score >= spells.next_upgrade_score:
		var n: int = spells.next_upgrade_score
		var eligible := spells.check_upgrade_milestone(score)
		if spells.next_upgrade_score <= n:
			break
		upgrade_due = false
		if eligible.is_empty():
			continue
		var drawn := FairDraw.upgrades(rng_relics, eligible, upgrade_owed)
		upgrade_owed = drawn.owed
		rewards.add({"kind": "spell", "n": n, "ids": drawn.picks.duplicate(), "cursed": ""})


## A choice of the run as a poster over the frozen board (scripts/ui/choice_board.gd). `taken` receives the id of the chosen card.
func _open_choice(data: Dictionary, taken: Callable) -> ChoiceBoard:
	choosing_upgrade = true
	board.running = false
	right_pillar.set_meta("y0", -1.0)
	rp_y = -1.0
	Engine.time_scale = 1.0
	data.home = _choice_home
	var layer := ChoiceBoard.new()
	hud.add_child(layer)
	layer.setup(self, data)
	layer.closed.connect(func(id: String) -> void:
		taken.call(id)
		if shop.visiting():
			shop.level_picked()   # the "Spell Level" card: back to the fair
			return
		_back_to_board())
	return layer


## A screen of the run is over (the single reward screen, the fair): the board comes back after a 3-2-1, so that the player finds
## their place on it again (creator, 2026-12-23). Until then the run is stopped as in the choice, but the pause and the save work.
func _back_to_board() -> void:
	choosing_upgrade = false
	var won := not stage.is_empty() and boss == null and _goal_value() >= _goal_target()   # nothing left to play
	if not count_back or won or game_over:
		_play_on()
		return
	choosing_upgrade = true
	board.running = false
	_count_in(_play_on, COUNT_BACK_DB, false)
	_save_run()


func _play_on() -> void:
	choosing_upgrade = false
	last_move = time - stall_time
	board.running = not paused and not game_over and rhythm_game == null
	_resume_aim()


func _in_choice() -> bool:
	return choosing_upgrade and not counting


## A new Journey trial or boss day whose cutscene is still on screen (no pending choice: closing the app behaves as in the entrance).
func _boss_opening() -> bool:
	return boss_scene != null and not boss_scene_fresh


## Where the chosen card goes: the card of the spell on the pillar, the card bought at the fair, or the god of the HUD for a relic.
func _choice_home(id: String) -> Vector2:
	if shop.visiting():
		var fair: Control = shop.visit_ui.ui
		var at: int = maxi(0, fair.offers.find_custom(func(o): return o.id == "spell_level"))
		return fair.get_global_transform() * fair.card_center(at)
	var idx := spells.order.find(id)
	return left_pillar.global_position + Vector2(SPELL_X, SPELL_Y0 + SPELL_DY * idx) if idx >= 0 else Vector2(360, 150)


## With `title` / `sub` it is the "Spell Level" card of the shop, which offers every spell that can still grow.
func _open_upgrade_modal(eligible: Array, title := "", sub := "") -> void:
	var drawn := FairDraw.upgrades(rng_relics, eligible, upgrade_owed) if title == "" else {"picks": eligible.slice(0, 4), "owed": upgrade_owed}
	upgrade_owed = drawn.owed
	upgrade_layer = _open_choice(ChoiceBoard.spells(self, drawn.picks, title, sub), func(sid: String) -> void:
		upgrade_layer = null
		_take_spell(sid))


## Applies one spell upgrade of a reward.
func _take_spell(sid: String) -> void:
	spells.upgrade_spell(sid)
	var idx := spells.order.find(sid)
	if idx >= 0:
		spell_pulse[idx] = 1.0


## Shop card "Coração Radiante" (shop prototype wiring): each of up to 3 copies adds +1x to the radiant charge
## multiplier (base 1.5x in SpellController). Serialized with the run through SpellController.to_dict().
func apply_shop_radiant_heart(stacks: int) -> void:
	if spells != null:
		spells.set_radiant_heart_stacks(stacks)


# ---------------- Relics (roguelite layer) ----------------

## Sums the mods of the run's relics (and their synergies). Relic effects in the 3D game: score, combo and chain
## bonuses, stack speed, gold; the old "god's power" mods charge Ra's spells instead.
func _recompute_relic_mods() -> void:
	relic_mods = {"score_mult": 0.0, "combo_mult": 0.0, "chain_mult": 0.0, "power_mult": 0.0, "rise_mult": 1.0,
		"rise_curse": 0.0, "coin_chain": 0, "coin_mult": 0.0, "double_power": false,
		"ink_bonus": 0.0, "sun_cols": 0, "seq_bonus": 0.0, "stop_time": 0.0, "chain_bonus_mult": 1.0,
		"no_stop": false, "rock_hits": 0, "mummy_hits": 0, "seal_hits": 0, "echo_sistrum": false, "coin_rate": 0, "grace_bonus": 0.0,
		"wave_late": 0.0, "wave_early": 0.0, "hat": 0, "tithe": 0, "vault": 0, "corner": 0, "seq_cap": 0,
		"scales": 0, "kyphi": 0, "neith": 0, "brush": 0, "net": 0, "barque": 0, "mask": 0, "boss_revive": 0,
		"charge_x2": 0}
	var add := func(m: Dictionary) -> void:
		for k in m:
			if k == "rise_mult" or k == "chain_bonus_mult":
				relic_mods[k] *= float(m[k])
			elif k == "double_power" or k == "no_stop" or k == "echo_sistrum":
				relic_mods[k] = true
			elif k == "rock_hits" or k == "mummy_hits" or k == "seal_hits":
				relic_mods[k] = int(m[k]) if int(relic_mods[k]) <= 0 else mini(int(relic_mods[k]), int(m[k]))
			elif relic_mods.has(k):
				relic_mods[k] += m[k]
	for id in relics:
		add.call(Data.relic(id).mods)
	for syn in Data.SYNERGIES:
		var all := true
		for id in syn.ids:
			if not (id in relics):
				all = false
		if all:
			add.call(syn.mods)
	spells.charge_mult = (1.0 + float(relic_mods.power_mult)) * (2.0 if relic_mods.double_power else 1.0) * (2.0 if int(relic_mods.get("charge_x2", 0)) > 0 else 1.0)
	spells.ink_bonus = float(relic_mods.ink_bonus)
	spells.beam_extra_cols = int(relic_mods.sun_cols)
	if board != null:
		board.freeze_mult = 1.0 + float(relic_mods.stop_time)
		board.no_stop = bool(relic_mods.no_stop)
		board.rock_hits = int(relic_mods.rock_hits) if int(relic_mods.rock_hits) > 0 else Board.ROCK_HITS
		board.mummy_hits = int(relic_mods.mummy_hits) if int(relic_mods.mummy_hits) > 0 else Board.MUMMY_HITS
		board.seal_hits = int(relic_mods.seal_hits) if int(relic_mods.seal_hits) > 0 else Board.SEAL_HITS
		board.coin_every = COIN_EVERY[clampi(int(relic_mods.coin_rate), 0, COIN_EVERY.size() - 1)]
		board.grace_time = Board.GRACE_TIME + float(relic_mods.grace_bonus)
	if shop != null:
		shop.apply()


## Seconds per row at `p`: linear from RISE_SPR_P1 (phase 1) to RISE_SPR_P8 (phase 8); above phase 8 it keeps
## accelerating by x RISE_ABOVE_8_FACTOR per phase down to a floor of RISE_FLOOR (creator, 2026-12-21).
func rise_spr_for_phase(p: int) -> float:
	if p <= RISE_FAST_PHASE:
		var k := clampf(float(p - 1) / float(RISE_FAST_PHASE - 1), 0.0, 1.0)
		return lerpf(RISE_SPR_P1, RISE_SPR_P8, k)
	return maxf(RISE_FLOOR, RISE_SPR_P8 * pow(RISE_ABOVE_8_FACTOR, float(p - RISE_FAST_PHASE)))


func _apply_rise() -> void:
	var spr := maxf(RISE_FLOOR, rise_spr_for_phase(phase) / (1.0 + Data.ASCENSION_RISE * ascension))
	board.rise_speed = (Board.CELL / spr) * float(relic_mods.rise_mult) * (1.0 + float(relic_mods.rise_curse))


## Relics that do something in the 3D game.
func _relic_usable(id: String) -> bool:
	var m: Dictionary = Data.relic(id).get("mods", {})
	# per-relic copy cap (Djed Pillar: +15% spell charge per copy, at most 3 copies; creator, 2026-12-21)
	var cap := int(Data.relic(id).get("max_copies", 0))
	if cap > 0 and relics.count(id) >= cap:
		return false
	if cards != null and not cards.usable(id):
		return false
	# Ink Pot / Sun Lens only change Ra's spells: not offered to a god without them
	if float(m.get("ink_bonus", 0.0)) > 0.0 and not ("line_cut" in spells.order):
		return false
	if int(m.get("sun_cols", 0)) > 0 and not ("sun_beam" in spells.order):
		return false
	# Nub Purse: three copies reach the fastest coin rate (1 in 5 rows); a fourth would do nothing
	if m.has("coin_rate") and int(relic_mods.get("coin_rate", 0)) >= COIN_EVERY.size() - 1:
		return false
	# The Sequence window has a hard cap: once another copy would pass Data.SEQ_WINDOW_MAX (5 s), the relic
	# leaves the offer pool.
	var seq_bonus := float(m.get("seq_bonus", 0.0))
	if seq_bonus > 0.0:
		var run_bonus := 0.0
		for rid in relics:
			run_bonus += float(Data.relic(rid).get("mods", {}).get("seq_bonus", 0.0))
		if SEQ_WINDOW + run_bonus + seq_bonus > Data.SEQ_WINDOW_MAX + 0.001:
			return false
	return true


## Ids of the relics (and cursed ones) already waiting in a reward row.
func _waiting_relics() -> Dictionary:
	var out := {}
	if rewards == null:
		return out
	for item in rewards.items:
		if String(item.get("kind", "")) != "relic":
			continue
		for id in item.get("ids", []):
			out[String(id)] = true
		var c := String(item.get("cursed", ""))
		if c != "":
			out[c] = true
	return out


func _is_cursed_relic(id: String) -> bool:
	for c in Data.CURSED_RELICS:
		if String(c.id) == id:
			return true
	return false


func _roll_relic_offer() -> Array:
	var waiting := _waiting_relics()
	var pool := []
	for r in Data.RELICS:
		var id := String(r.get("id", ""))
		if r.is_empty() or not _relic_usable(id):
			continue
		if not r.stack and (id in relics or waiting.has(id)):
			continue
		pool.append(id)
	var weights := Data.weights_for_level(phase)
	var copies := {}
	for id in relics:
		copies[id] = int(copies.get(id, 0)) + 1
	var out := []
	for i in 3:
		if pool.is_empty():
			break
		var id := Data.weighted_pick(pool, rng_relics, weights, copies)
		out.append(id)
		pool.erase(id)
	if phase >= 3:
		var cursed := []
		for c in Data.CURSED_RELICS:
			if not (c.id in relics) and not waiting.has(c.id) and _relic_usable(c.id):
				cursed.append(c.id)
		if not cursed.is_empty():
			out.append(FairDraw.cursed(rng_relics, cursed))
	return out


## Intake of the run's stops: turns the pending relic offers and the due spell upgrade milestones into items of the reward
## queue. It never opens a screen; the fair and the boss wait for the queue to drain (RewardQueue.busy()).
func _try_open_choices() -> void:
	if choosing_upgrade or game_over or finalized or collapse:
		return
	while relic_offers_pending > 0:
		relic_offers_pending -= 1
		var offer := _roll_relic_offer()
		if offer.is_empty():
			continue
		var ids := []
		var cursed := ""
		for id in offer:
			var sid := String(id)
			if _is_cursed_relic(sid):
				cursed = sid
			else:
				ids.append(sid)
		rewards.add({"kind": "relic", "n": phase - relic_offers_pending, "ids": ids, "cursed": cursed})
	_check_upgrade_milestone()


## Opens the Feira do Nilo inside the run (GDD §8.1): scripts/modes/shop_visit.gd over the frozen board.
func _open_shop() -> void:
	shop.open_visit()


## The relic of a new phase, on the same poster as the spell upgrade; the cursed one lies under the others.
func _open_relic_modal(offer: Array) -> void:
	relic_layer = _open_choice(ChoiceBoard.relics(self, offer), func(id: String) -> void:
		relic_layer = null
		_take_relic(id))


## Applies one relic of a reward.
func _take_relic(id: String) -> void:
	var waves_before: float = cards.wave_mult()
	relics.append(id)
	Save.stat_add("relics_picked")
	run_tally.report("relics", 1)
	Save.stat_max("relic_seen_" + id, 1)
	var m: Dictionary = Data.relic(id).mods
	if m.has("power_now"):
		for sid in spells.order:
			spells.spells[sid].charge = minf(100.0, float(spells.spells[sid].charge) + float(m.power_now))
	if m.has("free_retry"):
		free_retries += int(m.free_retry)
	_recompute_relic_mods()
	cards.rescale_waves(waves_before)
	_apply_rise()


## The single screen of every reward accumulated in the run (scripts/ui/reward_board.gd), over the frozen board.
func _open_rewards() -> void:
	if game_over or finalized or reward_layer != null:
		return
	choosing_upgrade = true
	board.running = false
	right_pillar.set_meta("y0", -1.0)
	rp_y = -1.0
	Engine.time_scale = 1.0
	reward_layer = load("res://scripts/ui/reward_board.gd").new()
	hud.add_child(reward_layer)
	reward_layer.setup(self, rewards)
	reward_layer.closed.connect(func() -> void:
		reward_layer = null
		_back_to_board())


func _roman(n: int) -> String:
	return Data.roman(n)


# ---------------- Left Pillar Spell Aiming (4s Slow-Mo + 10s Fail Cooldown) ----------------

func _begin_spell_aim(spell_id: String) -> void:
	if paused or game_over or choosing_upgrade or boss_locked() or spells.ankh_phase != "" or rhythm_game != null:
		return
	if seal_blocking():
		# negative seal block: every spell is sealed while one is on the board (creator: "proíbe o jogador de realizar
		# qualquer magia")
		seal_deny_t = 0.45
		_sfx("shatter", 1.7, -18.0)
		return
	if spell_id == "rhythm":
		# Set spell 4: the card starts it at once, no drawing and no slow-motion aim.
		if spells.aiming_spell != "" or not spells.is_ready("rhythm"):
			return
		_start_rhythm()
		return
	if spell_id in ["high_tide", "scaly_block"]:
		# Sobek: refused at the card before the aim opens; the charge stays and there is no cooldown.
		if spells.aiming_spell == "" and spells.is_ready(spell_id):
			var unmet: bool = (spell_id == "high_tide" and not spells.can_cast_high_tide(board)) or (spell_id == "scaly_block" and not board.sobek.any_scaly_target())
			if unmet:
				seal_deny_t = 0.45
				spell_tilt[spells.order.find(spell_id)] = 1.0   # the card shakes its head
				_sfx("shatter", 1.7, -18.0)
				return
	if not spells.begin_aim(spell_id):
		return
	Engine.time_scale = AIM_SLOW
	aim_points.clear()
	aim_strokes.clear()
	aim_drawing = false
	_draw_cast_t = -1.0
	mummy_pick.clear()
	copy_beat_pick.clear()
	pull_strings_pick.clear()
	taut_string_pick.clear()
	_mummy_step_i = 0
	sun_beam_col = 2
	sun_dragging = false
	aim_overlay.visible = true
	aim_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	if spell_id == "sun_beam":
		spell_fx.sun_aim_show(sun_beam_col, spells.sun_beam_cols(sun_beam_col).cols.size())
	if spell_id == "mummy_path":
		# Creator's pick 2026-12-19 (kit C "Sopro do Duat"): Mummy Path's own aim sound.
		_sfx("anubis_mummy_aim", 1.0, -4.0)
	elif spell_id == "linen_wrap":
		# Creator's pick 2026-12-19 (kit B "Tranca do Sarcofago"): Linen Bindings' own aim sound.
		_sfx("anubis_linen_aim", 1.0, -4.0)
	elif spell_id == "ankh_return":
		# Creator's pick 2026-12-19 (kit A "Pulso do Ankh"): Ankh of Return's own aim sound.
		_sfx("anubis_ankh_aim", 1.0, -4.0)
	elif spell_id == "duat_flames":
		# Creator's pick 2026-12-20 (kit A "Brasa Azul"): Duat Flames' own aim sound.
		_sfx("anubis_duat_aim", 1.0, -4.0)
	elif spell_id in ["copy_beat", "drumming", "drum_block"]:
		pass   # Set stays silent: the artist adds his sounds
	elif spell_id in ["pull_strings", "free_strings", "set_puppet", "taut_string"]:
		pass   # Horus stays silent: his sounds come later
	elif spell_id in ["high_tide", "hungry_wave", "scaly_block", "open_jaws"]:
		pass   # Sobek stays silent: his sounds come later
	else:
		_sfx("cutin", 1.15, -4.0)


func _end_aim_ui() -> void:
	UiSfx.stroke_stop()   # failure / interruption cuts the gesture sound (a normal release keeps its tail)
	Engine.time_scale = 1.0
	aim_overlay.visible = false
	aim_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_points.clear()
	aim_strokes.clear()
	aim_drawing = false
	_draw_cast_t = -1.0
	mummy_pick.clear()
	copy_beat_pick.clear()
	pull_strings_pick.clear()
	taut_string_pick.clear()
	sun_dragging = false
	if spell_fx != null:
		spell_fx.sun_aim_hide()


## An aim still open when the game runs again (after a pause or a choice) goes on in slow motion.
func _resume_aim() -> void:
	if board.running and spells.aiming_spell != "":
		Engine.time_scale = AIM_SLOW


## Ends an aim without casting it: the charge stays and there is no cooldown.
func _drop_aim() -> void:
	spells.aiming_spell = ""
	spells.aim_time_left = 0.0
	_end_aim_ui()


## Sobek spell 2 (Onda Faminta): the tap picked the column; casts only when the column can be bitten.
func _cast_hungry_wave(col: int) -> bool:
	var res: Dictionary = spells.cast_hungry_wave(board, col)
	if not bool(res.get("ok", false)):
		return false
	_spell_was_cast()
	_end_aim_ui()
	_portrait_trigger_emotion("spell", 1.5)
	return true


## Keeps the board's wave (rules) and the spell's time (controller) from outliving each other.
func _sync_sobek_wave() -> void:
	if board == null or board.sobek == null or spells == null:
		return
	if board.sobek.wave_active() and not spells.is_hungry_wave_active():
		board.sobek.end_wave()
	elif spells.is_hungry_wave_active() and not board.sobek.wave_active():
		spells.end_hungry_wave()


func _on_aim_input(ev: InputEvent) -> void:
	var sid := spells.aiming_spell
	if sid == "":
		return
	if sid == "sun_beam":
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				sun_dragging = true
				sun_drag_start = ev.position
				sun_beam_col = clampi(int((ev.position.x - BOARD_POS.x) / Board.CELL), 0, Board.COLS - 1)
				spell_fx.sun_aim_move(sun_beam_col)
			else:
				sun_dragging = false
		elif ev is InputEventMouseMotion and sun_dragging:
			var next_col := clampi(int((ev.position.x - BOARD_POS.x) / Board.CELL), 0, Board.COLS - 1)
			if next_col != sun_beam_col:
				sun_beam_col = next_col
				spell_fx.sun_aim_move(sun_beam_col)
				sun_drag_start = ev.position
			var dy: float = ev.position.y - sun_drag_start.y
			var dx: float = absf(ev.position.x - sun_drag_start.x)
			if dy < 0.0:
				sun_drag_start = ev.position
			elif dy >= 55.0 and dy > dx * 1.15:
				_fire_sun_beam(sun_beam_col)
	elif sid == "line_cut":
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				aim_drawing = true
				aim_points = [ev.position]
			elif aim_drawing:
				aim_drawing = false
				UiSfx.stroke_end()
				if aim_points.size() >= 2:
					aim_strokes.append(aim_points.duplicate())
				aim_points.clear()
				if aim_strokes.size() >= spells.strokes_allowed or spells.ink_used >= spells.ink_budget * 0.95:
					_finish_line_cut()
		elif ev is InputEventMouseMotion and aim_drawing:
			var prev: Vector2 = aim_points.back()
			var dist := prev.distance_to(ev.position) / Board.CELL
			if dist > 0.05 and spells.ink_used + dist <= spells.ink_budget:
				spells.ink_used += dist
				aim_points.append(ev.position)
				UiSfx.stroke_move()
			elif spells.ink_used + dist > spells.ink_budget:
				aim_drawing = false
				UiSfx.stroke_end()
				if aim_points.size() >= 2:
					aim_strokes.append(aim_points.duplicate())
				aim_points.clear()
				_finish_line_cut()
	elif sid == "hungry_wave":
		# Sobek spell 2: one tap anywhere in the width of the well picks that column (below the last row too).
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			var wave_pos: Vector2 = (ev.position as Vector2) - BOARD_POS
			if wave_pos.x >= 0.0 and wave_pos.x < float(Board.COLS) * Board.CELL:
				_cast_hungry_wave(clampi(int(floor(wave_pos.x / Board.CELL)), 0, Board.COLS - 1))
	elif sid == "copy_beat":
		# Set spell 1: tap blocks to pick them (1 / 2 / 2 by level); the last pick casts. No drawing glyph.
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			var cell: Vector2i = board.pos_to_cell((ev.position as Vector2) - BOARD_POS)
			if cell.x >= 0 and board.can_copy_beat_target(cell):
				var blk = board.grid[cell.y][cell.x]
				if blk != null and not copy_beat_pick.any(func(b): return is_same(b, blk)):
					copy_beat_pick.append(blk)
					if copy_beat_pick.size() >= spells.copy_beat_target_count():
						_cast_copy_beat()
	elif sid == "pull_strings":
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			var pcell: Vector2i = board.pos_to_cell((ev.position as Vector2) - BOARD_POS)
			if board.can_pull_strings_target(pcell, spells.pull_strings_allow_negative()):
				var pblk = board.grid[pcell.y][pcell.x] if pcell.x >= 0 and pcell.y >= 0 and pcell.x < Board.COLS and pcell.y < Board.ROWS else null
				if pblk != null and not pull_strings_pick.any(func(b): return is_same(b, pblk)):
					pull_strings_pick.append(pblk)
					if pull_strings_pick.size() >= spells.pull_strings_target_count():
						_cast_pull_strings()
	elif sid == "taut_string":
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			var tcell: Vector2i = board.pos_to_cell((ev.position as Vector2) - BOARD_POS)
			if board.can_taut_string_target(tcell):
				var tblk = board.grid[tcell.y][tcell.x] if tcell.x >= 0 and tcell.y >= 0 and tcell.x < Board.COLS and tcell.y < Board.ROWS else null
				if tblk != null and not taut_string_pick.any(func(b): return is_same(b, tblk)):
					taut_string_pick.append(tblk)
					if taut_string_pick.size() >= spells.taut_string_count() * 2:
						_cast_taut_string()
	elif sid == "mummy_path":
		# Anubis spell 1: tap blocks to mark them (1 / 2 / 3 by level); the Nth tap casts. No drawing glyph.
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			var cell: Vector2i = board.pos_to_cell((ev.position as Vector2) - BOARD_POS)
			mummy_pick = mummy_pick.filter(func(b): return board.set_block_cell(b).x >= 0)
			if cell.x >= 0 and board.can_mummy_target(cell):
				var blk = board.grid[cell.y][cell.x]
				if blk != null and not mummy_pick.any(func(b): return is_same(b, blk)):
					mummy_pick.append(blk)
					_sfx("anubis_mummy_pick", 1.0 + 0.08 * float(mummy_pick.size() - 1), -5.0)
					if mummy_pick.size() >= spells.mummy_target_count():
						_cast_mummy_path()
	else:
		# Drawing spells: Ra's divine_light (triangle) / light_burst (X) and Anubis's linen_wrap (3 loops),
		# ankh_return (ankh) and duat_flames (scales). A drawing is never refused and never gets a cooldown: once the
		# gesture reaches DRAW_CAST_MIN, or the aim time runs out with something drawn, it casts and is graded
		# (NICE / GOOD / PERFECT add bonus points, TRY_AGAIN loses 250) (creator, 2026-12-24).
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				aim_drawing = true
				_draw_cast_t = -1.0
				_draw_check_t = 0.0
				aim_points = [ev.position]
			elif aim_drawing:
				aim_drawing = false
				UiSfx.stroke_end()
				if _stroke_length(aim_points) >= SpellCtrl.DRAW_STROKE_MIN:
					aim_strokes.append(aim_points.duplicate())
				aim_points.clear()
				if _strokes_length(aim_strokes) >= SpellCtrl.DRAW_CAST_MIN:
					if aim_strokes.size() >= SpellCtrl.stencil_strokes(sid):
						_cast_drawing_spell(sid)
					elif not _try_draw_perfect_cast(sid) and SpellCtrl.stencil_strokes(sid) > 1 and aim_strokes.size() < SpellCtrl.stencil_strokes(sid):
						# multi-stroke spell: give the player a moment to lift and draw the next stroke
						_draw_cast_t = SpellCtrl.DRAW_PAUSE_CAST
		elif ev is InputEventMouseMotion and aim_drawing:
			aim_points.append(ev.position)
			UiSfx.stroke_move()


func _finish_line_cut() -> void:
	var hit := {}
	for st in aim_strokes:
		for i in range(st.size()):
			var p: Vector2 = st[i] - BOARD_POS
			var c: Vector2i = board.pos_to_cell(p)
			if c.x >= 0:
				hit[c] = true
			if i > 0:
				var p0: Vector2 = st[i - 1] - BOARD_POS
				for step in 5:
					var mid := p0.lerp(p, float(step) / 5.0)
					var mc: Vector2i = board.pos_to_cell(mid)
					if mc.x >= 0:
						hit[mc] = true
	if hit.is_empty():
		spells.cast_line_cut(board, [])
		_end_aim_ui()
		return
	var strokes: Array = []
	for st in aim_strokes:
		var w := []
		for q in st:
			var bp: Vector2 = q - BOARD_POS
			w.append(Vector3(bp.x / PX, -bp.y / PX, 0.0))
		strokes.append(w)
	var cells: Array = hit.keys()
	spells.commit_aim("line_cut")
	_spell_was_cast()
	_portrait_trigger_emotion("spell", 1.5)
	_end_aim_ui()
	var lc_mult := 1.35 if spells.get_level("line_cut") >= 3 else 1.0   # cast_line_cut scores synchronously
	spell_fx.line_cut(strokes, cells, func(plan: Dictionary) -> void:
		_spell_impact(plan, func() -> void:
			_active_power_score_mult = lc_mult
			spells.cast_line_cut(board, cells)
			_active_power_score_mult = 1.0))


func _stroke_length(pts: Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += (pts[i] as Vector2).distance_to(pts[i - 1])
	return total


func _strokes_length(strokes: Array) -> float:
	var total := 0.0
	for st in strokes:
		total += _stroke_length(st)
	return total


## Board center used by the drawing stencil and grader.
func _draw_mid() -> Vector2:
	return BOARD_POS + Vector2(Board.COLS * Board.CELL * 0.5, Board.ROWS * Board.CELL * 0.5)


## Casts right away when the drawing so far (finished strokes plus the open stroke under the finger) is already
## PERFECT, so a finished drawing never waits for the finger to lift or the aim time to end (creator, 2026-12-24).
func _try_draw_perfect_cast(sid: String) -> bool:
	var strokes: Array = aim_strokes.duplicate(true)
	if aim_drawing and aim_points.size() >= 2:
		strokes.append(aim_points.duplicate())
	if strokes.is_empty() or _strokes_length(strokes) < SpellCtrl.DRAW_CAST_MIN:
		return false
	if SpellCtrl.drawing_correctness(sid, strokes, _draw_mid()) < SpellCtrl.GRADE_PERFECT_MIN:
		return false
	if aim_drawing:
		if aim_points.size() >= 2:
			aim_strokes.append(aim_points.duplicate())
		aim_points.clear()
		aim_drawing = false
		UiSfx.stroke_end()
	_draw_cast_t = -1.0
	_cast_drawing_spell(sid)
	return true


## Casts a drawing spell (Ra's divine_light / light_burst, Anubis's linen_wrap / ankh_return / duat_flames) and
## awards the drawing grade (NICE +100, GOOD +500, PERFECT +1000; TRY_AGAIN -250). The spell always comes out:
## never refused, no cooldown (creator, 2026-12-24).
func _cast_drawing_spell(sid: String) -> void:
	if spells.aiming_spell != sid:
		return
	if sid == "high_tide" and not spells.can_cast_high_tide(board):
		_drop_aim()
		return
	if sid == "scaly_block" and not board.sobek.any_scaly_target():
		_drop_aim()
		return
	var strokes: Array = aim_strokes.duplicate(true)
	aim_strokes.clear()
	_draw_cast_t = -1.0
	_spell_was_cast()
	var mid := _draw_mid()
	var grade := SpellCtrl.grade_drawing(sid, strokes, mid)
	if sid == "divine_light":
		spells.cast_divine_light(board)
		spell_fx.divine_cast()
		matchable_refresh_t = 0.0
		_sfx("divine_light", 1.0, -3.0, 0.08)   # Option A "Luz morna", chosen by the creator (2026-12-16)
	elif sid == "light_burst":
		var lb: Dictionary = spells.cast_light_burst(board)
		spell_fx.light_burst_mark(lb.marked)
		_sfx("phase", 1.2, -3.0)
	elif sid == "linen_wrap":
		spells.cast_linen_wrap(board)
		board.top_wrap = true
		_wrap_was_active = true
		if wrap_overlay != null:
			wrap_overlay.visible = true
		_impact(2, 0.26, HUDB_PORTRAIT_POS + Vector2(76, 114.0 + safe_top - layout_y))
		# Creator's pick 2026-12-19 (kit B "Tranca do Sarcofago"): own cast sound; the grade sound plays on top.
		_sfx("anubis_linen_cast", 1.0, -3.0)
	elif sid == "duat_flames":
		var df: Dictionary = spells.cast_duat_flames(board)
		_duat_mark_fx(df.get("marked", []))
		# Creator's pick 2026-12-20 (kit A "Brasa Azul"): own cast sound; the grade sound plays on top.
		_sfx("anubis_duat_cast", 1.0, -4.0)
	elif sid == "drumming":
		spells.cast_drumming(board)
		board.drumming_active = true
	elif sid == "drum_block":
		spells.cast_drum_block(board)
	elif sid == "free_strings":
		spells.cast_free_strings(board)
		_sync_swap_flags()
	elif sid == "set_puppet":
		spells.cast_set_puppet(board)
	elif sid == "high_tide":
		spells.cast_high_tide(board)
	elif sid == "open_jaws":
		spells.cast_open_jaws(board)
	_end_aim_ui()
	_portrait_trigger_emotion("spell", 1.5)
	if sid == "ankh_return":
		_begin_ankh_flow()
	elif sid == "scaly_block":
		spells.begin_scaly_pick(board)
		_update_ankh_overlay()
	_award_drawing_grade(grade, mid, sid != "ankh_return" and sid != "scaly_block", strokes.size() > SpellCtrl.stencil_strokes(sid))
	shop.on_drawing(sid, grade)


func _award_drawing_grade(grade: String, at: Vector2, show_callout: bool = true, many_strokes: bool = false) -> void:
	if grade == SpellCtrl.GRADE_TRY_AGAIN:
		if many_strokes:
			return   # many strokes is never a bad drawing: no penalty, no miss callout and no miss sound (creator, 2026-12-24)
		# a missed drawing loses points (creator, 2026-12-24): no gain label and no popup, the callout stays the same
		score = maxi(0, score - SpellCtrl.GRADE_MISS_PENALTY)
		draw_misses += 1
		if show_callout:
			_grade_callout(grade, at)
		else:
			_sfx("grade_miss", 1.0, -3.0, 0.08)
		return
	var pts: int = int(SpellCtrl.GRADE_POINTS.get(grade, 0))
	if pts <= 0:
		return
	if grade == SpellCtrl.GRADE_PERFECT:
		Save.stat_add("drawings_perfect")
		run_tally.report("perfect", 1)
		cards.on_perfect(at)
	score += pts
	_gain(pts)
	_popup(pts, at)
	if show_callout:
		_grade_callout(grade, at)
	else:
		_sfx("grade_" + grade, 1.0, -3.0, 0.08)   # the offer panel takes the top of the board: no slab banner over it
	_check_phase()
	_check_upgrade_milestone()


## Rating slab for a graded spell drawing: NICE sandstone (+100), GOOD emerald (+500), PERFECT gold (+1000), and
## TRY_AGAIN carnelian with its own failure sound (-250 points). The missed drawing still casts the spell, no cooldown.
func _grade_callout(grade: String, at: Vector2) -> void:
	var kind := "sand"
	var word_font := "num"
	var word_size := 50
	var slab_x := 196.0
	var slab_w := 328.0
	var strength := 0.0
	match grade:
		SpellCtrl.GRADE_PERFECT:
			kind = "gold"
			strength = 0.25
			_sfx("grade_perfect", 1.0, -3.0, 0.08)
		SpellCtrl.GRADE_GOOD:
			kind = "emerald"
			strength = 0.14
			_sfx("grade_good", 1.0, -3.0, 0.08)
		SpellCtrl.GRADE_TRY_AGAIN:
			kind = "carnelian"
			word_font = "head"
			word_size = 34
			slab_x = 86.0
			slab_w = 548.0
			_sfx("grade_miss", 1.0, -3.0, 0.08)
		_:
			_sfx("grade_nice", 1.0, -3.0, 0.08)
	for ch in callouts.get_children():
		if ch.has_meta("callout"):
			ch.queue_free()
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.position = Vector2(0, _callout_y(at))
	root.set_meta("callout", root.position.y)
	root.rotation = -0.105
	callouts.add_child(root)
	var slab := StoneUi.panel(kind, Vector2(slab_x, 26), Vector2(slab_w, 84))
	root.add_child(slab)
	var word := tr("GRADE_" + grade.to_upper())
	# ink follows the slab: brown on paper and gold, cream on the dark petrol and red (GOOD was brown on petrol)
	var w := _font_label(word, word_size, StoneUi.ink_for(kind), word_font)
	w.size = Vector2(slab_w - 8.0, 80)
	w.position = Vector2(slab_x + 4.0, 26)
	w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	w.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(w)
	if strength > 0.0:
		if grade == SpellCtrl.GRADE_PERFECT:
			_impact(2, strength, at, false)   # visual/tactile impact only: the chosen grade sound plays instead of the boom
		else:
			_shake(strength)
	_animate_callout_slab(root, slab, 0.8)


## A spell left the player's hand (the modifiers of the daily event answer to it).
func _spell_was_cast() -> void:
	if modifiers != null:
		modifiers.on_cast()
	if cards != null:
		cards.on_cast()


## Sun Beam: the FX fires from the aiming sun; the column is destroyed at its impact frame.
func _fire_sun_beam(col: int) -> void:
	var info := spells.sun_beam_cols(col)
	spells.commit_aim("sun_beam")
	_spell_was_cast()
	_portrait_trigger_emotion("spell", 1.5)
	spell_fx.sun_fire(info.cols, info.bottom_row, func(plan: Dictionary) -> void:
		_spell_impact(plan, func() -> void: spells.cast_sun_beam(board, col)))
	_end_aim_ui()


## Set spell state (creator, 2026-12-24): picked blocks of copy_beat and the running rhythm mini-game.
const RhythmGameScript = preload("res://scripts/modes/rhythm_game.gd")
var copy_beat_pick: Array = []
var pull_strings_pick: Array = []
var taut_string_pick: Array = []
var rhythm_game = null
var rhythm_hits := 0
var rhythm_last_hits := 0

# =====================================================================================================
# Anubis spell flows (creator, 2026-12-19)
# =====================================================================================================

func _is_anubis_spell(sid: String) -> bool:
	return sid in ["mummy_path", "linen_wrap", "ankh_return", "duat_flames"]


## Anubis spell 1: the picked cells start their 1.5 s bandaging (Board.make_walk_mummy -> wrap_to); they only
## become walking mummies when the wrap ends (Board.walker_ready). Lv.3 also wraps up to 3 negative blocks as
## white universal mummies (handled inside SpellController.cast_mummy_path).
func _cast_mummy_path() -> void:
	var picks: Array = []
	for b in mummy_pick:
		var at: Vector2i = board.set_block_cell(b)
		if at.x >= 0:
			picks.append(at)
	var res := spells.cast_mummy_path(board, picks)
	_end_aim_ui()
	if not bool(res.get("ok", false)):
		return
	_spell_was_cast()
	_portrait_trigger_emotion("spell", 1.5)
	var cells := {}
	for p in res.get("made", []):
		var c: Vector2i = p
		var bb = board.grid[c.y][c.x]
		cells[c] = (bb != null and int(bb.get("wrap_to", 0)) == 2)
	for p in res.get("white", []):
		cells[p] = true
	for p in cells.keys():
		_wrap_start_fx(p, bool(cells[p]))
	_shake(0.10)
	_sfx("anubis_mummy_wrap", 1.0, -4.0)


## Set spell 1: the picked blocks copy onto their diagonal neighbours (Board.copy_beat).
func _cast_copy_beat() -> void:
	var picks: Array = []
	for b in copy_beat_pick:
		var c: Vector2i = board.set_block_cell(b)
		if c.x >= 0:
			picks.append(c)
	if set_fx != null:
		if set_fx.copy.casting():
			_drop_aim()
			return
		if set_fx.copy.cast(picks):
			return   # the mallet is on its way: the copies happen when it lands
	var res := spells.cast_copy_beat(board, picks)
	_end_aim_ui()
	if not bool(res.get("ok", false)):
		return
	_spell_was_cast()


## Horus spell 1 (Puxar os Fios): the picked pairs trade places from anywhere on the board.
func _cast_pull_strings() -> void:
	var cells := []
	for b in pull_strings_pick:
		var c: Vector2i = board.set_block_cell(b)
		if c.x >= 0:
			cells.append(c)
	var res: Dictionary = spells.cast_pull_strings(board, cells)
	_end_aim_ui()
	if not bool(res.get("ok", false)):
		return
	_spell_was_cast()
	_portrait_trigger_emotion("spell", 1.5)


## Horus spell 4 (Fio Esticado): ties strings between the picked pairs of blocks.
func _cast_taut_string() -> void:
	var cells := []
	for b in taut_string_pick:
		var c: Vector2i = board.set_block_cell(b)
		if c.x >= 0:
			cells.append(c)
	var res: Dictionary = spells.cast_taut_string(board, cells)
	_end_aim_ui()
	if not bool(res.get("ok", false)):
		return
	_spell_was_cast()
	_portrait_trigger_emotion("spell", 1.5)


## Vertical/diagonal swaps come from Horus's Free Strings or the daily modifiers; keeps both.
func _sync_swap_flags() -> void:
	if board == null or spells == null:
		return
	var free: bool = spells.is_free_strings_active()
	var mod_v: bool = modifiers != null and modifiers.has(11)
	var mod_d: bool = modifiers != null and modifiers.has(10)
	board.allow_vertical_swap = free or mod_v
	board.allow_diagonal_swap = (free and spells.free_strings_diagonal()) or mod_d


## Set spell 4 (rhythm): the board stops completely while the mini-game lasts. The artist gets the
## events through `rhythm_game` (signals lit / hit / missed / finished) and `rhythm_last_hits`.
func _start_rhythm() -> void:
	if not RhythmGameScript.new().has_targets(board):
		seal_deny_t = 0.45
		_sfx("shatter", 1.7, -18.0)
		return
	var res: Dictionary = spells.cast_rhythm(board)
	if not bool(res.get("ok", false)):
		return
	_spell_was_cast()
	rhythm_game = RhythmGameScript.new()
	rhythm_game.hit.connect(_on_rhythm_hit)
	rhythm_game.finished.connect(_on_rhythm_finished)
	rhythm_hits = 0
	rhythm_game.setup(board, int(res.get("marks", 3)), float(res.get("bonus", 0.0)))
	board.running = false
	_save_run()


func _on_rhythm_hit(_i: int, _cell: Vector2i) -> void:
	rhythm_hits += 1
	_save_run()


func _on_rhythm_finished(hits: int) -> void:
	rhythm_hits = hits
	rhythm_last_hits = hits
	rhythm_game = null
	board.running = not paused and not game_over and not choosing_upgrade and not intro_active and not counting
	_save_run()


func _input(ev: InputEvent) -> void:
	# Sobek spell 2: a left press below the well, under the wave's column, bites it.
	if ev is InputEventMouseButton:
		var wave_mb := ev as InputEventMouseButton
		if wave_mb.button_index == MOUSE_BUTTON_LEFT and wave_mb.pressed:
			var wave_pos: Vector2 = wave_mb.position - board.position
			if wave_pos.y >= float(Board.ROWS) * Board.CELL and board.running and not paused and not game_over and not choosing_upgrade and not boss_locked() and spells.aiming_spell == "" and spells.ankh_phase == "":
				if board.sobek.press(wave_pos):
					get_viewport().set_input_as_handled()
	# Set rhythm: taps on the board answer the mini-game while the board is stopped.
	if rhythm_game == null or paused or game_over or choosing_upgrade:
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var cell: Vector2i = board.pos_to_cell(mb.position - board.position)   # the board sits layout_y below BOARD_POS
			if cell.x >= 0 and rhythm_game.tap(cell):
				get_viewport().set_input_as_handled()


## First beat of the 1.5 s bandaging: a tight ring of linen motes closes around the block.
func _wrap_start_fx(cell: Vector2i, white: bool) -> void:
	if mummy_fx_style >= 1:
		return   # prototypes (--mummy-fx=1|2|3): the effect is the tile itself, no particles on the tile
	var xy := _cell_xy(cell)
	var wp := Vector3(xy.x, xy.y, Z_PIECE + 0.12)
	var col: Color = Color("f4ecd9") if white else _sym_color(int(board.grid[cell.y][cell.x].t)).lightened(0.2)
	for k in 10:
		var a := TAU * float(k) / 10.0
		_spark(wp, col, Vector3(cos(a) * randf_range(1.1, 1.9), sin(a) * randf_range(1.1, 1.9), 0.3),
			randf_range(0.28, 0.4), 0.14)


## End of the bandaging (Board.walker_ready): the block is now a mummy - cream pop + a small knock.
func _on_walker_ready(cell: Vector2i, white: bool) -> void:
	if mummy_fx_style == 0:
		var xy := _cell_xy(cell)
		var wp := Vector3(xy.x, xy.y, Z_PIECE + 0.14)
		var col: Color = Color("f7f0df") if white else Color("fbe9d2")
		for k in 12:
			var a := TAU * float(k) / 12.0 + randf() * 0.25
			_spark(wp, col, Vector3(cos(a) * randf_range(0.7, 1.7), sin(a) * randf_range(0.7, 1.7), randf_range(0.15, 0.4)),
				randf_range(0.3, 0.48), 0.15)
		_shake(0.08)   # prototypes (>=1): no particles and no knock when the bandaging ends - the mummy just stands still
	_sfx("anubis_mummy_ready", 0.82 if white else 1.0, -5.0)


## Walking step of an Anubis Mummy Path mummy (Board.walker_stepped): kit C step, alternating soft pitch.
func _on_walker_stepped(_cell: Vector2i, _white: bool) -> void:
	var pitches := [1.0, 0.97, 1.02]
	_sfx("anubis_mummy_step", pitches[_mummy_step_i % pitches.size()], -8.0)
	_mummy_step_i += 1


## Anubis spell 2 "Linen Bindings" audio (creator's kit B "Tranca do Sarcofago", 2026-12-19): a seamless 2.0 s loop
## bed under the 5/10/15 s wrap (fade-in 0.2 s / fade-out 0.35 s, same envelope as the linen strip on the top lip),
## one tick per second when a red pip goes out (the last second at pitch 1.16) and a release when the wrap expires.
func _update_linen_audio(real_delta: float) -> void:
	var left: float = float(spells.wrap_left)
	if left > 0.0:
		if not _linen_was_active:
			_linen_was_active = true
			_linen_prev_secs = int(ceil(left))
		var total: float = maxf(0.01, float(spells.wrap_total))
		var appear := clampf((total - left) / 0.2, 0.0, 1.0)
		var fade := clampf(left / 0.35, 0.0, 1.0)
		var frozen: bool = paused or game_over or choosing_upgrade or spells.ankh_phase != ""
		if linen_loop_player != null:
			if not frozen and not linen_loop_player.playing:
				linen_loop_player.play()
			linen_loop_player.stream_paused = frozen
			linen_loop_player.volume_db = linear_to_db(maxf(appear * fade, 0.0001)) - 10.0 + SoundMix.db(SoundMix.sfx_channel("anubis_linen_loop"))
		if not frozen:
			var secs := int(ceil(left)) if left > 0.0005 else 0
			if secs < _linen_prev_secs:
				if secs >= 1:
					_sfx("anubis_linen_tick", 1.16 if secs == 1 else 1.0, -7.0)
				_linen_prev_secs = secs
	else:
		if linen_loop_player != null and linen_loop_player.playing:
			linen_loop_player.stop()
		if _linen_was_active:
			_linen_was_active = false
			# natural expiry (resets clear the flag in demo_reset, so they stay silent)
			if not paused and not game_over and not choosing_upgrade:
				_sfx("anubis_linen_end", 1.0, -5.0)
			_linen_prev_secs = 0


## Anubis spell 3 "Ankh of Return" (creator's kit A "Pulso do Ankh", 2026-12-19): one warning pulse when the picker's
## time bar turns red (last 34% of the 3 s window, same threshold as the overlay bar colour).
func _update_ankh_warn() -> void:
	if spells.ankh_phase != "choose":
		_ankh_warned = false
		return
	if _ankh_warned:
		return
	var choose_t: float = float(Data.spell_def("ankh_return").get("choose_time", SpellCtrl.ANKH_CHOOSE_TIME))
	if spells.ankh_choose_left <= choose_t * 0.34:
		_ankh_warned = true
		_sfx("anubis_ankh_warn", 1.0, -7.0)


## Anubis spell 4 "Duat Flames" audio (creator's kit A "Brasa Azul", 2026-12-20): a seamless 2.0 s loop bed that
## follows the flame field (`flame_amt`: −11 dB, same 0.625 s rise/fall as the shader) and the dying-flame `out`
## when the last burned block leaves the board.
func _update_duat_audio() -> void:
	var amt: float = maxf(flame_amt, banner_fire)
	var frozen: bool = paused or game_over or choosing_upgrade
	if duat_loop_player != null:
		if amt > 0.001:
			if not frozen and not duat_loop_player.playing:
				duat_loop_player.play()
			duat_loop_player.stream_paused = frozen
			duat_loop_player.volume_db = linear_to_db(maxf(amt, 0.0001)) - 11.0 + SoundMix.db(SoundMix.sfx_channel("anubis_duat_loop"))
		elif duat_loop_player.playing:
			duat_loop_player.stop()
	var bc: int = board.burn_count() if board != null else 0
	if _duat_burn_prev > 0 and bc == 0 and not frozen:
		# the last burned block left the board: the flames are dying (resets clear the count in demo_reset, so they stay silent)
		_sfx("anubis_duat_out", 1.0, -6.0)
	_duat_burn_prev = bc


func _duat_mark_fx(cells: Array) -> void:
	for p in cells:
		var c: Vector2i = p
		var xy := _cell_xy(c)
		var wp := Vector3(xy.x, xy.y, Z_PIECE + 0.12)
		for k in 14:
			var a := TAU * float(k) / 14.0 + randf() * 0.4
			_spark(wp, Color(0.22, 0.48, 1.0) if k % 2 == 0 else Color(0.05, 0.12, 0.4),
				Vector3(cos(a) * randf_range(0.5, 1.4), sin(a) * randf_range(0.6, 1.6), randf_range(0.1, 0.4)),
				randf_range(0.35, 0.55), 0.16)
	_shake(0.12)


## Anubis spell 3: the glyph was drawn; open the 3-second offer of the last destroyed blocks.
func _begin_ankh_flow() -> void:
	var choices: Array = spells.begin_ankh_choose(board)
	ankh_rects.clear()
	if choices.is_empty():
		_update_ankh_overlay()
		_popup_text(tr("SPELL_ANKH_NONE"), BOARD_POS + Vector2(240, 460), 34, Color("fbe9d2"))
		# no destroyed block in history: lighter/shorter release instead of the full lost-charge cue
		_sfx("anubis_ankh_expire", 1.06, -7.0)
		return
	# Creator's pick 2026-12-19 (kit A "Pulso do Ankh"): own cast when the 3 s picker opens; the grade plays on top.
	_sfx("anubis_ankh_cast", 1.0, -4.0)
	_update_ankh_overlay()


## Sobek spell 3: the picked cell turns scaly inside the Ankh pause ("scaly"). A refused cell changes nothing.
func _place_scaly(cell: Vector2i) -> bool:
	if not spells.scaly_place(board, cell):
		return false
	_update_ankh_overlay()
	return true


func _update_ankh_overlay() -> void:
	if ankh_overlay == null:
		return
	var show: bool = spells.ankh_phase != ""
	ankh_overlay.visible = show
	ankh_overlay.mouse_filter = Control.MOUSE_FILTER_STOP if show else Control.MOUSE_FILTER_IGNORE
	if board != null:
		# the world is paused while the destroyed-block picker and the placement selection are open
		if show:
			board.running = false
		elif not paused and not choosing_upgrade and not game_over and not intro_active and rhythm_game == null:
			board.running = true
	if show:
		ankh_overlay.queue_redraw()


## Ankh of Return: dark halftone overlay over the environment (below the HUD layer) during the 3 s choice.
func _build_ankh_dim() -> void:
	ankh_dim_layer = CanvasLayer.new()
	ankh_dim_layer.layer = 4
	add_child(ankh_dim_layer)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ankh_dim_mat = ShaderMaterial.new()
	ankh_dim_mat.shader = preload("res://scripts/fx/halftone_dim.gdshader")
	ankh_dim_mat.set_shader_parameter("strength", 0.0)
	rect.material = ankh_dim_mat
	rect.visible = false
	ankh_dim_layer.add_child(rect)
	ankh_dim_rect = rect


func _on_ankh_expired() -> void:
	_update_ankh_overlay()
	_sfx("anubis_ankh_expire", 1.0, -5.0)
	_popup_text(tr("SPELL_ANKH_LOST"), BOARD_POS + Vector2(240, 460), 36, Color("fbe9d2"))


func _on_ankh_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		# hover feedback for the animated HUD prototypes (Papiro / Estandarte)
		if spells.ankh_phase == "choose" and ankh_hud_style >= 1 and ankh_hud_style <= 2:
			var mm := ev as InputEventMouseMotion
			var hp := -1
			for i in ankh_rects.size():
				if (ankh_rects[i] as Rect2).grow(4.0).has_point(mm.position):
					hp = i
					break
			ankh_hud_hover = hp
		return
	if not (ev is InputEventMouseButton) or ev.button_index != MOUSE_BUTTON_LEFT or not ev.pressed:
		return
	if spells.ankh_phase == "scaly":
		_place_scaly(board.pos_to_cell(ev.position - BOARD_POS))
		return
	if spells.ankh_phase == "choose":
		for i in ankh_rects.size():
			if (ankh_rects[i] as Rect2).has_point(ev.position) and spells.ankh_pick_choice(i):
				_sfx("anubis_ankh_pick", 1.0, -5.0)
				ankh_overlay.queue_redraw()
				return
	elif spells.ankh_phase == "place":
		var cell: Vector2i = board.pos_to_cell(ev.position - BOARD_POS)
		var old_b = null
		var old_key := ""
		if cell.x >= 0 and cell.x < Board.COLS and cell.y >= 0 and cell.y < Board.ROWS:
			old_b = board.grid[cell.y][cell.x]
			if old_b != null:
				old_key = _mat_key(old_b)
		if cell.x >= 0 and spells.ankh_place(board, cell):
			var nb = board.grid[cell.y][cell.x] if cell.y >= 0 and cell.y < Board.ROWS else null
			if ankh_fx_style >= 1 and ankh_fx_style <= 3 and old_b != null and nb != null:
				# Ankh transform prototypes: the tapped stone itself becomes the returned block (no shatter)
				ankh_fx = {"style": ankh_fx_style, "cell": cell, "old_uid": int(old_b.uid), "uid": int(nb.uid),
					"old_key": old_key, "new_key": _mat_key(nb), "old_b": old_b, "new_b": nb,
					"t": 0.0, "dur": float(ANKH_FX_DUR[ankh_fx_style - 1]), "old_done": false, "phase": randf() * TAU}
				nb.pop = 0.0
			else:
				var xy := _cell_xy(cell)
				var wp := Vector3(xy.x, xy.y, Z_PIECE + 0.12)
				for k in 10:
					var a := TAU * float(k) / 10.0
					_spark(wp, Color(0.96, 0.86, 0.55), Vector3(cos(a) * randf_range(0.6, 1.5), sin(a) * randf_range(0.6, 1.5), 0.3),
						randf_range(0.3, 0.5), 0.16)
			_sfx("anubis_ankh_place", 1.0, -3.0)
			_update_ankh_overlay()


# =====================================================================================================
# Anubis spell 3 (Ankh do Retorno) — transform prototypes ON THE TILE ITSELF (creator's tile-effects rule:
# the stone becomes the returned block; no stickers/overlays/particles on the tile).
#   --ankh-fx=0 default (old stone breaks, new pops) | 1 "Virada do Ankh" | 2 "Retorno das Areias" | 3 "Cunhagem"
#   The tapped stone does not break: the returned block's piece is driven here as the transforming tile.
# =====================================================================================================
const ANKH_FX_DUR := [0.56, 0.66, 0.54]


func _parse_ankh_fx_style() -> int:
	for a in Cli.user_args():
		if a.begins_with("--ankh-fx="):
			# 0 = old behaviour (shatter + pop); 1 = Virada do Ankh (approved option A, the default now);
			# 2 = Retorno das Areias; 3 = Cunhagem do Ankh
			return clampi(int(a.trim_prefix("--ankh-fx=")), 0, 3)
	return 1


## Ghost twin key for the sand-erosion prototype: any returned/target block maps to a stone_ghost material.
func _ankh_ghost_key(key: String, b) -> String:
	if ghost_mats.has(key):
		return key
	if key.begins_with("burn_"):
		return key.trim_prefix("burn_")
	if key.begins_with("mummy_walk_"):
		return "mummy"
	return NAMES[clampi(int(b.t), 0, NAMES.size() - 1)]


func _ankh_fx_zero(mi: GeometryInstance3D) -> void:
	for pn in ["flash", "heat", "glow", "hover", "dim", "gilded", "wild", "crack", "dissolve",
			"wrap_anim", "wrap_white", "sand_film", "sand_wear", "shine"]:
		mi.set_instance_shader_parameter(pn, 0.0)


func _ankh_fx_end(P: Dictionary, mi: MeshInstance3D, fx: Dictionary) -> void:
	_ankh_fx_zero(mi)
	_ipc.erase(mi.get_instance_id())
	mi.rotation = Vector3.ZERO
	mi.scale = Vector3.ONE * PIECE_SCALE
	mi.visible = true
	P.key = ""
	P.born = 0.0
	var nb = fx.get("new_b")
	if nb != null:
		nb.pop = 0.0
	ankh_fx = {}


## Applies the per-block special look (gold leaf, wild glyph, seal/sand/coin/wrap state) to the FX tile, so the
## transforming stone shows the OLD block's look while turning and the RETURNED block's final look from the swap on
## (creator, 2026-12-20: a returned gilded block stayed teal during the whole turn and only turned gold at the end).
func _ankh_fx_apply_visual(mi: GeometryInstance3D, b) -> void:
	if b == null:
		return
	var sp := String(b.sp)
	mi.set_instance_shader_parameter("gilded", 1.0 if sp == "gold" else 0.0)
	mi.set_instance_shader_parameter("wild", 1.0 if (sp == "wild" and int(b.get("walk", 0)) != 2) else 0.0)
	var wrap_to := int(b.get("wrap_to", 0))
	if wrap_to != 0:
		mi.set_instance_shader_parameter("wrap_anim", _wrap_anim_val(clampf(1.0 - float(b.get("wrap_t", 0.0)) / Board.WRAP_TIME, 0.0, 1.0)))
		mi.set_instance_shader_parameter("wrap_white", 1.0 if wrap_to == 2 else 0.0)
		mi.set_instance_shader_parameter("sand_film", 0.0)
		mi.set_instance_shader_parameter("sand_wear", 0.0)
	elif sp == "seal":
		mi.set_instance_shader_parameter("wrap_anim", -1.0)
		mi.set_instance_shader_parameter("wrap_white", clampf(float(int(b.get("hits", 0))) / (float(board.seal_hits) if board != null else float(Board.SEAL_HITS)), 0.0, 1.0))
		mi.set_instance_shader_parameter("sand_film", 0.0)
		mi.set_instance_shader_parameter("sand_wear", 0.0)
	elif sp == "ink":
		mi.set_instance_shader_parameter("wrap_anim", -2.0)
		mi.set_instance_shader_parameter("wrap_white", 0.0)
		mi.set_instance_shader_parameter("sand_film", 0.0)
		mi.set_instance_shader_parameter("sand_wear", 0.0)
	elif sp == "chameleon":
		mi.set_instance_shader_parameter("wrap_anim", 0.0)
		mi.set_instance_shader_parameter("wrap_white", float(int(b.hits)))   # changes made (bare stone)
		mi.set_instance_shader_parameter("sand_film", 0.0)
		mi.set_instance_shader_parameter("sand_wear", 0.0)
	elif sp == "sand":
		mi.set_instance_shader_parameter("wrap_anim", 0.0)
		mi.set_instance_shader_parameter("wrap_white", 0.0)
		mi.set_instance_shader_parameter("sand_film", 1.0)
		mi.set_instance_shader_parameter("sand_wear", clampf(float(b.get("sand_moves", 0)) / float(Board.SAND_MOVES), 0.0, 1.0))
	else:
		mi.set_instance_shader_parameter("wrap_anim", 0.0)
		mi.set_instance_shader_parameter("wrap_white", 0.0)
		mi.set_instance_shader_parameter("sand_film", 0.0)
		mi.set_instance_shader_parameter("sand_wear", 0.0)
	if sp != "coin" and sp != "metal":
		mi.set_instance_shader_parameter("shine", 0.0)


func _pose_ankh_fx(P: Dictionary, b, r: int, c: int, delta: float) -> bool:
	var st := int(ankh_fx.get("style", 0))
	var dur := float(ankh_fx.get("dur", 0.5))
	ankh_fx.t = float(ankh_fx.get("t", 0.0)) + delta
	var p := clampf(float(ankh_fx.t) / dur, 0.0, 1.0)
	var mi: MeshInstance3D = P.mi
	mi.visible = true
	var p2: Vector2 = board.visual_pos(r, c, b) + Vector2(40, 40)
	var base := Vector3(p2.x / PX, -p2.y / PX, Z_PIECE)
	var old_key: String = ankh_fx.old_key
	var new_key: String = ankh_fx.new_key
	var pos := base
	var rot := Vector3.ZERO
	var sc := Vector3.ONE * PIECE_SCALE
	if st == 1:
		# "Virada do Ankh": the stone lifts, turns a full 3D turn around its vertical axis, swaps to the
		# returned block while its back faces the player, and lands with a gold-flash settle.
		var ks := clampf(p / 0.66, 0.0, 1.0)
		var e := ks * ks * (3.0 - 2.0 * ks)
		var show_new := e >= 0.5
		var key := new_key if show_new else old_key
		if String(ankh_fx.get("shown", "")) != key:
			ankh_fx.shown = key
			mi.mesh = meshes[key]
			mi.material_override = mats[key]
			_ankh_fx_apply_visual(mi, b if show_new else ankh_fx.get("old_b"))
		rot.y = TAU * e
		rot.x = 0.13 * sin(PI * ks)
		rot.z = 0.07 * sin(PI * ks) * sin(PI * ks * 2.0 + float(ankh_fx.get("phase", 0.0)))
		pos.z += 0.42 * sin(PI * ks)
		pos.y += 0.03 * sin(PI * ks)
		sc *= 1.0 + 0.10 * sin(PI * ks)
		if p > 0.66:
			var u := (p - 0.66) / 0.34
			var wave := exp(-u * 4.2) * sin(u * PI * 2.2)
			sc.x *= 1.0 + 0.15 * wave
			sc.y *= 1.0 - 0.12 * wave
			pos.y -= 0.02 * maxf(0.0, wave)
		var hover := 1.6 * (sin(PI * ks) if p <= 0.66 else exp(-(p - 0.66) * 7.0))
		var glow := 0.95 * sin(PI * ks) + (0.85 * exp(-(p - 0.66) * 5.0) if p > 0.66 else 0.0)
		var flash := 0.85 * exp(-(p - 0.66) * 8.5) if p > 0.66 else 0.0
		mi.set_instance_shader_parameter("hover", hover)
		mi.set_instance_shader_parameter("glow", glow)
		mi.set_instance_shader_parameter("heat", 0.30 * sin(PI * ks))
		mi.set_instance_shader_parameter("flash", flash)
		mi.set_instance_shader_parameter("dim", 0.0)
	elif st == 2:
		# "Retorno das Areias": the stone itself sands away from the top down (gold edge), then the returned
		# block re-forms bottom-up out of the same sand and lands glowing.
		var g_old := _ankh_ghost_key(old_key, ankh_fx.old_b)
		var g_new := _ankh_ghost_key(new_key, ankh_fx.new_b)
		if p < 0.34:
			var u := p / 0.34
			mi.mesh = meshes[g_old]
			mi.material_override = ghost_mats[g_old]
			mi.set_instance_shader_parameter("gmode", 1.0)
			mi.set_instance_shader_parameter("fade", 0.0)
			mi.set_instance_shader_parameter("prog", u)
			mi.set_instance_shader_parameter("seed", 0.37)
			mi.set_instance_shader_parameter("heat", 0.35)
			mi.set_instance_shader_parameter("flash", 0.0)
			mi.set_instance_shader_parameter("glow", 0.0)
			mi.set_instance_shader_parameter("hover", 0.0)
			rot.z = 0.045 * sin(PI * u)
			pos.z += 0.10 * sin(PI * u)
			sc *= 1.0 + 0.045 * sin(PI * u)
		elif p < 0.80:
			var k := (p - 0.34) / 0.46
			mi.mesh = meshes[g_new]
			mi.material_override = ghost_mats[g_new]
			mi.set_instance_shader_parameter("gmode", 1.0)
			mi.set_instance_shader_parameter("fade", 0.0)
			mi.set_instance_shader_parameter("prog", pow(1.0 - k, 1.6))
			mi.set_instance_shader_parameter("seed", 0.37)
			mi.set_instance_shader_parameter("heat", 0.22 + 0.22 * k)
			mi.set_instance_shader_parameter("flash", 0.0)
			mi.set_instance_shader_parameter("glow", 0.25 * k)
			mi.set_instance_shader_parameter("hover", 0.0)
			rot.z = -0.04 * sin(PI * k)
			pos.y -= 0.045 * (1.0 - k)
			sc *= 0.94 + 0.06 * k
		else:
			var u2 := (p - 0.80) / 0.20
			mi.mesh = meshes[new_key]
			mi.material_override = mats[new_key]
			_ankh_fx_apply_visual(mi, b)
			mi.set_instance_shader_parameter("flash", 0.62 * exp(-u2 * 4.5))
			mi.set_instance_shader_parameter("glow", 0.62 * exp(-u2 * 2.6))
			mi.set_instance_shader_parameter("heat", 0.34 * exp(-u2 * 3.2))
			mi.set_instance_shader_parameter("hover", 0.42 * exp(-u2 * 3.5))
			mi.set_instance_shader_parameter("dim", 0.0)
			var wave2 := exp(-u2 * 3.5) * sin(u2 * PI * 2.0)
			sc.x *= 1.0 + 0.12 * wave2
			sc.y *= 1.0 - 0.10 * wave2
	else:
		# "Cunhagem do Ankh": the stone heats up red-gold and swells as it twists back (windup), then is
		# stamped: white-gold flash at the swap, the twist and swell snap into a squash and settle.
		if p < 0.44:
			var kw := p / 0.44
			var ew := kw * kw
			mi.mesh = meshes[old_key]
			mi.material_override = mats[old_key]
			_ankh_fx_apply_visual(mi, ankh_fx.get("old_b"))
			mi.set_instance_shader_parameter("dim", 0.0)
			mi.set_instance_shader_parameter("heat", 2.3 * ew)
			mi.set_instance_shader_parameter("glow", 1.5 * ew)
			mi.set_instance_shader_parameter("hover", 1.5 * ew)
			mi.set_instance_shader_parameter("flash", 0.30 * ew)
			rot.z = -0.26 * ew + sin(time * 54.0 + float(ankh_fx.get("phase", 0.0))) * 0.030 * ew
			rot.x = 0.06 * ew
			pos.z += 0.24 * ew
			pos.y += 0.05 * ew
			sc *= 1.0 + 0.16 * ew
		else:
			var u3 := (p - 0.44) / 0.56
			mi.mesh = meshes[new_key]
			mi.material_override = mats[new_key]
			_ankh_fx_apply_visual(mi, b)
			mi.set_instance_shader_parameter("dim", 0.0)
			mi.set_instance_shader_parameter("flash", 0.95 * exp(-u3 * 8.0))
			mi.set_instance_shader_parameter("glow", 1.1 * exp(-u3 * 4.0))
			mi.set_instance_shader_parameter("heat", 1.6 * exp(-u3 * 3.6))
			mi.set_instance_shader_parameter("hover", 0.8 * exp(-u3 * 5.0))
			var spring := exp(-u3 * 4.5) * cos(u3 * PI * 1.7)
			rot.z = 0.20 * spring
			rot.x = 0.04 * (1.0 - u3) * cos(u3 * PI * 1.7)
			pos.z += 0.14 * exp(-u3 * 5.0)
			pos.y -= 0.035 * maxf(0.0, -spring)
			sc.x *= 1.0 + 0.17 * spring
			sc.y *= 1.0 - 0.14 * spring
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc
	P.pos = pos
	P.rot = rot
	P.sc = sc
	if p >= 1.0:
		_ankh_fx_end(P, mi, ankh_fx)
		return false
	return true


func _ankh_chip_rects(n: int) -> Array:
	var chip := 68.0
	var gap := 11.0
	var total := float(n) * chip + float(maxi(0, n - 1)) * gap
	var x0 := BOARD_POS.x + float(Board.COLS) * Board.CELL * 0.5 - total * 0.5
	var y0 := BOARD_POS.y + 84.0   # inside the board, top threshold rows ("limiar final")
	var out := []
	for i in n:
		out.append(Rect2(x0 + float(i) * (chip + gap), y0, chip, chip))
	return out


# =====================================================================================================
# Ankh do Retorno - selection HUD (creator, 2026-12-20): --ankh-hud=0|1|2
#   2 "Estandarte de Faiência"  APPROVED by the creator and now the DEFAULT: pennant cloth in the Anubis
#                               portrait purple (#8a4d65) a bit darker, gold rod/trim/badge, faience plaques as
#                               hanging pendulums on a gold rail, enamel cartouche timer; handles 3 choices
#                               (Lv.1) and 5 choices (Lv.2/3) with special plaques (aura + gem medallion badge).
#   1 "Papiro do Escriba"       alternate prototype: torn papyrus sheet, sepia ink, pigment-wash paper tags,
#                               wax seals, ink-wick timer (behind --ankh-hud=1).
#   0                           previous carved sepia panel (reference; --ankh-hud=0).
# Option 3 "Lintel Pintado" was deleted at the creator's request and is ignored (--ankh-hud=3 falls through to
# the default 2).
# Motion (creator: "mais animação, mais movimento"): both panels spring open/unfurl on entry, sway in the breeze,
# drop their chips in sequence, react to mouse hover (lift, glow, tilt/swing), animate their timers (wick bead +
# wave, enamel sheen + gems, warning shake/droplets/red pulse) and restamp themselves in the place phase (wax pin +
# splat / swinging pendant + marching chevrons, bouncing arrows, rolling scroll rod).
# =====================================================================================================

const ANKH_HUD_TIME := 3.0


func _parse_ankh_hud_style() -> int:
	for a in Cli.user_args():
		if a.begins_with("--ankh-hud="):
			# 0 = previous panel, 1 = Papiro do Escriba, 2 = Estandarte de Faiência (default); the deleted 3
			# and any unknown value are ignored (fall through to the default 2)
			var v := int(a.trim_prefix("--ankh-hud="))
			if v >= 0 and v <= 2:
				return v
	return 2


func _ankh_ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	var u := 1.0 - x
	return 1.0 - u * u * u


func _ankh_spring(x: float, damp := 6.5, freq := 9.5) -> float:
	# 0 -> 1 with a damped overshoot (the bounce of a spring); exact 1 at the end
	x = clampf(x, 0.0, 1.0)
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	return 1.0 - exp(-damp * x) * cos(freq * x)


func _ankh_a(col: Color, a: float) -> Color:
	return Color(col.r, col.g, col.b, col.a * clampf(a, 0.0, 1.0))


func _ankh_xf_local(c: Vector2, rot: float, scl: Vector2, off := Vector2.ZERO) -> Transform2D:
	# rotates/scales around local point c, then shifts by off (in the parent's space)
	var cs := cos(rot)
	var sn := sin(rot)
	var xa := Vector2(cs * scl.x, sn * scl.x)
	var ya := Vector2(-sn * scl.y, cs * scl.y)
	return Transform2D(xa, ya, c + off - xa * c.x - ya * c.y)


func _ankh_xf_about(parent: Transform2D, c: Vector2, rot: float, scl: Vector2, off := Vector2.ZERO) -> Transform2D:
	return parent * _ankh_xf_local(c, rot, scl, off)


## Per-frame animation state of the Ankh selection HUD: phase entry time (spring openings) and eased hover weights.
func _ankh_hud_tick(real_delta: float) -> void:
	var ph: String = spells.ankh_phase
	if ph != ankh_hud_prev_phase:
		ankh_hud_prev_phase = ph
		ankh_hud_enter_t = time
		ankh_hud_hover = -1
		ankh_hud_hover_k = [0.0, 0.0, 0.0, 0.0, 0.0]
	var hovered := -1
	if ph == "choose" and ankh_hud_hover >= 0 and ankh_hud_hover < spells.ankh_choices.size():
		hovered = ankh_hud_hover
	for i in 5:
		var want := 1.0 if i == hovered else 0.0
		ankh_hud_hover_k[i] = move_toward(float(ankh_hud_hover_k[i]), want, real_delta * 7.5)


func _ankh_hud_jit(i: int, s: float) -> float:
	return sin(float(i) * 12.9898 + s * 78.233) * 0.6 + sin(float(i) * 4.1414 + s * 3.7) * 0.4


func _ankh_hud_rects(n: int, y0: float, chip := 68.0, gap := 12.0) -> Array:
	var total := float(n) * chip + float(maxi(0, n - 1)) * gap
	var x0 := BOARD_POS.x + float(Board.COLS) * Board.CELL * 0.5 - total * 0.5
	var out := []
	for i in n:
		out.append(Rect2(x0 + float(i) * (chip + gap), y0, chip, chip))
	return out


func _ankh_rrect(r: Rect2, rad: float, seg := 4) -> PackedVector2Array:
	var rr := minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var cs := [Vector2(r.position.x + r.size.x - rr, r.position.y + rr),
		Vector2(r.position.x + r.size.x - rr, r.position.y + r.size.y - rr),
		Vector2(r.position.x + rr, r.position.y + r.size.y - rr),
		Vector2(r.position.x + rr, r.position.y + rr)]
	var a0s := [-PI * 0.5, 0.0, PI * 0.5, PI]
	for c in 4:
		for k in seg + 1:
			var a: float = float(a0s[c]) + PI * 0.5 * float(k) / float(seg)
			pts.append((cs[c] as Vector2) + Vector2(cos(a), sin(a)) * rr)
	return pts


func _ankh_rough_rect(r: Rect2, jitter: float, seed_v: float, per_side: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for e in 4:
		var a: Vector2 = corners[e]
		var b: Vector2 = corners[(e + 1) % 4]
		var dir := (b - a).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		for k in per_side:
			var t := float(k) / float(per_side)
			var p := a.lerp(b, t) + nrm * (_ankh_hud_jit(e * 31 + k, seed_v) * jitter) \
				+ dir * (_ankh_hud_jit(e * 17 + k + 5, seed_v + 2.0) * jitter * 0.45)
			pts.append(p)
	return pts


func _ankh_shift(pts: PackedVector2Array, off: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + off)
	return out


func _ankh_rot_pts(pts: PackedVector2Array, c: Vector2, ang: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cs := cos(ang)
	var sn := sin(ang)
	for p in pts:
		var d := p - c
		out.append(c + Vector2(d.x * cs - d.y * sn, d.x * sn + d.y * cs))
	return out


func _ankh_dot_fade(ci: Control, r: Rect2, col: Color, cell: float, rad0: float, rad1: float, alpha: float) -> void:
	var cols := int(ceil(r.size.x / cell))
	var rows := int(ceil(r.size.y / cell))
	for iy in rows:
		var v := float(iy) / float(maxi(1, rows - 1))
		var rr := lerpf(rad0, rad1, v)
		if rr <= 0.3:
			continue
		for ix in cols:
			var px := r.position.x + (float(ix) + 0.5 + (0.5 if iy % 2 == 1 else 0.0)) * cell
			var py := r.position.y + (float(iy) + 0.5) * cell
			if px > r.end.x or py > r.end.y:
				continue
			ci.draw_circle(Vector2(px, py), rr, Color(col.r, col.g, col.b, alpha))


func _ankh_wrap_lines(font: Font, text: String, width: float, size: int) -> Array:
	var words := text.split(" ")
	var lines := []
	var cur := ""
	for wd in words:
		var cand := String(wd) if cur == "" else cur + " " + String(wd)
		if cur == "" or font.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
			cur = cand
		else:
			lines.append(cur)
			cur = String(wd)
	if cur != "":
		lines.append(cur)
	return lines


func _ankh_glyph_color(col: Color) -> Color:
	return Color("2a1a12") if col.get_luminance() >= 0.66 else Color("fbe9d2")


# =====================================================================================================
# Option 1 - "Papiro do Escriba": torn papyrus, sepia ink, pigment washes, wax seals, ink wick timer
# =====================================================================================================

func _ankh_hud1_sheet(ci: Control, r: Rect2, seed_v: float, ink: Color, paper: Color, paper_hi: Color, boil := 0) -> void:
	# the outline boils at 8 fps like the hand-drawn glyphs (creator's boil style)
	var seed_ln := seed_v + float(boil) * 0.34
	var sheet := _ankh_rough_rect(r, 2.8, seed_ln, 11)
	ci.draw_colored_polygon(_ankh_shift(sheet, Vector2(5.0, 8.0)), Color(0.05, 0.03, 0.025, 0.42))
	ci.draw_colored_polygon(_ankh_shift(sheet, Vector2(2.2, 3.4)), Color(0.20, 0.11, 0.06, 0.30))
	ci.draw_colored_polygon(sheet, paper)
	ci.draw_colored_polygon(_ankh_rough_rect(r.grow(-4.5), 2.3, seed_ln + 1.3, 9), paper_hi)
	# stains kept inside the sheet at any size (the place sheet is shorter than the picker sheet)
	var sr := minf(r.size.x / 456.0, r.size.y / 168.0)
	ci.draw_circle(Vector2(r.position.x + r.size.x * 0.86, r.position.y + r.size.y * 0.80), 44.0 * sr * 0.68, Color(0.62, 0.44, 0.22, 0.10))
	ci.draw_circle(Vector2(r.position.x + r.size.x * 0.13, r.position.y + r.size.y * 0.84), 30.0 * sr * 0.72, Color(0.55, 0.38, 0.2, 0.10))
	ci.draw_circle(Vector2(r.position.x + r.size.x * 0.93, r.position.y + r.size.y * 0.15), 26.0 * sr * 0.72, Color(0.55, 0.38, 0.2, 0.08))
	_ankh_dot_fade(ci, Rect2(r.position.x + 16.0, r.end.y - 34.0, r.size.x - 32.0, 22.0), ink, 6.5, 0.3, 2.1, 0.26)
	for k in 14:
		var fx := r.position.x + 16.0 + (float(k) + 0.5) / 14.0 * (r.size.x - 32.0) + _ankh_hud_jit(k, seed_v) * 10.0
		var fy := r.position.y + 16.0 + absf(_ankh_hud_jit(k + 23, seed_v + 1.0)) * (r.size.y - 40.0)
		ci.draw_line(Vector2(fx - 20.0, fy), Vector2(fx + 20.0, fy + _ankh_hud_jit(k + 40, seed_v) * 2.4),
			Color(0.4, 0.26, 0.14, 0.10), 1.2, true)
	var outline := sheet.duplicate()
	outline.append(sheet[0])
	ci.draw_polyline(outline, ink, 3.0, true)
	var inner := _ankh_rough_rect(r.grow(-6.5), 2.2, seed_ln + 1.3, 9)
	inner.append(inner[0])
	ci.draw_polyline(inner, Color(0.23, 0.11, 0.09, 0.5), 1.3, true)


func _ankh_hud1_sheen(ci: Control, r: Rect2, alpha: float, phase_v: float) -> void:
	var sw := fposmod(time * 0.42 + phase_v, 1.0)
	var ix0 := r.position.x + 14.0
	var iw := r.size.x - 28.0
	var iy0 := r.position.y + 11.0
	var iy1 := r.end.y - 15.0
	var shx := ix0 + sw * (iw - 34.0)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(shx, iy0), Vector2(shx + 13.0, iy0), Vector2(shx + 34.0, iy1), Vector2(shx + 21.0, iy1)]),
		Color(1.0, 0.97, 0.88, alpha * sin(sw * PI)))


func _ankh_hud1_roll(ci: Control, top_c: Vector2, half_w: float, ry: float, off: Vector2, alpha: float) -> void:
	var c := Vector2(top_c.x + off.x, ry + off.y)
	var x0 := c.x - half_w - 7.0
	var x1 := c.x + half_w + 7.0
	ci.draw_line(Vector2(x0, c.y), Vector2(x1, c.y), Color(0.12, 0.07, 0.04, alpha), 11.0, true)
	ci.draw_line(Vector2(x0 + 1.0, c.y - 2.2), Vector2(x1 - 1.0, c.y - 2.2), Color(0.66, 0.48, 0.27, alpha), 4.6, true)
	ci.draw_line(Vector2(x0 + 8.0, c.y + 2.6), Vector2(x1 - 8.0, c.y + 2.6), Color(0.06, 0.04, 0.02, alpha * 0.5), 2.0, true)
	for ex in [x0, x1]:
		ci.draw_circle(Vector2(ex, c.y), 6.5, Color(0.16, 0.09, 0.05, alpha))
		ci.draw_circle(Vector2(ex - 1.4, c.y - 1.6), 2.3, Color(0.88, 0.70, 0.40, alpha * 0.85))


func _ankh_hud1_tag(ci: Control, rr: Rect2, t: int, sp: String, seed_v: float, ang: float, boil: int, hk := 0.0) -> void:
	var ink := Color("3a1c18")
	var col: Color = _sym_color(t)
	var c := rr.get_center()
	var tag := _ankh_rot_pts(_ankh_rough_rect(rr.grow(-1.0), 1.7, seed_v, 5), c, ang)
	var tag2 := _ankh_rot_pts(_ankh_rough_rect(rr.grow(-5.0), 1.3, seed_v + 0.7, 4), c, ang)
	ci.draw_colored_polygon(_ankh_shift(tag, Vector2(3.6 + 1.4 * hk, 4.6 + 2.2 * hk)), Color(0.06, 0.04, 0.03, 0.38 + 0.12 * hk))
	ci.draw_colored_polygon(tag, Color("f2dfba"))
	ci.draw_colored_polygon(tag2, Color("f9ebd0"))
	var ol := tag.duplicate()
	ol.append(tag[0])
	ci.draw_polyline(ol, ink, 2.8, true)
	# pigment wash (breathes slightly, swells on hover)
	var wsc := 1.0 + 0.05 * hk + 0.018 * sin(time * 3.2 + seed_v * 2.0)
	var blob := PackedVector2Array()
	for k in 20:
		var a := TAU * float(k) / 20.0
		var rd := minf(rr.size.x * 0.36, 24.0) * wsc * (1.0 + 0.12 * sin(a * 3.0 + seed_v * 1.9) + 0.07 * sin(a * 5.0 + seed_v * 0.7 + time * 2.6))
		blob.append(c + Vector2(cos(a) * rd, sin(a) * rd * 0.96))
	ci.draw_colored_polygon(blob, Color(col.darkened(0.05), 0.86))
	var bl := blob.duplicate()
	bl.append(blob[0])
	ci.draw_polyline(bl, Color(0.23, 0.11, 0.09, 0.55), 1.6, true)
	ci.draw_arc(c + Vector2(-minf(rr.size.x * 0.26, 17.0), -minf(rr.size.x * 0.28, 18.0)), rr.size.x * 0.16, PI * 1.02, PI * 1.42, 8,
		Color(1.0, 1.0, 1.0, 0.34 + 0.30 * hk), 2.2, true)
	_draw_hudb_glyph(ci, c, t, rr.size.x * 0.54, _ankh_glyph_color(col), boil)
	if sp != "":
		var ssc := 1.0 + 0.14 * hk + 0.03 * sin(time * 5.2 + seed_v)
		var sc := rr.position + Vector2(rr.size.x - 5.0 + sin(time * 6.0 + seed_v) * 1.1 * hk, 4.0)
		ci.draw_circle(sc + Vector2(1.2, 1.6), 9.5 * ssc, Color(0.06, 0.04, 0.03, 0.35))
		ci.draw_circle(sc, 9.0 * ssc, Color("b8331f"))
		ci.draw_arc(sc, 9.0 * ssc, 0.0, TAU, 18, ink, 2.2, true)
		ci.draw_circle(sc + Vector2(-2.2, -2.4), 2.8 * ssc, Color(1.0, 0.86, 0.6, 0.85))
	if hk > 0.02:
		# golden twinkle in the corner of the hovered tag
		var tc := rr.position + Vector2(rr.size.x - 11.0, 11.0)
		var tw := 0.45 + 0.55 * sin(time * 7.5 + seed_v)
		var r1 := 3.0 + 5.5 * hk * tw
		ci.draw_line(tc + Vector2(-r1, 0), tc + Vector2(r1, 0), Color(1.0, 0.94, 0.7, 0.88 * hk), 2.0, true)
		ci.draw_line(tc + Vector2(0, -r1), tc + Vector2(0, r1), Color(1.0, 0.94, 0.7, 0.88 * hk), 2.0, true)
		ci.draw_circle(tc, 2.6 * hk * (0.4 + 0.6 * tw), Color(1.0, 0.97, 0.82, 0.95 * hk))


func _draw_ankh_hud_1(ci: Control, phase: String, boil: int) -> void:
	var ink := Color("3a1c18")
	var paper := Color("efd9b0")
	var paper_hi := Color("f7e7c4")
	var seed_v := 4.1
	var total := float(Data.spell_def("ankh_return").get("choose_time", ANKH_HUD_TIME))
	var ta := maxf(0.0, time - ankh_hud_enter_t)
	var base := Transform2D.IDENTITY
	if phase == "choose":
		var n: int = spells.ankh_choices.size()
		ankh_rects = _ankh_hud_rects(n, 298.0)
		var r := Rect2(132.0, 224.0, 456.0, 168.0)
		# the sheet unrolls from the top with a spring bounce, then sways in the breeze
		var e_in := _ankh_spring(clampf(ta / 0.9, 0.0, 1.0), 3.2, 4.5)
		var roll_a := clampf((1.0 - clampf(ta / 0.36, 0.0, 1.0)) * 2.4, 0.0, 1.0)
		var sway_on := clampf((ta - 0.15) / 0.35, 0.0, 1.0)
		var sway_r := (sin(time * 1.55) * 0.65 + sin(time * 0.9 + 1.3) * 0.35) * 0.028 * sway_on
		var sway_off := Vector2(sin(time * 0.8 + 0.4) * 3.2, sin(time * 1.9) * 2.2) * sway_on
		var top_c := Vector2(r.position.x + r.size.x * 0.5, r.position.y)
		var outer_rot := -0.07 * (1.0 - clampf(ta / 0.4, 0.0, 1.0)) + sway_r
		var scl := Vector2(lerpf(0.82, 1.0, clampf(e_in, 0.0, 1.06)), maxf(0.05, e_in))
		var xf := _ankh_xf_about(base, top_c, outer_rot, scl, sway_off)
		ci.draw_set_transform_matrix(xf)
		_ankh_hud1_sheet(ci, r, seed_v, ink, paper, paper_hi, boil)
		_ankh_hud1_sheen(ci, r, 0.13, 0.0)
		# header medallion: pops in with a spin, then bobs with a soft turquoise halo
		var t_med := clampf((ta - 0.12) / 0.47, 0.0, 1.0)
		var e_med := _ankh_spring(t_med, 7.5, 11.0)
		var mc := Vector2(r.position.x + 46.0, r.position.y + 39.0)
		var med_rot := (1.0 - clampf(t_med, 0.0, 1.0)) * -1.6 + sin(time * 2.1) * 0.11
		var med_s := maxf(0.05, e_med)
		var med_bob := sin(time * 2.6 + 0.5) * 1.3
		var halo_p := 0.5 + 0.5 * sin(time * 3.4)
		ci.draw_circle(mc + Vector2(0.0, med_bob), 22.0 + 3.5 * halo_p, Color(0.18, 0.55, 0.52, 0.13 + 0.12 * halo_p))
		var mxf := _ankh_xf_about(xf, mc, med_rot, Vector2(med_s, med_s), Vector2(0.0, med_bob))
		ci.draw_set_transform_matrix(mxf)
		ci.draw_circle(mc + Vector2(2.0, 2.6), 20.0, Color(0.06, 0.04, 0.03, 0.35))
		ci.draw_circle(mc, 19.0, Color("1c8a82"))
		ci.draw_circle(mc, 14.0, Color("2fb5a8"))
		ci.draw_arc(mc, 19.0, 0.0, TAU, 24, ink, 2.8, true)
		ci.draw_arc(mc, 13.5, PI * 1.02, PI * 1.55, 8, Color(1.0, 0.96, 0.86, 0.65), 2.0, true)
		_draw_hudb_glyph(ci, mc, 3, 22.0, Color("f8ead0"), boil)
		ci.draw_set_transform_matrix(xf)
		# title slides in from the left; the hand-drawn double underline writes itself and keeps waving
		var t_title := clampf((ta - 0.20) / 0.34, 0.0, 1.0)
		var e_title := _ankh_ease_out(t_title)
		ci.draw_string(Ui.font("head"), Vector2(r.position.x + 78.0 - (1.0 - e_title) * 22.0, r.position.y + 46.0), tr("SPELL_ANKH_PICK"),
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 104.0, 25, _ankh_a(ink, t_title))
		for ln in 2:
			var segs := maxi(2, int(22.0 * e_title))
			var up := PackedVector2Array()
			for k in segs + 1:
				var u := float(k) / 22.0
				up.append(Vector2(r.position.x + 78.0 + u * 316.0, r.position.y + 54.0 + ln * 4.2
					+ sin(u * 19.0 + ln * 1.4 - time * 3.4 + float(boil) * 0.6) * 1.5))
			ci.draw_polyline(up, Color(0.23, 0.11, 0.09, (0.78 - 0.28 * ln) * clampf(t_title * 1.2, 0.0, 1.0)), 2.0 if ln == 0 else 1.2, true)
		# ink-wick timer: the trail retracts to the red wax bead, the stroke ripples, warning shakes + sprays
		var frac := clampf(spells.ankh_choose_left / maxf(0.1, total), 0.0, 1.0)
		var warn := frac < 0.34
		var t_bar := clampf((ta - 0.18) / 0.32, 0.0, 1.0)
		var e_bar := _ankh_ease_out(t_bar)
		var b0 := Vector2(r.position.x + 36.0, r.position.y + 68.0)
		var b1 := Vector2(r.end.x - 36.0, r.position.y + 68.0)
		ci.draw_line(b0, b0.lerp(b1, e_bar), Color(0.23, 0.11, 0.09, 0.20), 5.0, true)
		for tk in 3:
			var tx := lerpf(b0.x, b1.x, float(tk + 1) / 4.0)
			var tick_a := clampf(t_bar * 1.5 - float(tk) * 0.15, 0.0, 1.0)
			ci.draw_line(Vector2(tx, b0.y - 4.5), Vector2(tx, b0.y + 4.5), Color(0.23, 0.11, 0.09, 0.5 * tick_a), 1.6, true)
		var we := b0.lerp(b1, frac)
		var bead := we
		var pulse := 0.5 + 0.5 * sin(time * (15.0 if warn else 4.2))
		bead += Vector2(sin(time * 43.0) * 1.7, cos(time * 31.0) * 1.7) if warn else Vector2(0.0, sin(time * 3.6) * 0.7)
		if frac > 0.004 and t_bar > 0.0:
			var seg_end := b0.lerp(we, e_bar)
			var wpts := PackedVector2Array()
			for k in 13:
				var u2 := float(k) / 12.0
				wpts.append(Vector2(lerpf(b0.x, seg_end.x, u2), b0.y + sin(u2 * 15.0 - time * (7.5 if warn else 4.2)) * (0.9 if warn else 0.45)))
			if wpts.size() >= 2 and seg_end.x - b0.x > 2.0:
				ci.draw_polyline(wpts, Color("b8331f") if warn else ink, 5.0, true)
				ci.draw_line(Vector2(wpts[0].x + 2.0, b0.y + 2.0), Vector2(seg_end.x - 3.0, b0.y + 2.0), Color(1.0, 0.9, 0.8, 0.22), 1.4, true)
			if t_bar > 0.55:
				ci.draw_circle(bead, 9.0 + 2.6 * pulse + (3.2 if warn else 0.0),
					Color(0.72, 0.2, 0.12, 0.24 + 0.20 * pulse) if warn else Color(0.78, 0.28, 0.16, 0.10 + 0.08 * pulse))
				ci.draw_circle(bead, 6.5, Color("d03a24") if warn else Color("b8331f"))
				ci.draw_circle(bead + Vector2(-1.6, -1.8), 2.2, Color(1.0, 0.9, 0.82, 0.8))
				if warn:
					ci.draw_arc(bead, 9.5 + 4.2 * pulse, 0.0, TAU, 18, Color(0.80, 0.22, 0.12, 0.85), 2.2, true)
					for k in 5:
						var ph := fposmod(time * 2.7 + float(k) * 0.21, 1.0)
						var dp := bead + Vector2(-7.0 - 25.0 * ph * (0.55 + 0.28 * float(k)) + sin(ph * 6.5 + float(k) * 1.7) * 4.5,
							-7.0 - 13.0 * ph + 36.0 * ph * ph)
						ci.draw_circle(dp, 2.6 * (1.0 - ph) + 0.7, Color(0.82, 0.24, 0.14, 0.9 * (1.0 - ph)))
		# pigment-wash tags: staggered drop-in, idle rock, hover lift + glow + twinkle
		for i in n:
			var rr: Rect2 = ankh_rects[i]
			var rec: Dictionary = spells.ankh_choices[i]
			var hk: float = float(ankh_hud_hover_k[i]) if i < ankh_hud_hover_k.size() else 0.0
			var t_chip := clampf((ta - 0.30 - float(i) * 0.085) / 0.5, 0.0, 1.0)
			if t_chip <= 0.0:
				continue
			var e_chip := _ankh_spring(t_chip, 7.0, 10.0)
			var chip_s := maxf(0.08, 0.22 + 0.78 * e_chip) + 0.12 * hk
			var chip_y := -25.0 * (1.0 - clampf(e_chip, 0.0, 1.0)) - 6.0 * hk + sin(time * 2.2 + float(i) * 1.6 + seed_v) * 1.4
			var chip_rot := (1.0 - clampf(e_chip, 0.0, 1.0)) * _ankh_hud_jit(i + 9, seed_v) * 0.6 \
				+ sin(time * 2.05 + float(i) * 1.7) * 0.065 + hk * sin(time * 5.4 + float(i)) * 0.06
			var chip_c := rr.get_center()
			if hk > 0.01:
				ci.draw_circle(chip_c + Vector2(0.0, -5.0 * hk), 31.0 + 3.5 * sin(time * 5.0 + float(i)), Color(0.98, 0.80, 0.38, 0.28 * hk + 0.08 * hk * sin(time * 6.0)))
			var cxf := _ankh_xf_about(xf, chip_c, chip_rot, Vector2(chip_s, chip_s), Vector2(0.0, chip_y))
			ci.draw_set_transform_matrix(cxf)
			_ankh_hud1_tag(ci, rr, int(rec.get("t", 0)), String(rec.get("sp", "")), seed_v + float(i) * 1.7, 0.0, boil, hk)
			ci.draw_set_transform_matrix(xf)
		ci.draw_set_transform_matrix(base)
		if roll_a > 0.02:
			_ankh_hud1_roll(ci, top_c, r.size.x * 0.5 * clampf(scl.x, 0.8, 1.06), r.position.y + r.size.y * clampf(scl.y, 0.05, 1.02), sway_off, roll_a)
	else:
		ankh_rects.clear()
		var r2 := Rect2(148.0, 236.0, 420.0, 122.0)
		# the place sheet re-opens with the same unroll, a faster bounce and a stronger breeze sway
		var e_in := _ankh_spring(clampf(ta / 0.8, 0.0, 1.0), 3.4, 4.8)
		var roll_a := clampf((1.0 - clampf(ta / 0.36, 0.0, 1.0)) * 2.4, 0.0, 1.0)
		var sway_on := clampf((ta - 0.15) / 0.35, 0.0, 1.0)
		var sway_r := (sin(time * 1.7 + 0.5) * 0.65 + sin(time * 1.0 + 2.1) * 0.35) * 0.03 * sway_on
		var sway_off := Vector2(sin(time * 0.9 + 1.1) * 3.4, sin(time * 2.1 + 0.3) * 2.4) * sway_on
		var top_c := Vector2(r2.position.x + r2.size.x * 0.5, r2.position.y)
		var outer_rot := -0.08 * (1.0 - clampf(ta / 0.4, 0.0, 1.0)) + sway_r
		var scl := Vector2(lerpf(0.8, 1.0, clampf(e_in, 0.0, 1.06)), maxf(0.05, e_in))
		var xf := _ankh_xf_about(base, top_c, outer_rot, scl, sway_off)
		ci.draw_set_transform_matrix(xf)
		_ankh_hud1_sheet(ci, r2, seed_v, ink, paper, paper_hi, boil)
		_ankh_hud1_sheen(ci, r2, 0.12, 0.35)
		if spells.ankh_pick >= 0 and spells.ankh_pick < spells.ankh_choices.size():
			var rec2: Dictionary = spells.ankh_choices[spells.ankh_pick]
			var t2 := int(rec2.get("t", 0))
			var sp2 := String(rec2.get("sp", ""))
			var tc := Vector2(r2.position.x + 66.0, r2.position.y + 58.0)
			var pulse := 0.5 + 0.5 * sin(time * 4.4)
			var tag_bob := sin(time * 2.6 + 0.3) * 1.5
			# the chosen tag stamps itself onto the sheet: big + tilted -> lands with a squash
			var t_tag := clampf((ta - 0.14) / 0.5, 0.0, 1.0)
			if t_tag > 0.0:
				var e_tag := _ankh_spring(t_tag, 6.5, 10.0)
				var tag_s := maxf(0.08, 1.9 - 0.9 * e_tag)
				var tag_rot := lerpf(0.34, -0.045, clampf(e_tag, 0.0, 1.0)) + sin(time * 2.35 + 0.8) * 0.05
				ci.draw_circle(tc + Vector2(0.0, tag_bob), 39.0 + 5.0 * pulse, Color(0.95, 0.75, 0.30, 0.14 + 0.12 * pulse))
				ci.draw_set_transform_matrix(_ankh_xf_about(xf, tc, tag_rot, Vector2(tag_s, tag_s), Vector2(0.0, tag_bob)))
				_ankh_hud1_tag(ci, Rect2(tc - Vector2(34.0, 34.0), Vector2(68.0, 68.0)), t2, sp2, seed_v + 5.0, 0.0, boil, 0.0)
				ci.draw_set_transform_matrix(xf)
			# red wax pin slams onto the tag corner, bounces and splashes droplets
			var t_pin := clampf((ta - 0.40) / 0.32, 0.0, 1.0)
			if t_pin > 0.0:
				var e_pin := _ankh_spring(t_pin, 8.0, 13.0)
				var pin := tc + Vector2(30.0, -30.0) + Vector2(0.0, tag_bob * 0.55)
				var splat := clampf((ta - 0.54) / 0.28, 0.0, 1.0)
				if splat > 0.0 and splat < 1.0:
					for k in 6:
						var a := -2.7 + float(k) * 0.55
						var dist := 9.0 + 19.0 * splat
						ci.draw_circle(pin + Vector2(cos(a), sin(a)) * dist, 2.8 * (1.0 - splat) + 0.5, Color(0.74, 0.20, 0.12, 0.92 * (1.0 - splat)))
				var ps := maxf(0.06, e_pin)
				ci.draw_set_transform_matrix(_ankh_xf_about(xf, pin, 0.0, Vector2(ps, ps)))
				ci.draw_circle(pin + Vector2(1.5, 2.0), 10.0, Color(0.06, 0.04, 0.03, 0.4))
				ci.draw_circle(pin, 8.5, Color("b8331f"))
				ci.draw_arc(pin, 8.5, 0.0, TAU, 16, ink, 2.0, true)
				ci.draw_circle(pin + Vector2(-2.0, -2.2), 2.6, Color(1.0, 0.86, 0.6, 0.85))
				ci.draw_arc(pin, 11.5, PI * 0.2, PI * 0.9, 8, Color(0.86, 0.6, 0.36, 0.5), 1.4, true)
				ci.draw_set_transform_matrix(xf)
			# instruction lines slide in from the right
			var fnt := Ui.font("head")
			var lines := _ankh_wrap_lines(fnt, tr("SPELL_ANKH_PLACE"), 268.0, 23)
			for li in lines.size():
				var t_ln := clampf((ta - 0.18 - float(li) * 0.1) / 0.32, 0.0, 1.0)
				if t_ln <= 0.0:
					continue
				var e_ln := _ankh_ease_out(t_ln)
				ci.draw_string(fnt, Vector2(r2.position.x + 116.0 + (1.0 - e_ln) * 24.0, r2.position.y + 48.0 + float(li) * 27.0), String(lines[li]),
					HORIZONTAL_ALIGNMENT_LEFT, 272.0, 23, _ankh_a(ink, t_ln))
			# ink arrow: bobs up and down with a fading echo arrow marching below it
			var t_arr := clampf((ta - 0.24) / 0.3, 0.0, 1.0)
			if t_arr > 0.0:
				var e_arr := _ankh_ease_out(t_arr)
				var ax := r2.end.x - 38.0
				var ay := r2.position.y + 34.0 + sin(time * 3.8) * 5.2
				var echo_ph := fposmod(time * 1.25, 1.0)
				ci.draw_line(Vector2(ax, ay + 36.0 + 9.0 * echo_ph), Vector2(ax, ay + 44.0 + 9.0 * echo_ph), _ankh_a(ink, (1.0 - echo_ph) * 0.42 * e_arr), 3.2, true)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(ax - 8.0, ay + 40.0 + 9.0 * echo_ph), Vector2(ax + 8.0, ay + 40.0 + 9.0 * echo_ph),
					Vector2(ax, ay + 54.0 + 9.0 * echo_ph)]), _ankh_a(ink, (1.0 - echo_ph) * 0.36 * e_arr))
				var a_off := (1.0 - e_arr) * 10.0
				ci.draw_line(Vector2(ax, ay + a_off), Vector2(ax, ay + 34.0 + a_off), _ankh_a(ink, e_arr), 3.8, true)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(ax - 10.0, ay + 29.0 + a_off), Vector2(ax + 10.0, ay + 29.0 + a_off),
					Vector2(ax, ay + 48.0 + a_off)]), _ankh_a(ink, e_arr))
				ci.draw_line(Vector2(ax - 6.0, ay + 4.0 + a_off), Vector2(ax - 6.0, ay + 28.0 + a_off), _ankh_a(Color(1.0, 0.95, 0.85), 0.28 * e_arr), 1.4, true)
		ci.draw_set_transform_matrix(base)
		if roll_a > 0.02:
			_ankh_hud1_roll(ci, top_c, r2.size.x * 0.5 * clampf(scl.x, 0.8, 1.06), r2.position.y + r2.size.y * clampf(scl.y, 0.05, 1.02), sway_off, roll_a)


# =====================================================================================================
# Option 2 - "Estandarte de Faiência" (chosen by the creator, default): pennant cloth in the Anubis portrait
# purple (#8a4d65) a bit darker, gold rod/trim, faience plaques, enamel cartouche timer. Handles every Ankh
# offer: 3 choices (Lv.1) and 5 choices (Lv.2/3); special plaques (sp != "") get a pulsing golden aura with
# orbiting sparkles and a gem medallion badge whose emblem tells the special kind (wild, gold, coin, radiant,
# light_burst, mummy, sand, seal, scale).
# =====================================================================================================

const ANKH_HUD2_CLOTH := Color("6a3a4e")      # HUDB_GODS["anubis"].bg (#8a4d65) darkened ~24%
const ANKH_HUD2_CLOTH_HI := Color("7c445a")   # inner field, a touch lighter (still ~12% darker than the portrait bg)
const ANKH_HUD2_BADGE_BG := Color("3b2131")   # dark plum inside the gold badge
const ANKH_HUD2_TRACK := Color("2c1623")      # empty enamel cartouche track


func _ankh_hud2_sp_col(sp: String) -> Color:
	match sp:
		"wild": return Color("f3ead6")
		"gold": return Color("ffd45a")
		"coin": return Color("ffe08a")
		"radiant": return Color("fff3d0")
		"light_burst": return Color("ffe9a0")
		"mummy": return Color("b5473a")
		"sand": return Color("c48e2b")
		"seal": return Color("9a948c")
		"metal": return METAL_COL
		"chameleon": return ChameleonFx.COL
		"scale": return Color("8a8a86")
		"eclipse": return Color("2a2733")
		"vessel": return Color("b8683a")
		"livingink": return Color("3a4a94")
	return Color("ffe08a")


func _ankh_hud2_sp_badge(ci: Control, c: Vector2, size: float, sp: String, t: int) -> void:
	# gem medallion on the top-right corner of a special plaque; emblem in dark sepia or cream by gem luminance
	var ink := Color("1a120c")
	var gold := Color("f2b84a")
	var gold_hi := Color("ffe4a2")
	var gold_dk := Color("8f5a1c")
	var col := _ankh_hud2_sp_col(sp)
	var pulse := 0.5 + 0.5 * sin(time * 4.6 + float(t) * 0.8)
	var br := (size * 0.155 + 0.6) * (1.0 + 0.06 * sin(time * 5.2 + float(t)))
	var cc := c + Vector2(size * 0.33, -size * 0.33)
	var ic := Color("fff3dc") if col.get_luminance() < 0.62 else ink
	ci.draw_circle(cc, br * 1.9 + 1.5 * pulse, Color(1.0, 0.82, 0.40, 0.14 + 0.10 * pulse))
	ci.draw_circle(cc + Vector2(1.0, 1.4), br + 1.7, ink)
	ci.draw_circle(cc, br + 0.9, gold)
	ci.draw_circle(cc, br - 0.6, col.darkened(0.08))
	ci.draw_arc(cc, br + 0.9, PI * 1.04, PI * 1.48, 8, Color(gold_hi.r, gold_hi.g, gold_hi.b, 0.85), 1.5, true)
	ci.draw_arc(cc, br + 1.2, 0.0, TAU, 18, ink, 1.6, true)
	var s := br * 0.62
	match sp:
		"wild":
			# four-point compass star = universal wildcard
			ci.draw_colored_polygon(PackedVector2Array([cc + Vector2(0.0, -s), cc + Vector2(s * 0.32, -s * 0.32), cc + Vector2(s, 0.0),
				cc + Vector2(s * 0.32, s * 0.32), cc + Vector2(0.0, s), cc + Vector2(-s * 0.32, s * 0.32), cc + Vector2(-s, 0.0),
				cc + Vector2(-s * 0.32, -s * 0.32)]), ink)
			ci.draw_circle(cc, s * 0.22, Color("f3ead6"))
		"gold":
			ci.draw_colored_polygon(PackedVector2Array([cc + Vector2(0.0, -s), cc + Vector2(s, 0.0), cc + Vector2(0.0, s), cc + Vector2(-s, 0.0)]), gold_dk)
			ci.draw_colored_polygon(PackedVector2Array([cc + Vector2(0.0, -s * 0.45), cc + Vector2(s * 0.45, 0.0), cc + Vector2(0.0, s * 0.45), cc + Vector2(-s * 0.45, 0.0)]), gold_hi)
		"coin":
			ci.draw_arc(cc, s * 0.82, 0.0, TAU, 14, gold_dk, 1.8, true)
			ci.draw_circle(cc, s * 0.28, gold_dk)
		"radiant":
			ci.draw_circle(cc, s * 0.48, gold_dk)
			for k in 4:
				var a := float(k) * PI * 0.5 + PI * 0.25
				ci.draw_line(cc + Vector2(cos(a), sin(a)) * s * 0.66, cc + Vector2(cos(a), sin(a)) * s * 1.05, gold_dk, 1.6, true)
		"light_burst":
			for k in 6:
				var a2 := float(k) * TAU / 6.0
				ci.draw_line(cc, cc + Vector2(cos(a2), sin(a2)) * s, gold_dk, 1.6, true)
			ci.draw_circle(cc, s * 0.26, gold_dk)
		"mummy":
			ci.draw_line(cc + Vector2(-s, -s * 0.38), cc + Vector2(s, -s * 0.38), ic, 1.8, true)
			ci.draw_line(cc + Vector2(-s, s * 0.28), cc + Vector2(s, s * 0.28), ic, 1.8, true)
			ci.draw_line(cc + Vector2(-s * 0.2, -s * 0.95), cc + Vector2(s * 0.3, s * 0.95), ic, 1.4, true)
		"sand":
			for k in 3:
				ci.draw_circle(cc + Vector2(-s * 0.6 + s * 0.6 * float(k), s * 0.25 - (s * 0.32 if k == 1 else 0.0)), s * 0.24, gold_dk)
		"seal":
			ci.draw_rect(Rect2(cc - Vector2(s * 0.7, s * 0.7), Vector2(s * 1.4, s * 1.4)), gold_dk, false, 1.6)
			ci.draw_line(cc + Vector2(-s * 0.28, -s * 0.28), cc + Vector2(s * 0.16, s * 0.12), gold_dk, 1.4, true)
		"metal":
			# the anvil of the HUD card
			ci.draw_colored_polygon(PackedVector2Array([cc + Vector2(-s, -s * 0.62), cc + Vector2(s * 0.95, -s * 0.62), cc + Vector2(s * 0.62, -s * 0.08),
				cc + Vector2(s * 0.30, s * 0.05), cc + Vector2(s * 0.30, s * 0.38), cc + Vector2(s * 0.78, s * 0.78), cc + Vector2(-s * 0.78, s * 0.78),
				cc + Vector2(-s * 0.30, s * 0.38), cc + Vector2(-s * 0.30, s * 0.05), cc + Vector2(-s * 0.55, -s * 0.12)]), ic)
		"chameleon":
			# the curled tail of the HUD card
			var tail := PackedVector2Array()
			for k in 22:
				var ta := float(k) / 21.0 * 11.5
				tail.append(cc + Vector2(cos(ta), sin(ta)) * s * (1.0 - 0.80 * float(k) / 21.0))
			ci.draw_polyline(tail, ic, 1.8, true)
		"scale":
			ci.draw_polyline(PackedVector2Array([cc + Vector2(-s * 0.4, -s * 0.9), cc + Vector2(s * 0.25, -s * 0.3),
				cc + Vector2(-s * 0.2, s * 0.15), cc + Vector2(s * 0.4, s * 0.9)]), gold_dk, 1.7, true)
		_:
			ci.draw_circle(cc, s * 0.45, gold_dk)


func _ankh_hud2_sp_aura(ci: Control, c: Vector2, rad: float, phase_v: float) -> void:
	# golden pulsing ring + orbiting sparkles around a special plaque
	var pl := 0.5 + 0.5 * sin(time * 4.0 + phase_v)
	ci.draw_circle(c, rad + 4.0, Color(1.0, 0.82, 0.42, 0.10 + 0.08 * pl))
	ci.draw_arc(c, rad + 1.6 + 1.2 * pl, 0.0, TAU, 32, Color(1.0, 0.88, 0.55, 0.62 + 0.30 * pl), 2.2, true)
	for k in 4:
		var a := time * 1.35 + float(k) * TAU / 4.0 + phase_v
		var rr := rad + 5.0 + 1.5 * sin(time * 3.1 + float(k))
		var dp := c + Vector2(cos(a), sin(a)) * rr
		ci.draw_circle(dp, 4.4, Color(1.0, 0.82, 0.42, 0.15))
		ci.draw_circle(dp, 2.4, Color(1.0, 0.94, 0.74, 0.62 + 0.30 * sin(time * 5.0 + float(k) * 1.7)))


func _ankh_hud2_sp_ring(ci: Control, c: Vector2, rad: float, phase_v: float) -> void:
	# bright pulsing gold ring drawn over the special plaque shadow so the special always reads clearly
	var pl := 0.5 + 0.5 * sin(time * 4.0 + phase_v)
	ci.draw_arc(c, rad + 1.4 + 1.0 * pl, 0.0, TAU, 34, Color(1.0, 0.90, 0.62, 0.78 + 0.20 * pl), 2.2, true)
	ci.draw_arc(c, rad + 1.4 + 1.0 * pl, PI * 1.08 + time * 0.9, PI * 1.52 + time * 0.9, 10, Color(1.0, 0.99, 0.9, 0.85), 1.6, true)


func _ankh_hud2_plaque(ci: Control, c: Vector2, size: float, t: int, sp: String, ang: float, boil: int, hk := 0.0) -> void:
	var ink := Color("1a120c")
	var gold := Color("f2b84a")
	var gold_hi := Color("ffe4a2")
	var gold_dk := Color("8f5a1c")
	var col: Color = _sym_color(t)
	var hs := size * 0.5
	var pr := Rect2(c - Vector2(hs, hs), Vector2(size, size))
	ci.draw_colored_polygon(_ankh_shift(_ankh_rot_pts(_ankh_rrect(pr.grow(2.0 + 1.6 * hk), size * 0.19), c, ang), Vector2(3.6 + 1.4 * hk, 4.8 + 2.2 * hk)),
		Color(0.03, 0.03, 0.05, 0.46 + 0.12 * hk))
	ci.draw_colored_polygon(_ankh_rot_pts(_ankh_rrect(pr.grow(2.0), size * 0.19), c, ang), ink)
	ci.draw_colored_polygon(_ankh_rot_pts(_ankh_rrect(pr.grow(0.6), size * 0.17), c, ang), gold_dk)
	ci.draw_colored_polygon(_ankh_rot_pts(_ankh_rrect(pr, size * 0.16), c, ang), gold)
	ci.draw_colored_polygon(_ankh_rot_pts(_ankh_rrect(pr.grow(-size * 0.052), size * 0.135), c, ang), col.darkened(0.12))
	ci.draw_colored_polygon(_ankh_rot_pts(_ankh_rrect(pr.grow(-size * 0.115), size * 0.11), c, ang), col)
	ci.draw_arc(c, size * 0.36, PI * 1.06, PI * 1.46, 10, Color(1, 1, 1, 0.42 + 0.26 * hk), 2.8, true)
	ci.draw_arc(c, size * 0.40, PI * 0.10, PI * 0.42, 8, Color(0, 0, 0, 0.16), 2.2, true)
	# moving glaze reflection on the vitrified center
	var gp := fposmod(time * 0.8 + float(t) * 0.37, 1.0)
	var gx := c.x - size * 0.28 + gp * size * 0.42
	ci.draw_circle(Vector2(gx, c.y - size * 0.20), 2.2, Color(1.0, 1.0, 1.0, 0.24 * sin(gp * PI)))
	_draw_hudb_glyph(ci, c, t, size * 0.52, _ankh_glyph_color(col), boil)
	if sp != "":
		_ankh_hud2_sp_badge(ci, c, size, sp, t)


func _ankh_hud2_rod(ci: Control, bxf: Transform2D, top_y: float, half: float, e_fin: float, badge_t: float, boil: int) -> void:
	# gold rod, finials and the central plum badge (drawn over the cloth; not scaled by the unfurl)
	var ink := Color("1a120c")
	var gold := Color("f2b84a")
	var gold_hi := Color("ffe4a2")
	ci.draw_set_transform_matrix(bxf)
	var rx_a := 360.0 - half
	var rx_b := 360.0 + half
	ci.draw_line(Vector2(rx_a, top_y), Vector2(rx_b, top_y), ink, 8.0, true)
	ci.draw_line(Vector2(rx_a, top_y), Vector2(rx_b, top_y), gold, 5.0, true)
	if half > 12.0:
		ci.draw_line(Vector2(rx_a + 4.0, top_y - 1.6), Vector2(rx_b - 4.0, top_y - 1.6), Color(gold_hi.r, gold_hi.g, gold_hi.b, 0.8), 1.4, true)
	var fs := clampf(e_fin, 0.15, 1.15)
	for fx in [rx_a, rx_b]:
		ci.draw_circle(Vector2(fx, top_y), 9.0 * fs, ink)
		ci.draw_circle(Vector2(fx, top_y), 7.0 * fs, gold)
		ci.draw_circle(Vector2(fx - 2.0, top_y - 2.2), 2.4 * fs, gold_hi)
	if badge_t > 0.0:
		var e_b := _ankh_spring(clampf(badge_t, 0.0, 1.0), 6.5, 10.0)
		var b_rot := (1.0 - clampf(badge_t, 0.0, 1.0)) * -2.6 + sin(time * 1.7) * 0.09
		var b_sc := maxf(0.05, 0.12 + 0.88 * e_b)
		var bc := Vector2(360.0, top_y + sin(time * 2.4 + 0.3) * 1.0)
		var bp := 0.5 + 0.5 * sin(time * 3.1)
		ci.draw_set_transform_matrix(bxf)
		ci.draw_circle(bc, 24.0 + 4.0 * bp, Color(0.98, 0.80, 0.36, 0.10 + 0.12 * bp))
		ci.draw_set_transform_matrix(_ankh_xf_about(bxf, bc, b_rot, Vector2(b_sc, b_sc)))
		ci.draw_circle(bc + Vector2(2.0, 3.0), 21.0, Color(0.03, 0.03, 0.05, 0.5))
		ci.draw_circle(bc, 21.0, ink)
		ci.draw_circle(bc, 18.5, gold)
		ci.draw_circle(bc, 15.0, ANKH_HUD2_BADGE_BG)
		ci.draw_arc(bc, 16.8, PI * 1.05, PI * 1.45, 8, Color(1, 1, 1, 0.35), 2.0, true)
		_draw_hudb_glyph(ci, bc, 3, 26.0, gold_hi, boil)
		ci.draw_set_transform_matrix(bxf)


func _draw_ankh_hud_2(ci: Control, phase: String, boil: int) -> void:
	var ink := Color("1a120c")
	var night := ANKH_HUD2_CLOTH
	var night_hi := ANKH_HUD2_CLOTH_HI
	var gold := Color("f2b84a")
	var gold_hi := Color("ffe4a2")
	var gold_dk := Color("8f5a1c")
	var cream := Color("fff3dc")
	var total := float(Data.spell_def("ankh_return").get("choose_time", ANKH_HUD_TIME))
	var fnt := Ui.font("head")
	var ta := maxf(0.0, time - ankh_hud_enter_t)
	var base := Transform2D.IDENTITY
	if phase == "choose":
		var n: int = spells.ankh_choices.size()
		# 3 choices (Lv.1): big plaques; 5 choices (Lv.2/3, with specials): slightly smaller plaques and a deeper V
		var five := n > 3
		var chip_w := 62.0 if five else 68.0
		var chip_gap := 8.0 if five else 12.0
		var chip_y0 := 302.0 if five else 304.0
		var plaque_sz := 62.0 if five else 66.0
		var half_p := plaque_sz * 0.5
		var sw_k := 0.8 if five else 1.0
		ankh_rects = _ankh_hud_rects(n, chip_y0, chip_w, chip_gap)
		var top_y := 240.0
		var kick := -6.0 * exp(-5.0 * ta) * sin(ta * 15.0)
		var yoff := sin(time * 1.6) * 1.8 * clampf(ta / 0.35, 0.0, 1.0) + kick
		var bxf := Transform2D(Vector2(1, 0), Vector2(0, 1), Vector2(0, yoff))
		ci.draw_set_transform_matrix(bxf)
		var t_rod := clampf(ta / 0.55, 0.0, 1.0)
		var e_rod := _ankh_spring(t_rod, 3.6, 5.2)
		var half := 244.0 * clampf(e_rod, 0.0, 1.12)
		# cloth unfurls from the rod (anchored at the top centre); rod, finials and badge follow after
		var t_cloth := clampf((ta - 0.09) / 0.82, 0.0, 1.0)
		var e_cl := _ankh_spring(t_cloth, 3.8, 4.6) if t_cloth > 0.0 else 0.0
		var cloth_sy := maxf(0.05, e_cl)
		var cloth_sx := lerpf(0.7, 1.0, clampf(e_cl, 0.0, 1.08))
		var top_c := Vector2(360.0, top_y)
		var cloth_xf := _ankh_xf_about(bxf, top_c, (1.0 - clampf(t_cloth, 0.0, 1.0)) * 0.05, Vector2(cloth_sx, cloth_sy))
		if t_cloth > 0.0:
			ci.draw_set_transform_matrix(cloth_xf)
			# cloth waving in the wind: lower corners + bottom tip swing (deeper V when 5 plaques are hanging)
			var base_yl := 360.0 if five else 356.0
			var base_tip_y := 398.0 if five else 392.0
			var sw_l := 2.2 * sin(time * 2.2 + 0.9)
			var sw_r := 2.2 * sin(time * 2.2 + 2.1)
			var tip := Vector2(360.0 + 5.5 * sin(time * 2.15 + 0.3), base_tip_y + 1.6 * sin(time * 4.3 + 0.4))
			var yl := base_yl + 1.6 * sin(time * 3.1 + 0.2)
			var yr := base_yl + 1.6 * sin(time * 3.1 + 1.9)
			var body := PackedVector2Array([Vector2(136.0, top_y), Vector2(584.0, top_y), Vector2(592.0 + sw_r, yr), tip, Vector2(128.0 + sw_l, yl)])
			ci.draw_colored_polygon(_ankh_shift(body, Vector2(5.0, 8.0)), Color(0.03, 0.03, 0.05, 0.5))
			ci.draw_colored_polygon(body, night)
			var inner := PackedVector2Array([Vector2(146.0, top_y + 8.0), Vector2(574.0, top_y + 8.0),
				Vector2(581.0 + sw_r * 0.7, yr - 6.0), Vector2(tip.x, tip.y - 12.0), Vector2(139.0 + sw_l * 0.7, yl - 6.0)])
			ci.draw_colored_polygon(inner, night_hi)
			if five:
				_ankh_dot_fade(ci, Rect2(140.0, 330.0, 42.0, 18.0), gold, 6.0, 0.3, 1.8, 0.34)
				_ankh_dot_fade(ci, Rect2(538.0, 330.0, 42.0, 18.0), gold, 6.0, 0.3, 1.8, 0.34)
			else:
				_ankh_dot_fade(ci, Rect2(140.0, 330.0, 64.0, 24.0), gold, 6.0, 0.3, 2.0, 0.34)
				_ankh_dot_fade(ci, Rect2(516.0, 330.0, 64.0, 24.0), gold, 6.0, 0.3, 2.0, 0.34)
			var edge := body.duplicate()
			edge.append(body[0])
			ci.draw_polyline(edge, gold_dk, 5.6, true)
			ci.draw_polyline(edge, gold, 3.2, true)
			var inner_ln := inner.duplicate()
			inner_ln.append(inner[0])
			ci.draw_polyline(inner_ln, Color(gold_hi.r, gold_hi.g, gold_hi.b, 0.55), 1.3, true)
			# title slides in; flanking gold diamonds pulse and sparkle
			var t_title := clampf((ta - 0.18) / 0.34, 0.0, 1.0)
			var e_title := _ankh_ease_out(t_title)
			ci.draw_string(fnt, Vector2(150.0 + (1.0 - e_title) * 22.0, top_y + 42.0), tr("SPELL_ANKH_PICK"),
				HORIZONTAL_ALIGNMENT_CENTER, 420.0, 24, _ankh_a(cream, t_title))
			for di in 2:
				var sx := 166.0 if di == 0 else 554.0
				var tws := 0.5 + 0.5 * sin(time * 4.6 + float(di) * 2.2)
				var dsz := 5.0 + 2.3 * tws
				var dc := Vector2(sx, top_y + 33.0 + sin(time * 3.0 + float(di) * 1.3) * 1.3)
				ci.draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -dsz), dc + Vector2(dsz, 0), dc + Vector2(0, dsz), dc + Vector2(-dsz, 0)]),
					_ankh_a(gold, 0.55 + 0.45 * t_title))
				if tws > 0.65:
					ci.draw_circle(dc, 6.0 + 7.0 * (tws - 0.65) / 0.35, Color(gold_hi.r, gold_hi.g, gold_hi.b, 0.26 * (tws - 0.65) / 0.35 * t_title))
			# enamel cartouche timer: reveals left->right, sheen travels inside the fill, gems breathe/pulse
			var frac := clampf(spells.ankh_choose_left / maxf(0.1, total), 0.0, 1.0)
			var warn := frac < 0.34
			var t_bar := clampf((ta - 0.15) / 0.32, 0.0, 1.0)
			var e_bar := _ankh_ease_out(t_bar)
			var jx := sin(time * 44.0) * 1.3 if warn else sin(time * 2.2) * 0.5
			var jy := cos(time * 37.0) * 0.9 if warn else 0.0
			var bar := Rect2(214.0 + jx, top_y + 49.0 + jy, 292.0, 11.0)
			if t_bar > 0.0:
				ci.draw_set_transform_matrix(_ankh_xf_about(cloth_xf, Vector2(360.0, top_y + 54.5), 0.0, Vector2(maxf(0.06, e_bar), 1.0)))
				ci.draw_colored_polygon(_ankh_rrect(bar.grow(3.2), 8.0), ink)
				ci.draw_colored_polygon(_ankh_rrect(bar.grow(1.4), 6.4), gold_dk)
				ci.draw_colored_polygon(_ankh_rrect(bar.grow(0.3), 5.6), gold)
				ci.draw_colored_polygon(_ankh_rrect(bar.grow(-1.5), 4.4), ANKH_HUD2_TRACK)
				var fw := bar.size.x * frac
				if fw > 3.0:
					var fr := Rect2(bar.position.x, bar.position.y, fw, bar.size.y)
					var fcol := Color("ff6a45") if warn else Color("34c4bb")
					ci.draw_colored_polygon(_ankh_rrect(fr, 4.0), fcol)
					ci.draw_line(Vector2(fr.position.x + 3.0, fr.position.y + 2.2), Vector2(fr.end.x - 3.0, fr.position.y + 2.2), Color(1, 1, 1, 0.36), 1.6, true)
					var hi_ph := fposmod(time * 0.66, 1.0)
					if fw > 16.0:
						var hx := fr.position.x + 4.0 + hi_ph * maxf(6.0, fw - 8.0)
						ci.draw_line(Vector2(maxf(fr.position.x + 3.0, hx - 8.0), fr.position.y + 5.6), Vector2(minf(fr.end.x - 3.0, hx + 8.0), fr.position.y + 5.6),
							Color(1.0, 1.0, 1.0, 0.34 * sin(hi_ph * PI)), 2.0, true)
				for gi in 2:
					var ex := bar.position.x - 12.0 if gi == 0 else bar.end.x + 12.0
					var ec := Vector2(ex, bar.position.y + bar.size.y * 0.5)
					var gcol := Color("ff6a45") if warn else Color("34c4bb")
					var gr := 5.6 + 0.9 * sin(time * (11.0 if warn else 3.6) + float(gi) * 1.7)
					ci.draw_circle(ec, 7.8, ink)
					ci.draw_circle(ec, gr, gcol)
					ci.draw_circle(ec + Vector2(-1.6, -1.6), 1.5 + 0.6 * (0.5 + 0.5 * sin(time * 4.8 + float(gi))), Color(1, 1, 1, 0.7))
					if warn:
						ci.draw_arc(ec, 10.0 + 2.6 * (0.5 + 0.5 * sin(time * 13.0 + float(gi))), 0.0, TAU, 14, Color(0.92, 0.36, 0.22, 0.55), 1.6, true)
				ci.draw_set_transform_matrix(cloth_xf)
			# gold rail + hanging faience plaques (pendulums under the rail)
			var rx0 := (ankh_rects[0] as Rect2).position.x - (9.0 if five else 12.0)
			var rx1 := (ankh_rects[n - 1] as Rect2).end.x + (9.0 if five else 12.0)
			var ry := (297.0 if five else 301.0) + sin(time * 2.0 + 0.4) * 0.9
			ci.draw_line(Vector2(rx0, ry + 1.2), Vector2(rx1, ry + 1.2), ink, 4.6, true)
			ci.draw_line(Vector2(rx0, ry), Vector2(rx1, ry), gold, 2.4, true)
			for rxe in [rx0, rx1]:
				ci.draw_circle(Vector2(rxe, ry), 4.2, ink)
				ci.draw_circle(Vector2(rxe, ry), 2.6, gold_hi)
			var glint_u := fposmod(time * 0.42, 1.0)
			var gp := Vector2(lerpf(rx0, rx1, glint_u), ry)
			ci.draw_circle(gp, 5.5, Color(gold_hi.r, gold_hi.g, gold_hi.b, 0.30 * sin(glint_u * PI)))
			ci.draw_circle(gp, 2.0, Color(1.0, 0.97, 0.84, 0.85 * sin(glint_u * PI)))
			var chips := []
			for i in n:
				var rr: Rect2 = ankh_rects[i]
				var rec: Dictionary = spells.ankh_choices[i]
				var sp_i := String(rec.get("sp", ""))
				var hk: float = float(ankh_hud_hover_k[i]) if i < ankh_hud_hover_k.size() else 0.0
				var t_i := ta - (0.34 + float(i) * 0.09)
				if t_i <= 0.0:
					continue
				var t_n := clampf(t_i / 0.45, 0.0, 1.0)
				var e_i := _ankh_spring(t_n, 6.8, 10.5)
				var c0 := rr.get_center()
				var pivot := Vector2(c0.x + sin(time * 1.3 + float(i) * 0.8) * 1.0, ry + 1.5)
				var base_ang := (0.11 * sin(time * 2.45 + float(i) * 1.85 + 0.4) + 0.035 * sin(time * 4.3 + float(i) * 0.9)) * sw_k
				var drop_ang := 0.34 * sw_k * exp(-2.5 * t_i) * sin(9.5 * t_i + float(i) * 0.7)
				var theta := base_ang * (1.0 - 0.55 * hk) + drop_ang
				var p_scale := maxf(0.08, 0.25 + 0.75 * e_i) * (1.0 + 0.12 * hk)
				var length := maxf(8.0, half_p * p_scale + (c0.y - pivot.y - half_p) - 5.0 * hk - (half_p * 2.0 + 1.0) * (1.0 - clampf(e_i, 0.0, 1.0)))
				var c_rot := pivot + Vector2(sin(theta) * length, cos(theta) * length)
				var top_pt := pivot + Vector2(sin(theta) * maxf(0.0, length - half_p * p_scale), cos(theta) * maxf(0.0, length - half_p * p_scale))
				chips.append({"i": i, "rec": rec, "sp": sp_i, "hk": hk, "c": c_rot, "theta": theta, "s": p_scale, "pivot": pivot, "top": top_pt})
				# pass 1: threads, hover halo and special auras (behind every plaque)
				if hk > 0.01:
					ci.draw_circle(c_rot + Vector2(0.0, 2.0), (half_p + 3.0) * p_scale + 1.0 + 3.2 * sin(time * 5.2 + float(i)), Color(0.98, 0.82, 0.40, 0.28 * hk + 0.07 * hk * sin(time * 6.0)))
				ci.draw_line(pivot, top_pt, ink, 4.4, true)
				ci.draw_line(pivot, top_pt, gold, 2.2, true)
				for lk in 3:
					var lp := pivot.lerp(top_pt, 0.22 + 0.28 * float(lk))
					ci.draw_circle(lp, 2.6, ink)
					ci.draw_circle(lp, 1.8, gold_hi)
				if sp_i != "":
					_ankh_hud2_sp_aura(ci, c_rot + Vector2(0.0, 1.0), (half_p + 4.5) * p_scale, float(i) * 1.37)
			# pass 2: hanging plaques (and their gem badges) over the auras
			for ch in chips:
				var c_ch: Vector2 = ch["c"]
				var th_ch: float = float(ch["theta"])
				var sc_ch: float = float(ch["s"])
				var hk_ch: float = float(ch["hk"])
				var sp_ch: String = ch["sp"]
				var rec_ch: Dictionary = ch["rec"]
				ci.draw_set_transform_matrix(_ankh_xf_about(cloth_xf, c_ch, th_ch, Vector2(sc_ch, sc_ch)))
				_ankh_hud2_plaque(ci, c_ch, plaque_sz, int(rec_ch.get("t", 0)), sp_ch, 0.0, boil, hk_ch)
				ci.draw_set_transform_matrix(cloth_xf)
				if sp_ch != "":
					_ankh_hud2_sp_ring(ci, c_ch + Vector2(0.0, 1.0), (half_p + 4.5) * sc_ch, float(ch["i"]) * 1.37)
		_ankh_hud2_rod(ci, bxf, top_y, half, clampf(e_rod, 0.15, 1.15), clampf((ta - 0.04) / 0.52, 0.0, 1.0) if ta > 0.04 else 0.0, boil)
		ci.draw_set_transform_matrix(base)
	else:
		ankh_rects.clear()
		var top_y2 := 244.0
		var kick := -5.0 * exp(-5.0 * ta) * sin(ta * 15.0)
		var yoff := sin(time * 1.7 + 0.5) * 1.6 * clampf(ta / 0.35, 0.0, 1.0) + kick
		var bxf := Transform2D(Vector2(1, 0), Vector2(0, 1), Vector2(0, yoff))
		ci.draw_set_transform_matrix(bxf)
		var t_rod := clampf(ta / 0.5, 0.0, 1.0)
		var e_rod := _ankh_spring(t_rod, 3.6, 5.2)
		var half := 238.0 * clampf(e_rod, 0.0, 1.12)
		var t_cloth := clampf((ta - 0.08) / 0.8, 0.0, 1.0)
		var e_cl := _ankh_spring(t_cloth, 3.8, 4.6) if t_cloth > 0.0 else 0.0
		var cloth_sy := maxf(0.05, e_cl)
		var cloth_sx := lerpf(0.7, 1.0, clampf(e_cl, 0.0, 1.08))
		var top_c := Vector2(360.0, top_y2)
		var cloth_xf := _ankh_xf_about(bxf, top_c, (1.0 - clampf(t_cloth, 0.0, 1.0)) * 0.06, Vector2(cloth_sx, cloth_sy))
		if t_cloth > 0.0:
			ci.draw_set_transform_matrix(cloth_xf)
			var swl := 2.0 * sin(time * 2.35 + 1.1)
			var swr := 2.0 * sin(time * 2.35 + 2.6)
			var tip := Vector2(360.0 + 4.8 * sin(time * 2.25 + 0.6), 350.0 + 1.4 * sin(time * 4.5 + 0.2))
			var yl := 320.0 + 1.4 * sin(time * 3.2 + 0.5)
			var yr := 320.0 + 1.4 * sin(time * 3.2 + 2.2)
			var body2 := PackedVector2Array([Vector2(142.0, top_y2), Vector2(578.0, top_y2), Vector2(586.0 + swr, yr), tip, Vector2(134.0 + swl, yl)])
			ci.draw_colored_polygon(_ankh_shift(body2, Vector2(5.0, 8.0)), Color(0.03, 0.03, 0.05, 0.5))
			ci.draw_colored_polygon(body2, night)
			var inner2 := PackedVector2Array([Vector2(150.0, top_y2 + 7.0), Vector2(570.0, top_y2 + 7.0),
				Vector2(577.0 + swr * 0.7, yr - 4.0), Vector2(tip.x, tip.y - 10.0), Vector2(143.0 + swl * 0.7, yl - 4.0)])
			ci.draw_colored_polygon(inner2, night_hi)
			_ankh_dot_fade(ci, Rect2(146.0, 318.0, 48.0, 18.0), gold, 6.0, 0.3, 1.8, 0.30)
			_ankh_dot_fade(ci, Rect2(526.0, 318.0, 48.0, 18.0), gold, 6.0, 0.3, 1.8, 0.30)
			var edge2 := body2.duplicate()
			edge2.append(body2[0])
			ci.draw_polyline(edge2, gold_dk, 5.4, true)
			ci.draw_polyline(edge2, gold, 3.0, true)
			var inner_ln2 := inner2.duplicate()
			inner_ln2.append(inner2[0])
			ci.draw_polyline(inner_ln2, Color(gold_hi.r, gold_hi.g, gold_hi.b, 0.55), 1.2, true)
			if spells.ankh_pick >= 0 and spells.ankh_pick < spells.ankh_choices.size():
				var rec2: Dictionary = spells.ankh_choices[spells.ankh_pick]
				var sp2 := String(rec2.get("sp", ""))
				# chosen plaque swings in on its thread from the left of the rod, then keeps a light sway
				var t_pl := maxf(0.0, ta - 0.18)
				var e_pl := _ankh_spring(clampf(t_pl / 0.46, 0.0, 1.0), 6.5, 10.0) if t_pl > 0.0 else 0.0
				var pivot2 := Vector2(206.0 + sin(time * 1.4 + 0.5) * 0.8, top_y2 + 3.0)
				var th2 := 0.34 * exp(-2.3 * t_pl) * sin(9.2 * t_pl) + 0.07 * sin(time * 2.45 + 0.7) + 0.025 * sin(time * 4.1)
				var len2 := maxf(4.0, 35.0 * clampf(e_pl, 0.0, 1.1)) if e_pl > 0.0 else 0.0
				var pc_rot := pivot2 + Vector2(sin(th2) * len2, cos(th2) * len2)
				var top_pl := pivot2 + Vector2(sin(th2) * maxf(0.0, len2 - 33.0), cos(th2) * maxf(0.0, len2 - 33.0))
				var pl_s := maxf(0.08, 0.25 + 0.75 * e_pl) if e_pl > 0.0 else 0.0
				var ppulse := 0.5 + 0.5 * sin(time * 4.6)
				if e_pl > 0.0:
					ci.draw_circle(pc_rot + Vector2(0.0, 30.0), 32.0 + 4.5 * ppulse, Color(0.95, 0.78, 0.36, 0.15 + 0.12 * ppulse))
					ci.draw_line(pivot2, top_pl, ink, 4.6, true)
					ci.draw_line(pivot2, top_pl, gold, 2.4, true)
					for lk in 3:
						var lp2 := pivot2.lerp(top_pl, 0.22 + 0.28 * float(lk))
						ci.draw_circle(lp2, 2.8, ink)
						ci.draw_circle(lp2, 1.9, gold_hi)
					if sp2 != "":
						_ankh_hud2_sp_aura(ci, pc_rot + Vector2(0.0, 1.0), 39.0 * pl_s, 0.6)
					ci.draw_set_transform_matrix(_ankh_xf_about(cloth_xf, pc_rot, th2, Vector2(pl_s, pl_s)))
					_ankh_hud2_plaque(ci, pc_rot, 72.0, int(rec2.get("t", 0)), sp2, 0.0, boil, 0.0)
					ci.draw_set_transform_matrix(cloth_xf)
					if sp2 != "":
						_ankh_hud2_sp_ring(ci, pc_rot + Vector2(0.0, 1.0), 39.0 * pl_s, 0.6)
				var lines := _ankh_wrap_lines(fnt, tr("SPELL_ANKH_PLACE"), 250.0, 22)
				for li in lines.size():
					var t_ln := clampf((ta - 0.20 - float(li) * 0.1) / 0.32, 0.0, 1.0)
					if t_ln <= 0.0:
						continue
					var e_ln := _ankh_ease_out(t_ln)
					ci.draw_string(fnt, Vector2(268.0 + (1.0 - e_ln) * 20.0, 284.0 + float(li) * 28.0), String(lines[li]),
						HORIZONTAL_ALIGNMENT_LEFT, 252.0, 22, _ankh_a(cream, t_ln))
				# triple gold chevrons: pulse travels downward, bobbing in sequence
				var t_ch := clampf((ta - 0.24) / 0.32, 0.0, 1.0)
				if t_ch > 0.0:
					var e_ch := _ankh_ease_out(t_ch)
					var ax := 548.0
					for k in 3:
						var cy := 267.0 + float(k) * 17.0 + sin(time * 4.4 - float(k) * 0.95) * 2.4 + (1.0 - e_ch) * 14.0
						var ca := (0.32 + 0.68 * (0.5 + 0.5 * sin(time * 5.4 - float(k) * 1.2))) * e_ch
						var pts := PackedVector2Array([Vector2(ax - 15.0, cy + 7.0), Vector2(ax, cy + 22.0), Vector2(ax + 15.0, cy + 7.0)])
						ci.draw_polyline(pts, _ankh_a(ink, ca), 7.2, true)
						ci.draw_polyline(pts, _ankh_a(gold, ca), 3.8, true)
						ci.draw_polyline(PackedVector2Array([Vector2(ax - 9.0, cy + 9.5), Vector2(ax, cy + 19.5), Vector2(ax + 9.0, cy + 9.5)]),
							Color(gold_hi.r, gold_hi.g, gold_hi.b, 0.55 * ca), 1.4, true)
		_ankh_hud2_rod(ci, bxf, top_y2, half, clampf(e_rod, 0.15, 1.15), clampf((ta - 0.06) / 0.52, 0.0, 1.0) if ta > 0.06 else 0.0, boil)
		ci.draw_set_transform_matrix(base)


## Anubis spell 3 picker / target hint: lives INSIDE the board, on the top threshold ("limiar final"), carved
## into the top of the well (no floating white panel over the play field, no full-screen dimming).
func _draw_ankh_overlay(ci: Control) -> void:
	var phase: String = spells.ankh_phase
	if phase == "":
		return
	if phase == "scaly":
		# Sobek spell 3: the words and the time left on a dark plate at the top of the well (provisional: his look comes later)
		var plate := Rect2(BOARD_POS.x + 8.0, BOARD_POS.y + 12.0, float(Board.COLS) * Board.CELL - 16.0, 84.0)
		ci.draw_rect(plate, Color("1c120c", 0.9))
		ci.draw_rect(plate, Color("fbe9d2"), false, 3.0)
		ci.draw_string(Ui.font("head"), plate.position + Vector2(8.0, 42.0), tr("SPELL_SCALY_PICK"),
			HORIZONTAL_ALIGNMENT_CENTER, plate.size.x - 16.0, 26, Color("fbe9d2"))
		var sfrac: float = clampf(spells.ankh_choose_left / maxf(0.1, spells.scaly_pick_time()), 0.0, 1.0)
		var sbar := Rect2(plate.position + Vector2(24.0, 58.0), Vector2(plate.size.x - 48.0, 10.0))
		ci.draw_rect(sbar.grow(2.0), Color("5a4438"))
		ci.draw_rect(Rect2(sbar.position, Vector2(sbar.size.x * sfrac, sbar.size.y)),
			Color("d9452f") if sfrac < 0.34 else Color("c8902e").lerp(Color("ffd678"), sfrac))
		return
	var boil := int(time / maxf(0.05, Engine.time_scale) * 8.0) % 3
	if ankh_hud_style >= 1 and ankh_hud_style <= 2:
		# selection HUD (creator, 2026-12-20): 2 = Estandarte de Faiência (approved, default) | 1 = Papiro do Escriba
		if ankh_hud_style == 1:
			_draw_ankh_hud_1(ci, phase, boil)
		else:
			_draw_ankh_hud_2(ci, phase, boil)
		return
	var bx := BOARD_POS.x + 12.0
	var bw := float(Board.COLS) * Board.CELL - 24.0
	if phase == "choose":
		var n: int = spells.ankh_choices.size()
		ankh_rects = _ankh_chip_rects(n)
		var panel := Rect2(bx, BOARD_POS.y + 34.0, bw, 136.0)
		# carved sepia inset at the top of the well (part of the board, not a HUD panel)
		ci.draw_rect(panel.grow(3.0), Color(0.05, 0.03, 0.03, 0.72))
		ci.draw_rect(panel, Color(0.11, 0.075, 0.06, 0.88))
		ci.draw_rect(panel.grow(-3.0), Color(0.62, 0.47, 0.28, 0.9), false, 2.0)
		ci.draw_string(Ui.font("head"), Vector2(panel.position.x, panel.position.y + 29.0), tr("SPELL_ANKH_PICK"),
			HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 23, Color("fbe9d2"))
		var total := float(Data.spell_def("ankh_return").get("choose_time", 3.0))
		var frac := clampf(spells.ankh_choose_left / maxf(0.1, total), 0.0, 1.0)
		var bar := Rect2(panel.position.x + 34.0, panel.position.y + 36.0, panel.size.x - 68.0, 7.0)
		ci.draw_rect(bar.grow(2.0), Color("1c120c"))
		ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)),
			Color("d9452f") if frac < 0.34 else Color("c8902e").lerp(Color("ffd678"), frac))
		for i in n:
			var r: Rect2 = ankh_rects[i]
			var rec: Dictionary = spells.ankh_choices[i]
			var t := int(rec.get("t", 0))
			var sp := String(rec.get("sp", ""))
			var col: Color = _sym_color(t)
			ci.draw_rect(r.grow(4.0), Color(0.06, 0.035, 0.03, 0.9))
			ci.draw_rect(r, col.darkened(0.18))
			ci.draw_rect(r.grow(-5.0), col.lightened(0.08))
			ci.draw_rect(r.grow(-5.0), Color(0.08, 0.05, 0.04, 0.8), false, 2.0)
			_draw_hudb_glyph(ci, r.get_center(), t, r.size.x * 0.62, Color("fbe9d2"), boil)
			if sp != "":
				ci.draw_arc(r.get_center(), r.size.x * 0.43, 0.0, TAU, 28, Color("f2b84a"), 3.5, true)
				ci.draw_circle(r.position + Vector2(r.size.x - 11.0, 11.0), 6.5, Color("f2b84a"))
	elif phase == "place":
		ankh_rects.clear()
		var panel2 := Rect2(bx, BOARD_POS.y + 48.0, bw, 92.0)
		ci.draw_rect(panel2.grow(3.0), Color(0.05, 0.03, 0.03, 0.72))
		ci.draw_rect(panel2, Color(0.11, 0.075, 0.06, 0.88))
		ci.draw_rect(panel2.grow(-3.0), Color(0.62, 0.47, 0.28, 0.9), false, 2.0)
		if spells.ankh_pick >= 0 and spells.ankh_pick < spells.ankh_choices.size():
			var rec2: Dictionary = spells.ankh_choices[spells.ankh_pick]
			var t2 := int(rec2.get("t", 0))
			var cc := Vector2(panel2.position.x + 58.0, panel2.position.y + panel2.size.y * 0.5)
			var tr := Rect2(cc - Vector2(26.0, 26.0), Vector2(52.0, 52.0))
			ci.draw_rect(tr.grow(4.0), Color(0.06, 0.035, 0.03, 0.9))
			ci.draw_rect(tr, _sym_color(t2).darkened(0.18))
			ci.draw_rect(tr.grow(-4.0), _sym_color(t2).lightened(0.08))
			_draw_hudb_glyph(ci, cc, t2, 32.0, Color("fbe9d2"), boil)
		var tx := panel2.position.x + 104.0
		var tw := panel2.size.x - 120.0
		ci.draw_string(Ui.font("head"), Vector2(tx, panel2.position.y + 53.0), tr("SPELL_ANKH_PLACE"),
			HORIZONTAL_ALIGNMENT_CENTER, tw, 22, Color("fbe9d2"))


## Anubis spell 2: the default is the creator's approved visual, Option 7 "Talismã em Linhas" (Option B 3D
## Pilares Enfaixados + Option C refined hanging linen strips with blue-fire seals). 0 keeps the old discreet 2D
## strip placeholder (reference only); 1..3 are the standalone 3D wrap prototypes; 4..7 are Option B + time seals
## (--wrap-fx=N overrides for reference).
func _draw_wrap_top(ci: Control) -> void:
	if not spells.is_wrap_active():
		return
	if wrap_fx_style >= 1 and wrap_fx_style <= 3:
		# 3D prototypes (Blender GLB) draw the bandages in the world; this HUD overlay carries only the beads
		var left3 := spells.wrap_left
		var total3 := spells.wrap_total
		var fade3 := clampf(left3 / 0.3, 0.0, 1.0) * clampf((total3 - left3) / 0.25, 0.0, 1.0)
		_draw_wrap_beads(ci, 360.0, float(WRAP_FX_BEAD_Y.get(wrap_fx_style, 380.0)), left3, total3, fade3, 15.0)
		return
	if wrap_fx_style >= 4 and wrap_fx_style <= 7:
		# Option B (3D Pilares Enfaixados) + time seals burning with blue fire (overlay projected on the bands)
		_draw_wrap_seals(ci, wrap_fx_style - 3)
		return
	var left := spells.wrap_left
	var appear := clampf((spells.wrap_total - left) / 0.2, 0.0, 1.0)
	var fade := clampf(left / 0.35, 0.0, 1.0) * (0.35 + 0.65 * appear)
	var x0 := BOARD_POS.x - 4.0
	var x1 := BOARD_POS.x + float(Board.COLS) * Board.CELL + 4.0
	var y0 := BOARD_POS.y - 9.0
	var seam := PackedVector2Array()
	for i in 21:
		var u := float(i) / 20.0
		seam.append(Vector2(lerpf(x0, x1, u), y0 + 4.5 + sin(u * 16.0 + time * 2.4) * 0.8))
	for i in 21:
		var u2 := 1.0 - float(i) / 20.0
		seam.append(Vector2(lerpf(x0, x1, u2), y0 + 11.5 + sin(u2 * 13.0 - time * 2.0) * 0.8))
	ci.draw_colored_polygon(seam, Color(0.89, 0.80, 0.62, 0.95 * fade))
	ci.draw_line(Vector2(x0, y0 + 4.6), Vector2(x1, y0 + 4.6), Color(0.23, 0.11, 0.09, 0.68 * fade), 1.8, true)
	for i in 24:
		var fx := lerpf(x0 + 10.0, x1 - 10.0, float(i) / 23.0)
		ci.draw_line(Vector2(fx - 3.5, y0 + 5.6), Vector2(fx + 3.0, y0 + 10.8), Color(0.42, 0.30, 0.18, 0.5 * fade), 1.5, true)
	for kx in [x0 + 8.0, x1 - 8.0]:
		ci.draw_circle(Vector2(kx, y0 + 8.0), 5.5, Color(0.86, 0.76, 0.56, fade))
		ci.draw_arc(Vector2(kx, y0 + 8.0), 5.5, 0.0, TAU, 16, Color(0.23, 0.11, 0.09, 0.7 * fade), 1.6, true)
	var secs := int(ceil(left))
	var maxs := int(round(maxf(1.0, spells.wrap_total)))
	for i in maxs:
		var bx := x1 - 14.0 - float(maxs - 1 - i) * 11.0
		var on: bool = i < secs
		ci.draw_circle(Vector2(bx, y0 + 20.0), 3.4, Color(0.86, 0.27, 0.16, 0.95 * fade) if on else Color(0.23, 0.11, 0.09, 0.42 * fade))


# =====================================================================================================
# Anubis spell 2 - wrap visuals: 3D mummy-bandage prototypes built in Blender (tools/art/linen_wrap_blender.py)
#   default = 7 (creator's pick "Talismã em Linhas": Option B GLB linen_wrap_2.glb + Option C refined seals);
#   --wrap-fx=0 keeps the old discreet 2D strip; --wrap-fx=1|2|3 load assets/art/well/linen_wrap_N.glb
#   at the top of the well (real cloth strips: lit rolled edge, weave, stains, ink contour, frayed tails).
#   Animated here: bands wrap in from the left (scale.x), the roll drops in, tails sway and unfurl.
# =====================================================================================================

const LINEN_WRAP_SHADER = preload("res://scripts/fx/linen_wrap.gdshader")
const LINEN_WRAP_TEX = preload("res://assets/art/vfx/linen_wrap_strip.png")
const WRAP_GOLD := Color("f2b84a")
const WRAP_RED := Color("d9452f")
const WRAP_FX_Z := 0.62
const WRAP_FX_ORDER := {
	1: ["band_top_01", "band_top_02", "band_top_03", "band_top_04", "band_top_05", "band_top_06", "band_top_07",
		"band_lock", "knot_a", "knot_b", "tail_l", "tail_r"],
	2: ["band_pl_01", "band_pr_01", "band_pl_02", "band_pr_02", "band_pl_03", "band_pr_03", "band_pl_04", "band_pr_04",
		"band_pl_05", "band_pr_05", "band_pl_06", "band_pr_06", "band_pl_07", "band_pr_07",
		"band_h2", "band_h1", "band_d", "knot_l", "knot_r", "tail_pl", "tail_pr"],
	3: ["roll", "band_a", "band_b", "cinch_a", "cinch_b", "tail_roll", "tail_knot"],
}
const WRAP_FX_BEAD_Y := {1: 378.0, 2: 372.0, 3: 386.0}


## Wandering Mummy visual (creator, 2026-12-20): --mummy-fx=0|1|2|3; default 3 "Marcha do Guardião" (chosen option
## C: dark own-colour linen, 4 ritual pulses, stomp walk in the match stop). 0 = base v3 reference, 1 Casulo do Duat,
## 2 Vórtice de Linho remain behind the flag. The prototypes change the 1.5 s bandaging on the tile itself (shader
## wrap_anim > 1) and the walking mummy pose; no particles/overlays on the tile (tile-effects rule). Walking
## mummies stay perfectly still until the player's match opens the rise stop (board.rise_pause > 0).
func _parse_mummy_fx_style() -> int:
	for a in Cli.user_args():
		if a.begins_with("--mummy-fx="):
			return clampi(int(a.trim_prefix("--mummy-fx=")), 0, 3)
	return 3


func _parse_wrap_fx_style() -> int:
	for a in Cli.user_args():
		if a.begins_with("--wrap-fx="):
			return clampi(int(a.trim_prefix("--wrap-fx=")), 0, 7)
	return 7   # creator's approved visual: Option 7 "Talismã em Linhas" (Option C refined)


func _wrap_state() -> Dictionary:
	var left := spells.wrap_left
	var total := maxf(0.1, spells.wrap_total)
	var enter := clampf((total - left) / 0.55, 0.0, 1.0)
	return {"left": left, "total": total, "enter": enter, "fade": clampf(left / 0.22, 0.0, 1.0)}


func _ease_out_cubic(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)


func _ease_out_back(k: float, s := 1.5) -> float:
	var u := clampf(k, 0.0, 1.0) - 1.0
	return 1.0 + (s + 1.0) * u * u * u + s * u * u


func _build_wrap_fx() -> void:
	if wrap_fx_style < 1 or wrap_fx_style > 7 or wrap_fx_loaded:
		return
	wrap_fx_loaded = true
	# 1..3 = the three 3D wrap options; 4..7 = Option B (Pilares Enfaixados) + blue-fire time seals:
	# 4 Selos na Faixa, 5 Selo Mestre, 6 Talisma Pendurado (1 tira), 7 Talisma em linhas (1/2/3 tiras de 5)
	var base_style := wrap_fx_style if wrap_fx_style <= 3 else 2
	var path := "res://assets/art/well/linen_wrap_%d.glb" % base_style
	if not ResourceLoader.exists(path):
		return
	var ps: PackedScene = load(path)
	if ps == null:
		return
	var src := ps.instantiate()
	wrap_fx_root = Node3D.new()
	wrap_fx_root.name = "LinenWrapFx3D"
	wrap_fx_root.position = Vector3(0.0, 0.0, WRAP_FX_Z)
	wrap_fx_root.visible = false
	world.add_child(wrap_fx_root)
	wrap_fx_root.add_child(src)
	wrap_fx_mat = ShaderMaterial.new()
	wrap_fx_mat.shader = LINEN_WRAP_SHADER
	wrap_fx_mat.set_shader_parameter("cloth_tex", LINEN_WRAP_TEX)
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE_SHADER
	outline.set_shader_parameter("width", 0.011)
	wrap_fx_mat.next_pass = outline
	var order: Array = WRAP_FX_ORDER.get(base_style, [])
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var node := mi as MeshInstance3D
		var nm := String(node.name)
		var idx := order.find(nm)
		if idx < 0:
			for oi in order.size():
				if nm.begins_with(String(order[oi])):
					idx = oi
					break
		node.material_override = wrap_fx_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var role := "band"
		if nm.begins_with("tail"):
			role = "tail"
		elif nm.begins_with("roll"):
			role = "roll"
		elif nm.begins_with("knot") or nm.begins_with("cinch"):
			role = "knot"
		var d := clampf(0.05 * float(maxi(0, idx)), 0.0, 0.86) if idx >= 0 else 0.5
		if role == "knot":
			d = clampf(d + 0.06, 0.0, 0.9)
		wrap_fx_items.append({
			"node": node, "role": role, "delay": d, "phase": float(wrap_fx_items.size()) * 1.37,
			"pos": node.position, "rot": node.rotation, "scale": node.scale,
		})
	wrap_fx_root.visible = false


func _update_wrap_fx() -> void:
	if wrap_fx_root == null or not wrap_fx_loaded:
		return
	if spells == null or not spells.is_wrap_active():
		if wrap_fx_root.visible:
			wrap_fx_root.visible = false
		if wrap_fx_mat != null:
			wrap_fx_mat.set_shader_parameter("pulse", 0.0)
		return
	if not wrap_fx_root.visible:
		wrap_fx_root.visible = true
	var st := _wrap_state()
	var enter: float = st.enter
	var fade: float = st.fade
	var left: float = st.left
	var pulse := clampf(1.0 - left, 0.0, 1.0) if (left < 1.0 and wrap_fx_style <= 3) else 0.0
	if wrap_fx_mat != null:
		wrap_fx_mat.set_shader_parameter("pulse", pulse)
	for it in wrap_fx_items:
		var node: MeshInstance3D = it.node
		var role: String = it.role
		var d: float = it.delay
		var phase: float = it.phase
		var pos: Vector3 = it.pos
		var rot: Vector3 = it.rot
		var sc: Vector3 = it.scale
		if role == "tail":
			var kt := clampf((enter - d) / 0.22, 0.0, 1.0)
			var eb := _ease_out_back(kt, 1.3)
			node.scale = Vector3(sc.x * lerpf(0.7, 1.0, kt), maxf(0.02, eb) * fade, sc.z)
			node.rotation = Vector3(rot.x, rot.y, rot.z + sin(time * 2.5 + phase) * 0.085 * kt * (0.35 + 0.65 * fade) + sin(time * 5.1 + phase * 1.9) * 0.022 * kt)
		elif role == "roll":
			var kr := clampf(enter / 0.34, 0.0, 1.0)
			var er := _ease_out_back(kr, 2.1)
			var scf := clampf(er, 0.05, 1.0) * fade
			node.position = Vector3(pos.x, pos.y + (1.0 - clampf(er, 0.0, 1.3)) * 0.95, pos.z)
			node.scale = Vector3(sc.x * scf, sc.y * scf, sc.z * scf)
			node.rotation = Vector3(rot.x, rot.y, rot.z + sin(time * 2.0 + phase) * 0.028 * kr)
		else:
			var k := clampf((enter - d) / 0.22, 0.0, 1.0)
			var e := _ease_out_cubic(k)
			var f := e * fade
			node.scale = Vector3(sc.x * maxf(0.03, f), sc.y * (1.0 + 0.07 * sin(k * PI)) * lerpf(0.6, 1.0, fade), sc.z)
			if role == "knot":
				var kp := 1.0 + 0.05 * pulse * (0.5 + 0.5 * sin(time * 13.0 + phase))
				node.scale = Vector3(node.scale.x * kp, node.scale.y * kp, sc.z)


func _draw_wrap_beads(ci: Control, cx: float, y: float, left: float, total: float, fade: float, spacing := 14.0) -> void:
	var maxs := int(round(maxf(1.0, total)))
	var secs := int(ceil(left))
	var pulse := 0.5 + 0.5 * sin(time * 12.0) if left < 1.0 else 0.0
	for i in maxs:
		var bx := cx - float(maxs - 1) * spacing * 0.5 + float(i) * spacing
		var on: bool = i < secs
		if on:
			var col: Color = WRAP_RED.lerp(WRAP_GOLD, 0.35) if left < 1.0 else WRAP_GOLD
			var r := 4.6 + (1.2 * pulse if left < 1.0 else 0.0)
			ci.draw_circle(Vector2(bx, y + 1.3), r + 1.7, Color(0.12, 0.06, 0.04, 0.75 * fade))
			ci.draw_circle(Vector2(bx, y), r, Color(col, fade))
			ci.draw_circle(Vector2(bx - 1.2, y - 1.4), r * 0.36, Color(1.0, 0.96, 0.82, 0.85 * fade))
		else:
			ci.draw_circle(Vector2(bx, y), 3.3, Color(0.23, 0.11, 0.09, 0.42 * fade))


# =====================================================================================================
# Anubis spell 2 — TIME SEALS (creator, 2026-12-19): Option B (Pilares Enfaixados) + stamped linen seals burning
# with BLUE FIRE to show how much wrap time is left. Three options, chosen with --wrap-fx=4|5|6:
#   4 = "Selos na Faixa"     one seal per second laid on the lower band; each leftover second burns blue
#   5 = "Selo Mestre"        one big master seal with a blue fire wreath + clock ring of burning pips
#   6 = "Talismã Pendurado"  a hanging seal strip that burns up from the bottom, one seal per second
# The bands are still the 3D GLB of Option B (assets/art/well/linen_wrap_2.glb); the seals + blue fire are drawn
# on the HUD overlay, projected onto the exact world positions of the bands (so they ride the 3D cloth).
# =====================================================================================================

const SEAL_INK := Color("3a2417")
const SEAL_PAPER := Color("f4e9d0")
const SEAL_CHAR := Color("33241d")
const WRAP_B_Z := 0.62
# Option B band control points as exported from Blender (x right, y = depth towards camera in Blender, z = up)
const WRAP_B_H1 := [Vector3(-0.36, -0.40, -0.10), Vector3(1.30, -0.22, -0.26), Vector3(3.00, -0.14, -0.32), Vector3(4.70, -0.22, -0.26), Vector3(6.36, -0.40, -0.08)]
const WRAP_B_H2 := [Vector3(-0.36, -0.26, -0.58), Vector3(1.20, -0.16, -0.74), Vector3(3.00, -0.10, -0.82), Vector3(4.80, -0.16, -0.76), Vector3(6.36, -0.26, -0.56)]


## Catmull-Rom through the band control points (identical to the Blender builder's `catmull`).
func _wrap_b_catmull(ctrl: Array, per: int) -> Array:
	var pts: Array = []
	var n := ctrl.size()
	for i in range(n - 1):
		var p0: Vector3 = ctrl[maxi(i - 1, 0)]
		var p1: Vector3 = ctrl[i]
		var p2: Vector3 = ctrl[i + 1]
		var p3: Vector3 = ctrl[mini(i + 2, n - 1)]
		for k in per:
			var t := float(k) / float(per)
			var t2 := t * t
			var t3 := t2 * t
			pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	pts.append(ctrl[n - 1])
	return pts


## Point of a band dense path (monotonic in x) at world x.
func _wrap_b_at_x(path: Array, x: float) -> Vector3:
	var n := path.size()
	for i in range(n - 1):
		var a: Vector3 = path[i]
		var b: Vector3 = path[i + 1]
		if x >= a.x and x <= b.x:
			var u := clampf((x - a.x) / maxf(0.0001, b.x - a.x), 0.0, 1.0)
			return a.lerp(b, u)
	return path[0]


## Blender-export coords (x, depth, up) -> logical screen pixel on the game camera (root of the GLB at z = 0.62).
func _wrap_b_screen(bp: Vector3) -> Vector2:
	var vis := get_viewport().get_visible_rect().size
	var wz := WRAP_B_Z - bp.y
	var d := 30.4 - wz
	var px := 80.0 * 30.0 / d
	var cym := -((vis.y * 0.5) - BOARD_POS.y - layout_y) / 80.0
	var cy := -1.6 + (cym + 1.6) * d / 30.0
	return Vector2(vis.x * 0.5 + (bp.x - 3.0) * px, vis.y * 0.5 - (bp.z - cy) * px - layout_y)


func _seal_disc_pts(c: Vector2, r: float, seed_v: float, n := 22) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		var rr := r * (1.0 + 0.045 * sin(a * 3.0 + seed_v * 2.1) + 0.03 * sin(a * 5.0 + seed_v * 3.7))
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts


## Blue fire: 4 nested teardrop layers (deep blue rim -> azure -> cyan -> white-cyan core), glow bed and sparks.
func _draw_blue_flame(ci: Control, base: Vector2, h: float, w: float, phase: float, heat: float, alpha: float, lean := 0.0) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.01 or h <= 1.5 or w <= 1.0:
		return
	var t := time
	ci.draw_circle(base + Vector2(lean * w * 0.4, -h * 0.42), h * 0.62, Color(0.10, 0.30, 1.0, 0.10 * a * heat))
	ci.draw_circle(base + Vector2(lean * w * 0.2, -h * 0.28), h * 0.40, Color(0.20, 0.52, 1.0, 0.11 * a * heat))
	var layers := [
		[1.0, 1.0, Color(0.08, 0.26, 0.96, 0.94)],
		[0.80, 0.76, Color(0.18, 0.52, 1.0, 0.96)],
		[0.58, 0.52, Color(0.44, 0.82, 1.0, 0.97)],
		[0.35, 0.30, Color(0.92, 0.98, 1.0, 0.98)],
	]
	for li in layers.size():
		var sc: float = layers[li][0]
		var wsc: float = layers[li][1]
		var col: Color = layers[li][2]
		col.a *= a
		var hh := h * sc * (0.9 + 0.1 * heat)
		var hw := w * wsc * (0.9 + 0.1 * heat)
		var n := 10
		var pts := PackedVector2Array()
		for i in n + 1:
			var u := float(i) / float(n)
			var env := pow(sin(PI * pow(clampf(u, 0.0, 1.0), 0.70)), 0.85)
			var ph := phase * 2.1 + float(li) * 0.5
			var wob := sin(t * 8.5 + ph + u * 5.0) * 0.22 * u + sin(t * 14.0 + ph * 1.7 + u * 8.5) * 0.10 * u * u
			pts.append(base + Vector2(-env * hw + (wob + lean * u) * hw, -u * hh))
		for i in range(n - 1, -1, -1):
			var u2 := float(i) / float(n)
			var env2 := pow(sin(PI * pow(clampf(u2, 0.0, 1.0), 0.70)), 0.85)
			var ph2 := phase * 2.1 + float(li) * 0.5 + 0.9
			var wob2 := sin(t * 8.1 + ph2 + u2 * 5.4) * 0.22 * u2 + sin(t * 13.3 + ph2 * 1.7 + u2 * 8.0) * 0.10 * u2 * u2
			pts.append(base + Vector2(env2 * hw + (wob2 + lean * u2) * hw, -u2 * hh))
		ci.draw_colored_polygon(pts, col)
	ci.draw_circle(base, maxf(1.6, w * 0.26), Color(0.80, 0.95, 1.0, 0.88 * a))
	for k in 4:
		var s := fmod(t * 0.82 + phase * 0.37 + float(k) * 0.29, 1.0)
		if s < 0.06:
			continue
		var sx := base.x + sin(float(k) * 2.1 + phase + s * 5.0) * w * 1.1 + lean * s * h * 0.9
		var sy := base.y - h * (0.30 + s * 1.30)
		var sr := (1.1 + 1.5 * (1.0 - s)) * clampf(w / 8.0, 0.65, 1.5)
		ci.draw_circle(Vector2(sx, sy), sr, Color(0.62, 0.90, 1.0, (1.0 - s) * 0.85 * a))


func _draw_blue_smoke(ci: Control, pos: Vector2, rise: float, age: float, alpha: float, phase: float) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.01 or age <= 0.0 or age >= 1.0:
		return
	for k in 4:
		var s := clampf(age * 1.15 - float(k) * 0.12, 0.0, 1.0)
		if s <= 0.0:
			continue
		var p := pos + Vector2(sin(phase + float(k) * 1.9 + s * 4.0) * 5.0 * s, -rise * s - float(k) * 2.0)
		var r := (2.4 + 4.2 * s) * (0.7 + 0.3 * sin(float(k) * 2.2 + phase))
		var c := Color(0.62, 0.74, 0.92, 0.22 * a * (1.0 - s))
		ci.draw_circle(p, maxf(0.8, r), c)
		ci.draw_circle(p + Vector2(2.0, -1.5), maxf(0.6, r * 0.7), c)


## Stamped linen seal: wax-edge paper disc, sepia ink rings + rope ticks, the 3-loop coil emblem, and the
## burn state (charred blotches + glowing blue ember cracks) or the lit blue rim.
func _draw_linen_seal(ci: Control, c: Vector2, r: float, burn: float, lit: float, alpha: float, seed_v: float,
		emblem_sz: float, emblem_col: Color, boil: int) -> void:
	var a := clampf(alpha, 0.0, 1.0)
	if a <= 0.01 or r <= 0.6:
		return
	var b := clampf(burn, 0.0, 1.0)
	var l := clampf(lit, 0.0, 1.0)
	var paper := SEAL_PAPER.lerp(SEAL_CHAR, b * 0.90)
	var ink := SEAL_INK.lerp(Color(0.10, 0.08, 0.07), b * 0.82)
	var k := r / 12.0
	ci.draw_colored_polygon(_seal_disc_pts(c + Vector2(1.3, 2.2) * k, r * 1.03, seed_v), Color(0.07, 0.045, 0.035, 0.34 * a))
	if l > 0.02:
		ci.draw_circle(c, r * 1.38, Color(0.16, 0.42, 1.0, 0.14 * l * a))
		ci.draw_circle(c, r * 1.12, Color(0.30, 0.64, 1.0, 0.16 * l * a))
		ci.draw_arc(c, r + 1.5 * k, 0.0, TAU, 22, Color(0.50, 0.82, 1.0, 0.62 * l * a), maxf(1.6, 1.8 * k), true)
	ci.draw_colored_polygon(_seal_disc_pts(c, r, seed_v), Color(paper, a))
	ci.draw_arc(c, r * 0.56, 0.0, TAU, 18, Color(paper.darkened(0.18), 0.35 * a), maxf(1.0, r * 0.22), true)
	ci.draw_arc(c, r * 0.80, 0.0, TAU, 22, Color(ink, 0.92 * a), maxf(1.2, r * 0.11), true)
	ci.draw_arc(c, r * 0.945, 0.0, TAU, 22, Color(ink, 0.96 * a), maxf(1.4, r * 0.13), true)
	for j in 12:
		var ang := TAU * float(j) / 12.0 + seed_v * 0.7
		ci.draw_line(c + Vector2(cos(ang), sin(ang)) * r * 0.82, c + Vector2(cos(ang), sin(ang)) * r * 0.925,
			Color(ink, 0.55 * a), maxf(1.0, r * 0.085), true)
	if emblem_sz >= 7.0 and b < 0.82 and a > 0.85:
		_draw_spell_emblem(ci, c, "linen_wrap", emblem_sz, Color(emblem_col, 0.96), boil)
	if b > 0.03:
		for j in 6:
			var ja := seed_v * 1.9 + float(j) * 1.37
			var jr := r * (0.30 + 0.42 * absf(sin(seed_v + float(j) * 2.3)))
			var jc := c + Vector2(cos(ja), sin(ja)) * jr * b
			ci.draw_circle(jc, r * (0.20 + 0.18 * absf(sin(float(j) * 1.7 + seed_v))), Color(SEAL_CHAR, 0.50 * b * a))
		ci.draw_arc(c, r * 0.965, 0.0, TAU, 22, Color(0.60, 0.54, 0.47, 0.40 * b * a), maxf(1.2, r * 0.10), true)
		ci.draw_arc(c, r * 0.97, 0.0, TAU, 22, Color(0.05, 0.04, 0.035, 0.55 * b * a), maxf(1.6, r * 0.16), true)
		if b < 0.96:
			var fl := 0.55 + 0.45 * sin(time * 17.0 + seed_v * 3.1)
			for j in 3:
				var ea := seed_v * 2.3 + float(j) * 2.1 + 0.5
				var p0 := c + Vector2(cos(ea), sin(ea)) * r * 0.78
				var p1 := c + Vector2(cos(ea + 0.55), sin(ea + 0.55)) * r * 0.46
				var p2 := c + Vector2(cos(ea - 0.25), sin(ea - 0.25)) * r * 0.20
				var emc := Color(0.55, 0.86, 1.0, (0.78 - 0.56 * b) * fl * a)
				ci.draw_line(p0, p1, emc, maxf(1.3, r * 0.13), true)
				ci.draw_line(p1, p2, emc, maxf(1.0, r * 0.10), true)


func _draw_wrap_seals(ci: Control, variant: int) -> void:
	if spells == null or not spells.is_wrap_active():
		return
	var left := spells.wrap_left
	var total := maxf(0.1, spells.wrap_total)
	var elapsed := total - left
	var fade := clampf(left / 0.22, 0.0, 1.0)
	if variant == 1:
		_draw_wrap_seals_1(ci, left, total, elapsed, fade)
	elif variant == 2:
		_draw_wrap_seals_2(ci, left, total, elapsed, fade)
	elif variant == 3:
		_draw_wrap_seals_3(ci, left, total, elapsed, fade)
	else:
		_draw_wrap_seals_4(ci, left, total, elapsed, fade)


## Option 4 - "Selos na Faixa": one stamped seal per second along the lower band (H2); every seal of a second that
## is still left burns with blue fire. The active seal's flame shrinks through its second; expired seals char, smoke.
func _draw_wrap_seals_1(ci: Control, left: float, total: float, elapsed: float, fade: float) -> void:
	var maxs := int(round(maxf(1.0, total)))
	var secs := clampi(int(ceil(left)), 0, maxs)
	var frac := clampf(left - float(maxi(0, secs - 1)), 0.0, 1.0) if secs > 0 else 0.0
	var path := _wrap_b_catmull(WRAP_B_H2, 4)
	var spacing_x := minf(0.60, 4.2 / float(maxi(1, maxs - 1)))
	var x0 := 3.0 - spacing_x * float(maxs - 1) * 0.5
	for i in maxs:
		var enter := clampf((elapsed - 0.26 - 0.024 * float(i)) / 0.15, 0.0, 1.0)
		if enter <= 0.0:
			continue
		var c := _wrap_b_screen(_wrap_b_at_x(path, x0 + spacing_x * float(i)))
		var sc := _ease_out_back(enter, 2.2) * fade
		if sc <= 0.04:
			continue
		var r := minf(15.0, spacing_x * 80.0 * 0.44) * clampf(sc, 0.06, 1.25)
		var lit := i >= maxs - secs
		var active := secs > 0 and i == maxs - secs
		var burn := 0.0 if lit else 1.0
		var seed_v := 1.3 + float(i) * 1.71
		if lit:
			var hgt := 18.0 + 1.15 * r
			var wdt := maxf(7.5, r * 0.66)
			if active:
				hgt = 12.0 + (18.0 + 1.30 * r) * (0.40 + 0.60 * frac)
				if left < 1.0:
					hgt *= 1.0 + 0.40 * (1.0 - left)
				wdt *= 1.0 + 0.15 * (1.0 - left)
			_draw_blue_flame(ci, c + Vector2(0.0, -r * 0.45), hgt * clampf(sc, 0.4, 1.0), wdt, 0.6 + float(i) * 0.61, 1.0 if active else 0.80, fade)
		elif i == maxs - secs - 1 and frac > 0.50:
			_draw_blue_smoke(ci, c + Vector2(0.0, -r * 0.3), 22.0, clampf((frac - 0.50) / 0.50, 0.0, 1.0), fade, 0.9 + float(i) * 1.3)
		var ecol := SEAL_INK.lerp(Color(0.72, 0.93, 1.0), 0.88 if lit else 0.0)
		_draw_linen_seal(ci, c, r, burn, 1.0 if lit else 0.0, 1.0, seed_v, r * 1.18, ecol, int(time * 9.0 + float(i) * 1.3) % 3)


## Option 5 - "Selo Mestre": one big central seal wreathed in blue fire + a clock ring of flame pips (one per
## second). Lit pips = seconds left; the active pip (next to go out) flares; the seal flame shrinks with time.
func _draw_wrap_seals_2(ci: Control, left: float, total: float, elapsed: float, fade: float) -> void:
	var maxs := int(round(maxf(1.0, total)))
	var secs := clampi(int(ceil(left)), 0, maxs)
	var frac := clampf(left - float(maxi(0, secs - 1)), 0.0, 1.0) if secs > 0 else 0.0
	var path := _wrap_b_catmull(WRAP_B_H2, 4)
	var bc := _wrap_b_screen(_wrap_b_at_x(path, 3.0)) + Vector2(0.0, 6.0)
	var ke := clampf((elapsed - 0.34) / 0.24, 0.0, 1.0)
	if ke <= 0.0:
		return
	var es := _ease_out_back(ke, 2.4)
	var scn := clampf(es, 0.04, 1.22) * fade
	if scn <= 0.04:
		return
	var big_r := 25.0 * clampf(scn, 0.22, 1.15)
	var energy := 0.45 + 0.55 * clampf(left / maxf(0.1, total), 0.0, 1.0)
	if left < 1.0:
		energy = minf(1.55, energy + 0.55 * (1.0 - left))
	var ign := clampf((elapsed - 0.46) / 0.20, 0.0, 1.0)
	var nfl := 7
	for k in nfl:
		var u := float(k) / float(nfl - 1)
		var a := lerpf(-PI * 0.94, -PI * 0.06, u)
		var fp := bc + Vector2(cos(a), sin(a) * 0.84) * big_r * 1.02
		var hh := (15.0 + 23.0 * energy) * (0.60 + 0.40 * sin(PI * u)) * (0.86 + 0.14 * sin(time * 9.0 + float(k) * 1.7))
		_draw_blue_flame(ci, fp + Vector2(0.0, 5.0), hh * ign * clampf(scn, 0.3, 1.1), 8.0 + 3.0 * energy, 1.3 + float(k) * 0.93, 1.0, fade * 0.95)
	ci.draw_circle(bc, big_r * 1.55, Color(0.14, 0.38, 1.0, 0.13 * fade * energy * ign))
	ci.draw_arc(bc, big_r + 3.4, 0.0, TAU, 40, Color(0.42, 0.78, 1.0, 0.58 * fade * energy), 2.2, true)
	var emb_col := SEAL_INK.lerp(Color(0.80, 0.96, 1.0), clampf(0.30 + 0.70 * energy * ign, 0.0, 1.0))
	_draw_linen_seal(ci, bc, big_r, 0.0, energy * ign, fade, 5.2, big_r * 1.28, emb_col, int(time * 10.0) % 3)
	for k in 3:
		var a3 := lerpf(PI * 0.25, PI * 0.75, float(k) / 2.0)
		var fp3 := bc + Vector2(cos(a3), sin(a3) * 0.84) * big_r * 0.98
		_draw_blue_flame(ci, fp3 + Vector2(0.0, 3.0), (9.0 + 10.0 * energy) * ign, 6.5, 4.4 + float(k) * 1.1, 0.8, fade * 0.85)
	var ring_r := 52.0
	for i in maxs:
		var kp := clampf((elapsed - 0.44 - 0.018 * float(i)) / 0.16, 0.0, 1.0)
		if kp <= 0.0:
			continue
		var a2 := -PI * 0.5 + TAU * float(i) / float(maxs)
		var ps := clampf(_ease_out_back(kp, 2.0), 0.05, 1.2) * fade
		if ps <= 0.04:
			continue
		var pp := bc + Vector2(cos(a2), sin(a2)) * ring_r * clampf(scn, 0.45, 1.0)
		var lit := i >= maxs - secs
		var active := secs > 0 and i == maxs - secs
		var pr := 5.9 * clampf(ps, 0.3, 1.1)
		if lit:
			var fh := 12.0
			if active:
				fh = 8.0 + 16.0 * frac
				if left < 1.0:
					fh *= 1.35
			_draw_blue_flame(ci, pp + Vector2(0.0, -pr * 0.25), fh, 6.0, 2.0 + float(i) * 0.71, 1.0 if active else 0.8, fade)
		elif i == maxs - secs - 1 and frac > 0.55:
			_draw_blue_smoke(ci, pp + Vector2(0.0, -pr * 0.3), 13.0, clampf((frac - 0.55) / 0.45, 0.0, 1.0), fade * 0.85, 2.4 + float(i) * 1.2)
		_draw_linen_seal(ci, pp, pr, 0.0 if lit else 1.0, 1.0 if lit else 0.0, 1.0, 2.2 + float(i) * 1.13, 0.0, SEAL_INK, 0)


## Option 6 - "Talismã Pendurado": a hanging seal strip (one seal per second) that burns up from the bottom; the
## bottom seal is the current second, engulfed in blue fire; the strip visibly shortens as each second burns away.
func _draw_wrap_seals_3(ci: Control, left: float, total: float, elapsed: float, fade: float) -> void:
	var maxs := int(round(maxf(1.0, total)))
	var secs := clampi(int(ceil(left)), 0, maxs)
	if secs <= 0:
		return
	var frac := clampf(left - float(secs - 1), 0.0, 1.0)
	var path := _wrap_b_catmull(WRAP_B_H1, 4)
	var anchor := _wrap_b_screen(_wrap_b_at_x(path, 3.0)) + Vector2(0.0, 14.0)
	var slot := minf(27.0, 280.0 / float(maxs))
	var seal_r := minf(10.6, slot * 0.40)
	var strip_hw := 22.0
	var top_pad := 10.0
	var rem_frac := 0.28 + 0.72 * frac
	var ke := clampf((elapsed - 0.36) / 0.36, 0.0, 1.0)
	var ek := _ease_out_back(ke, 1.5)
	var body_len := top_pad + float(secs - 1) * slot + slot * rem_frac
	var vis_len := (body_len + 8.0) * clampf(ek, 0.03, 1.08) * fade
	if vis_len <= 6.0:
		return
	var sway := (sin(time * 2.1) * 0.030 + sin(time * 4.9 + 0.7) * 0.012) * clampf(ek, 0.0, 1.0)
	ci.draw_set_transform(anchor, sway, Vector2.ONE)
	var draw_len := minf(vis_len, body_len + 8.0)
	var strip := PackedVector2Array()
	var nseg := 12
	for j in range(0, nseg + 1):
		var u := float(j) / float(nseg)
		var yy := lerpf(-2.0, draw_len, u)
		var edge_w := strip_hw * (1.0 + 0.035 * sin(u * 17.0 + 1.1))
		strip.append(Vector2(-edge_w + sin(time * 1.7 + u * 5.0) * 1.2 * u, yy))
	for j in range(nseg - 1, 0, -1):
		var u2 := float(j) / float(nseg)
		var yy2 := lerpf(-2.0, draw_len, u2)
		var rag := sin(float(j) * 2.7 + time * 0.6) * 3.2
		strip.append(Vector2(strip_hw * (1.0 + 0.035 * sin(u2 * 17.0 + 2.3)) + rag - sin(time * 1.7 + u2 * 5.0) * 1.2 * u2, yy2 + rag * 0.4))
	strip.append(Vector2(strip_hw, -2.0))
	var sh := PackedVector2Array()
	for p in strip:
		sh.append(p + Vector2(2.2, 2.6))
	ci.draw_colored_polygon(sh, Color(0.07, 0.045, 0.03, 0.30 * fade))
	ci.draw_colored_polygon(strip, Color(SEAL_PAPER, 0.98))
	ci.draw_line(Vector2(-strip_hw + 4.0, 1.0), Vector2(-strip_hw + 4.0, draw_len - 3.0), Color(SEAL_INK, 0.42), 1.3, true)
	ci.draw_line(Vector2(strip_hw - 4.0, 1.0), Vector2(strip_hw - 4.0, draw_len - 3.0), Color(SEAL_INK, 0.42), 1.3, true)
	ci.draw_polyline(PackedVector2Array([Vector2(-strip_hw, -2.0), Vector2(-strip_hw, draw_len), Vector2(strip_hw, draw_len), Vector2(strip_hw, -2.0)]), Color(SEAL_INK, 0.92), 2.2, true)
	if draw_len > 8.0:
		var char_h := minf(18.0, draw_len * 0.5)
		var cy0 := maxf(0.0, draw_len - char_h)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-strip_hw + 1.0, cy0), Vector2(strip_hw - 1.0, cy0), Vector2(strip_hw - 1.0, draw_len - 1.0), Vector2(-strip_hw + 1.0, draw_len - 1.0)]),
			Color(SEAL_CHAR, 0.55 * clampf(fade, 0.0, 1.0)))
	for i in maxs:
		if i >= secs:
			break
		var sy := top_pad + float(i) * slot + slot * 0.5
		if sy - seal_r > draw_len:
			continue
		var c := Vector2(0.0, sy)
		if i == secs - 1:
			if rem_frac > 0.46:
				var cb := (1.0 - frac) * 0.82
				_draw_linen_seal(ci, c, seal_r, cb, 1.0, 1.0, 3.3 + float(i) * 1.9, seal_r * 1.22, SEAL_INK.lerp(Color(0.74, 0.93, 1.0), 0.82), 1)
			var fl_h := 24.0 + 18.0 * frac
			if left < 1.0:
				fl_h = 36.0 + 24.0 * (1.0 - left)
			_draw_blue_flame(ci, Vector2(0.0, minf(sy + seal_r * 0.55, draw_len - 1.0)), fl_h, 12.5 if maxs > 8 else 12.0, 3.4, 0.95, fade)
		else:
			_draw_linen_seal(ci, c, seal_r, 0.0, 0.0, 1.0, 3.3 + float(i) * 1.9, seal_r * 1.22, SEAL_INK, 0)
	var secs_f := float(secs)
	if rem_frac < 0.62 and ek > 0.6:
		for k in 3:
			var s := fmod(time * 1.3 + float(k) * 0.37, 1.0)
			var ep := Vector2(sin(float(k) * 2.4 + time * 2.0) * strip_hw * 0.55, draw_len - 2.0 - s * 12.0)
			ci.draw_circle(ep, 1.8 * (1.0 - s * 0.5), Color(0.65, 0.92, 1.0, 0.8 * (1.0 - s) * fade))
		ci.draw_line(Vector2(-strip_hw + 3.0, draw_len - 1.5), Vector2(strip_hw - 3.0, draw_len - 1.5), Color(0.55, 0.86, 1.0, 0.75 * fade), 2.0, true)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Option 7 (creator pick, Option C refined) - "Talismã em Linhas": hanging linen seal strips, one strip per 5 s
## block: Lv.1 = 1 strip (5 seals), Lv.2 = 2 strips (5 seals each), Lv.3 = 3 strips (5 seals each). The strips burn
## one after the other: the active strip burns up from its bottom seal (blue fire) and shortens; when it is fully
## consumed, the next strip ignites (flare + taller flame). Untouched strips stand full with 5 stamped seals, so
## the remaining time is the seals left in the burning strip + 5 for every full strip still hanging to its right.
func _draw_wrap_seals_4(ci: Control, left: float, total: float, elapsed: float, fade: float) -> void:
	var maxs := int(round(maxf(1.0, total)))
	var per := 5
	var nlines := maxi(1, int(ceil(float(maxs) / float(per))))
	var secs := clampi(int(ceil(left)), 0, maxs)
	if secs <= 0:
		return
	var frac := clampf(left - float(secs - 1), 0.0, 1.0)
	var full_ahead := int((secs - 1) / per)          # untouched strips standing to the right of the active one
	var cur := nlines - 1 - full_ahead               # index of the active (burning) strip
	var in_cur := secs - per * full_ahead            # seals still remaining in the active strip (1..5)
	var path := _wrap_b_catmull(WRAP_B_H1, 4)
	var anchor := _wrap_b_screen(_wrap_b_at_x(path, 3.0)) + Vector2(0.0, 14.0)
	var slot := 25.0
	var seal_r := 9.4
	var strip_hw := 17.5
	var pitch := 43.0
	var top_pad := 9.0
	var full_len := top_pad + float(per) * slot + 8.0
	var x0 := -pitch * float(nlines - 1) * 0.5
	var strip_t := elapsed - 5.0 * float(cur)        # seconds since the active strip started burning
	var rem_frac := 0.28 + 0.72 * frac
	for si in range(cur, nlines):
		var is_cur := si == cur
		var ke := clampf((elapsed - 0.34 - 0.07 * float(si)) / 0.34, 0.0, 1.0)
		if ke <= 0.0:
			continue
		var ek := _ease_out_back(ke, 1.5)
		var body_len := full_len - 8.0
		if is_cur:
			body_len = top_pad + float(in_cur - 1) * slot + slot * rem_frac
		var vis_len := (body_len + 8.0) * clampf(ek, 0.03, 1.08) * fade
		if vis_len <= 6.0:
			continue
		var sway := (sin(time * 2.1 + float(si) * 0.9) * 0.028 + sin(time * 4.9 + 0.7 + float(si) * 1.3) * 0.011) * clampf(ek, 0.0, 1.0)
		ci.draw_set_transform(anchor + Vector2(x0 + pitch * float(si), 0.0), sway, Vector2.ONE)
		var draw_len := minf(vis_len, body_len + 8.0)
		# parchment strip (ragged, slightly wavy lower edge)
		var strip := PackedVector2Array()
		var nseg := 10
		for j in range(0, nseg + 1):
			var u := float(j) / float(nseg)
			var yy := lerpf(-2.0, draw_len, u)
			var ew := strip_hw * (1.0 + 0.035 * sin(u * 17.0 + 1.1 + float(si) * 2.0))
			strip.append(Vector2(-ew + sin(time * 1.7 + u * 5.0 + float(si)) * 1.0 * u, yy))
		for j in range(nseg - 1, 0, -1):
			var u2 := float(j) / float(nseg)
			var yy2 := lerpf(-2.0, draw_len, u2)
			var rag := sin(float(j) * 2.7 + time * 0.6 + float(si) * 1.7) * 2.6
			strip.append(Vector2(strip_hw * (1.0 + 0.035 * sin(u2 * 17.0 + 2.3 + float(si) * 2.0)) + rag - sin(time * 1.7 + u2 * 5.0 + float(si)) * 1.0 * u2, yy2 + rag * 0.4))
		strip.append(Vector2(strip_hw, -2.0))
		var sh := PackedVector2Array()
		for p in strip:
			sh.append(p + Vector2(2.0, 2.4))
		ci.draw_colored_polygon(sh, Color(0.07, 0.045, 0.03, 0.30 * fade))
		ci.draw_colored_polygon(strip, Color(SEAL_PAPER, 0.98))
		ci.draw_line(Vector2(-strip_hw + 3.4, 1.0), Vector2(-strip_hw + 3.4, draw_len - 3.0), Color(SEAL_INK, 0.42), 1.2, true)
		ci.draw_line(Vector2(strip_hw - 3.4, 1.0), Vector2(strip_hw - 3.4, draw_len - 3.0), Color(SEAL_INK, 0.42), 1.2, true)
		ci.draw_polyline(PackedVector2Array([Vector2(-strip_hw, -2.0), Vector2(-strip_hw, draw_len), Vector2(strip_hw, draw_len), Vector2(strip_hw, -2.0)]), Color(SEAL_INK, 0.92), 2.0, true)
		if is_cur and draw_len > 8.0:
			var char_h := minf(17.0, draw_len * 0.5)
			var cy0 := maxf(0.0, draw_len - char_h)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-strip_hw + 1.0, cy0), Vector2(strip_hw - 1.0, cy0), Vector2(strip_hw - 1.0, draw_len - 1.0), Vector2(-strip_hw + 1.0, draw_len - 1.0)]),
				Color(SEAL_CHAR, 0.55 * clampf(fade, 0.0, 1.0)))
		# seals: untouched strip = 5 intact stamps; active strip = in_cur seals, the bottom one burning
		var nseals := in_cur if is_cur else per
		for i in range(0, nseals):
			var sy := top_pad + float(i) * slot + slot * 0.5
			if sy - seal_r > draw_len:
				continue
			var c := Vector2(0.0, sy)
			var seed_v := 3.3 + float(i) * 1.9 + float(si) * 5.3
			if is_cur and i == in_cur - 1:
				if rem_frac > 0.46:
					var cb := (1.0 - frac) * 0.82
					_draw_linen_seal(ci, c, seal_r, cb, 1.0, 1.0, seed_v, seal_r * 1.24, SEAL_INK.lerp(Color(0.74, 0.93, 1.0), 0.82), 1)
				var ign := clampf(1.0 - strip_t / 0.55, 0.0, 1.0)
				var fl_h := (23.0 + 17.0 * frac) * (1.0 + 0.75 * ign)
				if left < 1.0:
					fl_h = 36.0 + 24.0 * (1.0 - left)
				if ign > 0.02 and frac > 0.5:
					ci.draw_circle(Vector2(0.0, sy), seal_r * (1.5 + 1.4 * ign), Color(0.35, 0.72, 1.0, 0.28 * ign * fade))
					ci.draw_arc(Vector2(0.0, sy), seal_r * (1.25 + 1.7 * (1.0 - ign)), 0.0, TAU, 26, Color(0.62, 0.90, 1.0, 0.55 * ign * fade), 2.0, true)
				_draw_blue_flame(ci, Vector2(0.0, minf(sy + seal_r * 0.55, draw_len - 1.0)), fl_h, 11.0, 3.4 + float(si) * 0.8, 0.95 + 0.2 * ign, fade)
			else:
				_draw_linen_seal(ci, c, seal_r, 0.0, 0.0, 1.0, seed_v, seal_r * 1.24, SEAL_INK, 0)
		# embers + glowing burn line at the foot of the burning strip
		if is_cur and rem_frac < 0.62 and ek > 0.6:
			for k in 3:
				var s := fmod(time * 1.3 + float(k) * 0.37 + float(si) * 0.21, 1.0)
				var ep := Vector2(sin(float(k) * 2.4 + time * 2.0 + float(si)) * strip_hw * 0.55, draw_len - 2.0 - s * 11.0)
				ci.draw_circle(ep, 1.7 * (1.0 - s * 0.5), Color(0.65, 0.92, 1.0, 0.8 * (1.0 - s) * fade))
			ci.draw_line(Vector2(-strip_hw + 3.0, draw_len - 1.5), Vector2(strip_hw - 3.0, draw_len - 1.5), Color(0.55, 0.86, 1.0, 0.75 * fade), 1.8, true)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# =====================================================================================================
# Game Over & Pause
# =====================================================================================================

func _on_topped_out() -> void:
	if game_over:
		return
	_end_sequence()
	if free_retries > 0:
		free_retries -= 1
		board.revive()
		_banner(tr("REVIVE_HEART"))
		_impact(3, 0.5)
		return
	if cards.take_ankh():
		board.revive()
		_banner(tr("REVIVE_ANKH"))
		_impact(3, 0.5)
		return
	if not stage.is_empty():
		_stage_lost()
		return
	if RunRewards.can_continue(self) or cards.can_vault():
		RunRewards.offer(self)
		return
	_free_run_over()


## The free run really ends: the stack collapses, the run is paid and recorded, then the poster.
func _free_run_over() -> void:
	game_over = true
	Engine.time_scale = 1.0
	_end_aim_ui()
	spells.cancel_ankh()
	_update_ankh_overlay()
	board.running = false
	_portrait_trigger_emotion("defeat", 0.0, true)
	Save.clear_run()
	_impact(5, 0.9)
	_sfx("gameover", 1.0, 0.0)
	collapse = true
	for uid in pieces:
		var P = pieces[uid]
		P.vel = Vector3(randf_range(-2.5, 2.5), randf_range(1.0, 5.0), randf_range(1.0, 4.0))
		P.spin = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	_summary_pending = true
	_finalize_run()
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(_show_results)


func _finalize_run() -> void:
	if finalized:
		return
	finalized = true
	_clear_boss_notice()
	boss_next = ""
	if not probe_lock:
		Save.clear_run(String(stage.get("id", "")) != "" and not daily)   # a run is paid once: from here it cannot be resumed
	var gold := int(floor((score / 150.0 + phase * 2) * (1.0 + float(relic_mods.coin_mult)))) + chain_gold + tile_gold
	gold = Data.ascension_gold(gold, ascension)
	# coin blocks: journey coins join the run's gold; free-run coins go to the endless-mode shop purse
	if stage.is_empty():
		shop.bank()   # what the fair did not bank yet; a run that goes on after this is not paid twice
	else:
		gold += run_coins
	run_gold = gold
	prev_best = Save.best_daily if daily else Save.best
	Save.add_gold(gold)
	if not daily:
		Save.best = maxi(Save.best, score)
	asc_opened.x = Save.ascension_unlocked
	Save.record_run(score, phase, god_id, chain_peak, board_seed, daily, _run_facts(gold))
	asc_opened.y = Save.ascension_unlocked
	Settings.set_playing(false)
	Achievements.check()


## What the profile keeps of this run besides its score (Save.record_run / record_stage). Its time is counted once, even when
## the run goes on afterwards (continue with an ad).
func _run_facts(gold: int) -> Dictionary:
	return {"asc": ascension, "dur": int(run_time), "secs": _take_time(), "gold": gold, "rid": run_id}


func _take_time() -> int:
	var n := maxi(0, int(run_time - time_logged))
	time_logged += n
	return n


## "Fase VI · Ascensão 2", or "" without Ascension.
func _ascension_line() -> String:
	if ascension <= 0:
		return ""
	return "%s · %s" % [StoneUi.sentence(tr("BANNER_PHASE") % _roman(phase)), tr("ASC_LEVEL") % ascension]


## The line of the results when this run opened a level of Ascension ("" if not).
func _ascension_opened_text() -> String:
	if asc_opened.y <= asc_opened.x:
		return ""
	return tr("ASC_OPENED" if asc_opened.y == asc_opened.x + 1 else "ASC_OPENED_MANY") % asc_opened.y


func _collapse_step(delta: float) -> void:
	for uid in pieces:
		var P = pieces[uid]
		var mi: MeshInstance3D = P.mi
		P.vel.y -= 14.0 * delta
		P.pos += P.vel * delta
		mi.position = P.pos
		mi.rotation += P.spin * delta
	for mi in next_mis:
		mi.visible = false


## Results in carved stone (option B): the big sandstone slab drops and the score rolls up on it, the three stat
## tiles flip in, then the two slab buttons thud down.
func _show_results() -> void:
	_open_results()
	# achievements earned in this run: gold ribbons right below the record line (first one + bouncing arrow
	# that opens the scrollable list of all of them); any toast still in flight is cleared from the summary
	_clear_ach_toasts()
	var shelf := not run_achievements.is_empty()
	var poster := _poster("over", {"title": tr("OVER_DEFEAT_TITLE"), "score": score, "best": prev_best,
		"best_text": tr("OVER_BEST") % StoneUi.group(prev_best), "record_text": tr("OVER_RECORD"), "shelf": shelf,
		"opened": _ascension_opened_text(),
		"stats": [[tr("OVER_STAT_CHAIN"), "×%d" % chain_peak, false, -1], [_phase_caption(), _roman(phase), false, -1],
			[tr("OVER_STAT_GOLD"), "+%s" % StoneUi.group(run_gold), true, run_gold]]})
	if shelf:
		var ach_shelf: ResultsAchievementsScript = ResultsAchievementsScript.new()
		ach_shelf.position = Vector2(56, ResultsBoard.SHELF_Y - 343.0)
		ach_shelf.size = Vector2(608, 440)
		ach_shelf.panel_at = Vector2(56, ResultsBoard.SHELF_Y - 318.0)
		results.add_child(ach_shelf)
		ach_shelf.setup(run_achievements, results)
		poster.when(poster.shelf_time(), ach_shelf._appear_now)
	if event_run != null:
		event_run.finish_poster(poster)
		return
	if RunRewards.can_double(self):
		RunRewards.over_buttons(self, poster)
		return
	_result_button(poster, tr("OVER_AGAIN"), "lapis", 40, Rect2(96, 990, 528, 124), func(): play_again.emit(god_id, daily))
	_result_button(poster, tr("OVER_MENU"), "sand", 34, Rect2(192, 1140, 336, 100), func(): back_to_menu.emit())


## Caption of the phase on the poster: "Fase", or "Ascensão 2 · Fase".
func _phase_caption() -> String:
	return tr("OVER_STAT_PHASE") if ascension <= 0 else "%s · %s" % [tr("ASC_LEVEL") % ascension, tr("OVER_STAT_PHASE")]


func _open_results() -> void:
	_close_results()
	results = Control.new()
	results.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hud.add_child(results)


## The poster of a result (scripts/ui/results_board.gd); the buttons go over it.
func _poster(kind: String, data: Dictionary) -> ResultsBoard:
	data.god = god_id
	data.title = StoneUi.sentence(data.title)
	var poster := ResultsBoard.new()
	results.add_child(poster)
	poster.setup(self, kind, data)
	return poster


func _result_button(poster: ResultsBoard, text: String, kind: String, font_size: int, r: Rect2, act: Callable) -> void:
	var b := StoneUi.button(text, kind, font_size)
	b.position = r.position
	b.size = r.size
	_fit_button(b, r.size.x - 46.0)
	b.pressed.connect(act)
	results.add_child(b)
	b.visible = false
	poster.when(0.9, func():   # after the picture, or at once when the show is skipped; all together, or one falls over another
		b.visible = true
		StoneUi.drop(b))


# =====================================================================================================
# HUD
# =====================================================================================================

func _font_label(text: String, sz: int, col: Color, kind: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Ui.font(kind))
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	hud.visible = not staged     # nothing half built is ever drawn; _build_run shows it when the run is whole
	add_child(hud)

	hud_top = Control.new()
	hud_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hud_top)
	hudb_strip = ColorRect.new()
	hudb_strip.color = Color(Nilo.NIGHT, 0.97)
	hudb_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strip_mat := ShaderMaterial.new()
	strip_mat.shader = Shader.new()
	strip_mat.shader.code = """shader_type canvas_item;
uniform float edge = 9999.0;
uniform float k = 0.0;
uniform float h = 60.0;
void fragment() {
	COLOR.a *= 1.0 - smoothstep(-2.0, 2.0, UV.x * 720.0 - edge - k * (UV.y * h - h - 115.0));
}"""
	hudb_strip.material = strip_mat
	hud_top.add_child(hudb_strip)

	# HUD B "Retrato vivo" (creator 2026-12-18: "traz essa hud também"): no bar. Crayon paper cards over the scene:
	# score card on the left, the god's own inset portrait in the middle (it carries the sun), the phase card with a
	# hatched progress bar on the right, a paper pause button, and the Apep / red mummy cards under the phase card.
	# Sizes and positions are the study's (docs/art-previews/hud-estudo-personagens-2026-12-18, buildB).
	# the old bar's night blue comes back as a halftone gradient (creator 2026-12-18): solid at the top edge, dots
	# shrinking down to nothing at the foot of the portrait, the scene showing between them. Dots on a 45 deg grid,
	# edges anti-aliased with fwidth (no hashed noise).
	hudb_band_clip = Control.new()     # clip window of the band; full rect in play, revealed by the intro options
	hudb_band_clip.position = Vector2.ZERO
	hudb_band_clip.size = Vector2(720, HUDB_BAND_H)
	hudb_band_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hudb_band_clip.clip_contents = true
	hud_top.add_child(hudb_band_clip)
	hudb_band = ColorRect.new()
	hudb_band.position = Vector2.ZERO
	hudb_band.size = Vector2(720, HUDB_BAND_H)
	hudb_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bm := ShaderMaterial.new()
	bm.shader = Shader.new()
	bm.shader.code = """shader_type canvas_item;
uniform vec4 ink : source_color = vec4(0.067, 0.161, 0.22, 1.0);
uniform vec2 box = vec2(720.0, 230.0);
uniform float cell = 9.0;
uniform float alpha = 0.97;
// intro gust reveal (defaults keep the band identical in play): clearing front x in px, diagonal slant, soft
// feather, wavy edge and dot-dissolve amount. A front left of 0 hides the band; 9999 disables the reveal.
uniform float reveal_x = 9999.0;
uniform float reveal_slant = 0.0;
uniform float reveal_feather = 0.0;
uniform float reveal_wave = 0.0;
uniform float reveal_dot = 0.0;
void fragment() {
	vec2 px = UV * box;
	float g = 1.0 - clamp(px.y / box.y, 0.0, 1.0);
	g = pow(g, 0.8);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * px / cell;
	vec2 f = fract(q) - 0.5;
	float d = length(f);
	float r = 0.8 * sqrt(g);           // past 0.71 of a cell the dots merge: solid over the top third
	float vis = 1.0;
	if (reveal_x < 9000.0) {
		float edge = reveal_x - reveal_slant * (px.y / box.y - 0.5)
			+ reveal_wave * (sin(px.y * 0.050 + px.x * 0.011 + reveal_x * 0.02) + 0.55 * sin(px.y * 0.024 - reveal_x * 0.013));
		vis = 1.0 - smoothstep(edge - reveal_feather, edge + reveal_feather, px.x);
		r *= mix(1.0 - 0.72 * reveal_dot, 1.0, vis);
	}
	float aa = fwidth(d) * 1.2;
	float dot_a = 1.0 - smoothstep(r - aa, r + aa, d);
	COLOR = vec4(ink.rgb, ink.a * alpha * dot_a * step(0.001, g) * vis);
}"""
	bm.set_shader_parameter("ink", Nilo.NIGHT)
	bm.set_shader_parameter("box", Vector2(720, HUDB_BAND_H))
	hudb_band.material = bm
	hudb_band_clip.add_child(hudb_band)

	await _hudb_preload()
	var gc := _hudb_god_cols()
	# the score card sits in a slot so an intro can move/turn/fade it; the card keeps its own pop scale and pivot
	hudb_score_slot = Control.new()
	hudb_score_slot.position = Vector2(12, 14)
	hudb_score_slot.size = Vector2(214, 100)
	hudb_score_slot.pivot_offset = Vector2(107, 50)
	hudb_score_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_top.add_child(hudb_score_slot)
	var score_paint := func(ci: Control):
		_hudb_paper(ci, "score_back", Rect2(10, 10, 204, 90), gc.acc, false, false)
		_hudb_paper(ci, "score_front", Rect2(0, 0, 204, 90), HUDB_PAPER, true, true)
	hudb_score = DrawBox.new(score_paint, Vector2(214, 100))
	hudb_score.position = Vector2.ZERO
	hudb_score.rotation_degrees = -2.0
	hudb_score.pivot_offset = Vector2(20, 60)
	hudb_score.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	hudb_score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hudb_score_slot.add_child(hudb_score)
	score_cap = _hudb_label(tr("HUD_SCORE"), 15, "body")
	score_cap.position = Vector2(16, 6)
	hudb_score.add_child(score_cap)
	score_lbl = _hudb_label("0", 46, "serif")
	score_lbl.position = Vector2(14, 31)   # the card's -2 deg tilt lifts the right end of a long score: keep a gap
	score_lbl.size = Vector2(186, 56)
	score_lbl.clip_text = true
	hudb_score.add_child(score_lbl)
	# the gain floats up from under the score card (study .gain: red, cream outline, soft sepia drop)
	gain_lbl = _hudb_label("", 30, "serif", Color("b8331f"))
	gain_lbl.add_theme_constant_override("outline_size", 10)
	gain_lbl.add_theme_color_override("font_outline_color", HUDB_CREAM)
	gain_lbl.add_theme_color_override("font_shadow_color", Color(0.23, 0.11, 0.09, 0.35))
	gain_lbl.add_theme_constant_override("shadow_offset_x", 2)
	gain_lbl.add_theme_constant_override("shadow_offset_y", 3)
	gain_lbl.position = Vector2(150, GAIN_Y)
	gain_lbl.size = Vector2(220, 44)
	gain_lbl.pivot_offset = Vector2(0, 22)
	hud_top.add_child(gain_lbl)
	# coin counter under the score (coin blocks pay into it): a small paper slip with the struck-gold coin
	var coin_paint := func(ci: Control):
		_hudb_paper(ci, "score_back", Rect2(6, 6, 122, 48), gc.acc, false, false)
		_hudb_paper(ci, "score_front", Rect2(0, 0, 122, 48), HUDB_PAPER, false, false)
	coin_card = DrawBox.new(coin_paint, Vector2(128, 54))
	coin_card.position = Vector2(18, 118)
	coin_card.rotation_degrees = 1.5
	coin_card.pivot_offset = Vector2(26, 26)
	coin_card.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	coin_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_top.add_child(coin_card)
	var coin_ico := TextureRect.new()
	coin_ico.texture = load("res://assets/art/ui/coin_icon.png")
	coin_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_ico.position = Vector2(2, 2)
	coin_ico.size = Vector2(46, 46)
	coin_ico.pivot_offset = Vector2(23, 23)
	coin_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_ico.name = "CoinIcon"
	coin_card.add_child(coin_ico)
	coin_lbl = _hudb_label("0", 34, "serif")
	coin_lbl.position = Vector2(52, 2)
	coin_lbl.size = Vector2(70, 44)
	coin_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coin_lbl.clip_text = true
	coin_card.add_child(coin_lbl)

	hudb_phase = _hudb_node(Vector2(470, 14), Vector2(184, 100), 2.0, _draw_hudb_phase)
	phase_cap = _hudb_label("", 30, "serif")
	phase_cap.position = Vector2(14, 6)
	phase_cap.size = Vector2(150, 44)
	phase_cap.clip_text = true
	if not stage.is_empty():
		# journey stages: a smaller title, the goal numbers on their own line above the bar (free runs show only the
		# bar, as in the study)
		goal_ui = StageGoal.new()
		goal_ui.setup(self)
	hudb_phase.add_child(phase_cap)
	phase_lbl = _hudb_label("", 18, "serif")
	phase_lbl.position = Vector2(14, 39)
	phase_lbl.size = Vector2(146, 22)
	phase_lbl.clip_text = true
	phase_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	phase_lbl.visible = not stage.is_empty()
	if goal_ui != null:
		goal_ui.layout_card()
	hudb_phase.add_child(phase_lbl)
	phase_bar = Control.new()     # kept for callers that redraw it; the bar is drawn by the phase card
	phase_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(phase_bar)

	await _breathe()
	# the portrait: shadow, inset art, boiling ghost contour; flash and danger wash as separate layers
	# (hudb_portrait_slot holds the intro transform; hudb_portrait keeps the idle bob / pop owned by _process)
	hudb_portrait_slot = Control.new()
	hudb_portrait_slot.position = HUDB_PORTRAIT_POS
	hudb_portrait_slot.size = Vector2(152, 196)
	hudb_portrait_slot.pivot_offset = Vector2(76, 110)
	hudb_portrait_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_top.add_child(hudb_portrait_slot)
	hudb_portrait = Control.new()
	hudb_portrait.position = Vector2.ZERO
	hudb_portrait.size = Vector2(152, 196)
	hudb_portrait.pivot_offset = Vector2(76, 110)
	hudb_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hudb_portrait_slot.add_child(hudb_portrait)
	hudb_portrait.add_child(DrawBox.new(_draw_hudb_portrait, Vector2(152, 196)))
	var flash := DrawBox.new(func(ci: Control):
		if seq_pop > 0.0:
			_hudb_portrait_tex(ci, Color(1.0, 0.89, 0.63, 0.85 * seq_pop)), Vector2(152, 196))
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flash.material = add_mat
	hudb_portrait.add_child(flash)
	var dz := DrawBox.new(func(ci: Control):
		if danger > 0.01:
			_hudb_portrait_tex(ci, Color(1, 1, 1, clampf(danger, 0.0, 1.0))), Vector2(152, 196))
	var dz_mat := ShaderMaterial.new()
	dz_mat.shader = preload("res://scripts/fx/portrait_danger.gdshader")
	dz.material = dz_mat
	hudb_portrait.add_child(dz)

	# sequence: x N written in light on the river, over the dusk of the painting and behind the stones
	await _breathe()
	seq_widget = SeqReflection.new()
	nile_bg.get_parent().add_child(seq_widget)
	seq_widget.setup(self)
	await _breathe()

	# threats: small crayon cards (sand / grey stones / red mummies / seal blocks + count + countdown). They are NOT
	# parked on the HUD: each one appears only during the 10 s before its wave drops, announcing just what is really
	# about to fall, and the visible ones line up from the right (creator, 2026-12-20: no pile-up of cards).
	sand_widget = _hudb_node(Vector2(640, 126), Vector2(68, 68), -4.5, _draw_sand_forecast)
	apep_widget = _hudb_node(Vector2(640, 122), Vector2(68, 68), -3.0, _draw_apep_forecast)
	mummy_widget = _hudb_node(Vector2(640, 126), Vector2(68, 68), 4.0, _draw_mummy_forecast)
	seal_widget = _hudb_node(Vector2(640, 124), Vector2(68, 68), 3.5, _draw_seal_forecast)
	ink_widget = _hudb_node(Vector2(640, 124), Vector2(68, 68), -3.5, _draw_ink_forecast)
	metal_widget = _hudb_node(Vector2(640, 124), Vector2(68, 68), -3.0, _draw_metal_forecast)
	chameleon_widget = _hudb_node(Vector2(640, 124), Vector2(68, 68), 3.0, _draw_chameleon_forecast)
	for w in [sand_widget, apep_widget, mummy_widget, seal_widget, ink_widget, metal_widget, chameleon_widget]:
		w.visible = false

	# pause: a 46 px paper square in the god's colour, with a 72 px touch area around it
	var pause := Button.new()
	pause.flat = true
	pause.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		pause.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	pause.position = Vector2(651, 3)
	pause.size = Vector2(72, 72)
	pause.pivot_offset = Vector2(36, 36)
	hudb_pause = pause
	pause.pressed.connect(_toggle_pause)
	pause.tooltip_text = tr("PAUSE_TITLE")
	var pd := DrawBox.new(func(ci: Control):
		var dn := 2.0 if pause.button_pressed else 0.0
		_hudb_paper(ci, "pause", Rect2(13, 13 + dn, 46, 46), gc.bg, false, false)
		for x in [30.0, 42.0]:
			var pts := PackedVector2Array([Vector2(x, 25 + dn), Vector2(x + 0.6, 36 + dn), Vector2(x, 47 + dn)])
			ci.draw_polyline(pts, HUDB_CREAM, 5.0, true)
			ci.draw_circle(pts[0], 2.5, HUDB_CREAM, true, -1.0, true)
			ci.draw_circle(pts[2], 2.5, HUDB_CREAM, true, -1.0, true), Vector2(72, 72))
	pause.add_child(pd)
	pause.button_down.connect(pd.queue_redraw)
	pause.button_up.connect(pd.queue_redraw)
	hud_top.add_child(pause)

	# Item 5: Left pillar holds the 4 spell medallions (clickable when ready)
	left_pillar = DrawBox.new(Callable(), Vector2(116, 950))   # the 4 cards below draw themselves
	left_pillar.position = Vector2(0, 220)
	left_pillar.mouse_filter = Control.MOUSE_FILTER_STOP
	left_pillar.gui_input.connect(_on_left_pillar_input)
	# the 4 spell cards are separate DrawBoxes (same positions as before) so an intro can bring each one in on its own
	for i in spells.order.size():
		var card := DrawBox.new(_draw_spell_card.bind(i), Vector2(116, SPELL_DY + 60))
		card.position = Vector2(0, float(i) * SPELL_DY)
		card.pivot_offset = Vector2(SPELL_X, SPELL_Y0)
		left_pillar.add_child(card)
		hudb_left_cards.append(card)
	hud.add_child(left_pillar)

	# Item 4: Right pillar raises the board on swipe-up
	right_pillar = DrawBox.new(_draw_right_pillar, Vector2(116, 950))
	right_pillar.position = Vector2(604, 220)
	right_pillar.mouse_filter = Control.MOUSE_FILTER_STOP
	right_pillar.set_meta("y0", -1.0)
	right_pillar.gui_input.connect(_on_right_pillar_input)
	wall_carving = WallCarving.new()
	hud.add_child(wall_carving)          # under the raise meter and its arrow
	wall_carving.setup(self)
	await _breathe()
	hud.add_child(right_pillar)

	drag_marks = DrawBox.new(_draw_drag_marks, Vector2(720, 1280))
	drag_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(drag_marks)

	seq_goal_hud = DrawBox.new(_draw_seq_goal_hud, Vector2(720, 1280))
	seq_goal_hud.visible = false
	seq_goal_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seq_goal_hud.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	hud.add_child(seq_goal_hud)

	wrap_overlay = DrawBox.new(_draw_wrap_top, Vector2(720, 1280))
	wrap_overlay.visible = false
	wrap_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(wrap_overlay)

	aim_overlay = DrawBox.new(_draw_aim_overlay, Vector2(720, 1280))
	aim_overlay.visible = false
	aim_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_overlay.gui_input.connect(_on_aim_input)
	hud.add_child(aim_overlay)

	# Anubis: Ankh of Return picker / target overlay above the board, linen wraps across the top edge
	ankh_overlay = DrawBox.new(_draw_ankh_overlay, Vector2(720, 1280))
	ankh_overlay.visible = false
	ankh_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ankh_overlay.gui_input.connect(_on_ankh_input)
	hud.add_child(ankh_overlay)

	popups = Control.new()
	popups.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popups.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hud.add_child(popups)
	callouts = Control.new()
	callouts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callouts.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hud.add_child(callouts)

	# Item 3: Ink & Papyrus continuous filter layer (layer 19)
	var filter_layer := CanvasLayer.new()
	filter_layer.layer = 19
	add_child(filter_layer)
	filter_rect = ColorRect.new()
	filter_rect.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	filter_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = INK_FILTER_SHADER
	filter_rect.material = fm
	filter_rect.visible = Save.active_filter == Save.INK_FILTER_ID
	filter_layer.add_child(filter_rect)

	var top := CanvasLayer.new()
	top.layer = 20
	add_child(top)
	impact_rect = ColorRect.new()
	impact_rect.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	impact_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	impact_mat = ShaderMaterial.new()
	impact_mat.shader = IMPACT_SHADER
	impact_rect.material = impact_mat
	impact_rect.visible = false
	top.add_child(impact_rect)


## ---- HUD B top helpers ------------------------------------------------------------------------------------
const HUDB_PAPER := Color("f4dcc0")
const HUDB_BAND_H := 230.0
const CALLOUT_Y := 260.0        # the CHAIN / SEQUENCE / COMBO and grade slabs: under the top cards,
const CALLOUT_UNDER_Y := 392.0  # below the lowest bandage of a banner that is open there,
const CALLOUT_INK_Y := 478.0    # or below the drips of the ink banner,
const CALLOUT_LOW_Y := 760.0    # or on the lower half of the board
const GAIN_Y := 104.0
const HUDB_DROP := 30.0   # the portrait hangs lower than in the study (creator, 2026-12-22)
const HUDB_PORTRAIT_POS := Vector2(284, 4.0 + HUDB_DROP)
const HUDB_SEPIA := Color("3a1c18")
const HUDB_CREAM := Color("fbe9d2")
const HUDB_GODS := {
	"ra": {"acc": Color("dd6a3c"), "bg": Color("6ea9ad")},
	"anubis": {"acc": Color("a96154"), "bg": Color("8a4d65")},
	"set": {"acc": Color("e0855c"), "bg": Color("5bb5b0")},
	"horus": {"acc": Color("744482"), "bg": Color("fe684c")},      # his cloak and the ground of his portrait
}
const PORTRAIT_REACTIONS := {
	"ra": {
		"danger": "res://assets/ui/hud_b/reactions/ra_perigo.png",
		"advantage": "res://assets/ui/hud_b/reactions/ra_vantagem.png",
		"victory": "res://assets/ui/hud_b/reactions/ra_vitoria.png",
		"defeat": "res://assets/ui/hud_b/reactions/ra_derrota.png",
		"spell": "res://assets/ui/hud_b/reactions/ra_magia.png",
	},
	"anubis": {
		"danger": "res://assets/ui/hud_b/reactions/anubis_perigo.png",
		"advantage": "res://assets/ui/hud_b/reactions/anubis_vantagem.png",
		"victory": "res://assets/ui/hud_b/reactions/anubis_vitoria.png",
		"defeat": "res://assets/ui/hud_b/reactions/anubis_derrota.png",
		"spell": "res://assets/ui/hud_b/reactions/anubis_magia.png",
	},
	"set": {
		"danger": "res://assets/ui/hud_b/reactions/set_perigo.png",
		"advantage": "res://assets/ui/hud_b/reactions/set_vantagem.png",
		"victory": "res://assets/ui/hud_b/reactions/set_vitoria.png",
		"defeat": "res://assets/ui/hud_b/reactions/set_derrota.png",
		"spell": "res://assets/ui/hud_b/reactions/set_magia.png",
	},
	"horus": {
		"danger": "res://assets/ui/hud_b/reactions/horus_perigo.png",
		"advantage": "res://assets/ui/hud_b/reactions/horus_vantagem.png",
		"victory": "res://assets/ui/hud_b/reactions/horus_vitoria.png",
		"defeat": "res://assets/ui/hud_b/reactions/horus_derrota.png",
		"spell": "res://assets/ui/hud_b/reactions/horus_magia.png",
	},
}
var hudb_score: Control
var hudb_phase: Control
var hudb_portrait: Control
var hudb_band_clip: Control
var hudb_band: ColorRect
var hudb_score_slot: Control
var hudb_portrait_slot: Control
var hudb_pause: Button
var hudb_left_cards: Array = []      # the 4 spell cards, each its own DrawBox inside left_pillar (choreography per card)
var hudb_score_pop := 0.0
var hudb_phase_shown := 0.0
var hudb_serif: Font
var portrait_emotion := ""
var portrait_emotion_left := 0.0
var portrait_emotion_locked := false
var portrait_reaction_tex: Dictionary = {}
var portrait_reaction_shadow: Dictionary = {}
var portrait_reaction_halo: Dictionary = {}


func _hudb_names() -> Array:
	var names: Array = ["hatch_tight"]
	for i in 4:
		names.append_array(["card_paper_%d" % i, "card_hatch_%d" % i, "card_shadow_%d" % i])
		for b in 3:
			names.append("card_halo_%d_%d" % [i, b])
	for n in ["score_front", "score_back", "phase_front", "phase_back", "pause", "apep", "mummy", "stamp", "sand", "seal"]:
		names.append_array([n + "_paper", n + "_shadow"])
		if n in ["score_front", "phase_front", "apep", "mummy", "stamp", "sand", "seal"]:
			for b in 3:
				names.append("%s_halo_%d" % [n, b])
	names.append("score_front_hatch")
	var g := god_id if PORTRAIT_REACTIONS.has(god_id) else "ra"
	names.append_array(["portrait_" + g, "portrait_%s_shadow" % g])
	for b in 3:
		names.append("portrait_%s_halo_%d" % [g, b])
	return names


## Loads every HUD B texture while the HUD is built: loading them on first draw stalled the first frame (> 1 s).
func _hudb_preload() -> void:
	for n in _hudb_names():
		_hudb(n)
		await _breathe()
	portrait_reaction_tex.clear()
	portrait_reaction_shadow.clear()
	portrait_reaction_halo.clear()
	if PORTRAIT_REACTIONS.has(god_id):
		var reactions: Dictionary = PORTRAIT_REACTIONS[god_id]
		for emotion in reactions:
			var path := String(reactions[emotion])
			portrait_reaction_tex[emotion] = load(path)
			var base := path.get_basename()
			if ResourceLoader.exists(base + "_shadow.png"):
				portrait_reaction_shadow[emotion] = load(base + "_shadow.png")
			var halos: Array = []
			var all_halos := true
			for b in 3:
				var hp := "%s_halo_%d.png" % [base, b]
				if not ResourceLoader.exists(hp):
					all_halos = false
					break
				halos.append(load(hp))
			if all_halos:
				portrait_reaction_halo[emotion] = halos
			await _breathe()


## Young Serif with lining figures (the study's font-variant-numeric: lining-nums). The face defaults to old-style
## figures: a 7 that drops below the line next to x-height 1s ("711" read broken). tests/test_hud_digits.gd checks it.
static func hudb_font() -> Font:
	var fv := FontVariation.new()
	fv.base_font = load("res://assets/fonts/YoungSerif-Regular.ttf")
	var ts := TextServerManager.get_primary_interface()
	fv.opentype_features = {ts.name_to_tag("lnum"): 1}
	return fv


func _hudb_god_cols() -> Dictionary:
	return HUDB_GODS.get(god_id, HUDB_GODS.ra)


func _hudb_boil() -> int:
	return int(time / maxf(0.05, Engine.time_scale) * 8.0) % 3


func _hudb_label(text: String, sz: int, kind: String, col := HUDB_SEPIA) -> Label:
	if hudb_serif == null:
		hudb_serif = hudb_font()
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", hudb_serif if kind == "serif" else Ui.font(kind))
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _hudb_node(pos: Vector2, sz: Vector2, deg: float, fn: Callable) -> Control:
	var n := DrawBox.new(fn, sz)
	n.position = pos
	n.rotation_degrees = deg
	n.pivot_offset = sz * 0.5
	n.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_top.add_child(n)
	return n


## One baked crayon card: its textures carry a 16 px margin around the card (baked at 2x).
func _hudb_paper(ci: Control, name: String, r: Rect2, col: Color, hatch: bool, halo: bool, halo_col := Color.WHITE) -> void:
	var dst := r.grow(16.0)
	ci.draw_texture_rect(_hudb(name + "_shadow"), Rect2(dst.position + Vector2(7, 9), dst.size), false)
	ci.draw_texture_rect(_hudb(name + "_paper"), dst, false, col)
	if hatch:
		ci.draw_texture_rect(_hudb(name + "_hatch"), dst, false)
	if halo:
		ci.draw_texture_rect(_hudb("%s_halo_%d" % [name, _hudb_boil()]), dst, false, halo_col)


func _draw_hudb_phase(ci: Control) -> void:
	_hudb_paper(ci, "phase_back", Rect2(10, 10, 172, 90), _hudb_god_cols().bg, false, false)
	_hudb_paper(ci, "phase_front", Rect2(0, 0, 172, 90), HUDB_PAPER, false, true)
	# the hatched bar (study: tight hatch over a warm wash, sepia pencil outline)
	var w := 144.0 * clampf(hudb_phase_shown, 0.0, 1.0)
	if w > 0.5:
		ci.draw_rect(Rect2(14, 60, w, 15), Color(0.87, 0.42, 0.24, 0.55))
		ci.draw_texture_rect(_hudb("hatch_tight"), Rect2(14, 60, w, 15), true)
	var o := Vector2(14, 60)
	var pts := PackedVector2Array([o, o + Vector2(72, 0.6), o + Vector2(144, 0), o + Vector2(144.4, 15), o + Vector2(72, 14.5),
		o + Vector2(0, 15), o])
	ci.draw_polyline(pts, HUDB_SEPIA, 2.2, true)
	if goal_ui != null:
		goal_ui.draw_stone(ci)


func _hudb_phase_target() -> float:
	if not stage.is_empty():
		return float(mini(_goal_value(), _goal_target())) / float(maxi(1, _goal_target()))
	var lo := float(Data.phase_start_points(phase))
	var hi := float(Data.phase_start_points(phase + 1))
	return clampf((float(score) - lo) / maxf(1.0, hi - lo), 0.0, 1.0)


func _portrait_trigger_emotion(emotion: String, duration: float = -1.0, lock: bool = false) -> void:
	if portrait_emotion_locked and not lock:
		return
	if not PORTRAIT_REACTIONS.has(god_id):
		return
	var reactions: Dictionary = PORTRAIT_REACTIONS[god_id]
	if not reactions.has(emotion):
		return
	if duration < 0.0:
		duration = 1.5 if emotion == "spell" else 2.0
	portrait_emotion = emotion
	portrait_emotion_left = duration
	portrait_emotion_locked = lock


func _portrait_emotion_reset() -> void:
	portrait_emotion = ""
	portrait_emotion_left = 0.0
	portrait_emotion_locked = false


func _hudb_portrait_tex(ci: Control, col: Color) -> void:
	if portrait_emotion != "" and portrait_reaction_tex.get(portrait_emotion) != null:
		return
	var t := _hudb("portrait_" + (god_id if PORTRAIT_REACTIONS.has(god_id) else "ra"))
	var w := 152.0 + 32.0
	var h := w * float(t.get_height()) / float(t.get_width())
	ci.draw_texture_rect(t, Rect2(-16, -16, w, h), false, col)


func _draw_hudb_portrait(ci: Control) -> void:
	if portrait_emotion != "" and portrait_reaction_tex.has(portrait_emotion):
		var rt: Texture2D = portrait_reaction_tex[portrait_emotion]
		if rt != null:
			if portrait_reaction_shadow.has(portrait_emotion) and portrait_reaction_shadow[portrait_emotion] != null:
				var w := 152.0 + 32.0
				var h := w * float(rt.get_height()) / float(rt.get_width())
				var dst := Rect2(-16, -16, w, h)
				ci.draw_texture_rect(portrait_reaction_shadow[portrait_emotion], Rect2(dst.position + Vector2(7, 9), dst.size), false)
				ci.draw_texture_rect(rt, dst, false)
				if portrait_reaction_halo.has(portrait_emotion):
					var halos: Array = portrait_reaction_halo[portrait_emotion]
					if halos.size() > 0:
						ci.draw_texture_rect(halos[_hudb_boil() % halos.size()], dst, false)
				return
			ci.draw_texture_rect(rt, Rect2(0, 44, 152, 152), false)
			return
	var g := god_id if PORTRAIT_REACTIONS.has(god_id) else "ra"
	var t := _hudb("portrait_" + g)
	var w := 152.0 + 32.0
	var h := w * float(t.get_height()) / float(t.get_width())
	var dst := Rect2(-16, -16, w, h)
	ci.draw_texture_rect(_hudb("portrait_%s_shadow" % g), Rect2(dst.position + Vector2(7, 9), dst.size), false)
	ci.draw_texture_rect(t, dst, false)
	ci.draw_texture_rect(_hudb("portrait_%s_halo_%d" % [g, _hudb_boil()]), dst, false)


func seq_mult_of(level: int) -> int:
	var cap: int = Data.SEQ_CAPS[clampi(int(relic_mods.get("seq_cap", 0)), 0, Data.SEQ_CAPS.size() - 1)]
	return Data.seq_mult(level, cap)


## Effective Sequence window: base 2 s + 1 s per Clepsydra copy, capped at Data.SEQ_WINDOW_MAX (5 s).
func _seq_window() -> float:
	return clampf(SEQ_WINDOW + float(relic_mods.get("seq_bonus", 0.0)), SEQ_WINDOW, Data.SEQ_WINDOW_MAX)


## Share of the current Sequence window still left: the light of the x N on the river (SeqReflection).
func _seq_fraction() -> float:
	return clampf(seq_timer / _seq_window(), 0.0, 1.0)


func _update_sequence(rdelta: float) -> void:
	if intro_active or counting:
		return
	if seq_level <= 0:
		return
	# The countdown waits while the player's next swap settles: the move counts if it was made in time.
	# Further steps of one long drag do not hold the clock, they only keep its last instant open until they settle.
	if board.move_pending():
		if board.drag_carrying() and spells.aiming_spell == "":
			seq_timer = maxf(0.001, seq_timer - rdelta)
		return
	# It also stops while a spell is being aimed (creator, 2026-12-22).
	if spells.aiming_spell != "":
		return
	seq_timer = maxf(0.0, seq_timer - rdelta)
	if seq_timer <= 0.0:
		_end_sequence()


func _end_sequence() -> void:
	if cards != null:
		cards.on_seq_end()
	seq_level = 0
	seq_timer = 0.0
	seq_pop = 0.0
	seq_forgiven = false


func _on_move_failed() -> void:
	if seq_level > 0:
		if bool(relic_mods.get("echo_sistrum", false)) and not seq_forgiven and seq_timer > 0.0:
			seq_forgiven = true
		else:
			_end_sequence()


func _hud_phase_value() -> String:
	if seq_level > 0:
		return "×%d" % seq_mult_of(seq_level)
	if not stage.is_empty():
		return _goal_progress_text()
	return "%s / %s" % [StoneUi.group(score), StoneUi.group(Data.phase_start_points(phase + 1))]


func _draw_phase_bar(_ci: Control) -> void:
	pass


## Threat announcements (creator, 2026-12-20: "eu n quero esse spam de cards de blocos negativos todos amontoados
## assim, é pra aparecer 10 segundos antes de realmente chegarem como anuncio apenas os que realmente vão cair do
## céu, não mostrar todos ao mesmo tempo ... inclusive coloca um contador que diz o tempo que vai levar até caírem").
## A card appears only during the THREAT_LEAD_TIME seconds before its wave drops, with the count of blocks that will
## drop and a countdown in seconds until they arrive; the 4 cards are never parked on the HUD all at once.
const THREAT_LEAD_TIME := 10.0


## Which threat waves are live right now (the clock is ticking): Apep (free run: phase >= APEP_FIRST_LEVEL = 5;
## journey stage: only stages with `apep`), red mummies (phase 2 or after 20 s), sand (phase 2 onward) and seal
## (phase 6 onward).
func _threat_wave_live(key: String) -> bool:
	if boss != null:
		return key == "mummy" and board.doom_armed   # no waves in a boss fight, only the curses
	match key:
		"apep":
			return stage.has("apep") if not stage.is_empty() else phase >= Data.APEP_FIRST_LEVEL
		"mummy":
			return Data.mummy_wave_active(phase, time - stall_time)
		"sand":
			return Data.sand_wave_active(phase, time)
		"seal":
			return Data.seal_wave_active(phase, time)
		"ink":
			return Data.ink_wave_active(phase, time)
		"metal":
			return Data.metal_wave_active(phase, time)
		"chameleon":
			return Data.chameleon_wave_active(phase, time)
	return false


func _threat_recoil(key: String) -> float:
	match key:
		"sand":
			return sand_recoil
		"apep":
			return apep_recoil
		"mummy":
			return mummy_recoil
		"ink":
			return ink_recoil
		"metal":
			return metal_recoil
		"chameleon":
			return chameleon_recoil
	return seal_recoil


func _threat_set_recoil(key: String, v: float) -> void:
	match key:
		"sand":
			sand_recoil = v
		"apep":
			apep_recoil = v
		"mummy":
			mummy_recoil = v
		"ink":
			ink_recoil = v
		"metal":
			metal_recoil = v
		"chameleon":
			chameleon_recoil = v
		_:
			seal_recoil = v


## Threat cards: only the waves that are really about to drop (timer within THREAT_LEAD_TIME = 10 s) show a card, with
## the countdown value in `_threat_secs` (drawn by the forecast callbacks); visible cards are laid out in a tidy row
## from the right under the phase card (no pile-up), pop in when announced and linger ~0.45 s while the fired card's
## attack ring opens, then hide again until their next last 10 s. Runs the recoil bump + ring of the card that fired.
func _threat_recoil_step(rd: float) -> void:
	var items := [
		[sand_widget, "sand", -4.5, 126.0, sand_timer, sand_next_count],
		[apep_widget, "apep", -3.0, 122.0, apep_timer, apep_next_count],
		[mummy_widget, "mummy", 4.0, 126.0, mummy_timer, mummy_next_count],
		[seal_widget, "seal", 3.5, 124.0, seal_timer, seal_next_count],
		[ink_widget, "ink", -3.5, 124.0, ink_timer, ink_next_count],
		[metal_widget, "metal", -3.0, 124.0, metal_timer, metal_next_count],
		[chameleon_widget, "chameleon", 3.0, 124.0, chameleon_timer, chameleon_next_count],
	]
	if intro_active:
		for it in items:
			(it[0] as Control).visible = false
		return
	var active := []
	for it in items:
		var w: Control = it[0]
		var key: String = it[1]
		var tm: float = float(it[4])
		var on: bool = _threat_wave_live(key) and tm <= THREAT_LEAD_TIME and tm > 0.0
		if boss != null:
			on = _threat_wave_live(key)   # the call of the boss has no timer: the card waits for the next match
		if on:
			_threat_secs[key] = clampi(int(ceil(tm)), 1, int(THREAT_LEAD_TIME)) if boss == null else 0
			_threat_count[key] = int(it[5]) if boss == null else -1   # as many as the next match destroys: "?"
			if not bool(_threat_on.get(key, false)):
				_threat_on[key] = true
				_threat_pop[key] = 0.0
				_threat_linger[key] = 0.0
		elif bool(_threat_on.get(key, false)):
			_threat_on[key] = false
			_threat_secs[key] = 0
			# the wave just fired: keep the card for the attack ring (recoil) to open, then hide it
			_threat_linger[key] = 0.46 if (_threat_recoil(key) > 0.0 and w.visible) else 0.0
		var show: bool = on
		if not on and w.visible:
			var lg: float = float(_threat_linger.get(key, 0.0))
			if lg > 0.0:
				lg = maxf(0.0, lg - rd)
				_threat_linger[key] = lg
				show = lg > 0.0
		if not show:
			w.visible = false
			continue
		active.append(it)
	for j in active.size():
		var it = active[j]
		var w: Control = it[0]
		var key: String = it[1]
		var under: float = reward_ribbon.drop if reward_ribbon != null else 0.0   # a ribbon is up: the cards go down below it,
		var aside: float = 100.0 * under / reward_ribbon.DROP if under > 0.0 and wall_carving != null and wall_carving.plate != null else 0.0   # clear of the plate on the pillar
		var px: float = 674.0 - aside - 66.0 * float(active.size() - 1 - j)
		w.position = Vector2(px - 34.0, float(it[3]) + under)
		w.visible = true
		var pop: float = minf(1.0, float(_threat_pop.get(key, 1.0)) + rd * 5.0)
		_threat_pop[key] = pop
		var r: float = maxf(0.0, _threat_recoil(key) - rd * 2.2)
		_threat_set_recoil(key, r)
		var pop_k := 1.0 if Settings.reduce_motion() else (1.0 - pow(1.0 - pop, 3.0))
		var ps := 0.72 + 0.28 * pop_k
		w.modulate.a = 1.0 if Settings.reduce_motion() else clampf(pop * 3.0, 0.0, 1.0)
		if Settings.reduce_motion() or r <= 0.0:
			w.scale = Vector2.ONE * ps
			w.rotation_degrees = float(it[2])
			continue
		var k := 1.0 - r
		var bump := sin(k * PI) * r
		w.scale = Vector2(1.0 + 0.22 * bump, 1.0 - 0.14 * bump) * ps
		w.rotation_degrees = float(it[2]) + sin(k * TAU * 1.5) * 8.0 * r


## HUD B threat card (study: 68 px crayon square, the pencil sign and the count in cream, and the countdown "Ns" in
## cream with a sepia drop below them). In the last 3 s the card shakes and its ghost contour burns gold.
func _threat_tag(ci: Control, name: String, count: int, bg: Color, glyph: int, urgent: bool, recoil := 0.0, secs := 0) -> void:
	var sh := Vector2.ZERO
	if urgent and not Settings.reduce_motion():
		var k := int(time * 8.0) % 4
		sh = [Vector2(-1.5, 1), Vector2(1, -1), Vector2(-1, 0), Vector2.ZERO][k]
	if urgent:
		# last 3 s: a gold deckled rim pulses behind the card
		var ga := 0.55 + 0.45 * sin(time * 10.0)
		ci.draw_texture_rect(_hudb(name + "_paper"), Rect2(sh, Vector2(68, 68)).grow(16.0 + 5.0), false, Color(1.0, 0.8, 0.32, ga))
	_hudb_paper(ci, name, Rect2(sh, Vector2(68, 68)), bg, false, true)
	if hudb_serif == null:
		hudb_serif = hudb_font()
	var txt := str(count) if count >= 0 else "?"
	var tw := hudb_serif.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var gs := 34.0 if glyph == 10 else 32.0
	var total := gs + tw
	var x0 := 34.0 - total * 0.5
	_draw_hudb_glyph(ci, sh + Vector2(x0 + gs * 0.5, 29), glyph, gs, HUDB_CREAM, _hudb_boil())
	ci.draw_string(hudb_serif, sh + Vector2(x0 + gs, 29 + 9.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, HUDB_CREAM)
	if secs > 0:
		# countdown until the wave really drops ("10s" ... "1s"): cream with a sepia drop, gold in the last 3 s
		var ttxt := "%ds" % secs
		var tcol: Color = Color("ffd678") if secs <= 3 else HUDB_CREAM
		ci.draw_string_outline(hudb_serif, sh + Vector2(0, 63), ttxt, HORIZONTAL_ALIGNMENT_CENTER, 68, 20, 5, Color("3a1c18", 0.92))
		ci.draw_string(hudb_serif, sh + Vector2(0, 63), ttxt, HORIZONTAL_ALIGNMENT_CENTER, 68, 20, tcol)
	if recoil > 0.0:
		# the attack fired: a cream ring opens from the card
		var rk := 1.0 - recoil
		ci.draw_arc(Vector2(34, 34), 30.0 + 28.0 * rk, 0.0, TAU, 28,
			Color(HUDB_CREAM, recoil * 0.85 * maxf(0.4, Settings.flash_scale())), 3.5 * recoil, true)


## Mummy banner (creator, 2026-12-20): the "RED MUMMIES! / MÚMIAS VERMELHAS!" announcement gets its own visual — not a
## single red bar but several overlapping, uneven bandage strips (carnelian, crimson, wine, brick red) of different
## lengths, widths and tilts, each with torn V-notched ends, ribbed weave, creases and frayed threads. Drawn in a
## 900 x 200 box placed at (-90, -10) in the banner root; the words sit at (450, 75), above all strips.
func _draw_mummy_banner(ci: Control) -> void:
	for s in MUMMY_STRIPS:
		_mummy_strip(ci, s[0], s[1], float(s[2]), s[3], float(s[4]))


## [p0, p1, width, colour, seed]. The blue mummies' banner (scripts/fx/burn_banner.gd) burns these same strips, dyed blue.
## The first three are backing strips drawn behind everything: they close the open gaps between the upper tails and
## the two wide central wraps (creator, 2026-12-20: "preenche essa parte aberta") so no sky shows through the wrap.
const MUMMY_STRIPS := [
	[Vector2(40, 52), Vector2(380, 68), 44.0, Color("7d241e"), 0.7],
	[Vector2(230, 58), Vector2(700, 40), 54.0, Color("a23a2c"), 0.9],
	[Vector2(520, 46), Vector2(950, 60), 48.0, Color("8e2a22"), 0.4],
	[Vector2(-70, 66), Vector2(520, 98), 78.0, Color("8e2a22"), 1.1],
	[Vector2(350, 108), Vector2(980, 74), 74.0, Color("b23a2a"), 2.3],
	[Vector2(90, 38), Vector2(470, 22), 26.0, Color("6e1f1b"), 3.4],
	[Vector2(560, 34), Vector2(870, 44), 22.0, Color("d0583a"), 4.2],
	[Vector2(20, 122), Vector2(360, 142), 32.0, Color("a23a2c"), 5.1],
	[Vector2(560, 128), Vector2(910, 112), 30.0, Color("7d241e"), 6.3],
	[Vector2(66, 16), Vector2(164, 170), 24.0, Color("c4472f"), 7.5],
	[Vector2(756, 14), Vector2(884, 30), 16.0, Color("8e2a22"), 8.2],
]


## A point inside a mummy bandage strip: t along p0 -> d, s across the width (0 bottom edge, 1 top edge).
func _mummy_pt(p0: Vector2, d: Vector2, nrm: Vector2, width: float, t: float, s: float) -> Vector2:
	var tc := clampf(t, 0.0, 1.0)
	return p0 + d * t + nrm * ((s - 0.5) * width * (1.0 - 0.10 * absf(tc - 0.5) * 2.0))


## One hand-torn bandage strip between p0 and p1: wavy uneven edges, V-notched ends, offset drop shadow, ribbed weave
## lines, lengthwise creases, a darker stain near one end and frayed threads on the corners.
## `part`: 0 all of it, 1 only the shadow, 2 only the cloth (a burning strip glows, its shadow does not).
func _mummy_strip(ci: Control, p0: Vector2, p1: Vector2, width: float, col: Color, seed_v: float, part := 0) -> void:
	var d := p1 - p0
	var L := maxf(1.0, d.length())
	var dir := d / L
	var nrm := Vector2(-dir.y, dir.x)
	var segs := 18
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for i in segs + 1:
		var t := float(i) / float(segs)
		var base := p0 + d * t
		var taper := 1.0 - 0.10 * absf(t - 0.5) * 2.0
		var wv := width * 0.5 * taper
		var wt := wv + sin(t * 9.0 + seed_v * 2.3) * 2.0 + sin(t * 23.0 + seed_v) * 0.9
		var wb := wv + sin(t * 8.0 + seed_v * 1.7 + 1.3) * 2.1 + sin(t * 19.0 + seed_v * 1.1) * 0.9
		top.append(base + nrm * wt)
		bot.append(base - nrm * wb)
	# V-notched torn ends: the two corners of each end jut out along the strip while a centre vertex bites inward.
	# (Drawn as convex quads/triangles, so no large concave polygon ever needs triangulating.)
	var wend := width * 0.5
	var ou1 := p1 + nrm * wend * 0.92 + dir * (4.0 + 3.0 * sin(seed_v * 1.9))
	var nt1 := p1 - dir * (9.0 + 4.0 * sin(seed_v * 2.7)) + nrm * wend * 0.10
	var ol1 := p1 - nrm * wend * 0.86 - dir * (2.0 + 3.0 * cos(seed_v * 1.3))
	var ol0 := p0 - nrm * wend * 0.88 - dir * (3.0 + 3.0 * sin(seed_v * 2.2))
	var nt0 := p0 + dir * (9.0 + 4.0 * cos(seed_v * 3.0)) - nrm * wend * 0.08
	var ou0 := p0 + nrm * wend * 0.92 - dir * (4.0 + 3.0 * sin(seed_v * 1.5))
	var sh_off := Vector2(6.0, 9.0)
	var sh_col := Color(0.07, 0.02, 0.015, 0.40)
	# offset drop shadow of the whole strip (same diagonal cast as the paper cards)
	if part != 2:
		for i in segs:
			ci.draw_colored_polygon(PackedVector2Array([top[i] + sh_off, top[i + 1] + sh_off, bot[i + 1] + sh_off, bot[i] + sh_off]), sh_col)
		ci.draw_colored_polygon(PackedVector2Array([top[segs] + sh_off, ou1 + sh_off, nt1 + sh_off]), sh_col)
		ci.draw_colored_polygon(PackedVector2Array([nt1 + sh_off, ol1 + sh_off, bot[segs] + sh_off]), sh_col)
		ci.draw_colored_polygon(PackedVector2Array([bot[0] + sh_off, ol0 + sh_off, nt0 + sh_off]), sh_col)
		ci.draw_colored_polygon(PackedVector2Array([nt0 + sh_off, ou0 + sh_off, top[0] + sh_off]), sh_col)
	if part == 1:
		return
	# body fill: one convex quad per segment plus the two flap triangles of each torn end
	for i in segs:
		ci.draw_colored_polygon(PackedVector2Array([top[i], top[i + 1], bot[i + 1], bot[i]]), col)
	ci.draw_colored_polygon(PackedVector2Array([top[segs], ou1, nt1]), col)
	ci.draw_colored_polygon(PackedVector2Array([nt1, ol1, bot[segs]]), col)
	ci.draw_colored_polygon(PackedVector2Array([bot[0], ol0, nt0]), col)
	ci.draw_colored_polygon(PackedVector2Array([nt0, ou0, top[0]]), col)
	# darker stain patch near one end (varies per strip with the seed)
	var st0 := 0.55 + 0.10 * sin(seed_v * 1.9)
	var st1 := st0 + 0.22 + 0.05 * sin(seed_v * 2.7)
	var stain := PackedVector2Array([
		_mummy_pt(p0, d, nrm, width, st0, 0.03), _mummy_pt(p0, d, nrm, width, st0, 1.03),
		_mummy_pt(p0, d, nrm, width, st1, 1.03), _mummy_pt(p0, d, nrm, width, st1, 0.03)])
	ci.draw_colored_polygon(stain, Color(col.darkened(0.38), 0.45))
	# ribbed weave: slanted cross lines along the strip (bandage wrap)
	var ribs := maxi(5, int(L / 9.0))
	for k in ribs:
		var tr := (float(k) + 0.5) / float(ribs)
		var skew := 0.010 + 0.006 * sin(float(k) * 1.7 + seed_v)
		var a := _mummy_pt(p0, d, nrm, width, tr, 0.05)
		var b := _mummy_pt(p0, d, nrm, width, tr + skew, 0.95)
		var rcol: Color = Color(col.lightened(0.30), 0.26) if k % 3 == 0 else Color(col.darkened(0.45), 0.34)
		ci.draw_line(a, b, rcol, 1.7, true)
	# lengthwise creases: one soft highlight fold, one dark fold
	var hi := PackedVector2Array()
	var lo := PackedVector2Array()
	for i in 9:
		var t2 := 0.03 + 0.94 * float(i) / 8.0
		hi.append(_mummy_pt(p0, d, nrm, width, t2, 0.66 + 0.05 * sin(t2 * 7.0 + seed_v)))
		lo.append(_mummy_pt(p0, d, nrm, width, t2, 0.32 + 0.04 * sin(t2 * 6.0 + seed_v * 1.6)))
	ci.draw_polyline(hi, Color(col.lightened(0.36), 0.34), 2.0, true)
	ci.draw_polyline(lo, Color(col.darkened(0.48), 0.36), 1.6, true)
	# dark edge outlines + a thin lit rim along the top edge (the torn caps get their own jagged outline)
	var edge_col := Color(col.darkened(0.52), 0.95)
	ci.draw_polyline(top, edge_col, 2.8, true)
	ci.draw_polyline(bot, edge_col, 2.8, true)
	for seg in [[top[segs], ou1, nt1, ol1, bot[segs]], [bot[0], ol0, nt0, ou0, top[0]]]:
		for j in 4:
			ci.draw_line(seg[j], seg[j + 1], edge_col, 2.6, true)
	var rim := PackedVector2Array()
	for i in 11:
		rim.append(_mummy_pt(p0, d, nrm, width, 0.04 + 0.92 * float(i) / 10.0, 0.985) - nrm * 2.4)
	ci.draw_polyline(rim, Color(col.lightened(0.38), 0.40), 1.6, true)
	# frayed threads on the torn ends and two loose fibres along the edges
	for end_i in 2:
		var c_end: Vector2 = p1 if end_i == 0 else p0
		var sgn := 1.0 if end_i == 0 else -1.0
		for k in 3:
			var off := nrm * width * (0.30 * float(k) - 0.30)
			var a2 := c_end + off + dir * sgn * (2.0 + 1.5 * sin(seed_v + float(k)))
			var b2 := a2 + dir * sgn * (7.0 + 3.0 * sin(seed_v * 1.3 + float(k) * 2.1)) + nrm * (3.0 * sin(seed_v * 2.2 + float(k)))
			ci.draw_line(a2, b2, Color(col.lightened(0.18), 0.85), 1.4, true)
	for k in 2:
		var tt := 0.22 + 0.5 * float(k) + 0.08 * sin(seed_v * 2.0 + float(k))
		var e := _mummy_pt(p0, d, nrm, width, tt, 1.0 if k == 0 else 0.0)
		var o := nrm * (1.0 if k == 0 else -1.0)
		ci.draw_line(e, e + o * (6.0 + 3.0 * sin(seed_v + float(k))) + dir * (4.0 + 2.0 * cos(seed_v * 1.7 + float(k))),
			Color(col.lightened(0.10), 0.80), 1.3, true)


func _draw_apep_forecast(ci: Control) -> void:
	var secs := int(_threat_secs["apep"])
	var n := int(_threat_count["apep"])
	_threat_tag(ci, "apep", n if n > 0 else apep_next_count, Color("8a8a86"), 12, secs > 0 and secs <= 3, apep_recoil, secs)


## Incoming red mummies: the red crayon card with the mummy sign, the count and the countdown.
func _draw_mummy_forecast(ci: Control) -> void:
	var secs := int(_threat_secs["mummy"])
	var n := int(_threat_count["mummy"])
	_threat_tag(ci, "mummy", n if n != 0 else mummy_next_count, Color("a9433a"), 11, secs > 0 and secs <= 3, mummy_recoil, secs)


## Incoming negative sand blocks: burnt-yellow crayon card ("amarelo queimado", creator 2026-12-19) with the
## falling-grains-and-dune sign and the count.
## Sand filter drawn over the burnt-yellow sand-wave ribbon (780 x 110 face + 80 px below it): wind ripples, grain
## speckles, a drift piled along the bottom edge and sand grains falling out of the ribbon (animated, matte, no shine).
func _draw_sand_banner(ci: Control) -> void:
	var w := 780.0
	var h := 110.0
	var t := float(Time.get_ticks_msec()) / 1000.0
	# speckle field inside the ribbon: three muted ochre tones, low contrast
	var hsh := 20261219
	for i in 170:
		hsh = (hsh * 1103515245 + 12345) & 0x7fffffff
		var x := float(hsh % 1000) / 1000.0 * w
		hsh = (hsh * 1103515245 + 12345) & 0x7fffffff
		var y := 6.0 + float(hsh % 1000) / 1000.0 * (h - 16.0)
		hsh = (hsh * 1103515245 + 12345) & 0x7fffffff
		var r := 0.9 + float(hsh % 100) / 100.0 * 1.5
		var col := Color(0.42, 0.27, 0.07, 0.36) if i % 3 == 0 else (Color(0.90, 0.68, 0.30, 0.34) if i % 3 == 1 else Color(0.56, 0.36, 0.09, 0.30))
		ci.draw_circle(Vector2(x, y), r, col)
	# wind ripples: wavy darker bands, like the veil on the sand block
	for k in 7:
		var y0 := 14.0 + float(k) * 12.0
		var pts := PackedVector2Array()
		for j in 44:
			var x := 6.0 + float(j) / 43.0 * (w - 12.0)
			pts.append(Vector2(x, y0 + sin(x * 0.045 + float(k) * 1.7 + sin(x * 0.013 + float(k)) * 2.0) * 2.4))
		ci.draw_polyline(pts, Color(0.40, 0.26, 0.07, 0.26), 1.6, true)
	# drift of sand piled along the bottom edge of the ribbon: one lumpy band (darker burnt yellow) + lighter crest
	var band := PackedVector2Array()
	var n := 44
	for j in n + 1:
		var x := float(j) / float(n) * w
		band.append(Vector2(x, h - 15.0 + sin(x * 0.05 + 0.6) * 3.0 + sin(x * 0.13 + 1.9) * 2.0 + sin(x * 0.021) * 3.5))
	for j in n + 1:
		var x := w - float(j) / float(n) * w
		band.append(Vector2(x, h + 4.0))
	ci.draw_colored_polygon(band, Color(0.46, 0.30, 0.09, 0.55))
	for k in 30:
		var x := 9.0 + float(k) * 26.0 + sin(float(k) * 1.9) * 6.0
		var y := h - 15.0 + sin(x * 0.05 + 0.6) * 3.0 + sin(x * 0.13 + 1.9) * 2.0 + sin(x * 0.021) * 3.5
		ci.draw_circle(Vector2(x, y + 1.6), 1.2 + 0.8 * sin(float(k) * 2.7), Color(0.80, 0.58, 0.25, 0.50))
	# grains falling out of the bottom edge (looped, deterministic per index)
	for k in 34:
		var hx := sin(float(k) * 12.9898) * 43758.5453
		var fx: float = hx - floor(hx)
		var hy := sin(float(k) * 78.233 + 1.3) * 12345.678
		var ph: float = hy - floor(hy)
		var spd := 0.55 + 0.35 * fmod(fx * 7.0, 1.0)
		var u := fmod(t * spd + ph, 1.0)
		var gx: float = fx * (w - 24.0) + 12.0 + sin(u * 6.0 + float(k)) * 4.0
		var gy := h - 14.0 + u * 86.0
		var sz := 1.6 + 1.9 * fmod(ph * 5.0, 1.0)
		var gcol := Color(0.84, 0.62, 0.28, 0.85 * (1.0 - u * 0.75)) if k % 3 != 0 else Color(0.44, 0.29, 0.08, 0.80 * (1.0 - u * 0.65))
		ci.draw_circle(Vector2(gx, gy), sz, gcol)


func _draw_sand_forecast(ci: Control) -> void:
	var secs := int(_threat_secs["sand"])
	var n := int(_threat_count["sand"])
	_threat_tag(ci, "sand", n if n > 0 else sand_next_count, Color("be8226"), 16, secs > 0 and secs <= 3, sand_recoil, secs)


## Incoming negative seal blocks: crayon card in the creator's colour (C "Pedra cinza") with the chosen glyph (A "Lacre
## de argila" = 17), the count and the countdown in seconds.
func _draw_seal_forecast(ci: Control) -> void:
	var secs := int(_threat_secs["seal"])
	var n := int(_threat_count["seal"])
	_threat_tag(ci, "seal", n if n > 0 else seal_next_count, SEAL_CARD_COLS[seal_opt_color], 17 + seal_opt_glyph, secs > 0 and secs <= 3, seal_recoil, secs)


## Incoming special ink blocks: crayon card in the provisional ink colour with the provisional glyph (20 + option),
## the count and the countdown in seconds.
func _draw_ink_forecast(ci: Control) -> void:
	var secs := int(_threat_secs["ink"])
	var n := int(_threat_count["ink"])
	_threat_tag(ci, "ink", n if n > 0 else ink_next_count, INK_CARD_COLS[ink_opt_color], 20 + ink_opt_glyph, secs > 0 and secs <= 3, ink_recoil, secs)


## Incoming negative metal blocks: cold steel card with the anvil (creator's pick A, 2026-12-21), the count and the
## countdown in seconds.
func _draw_metal_forecast(ci: Control) -> void:
	var secs := int(_threat_secs["metal"])
	var n := int(_threat_count["metal"])
	_threat_tag(ci, "metal", n if n > 0 else metal_next_count, METAL_COL, 23, secs > 0 and secs <= 3, metal_recoil, secs)


## Incoming special chameleon blocks: moss crayon card that turns violet and back, the curled tail, the count and the seconds.
func _draw_chameleon_forecast(ci: Control) -> void:
	var secs := int(_threat_secs.get("chameleon", 0))
	var n := int(_threat_count.get("chameleon", 0))
	var turn := 0.0 if Settings.reduce_motion() else smoothstep(0.25, 0.75, 0.5 + 0.5 * sin(time * 1.9))
	_threat_tag(ci, "apep", n if n > 0 else chameleon_next_count, ChameleonFx.card_color(turn), 24, secs > 0 and secs <= 3,
		chameleon_recoil, secs)


## Chameleon wave ribbon: a strip of scales that turn from moss to violet (scripts/fx/chameleon_banner.gd).
func _chameleon_banner(text: String) -> void:
	var b := ChameleonBanner.new()
	b.set_meta("banner", CALLOUT_UNDER_Y)
	callouts.add_child(b)
	b.position = Vector2(0, 236.0)
	b.setup(text)
	var tw := b.create_tween().set_ignore_time_scale(true)
	tw.tween_method(b.step, 0.0, ChameleonBanner.LIFE, ChameleonBanner.LIFE)
	tw.tween_callback(b.queue_free)


## Curses of the boss Set: the band of his war drum in the colour of the curse (scripts/fx/set_banner.gd).
func _set_banner(text: String, kind: String) -> void:
	var b = load("res://scripts/fx/set_banner.gd").new()
	b.set_meta("banner", CALLOUT_UNDER_Y)
	callouts.add_child(b)
	b.position = Vector2(0, 232.0)
	b.setup(text, kind)
	var tw := b.create_tween().set_ignore_time_scale(true) as Tween
	tw.tween_method(b.step, 0.0, b.LIFE, b.LIFE)
	tw.tween_callback(b.queue_free)


## Metal wave ribbon (creator's pick A "Chapa Martelada", 2026-12-21): the steel slab is beaten into round facets, two cold
## glints lie across it, a dark steel outline with a bright top edge. Drawn over the 780 x 110 slab at (0, 0).
func _draw_metal_banner(ci: Control) -> void:
	var w := 780.0
	var h := 110.0
	var steel := METAL_COL
	var rng := RandomNumberGenerator.new()
	rng.seed = 2112
	for i in 420:
		var r := rng.randf_range(11.0, 22.0)
		var c := Vector2(rng.randf_range(4.0, w - 4.0), rng.randf_range(4.0, h - 4.0))
		var tone := rng.randf_range(-0.11, 0.11)
		var col := Color(steel.r + tone, steel.g + tone, steel.b + tone, 0.47)
		var pts := PackedVector2Array()
		for k in 13:
			var a := TAU * float(k) / 13.0
			pts.append((c + Vector2(cos(a), sin(a) * 0.86) * r).clamp(Vector2(3, 3), Vector2(w - 3.0, h - 3.0)))
		ci.draw_colored_polygon(pts, col)
	for g in [[205.0, 268.0, 122.0, 185.0, 0.27], [284.0, 304.0, 201.0, 221.0, 0.18]]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(g[0], 4), Vector2(g[1], 4), Vector2(g[3], h - 4.0), Vector2(g[2], h - 4.0)]),
			Color(0.90, 0.95, 1.0, g[4]))
	ci.draw_rect(Rect2(2, 2, w - 4.0, h - 4.0), Color8(54, 62, 72), false, 5.0)
	ci.draw_line(Vector2(6, 6.5), Vector2(w - 6.0, 6.5), Color8(226, 234, 244), 2.5, true)


# ---------------- Special ink block: announcement banner ----------------

## Redone from scratch; creator's pick A "Enxurrada" (2026-12-21), scripts/fx/ink_banner.gd.
func _ink_banner(text: String) -> void:
	var b := InkBanner.new()
	b.set_meta("banner", CALLOUT_INK_Y)
	callouts.add_child(b)
	b.position = Vector2(0, 236.0)
	b.setup(text)
	var life: float = InkBanner.LIFE
	var tw := b.create_tween().set_ignore_time_scale(true)
	tw.tween_method(b.step, 0.0, life, life)
	tw.tween_callback(b.queue_free)


## Seal filter drawn over the seal-wave ribbon (780 x 110 face + 80 px below it): clay speckles, faint stamped bulla
## rings along the foot, jagged cracks crossing the ribbon and clay crumbs falling out of the bottom edge (matte).
func _draw_seal_banner(ci: Control) -> void:
	var w := 780.0
	var h := 110.0
	var t := float(Time.get_ticks_msec()) / 1000.0
	var base_col: Color = SEAL_BANNER_COLS[seal_opt_color]
	var dark := base_col.darkened(0.45)
	var light := base_col.lightened(0.30)
	var hsh := 20261220
	for i in 150:
		hsh = (hsh * 1103515245 + 12345) & 0x7fffffff
		var x := float(hsh % 1000) / 1000.0 * w
		hsh = (hsh * 1103515245 + 12345) & 0x7fffffff
		var y := 6.0 + float(hsh % 1000) / 1000.0 * (h - 16.0)
		hsh = (hsh * 1103515245 + 12345) & 0x7fffffff
		var r := 0.8 + float(hsh % 100) / 100.0 * 1.6
		var col := Color(dark, 0.30) if i % 3 == 0 else (Color(light, 0.26) if i % 3 == 1 else Color(dark.lerp(light, 0.5), 0.24))
		ci.draw_circle(Vector2(x, y), r, col)
	# stamped bulla seals repeating along the bottom edge (two rings + shen bar + boss), faint
	for k in 7:
		var cx := 56.0 + float(k) * 112.0 + sin(float(k) * 2.1) * 8.0
		var cy := h - 27.0 + sin(float(k) * 1.3) * 3.0
		var a := 0.30
		ci.draw_arc(Vector2(cx, cy), 15.0, 0.0, TAU, 26, Color(dark, a), 2.2, true)
		ci.draw_arc(Vector2(cx, cy - 2.0), 7.5, 0.0, TAU, 20, Color(dark, a), 2.0, true)
		ci.draw_line(Vector2(cx - 7.0, cy + 9.0), Vector2(cx + 7.0, cy + 9.0), Color(dark, a), 2.6, true)
		ci.draw_circle(Vector2(cx, cy - 2.0), 2.2, Color(dark, a))
	# jagged cracks crossing the ribbon
	for k in 3:
		var pts := PackedVector2Array()
		var y0 := 24.0 + float(k) * 26.0
		for j in 25:
			var x2 := 20.0 + float(j) / 24.0 * (w - 40.0)
			var zz := sin(x2 * 0.21 + float(k)) * 3.0 if j % 2 == 0 else -sin(x2 * 0.19 + float(k)) * 2.0
			pts.append(Vector2(x2, y0 + sin(x2 * 0.05 + float(k) * 2.0) * 4.0 + zz))
		ci.draw_polyline(pts, Color(dark, 0.34), 2.0, true)
	# clay crumbs falling out of the bottom edge (looped, deterministic per index)
	for k in 28:
		var hx := sin(float(k) * 12.9898) * 43758.5453
		var fx: float = hx - floor(hx)
		var hy := sin(float(k) * 78.233 + 1.3) * 12345.678
		var ph: float = hy - floor(hy)
		var spd := 0.5 + 0.35 * fmod(fx * 7.0, 1.0)
		var u := fmod(t * spd + ph, 1.0)
		var gx: float = fx * (w - 24.0) + 12.0 + sin(u * 6.0 + float(k)) * 4.0
		var gy := h - 8.0 + u * 84.0
		var sz := 1.6 + 2.0 * fmod(ph * 5.0, 1.0)
		var ccol := Color(light, 0.85 * (1.0 - u * 0.75)) if k % 3 != 0 else Color(dark, 0.80 * (1.0 - u * 0.65))
		ci.draw_rect(Rect2(gx, gy, sz * 1.5, sz * 1.2), ccol)


## Spell centres on the left pillar (kit .powers: four round buttons down the pillar), pillar-local y.
const SPELL_Y0 := 158.0
const SPELL_DY := 168.0
const SPELL_X := 58.0   # centre of the visible left pillar face (0..116 on screen)


## Left pillar spell buttons = HUD B "Retrato vivo" crayon cards (creator 2026-12-18): a deckled paper square, grey
## hatched base, the stone's colour rising from the bottom with the charge, the sign in a cream pencil stroke with a
## sepia drop and the sienna ghost contour that boils. Every glyph is centred on its own bounding box.
const SPELL_CARD := 88.0
var hudb_tex := {}


func _hudb(name: String) -> Texture2D:
	if not hudb_tex.has(name):
		hudb_tex[name] = load("res://assets/ui/hud_b/" + name + ".png")
	return hudb_tex[name]


## Pencil glyphs of the study (40-unit box, stroke 2.6). Each entry: list of strokes, a stroke is a point list
## (closed when its first and last point match), plus filled dots [cx, cy, r]. bbox = [x0, y0, x1, y1].
static func _qcurve(p0: Vector2, p1: Vector2, p2: Vector2, n := 10) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n + 1:
		var t := float(k) / float(n)
		out.append(p0 * (1.0 - t) * (1.0 - t) + p1 * 2.0 * (1.0 - t) * t + p2 * t * t)
	return out


static func _ring(c: Vector2, rx: float, ry: float, n := 28) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n + 1:
		var a := TAU * float(k) / float(n)
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out


func _hudb_glyph(sym: int) -> Dictionary:
	match sym:
		0:  # sun: two rings and a dot
			return {"strokes": [_ring(Vector2(20, 20), 14, 14, 36), _ring(Vector2(20, 20), 8, 8, 24)],
				"dots": [Vector3(20, 20, 2.6)], "bbox": Rect2(6, 6, 28, 28)}
		1:  # pyramid: outline and the ridge line
			return {"strokes": [PackedVector2Array([Vector2(20, 6), Vector2(35, 33), Vector2(5, 33), Vector2(20, 6)]),
				PackedVector2Array([Vector2(20, 6), Vector2(24, 33)])], "dots": [], "bbox": Rect2(5, 6, 30, 27)}
		2:  # scarab: body, head, six legs, spine
			var st: Array = [_ring(Vector2(20, 24), 8, 10), _ring(Vector2(20, 11), 4, 4, 16)]
			for l in [[12, 19, 5, 15], [12, 25, 4, 25], [12, 31, 6, 36], [28, 19, 35, 15], [28, 25, 36, 25], [28, 31, 34, 36], [20, 14, 20, 34]]:
				st.append(PackedVector2Array([Vector2(l[0], l[1]), Vector2(l[2], l[3])]))
			return {"strokes": st, "dots": [], "bbox": Rect2(4, 7, 32, 29)}
		4:  # eye: almond, iris, the two markings
			var almond := _qcurve(Vector2(4, 18), Vector2(20, 6), Vector2(36, 18))
			almond.append_array(_qcurve(Vector2(36, 18), Vector2(20, 28), Vector2(4, 18)).slice(1))
			return {"strokes": [almond, _ring(Vector2(20, 17), 4, 4, 16), PackedVector2Array([Vector2(16, 24), Vector2(13, 35)]),
				_qcurve(Vector2(24, 24), Vector2(30, 31), Vector2(35, 27), 8)], "dots": [], "bbox": Rect2(4, 12, 32, 23)}
		12:  # stone: a squared block with a crack (the falling grey stones)
			return {"strokes": [PackedVector2Array([Vector2(7, 9), Vector2(33, 8), Vector2(34, 32), Vector2(6, 33), Vector2(7, 9)]),
				PackedVector2Array([Vector2(18, 8), Vector2(21, 17), Vector2(16, 24), Vector2(20, 33)])], "dots": [], "bbox": Rect2(6, 8, 28, 25)}
		10:  # snake (study 'snake'): the S body and the eye
			var body := _qcurve(Vector2(5, 31), Vector2(11, 20), Vector2(19, 28))
			body.append_array(_qcurve(Vector2(19, 28), Vector2(27, 36), Vector2(33, 22)).slice(1))
			body.append_array(_qcurve(Vector2(33, 22), Vector2(37, 13), Vector2(29, 10)).slice(1))
			body.append_array(_qcurve(Vector2(29, 10), Vector2(24, 9), Vector2(23, 14)).slice(1))
			return _bbox_of({"strokes": [body], "dots": [Vector3(29, 12.5, 1.3)]})
		11:  # mummy (study 'mummy'): the wrapped stadium, four bands, the eye slits
			var st: Array = []
			var outline := PackedVector2Array()
			for k in 13:
				var a := PI + PI * float(k) / 12.0
				outline.append(Vector2(20, 12) + Vector2(cos(a), sin(a)) * 7.0)
			for k in 13:
				var a := PI * float(k) / 12.0
				outline.append(Vector2(20, 28) + Vector2(cos(a), sin(a)) * 7.0)
			outline.append(outline[0])
			st.append(outline)
			for l in [[13, 13, 27, 10], [13, 19, 27, 16], [13, 25, 27, 22], [13, 31, 27, 28], [17, 12, 19, 12], [22, 12, 24, 12]]:
				st.append(PackedVector2Array([Vector2(l[0], l[1]), Vector2(l[2], l[3])]))
			return _bbox_of({"strokes": st, "dots": []})
		13:  # three loops (Anubis Linen Bindings emblem)
			return {"strokes": [_ring(Vector2(9, 20), 8.5, 8.5, 22), _ring(Vector2(20, 20), 8.5, 8.5, 22),
				_ring(Vector2(31, 20), 8.5, 8.5, 22)], "dots": []}
		14:  # ankh (Anubis Ankh of Return emblem)
			return {"strokes": [_ring(Vector2(20, 13), 6.5, 9.5, 20), PackedVector2Array([Vector2(20, 22.5), Vector2(20, 36)]),
				PackedVector2Array([Vector2(9, 25), Vector2(31, 25)])], "dots": []}
		15:  # scales (Anubis Duat Flames emblem)
			return {"strokes": [PackedVector2Array([Vector2(20, 7), Vector2(20, 34)]), PackedVector2Array([Vector2(11, 35), Vector2(29, 35)]),
				PackedVector2Array([Vector2(5, 15), Vector2(35, 15)]), PackedVector2Array([Vector2(8, 15), Vector2(8, 22)]),
				PackedVector2Array([Vector2(32, 15), Vector2(32, 22)]),
				_qcurve(Vector2(2, 22), Vector2(8, 30), Vector2(14, 22), 8),
				_qcurve(Vector2(26, 22), Vector2(32, 30), Vector2(38, 22), 8)], "dots": []}
		16:  # sand block (negative): a dune heap with falling grains above it
			var dune := _qcurve(Vector2(4, 33), Vector2(13, 20), Vector2(22, 32), 10)
			dune.append_array(_qcurve(Vector2(22, 32), Vector2(29, 24), Vector2(36, 33), 10).slice(1))
			return _bbox_of({"strokes": [dune, PackedVector2Array([Vector2(4, 34), Vector2(36, 34)])],
				"dots": [Vector3(12, 11, 1.7), Vector3(20, 7, 1.9), Vector3(28, 12, 1.7), Vector3(16, 17, 1.4), Vector3(25, 18, 1.5)]})
		17:  # seal block option A "Lacre de argila": round bulla stamp (outer ring, inner ring, shen bar, boss)
			return _bbox_of({"strokes": [_ring(Vector2(20, 20), 14, 14, 36), _ring(Vector2(20, 18), 7.5, 7.5, 24),
				PackedVector2Array([Vector2(13, 32), Vector2(27, 32)])],
				"dots": [Vector3(20, 18, 2.8)]})
		18:  # seal block option B "Bloco rachado + selo": cracked stone block outline with the round bulla on the front
			return _bbox_of({"strokes": [PackedVector2Array([Vector2(6, 8), Vector2(34, 7), Vector2(35, 33), Vector2(5, 34), Vector2(6, 8)]),
				PackedVector2Array([Vector2(10, 10), Vector2(14, 16), Vector2(11, 20), Vector2(13, 23)]),
				PackedVector2Array([Vector2(30, 9), Vector2(26, 15), Vector2(29, 19), Vector2(27, 22)]),
				_ring(Vector2(20, 21), 8.5, 8.5, 26), _ring(Vector2(20, 20), 3.8, 3.8, 16)], "dots": []})
		19:  # seal block option C "Selo rachado": a round bulla seal split top to bottom by a jagged crack
			return _bbox_of({"strokes": [_ring(Vector2(20, 20), 14, 14, 36), _ring(Vector2(20, 19), 7.0, 7.0, 22),
				PackedVector2Array([Vector2(19, 5), Vector2(16, 11), Vector2(22, 15), Vector2(17, 20), Vector2(23, 24), Vector2(18, 29), Vector2(21, 34)])],
				"dots": []})
		20:  # ink block option A "Gota de tinta": a teardrop with a highlight arc and a splash ring under it
			var drop := _qcurve(Vector2(20, 5), Vector2(8, 22), Vector2(12, 30), 8)
			drop.append_array(_qcurve(Vector2(12, 30), Vector2(20, 37), Vector2(28, 30), 8).slice(1))
			drop.append_array(_qcurve(Vector2(28, 30), Vector2(32, 22), Vector2(20, 5), 8).slice(1))
			return _bbox_of({"strokes": [drop, _qcurve(Vector2(15, 24), Vector2(15, 29), Vector2(19, 31), 6)], "dots": []})
		21:  # ink block option B "Pincel": a brush with a dab of paint on its tip
			return _bbox_of({"strokes": [PackedVector2Array([Vector2(33, 5), Vector2(15, 24)]), PackedVector2Array([Vector2(36, 8), Vector2(18, 27)]),
				PackedVector2Array([Vector2(33, 5), Vector2(36, 8)]),
				_qcurve(Vector2(15, 24), Vector2(7, 24), Vector2(6, 33), 8), _qcurve(Vector2(6, 33), Vector2(14, 33), Vector2(18, 27), 8)],
				"dots": [Vector3(9, 31, 1.8)]})
		22:  # ink block option C "Mancha com respingos" (creator's pick, redrawn so it never reads as an eye): one lumpy splat
			# with a spiky splash arm and drops flying off it; no inner ring, no centre dot
			var splat := PackedVector2Array()
			for k in 41:
				var ang := TAU * float(k) / 40.0
				var rr := 8.5 + 2.6 * sin(3.0 * ang + 0.7) + 1.6 * sin(5.0 * ang + 2.1) + 3.8 * pow(maxf(0.0, cos(ang - 0.6)), 6.0)
				splat.append(Vector2(19.0 + cos(ang) * rr, 22.0 + sin(ang) * rr * 0.92))
			return _bbox_of({"strokes": [splat, PackedVector2Array([Vector2(27, 14), Vector2(35, 8)]), PackedVector2Array([Vector2(12, 31), Vector2(7, 37)])],
				"dots": [Vector3(35, 8, 2.1), Vector3(7, 37, 2.0), Vector3(33, 31, 2.6), Vector3(6, 11, 2.2)]})
		23:  # metal block (creator's pick A "Bigorna"): an anvil with its horn, waist and foot, and the light on the face
			return _bbox_of({"strokes": [PackedVector2Array([Vector2(4, 14), Vector2(12, 14), Vector2(13, 11), Vector2(34, 11), Vector2(30, 19),
				Vector2(24, 21), Vector2(25, 28), Vector2(33, 33), Vector2(7, 33), Vector2(15, 28), Vector2(16, 21), Vector2(10, 19), Vector2(4, 14)]),
				PackedVector2Array([Vector2(15, 14), Vector2(29, 14)])], "dots": []})
		24:  # chameleon block: its curled tail, thick at the rump and wound into a spiral, with three notches of its crest
			var tail := PackedVector2Array([Vector2(37, 6), Vector2(33, 7.5)])
			for k in 45:
				var u := float(k) / 44.0
				var ta := -0.95 + u * 12.2
				tail.append(Vector2(18.5, 22.5) + Vector2(cos(ta), sin(ta)) * lerpf(16.0, 1.6, pow(u, 0.86)))
			return _bbox_of({"strokes": [tail, PackedVector2Array([Vector2(35, 21), Vector2(38, 22.5)]), PackedVector2Array([Vector2(32, 30), Vector2(35, 32.5)]),
				PackedVector2Array([Vector2(25, 36), Vector2(27, 39)])], "dots": []})
		LOTUS_GLYPH:  # lotus (Set Drumming emblem): the five petals and the stem of the stone's flower
			var st: Array = []
			for p: Vector3 in [Vector3(20, 4, 6.5), Vector3(10, 9, 5), Vector3(30, 9, 5), Vector3(3, 19, 4.5), Vector3(37, 19, 4.5)]:
				var foot := Vector2(20, 28)
				var tip := Vector2(p.x, p.y)
				var belly := foot.lerp(tip, 0.55)
				var wide := (tip - foot).normalized().orthogonal() * p.z
				var petal := _qcurve(foot, belly + wide, tip, 8)
				petal.append_array(_qcurve(tip, belly - wide, foot, 8).slice(1))
				st.append(petal)
			st.append(PackedVector2Array([Vector2(20, 28), Vector2(20, 37)]))
			return _bbox_of({"strokes": st, "dots": []})
	return {}


## Bounding box of a glyph from its own points.
static func _bbox_of(g: Dictionary) -> Dictionary:
	var r := Rect2()
	var first := true
	for st in g.strokes:
		for p in st:
			if first:
				r = Rect2(p, Vector2.ZERO)
				first = false
			else:
				r = r.expand(p)
	for d in g.dots:
		r = r.expand(Vector2(d.x - d.z, d.y - d.z)).expand(Vector2(d.x + d.z, d.y + d.z))
	g["bbox"] = r
	return g


## A pencil line that boils: points are resampled every ~2 units and nudged by summed sines whose phase jumps
## 8 times a second (the study's 3-seed line boil), never by hashed noise.
## Below `cut` (y on `ci`) the line takes the colour `low`.
func _hudb_stroke(ci: Control, pts: PackedVector2Array, xf: Callable, col: Color, w: float, boil: int, cut := INF, low := Color.WHITE) -> void:
	var out := PackedVector2Array()
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var n := maxi(1, int(a.distance_to(b) / 2.0))
		for j in n:
			out.append(a.lerp(b, float(j) / float(n)))
	out.append(pts[pts.size() - 1])
	var ph := float(boil) * 2.1
	for k in out.size():
		var p := out[k]
		out[k] = xf.call(p + Vector2(sin(p.y * 0.55 + ph) + sin(p.y * 1.3 - ph * 1.7),
			cos(p.x * 0.6 - ph) + sin(p.x * 1.1 + ph * 1.3)) * 0.22)
	if cut == INF:
		ci.draw_polyline(out, col, w, true)
	else:
		var cols := PackedColorArray()
		for p in out:
			cols.append(low if p.y > cut else col)
		ci.draw_polyline_colors(out, cols, w, true)
	if pts[0].distance_to(pts[pts.size() - 1]) > 0.01:
		for p: Vector2 in [out[0], out[out.size() - 1]]:
			ci.draw_circle(p, w * 0.5, low if p.y > cut else col, true, -1.0, true)


func _draw_hudb_glyph(ci: Control, c: Vector2, sym: int, size: float, col: Color, boil: int) -> void:
	var g := _hudb_glyph(sym)
	if g.is_empty():
		Ui.draw_symbol(ci, c, sym, size * 0.3, col, Color("3a1c18"))
		return
	_draw_glyph_strokes(ci, c, g, size, col, boil)


## Draws one glyph dictionary (strokes + dots) centred on `c`, scaled so its 40-unit box is `size` px.
func _draw_glyph_strokes(ci: Control, c: Vector2, g: Dictionary, size: float, col: Color, boil: int, cut := INF, low := Color.WHITE) -> void:
	var k := size / 40.0
	var bc: Vector2 = (_bbox_of(g).bbox as Rect2).get_center()
	var w := 2.6 * k
	for pass_i in 2:
		var off := Vector2(1.5, 1.5) if pass_i == 0 else Vector2.ZERO
		var pc := Color("3a1c18") if pass_i == 0 else col
		var xf := func(p: Vector2) -> Vector2: return c + off + (p - bc) * k
		for st in g.strokes:
			_hudb_stroke(ci, st, xf, pc, w, boil, cut if pass_i == 1 else INF, low)
		for d in g.dots:
			ci.draw_circle(c + off + (Vector2(d.x, d.y) - bc) * k, d.z * k, pc, true, -1.0, true)


## Anubis spells: the card / info emblem is the spell's own glyph (mummy, 3 loops, ankh, scales); Ra stays on
## its charge-symbol glyphs.
const SPELL_GLYPH_IDS := {"mummy_path": 11, "linen_wrap": 13, "ankh_return": 14, "duat_flames": 15, "pull_strings": 14}


## The lotus stone is white with a blue flower: cream ink is lost on its colour, so there the emblem is blue
## (creator, 2026-12-26: "A", docs/art-previews/carta-batucada-2026-12-26).
const LOTUS := 5
const LOTUS_GLYPH := 25
const LOTUS_INK := Color("2c57a0")


## Ink of a spell emblem over the colour of its symbol.
func _spell_ink(sid: String, col: Color) -> Color:
	var cream := col.is_equal_approx(Color(HUDB_CREAM, col.a))
	return Color(LOTUS_INK, col.a) if cream and int(Data.spell_def(sid).symbol) == LOTUS else col


## `cut`: y on `ci` where the symbol's colour begins (a card still charging); all of the emblem lies on it by default.
func _draw_spell_emblem(ci: Control, c: Vector2, sid: String, size: float, col: Color, boil: int, cut := -INF) -> void:
	var gid := LOTUS_GLYPH if sid == "drumming" else int(SPELL_GLYPH_IDS.get(sid, -1))
	if gid >= 0:
		_draw_glyph_strokes(ci, c, _hudb_glyph(gid), size, col, boil, cut, _spell_ink(sid, col))
	else:
		_draw_hudb_glyph(ci, c, int(Data.spell_def(sid).symbol), size, col, boil)


## One spell card of the left pillar, drawn by its own child DrawBox inside `left_pillar` (local centre
## (SPELL_X, SPELL_Y0); the child is placed at y = i * SPELL_DY so the screen position is the same as before).
func _draw_spell_card(ci: Control, i: int) -> void:
	var boil := int(time / maxf(0.05, Engine.time_scale) * 8.0) % 3
	var sid: String = spells.order[i]
	var sym := int(Data.spell_def(sid).symbol)
	var c := Vector2(SPELL_X, SPELL_Y0)
	var charge := spells.get_charge(sid)
	var cd := spells.get_cooldown(sid)
	var ready := spells.is_ready(sid)
	var lv := spells.get_level(sid)
	var pulse: float = float(spell_pulse[i])
	# elastic lean when the spell wakes (drawn around the card centre, which becomes the local origin)
	var tilt_ang: float = 0.0 if Settings.reduce_motion() else sin(spell_tilt[i] * PI * 2.0) * 0.12 * absf(spell_tilt[i])
	if absf(tilt_ang) > 0.001:
		ci.draw_set_transform(c, tilt_ang, Vector2.ONE)
		c = Vector2.ZERO
	var sc := 1.0 + pulse * 0.1 + (0.035 * sin(time * 4.0) if (ready and not Settings.reduce_motion()) else 0.0)
	var side := SPELL_CARD * sc
	var full := side * 240.0 / 176.0          # the baked canvas carries a 16 px margin around the card
	var dst := Rect2(c - Vector2(full, full) * 0.5, Vector2(full, full))
	var card := Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side))
	ci.draw_texture_rect(_hudb("card_shadow_%d" % i), Rect2(dst.position + Vector2(2, 3), dst.size), false)
	ci.draw_texture_rect(_hudb("card_paper_%d" % i), dst, false, Color("8d8597"))
	ci.draw_texture_rect(_hudb("card_hatch_%d" % i), dst, false, Color(1, 1, 1, 0.55))
	# the stone's colour rises from the bottom with the charge (study: clip-path inset from the top)
	var fill := 1.0 if ready else clampf(charge / 100.0, 0.0, 1.0)
	var ink_cut := INF
	if fill > 0.0:
		var cut := card.position.y + card.size.y * (1.0 - fill)   # top of the colour, in screen px
		if fill >= 1.0:
			cut = dst.position.y
		ink_cut = cut
		var frac := (cut - dst.position.y) / dst.size.y
		var src := Rect2(0.0, 240.0 * frac, 240.0, 240.0 * (1.0 - frac))
		ci.draw_texture_rect_region(_hudb("card_paper_%d" % i), Rect2(dst.position.x, cut, dst.size.x, dst.end.y - cut),
			src, _sym_color(sym))
		if fill > 0.04 and fill < 0.99:
			# the meniscus: a cream wave rides the top of the charge (blue on the white of the lotus)
			var wave_pts := PackedVector2Array()
			for k in 9:
				var u := float(k) / 8.0
				var wx := lerpf(card.position.x + 6.0, card.end.x - 6.0, u)
				var wy := cut + (0.0 if Settings.reduce_motion() else sin(u * TAU * 1.5 + time * 7.0 + float(i)) * 2.0)
				wave_pts.append(Vector2(wx, wy))
			ci.draw_polyline(wave_pts, _spell_ink(sid, Color(HUDB_CREAM, 0.72)), 2.2, true)
	var halo_col := Color(1, 1, 1, 1)
	if ready:
		halo_col = Color(1.0, 0.92, 0.6, 0.75 + 0.25 * sin(time * 5.0))
	ci.draw_texture_rect(_hudb("card_halo_%d_%d" % [i, boil]), dst, false, halo_col)
	if cd <= 0.0:
		var gcol: Color = Color("fbe9d2") if (ready or charge > 0.0) else Color("fbe9d2", 0.85)
		if _is_anubis_spell(sid) or sid in ["drumming", "pull_strings", "free_strings", "set_puppet", "taut_string"]:
			_draw_spell_emblem(ci, c, sid, 58.0 * sc, gcol, boil, ink_cut)
		else:
			_draw_hudb_glyph(ci, c, sym, 56.0 * sc, gcol, boil)
	for p in lv:
		var pc := c + Vector2(-12.0 + float(p) * 12.0, side * 0.5 + 12.0)
		ci.draw_circle(pc + Vector2(1, 1), 4.5, Color("3a1c18"), true, -1.0, true)
		ci.draw_circle(pc, 4.0, Color("fbe9d2"), true, -1.0, true)
	if cd > 0.0:
		# cooling down: a sepia wash on the same deckled paper, the seconds in cream with the sepia drop
		ci.draw_texture_rect(_hudb("card_paper_%d" % i), dst, false, Color(0.23, 0.11, 0.09, 0.9))
		var txt := "%ds" % int(ceil(cd))
		ci.draw_string(Ui.font("num"), c + Vector2(-34, 13.5), txt, HORIZONTAL_ALIGNMENT_CENTER, 68, 32, Color("3a1c18"))
		ci.draw_string(Ui.font("num"), c + Vector2(-35.5, 12), txt, HORIZONTAL_ALIGNMENT_CENTER, 68, 32, Color("fbe9d2"))
	if seal_blocking():
		# negative seal block: the sealed spell cards carry the seal overlay (3 visual options: --seal-spellfx=A|B|C)
		_draw_spell_seal(ci, c, side, i)
	var rb: float = float(spell_ready_burst[i])
	if rb > 0.0:
		var rk := 1.0 - rb
		var rad := side * (0.52 + 0.42 * (1.0 - pow(1.0 - rk, 3.0)))
		var ring_col := Color(_sym_color(sym).lightened(0.4), rb * 0.85 * maxf(0.4, Settings.flash_scale()))
		ci.draw_arc(c, rad, 0.0, TAU, 36, ring_col, 4.5 * rb, true)
	if absf(tilt_ang) > 0.001:
		ci.draw_set_transform(Vector2.ZERO)


## Round clay bulla stamp drawn over a sealed spell card (rings + shen bar + boss in pressed dark clay, optional cracks).
func _draw_clay_seal(ci: Control, c: Vector2, r: float, seed_i: float, cracks := 0.0) -> void:
	ci.draw_circle(c + Vector2(r * 0.07, r * 0.11), r * 1.02, Color(0.08, 0.05, 0.03, 0.35))
	var pts := PackedVector2Array()
	var n := 22
	for k in n:
		var a := TAU * float(k) / float(n)
		var rr := r * (1.0 + 0.055 * sin(a * 3.0 + seed_i * 1.7) + 0.03 * sin(a * 5.0 + seed_i * 2.3))
		pts.append(c + Vector2(cos(a) * rr, sin(a) * rr))
	ci.draw_colored_polygon(pts, Color(0.70, 0.48, 0.30))
	ci.draw_arc(c, r * 0.94, PI * 0.15, PI * 0.85, 18, Color(0.42, 0.27, 0.15, 0.55), r * 0.10, true)
	ci.draw_arc(c, r * 0.90, PI * 1.05, PI * 1.85, 18, Color(0.90, 0.68, 0.46, 0.55), r * 0.08, true)
	var ink := Color(0.30, 0.18, 0.09, 0.92)
	ci.draw_arc(c, r * 0.62, 0.0, TAU, 28, ink, maxf(2.0, r * 0.10), true)
	ci.draw_arc(c + Vector2(0, -r * 0.10), r * 0.32, 0.0, TAU, 22, ink, maxf(1.8, r * 0.09), true)
	ci.draw_line(c + Vector2(-r * 0.34, r * 0.36), c + Vector2(r * 0.34, r * 0.36), ink, maxf(2.2, r * 0.11), true)
	ci.draw_circle(c + Vector2(0, -r * 0.10), r * 0.11, ink)
	if cracks > 0.0:
		for k in 3:
			var a0 := seed_i * 1.3 + float(k) * 2.1
			var p := c + Vector2(cos(a0), sin(a0)) * r * 0.55
			var pv := PackedVector2Array([p])
			for j in 4:
				var aa := a0 + 0.35 * sin(float(j) * 2.2 + seed_i + float(k))
				p += Vector2(cos(aa), sin(aa)) * r * 0.16
				pv.append(p)
			ci.draw_polyline(pv, Color(0.16, 0.09, 0.05, 0.85 * cracks), maxf(1.6, r * 0.07), true)


## Seal overlay drawn on every spell card while a negative seal block is on the board. Three visual options
## (creator's pick pending, --seal-spellfx=A|B|C): 0 = clay bulla seal on the dimmed card, 1 = crossed hemp ropes +
## clay seal, 2 = cracked clay plate covering the face with the bulla stamp pressed into it.
func _draw_spell_seal(ci: Control, c: Vector2, side: float, i: int) -> void:
	var full := side * 240.0 / 176.0
	var dst := Rect2(c - Vector2(full, full) * 0.5, Vector2(full, full))
	var seed_i := float(i) * 1.7 + 0.6
	var shake := Vector2.ZERO
	if seal_deny_t > 0.0 and not Settings.reduce_motion():
		shake = Vector2(sin(seal_deny_t * 70.0) * 4.0 * seal_deny_t, 0.0)
	var cc := c + shake
	match seal_opt_spellfx:
		0:
			# A "Lacre de argila no centro": the card dims to a clay-brown shadow and a round clay bulla seals its centre
			ci.draw_texture_rect(_hudb("card_paper_%d" % i), Rect2(dst.position + shake, dst.size), false, Color(0.22, 0.15, 0.11, 0.80))
			_draw_clay_seal(ci, cc, side * 0.30, seed_i, 0.8)
		1:
			# B "Cordas cruzadas + lacre": the block's crossed hemp ropes run over the dimmed card and the bulla sits on top
			ci.draw_texture_rect(_hudb("card_paper_%d" % i), Rect2(dst.position + shake, dst.size), false, Color(0.24, 0.16, 0.12, 0.62))
			var bw := side * 0.13
			for horiz in [true, false]:
				var r: Rect2 = Rect2(cc.x - side * 0.46, cc.y - bw, side * 0.92, bw * 2.0) if horiz else Rect2(cc.x - bw, cc.y - side * 0.46, bw * 2.0, side * 0.92)
				ci.draw_rect(r, Color(0.58, 0.44, 0.26))
				var n := 7
				for k in n:
					var u := (float(k) + 0.5) / float(n)
					if horiz:
						var x := r.position.x + u * r.size.x
						ci.draw_line(Vector2(x - 4.0, r.position.y + 2.0), Vector2(x + 4.0, r.end.y - 2.0), Color(0.36, 0.25, 0.13, 0.75), 2.2, true)
					else:
						var y := r.position.y + u * r.size.y
						ci.draw_line(Vector2(r.position.x + 2.0, y - 4.0), Vector2(r.end.x - 2.0, y + 4.0), Color(0.36, 0.25, 0.13, 0.75), 2.2, true)
				ci.draw_rect(r, Color(0.30, 0.20, 0.10, 0.75), false, 2.4)
			_draw_clay_seal(ci, cc, side * 0.28, seed_i, 0.7)
		_:
			# C "Ícone petrificado": a lumpy cracked clay plate covers the whole face with the bulla stamp pressed into it
			var r2 := side * 0.46
			var pts := PackedVector2Array()
			for k in 28:
				var a := TAU * float(k) / 28.0
				var q := 1.0 + 0.05 * sin(a * 4.0 + seed_i) + 0.035 * sin(a * 7.0 + seed_i * 2.0) - 0.10 * pow(absf(cos(a)), 8.0) - 0.10 * pow(absf(sin(a)), 8.0)
				pts.append(cc + Vector2(cos(a), sin(a)) * r2 * q)
			ci.draw_colored_polygon(pts, Color(0.62, 0.42, 0.26))
			ci.draw_arc(cc, r2 * 0.86, PI * 1.1, PI * 1.9, 16, Color(0.84, 0.62, 0.40, 0.55), side * 0.035, true)
			ci.draw_arc(cc, r2 * 0.88, PI * 0.1, PI * 0.9, 16, Color(0.30, 0.19, 0.10, 0.60), side * 0.045, true)
			var ink := Color(0.29, 0.18, 0.09, 0.92)
			ci.draw_arc(cc, side * 0.25, 0.0, TAU, 28, ink, side * 0.045, true)
			ci.draw_arc(cc + Vector2(0, -side * 0.03), side * 0.13, 0.0, TAU, 22, ink, side * 0.040, true)
			ci.draw_line(cc + Vector2(-side * 0.14, side * 0.15), cc + Vector2(side * 0.14, side * 0.15), ink, side * 0.045, true)
			ci.draw_circle(cc + Vector2(0, -side * 0.03), side * 0.045, ink)
			for k in 5:
				var a0 := seed_i + float(k) * TAU / 5.0 + 0.3
				var p := cc + Vector2(cos(a0), sin(a0)) * side * 0.42
				var pv := PackedVector2Array([p])
				for j in 4:
					var aa := a0 + 0.35 * sin(float(j) * 2.1 + float(k) * 1.3 + seed_i)
					p += Vector2(cos(aa), sin(aa)) * side * 0.055
					pv.append(p)
				ci.draw_polyline(pv, Color(0.16, 0.09, 0.05, 0.88), maxf(2.0, side * 0.03), true)


func _on_left_pillar_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var best := -1
		var best_d := 64.0
		for i in spells.order.size():
			var cy := SPELL_Y0 + float(i) * SPELL_DY
			var d := absf(ev.position.y - cy)
			if d < best_d:
				best_d = d
				best = i
		if best >= 0:
			_begin_spell_aim(spells.order[best])


## Right pillar = the raise control (rework, creator 2026-12-18: "not just arrows, easier to understand"). It reads as
## a lever: a carved rail with a round handle at its foot that carries the "push the stack up" sign (an arrow over a
## row of stones) and the caption PUSH UP. Idle: the handle nudges upward and light flows up the rail. Swiping up:
## the handle follows the finger up the rail and the rail fills gold under it; every 55 px up raises one row, sends
## a ghost row of stones up the rail and snaps the handle back. Holding still does nothing (creator, 2026-12-19:
## swipe only, no hold-to-raise button).
var rp_y := -1.0          # finger y while dragging (pillar local), -1 when not
var rp_pulse := 0.0       # 1 → 0 after a raise
var rp_handle := 0.0      # drawn handle offset above its rest (px), eased toward the finger
var rp_motes: Array = []
const RP_X := 58.0             # centre of the visible right pillar face
const RP_TOP := 262.0          # rail top (pillar local)
const RP_BOT := 600.0          # handle rest centre
const RP_R := 40.0             # handle radius (same disc as the spell buttons)


func _rp_sign(ci: Control, c: Vector2, s: float, col: Color, a: float) -> void:
	# "push the stack up": three stones in a row with an arrow rising out of them
	var stones := [Color("e2603c"), Color("f2b04a"), Color("45c2b9")]
	for k in 3:
		var o := c + Vector2((k - 1) * 13.0 * s - 6.0 * s, 6.0 * s)
		ci.draw_rect(Rect2(o, Vector2(12.0, 12.0) * s), Color(stones[k], a))
		ci.draw_rect(Rect2(o, Vector2(12.0, 12.0) * s), Color(0.15, 0.06, 0.12, a), false, 1.5)
	var tip := c + Vector2(0, -24.0 * s)
	ci.draw_colored_polygon(PackedVector2Array([tip, c + Vector2(12.0 * s, -10.0 * s), c + Vector2(4.5 * s, -10.0 * s),
		c + Vector2(4.5 * s, 1.0 * s), c + Vector2(-4.5 * s, 1.0 * s), c + Vector2(-4.5 * s, -10.0 * s),
		c + Vector2(-12.0 * s, -10.0 * s)]), Color(col, a))


func _draw_right_pillar(ci: Control) -> void:
	var rd := get_process_delta_time() / maxf(0.05, Engine.time_scale)
	rp_pulse = maxf(0.0, rp_pulse - rd * 2.2)
	var holding := float(right_pillar.get_meta("y0")) >= 0.0 and rp_y >= 0.0
	var travel := RP_BOT - RP_TOP - RP_R
	var want := 0.0
	if holding:
		want = clampf(RP_BOT - rp_y, 0.0, travel)
	else:
		# idle hint: a short upward nudge every 2.4 s
		var ph := fmod(time / maxf(0.05, Engine.time_scale), 2.4)
		want = 16.0 * sin(PI * clampf(ph / 0.5, 0.0, 1.0)) if ph < 0.5 else 0.0
	rp_handle = lerpf(rp_handle, want, clampf(rd * (22.0 if holding else 9.0), 0.0, 1.0))
	var hc := Vector2(RP_X, RP_BOT - rp_handle)
	# the rail
	var rail := Rect2(RP_X - 15.0, RP_TOP - 15.0, 30.0, RP_BOT - RP_TOP + 30.0)
	ci.draw_rect(rail.grow(4.0), Color("542e27"))
	ci.draw_rect(rail.grow(2.0), Color("ffca75"))
	ci.draw_rect(rail, Color("270f22"))
	ci.draw_rect(Rect2(rail.position, Vector2(rail.size.x, 6.0)), Color(0, 0, 0, 0.35))
	# gold fill under the handle while pushing
	if rp_handle > 1.0:
		var fill_a := 0.95 if holding else 0.5
		var fr := Rect2(RP_X - 11.0, hc.y, 22.0, RP_BOT + 11.0 - hc.y)
		ci.draw_rect(fr, Color(Nilo.GOLD, fill_a))
		ci.draw_rect(Rect2(fr.position + Vector2(5.0, 0.0), Vector2(5.0, fr.size.y)), Color(1.0, 0.96, 0.82, 0.6 * fill_a))
	# light flowing up the rail: small cream chevrons climbing toward the top
	var flow := fmod(time * 0.9 / maxf(0.05, Engine.time_scale), 1.0)
	for k in 5:
		var fk := fmod(float(k) / 5.0 + flow, 1.0)
		var cy := lerpf(hc.y - RP_R - 10.0, RP_TOP + 4.0, fk)
		if cy > hc.y - RP_R - 8.0:
			continue
		var al := 0.55 * sin(PI * fk)
		var w := 8.0
		ci.draw_polyline(PackedVector2Array([Vector2(RP_X - w, cy + 5.0), Vector2(RP_X, cy - 3.0), Vector2(RP_X + w, cy + 5.0)]),
			Color(1.0, 0.86, 0.58, al), 3.0, true)
	# the rail head: where the stack goes (a stone row sign, dim)
	_rp_sign(ci, Vector2(RP_X, RP_TOP - 40.0), 1.0, Color("ffe3a5"), 0.7 + 0.3 * rp_pulse)
	# ghost row thrown up the rail on each raise
	if rp_pulse > 0.0:
		var gy := lerpf(RP_BOT - 30.0, RP_TOP - 10.0, 1.0 - rp_pulse)
		_rp_sign(ci, Vector2(RP_X, gy), 1.1, Color.WHITE, rp_pulse)
	# the handle: the spell-button disc (gold lip, plum face, gold ring) with the sign on it
	var r := RP_R + 3.0 * rp_pulse
	ci.draw_circle(hc + Vector2(0, 6), r + 1.0, Color("f1b344"))
	ci.draw_circle(hc + Vector2(0, 5), r, Color("270f22"))
	ci.draw_circle(hc, r + 2.0, Color("542e27"))
	ci.draw_circle(hc, r, Color("ffca75"))
	ci.draw_circle(hc, r - 5.0, Color("382532").lerp(Color("6a3b2c"), 0.6 * rp_pulse))
	if holding:
		ci.draw_arc(hc, r + 6.0, 0, TAU, 44, Color(1.0, 0.86, 0.5, 0.45), 5.0, true)
	_rp_sign(ci, hc + Vector2(0, 4), 1.0, Color("ffefbd"), 1.0)
	# caption under the rail
	var fnt := Ui.font("num")
	var cap := tr("HUD_RAISE")
	var cw := fnt.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var tag := Rect2(RP_X - cw * 0.5 - 10.0, RP_BOT + RP_R + 16.0, cw + 20.0, 32.0)
	ci.draw_rect(tag, Color("30222bee"))
	ci.draw_rect(tag, Color(Nilo.GOLD, 0.7), false, 1.5)
	ci.draw_string(fnt, tag.position + Vector2(10.0, 24.0), cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("fff0ca"))
	# sand motes
	var i := 0
	while i < rp_motes.size():
		var m = rp_motes[i]
		m.life -= rd
		if m.life <= 0.0:
			rp_motes.remove_at(i)
			continue
		m.p += m.v * rd
		m.v.x *= 1.0 - 2.0 * rd
		var a: float = clampf(m.life / m.max, 0.0, 1.0)
		ci.draw_circle(m.p, m.r * (0.5 + 0.5 * a), Color(1.0, 0.85, 0.5, a))
		i += 1
	if holding and randf() < 0.5:
		_rp_mote(hc + Vector2(randf_range(-20, 20), -RP_R), Vector2(randf_range(-20, 20), randf_range(-260, -140)))
	# the burst at the rail head after a raise
	if rp_pulse > 0.0 and rp_pulse < 0.5:
		var k2 := 1.0 - rp_pulse / 0.5
		ci.draw_arc(Vector2(RP_X, RP_TOP - 34.0), 14.0 + 40.0 * k2, 0.0, TAU, 32, Color(1.0, 0.9, 0.6, 1.0 - k2), 4.0, true)


func _rp_mote(at: Vector2, v: Vector2) -> void:
	if rp_motes.size() < 80:
		var life := randf_range(0.4, 0.75)
		rp_motes.append({"p": at, "v": v, "life": life, "max": life, "r": randf_range(1.8, 3.4)})


func _pillar_raise() -> bool:
	if tutorial != null and not tutorial.can_raise():
		return false
	if not board.raise_now():
		return false
	if tutorial != null:
		tutorial.raised()
	score += 1
	cards.on_raise()
	pylon_glow = 1.0
	rp_pulse = 1.0
	for k in 18:
		_rp_mote(Vector2(RP_X + randf_range(-26, 26), RP_TOP - 34.0 + randf_range(-10, 30)), Vector2(randf_range(-120, 120), randf_range(-240, -60)))
	_sfx("raise", randf_range(0.9, 1.1), -4.0)
	_shake(0.08)
	return true


func _on_right_pillar_input(ev: InputEvent) -> void:
	if paused or game_over or choosing_upgrade or boss_locked() or spells.aiming_spell != "":
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		right_pillar.set_meta("y0", ev.position.y if ev.pressed else -1.0)
		rp_y = ev.position.y if ev.pressed else -1.0
	elif ev is InputEventMouseMotion and float(right_pillar.get_meta("y0")) >= 0.0:
		rp_y = ev.position.y
		if float(right_pillar.get_meta("y0")) - ev.position.y > 55.0:
			right_pillar.set_meta("y0", ev.position.y)
			_pillar_raise()


## Probe helper: simulate a finger dragging up the pillar (pillar-local y), then lift.
func demo_pillar_drag(y_from: float, y_to: float, dur: float) -> void:
	right_pillar.set_meta("y0", y_from)
	var steps := int(dur * 60.0)
	for k in steps + 1:
		var y := lerpf(y_from, y_to, float(k) / steps)
		rp_y = y
		if float(right_pillar.get_meta("y0")) - y > 55.0:
			right_pillar.set_meta("y0", y)
			if board.raise_now():
				score += 1
				rp_pulse = 1.0
				for j in 18:
					_rp_mote(Vector2(RP_X + randf_range(-26, 26), RP_TOP - 34.0 + randf_range(-10, 30)), Vector2(randf_range(-120, 120), randf_range(-240, -60)))
		await get_tree().process_frame
	right_pillar.set_meta("y0", -1.0)
	rp_y = -1.0


func _draw_aim_overlay(ci: Control) -> void:
	var sid := spells.aiming_spell
	if sid == "":
		return
	ci.draw_rect(Rect2(0.0, -layout_y, 720.0, ci.size.y + layout_y), Color(0.04, 0.02, 0.06, 0.3))
	var frac := clampf(spells.aim_time_left / Data.SPELL_SLOWMO_TIME, 0.0, 1.0)
	_draw_aim_seal(ci, frac, int(Data.spell_def(sid).symbol))
	if sid == "sun_beam":
		# the 3D sun (spell_fx) is the cursor; here only a soft lane under it and the swipe-down hint
		# lane and swipe arrow over exactly the columns the beam will burn (2 at levels 2-3), arrow centred on them
		var span: Array = spells.sun_beam_cols(sun_beam_col).cols
		var sx := BOARD_POS.x + float(span[0]) * Board.CELL
		var sw := span.size() * Board.CELL
		for k in 8:
			var a := 0.1 * (1.0 - float(k) / 8.0)
			ci.draw_rect(Rect2(sx, BOARD_POS.y + k * Board.ROWS * Board.CELL / 8.0, sw, Board.ROWS * Board.CELL / 8.0), Color(1.0, 0.82, 0.45, a))
		var cx := sx + sw * 0.5
		var hy := BOARD_POS.y + 150.0 + fmod(time * 4.0 / maxf(0.05, Engine.time_scale), 1.0) * 60.0
		for k in 3:
			var y := hy + k * 22.0
			ci.draw_polyline(PackedVector2Array([Vector2(cx - 18, y), Vector2(cx, y + 14), Vector2(cx + 18, y)]), Color(1.0, 0.9, 0.6, 0.7 - k * 0.2), 5.0, true)
	elif sid == "line_cut":
		var ink_frac := clampf(1.0 - spells.ink_used / maxf(0.1, spells.ink_budget), 0.0, 1.0)
		var ink_r := Rect2(BOARD_POS.x + 30.0, BOARD_POS.y + Board.ROWS * Board.CELL + 2.0, (Board.COLS * Board.CELL - 60.0), 8.0)
		ci.draw_rect(ink_r.grow(2.0), Color("1c140f"))
		ci.draw_rect(Rect2(ink_r.position, Vector2(ink_r.size.x * ink_frac, ink_r.size.y)), Color("62b071"))
		ci.draw_rect(Rect2(ink_r.position, Vector2(ink_r.size.x * ink_frac, 2.0)), Color("b8f0c0"))
		for st in aim_strokes:
			if st.size() >= 2:
				ci.draw_polyline(PackedVector2Array(st), Color("ff6b2c"), 10.0, true)
		if aim_points.size() >= 2:
			ci.draw_polyline(PackedVector2Array(aim_points), Color("ffd678"), 10.0, true)
	elif sid == "copy_beat":
		# Set spell 1: picked blocks get a gold ring; the pips above the board show how many are still missing
		var need := spells.copy_beat_target_count()
		copy_beat_pick = copy_beat_pick.filter(func(b): return board.set_block_cell(b).x >= 0)
		for i in copy_beat_pick.size():
			_draw_pick_mark(ci, copy_beat_pick[i], float(i))
		for i in need:
			var px := BOARD_POS.x + float(Board.COLS) * Board.CELL * 0.5 - float(need - 1) * 14.0 + float(i) * 28.0
			var py := BOARD_POS.y - 18.0
			ci.draw_circle(Vector2(px, py), 8.0,
				Color(1.0, 0.86, 0.5) if i < copy_beat_pick.size() else Color(0.25, 0.16, 0.12, 0.85))
	elif sid == "pull_strings" or sid == "taut_string":
		var picks: Array = pull_strings_pick if sid == "pull_strings" else taut_string_pick
		for i in picks.size():
			# the open end of a string still waiting for its pair keeps the ring
			_draw_pick_mark(ci, picks[i], 0.0, sid == "taut_string" and i == picks.size() - 1 and picks.size() % 2 == 1)
	elif sid == "mummy_path":
		# Anubis spell 1: picked blocks get a gold ring; the pips above the board show how many are still missing
		var need := spells.mummy_target_count()
		for i in mummy_pick.size():
			_draw_pick_mark(ci, mummy_pick[i], float(i))
		for i in need:
			var px := BOARD_POS.x + float(Board.COLS) * Board.CELL * 0.5 - float(need - 1) * 14.0 + float(i) * 28.0
			var py := BOARD_POS.y - 18.0
			ci.draw_circle(Vector2(px, py), 8.0,
				Color(1.0, 0.86, 0.5) if i < mummy_pick.size() else Color(0.25, 0.16, 0.12, 0.85))
	else:
		# Stencil hint for the drawing spells (Ra: triangle / X; Anubis: 3 loops / ankh / scales): the same
		# geometry the grader uses.
		var mid := BOARD_POS + Vector2(Board.COLS * Board.CELL * 0.5, Board.ROWS * Board.CELL * 0.5)
		var stencil_col := Color(1.0, 0.85, 0.4, 0.55)
		if sid == "light_burst":
			stencil_col = Color(0.45, 0.78, 1.0, 0.55)
		elif sid == "linen_wrap":
			stencil_col = Color(0.98, 0.92, 0.78, 0.62)
		elif sid == "ankh_return":
			stencil_col = Color(0.9, 0.76, 1.0, 0.62)
		elif sid == "duat_flames":
			stencil_col = Color(0.4, 0.66, 1.0, 0.64)
		for seg in SpellCtrl.stencil_segments(sid):
			ci.draw_line(mid + seg[0], mid + seg[1], stencil_col, 5.0, true)
		for st in aim_strokes:
			if st.size() >= 2:
				ci.draw_polyline(PackedVector2Array(st), Color("ffd678"), 8.0, true)
		if aim_points.size() >= 2:
			ci.draw_polyline(PackedVector2Array(aim_points), Color("ffd678"), 8.0, true)


## Where the picked block is on the screen right now (empty when it left the board).
func pick_mark_rect(b) -> Rect2:
	var p: Vector2i = board.set_block_cell(b)
	if p.x < 0:
		return Rect2()
	return Rect2(BOARD_POS + board.visual_pos(p.y, p.x, b), Vector2(Board.CELL, Board.CELL))


## Gold frame of a block picked during the aim. It stays on the block itself: the stack keeps rising in the slow motion, and
## the block may also be falling or trading places.
func _draw_pick_mark(ci: Control, b, phase: float, ring := true) -> void:
	var rc := pick_mark_rect(b)
	if not rc.has_area():
		return
	ci.draw_rect(rc.grow(-2.0), Color(1.0, 0.84, 0.45, 0.30))
	ci.draw_rect(rc.grow(-2.0), Color(1.0, 0.9, 0.62, 0.95), false, 5.0)
	if ring:
		ci.draw_arc(rc.get_center(), 25.0 + 3.0 * sin(time * 6.0 + phase), 0.0, TAU, 24, Color(1.0, 0.9, 0.62, 0.85), 3.0, true)


## Colours of the spell's slow-motion seal (creator chose option C, 2026-12-09).
const HUD_GOLD := Color("f2b84a")
const HUD_HOT := Color("fff0c2")
const HUD_STONE := Color("1c140f")
const HUD_RIM := Color("c8902e")
const HUD_RED := Color("e0442a")


func _hud_pulse() -> float:
	return 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 16.0)


func _hud_col(frac: float, c: Color) -> Color:
	return c.lerp(HUD_RED, 0.85 * _hud_pulse()) if frac < 0.25 else c


## The slow-motion seal: the spell's own medallion in the left pillar swells into a carved seal while the slow motion runs.
## A ring of 32 Aten-ray ticks and a four-quarter gold arc drain clockwise from the top; the number of seconds left
## burns in the middle. It sits where the finger already is, so the eye never leaves the spell it is casting.
func _draw_aim_seal(ci: Control, frac: float, symbol: int) -> void:
	var idx := spells.order.find(spells.aiming_spell)
	var c := Vector2(SPELL_X, 220.0 + SPELL_Y0 + SPELL_DY * float(maxi(idx, 0)))
	var last := frac < 0.25
	var gold := _hud_col(frac, HUD_GOLD)
	var R := 60.0
	ci.draw_circle(c + Vector2(0, 4), R + 6.0, Color(0, 0, 0, 0.45))
	if last:
		ci.draw_circle(c, R + 10.0 + 4.0 * _hud_pulse(), Color(0.88, 0.27, 0.16, 0.25))
	ci.draw_circle(c, R + 3.0, HUD_RIM)
	ci.draw_circle(c, R, Color("1a110c"))
	for i in 32:
		var a := -PI * 0.5 + TAU * float(i) / 32.0
		var dir := Vector2(cos(a), sin(a))
		var alive := float(i) / 32.0 < frac
		ci.draw_line(c + dir * (R - 12.0), c + dir * (R - 4.0), gold if alive else Color("3a2818"), 3.0 if i % 8 else 5.0, true)
	ci.draw_arc(c, 34.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 64, Color("6a3e12"), 17.0, true)
	ci.draw_arc(c, 34.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 64, gold, 13.0, true)
	ci.draw_arc(c, 39.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 64, HUD_HOT, 2.0, true)
	for q in 4:
		var qa := -PI * 0.5 + TAU * float(q) / 4.0
		var qd := Vector2(cos(qa), sin(qa))
		ci.draw_line(c + qd * 24.0, c + qd * 44.0, Color("1a110c"), 4.0, true)
	ci.draw_circle(c, 24.0, Color("0e0907"))
	var secs := int(ceil(frac * Data.SPELL_SLOWMO_TIME))
	ci.draw_string(Ui.font("num"), c + Vector2(-20.0, 13.0), str(secs), HORIZONTAL_ALIGNMENT_CENTER, 40, 38, gold)
	Ui.draw_symbol(ci, c + Vector2(0, -R - 14.0), symbol, 9.0, gold, HUD_STONE)


## What the choices of the pause do to the run (scripts/ui/pause_base.gd). Restarting says false when the event has no attempt left: noon
## passed with the pause open, so this run goes on but cannot start over.
func pause_restart() -> bool:
	if event_run != null and not event_run.can_restart():
		return false
	Engine.time_scale = 1.0
	_clear_boss_notice()
	boss_next = ""
	if not stage.is_empty() and event_run == null:
		finalized = true
		Save.stat_add("time_played", _take_time())
		Save.clear_run(true)
		play_stage.emit(String(stage.id), god_id)
		return true
	_finalize_run()
	play_again.emit(god_id, daily or event_run != null)
	return true


## Quitting only suspends the run (creator, 2026-12-21): gold, record and counts wait for its real end.
func pause_quit() -> void:
	_save_run()
	_clear_boss_notice()
	boss_next = ""
	finalized = true
	back_to_menu.emit()


## At once, both ways. What the player touches goes through the screen of the pause, which calls this when its way back ends.
func _toggle_pause() -> void:
	if intro_active or _boss_opening():
		return   # an option intro or a new boss opening owns the input until it ends (tap skips it; it never pauses the game)
	paused = not paused
	board.running = not paused and not choosing_upgrade and not game_over and not counting and spells.ankh_phase == "" and rhythm_game == null
	_refresh_spindrifts()
	callouts.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT   # a ribbon under the pause goes on after it
	if count_layer != null:
		count_layer.hold(paused)
	if paused:
		right_pillar.set_meta("y0", -1.0)
		rp_y = -1.0
		Engine.time_scale = 1.0
		spell_fx.sun_charge_stop()   # the Sun Beam charge bed never keeps playing under the pause slab
		UiSfx.stroke_stop(true)
		UiSfx.play("pause")
		_save_run()
		pause_layer = PauseScreen.open(self)
	else:
		if pause_layer == null or not pause_layer.leaving:
			UiSfx.play("resume")   # the way back has already said it
		_resume_aim()
		if spells.aiming_spell == "sun_beam":
			spell_fx.sun_charge_resume()
		if pause_layer != null:
			var closing := pause_layer
			pause_layer = null
			closing.vanish()


## 14. Achievements unlocked during the run: recorded for the results ribbons; while playing, the name is carved into the
## right pillar (scripts/ui/wall_carving.gd), one at a time.
## Unlocked when the run closes with a summary (free run): nothing over the results — the ribbons show them.
func _on_achievement(d: Dictionary) -> void:
	if staged:
		return             # earned on the loading screen, not in this run
	run_achievements.append(d)
	if _summary_pending or results != null or wall_carving == null or not is_inside_tree() or not wall_carving.is_inside_tree():
		return
	wall_carving.announce(d)


## Removes the carving on the pillar and every one still waiting (called when the summary opens).
func _clear_ach_toasts() -> void:
	if wall_carving != null:
		wall_carving.clear()


## Idle hint: the first horizontal swap of two idle plain stones that makes a match (bottom rows first).
func _find_hint_pair() -> Array:
	var keys: Array = board.line_keys()
	for r in range(Board.ROWS - 1, -1, -1):
		for c in Board.COLS - 1:
			var pair := [Vector2i(c, r), Vector2i(c + 1, r)]
			if _hint_holds(pair) and board.swap_closes(pair[0], pair[1], keys):
				return pair
	return modifiers.hint_pair() if modifiers != null else []


## Whether these two blocks can be the hint: both at rest and free to trade places.
func _hint_holds(pair: Array) -> bool:
	for p: Vector2i in pair:
		var b = board.grid[p.y][p.x]
		# no idle hint on bandaging blocks or walking mummies (they only move inside the rise stop of a match), and a metal
		# block never swaps with a block
		if b == null or b.s != Board.S.IDLE or b.sp in ["scale", "mummy", "metal"] or int(b.walk) != 0 or int(b.wrap_to) != 0 or float(b.bound) > 0.0:
			return false
	return true


var hint_rows := 0              # board.rows_in when the hint was last looked at


## After 5.5 s without a move, keeps hint_cells on a valid pair (rechecked every 0.65 s, and at once when a row comes in and
## the blocks go up).
func _update_hint(delta: float) -> void:
	if tutorial != null:
		hint_cells = tutorial.lit_pair()
		return
	if paused or game_over or choosing_upgrade or intro_active or spells.aiming_spell != "" or board.drag_active:
		hint_cells.clear()
		return
	if time - stall_time - last_move < 5.5:
		hint_cells.clear()
		return
	hint_check -= delta
	if hint_check <= 0.0 or hint_rows != board.rows_in:
		hint_check = 0.65
		hint_rows = board.rows_in
		# a pair whose blocks changed, or went up with the stack, is no hint any more
		if hint_cells.size() != 2 or not _hint_holds(hint_cells) or not board.swap_closes(hint_cells[0], hint_cells[1], board.line_keys()):
			hint_cells = _find_hint_pair()


var drag_mark_alpha := 0.0


func _draw_seq_goal_hud(ci: Control) -> void:
	if modifiers != null:
		modifiers.fx.draw_seq_goal(ci)


func _draw_drag_marks(ci: Control) -> void:
	var rd := get_process_delta_time() / maxf(0.05, Engine.time_scale)
	var active: bool = board.drag_active and board.drag_cell.y >= 0
	drag_mark_alpha = move_toward(drag_mark_alpha, 1.0 if active else 0.0, rd * (9.0 if active else 12.0))
	if not active or drag_mark_alpha <= 0.01:
		return
	var c: int = board.drag_cell.x
	var r: int = board.drag_cell.y
	var lean: float = clampf((board.drag_px - (c * Board.CELL + 40.0)) / (Board.CELL * 0.45), -1.0, 1.0)
	var breathe := 0.0 if Settings.reduce_motion() else 2.8 * sin(time * 9.0)
	if modifiers != null:
		modifiers.draw_drag_marks(ci, breathe)
	for dc in [-1, 1]:
		var cc: int = c + dc
		if cc < 0 or cc >= Board.COLS:
			continue
		var nb = board._move_block(r, cc)
		var held = board._move_block(r, c)
		if nb != null and (nb.s != Board.S.IDLE or board._heavy(nb) or board._heavy(held)):
			continue   # stone, metal and mummy only slide into an empty cell
		var focus := clampf(lean * float(dc), 0.0, 1.0) * (float(modifiers.side_focus()) if modifiers != null else 1.0)
		var base_col := Color(1.0, 0.85, 0.45).lerp(Color(1.0, 0.96, 0.78), focus)
		var col := Color(base_col.r, base_col.g, base_col.b, (0.55 + 0.45 * focus) * drag_mark_alpha)
		var o := BOARD_POS + Vector2(cc * Board.CELL, r * Board.CELL - board.rise_offset)
		var a := 17.0 + 5.0 * focus
		var inset := 7.0 + breathe * (1.0 - 0.5 * focus) - 3.0 * focus
		var thick := 2.8 + 1.4 * focus
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var p := o + corner * Board.CELL + (Vector2.ONE - corner * 2.0) * inset
			var sx := 1.0 if corner.x == 0 else -1.0
			var sy := 1.0 if corner.y == 0 else -1.0
			ci.draw_line(p, p + Vector2(a * sx, 0), col, thick, true)
			ci.draw_line(p, p + Vector2(0, a * sy), col, thick, true)
		if focus > 0.15:
			# chevron pointing where the stone is being pushed
			var mid := o + Vector2(Board.CELL * 0.5 - float(dc) * (16.0 - 6.0 * focus), Board.CELL * 0.5)
			var chev := PackedVector2Array([
				mid + Vector2(-float(dc) * 7.0, -10.0),
				mid + Vector2(float(dc) * 5.0, 0.0),
				mid + Vector2(-float(dc) * 7.0, 10.0),
			])
			ci.draw_polyline(chev, Color(1.0, 0.96, 0.8, focus * drag_mark_alpha), 3.4, true)


## Score popup: size and colour grow with the points (<120, <450, more).
func _popup(pts: int, at: Vector2) -> void:
	var tier := 0 if pts < 120 else (1 if pts < 450 else 2)
	var sz := 36 if tier == 0 else (44 if tier == 1 else 52)
	var col := Color("ffd678") if tier == 0 else (Color("fff1be") if tier == 1 else Color("ff9e44"))
	_popup_text("+" + StoneUi.group(pts), at, sz, col)


## Pops in elastic (0.45 → 1.18 → 1), rises on a small sideways arc so equal numbers don't stack, then fades.
func _popup_text(text: String, at: Vector2, font_size := 38, col := Color("ffd678")) -> void:
	var l := _font_label(text, font_size, col, "num")
	l.add_theme_color_override("font_outline_color", Color("2a1f1a"))
	l.add_theme_constant_override("outline_size", 8 if font_size < 46 else 10)
	l.size = Vector2(220, 60)
	l.position = Vector2(clampf(at.x - 110.0, 20.0, 480.0), at.y - 30.0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.pivot_offset = l.size * 0.5
	popups.add_child(l)
	var tw := l.create_tween().set_ignore_time_scale(true)
	if Settings.reduce_motion():
		l.modulate.a = 0.0
		tw.set_parallel(true)
		tw.tween_property(l, "modulate:a", 1.0, 0.12)
		tw.tween_property(l, "position:y", l.position.y - 36.0, 0.6)
		tw.chain().tween_property(l, "modulate:a", 0.0, 0.25)
		tw.chain().tween_callback(l.queue_free)
		return
	var drift_x := randf_range(-28.0, 28.0)
	l.scale = Vector2(0.45, 0.45)
	l.rotation = deg_to_rad(randf_range(-5.0, 5.0))
	tw.set_parallel(true)
	tw.tween_property(l, "scale", Vector2(1.18, 1.18), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - 78.0, 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:x", l.position.x + drift_x, 0.72).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "rotation", 0.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector2.ONE, 0.16).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.36).set_delay(0.36)
	tw.chain().tween_callback(l.queue_free)


## Where a callout opens: right under the top cards, or on the lower half when the match was high on the board. While a
## banner is there it opens just below it, so both can be read (creator, 2026-12-22).
func _callout_y(at: Vector2) -> float:
	if at.y <= 640.0:
		return CALLOUT_LOW_Y
	var y := CALLOUT_Y
	for ch in callouts.get_children():
		if ch.has_meta("banner") and not ch.is_queued_for_deletion():
			y = maxf(y, float(ch.get_meta("banner")))
	return y


## A banner opens where a callout already is: the callout gives way to the place `y` below it.
func _callouts_give_way(y: float) -> void:
	for ch in callouts.get_children():
		var from := float(ch.get_meta("callout", CALLOUT_LOW_Y))
		if from >= y:
			continue
		ch.set_meta("callout", y)
		if Settings.reduce_motion():
			ch.position.y += y - from
			continue
		ch.create_tween().set_ignore_time_scale(true).tween_property(ch, "position:y", y - from, 0.12) 			.as_relative().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _callout(word: String, n: int, at: Vector2) -> void:
	_sfx("slam", 1.0 + 0.05 * n, -4.0, 0.08)
	for ch in callouts.get_children():
		if ch.has_meta("callout"):
			ch.queue_free()
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.position = Vector2(0, _callout_y(at))
	root.set_meta("callout", root.position.y)
	root.rotation = -0.105
	callouts.add_child(root)
	var slab := StoneUi.panel("carnelian", Vector2(196, 26), Vector2(328, 84))
	root.add_child(slab)
	var w := _font_label("%s ×%d" % [word, n], 56, Color("ffe7b0"), "num")
	w.size = Vector2(328, 84)
	w.position = Vector2(196, 26)
	StoneUi.fit(w, 296)
	w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	w.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(w)
	_animate_callout_slab(root, slab, 0.55)


## Slam-in for the callout slabs (combo/chain/sequence and drawing grades): the slab flies in from the right,
## squashed and over-turned, settles with an overshoot, holds, then leaves left as before. The pivot moves to the
## slab's centre; the position is compensated so the resting layout is exactly the old one.
func _animate_callout_slab(root: Control, slab: Panel, hold_sec: float) -> void:
	callout_left = 0.2 + hold_sec
	var piv := Vector2(360, 68)
	root.position += piv.rotated(root.rotation) - piv
	root.pivot_offset = piv
	var rest := root.position
	var tw := root.create_tween().set_ignore_time_scale(true)
	if Settings.reduce_motion():
		root.modulate.a = 0.0
		tw.tween_property(root, "modulate:a", 1.0, 0.12)
		tw.tween_interval(hold_sec)
		tw.tween_property(root, "modulate:a", 0.0, 0.18)
		tw.tween_callback(root.queue_free)
		return
	var target_rot := root.rotation
	root.position.x = rest.x + 420.0
	root.scale = Vector2(1.18, 0.88)
	root.rotation = target_rot - 0.06
	root.modulate.a = 0.0
	tw.set_parallel(true)
	tw.tween_property(root, "position:x", rest.x, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "rotation", target_rot, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "modulate:a", 1.0, 0.07)
	StoneUi.sheen(slab, 0.06, 2.5)
	tw.chain().tween_interval(hold_sec)
	tw.chain().tween_property(root, "position:x", rest.x - 760.0, 0.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(root.queue_free)


func _gain(pts: int) -> void:
	if set_fx != null and set_fx.copy.keeps(_gain.bind(pts)):
		return
	if gain_lbl == null:
		return
	gain_sum = gain_sum + pts if gain_t > 0.0 else pts
	gain_t = 1.1
	gain_lbl.text = "+" + StoneUi.group(gain_sum)
	hudb_score_pop = 1.0


## Item 6: Geometrically centered banner container so text sits dead-center inside the slanted ribbon.
## Coloured by announcement kind: "mummy" = red mummy wraps (crimson slab), "apep" = Apep's rock (granite slab),
## default = sandstone. Positioned above the stack, just under the top HUD, so it no longer covers the middle.
## `hold`: s it stays whole; below 0 it stays until its owner calls _banner_leave.
func _banner(text: String, kind := "sand", hold := 1.0) -> void:
	banner_left = float(BANNER_READ.get(kind, PHASE_HOLD))
	_callouts_give_way(CALLOUT_INK_Y if kind == "inkwave" else CALLOUT_UNDER_Y)
	if kind == "inkwave":
		_ink_banner(text)
		return
	if kind == "chameleonwave":
		_chameleon_banner(text)
		return
	if kind.begins_with("set_"):
		_set_banner(text, kind)
		return
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_meta("banner", CALLOUT_UNDER_Y)
	root.size = Vector2(720, 130)
	root.position = Vector2(300, 228.0)
	root.pivot_offset = Vector2(360, 65)
	root.rotation = -0.075
	callouts.add_child(root)
	# Nilo notices (kit .notice.ribbon): a petrol ribbon for news, red for threats; Barlow capitals
	var slab_kind := "emerald"
	var text_col := StoneUi.CREAM
	if kind == "mummy":
		slab_kind = "carnelian"
	elif kind == "mummyblue":
		slab_kind = "lapis"
	elif kind == "apep":
		slab_kind = "sand"   # the falling rocks are plain grey stones: the paper ribbon tinted the stones' grey
		text_col = StoneUi.ENGRAVE
	elif kind == "sandwave":
		slab_kind = "sand"   # negative sand blocks: matte burnt-yellow sand ribbon ("amarelo queimado"), no sheen
		text_col = StoneUi.ENGRAVE
	elif kind == "sealwave":
		slab_kind = "sand"   # negative seal blocks: matte clay ribbon in the chosen seal colour, no sheen
		text_col = StoneUi.ENGRAVE
	elif kind == "metalwave":
		slab_kind = "sand"   # negative metal blocks: hammered cold steel ribbon, no sheen
		text_col = Color8(248, 246, 240)
	text = text.to_upper()
	var slab: Panel = null
	var fire: BurnBanner = null
	if kind == "mummyblue":
		fire = BurnBanner.new()
		root.add_child(fire)
		fire.setup(self)
	elif kind == "mummy":
		# mummy banner (creator, 2026-12-20): its own visual — no single red slab, but several non-symmetric bandage
		# strips wrapped across the top, drawn over a 900 x 200 box centred on the words
		var wraps := DrawBox.new(_draw_mummy_banner, Vector2(900, 200))
		wraps.position = Vector2(-90, -10)
		wraps.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(wraps)
	else:
		slab = StoneUi.panel(slab_kind, Vector2(-30, 10), Vector2(780, 110))
		if kind == "apep":
			slab.self_modulate = Color(0.6, 0.58, 0.56)
		elif kind == "sandwave":
			slab.self_modulate = Color(0.72, 0.50, 0.15)
		elif kind == "sealwave":
			slab.self_modulate = SEAL_BANNER_COLS[seal_opt_color]
		elif kind == "metalwave":
			slab.self_modulate = METAL_COL
		root.add_child(slab)
	if kind == "sandwave":
		# sand filter over the ribbon: wind ripples, grain speckles, a drift along the foot and grains falling out of
		# the bottom edge (creator, 2026-12-19: "sem brilho, é pra ter filtro de areia")
		var ov := DrawBox.new(_draw_sand_banner, Vector2(780, 190))
		ov.position = Vector2(-30, 10)
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(ov)
		var redraw_tw := root.create_tween().set_ignore_time_scale(true)
		redraw_tw.tween_method(func(_v: float): ov.queue_redraw(), 0.0, 1.0, 1.85)
	elif kind == "sealwave":
		# seal filter over the ribbon: clay speckles, stamped bulla rings along the foot, jagged cracks and crumbs
		# falling out of the bottom edge (matte, no sheen)
		var ovs := DrawBox.new(_draw_seal_banner, Vector2(780, 190))
		ovs.position = Vector2(-30, 10)
		ovs.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(ovs)
		var redraw_tws := root.create_tween().set_ignore_time_scale(true)
		redraw_tws.tween_method(func(_v: float): ovs.queue_redraw(), 0.0, 1.0, 1.85)
	elif kind == "metalwave":
		var ovm := DrawBox.new(_draw_metal_banner, Vector2(780, 110))
		ovm.position = Vector2(-30, 10)
		ovm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(ovm)
	var l := _font_label(text, 46, text_col, "num")
	if kind == "metalwave":
		l.add_theme_color_override("font_outline_color", Color8(32, 38, 46))
		l.add_theme_constant_override("outline_size", 10)
		l.add_theme_color_override("font_shadow_color", Color8(20, 24, 30, 210))
		l.add_theme_constant_override("shadow_offset_x", 3)
		l.add_theme_constant_override("shadow_offset_y", 3)
	if kind in ["mummy", "mummyblue"]:
		# cream ink over the red bandage strips: dark wine outline + offset drop so the words read across every seam
		l.add_theme_color_override("font_outline_color", Color("45130f") if kind == "mummy" else Color("0f1d45"))
		l.add_theme_constant_override("outline_size", 8)
		l.add_theme_color_override("font_shadow_color", Color(0.13, 0.03, 0.025, 0.8))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 3)
	l.size = Vector2(720, 110)
	l.position = Vector2(0, 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	StoneUi.fit(l, 648.0)
	root.add_child(l)
	if fire != null:
		fire.light(l)
	if not Settings.reduce_motion():
		# overlapping action: the words arrive a beat after the ribbon and settle on their own
		l.position.x = 34.0
		l.pivot_offset = l.size * 0.5
		l.scale = Vector2(0.92, 1.08)
		var ltw := l.create_tween().set_ignore_time_scale(true)
		ltw.set_parallel(true)
		ltw.tween_property(l, "position:x", 0.0, 0.30).set_delay(0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ltw.tween_property(l, "scale", Vector2.ONE, 0.28).set_delay(0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if kind != "sandwave":
			# the sand, seal and mummy ribbons stay matte: no sheen (creator, 2026-12-19 / 2026-12-20)
			if kind != "sealwave" and kind != "mummy":
				if not kind in ["metalwave", "mummyblue"]:   # hammered steel: its glints are painted on the plate
					StoneUi.sheen(slab, 0.08, 3.0)
	root.modulate.a = 0.0
	var tw := root.create_tween().set_ignore_time_scale(true)
	tw.set_parallel(true)
	if Settings.reduce_motion():
		root.position.x = 0.0        # it fades in place, for the same time
	tw.tween_property(root, "position:x", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "modulate:a", 1.0, 0.1)
	if hold < 0.0:
		return
	if fire != null:
		tw.tween_method(fire.step, 0.0, BurnBanner.LIFE, BurnBanner.LIFE)   # it does not slide away: it burns up
	else:
		tw.chain().tween_interval(hold)
		_banner_leave(root, tw)
		return
	tw.chain().tween_callback(root.queue_free)


func _banner_leave(root: Control, tw: Tween = null) -> void:
	if tw == null:
		tw = root.create_tween().set_ignore_time_scale(true)
	if Settings.reduce_motion():
		tw.chain().tween_property(root, "modulate:a", 0.0, 0.25)
	else:
		tw.chain().tween_property(root, "position:x", -800.0, 0.25).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(root.queue_free)


# =====================================================================================================
# Frame
# =====================================================================================================

func _process(delta: float) -> void:
	var real_delta := delta / maxf(0.05, Engine.time_scale)
	if boss_notice != null:
		if game_over or finalized:
			_clear_boss_notice()
		elif not _boss_due():
			_clear_boss_notice()
			boss_next = ""
	if rhythm_game != null and not paused and not game_over and not choosing_upgrade:
		rhythm_game.tick(real_delta)
	time += delta
	if paused or intro_active or counting or game_over or choosing_upgrade or collapse or (spells != null and spells.ankh_phase != ""):
		stall_time += delta
	if not base_surface_mats.is_empty():
		if base_surface_locked_t >= 0.0:
			base_surface_clock = base_surface_locked_t
		elif not paused and not game_over and _base_moves():
			base_surface_clock = fmod(base_surface_clock + real_delta, BaseSurfaceLoader.PERIOD)
		BaseSurfaceLoader.set_param(base_surface_mats, "manual_t", base_surface_clock)
		BaseSurfaceLoader.update_fx(base_surface_fx, base_surface_clock)
	if bg_fx_on and bg_fx_mat != null:
		bg_fx_t += real_delta * bg_fx_speed
		bg_fx_mat.set_shader_parameter("t", bg_fx_t)
	if pillar_hud_mat != null and spells != null:
		if not paused and not Settings.reduce_motion():
			pillar_hud_t += real_delta
		var ch := Vector4.ZERO
		for i in 4:
			var sid: String = spells.order[i]
			ch[i] = spells.get_charge(sid) / 100.0 if not seal_blocking() and spells.get_cooldown(sid) <= 0.0 else 0.0
			var want := 1.0 if spells.is_ready(sid) and not seal_blocking() else 0.0
			pillar_hud_ready[i] = lerpf(pillar_hud_ready[i], want, clampf(real_delta * 5.0, 0.0, 1.0))
		pillar_hud_mat.set_shader_parameter("charge", ch)
		pillar_hud_mat.set_shader_parameter("ready", pillar_hud_ready)
		pillar_hud_mat.set_shader_parameter("level", (210.0 - (220.0 + RP_BOT - rp_handle)) / PX)
		pillar_hud_mat.set_shader_parameter("push", rp_pulse)
		pillar_hud_mat.set_shader_parameter("dusk", smoothstep(0.15, 1.0, hour))
		pillar_hud_mat.set_shader_parameter("t", pillar_hud_t)
	pylon_glow = maxf(0.0, pylon_glow - real_delta * 2.5)
	for i in spell_pulse.size():
		spell_pulse[i] = maxf(0.0, spell_pulse[i] - real_delta * 3.0)
		spell_ready_burst[i] = maxf(0.0, spell_ready_burst[i] - real_delta * 1.55)
		spell_tilt[i] = move_toward(spell_tilt[i], 0.0, real_delta * 5.0)

	if reward_meteors != null:
		reward_meteors.tick(0.0 if paused else real_delta)
	if not paused:
		banner_left = maxf(0.0, banner_left - real_delta)
		callout_left = maxf(0.0, callout_left - real_delta)
	if not paused and not game_over and not choosing_upgrade:
		_hold_step(real_delta)
		rewards.tick(real_delta)
		# Ankh of Return: the world stays paused while the destroyed-block picker / placement is open
		# (and while an eclipse of the shop stops time or its living ink waits for a side)
		shop.tick(real_delta, 0.0 if rhythm_game != null else delta)
		var ankh_freeze: bool = spells.ankh_phase != "" or shop.freezes() or rhythm_game != null or not board.sobek.crocs.is_empty()
		if not ankh_freeze:
			if not portrait_emotion_locked and portrait_emotion != "":
				portrait_emotion_left -= delta
				if portrait_emotion_left <= 0.0:
					_portrait_emotion_reset()
			_update_sequence(real_delta)
			_update_hint(delta)
		if _draw_cast_t > 0.0 and spells.aiming_spell != "" and SpellCtrl.stencil_strokes(spells.aiming_spell) > 1 and not aim_drawing and aim_strokes.size() >= 1:
			_draw_cast_t -= real_delta
			if _draw_cast_t <= 0.0:
				_cast_drawing_spell(spells.aiming_spell)
		if spells.aiming_spell != "" and aim_drawing and not SpellCtrl.stencil_segments(spells.aiming_spell).is_empty():
			_draw_check_t -= real_delta
			if _draw_check_t <= 0.0:
				_draw_check_t = 0.1
				_try_draw_perfect_cast(spells.aiming_spell)
		if spells.aiming_spell == "line_cut" and spells.aim_time_left <= real_delta and not aim_strokes.is_empty():
			_finish_line_cut()   # level 2+: the time ended with one stroke drawn, and it cuts (creator, 2026-12-22)
		elif spells.aiming_spell != "" and spells.aim_time_left <= real_delta and not SpellCtrl.stencil_segments(spells.aiming_spell).is_empty():
			# A stencil drawing spell never fails on time (creator, 2026-12-24): with any finished stroke, or an open
			# stroke of at least DRAW_STROKE_MIN, that stroke is included and the spell casts with its normal grade.
			if aim_drawing:
				if _stroke_length(aim_points) >= SpellCtrl.DRAW_STROKE_MIN:
					UiSfx.stroke_end()
					aim_strokes.append(aim_points.duplicate())
				aim_points.clear()
				aim_drawing = false
			if not aim_strokes.is_empty():
				_cast_drawing_spell(spells.aiming_spell)
		var tick_res := spells.tick(real_delta, 0.0 if ankh_freeze else delta)
		_spell_audio_watch()
		if tick_res == "aim_failed":
			_end_aim_ui()
			_sfx("shatter", 0.7, -6.0)
		elif tick_res == "copy_beat_timeout":
			if not copy_beat_pick.is_empty():
				_cast_copy_beat()
			else:
				spells.fail_aim()
				_end_aim_ui()
		elif tick_res == "mummy_path_timeout":
			if mummy_pick.any(func(b): return board.set_block_cell(b).x >= 0):
				_cast_mummy_path()
			else:
				spells.fail_aim()
				_end_aim_ui()
		elif tick_res == "ankh_expired":
			_on_ankh_expired()
		elif tick_res == "scaly_expired":
			_update_ankh_overlay()
			_popup_text(tr("SPELL_SCALY_LOST"), BOARD_POS + Vector2(240, 460), 36, Color("fbe9d2"))
		board.top_wrap = spells.is_wrap_active()
		board.sobek.set_jaws(spells.is_open_jaws_active(), spells.open_jaws_points())
		_sync_sobek_wave()
		board.drumming_active = spells.is_drumming_active()
		_sync_swap_flags()
		if spells.divine_light_left > 0.0:
			matchable_refresh_t -= delta
			if matchable_refresh_t <= 0.0:
				matchable_refresh_t = 0.25
				matchable_set.clear()
				for p in board.find_matchable_cells():
					matchable_set[p] = true
		elif not matchable_set.is_empty():
			matchable_set.clear()

		# Periodic Apep drop without impact frame. Journey stages follow the stage's own Apep
		# interval/count, and stages without `apep` have no Apep attacks.
		if not ankh_freeze and not counting:
			_update_boss(delta)
		# the waves run on the board clock, which is stopped during the entrance: a resumed run would get one without its card,
		# and a resumed fight before its boss is back
		var waves_on := boss == null and tutorial == null and not intro_active and not counting and not choosing_upgrade and not board_held()
		var apep_active: bool = waves_on and (stage.has("apep") if not stage.is_empty() else phase >= Data.APEP_FIRST_LEVEL)
		if apep_active and not ankh_freeze:
			if not apep_armed:
				apep_armed = true
				if stage.is_empty():
					apep_next_count = Data.apep_count_for_phase(phase)
			apep_timer = _wave_clock(apep_timer, delta)
			if apep_timer <= 0.0:
				if not stage.is_empty():
					apep_interval = float(stage.apep)
					apep_timer = apep_interval
					apep_next_count = clampi(1 + (int(stage.level) - Data.APEP_FIRST_LEVEL) / 2, 1, 4)
				else:
					apep_interval = cards.wave(Data.apep_interval_for_phase(phase))
					apep_timer = apep_interval
				if board.drop_scales(apep_next_count) > 0:
					apep_recoil = 1.0
					_shake(0.24)
					_sfx("shatter", 0.7, -3.0)
					_banner(tr("BANNER_APEP_ATTACK"), "apep")
				if stage.is_empty():
					apep_next_count = Data.apep_count_for_phase(phase)

		# Red mummy waves: the forecast widget announces the exact count that drops on this wave; same
		# pause / modal guard as Apep (this whole block only runs while the board is live).
		if waves_on and Data.mummy_wave_active(phase, time - stall_time) and not ankh_freeze:
			mummy_timer = _wave_clock(mummy_timer, delta)
			if mummy_timer <= 0.0:
				mummy_interval = cards.wave(Data.mummy_interval_for_phase(phase))
				mummy_timer = mummy_interval
				var planned := mummy_next_count
				var dropped: int = board.drop_mummies(planned)
				if dropped > 0:
					mummy_recoil = 1.0
					_shake(0.26)
					_sfx("shatter", 0.62, -2.0)
					_banner(tr("BANNER_RED_MUMMY_ATTACK"), "mummy")
					_portrait_trigger_emotion("danger", 2.0)
				mummy_next_count = Data.mummy_count_for_phase(phase)

		# Negative sand block waves: the burnt-yellow forecast card announces the exact count that drops; the wave
		# banner and the card recoil use the same burnt yellow ("amarelo queimado").
		if waves_on and Data.sand_wave_active(phase, time) and not ankh_freeze:
			if not sand_armed:
				sand_armed = true
				sand_next_count = Data.sand_count_for_phase(phase)
			sand_timer = _wave_clock(sand_timer, delta)
			if sand_timer <= 0.0:
				sand_interval = cards.wave(Data.sand_interval_for_phase(phase))
				sand_timer = sand_interval
				var planned_sand := sand_next_count
				var dropped_sand: int = board.drop_sand(planned_sand)
				if dropped_sand > 0:
					sand_recoil = 1.0
					_shake(0.22)
					_sfx("sand_crumble", 0.86, -4.0)   # option B "Ampulheta" sand wave
					_banner(tr("BANNER_SAND_ATTACK"), "sandwave")
				sand_next_count = Data.sand_count_for_phase(phase)

		# Negative seal block waves: own wave; the card announces the exact count that drops, the banner "SEALS FALLING!"
		# / "SELOS CAINDO!" and the card recoil use the chosen seal colour. A drop seals any gesture being aimed.
		if waves_on and Data.seal_wave_active(phase, time) and not ankh_freeze:
			seal_timer = _wave_clock(seal_timer, delta)
			if seal_timer <= 0.0:
				seal_interval = cards.wave(Data.seal_interval_for_phase(phase))
				seal_timer = seal_interval
				var planned_seal := seal_next_count
				var dropped_seal: int = board.drop_seal(planned_seal)
				if dropped_seal > 0:
					seal_recoil = 1.0
					_shake(0.22)
					_sfx("seal_wave", 1.0, -3.0)   # option A "Barro Seco" seal wave (creator's pick, 2026-12-20)
					_banner(tr("BANNER_SEAL_ATTACK"), "sealwave")
					_portrait_trigger_emotion("danger", 2.0)
					if spells.aiming_spell != "":
						_drop_aim()
				seal_next_count = Data.seal_count_for_phase(phase)

		# Special ink block waves (creator, 2026-12-21): own wave from phase 8; the card announces the exact count and the
		# banner uses the provisional ink colour (options page bloco-tinta-visual-opcoes).
		if waves_on and Data.ink_wave_active(phase, time) and not ankh_freeze:
			ink_timer = _wave_clock(ink_timer, delta)
			if ink_timer <= 0.0:
				ink_interval = Data.ink_interval_for_phase(phase)
				ink_timer = ink_interval
				var planned_ink := ink_next_count
				var dropped_ink: int = board.drop_ink(planned_ink)
				if dropped_ink > 0:
					ink_recoil = 1.0
					_shake(0.2)
					_sfx("ink_wave", 1.0, -2.0)   # kit A "Tinta Líquida" (creator's pick, 2026-12-22), in step with the banner
					_banner(tr("BANNER_INK_ATTACK"), "inkwave")
					_portrait_trigger_emotion("danger", 2.0)
				ink_next_count = Data.ink_count_for_phase(phase)

		# Negative metal block waves (creator, 2026-12-21): own wave from phase 9. The count (1, or 1-3 from phase 13) is rolled
		# when the card appears, so the card always announces what really drops.
		if waves_on and Data.metal_wave_active(phase, time) and not ankh_freeze:
			metal_timer = _wave_clock(metal_timer, delta)
			if metal_timer <= THREAT_LEAD_TIME and metal_next_count <= 0:
				metal_next_count = Data.metal_count_for_phase(phase)
			if metal_timer <= 0.0:
				metal_interval = cards.wave(Data.metal_interval_for_phase(phase))
				metal_timer = metal_interval
				if board.drop_metal(metal_next_count) > 0:
					metal_recoil = 1.0
					_shake(0.22)
					_metal_sfx("wave")
					_banner(tr("BANNER_METAL_ATTACK"), "metalwave")
					_portrait_trigger_emotion("danger", 2.0)
				metal_next_count = 0

		# Special chameleon block waves (creator, 2026-12-22): own wave from phase 7; the card announces the exact count.
		if waves_on and Data.chameleon_wave_active(phase, time) and not ankh_freeze:
			chameleon_timer = _wave_clock(chameleon_timer, delta)
			if chameleon_timer <= 0.0:
				chameleon_interval = Data.chameleon_interval_for_phase(phase)
				chameleon_timer = chameleon_interval
				var fell: int = board.drop_chameleon(chameleon_next_count)
				if fell > 0:
					chameleon_recoil = 1.0
					_shake(0.16)
					_sfx("chameleon_wave", 1.0, -2.0)
					_banner(tr("BANNER_CHAMELEON_ATTACK" if fell == 1 else "BANNER_CHAMELEONS_ATTACK"), "chameleonwave")
				chameleon_next_count = Data.chameleon_count_for_phase(phase)

		if modifiers != null and not ankh_freeze:
			modifiers.update(delta)
		if modifiers != null and modifiers.seq_goal_active() and modifiers.seq_goal_left() <= 0.0 \
				and not game_over and not paused and not choosing_upgrade and not intro_active and not counting \
				and spells.ankh_phase == "" and rhythm_game == null and board.running and not board.over:
			_on_topped_out()
			if not game_over and modifiers != null and modifiers.seq_goal_active():
				modifiers.reset_seq_goal_timer()
		if not ankh_freeze:
			if not stage.is_empty():
				_check_stage()
			run_save_timer += real_delta
			if run_save_timer >= 3.0 and not intro_active and spells.aiming_spell == "":
				run_save_timer = 0.0
				_save_run()

	_flush_chain_end()
	if UiSfx.stroke_active() and not UiSfx.stroke_releasing() and not (spells.aiming_spell != "" and aim_drawing):
		UiSfx.stroke_stop()   # safety net: any path that ends the gesture without a release (pause, game over, modal)
	if not paused and not choosing_upgrade and not intro_active:
		danger = move_toward(danger, 1.0 if board.in_danger() and not board.top_wrap else 0.0, delta * 2.0)
	tower_alarm.update(delta, board, game_over)
	if tower_alarm.step() > 0 and portrait_emotion == "":
		_portrait_trigger_emotion("danger", 0.0)   # the resting face while Apep is out; it expires, and is asked again, each frame
	if collapse:
		if mummy_fx != null:
			mummy_fx.clear()
		_collapse_step(delta)
	else:
		_sync_pieces(0.0 if paused else delta)
		# the clock of the survive goal and of the stars: it stops with the board (entrance, 3-2-1, pause, choices, Ankh)
		if not intro_active and not counting and not game_over and not paused and not choosing_upgrade and spells.ankh_phase == "" and rhythm_game == null:
			run_time += delta
	_ankh_hud_tick(real_delta)
	drag_marks.queue_redraw()
	aim_overlay.queue_redraw()
	if ankh_overlay != null and ankh_overlay.visible:
		ankh_overlay.queue_redraw()
	var dim_target := 1.0 if spells.ankh_phase == "choose" else (float(tutorial.veil()) if tutorial != null else 0.0)
	ankh_dim_amt = move_toward(ankh_dim_amt, dim_target, real_delta * 7.0)
	if ankh_dim_mat != null:
		ankh_dim_mat.set_shader_parameter("strength", ankh_dim_amt)
	if ankh_dim_rect != null:
		ankh_dim_rect.visible = ankh_dim_amt > 0.004
	if wrap_overlay != null:
		if spells.wrap_left > 0.0:
			wrap_overlay.visible = true
			wrap_overlay.queue_redraw()
		elif wrap_overlay.visible:
			wrap_overlay.visible = false
	_update_wrap_fx()
	_update_linen_audio(real_delta)
	_update_ankh_warn()
	var want_flame := 1.0 if (board != null and board.burn_count() > 0) else 0.0
	flame_amt = move_toward(flame_amt, want_flame, delta * 1.6)
	if flames_mat != null:
		flames_mat.set_shader_parameter("amount", flame_amt)
	if soot_fx != null:
		soot_fx.emitting = flame_amt > 0.05
		soot_fx.amount_ratio = clampf(flame_amt, 0.0, 1.0)
	_update_duat_audio()
	for card in hudb_left_cards:
		(card as Control).queue_redraw()
	right_pillar.queue_redraw()
	apep_widget.queue_redraw()
	mummy_widget.queue_redraw()
	sand_widget.queue_redraw()
	seal_widget.queue_redraw()
	ink_widget.queue_redraw()
	metal_widget.queue_redraw()
	chameleon_widget.queue_redraw()
	if not paused and not counting:
		_update_ink_shots(real_delta)
	seal_deny_t = maxf(0.0, seal_deny_t - real_delta)
	_threat_recoil_step(real_delta)

	metal_fx.update(delta)
	if tap_fx != null:
		tap_fx.update(delta)
	chameleon_fx.update(delta)
	shop.blocks.tick(real_delta)
	_update_fx(delta)
	trauma = maxf(0.0, trauma - delta * 1.7)
	fov_kick = move_toward(fov_kick, 0.0, delta * 9.0)
	_place_camera()

	if danger > 0.5 and not game_over and not paused and not choosing_upgrade and not intro_active:
		heart_t -= delta
		if heart_t <= 0.0:
			heart_t = lerpf(1.0, 0.62, danger)
			_sfx("heart", 1.0, lerpf(-12.0, -2.0, danger))
	sky_mat.set_shader_parameter("danger", danger)
	sky_mat.set_shader_parameter("hour", hour)
	_apply_daylight()

	duck = maxf(0.0, duck - delta * 1.6)
	var dk := -12.0 * duck
	boss_music.tick(real_delta, dk)
	run_music.tick(real_delta, dk, danger, boss_music.is_on(), boss_music.mix)
	if run_music.night != sky_night and not paused and not game_over:
		sky_night = run_music.night
		if sky_tween != null and sky_tween.is_valid():
			sky_tween.kill()
		sky_tween = create_tween()
		var step: PropertyTweener = sky_tween.tween_property(self, "hour", 1.0 if sky_night else 0.0, 2.5)
		step.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	gain_t = maxf(0.0, gain_t - delta)
	if gain_lbl != null:
		# study .gain: rises from below and fades (0 -> 15%: pops in at 1.15, then drifts up 34 px)
		var gp := 1.0 - gain_t / 1.1
		gain_lbl.modulate.a = clampf(gp / 0.15, 0.0, 1.0) * clampf(gain_t / 0.5, 0.0, 1.0)
		gain_lbl.position.y = gain_y + (10.0 * (1.0 - gp / 0.15) if gp < 0.15 else -34.0 * (gp - 0.15) / 0.85)
		var gs := lerpf(0.6, 1.15, gp / 0.15) if gp < 0.15 else (lerpf(1.15, 1.0, (gp - 0.15) / 0.15) if gp < 0.3 else 1.0)
		gain_lbl.scale = Vector2(gs, gs)
	seq_pop = maxf(0.0, seq_pop - real_delta * 2.4)
	var due := float(score - (set_fx.copy.held_points if set_fx != null else 0))   # points of an X of Set that did not go off yet
	shown_score = move_toward(shown_score, due, maxf(30.0, absf(due - shown_score) * 6.0) * delta)
	var stxt := StoneUi.group(int(shown_score))
	_update_coin_counter(delta)
	if stxt != _score_text_cached:
		_score_text_cached = stxt
		score_lbl.text = stxt
		var ssz := 46
		while ssz > 24 and hudb_serif.get_string_size(stxt, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz).x > 184.0:
			ssz -= 1
		score_lbl.add_theme_font_size_override("font_size", ssz)
	# the score card pops on each gain (study .pop: 1 -> 1.14 -> 1)
	hudb_score_pop = maxf(0.0, hudb_score_pop - real_delta / 0.42)
	var sp := 1.0 - hudb_score_pop
	hudb_score.scale = Vector2.ONE * (1.0 + 0.14 * (1.0 if boss == null else BossFight.SCORE_BUMP) * (sp / 0.35 if sp < 0.35 else 1.0 - (sp - 0.35) / 0.65))
	if stage.is_empty():
		phase_cap.text = StoneUi.sentence(tr("HUD_PHASE").replace("%d", _roman(phase)))
	elif phase_lbl.text != _goal_progress_text() or phase_cap.text != StageGoal.caption(stage):
		phase_cap.text = StageGoal.caption(stage)
		phase_lbl.text = _goal_progress_text()
		StageGoal.fit_line(phase_cap, StageGoal.CAP_SIZE)
		StageGoal.fit_line(phase_lbl, StageGoal.NUM_SIZE)
	hudb_phase_shown = lerpf(hudb_phase_shown, _hudb_phase_target(), clampf(real_delta * 2.5, 0.0, 1.0))
	hudb_phase.queue_redraw()
	hudb_score.queue_redraw()
	if seq_goal_hud != null:
		var sg_on: bool = modifiers != null and modifiers.seq_goal_active() and not game_over and not intro_active
		seq_goal_hud.visible = sg_on
		if sg_on:
			seq_goal_hud.queue_redraw()
	# the portrait bobs (2.6 s, 3 px), pops on each sequence step and shakes in danger
	var bob := -1.5 + 1.5 * cos(TAU * fmod(time / maxf(0.05, Engine.time_scale), 2.6) / 2.6)
	var shk := Vector2.ZERO
	if danger > 0.5:
		shk = [Vector2(-1.5, 1), Vector2(1, -1), Vector2(-1, 0), Vector2.ZERO][int(time / maxf(0.05, Engine.time_scale) * 8.0) % 4]
	hudb_portrait.position = Vector2(0, bob) + shk
	var pk := 1.0
	if boss != null:
		pk = boss.player_scale
		hudb_portrait.position += boss.player_off
	var pp := 1.0 - seq_pop
	hudb_portrait.scale = Vector2.ONE * pk * (1.0 + (0.09 * sin(PI * clampf(pp / 0.42, 0.0, 1.0)) if seq_pop > 0.0 else 0.0))
	for ch in hudb_portrait.get_children():
		ch.queue_redraw()
	phase_bar.queue_redraw()

	if impact_frames > 0 and Settings.flash_mode() == "normal":
		impact_rect.visible = true
		impact_mat.set_shader_parameter("mode", 1.0 if impact_frames % 2 == 0 else 2.0)
		impact_frames -= 1
	else:
		impact_rect.visible = false
	if filter_rect != null:
		filter_rect.visible = filter_force or Save.active_filter == Save.INK_FILTER_ID


## Item 9: the run's hour (0 → 1, advanced by phase) sets the sun. Afternoon gold → sunset → dusk: the sun drops
## toward the skyline and reddens, the violet ambient deepens, sand cools to purple, walls sink to umber and the
## board's back wall turns glinting lapis so the coloured stones read brighter against it.
const DAY_DIR := [Vector3(-0.55, 0.5, 0.62), Vector3(-0.45, 0.32, 0.6), Vector3(-0.3, 0.14, 0.55), Vector3(-0.2, 0.3, 0.7)]
const DAY_SUN := [Color(1, 0.8, 0.6), Color(1, 0.68, 0.48), Color(0.88, 0.56, 0.44), Color(0.55, 0.62, 0.95)]
const DAY_ENERGY := [1.6, 1.45, 1.1, 0.75]
const DAY_AMB := [Color("8378b0"), Color("7a6aa6"), Color("5a5296"), Color("3e4a8c")]
const DAY_AMB_E := [0.9, 0.85, 0.85, 0.95]
var _day_last := -1.0
var sun_dir_now := Vector3(-0.55, 0.5, 0.62)


func _apply_daylight(force := false) -> void:
	if not force and absf(hour - _day_last) < 0.001:
		return
	_day_last = hour
	var h := clampf(hour, 0.0, 1.0) * 3.0
	var i := mini(int(h), 2)
	var k := h - i
	var sd: Vector3 = (DAY_DIR[i] as Vector3).lerp(DAY_DIR[i + 1], k).normalized()
	RenderingServer.global_shader_parameter_set("sun_dir", sd)
	sun_dir_now = sd
	var sc: Color = (DAY_SUN[i] as Color).lerp(DAY_SUN[i + 1], k)
	RenderingServer.global_shader_parameter_set("sun_color", sc)
	if sun_light != null and sun_light.is_inside_tree():
		sun_light.look_at_from_position(Vector3(3, -6, 0), Vector3(3, -6, 0) - sd, Vector3.UP)
		sun_light.light_color = sc
		sun_light.light_energy = lerpf(DAY_ENERGY[i], DAY_ENERGY[i + 1], k)
	env.ambient_light_color = (DAY_AMB[i] as Color).lerp(DAY_AMB[i + 1], k)
	env.ambient_light_energy = lerpf(DAY_AMB_E[i], DAY_AMB_E[i + 1], k)
	var dusk := smoothstep(0.15, 1.0, hour)
	for m in well_mats:
		(m as ShaderMaterial).set_shader_parameter("dusk", dusk)
	for n in mats:
		(mats[n] as ShaderMaterial).set_shader_parameter("night", smoothstep(0.5, 1.0, hour))
	for dm in drift_mats:
		var d_day: Color = dm.get_meta("day", Color(0.96, 0.8, 0.6))
		var d_night: Color = dm.get_meta("night", Color(0.36, 0.26, 0.45))
		dm.albedo_color = d_day.lerp(d_night, dusk)
	for pm in pillar_mats:
		if pm is ShaderMaterial:
			(pm as ShaderMaterial).set_shader_parameter("dusk", dusk)
		else:
			(pm as StandardMaterial3D).albedo_color = Color.WHITE.lerp(Color(0.52, 0.46, 0.7), dusk)
	for mm in map_mats:
		if mm is ShaderMaterial:
			(mm as ShaderMaterial).set_shader_parameter("dusk", dusk)
		else:
			(mm as StandardMaterial3D).albedo_color = Color.WHITE.lerp(Color(0.52, 0.46, 0.7), dusk)
	for f in far_mats:
		f.albedo_color = (f.get_meta("day") as Color).lerp(f.get_meta("night"), dusk)
	if nile_dusk != null:
		# kit: the painting is multiplied by rgba(13,13,68, day * 0.79) as the day goes
		var a := 0.79 * clampf(hour, 0.0, 1.0)
		nile_dusk.color = Color.WHITE.lerp(Color(13 / 255.0, 13 / 255.0, 68 / 255.0), a)


# =====================================================================================================
# Demos for the spell showcase and the visual probes (prototypes/spell_showcase.gd, tests/probe3d.gd)
# =====================================================================================================

func _real_wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


## Spell sounds by state transition (never per frame): full charge once when a spell reaches 100%, ready once when
## its failure cooldown ends. The first call only records the state, so loading or resetting a run is silent.
func _spell_audio_watch(silent := false) -> void:
	for sid in spells.order:
		var full: bool = spells.get_charge(sid) >= 100.0
		var cooling: bool = spells.get_cooldown(sid) > 0.0
		if not silent and _spell_full.has(sid):
			if full and not _spell_full[sid]:
				UiSfx.play("charge")
				_trigger_spell_awake(sid)
			if _spell_cooling[sid] and not cooling and full:
				UiSfx.play("ready")
				_trigger_spell_awake(sid)
		_spell_full[sid] = full
		_spell_cooling[sid] = cooling


## A spell becomes ready: its card pops with an elastic lean, a ring opens around it and sparks leave the pillar.
func _trigger_spell_awake(sid: String) -> void:
	var idx := spells.order.find(sid)
	if idx < 0:
		return
	spell_pulse[idx] = 1.35
	spell_ready_burst[idx] = 1.0
	spell_tilt[idx] = -1.0 if idx % 2 == 0 else 1.0
	var wp := _spell_world_pos(idx)
	var sym := int(Data.spell_def(sid).symbol)
	var col: Color = _sym_color(sym).lightened(0.3)
	for k in 8:
		var a := lerpf(-0.9, 0.9, float(k) / 7.0)
		_spark(wp, col, Vector3(cos(a) * randf_range(1.4, 3.0), sin(a) * randf_range(1.2, 2.6), 0.35),
			randf_range(0.32, 0.55), 0.16)


func demo_reset(seed_value := 7, height := 8) -> void:
	_end_sequence()
	_portrait_emotion_reset()
	ankh_fx = {}
	for uid in pieces:
		var P = pieces[uid]
		P.mi.visible = false
		free_mis.append(P.mi)
	pieces.clear()
	break_plan.clear()
	_throw_p.clear()
	_throw_dir.clear()
	_throw_to.clear()
	_frame_throws.clear()
	if mummy_fx != null:
		mummy_fx.clear()
	board.setup(seed_value, height)
	board.rise_pause = 1e9
	board.running = not paused and not choosing_upgrade and not game_over   # demos/probes drive the board directly
	apep_timer = 1e9
	apep_interval = Data.APEP_FIRST_INTERVAL
	apep_next_count = Data.APEP_FIRST_COUNT
	apep_armed = true
	mummy_timer = 1e9
	mummy_interval = Data.MUMMY_FIRST_INTERVAL
	mummy_next_count = Data.MUMMY_FIRST_COUNT
	sand_timer = 1e9
	sand_interval = Data.SAND_FIRST_INTERVAL
	sand_next_count = Data.SAND_FIRST_COUNT
	sand_armed = true
	seal_timer = 1e9
	seal_interval = Data.SEAL_FIRST_INTERVAL
	seal_next_count = Data.SEAL_FIRST_COUNT
	ink_timer = 1e9
	ink_interval = Data.INK_FIRST_INTERVAL
	ink_next_count = Data.INK_FIRST_COUNT
	metal_timer = 1e9
	metal_interval = Data.METAL_FIRST_INTERVAL
	metal_next_count = 0
	if metal_fx != null:
		metal_fx.clear()
	if tap_fx != null:
		tap_fx.clear()
	chameleon_timer = 1e9
	chameleon_interval = Data.CHAMELEON_FIRST_INTERVAL
	chameleon_next_count = Data.CHAMELEON_FIRST_COUNT
	chameleon_fx.clear()
	spells.reset()
	board.sobek.set_jaws(false, spells.open_jaws_points())
	_sync_sobek_wave()
	_sync_swap_flags()
	_spell_audio_watch(true)
	_linen_was_active = false
	_linen_prev_secs = 0
	_ankh_warned = false
	_duat_burn_prev = 0
	if linen_loop_player != null and linen_loop_player.playing:
		linen_loop_player.stop()
	if duat_loop_player != null and duat_loop_player.playing:
		duat_loop_player.stop()
	if sky_tween != null and sky_tween.is_valid():
		sky_tween.kill()
	hour = 0.0
	sky_night = false
	if run_music.night:
		run_music.restart(false)
	run_achievements.clear()
	_summary_pending = false
	_clear_ach_toasts()


func demo_line_cut(pts: Array, draw_time := 0.8, level := 1) -> void:
	spells.spells.line_cut.charge = 100.0
	spells.spells.line_cut.level = level
	_begin_spell_aim("line_cut")
	spells.ink_budget = 99.0
	await _real_wait(0.35)
	var poly: Array = []
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var n := maxi(1, int(a.distance_to(b) / 12.0))
		for k in n:
			poly.append(a.lerp(b, float(k) / n))
	poly.append(pts.back())
	aim_drawing = true
	aim_points = [poly[0]]
	var per := draw_time / poly.size()
	for i in range(1, poly.size()):
		aim_points.append(poly[i])
		await _real_wait(per)
	aim_drawing = false
	aim_strokes.append(aim_points.duplicate())
	aim_points.clear()
	await _real_wait(0.1)
	_finish_line_cut()


func demo_sun_beam(from_col: int, to_col: int, level := 1) -> void:
	spells.spells.sun_beam.charge = 100.0
	spells.spells.sun_beam.level = level
	sun_beam_col = from_col
	_begin_spell_aim("sun_beam")
	spell_fx.sun_aim_move(from_col)
	await _real_wait(0.6)
	var steps := absi(to_col - from_col)
	for i in steps:
		sun_beam_col += signi(to_col - from_col)
		spell_fx.sun_aim_move(sun_beam_col)
		await _real_wait(0.22)
	await _real_wait(0.35)
	_fire_sun_beam(to_col)


## Showcase-only finger: a fingertip ring with a short trail, drawn above everything, so the videos show the
## gesture the player makes. The touches themselves are real input events through the game's own handlers.
var _finger_layer: Control
var _finger := Vector2(-100, -100)
var _finger_down := false
var _finger_trail: Array = []
var _finger_pulse := 0.0
var _step_lbl: Label


func _finger_draw(ci: Control) -> void:
	_finger_pulse = maxf(0.0, _finger_pulse - get_process_delta_time() / maxf(0.05, Engine.time_scale) * 2.5)
	for i in range(1, _finger_trail.size()):
		var a := float(i) / _finger_trail.size()
		ci.draw_line(_finger_trail[i - 1], _finger_trail[i], Color(1, 1, 1, 0.5 * a), 10.0 * a + 2.0, true)
	if _finger.x < 0.0:
		return
	if _finger_pulse > 0.0:
		ci.draw_arc(_finger, 34.0 + 40.0 * (1.0 - _finger_pulse), 0.0, TAU, 40, Color(1, 1, 1, _finger_pulse), 4.0, true)
	ci.draw_circle(_finger, 30.0, Color(1, 1, 1, 0.38 if _finger_down else 0.18))
	ci.draw_arc(_finger, 30.0, 0.0, TAU, 40, Color(1, 1, 1, 0.95), 4.0, true)
	ci.draw_arc(_finger, 32.0, 0.0, TAU, 40, Color(0, 0, 0, 0.4), 2.0, true)


func _finger_setup() -> void:
	if _finger_layer != null:
		return
	var layer := CanvasLayer.new()
	layer.layer = 47
	add_child(layer)
	_finger_layer = DrawBox.new(_finger_draw, Vector2(720, 1280))
	_finger_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_finger_layer)
	_step_lbl = _font_label("", 34, Color("fff3d0"), "display")
	_step_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step_lbl.position = Vector2(0, 1120)
	_step_lbl.size = Vector2(720, 60)
	_step_lbl.add_theme_color_override("font_outline_color", Color("1a120c"))
	_step_lbl.add_theme_constant_override("outline_size", 12)
	layer.add_child(_step_lbl)


func _finger_event(pos: Vector2, pressed, motion: bool) -> void:
	var vp := get_viewport()
	var ev: InputEvent
	if motion:
		var m := InputEventMouseMotion.new()
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		ev = m
	else:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = pressed
		ev = b
	ev.position = vp.get_final_transform() * pos
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _finger_move(to: Vector2, dur: float, down: bool) -> void:
	var from := _finger if _finger.x >= 0.0 else to + Vector2(120, 160)
	var steps := maxi(1, int(dur * 60.0))
	for k in steps:
		var t := float(k + 1) / steps
		t = t * t * (3.0 - 2.0 * t)
		_finger = from.lerp(to, t)
		_finger_trail.append(_finger)
		if _finger_trail.size() > 14:
			_finger_trail.pop_front()
		if down:
			_finger_event(_finger, true, true)
		_finger_layer.queue_redraw()
		await get_tree().process_frame
	_finger_trail.clear()


func _finger_press(down: bool) -> void:
	_finger_down = down
	if down:
		_finger_pulse = 1.0
	_finger_event(_finger, down, false)
	await get_tree().process_frame


## The whole Sun Beam gesture with real touches: tap the spell, hold the sun and drag it over a column, swipe down.
func demo_sun_beam_gesture(from_col: int, to_col: int, level: int) -> void:
	_finger_setup()
	spells.spells.sun_beam.charge = 100.0
	spells.spells.sun_beam.level = level
	_step_lbl.text = "TOQUE NA MAGIA"
	var medal := left_pillar.position + Vector2(SPELL_X, SPELL_Y0 + SPELL_DY * spells.order.find("sun_beam"))
	await _finger_move(medal, 0.45, false)
	await _real_wait(0.15)
	await _finger_press(true)
	await _real_wait(0.08)
	await _finger_press(false)
	await _real_wait(0.35)
	_step_lbl.text = "SEGURE O SOL E ARRASTE"
	var sun_at := Vector2(BOARD_POS.x + (from_col + 0.5) * Board.CELL, BOARD_POS.y + 44.0)
	await _finger_move(sun_at, 0.35, false)
	await _finger_press(true)
	await _real_wait(0.25)
	await _finger_move(Vector2(BOARD_POS.x + (to_col + 0.5) * Board.CELL, sun_at.y), 0.2 * absi(to_col - from_col) + 0.2, true)
	await _real_wait(0.3)
	_step_lbl.text = "DESLIZE PARA BAIXO"
	await _real_wait(0.25)
	await _finger_move(_finger + Vector2(0, 150), 0.12, true)
	await _finger_press(false)
	_finger_trail.clear()
	await _real_wait(0.15)
	_finger = Vector2(-100, -100)
	_finger_layer.queue_redraw()
	_step_lbl.text = ""


func _tap_medallion(idx: int) -> void:
	var medal := left_pillar.position + Vector2(SPELL_X, SPELL_Y0 + SPELL_DY * idx)
	await _finger_move(medal, 0.3, false)
	await _real_wait(0.08)
	await _finger_press(true)
	await _real_wait(0.06)
	await _finger_press(false)
	await _real_wait(0.25)


## The whole Line cut gesture with real touches: tap the spell, draw the stroke(s) on the board.
func demo_line_cut_gesture(level: int) -> void:
	_finger_setup()
	spells.spells.line_cut.charge = 100.0
	spells.spells.line_cut.level = level
	_step_lbl.text = "TOQUE NA MAGIA"
	await _tap_medallion(0)
	_step_lbl.text = "DESENHE NO TABULEIRO"
	var p0 := Vector2(BOARD_POS.x + 1.5 * Board.CELL, BOARD_POS.y + 5.0 * Board.CELL)
	await _finger_move(p0, 0.2, false)
	await _finger_press(true)
	var reach := 240.0 if level >= 3 else 160.0          # level 3: a longer ink bar, a longer stroke
	await _finger_move(p0 + Vector2(0, 240), 0.22, true)
	await _finger_move(p0 + Vector2(reach, 240), 0.2, true)
	await _finger_press(false)
	if level >= 2:
		_step_lbl.text = "SEGUNDO TRAÇO"
		var q0 := Vector2(BOARD_POS.x + 4.5 * Board.CELL, BOARD_POS.y + 6.2 * Board.CELL)
		await _finger_move(q0, 0.15, false)
		await _finger_press(true)
		await _finger_move(q0 + Vector2(0, 160.0 if level >= 3 else 96.0), 0.15, true)
		await _finger_press(false)
	_finger = Vector2(-100, -100)
	_finger_layer.queue_redraw()
	_step_lbl.text = ""


## Scripted board of the metal block demos: rows from the bottom up, two characters per cell (".." empty, "3 " symbol 3,
## "3m" metal block of symbol 3).
func _metal_demo_board(rows: Array) -> void:
	demo_reset(11, 4)
	for r in Board.ROWS:
		for c in Board.COLS:
			board.grid[r][c] = null
	for i in rows.size():
		var row: String = rows[i]
		for c in Board.COLS:
			var cell := row.substr(c * 3, 2)
			if cell == "..":
				continue
			var b = board.new_block(int(cell.substr(0, 1)))
			b.sp = "metal" if cell.ends_with("m") else ""
			board.grid[Board.ROWS - 1 - i][c] = b


## A metal block enters falling from the sky on column c.
func _metal_demo_drop(c: int, sym: int) -> void:
	var b = board.new_block(sym)
	b.sp = "metal"
	b.s = Board.S.FALL
	b.fy = -Board.CELL * 2.0
	board.grid[0][c] = b


## Drags the block at `from` toward column `to_col` like a finger would, then lets go.
func _metal_demo_drag(from: Vector2i, to_col: int, dur := 0.35) -> void:
	var a: Vector2 = board.cell_center(from)
	var b: Vector2 = board.cell_center(Vector2i(to_col, from.y))
	board.press(a)
	await _real_wait(0.22)
	for i in 10:
		board.drag(a.lerp(b, float(i + 1) / 10.0))
		await _real_wait(dur / 10.0)
	await _real_wait(0.25)
	board.release()


## The whole Divine Light gesture: tap the spell, draw the triangle, then make matches under the light.
func demo_divine_gesture(level: int) -> void:
	_finger_setup()
	spells.spells.divine_light.charge = 100.0
	spells.spells.divine_light.level = level
	_step_lbl.text = "TOQUE NA MAGIA"
	await _tap_medallion(2)
	_step_lbl.text = "DESENHE O TRIÂNGULO"
	var mid := BOARD_POS + Vector2(Board.COLS * Board.CELL * 0.5, Board.ROWS * Board.CELL * 0.5)
	await _finger_move(mid + Vector2(0, -110), 0.3, false)
	await _finger_press(true)
	await _finger_move(mid + Vector2(110, 90), 0.2, true)
	await _finger_move(mid + Vector2(-110, 90), 0.2, true)
	await _finger_move(mid + Vector2(0, -110), 0.2, true)
	await _finger_press(false)
	_finger = Vector2(-100, -100)
	_finger_layer.queue_redraw()
	_step_lbl.text = "A LUZ MOSTRA AS COMBINAÇÕES"
	await _real_wait(0.9)
	_step_lbl.text = "FAÇA UMA COMBINAÇÃO"
	await demo_divine_light(level, 2, false)
	_step_lbl.text = ""


func demo_divine_light(level := 1, matches := 2, do_cast := true) -> void:
	if do_cast:
		spells.spells.divine_light.charge = 100.0
		spells.spells.divine_light.level = level
		spells.cast_divine_light(board)
		spell_fx.divine_cast()
		matchable_refresh_t = 0.0
		_sfx("divine_light", 1.0, -3.0, 0.08)   # Option A "Luz morna", chosen by the creator (2026-12-16)
	await _real_wait(0.9)
	for m in matches:
		var done := false
		for r in range(Board.ROWS - 1, -1, -1):
			for c in Board.COLS - 1:
				var a = board.grid[r][c]
				var b = board.grid[r][c + 1]
				if a == null or b == null or a.s != Board.S.IDLE or b.s != Board.S.IDLE or a.t == b.t:
					continue
				board.grid[r][c] = b
				board.grid[r][c + 1] = a
				var found: bool = not board.find_matches().is_empty()
				board.grid[r][c] = a
				board.grid[r][c + 1] = b
				if found:
					board.try_swap(r, c)
					done = true
					break
			if done:
				break
		await _real_wait(1.3)


## Light Burst on a fresh board: cast (the stones get marked), then a match that includes a marked stone.
func demo_light_burst(level := 1) -> void:
	demo_reset(11, 8)
	await _real_wait(0.8)
	spells.spells.light_burst.charge = 100.0
	spells.spells.light_burst.level = level
	var cast: Dictionary = spells.cast_light_burst(board)
	spell_fx.light_burst_mark(cast.marked)
	_sfx("phase", 1.2, -3.0)
	await _real_wait(1.4)
	for m in cast.marked:
		var c0 := clampi(m.x, 0, Board.COLS - 3)
		var row := [Vector2i(c0, m.y), Vector2i(c0 + 1, m.y), Vector2i(c0 + 2, m.y)]
		if not row.has(m):
			row[0] = m
		board.destroy_cells(row, false, "")
		await _real_wait(1.5)
	await _real_wait(0.8)


var _caption: Label


func _showcase_caption(text: String) -> void:
	if _caption == null:
		var layer := CanvasLayer.new()
		layer.layer = 45
		add_child(layer)
		_caption = _font_label("", 22, Color("f3ead6"), "display")
		_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_caption.position = Vector2(0, 1244)
		_caption.size = Vector2(720, 60)
		_caption.add_theme_color_override("font_outline_color", Color("1a120c"))
		_caption.add_theme_constant_override("outline_size", 10)
		layer.add_child(_caption)
	_caption.text = text


## One showcase demo on a fresh, fixed board.
func run_showcase_demo(spell_id: String, level := 1) -> void:
	demo_reset(11, 8)
	await _real_wait(0.8)
	match spell_id:
		"line_cut":
			await demo_line_cut_gesture(level)
			await _real_wait(1.8)
		"sun_beam":
			await demo_sun_beam_gesture(0, 3, level)
			await _real_wait(2.2)
		"divine_light":
			await demo_divine_gesture(level)
			await _real_wait(1.2)


## Fixed board with three independent matching swaps: (11,0), then (11,1), then (10,4) (sequence probe/tests).
func stage_sequence_board() -> void:
	board._empty_grid()
	var cells := [[9, 0, 0], [10, 0, 0], [11, 0, 1], [11, 1, 0],
		[9, 2, 1], [10, 2, 1], [11, 2, 2],
		[9, 5, 3], [11, 5, 3], [10, 4, 3], [10, 5, 4],
		[11, 3, 2], [11, 4, 3]]
	for cell in cells:
		board.grid[cell[0]][cell[1]] = board.new_block(cell[2])
	board.rise_pause = 1e9


## Visual probe hooks (tests/probe3d.gd): stage a moment and capture it.
func probe_scenario(name: String, probe) -> void:
	probe_lock = true    # recordings: OS back/focus requests must not pause the scripted scene
	count_back = false   # and their moves after a choice are timed without the 3-2-1
	match name:
		"divine_sound":
			# New Divine Light cast sound (Option A "Luz morna", chosen 2026-12-16): tap the pyramid medallion,
			# trace the triangle, cast, then make a match under Divine Light.
			_finger_setup()
			var d_movie := Engine.get_write_movie_path() != ""
			demo_reset(11, 8)
			score = 0
			shown_score = 0.0
			phase = 1
			stage_sequence_board()
			await _real_wait(0.9)
			_showcase_caption("LUZ DIVINA — SOM NOVO: OPÇÃO A (LUZ MORNA)")
			spells.spells.divine_light.charge = 100.0
			await _real_wait(0.3)
			await _tap_medallion(2)
			await _real_wait(0.35)
			var dmid := BOARD_POS + Vector2(Board.COLS * Board.CELL * 0.5, Board.ROWS * Board.CELL * 0.5)
			var dA := dmid + Vector2(0, -110)
			var dB := dmid + Vector2(110, 90)
			var dC := dmid + Vector2(-110, 90)
			await _finger_move(dA, 0.25, false)
			await _finger_press(true)
			await _finger_move(dB, 0.32, true)
			await _finger_move(dC, 0.32, true)
			await _finger_move(dA, 0.32, true)
			if not d_movie:
				await probe._shot("divine_1_tracing")
			await _finger_press(false)
			await _real_wait(0.28)
			if not d_movie:
				await probe._shot("divine_2_cast")
			await _real_wait(0.65)
			_finger = Vector2(-100, -100)
			_finger_layer.queue_redraw()
			_showcase_caption("LUZ DIVINA ATIVA: MATCH VALE 1,5×")
			board.try_swap(11, 0)
			await _real_wait(0.5)
			if not d_movie:
				await probe._shot("divine_3_match")
			await _real_wait(1.2)
			_showcase_caption("")
		"grades":
			# Drawing spells (Divine Light triangle, Light Burst X): every tier from PERFECT down to the miss slab.
			_finger_setup()
			var g_movie := Engine.get_write_movie_path() != ""   # movie: no PNG saves mid-gesture (they stall the aim clock)
			var gmid := BOARD_POS + Vector2(Board.COLS * Board.CELL * 0.5, Board.ROWS * Board.CELL * 0.5)
			var gtri := [gmid + Vector2(0, -110), gmid + Vector2(110, 90), gmid + Vector2(-110, 90)]
			var ga1 := gmid + Vector2(-95, -95)
			var gb1 := gmid + Vector2(95, 95)
			var ga2 := gmid + Vector2(95, -95)
			var gb2 := gmid + Vector2(-95, 95)
			# 1. Divine Light: clean triangle = PERFECT
			demo_reset(11, 8)
			score = 0
			shown_score = 0.0
			phase = 1
			await _real_wait(0.8)
			_showcase_caption("LUZ DIVINA: DESENHE O TRIÂNGULO")
			spells.spells.divine_light.charge = 100.0
			_begin_spell_aim("divine_light")
			await _real_wait(0.25)
			await _finger_move(gtri[0], 0.25, false)
			await _finger_press(true)
			await _finger_move(gtri[1], 0.35, true)
			await _finger_move(gtri[2], 0.35, true)
			await _finger_move(gtri[0], 0.35, true)
			if not g_movie:
				await probe._shot("grade_1_divine_tracing")
			await _finger_press(false)
			await _real_wait(0.25)
			if not g_movie:
				await probe._shot("grade_2_divine_perfect")
			await _real_wait(1.3)
			_finger = Vector2(-100, -100)
			_finger_layer.queue_redraw()
			# 2. Divine Light: two sides (~78% correct) = GOOD (+500)
			demo_reset(11, 8)
			score = 0
			shown_score = 0.0
			phase = 1
			await _real_wait(0.6)
			_showcase_caption("LUZ DIVINA: 2 LADOS = GOOD")
			spells.spells.divine_light.charge = 100.0
			_begin_spell_aim("divine_light")
			await _real_wait(0.25)
			await _finger_move(gtri[0], 0.25, false)
			await _finger_press(true)
			await _finger_move(gtri[1], 0.3, true)
			await _finger_move(gtri[2], 0.3, true)
			await _finger_press(false)
			await _real_wait(0.25)
			if not g_movie:
				await probe._shot("grade_3_divine_good")
			await _real_wait(1.3)
			_finger = Vector2(-100, -100)
			_finger_layer.queue_redraw()
			# 3. Divine Light: one side (~45% correct) = NICE (+100)
			demo_reset(11, 8)
			score = 0
			shown_score = 0.0
			phase = 1
			await _real_wait(0.6)
			_showcase_caption("LUZ DIVINA: 1 LADO = NICE")
			spells.spells.divine_light.charge = 100.0
			_begin_spell_aim("divine_light")
			await _real_wait(0.25)
			await _finger_move(gtri[0], 0.25, false)
			await _finger_press(true)
			await _finger_move(gtri[1], 0.35, true)
			await _finger_press(false)
			await _real_wait(0.25)
			if not g_movie:
				await probe._shot("grade_4_divine_nice")
			await _real_wait(1.3)
			_finger = Vector2(-100, -100)
			_finger_layer.queue_redraw()
			# 4. Divine Light: wrong scribble far from the stencil = Try again! (loses 250 points, spell still casts)
			demo_reset(11, 8)
			score = 0
			shown_score = 0.0
			phase = 1
			await _real_wait(0.6)
			_showcase_caption("LUZ DIVINA: DESENHO ERRADO = SEM PONTOS")
			spells.spells.divine_light.charge = 100.0
			_begin_spell_aim("divine_light")
			await _real_wait(0.25)
			await _finger_move(Vector2(210, 360), 0.2, false)
			await _finger_press(true)
			await _finger_move(Vector2(310, 320), 0.2, true)
			await _finger_move(Vector2(410, 380), 0.2, true)
			await _finger_move(Vector2(500, 330), 0.2, true)
			await _finger_press(false)
			await _real_wait(0.25)
			if not g_movie:
				await probe._shot("grade_5_divine_try_again")
			await _real_wait(1.3)
			_finger = Vector2(-100, -100)
			_finger_layer.queue_redraw()
			# 5. Light Burst: X in two strokes = PERFECT
			demo_reset(11, 8)
			score = 0
			shown_score = 0.0
			phase = 1
			await _real_wait(0.6)
			_showcase_caption("EXPLOSÃO DE LUZ: DESENHE O X")
			spells.spells.light_burst.charge = 100.0
			_begin_spell_aim("light_burst")
			await _real_wait(0.25)
			await _finger_move(ga1, 0.25, false)
			await _finger_press(true)
			await _finger_move(gb1, 0.3, true)
			await _finger_press(false)
			if not g_movie:
				await probe._shot("grade_6_burst_first_stroke")
			await _finger_move(ga2, 0.25, false)
			await _finger_press(true)
			await _finger_move(gb2, 0.3, true)
			await _finger_press(false)
			await _real_wait(0.25)
			if not g_movie:
				await probe._shot("grade_7_burst_perfect")
			await _real_wait(1.3)
			_finger = Vector2(-100, -100)
			_finger_layer.queue_redraw()
			# 6. Light Burst: half an X (2 strokes) = GOOD
			demo_reset(11, 8)
			score = 0
			shown_score = 0.0
			phase = 1
			await _real_wait(0.6)
			_showcase_caption("EXPLOSÃO DE LUZ: X INCOMPLETO")
			spells.spells.light_burst.charge = 100.0
			_begin_spell_aim("light_burst")
			await _real_wait(0.25)
			await _finger_move(ga1, 0.25, false)
			await _finger_press(true)
			await _finger_move(gb1, 0.3, true)
			await _finger_press(false)
			await _finger_move(ga2, 0.25, false)
			await _finger_press(true)
			await _finger_move(gmid, 0.2, true)
			await _finger_press(false)
			await _real_wait(0.25)
			if not g_movie:
				await probe._shot("grade_8_burst_good")
			await _real_wait(1.3)
			_finger = Vector2(-100, -100)
			_finger_layer.queue_redraw()
			_showcase_caption("")
		"sequence":
			get_viewport().gui_disable_input = true
			demo_reset(11, 8)
			await _real_wait(1.0)
			_showcase_caption("SEQUÊNCIA: 1º MATCH ABRE A LINHA DE 2 S")
			stage_sequence_board()
			await _real_wait(0.8)
			await probe._shot("seq_0_before")
			board.try_swap(11, 0)
			await _real_wait(0.28)
			await probe._shot("seq_1_start")
			_showcase_caption("2º MATCH EM 2 S: PONTOS ×2")
			await _real_wait(0.5)
			board.try_swap(11, 1)
			await _real_wait(0.28)
			await probe._shot("seq_2_x2")
			_showcase_caption("3º MATCH EM 2 S: PONTOS ×4")
			await _real_wait(0.5)
			board.try_swap(10, 4)
			await _real_wait(0.28)
			await probe._shot("seq_3_x4")
			_showcase_caption("JOGADA SEM MATCH: SEQUÊNCIA TERMINA")
			await _real_wait(0.4)
			board.try_swap(11, 3)
			await _real_wait(0.2)
			await probe._shot("seq_4_fail_ends")
			await _real_wait(0.6)
			_showcase_caption("NOVA SEQUÊNCIA: ESPERA DE 2 S")
			demo_reset(11, 8)
			await _real_wait(0.5)
			stage_sequence_board()
			await _real_wait(0.4)
			board.try_swap(11, 0)
			await _real_wait(0.35)
			await probe._shot("seq_5_restart")
			await _real_wait(1.45)
			await probe._shot("seq_6_low_time")
			_showcase_caption("TEMPO ESGOTADO: SEQUÊNCIA TERMINA")
			await _real_wait(0.85)
			await probe._shot("seq_7_timeout_ends")
			_showcase_caption("")
			get_viewport().gui_disable_input = false
		"dusk":
			for hv in [0.0, 0.33, 0.66, 1.0]:
				hour = hv
				_apply_daylight(true)
				await probe._wait(0.6)
				await probe._shot("dusk_%d" % int(hv * 100))
		"pillar":
			demo_reset(11, 6)
			await _real_wait(0.6)
			demo_pillar_drag(760.0, 560.0, 0.6)
			await probe.record("pillar", 60)
		# --- review recordings of items built but never shown to the creator (2026-12-11) ---
		"review_break":
			get_viewport().gui_disable_input = true
			demo_reset(11, 9)
			_showcase_caption("DESTRUIÇÃO: ESTILHAÇO")
			await _real_wait(0.8)
			var rows := [11, 10, 9, 11, 10, 9, 8, 11]
			for i in rows.size():
				var c0 := (i * 2) % 4
				board.destroy_cells([Vector2i(c0, rows[i]), Vector2i(c0 + 1, rows[i]), Vector2i(c0 + 2, rows[i])], false, "")
				await _real_wait(1.1)
			await _real_wait(1.0)
			get_viewport().gui_disable_input = false
		"review_pillar":
			get_viewport().gui_disable_input = true
			demo_reset(11, 3)
			_showcase_caption("PILAR DIREITO: DESLIZE PARA CIMA")
			await _real_wait(1.5)
			await demo_pillar_drag(900.0, 680.0, 0.8)
			await _real_wait(1.5)
			await demo_pillar_drag(900.0, 760.0, 0.6)
			await _real_wait(2.0)
			get_viewport().gui_disable_input = false
		"review_dusk":
			get_viewport().gui_disable_input = true
			demo_reset(11, 7)
			_showcase_caption("PÔR DO SOL → NOITE (ACELERADO)")
			await _real_wait(1.0)
			var n := 360
			for k in n + 1:
				hour = float(k) / n
				_apply_daylight(true)
				await get_tree().process_frame
			await _real_wait(1.5)
			get_viewport().gui_disable_input = false
		"review_relic":
			get_viewport().gui_disable_input = true
			demo_reset(11, 7)
			await _real_wait(1.0)
			phase = 3
			_open_relic_modal(_roll_relic_offer())
			await _real_wait(2.6)
			print("relic offer cards: ", relic_layer.cards.size())
			relic_layer.choose(0)
			await _real_wait(1.6)
			print("relics after pick: ", relics, " mods: ", relic_mods, " rise: ", board.rise_speed, " charge_mult: ", spells.charge_mult)
		"sand_block":
			# Negative sand block: dropped by Apep, worn by player swaps (3 swaps crumble it), crushed by a falling
			# block; shows the sand veil filter (chosen option A) and the sand-grain particles.
			get_viewport().gui_disable_input = true
			var s_movie := Engine.get_write_movie_path() != ""
			demo_reset(11, 8)
			_showcase_caption("BLOCO DE AREIA: NEGATIVO (3 TROCAS OU QUEDA EM CIMA)")
			await _real_wait(0.5)
			# trigger the real sand wave: burnt-yellow forecast card, banner and the drop
			time = 31.0
			phase = 2
			sand_interval = 40.0
			sand_next_count = 3
			sand_timer = 1.6
			await _real_wait(1.0)
			if not s_movie:
				await probe._shot("sand_0_forecast")
			await _real_wait(0.95)
			if not s_movie:
				await probe._shot("sand_0b_banner")
			await _real_wait(1.5)
			if not s_movie:
				await probe._shot("sand_1_intact")
			# pick a settled sand block whose neighbour swap does not create a match
			var cell := Vector2i(-1, -1)
			var sc := 0
			for r in Board.ROWS:
				for c in Board.COLS:
					var b = board.grid[r][c]
					if b == null or b.sp != "sand" or b.s != Board.S.IDLE or b.fy < 0.0:
						continue
					for cc in [c - 1, c]:
						if cc < 0 or cc + 1 >= Board.COLS:
							continue
						var a0 = board.grid[r][cc]
						var b0 = board.grid[r][cc + 1]
						if a0 == null and b0 == null:
							continue
						board.grid[r][cc] = b0
						board.grid[r][cc + 1] = a0
						var ok: bool = board.find_matches().is_empty()
						board.grid[r][cc] = a0
						board.grid[r][cc + 1] = b0
						if ok:
							cell = Vector2i(c, r)
							sc = cc
							break
					if cell.x >= 0:
						break
				if cell.x >= 0:
					break
			var sr: int = cell.y
			_showcase_caption("1a TROCA: A AREIA SE DESGASTA")
			board.try_swap(sr, sc)
			await _real_wait(0.30)
			if not s_movie:
				await probe._shot("sand_2_worn1")
			await _real_wait(0.95)
			_showcase_caption("2a TROCA: QUASE TODA A AREIA CAIU")
			board.try_swap(sr, sc)
			await _real_wait(0.30)
			if not s_movie:
				await probe._shot("sand_3_worn2")
			await _real_wait(0.95)
			_showcase_caption("3a TROCA: O BLOCO SE DESFAZ EM AREIA")
			board.try_swap(sr, sc)
			await _real_wait(0.16)
			if not s_movie:
				await probe._shot("sand_4_crumble")
			await _real_wait(1.0)
			if not s_movie:
				await probe._shot("sand_5_gone")
			# a falling block landing on a sand block crushes it and drops into its cell
			_showcase_caption("BLOCO CAI EM CIMA: O BLOCO DE AREIA SE DESFAZ")
			var crush := Vector2i(-1, -1)
			for r in range(1, Board.ROWS):
				for c in Board.COLS:
					var b2 = board.grid[r][c]
					if b2 != null and b2.sp == "sand" and b2.s == Board.S.IDLE and b2.fy >= 0.0 and crush.x < 0:
						crush = Vector2i(c, r)
			if crush.x >= 0 and crush.y >= 2:
				board.grid[crush.y - 1][crush.x] = null
				var fb = board.new_block(1)
				board.grid[crush.y - 2][crush.x] = fb
				await _real_wait(0.42)
				if not s_movie:
					await probe._shot("sand_6_crushed")
				await _real_wait(1.2)
				if not s_movie:
					await probe._shot("sand_7_after_crush")
			_showcase_caption("")
			await _real_wait(0.4)
			get_viewport().gui_disable_input = false
		"seal_block":
			# Negative seal block (creator's pick C "Bulla de Argila"): own wave, 6 taps (cracks open the 3 stone
			# pieces), spells sealed while it is on the board (cards carry the seal overlay, aiming is refused).
			get_viewport().gui_disable_input = true
			var s_movie := Engine.get_write_movie_path() != ""
			demo_reset(11, 8)
			for sid in spells.order:
				spells.spells[sid].charge = 100.0
			_showcase_caption("BLOCO DE SELO: UNIVERSAL, 6 TOQUES, SELA AS MAGIAS")
			await _real_wait(0.5)
			time = 31.0
			phase = 6
			seal_interval = 46.0
			seal_next_count = 2
			seal_timer = 1.6
			await _real_wait(1.0)
			if not s_movie:
				await probe._shot("seal_0_forecast")
			await _real_wait(0.95)
			if not s_movie:
				await probe._shot("seal_0b_banner")
			await _real_wait(1.8)
			if not s_movie:
				await probe._shot("seal_1_intact")
			_showcase_caption("MAGIAS SELADAS: TENTAR CONJURAR E RECUSADO")
			_begin_spell_aim("line_cut")
			await _real_wait(0.30)
			if not s_movie:
				await probe._shot("seal_2_spell_denied")
			var cell := Vector2i(-1, -1)
			for r in Board.ROWS:
				for c in Board.COLS:
					var b = board.grid[r][c]
					if b != null and b.sp == "seal" and b.s == Board.S.IDLE and b.fy >= 0.0 and cell.x < 0:
						cell = Vector2i(c, r)
			if cell.x >= 0:
				for i in 5:
					_showcase_caption("TOQUE %d DE 6: O BLOCO RACHA" % (i + 1))
					board.tap_seal(cell)
					await _real_wait(0.40 if i < 4 else 0.55)
					if not s_movie and i in [0, 2, 4]:
						await probe._shot("seal_3_tap%d" % (i + 1))
				_showcase_caption("6o TOQUE: O SELO QUEBRA")
				board.tap_seal(cell)
				await _real_wait(0.14)
				if not s_movie:
					await probe._shot("seal_4_break")
				await _real_wait(1.2)
				if not s_movie:
					await probe._shot("seal_5_after")
			_showcase_caption("")
			await _real_wait(0.4)
			get_viewport().gui_disable_input = false
		"ink_block":
			# Special ink block (creator's pick B "Pigmentos em Mancha", 2026-12-21): own wave from phase 8, card + banner,
			# the block lands, charges for 0.4 s, paints its 8 neighbours every 8 s (laterals at once, diagonals 3 frames
			# later), universal match, destroyed by powers. Movie Maker video + stills.
			get_viewport().gui_disable_input = true
			var i_movie := Engine.get_write_movie_path() != ""
			demo_reset(11, 8)
			for sid in spells.order:
				spells.spells[sid].charge = 100.0
			_showcase_caption("BLOCO DE TINTA: PINTA OS 8 VIZINHOS A CADA 8 s")
			await _real_wait(0.5)
			time = 40.0
			phase = 8
			ink_interval = 50.0
			ink_next_count = 1
			ink_timer = 1.6
			await _real_wait(1.0)
			if not i_movie:
				await probe._shot("ink_0_forecast")
			await _real_wait(0.95)
			if not i_movie:
				await probe._shot("ink_0b_banner")
			var waited := 0.0
			while board.ink_origins().is_empty() and waited < 6.0:
				await _real_wait(0.1)
				waited += 0.1
			await _real_wait(0.6)
			# demo: a second ink block sits in the middle of the stack so the 8 neighbours are all there to be painted
			var mid_cell := Vector2i(-1, -1)
			for rr in range(9, 6, -1):
				for cc in range(1, 5):
					if mid_cell.x >= 0:
						continue
					var keep = board.grid[rr][cc]
					if keep == null:
						continue
					var trial = board.new_block(0)
					trial.sp = "ink"
					board.grid[rr][cc] = trial
					if board.find_matches().is_empty():
						mid_cell = Vector2i(cc, rr)
					else:
						board.grid[rr][cc] = keep
			await _real_wait(0.3)
			if not i_movie:
				await probe._shot("ink_1_landed")
			_showcase_caption("RELOGIO GLOBAL DE 8 s: O BLOCO CARREGA")
			board.ink_clock = Board.INK_PULSE - 0.9
			await _real_wait(0.62)
			if not i_movie:
				await probe._shot("ink_2_charging")
			await _real_wait(0.30)
			if not i_movie:
				await probe._shot("ink_3_shots")
			await _real_wait(0.28)
			if not i_movie:
				await probe._shot("ink_4_painted")
			_showcase_caption("OS VIZINHOS VIRAM OUTROS TIPOS ALEATORIOS")
			await _real_wait(1.6)
			if not i_movie:
				await probe._shot("ink_5_after")
			_showcase_caption("")
			await _real_wait(0.4)
			get_viewport().gui_disable_input = false
		"metal_block", "metal_block_1", "metal_block_2", "metal_block_3", "metal_block_4", "metal_block_5":
			# Negative metal block, every rule: 1 card, countdown, banner, fall and crush; 2 the lateral lock and the free slide;
			# 3 the stacked fall and the chain; 4 the match and a power; 5 a wave of three (phase 13+).
			get_viewport().gui_disable_input = true
			var mb_part := int(name.trim_prefix("metal_block_")) if name != "metal_block" else 0
			run_music.muted = true
			if mb_part in [0, 1]:
				demo_reset(11, 5)
				_showcase_caption("FASE 9: A CARTA AVISA NOS ÚLTIMOS 10 s")
				time = 40.0
				last_move = time - stall_time   # no idle hint: the glow is not part of this block
				phase = 9
				metal_timer = 4.3
				await _real_wait(4.2)
				_showcase_caption("CAI E ESMAGA 1 BLOCO: O RESTO DA COLUNA FICA")
				await _real_wait(2.6)
				phase = 1
			if mb_part in [0, 2]:
				_metal_demo_board(["0  1  2  3  4  1 ", "2  3  4m 1  .. .."])
				_showcase_caption("COM VIZINHO DO LADO ELE NÃO SAI DO LUGAR")
				await _real_wait(0.7)
				await _metal_demo_drag(Vector2i(2, 10), 4)
				await _real_wait(0.5)
				_metal_demo_board(["0  1  2  3  4  1 ", "2  .. 4m .. .. .."])
				_showcase_caption("SEM VIZINHOS: DESLIZA PARA A CASA VAZIA")
				await _real_wait(0.6)
				await _metal_demo_drag(Vector2i(2, 10), 5, 0.6)
				await _real_wait(0.7)
			if mb_part in [0, 3]:
				_metal_demo_board(["0  2  0  2  4  1 ", "5  5  3  5  1  0 ", "1  0  1  4  .. ..", ".. .. 4m .. .. .."])
				_showcase_caption("CAINDO JUNTO, ESMAGA O BLOCO EM QUE ESTAVA APOIADO")
				await _real_wait(0.9)
				board.try_swap(10, 2)
				await _real_wait(2.9)
				_metal_demo_board(["0  1  3  2  1  0 ", "4  4  2  1  3  2 "])
				_showcase_caption("LINHA FEITA DEPOIS DE ESMAGAR CONTA COMO CHAIN")
				await _real_wait(0.6)
				_metal_demo_drop(2, 4)
				await _real_wait(2.6)
			if mb_part in [0, 4]:
				_metal_demo_board(["1  2  0  4  1  2 ", "0  0m 3  0  2  1 "])
				_showcase_caption("1 MATCH COM O PRÓPRIO SÍMBOLO DESTRÓI")
				await _real_wait(0.8)
				board.try_swap(10, 2)
				await _real_wait(2.0)
				_metal_demo_board(["1  2  0  4  1  2 ", "0  4m 3  1m 2m 5 ", "2  1  4  0  5  1 "])
				_showcase_caption("PODERES TAMBÉM DESTROEM")
				await _real_wait(0.5)
				await demo_line_cut([BOARD_POS + board.cell_center(Vector2i(0, 10)), BOARD_POS + board.cell_center(Vector2i(5, 10))], 0.5)
				await _real_wait(2.4)
			if mb_part in [0, 5]:
				demo_reset(23, 6)
				time = 40.0
				last_move = time - stall_time
				phase = 13
				metal_next_count = 3
				metal_timer = 1.6
				_showcase_caption("FASE 13 EM DIANTE: DE 1 A 3 POR ONDA")
				await _real_wait(4.6)
			_showcase_caption("")
			await _real_wait(0.3)
			get_viewport().gui_disable_input = false
		"ink_sound":
			# The announcement, two pulses and a match, to hear the sounds of the ink block in the game.
			get_viewport().gui_disable_input = true
			pause_after_intro = false
			demo_reset(11, 5)
			run_music.muted = true
			_showcase_caption("ANÚNCIO: ENXURRADA")
			time = 40.0
			last_move = time - stall_time
			phase = 8
			ink_next_count = 1
			ink_timer = 0.02
			await _real_wait(3.0)
			phase = 1
			for ip_k in 2:
				if board.ink_origins().is_empty():
					board.drop_ink(1)          # the last pulse made a match with it
					await _real_wait(1.2)
				_showcase_caption("O BLOCO CARREGA E PINTA")
				board.ink_clock = Board.INK_PULSE - 0.9
				await _real_wait(2.0)
			_showcase_caption("SAI EM UM MATCH")
			if board.ink_origins().is_empty():
				board.drop_ink(1)
				await _real_wait(1.2)
			var ip_o: Array = board.ink_origins()
			if not ip_o.is_empty():
				board.destroy_cells([ip_o[0]], false, "")
			await _real_wait(1.8)
			_showcase_caption("")
			await _real_wait(0.2)
			get_viewport().gui_disable_input = false
		"metal_stills":
			# Stills of the card (countdown), the banner and the wave of three.
			get_viewport().gui_disable_input = true
			demo_reset(23, 6)
			time = 40.0
			last_move = time - stall_time
			phase = 13
			metal_next_count = 3
			metal_timer = 7.4
			await _real_wait(1.2)
			await probe._shot("card")
			metal_timer = 2.4
			await _real_wait(0.5)
			await probe._shot("card_urgent")
			await _real_wait(1.9)
			await probe._shot("fall")
			await _real_wait(0.45)
			await probe._shot("banner")
			await _real_wait(1.8)
			await probe._shot("landed")
			get_viewport().gui_disable_input = false
		"metal_look":
			# Still of the six metal blocks (one per symbol) resting among normal stones.
			get_viewport().gui_disable_input = true
			demo_reset(11, 4)
			for mi_i in 6:
				var top_r := 0
				while top_r < Board.ROWS and board.grid[top_r][mi_i] == null:
					top_r += 1
				var lb = board.new_block(mi_i)
				lb.sp = "metal"
				board.grid[top_r - 1][mi_i] = lb
			await _real_wait(1.0)
			await probe._shot("look_0")
			await _real_wait(0.45)
			await probe._shot("look_1")
			await _real_wait(0.45)
			await probe._shot("look_2")
			get_viewport().gui_disable_input = false
		"metal_crush":
			# Negative metal block: four crushes in a row with the style given by --metal-crush=A|B|C (video or stills).
			get_viewport().gui_disable_input = true
			var mc_movie := Engine.get_write_movie_path() != ""
			demo_reset(11, 5)
			run_music.muted = true
			_showcase_caption(["OPÇÃO A: PRENSADO", "OPÇÃO B: ESTILHAÇO LATERAL", "OPÇÃO C: MOÍDO A PÓ"][metal_crush_style])
			await _real_wait(0.9)
			for mc_i in 4:
				var mc_c: int = [1, 4, 2, 3][mc_i]
				var mc_b = board.new_block((mc_i * 2 + 1) % 6)
				mc_b.sp = "metal"
				mc_b.s = Board.S.FALL
				mc_b.fy = -Board.CELL * 2.0
				board.grid[0][mc_c] = mc_b
				if not mc_movie and mc_i == 0:
					await probe.record("crush", 75)
					await _real_wait(0.6)
				else:
					await _real_wait(1.9)
			_showcase_caption("")
			await _real_wait(0.3)
			get_viewport().gui_disable_input = false
		"ink_banner":
			# The three new ink-wave banner designs (creator's pick A): the wave fires and the banner plays; stills at
			# 0.2 / 0.5 / 1.0 / 1.7 / 2.3 s after the drop, or a Movie Maker video.
			get_viewport().gui_disable_input = true
			var ib_movie := Engine.get_write_movie_path() != ""
			pause_after_intro = false   # a focus loss during the entrance would open the pause menu over the capture
			demo_reset(11, 8)
			time = 40.0
			phase = 8
			ink_interval = 50.0
			ink_next_count = 1
			ink_timer = 0.02
			var ib_marks := [0.2, 0.5, 1.0, 1.7, 2.3]
			var ib_prev := 0.0
			for ib_i in ib_marks.size():
				await _real_wait(float(ib_marks[ib_i]) - ib_prev)
				ib_prev = float(ib_marks[ib_i])
				if not ib_movie:
					await probe._shot("banner_%d" % ib_i)
			await _real_wait(0.6)
			get_viewport().gui_disable_input = false
		"ink_options":
			# Stills for the card / banner options page, with --ink-color= --ink-glyph=: first the forecast card
			# (countdown 6 s), then the wave banner right after the wave fires.
			get_viewport().gui_disable_input = true
			demo_reset(11, 8)
			time = 40.0
			phase = 8
			ink_interval = 50.0
			ink_next_count = 2
			ink_timer = 6.0
			await _real_wait(1.2)
			await probe._shot("ink_card")
			ink_timer = 0.05
			await _real_wait(0.95)
			await probe._shot("ink_banner")
			get_viewport().gui_disable_input = false
		"seal_options":
			# One still for the visual options page: seal wave banner + forecast card + sealed spell cards, using the
			# options passed on the command line (--seal-color= --seal-glyph= --seal-spellfx=).
			get_viewport().gui_disable_input = true
			demo_reset(11, 8)
			for sid in spells.order:
				spells.spells[sid].charge = 100.0
			time = 31.0
			phase = 6
			seal_interval = 46.0
			seal_next_count = 3
			seal_timer = 0.9
			await _real_wait(1.95)
			await probe._shot("seal_opt")
			get_viewport().gui_disable_input = false
		"seal_block_final":
			# Negative seal block with the creator's picks (2026-12-20: colour C Pedra cinza, glyph A Lacre de argila,
			# spell effect C Ícone petrificado) and the final rules: swappable (never matches), 6 taps, spells sealed
			# and refused, destructive spells/powers destroy it. Movie Maker video + stills.
			get_viewport().gui_disable_input = true
			var f_movie := Engine.get_write_movie_path() != ""
			demo_reset(11, 8)
			for sid in spells.order:
				spells.spells[sid].charge = 100.0
			_showcase_caption("BLOCO DE SELO: UNIVERSAL, 6 TOQUES, SELA AS MAGIAS")
			await _real_wait(0.5)
			time = 31.0
			phase = 6
			seal_interval = 46.0
			seal_next_count = 2
			seal_timer = 1.6
			await _real_wait(1.0)
			if not f_movie:
				await probe._shot("f0_forecast")
			await _real_wait(0.95)
			if not f_movie:
				await probe._shot("f0b_banner")
			await _real_wait(1.8)
			if not f_movie:
				await probe._shot("f1_intact")
			_showcase_caption("MAGIAS SELADAS: TENTAR CONJURAR É RECUSADO")
			_begin_spell_aim("line_cut")
			await _real_wait(0.30)
			if not f_movie:
				await probe._shot("f2_spell_denied")
			var seals: Array = []
			for r in Board.ROWS:
				for c in Board.COLS:
					var b = board.grid[r][c]
					if b != null and b.sp == "seal" and b.s == Board.S.IDLE and b.fy >= 0.0 and seals.size() < 2:
						seals.append(Vector2i(c, r))
			if seals.size() > 0:
				var cell: Vector2i = seals[0]
				var sc := -1
				for cc in [cell.x - 1, cell.x]:
					if cc < 0 or cc + 1 >= Board.COLS:
						continue
					var a0 = board.grid[cell.y][cc]
					var b0 = board.grid[cell.y][cc + 1]
					if a0 == null or b0 == null:
						continue
					if a0 != board.grid[cell.y][cell.x] and b0 != board.grid[cell.y][cell.x]:
						continue
					board.grid[cell.y][cc] = b0
					board.grid[cell.y][cc + 1] = a0
					var ok: bool = board.find_matches().is_empty()
					board.grid[cell.y][cc] = a0
					board.grid[cell.y][cc + 1] = b0
					if ok:
						sc = cc
						break
				if sc >= 0:
					_showcase_caption("TROCAR: O BLOCO DE SELO ARRASTA, MAS NÃO COMBINA")
					board.try_swap(cell.y, sc)
					cell.x = cell.x - 1 if sc < cell.x else cell.x + 1
					await _real_wait(0.32)
					if not f_movie:
						await probe._shot("f2b_swapped")
					await _real_wait(0.45)
				for i in 5:
					_showcase_caption("TOQUE %d DE 6: O BLOCO RACHA" % (i + 1))
					board.tap_seal(cell)
					await _real_wait(0.40 if i < 4 else 0.55)
					if not f_movie and i in [0, 2, 4]:
						await probe._shot("f3_tap%d" % (i + 1))
				_showcase_caption("6º TOQUE: O SELO QUEBRA")
				board.tap_seal(cell)
				await _real_wait(0.14)
				if not f_movie:
					await probe._shot("f4_break")
				await _real_wait(1.2)
				if not f_movie:
					await probe._shot("f5_after_break")
			var cell2 := Vector2i(-1, -1)
			for r in Board.ROWS:
				for c in Board.COLS:
					var b2 = board.grid[r][c]
					if b2 != null and b2.sp == "seal" and b2.s == Board.S.IDLE and b2.fy >= 0.0 and cell2.x < 0:
						cell2 = Vector2i(c, r)
			if cell2.x >= 0:
				_showcase_caption("MAGIA DESTRUTIVA: O BLOCO DE SELO É DESTRUÍDO")
				board.destroy_cells([cell2])
				await _real_wait(0.24)
				if not f_movie:
					await probe._shot("f4b_power_destroy")
				await _real_wait(1.1)
				if not f_movie:
					await probe._shot("f5b_after_power")
			_showcase_caption("")
			await _real_wait(0.4)
			get_viewport().gui_disable_input = false
		"threat_10s":
			# Threat announcement cards (creator, 2026-12-20): no cards parked on the HUD; a wave's card appears only
			# in the last 10 s before it drops, announcing what is really about to fall, with a countdown in seconds.
			# Waits follow the real timer values so the stills and the movie land on the exact countdown seconds.
			get_viewport().gui_disable_input = true
			var ta_movie := Engine.get_write_movie_path() != ""
			demo_reset(11, 8)
			apep_timer = 1e9
			mummy_timer = 1e9
			sand_timer = 1e9
			seal_timer = 1e9
			time = 31.0
			phase = 6
			_showcase_caption("SEM CARDS PARADOS NO HUD: SÓ APARECEM 10 s ANTES DA ONDA")
			await _real_wait(0.9)
			if not ta_movie:
				await probe._shot("t0_no_cards")
			# a sand wave will drop 2 blocks in 10 s: its card appears and counts down
			sand_interval = 40.0
			sand_next_count = 2
			sand_timer = 10.0
			await _real_wait(0.22)
			if not ta_movie:
				await probe._shot("t1_sand_10s")
			_showcase_caption("O CARD APARECE 10 s ANTES, COM O CONTADOR ATÉ CAIR")
			while sand_timer > 6.9:
				await _real_wait(0.05)
			if not ta_movie:
				await probe._shot("t2_sand_7s")
			while sand_timer > 2.9:
				await _real_wait(0.05)
			if not ta_movie:
				await probe._shot("t3_sand_3s")
			while board.sand_count() < 2:
				await _real_wait(0.03)
			_showcase_caption("CAIU: BANNER + OS 2 BLOCOS DE AREIA ANUNCIADOS")
			await _real_wait(0.12)
			if not ta_movie:
				await probe._shot("t4_drop_banner")
			await _real_wait(1.9)
			if not ta_movie:
				await probe._shot("t5_after_no_cards")
			# two waves due within 10 s of each other: only their two cards show, side by side, each counting down
			mummy_interval = 30.0
			mummy_next_count = 2
			mummy_timer = 9.6
			seal_interval = 46.0
			seal_next_count = 1
			seal_timer = 8.4
			_showcase_caption("DUAS ONDAS PRÓXIMAS: SÓ OS DOIS CARDS DO QUE VAI CAIR")
			while mummy_timer > 8.7 or seal_timer > 7.5:
				await _real_wait(0.05)
			if not ta_movie:
				await probe._shot("t6_two_cards")
			while mummy_timer > 5.7 or seal_timer > 4.5:
				await _real_wait(0.05)
			if not ta_movie:
				await probe._shot("t7_two_cards_later")
			while board.seal_count() < 1:
				await _real_wait(0.05)
			await _real_wait(2.6)
			if not ta_movie:
				await probe._shot("t8_after_both")
			_showcase_caption("")
			await _real_wait(0.5)
			get_viewport().gui_disable_input = false
		"mummy_banner":
			# Red mummy banner visual (creator, 2026-12-20): multiple non-symmetric bandage strips instead of one red
			# bar. Real mummy wave (2 red mummies, announced by the countdown card) with the banner in full view.
			get_viewport().gui_disable_input = true
			var mb_movie := Engine.get_write_movie_path() != ""
			demo_reset(11, 8)
			apep_timer = 1e9
			sand_timer = 1e9
			seal_timer = 1e9
			time = 31.0
			await _real_wait(0.5)
			mummy_interval = 30.0
			mummy_next_count = 2
			mummy_timer = 1.6
			await _real_wait(0.55)
			if not mb_movie:
				await probe._shot("m_0_card")
			await _real_wait(1.45)
			if not mb_movie:
				await probe._shot("m_1_banner")
			await _real_wait(0.55)
			if not mb_movie:
				await probe._shot("m_2_banner2")
			await _real_wait(1.6)
			if not mb_movie:
				await probe._shot("m_3_after")
			_showcase_caption("")
			await _real_wait(0.3)
			get_viewport().gui_disable_input = false
		"review_rock":
			get_viewport().gui_disable_input = true
			demo_reset(11, 7)
			board.rise_pause = 99.0
			board.drop_scales(3)
			await _real_wait(2.5)
			await probe._shot("rock_0")
			var cell := Vector2i(-1, -1)
			for r in Board.ROWS:
				for c in Board.COLS:
					var b = board.grid[r][c]
					if b != null and b.sp == "scale" and b.s == Board.S.IDLE and cell.x < 0:
						cell = Vector2i(c, r)
			for i in 9:
				board.tap_rock(cell)
				await _real_wait(0.12)
			await _real_wait(0.3)
			await probe._shot("rock_9")
			board.tap_rock(cell)
			await _real_wait(0.12)
			await probe._shot("rock_break")
			await _real_wait(1.0)
			await probe._shot("rock_after")
		"review_powers":
			get_viewport().gui_disable_input = true
			demo_reset(11, 7)
			await _real_wait(1.0)
			_toggle_pause()
			await _real_wait(1.0)
			pause_layer.open_page("powers")
			await _real_wait(2.0)
		"review_pause":
			# the pause, then its settings, then back and resume (recordings ignore the real mouse)
			get_viewport().gui_disable_input = true
			demo_reset(11, 7)
			await _real_wait(1.0)
			_toggle_pause()
			await _real_wait(2.4)
			pause_layer.open_page("settings")
			await _real_wait(3.0)
			pause_layer.close_page()
			await _real_wait(1.2)
			pause_layer.leave()
			await _real_wait(1.4)
			get_viewport().gui_disable_input = false
		"review_upgrade":
			get_viewport().gui_disable_input = true
			demo_reset(11, 7)
			await _real_wait(1.0)
			_open_upgrade_modal(spells.eligible_upgrades())
			await _real_wait(3.2)
			upgrade_layer.choose(1)
			await _real_wait(2.0)
			get_viewport().gui_disable_input = false
		"review_results":
			get_viewport().gui_disable_input = true
			demo_reset(11, 7)
			await _real_wait(1.0)
			score = 18450
			chain_peak = 4
			phase = 3
			run_gold = 127      # results only: no _finalize_run, the save is not touched
			prev_best = 21300
			game_over = true
			board.running = false
			_show_results()
			await _real_wait(4.2)
			get_viewport().gui_disable_input = false
		"aim_seal_all":
			get_viewport().gui_disable_input = true   # recordings ignore the real mouse
			for sid in spells.order:
				demo_reset(11, 8)
				_showcase_caption("SELO: " + String(sid).to_upper())
				await _real_wait(0.6)
				spells.spells[sid].charge = 100.0
				_begin_spell_aim(sid)
				await _real_wait(4.4)
			await _real_wait(0.3)
			get_viewport().gui_disable_input = false
		"levels_line_cut":
			for lv in [1, 2, 3]:
				_showcase_caption("CORTE DE LINHA — NÍVEL %d" % lv)
				await run_showcase_demo("line_cut", lv)
		"levels_light_burst":
			get_viewport().gui_disable_input = true
			for lv in [1, 2, 3]:
				_showcase_caption("LIGHT BURST — NÍVEL %d" % lv)
				await demo_light_burst(lv)
			get_viewport().gui_disable_input = false
		"text_audit":
			# every screen and state that carries text, one still each (item 6, text alignment audit)
			get_viewport().gui_disable_input = true
			demo_reset(11, 8)
			await _real_wait(1.2)
			await probe._shot("t01_hud")
			_banner(tr("BANNER_APEP_ATTACK"), "apep")
			await _real_wait(0.9)
			await probe._shot("t02_banner_apep")
			await _real_wait(2.5)
			_banner(tr("BANNER_PHASE") % _roman(3))
			await _real_wait(0.9)
			await probe._shot("t03_banner_phase")
			await _real_wait(2.5)
			_callout("COMBO", 6, Vector2(360, 700))
			await _real_wait(0.5)
			await probe._shot("t04_callout")
			await _real_wait(1.5)
			_toggle_pause()
			await _real_wait(2.4)
			await probe._shot("t05_pause")
			pause_layer.open_page("settings")
			await _real_wait(3.0)
			await probe._shot("t06_quick_settings")
			pause_layer.close_page()
			await _real_wait(1.2)
			pause_layer.open_page("powers")
			await _real_wait(2.0)
			await probe._shot("t07_powers")
			_toggle_pause()
			await _real_wait(1.0)
			demo_reset(11, 7)
			await _real_wait(1.0)
			_open_upgrade_modal(spells.eligible_upgrades())
			await _real_wait(3.2)
			await probe._shot("t08_upgrade")
			upgrade_layer.choose(1)
			await _real_wait(3.0)
			demo_reset(11, 7)
			await _real_wait(1.0)
			phase = 3
			_open_relic_modal(_roll_relic_offer())
			await _real_wait(2.6)
			await probe._shot("t09_relic_offer")
			relic_layer.choose(0)
			await _real_wait(2.5)
			demo_reset(11, 7)
			await _real_wait(1.0)
			score = 18450
			chain_peak = 4
			phase = 3
			run_gold = 127
			prev_best = 21300
			game_over = true
			board.running = false
			_show_results()
			await _real_wait(4.2)
			await probe._shot("t10_results")
			get_viewport().gui_disable_input = false
		"woodcut":
			# the three 1-bit woodcut filter options on the same fixed board: calm, then a break in progress
			get_viewport().gui_disable_input = true
			demo_reset(11, 9)
			await _real_wait(1.2)
			var wc_mat := filter_rect.material as ShaderMaterial
			var wc_opts := {"a": "woodcut_a_hatch", "b": "woodcut_b_dither", "c": "woodcut_c_gouge"}
			for k in wc_opts:
				wc_mat.shader = load("res://assets/shaders/filters/%s.gdshader" % wc_opts[k])
				filter_force = true
				await _real_wait(0.4)
				await probe._shot("wc_%s_calm" % k)
			board.destroy_cells([Vector2i(0, 11), Vector2i(1, 11), Vector2i(2, 11)], false, "")
			for k in wc_opts:
				wc_mat.shader = load("res://assets/shaders/filters/%s.gdshader" % wc_opts[k])
				filter_force = true
				await _real_wait(0.12)
				await probe._shot("wc_%s_break" % k)
			wc_mat.shader = INK_FILTER_SHADER
			filter_force = false
			get_viewport().gui_disable_input = false
		"levels_divine_light":
			for lv in [1, 2, 3]:
				_showcase_caption("LUZ DIVINA — NÍVEL %d" % lv)
				await run_showcase_demo("divine_light", lv)
		"sun_beam_power":
			spell_fx.look["sun_beam"] = 0
			for lv in [1, 2, 3]:
				_showcase_caption("SUN BEAM  —  NÍVEL %d" % lv)
				await run_showcase_demo("sun_beam", lv)
			await _real_wait(0.5)
		"break":
			# the five break styles in the empty sky of the well: one column per style, two rows, then a mixed row
			var kinds := ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
			for r in [2, 4]:
				for c in 5:
					var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * PIECE_SCALE), Vector3(c + 0.5 + 0.5, -(r + 0.5), Z_PIECE))
					_break_stone(xf, kinds[(c + r) % 6], c)
			for c in 6:
				var xf2 := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * PIECE_SCALE), Vector3(c + 0.5, -6.5, Z_PIECE))
				_break_stone(xf2, kinds[c])
			await probe.record("break", 48)
		"ingame_mummy":
			# Real 3D run: forecast widget (red mummy), wave dropping from the sky, shake warning,
			# automatic orthogonal swap, 5 taps, adjacent match and spell destruction.
			get_viewport().gui_disable_input = true
			demo_reset(11, 8)
			relics = []
			_recompute_relic_mods()
			phase = 2
			time = 21.0
			mummy_interval = Data.MUMMY_FIRST_INTERVAL
			mummy_next_count = Data.MUMMY_FIRST_COUNT
			mummy_timer = 2.7
			await _real_wait(0.9)
			_showcase_caption("TOPO DIREITO: PREVISÃO VERMELHA — MÚMIA ×1 VAI CAIR")
			await _real_wait(2.1)
			_showcase_caption("MÚMIAS VERMELHAS CAEM DO CÉU!")
			await _real_wait(1.5)
			var mc := Vector2i(-1, -1)
			for rr in Board.ROWS:
				for cc in Board.COLS:
					var b = board.grid[rr][cc]
					if b != null and b.sp == "mummy" and mc.x < 0:
						mc = Vector2i(cc, rr)
			_showcase_caption("MÚMIA VERMELHA NO TABULEIRO · PRÓXIMA ONDA: MÚMIA ×2")
			await _real_wait(0.6)
			var guard := 0
			while guard < 40:
				var bt = board.grid[mc.y][mc.x] if mc.y >= 0 else null
				if bt != null and bt.sp == "mummy" and board.mummy_shake(bt):
					break
				await _real_wait(0.2)
				guard += 1
			_showcase_caption("2º S: A MÚMIA CHACOALHA (AVISO DO MOVIMENTO)")
			await _real_wait(1.0)
			_showcase_caption("4º S: TROCA SOZINHA COM UM VIZINHO ORTOGONAL (NUNCA DIAGONAL)")
			guard = 0
			while guard < 30:
				var bt2 = board.grid[mc.y][mc.x] if mc.y >= 0 else null
				if bt2 == null or bt2.sp != "mummy":
					break
				await _real_wait(0.15)
				guard += 1
			await _real_wait(0.9)
			mc = Vector2i(-1, -1)
			for rr in Board.ROWS:
				for cc in Board.COLS:
					var b = board.grid[rr][cc]
					if b != null and b.sp == "mummy" and mc.x < 0:
						mc = Vector2i(cc, rr)
			_showcase_caption("5 CLIQUES: A MÚMIA VERMELHA QUEBRA")
			if mc.x >= 0:
				for i in 5:
					board.tap_mummy(mc)
					await _real_wait(0.18)
			await _real_wait(0.9)
			mummy_timer = 2.3
			_showcase_caption("PRÓXIMA ONDA: MÚMIA ×2")
			await _real_wait(2.9)
			guard = 0
			while guard < 40:
				var landed := 0
				for rr in Board.ROWS:
					for cc in Board.COLS:
						var b = board.grid[rr][cc]
						if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0:
							landed += 1
				if landed >= 2:
					break
				await _real_wait(0.2)
				guard += 1
			_showcase_caption("MÚMIA ×2 NO TABULEIRO")
			await _real_wait(0.6)
			var m1 := Vector2i(-1, -1)
			for rr in Board.ROWS:
				for cc in Board.COLS:
					var b = board.grid[rr][cc]
					if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and m1.x < 0:
						m1 = Vector2i(cc, rr)
			_showcase_caption("MATCH DE 3+ ENCOSTADO (4 VIZINHOS): A MÚMIA É REMOVIDA")
			if m1.x >= 0 and m1.y < Board.ROWS - 1:
				var c0 := clampi(m1.x - 1, 0, Board.COLS - 3)
				for cc in range(c0, c0 + 3):
					var nb = board.new_block(0)
					nb.s = Board.S.IDLE
					board.grid[m1.y + 1][cc] = nb
			await _real_wait(1.3)
			var m2 := Vector2i(-1, -1)
			for rr in Board.ROWS:
				for cc in Board.COLS:
					var b = board.grid[rr][cc]
					if b != null and b.sp == "mummy" and m2.x < 0:
						m2 = Vector2i(cc, rr)
			_showcase_caption("MAGIA: A MÚMIA VERMELHA É DESTRUÍDA")
			if m2.x >= 0:
				board.destroy_cells([m2], "power", false)
			await _real_wait(1.3)
			# Apep wave: stone banner at the same high position and the granite HUD forecast
			phase = 4
			time = 31.0
			mummy_timer = 1e9
			apep_interval = 30.0
			apep_next_count = 2
			apep_timer = 0.7
			await _real_wait(0.75)
			_showcase_caption("APEP TAMBÉM: BANNER DE PEDRA, MAIS ACIMA, E HUD EM PEDRA")
			await _real_wait(1.5)
			_showcase_caption("")
			get_viewport().gui_disable_input = false
		"ingame_clepsidra":
			# Real 3D run: pick the new Clepsydra card three times; each pick widens the Sequence bar (3, 4, 5 s)
			# and after the third copy it is no longer a usable offer. The staged board has 3 independent swaps
			# (11,0), (11,1), (10,4) so the grid is never rebuilt between picks.
			get_viewport().gui_disable_input = true
			demo_reset(11, 8)
			stage_sequence_board()
			relics = []
			_recompute_relic_mods()
			phase = 2
			score = 0
			time = 0.0
			mummy_timer = 1e9
			relic_offers_pending = 0
			await _real_wait(0.8)
			var seq_swaps: Array = [Vector2i(11, 0), Vector2i(11, 1), Vector2i(10, 4)]
			for copy_i in 3:
				_open_relic_modal(["clepsydra", "hourglass", "feather_of_maat"])
				await _real_wait(1.4)
				relic_layer.choose(0)
				_showcase_caption("CARTA CLEPSIDRA (%d/3): JANELA DA SEQUÊNCIA 2 S → %d S" % [copy_i + 1, 3 + copy_i])
				await _real_wait(2.1)
				await _real_wait(0.35)
				var sw: Vector2i = seq_swaps[copy_i]
				board.try_swap(sw.x, sw.y)
				await _real_wait(0.7)
				_showcase_caption("CLEPSIDRA %d/3 — JANELA EFETIVA NA BARRA: %d S" % [copy_i + 1, 3 + copy_i])
				await _real_wait(1.7)
				_end_sequence()
				await _real_wait(0.35)
			_showcase_caption("3 CÓPIAS = 5 S: CLEPSIDRA NÃO É MAIS OFERECIDA")
			print("clepsydra usable after 3 copies: ", _relic_usable("clepsydra"), " window=", _seq_window())
			await _real_wait(1.6)
			_showcase_caption("")
			get_viewport().gui_disable_input = false
		"ingame_two_mummies":
			# Real 3D run focused on TWO red mummies working together: HUD ×2, wave drops both, both shiver
			# from the 2nd s, both auto-swap orthogonally at the 4th s, one breaks in 5 taps, the other keeps
			# cycling (shivers then auto-swaps again) and is removed by an adjacent 3-match; a second ×2 wave
			# is dropped together and destroyed by a spell.
			get_viewport().gui_disable_input = true
			demo_reset(11, 8)
			relics = []
			_recompute_relic_mods()
			phase = 2
			time = 21.0
			mummy_interval = 1e9
			mummy_next_count = 2
			mummy_timer = 1.8
			await _real_wait(0.6)
			_showcase_caption("HUD: MÚMIA ×2 — DUAS MÚMIAS VERMELHAS VÃO CAIR")
			await _real_wait(1.4)
			_showcase_caption("ONDA MÚMIA ×2: BANNER CARMESIM E AS DUAS CAEM DO CÉU")
			var guard := 0
			while guard < 60:
				var landed := 0
				for rr in Board.ROWS:
					for cc in Board.COLS:
						var b = board.grid[rr][cc]
						if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0:
							landed += 1
				if landed >= 2:
					break
				await _real_wait(0.15)
				guard += 1
			_showcase_caption("2 MÚMIAS NO TABULEIRO — AS DUAS VÃO CHACOALHAR A PARTIR DO 2º S")
			await _real_wait(0.9)
			guard = 0
			while guard < 50:
				var shaking := 0
				for rr in Board.ROWS:
					for cc in Board.COLS:
						var b = board.grid[rr][cc]
						if b != null and b.sp == "mummy" and board.mummy_shake(b):
							shaking += 1
				if shaking >= 2:
					break
				await _real_wait(0.12)
				guard += 1
			_showcase_caption("2º S: AS DUAS CHACOALHAM JUNTAS")
			await _real_wait(1.0)
			_showcase_caption("4º S: CADA MÚMIA TROCA SOZINHA COM UM VIZINHO ORTOGONAL")
			var before: Array = []
			for rr in Board.ROWS:
				for cc in Board.COLS:
					var b = board.grid[rr][cc]
					if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0:
						before.append(Vector2i(cc, rr))
			guard = 0
			while guard < 80:
				var moved := 0
				for rr in Board.ROWS:
					for cc in Board.COLS:
						var b = board.grid[rr][cc]
						if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0 and not before.has(Vector2i(cc, rr)):
							moved += 1
				if moved >= 2:
					break
				await _real_wait(0.12)
				guard += 1
			await _real_wait(1.2)
			_showcase_caption("5 CLIQUES NA MÚMIA DA ESQUERDA: ELA QUEBRA EM ESTILHAÇOS")
			var first := Vector2i(-1, -1)
			var best_x := 99
			for rr in Board.ROWS:
				for cc in Board.COLS:
					var b = board.grid[rr][cc]
					if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0 and cc < best_x:
						best_x = cc
						first = Vector2i(cc, rr)
			if first.x >= 0:
				for i in 5:
					board.tap_mummy(first)
					await _real_wait(0.2)
			await _real_wait(1.4)
			_showcase_caption("A OUTRA MÚMIA CONTINUA: 2º S CHACOALHA")
			guard = 0
			while guard < 70:
				var rem := Vector2i(-1, -1)
				for rr in Board.ROWS:
					for cc in Board.COLS:
						var b = board.grid[rr][cc]
						if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0:
							rem = Vector2i(cc, rr)
				if rem.x >= 0 and board.mummy_shake(board.grid[rem.y][rem.x]):
					break
				await _real_wait(0.1)
				guard += 1
			await _real_wait(0.7)
			_showcase_caption("4º S: A OUTRA MÚMIA TROCA SOZINHA DE NOVO")
			var last_cell := Vector2i(-1, -1)
			for rr in Board.ROWS:
				for cc in Board.COLS:
					var b = board.grid[rr][cc]
					if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0:
						last_cell = Vector2i(cc, rr)
			guard = 0
			while guard < 130:
				var cur := Vector2i(-1, -1)
				for rr in Board.ROWS:
					for cc in Board.COLS:
						var b = board.grid[rr][cc]
						if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0:
							cur = Vector2i(cc, rr)
				if last_cell.x >= 0 and cur.x >= 0 and cur != last_cell:
					last_cell = cur
					break
				await _real_wait(0.12)
				guard += 1
			await _real_wait(0.9)
			_showcase_caption("MATCH DE 3 ENCOSTADO (LINHA VIZINHA): REMOVE A OUTRA MÚMIA")
			if last_cell.x >= 0:
				var row := last_cell.y + 1 if last_cell.y + 1 < Board.ROWS else last_cell.y - 1
				if row >= 0:
					var c0 := clampi(last_cell.x - 1, 0, Board.COLS - 3)
					for cc in range(c0, c0 + 3):
						var nb = board.new_block(0)
						nb.s = Board.S.IDLE
						board.grid[row][cc] = nb
			await _real_wait(1.8)
			_showcase_caption("NOVA ONDA MÚMIA ×2: AS DUAS CAEM JUNTAS DE NOVO")
			mummy_next_count = 2
			mummy_timer = 1.5
			await _real_wait(3.2)
			guard = 0
			while guard < 40:
				var landed2 := 0
				for rr in Board.ROWS:
					for cc in Board.COLS:
						var b = board.grid[rr][cc]
						if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0:
							landed2 += 1
				if landed2 >= 2:
					break
				await _real_wait(0.15)
				guard += 1
			_showcase_caption("MÚMIA ×2 DE NOVO NO TABULEIRO")
			await _real_wait(1.0)
			_showcase_caption("MAGIA: AS DUAS MÚMIAS SÃO DESTRUÍDAS DE UMA VEZ")
			var both: Array = []
			for rr in Board.ROWS:
				for cc in Board.COLS:
					var b = board.grid[rr][cc]
					if b != null and b.sp == "mummy":
						both.append(Vector2i(cc, rr))
			if both.size() > 0:
				board.destroy_cells(both, "power", false)
			await _real_wait(2.0)
			_showcase_caption("")
			get_viewport().gui_disable_input = false
		_:
			if name.begins_with("spell:"):
				var parts := name.split(":")
				spell_fx.look[parts[1]] = int(parts[2])
				_showcase_caption("%s  —  %s: %s" % [parts[1].replace("_", " ").to_upper(), "ABC"[int(parts[2])], SpellFx.LOOK_NAMES[parts[1]][int(parts[2])]]
					+ ("   (LV %s)" % parts[3] if parts.size() > 3 else ""))
				await run_showcase_demo(parts[1], int(parts[3]) if parts.size() > 3 else 1)
				await _real_wait(1.0)
			else:
				await probe._shot(name)


# ---------------- Boss fights (GDD §8.4) ----------------

## The opening cutscene of a boss fight (creator, 2026-12-28): the portraits cover the board while the run waits. In Endless
## the stack starts over at `covered` and the fight begins behind the paper; `revealed` lets the boss enter.
func _open_boss(id: String, from_score: int, target: int, fresh: bool) -> void:
	if fresh:
		_save_run()              # closing the app during the cutscene keeps the run with its phase, score and spells
	rewards.reset_for_boss()
	boss_scene_fresh = fresh
	choosing_upgrade = true      # no input, no pause while the cutscene plays (as BossFight.defeat)
	board.running = false
	_end_sequence()
	_drop_aim()
	boss_music.start(id)
	var scene = preload("res://scripts/ui/boss_intro.gd").new()
	boss_scene = scene
	scene.covered.connect(func() -> void:
		if scene != boss_scene or game_over or finalized:
			return
		_clear_boss_notice()
		if fresh:
			board.restart_stack()
			_drop_pieces()
			_start_boss(id, from_score, target)
			boss.waiting = true)
	scene.revealed.connect(func() -> void:
		if scene == boss_scene and boss != null:
			boss.waiting = false)
	scene.finished.connect(func() -> void:
		if scene != boss_scene:
			return
		boss_scene = null
		if finalized:
			choosing_upgrade = false
			return
		_boss_cutscene_done(fresh))
	scene.play(self, id)


## The cutscene is over: in Endless the run goes on as after a choice; in the Journey the start of the run follows.
func _boss_cutscene_done(fresh: bool) -> void:
	if fresh:
		_back_to_board()
		return
	choosing_upgrade = false
	_start_run_after_intro()


## The 3D pieces of the stack leave at once, without breaking (tools/debug/kit.gd `_wipe`): nothing keeps a reference to an
## old stone or its piece. Timers of the run and of the spells stay as they are.
func _drop_pieces() -> void:
	if mummy_fx != null:
		mummy_fx.clear()
	if metal_fx != null:
		metal_fx.clear()
	if tap_fx != null:
		tap_fx.clear()
	if chameleon_fx != null:
		chameleon_fx.clear()
	for uid in pieces:
		pieces[uid].mi.visible = false
		free_mis.append(pieces[uid].mi)
	pieces.clear()
	break_plan.clear()
	matchable_set.clear()
	hint_cells.clear()
	new_clears.clear()
	sand_break_cells.clear()
	ink_shots.clear()
	_throw_p.clear()
	_throw_dir.clear()
	_throw_to.clear()
	_frame_throws.clear()
	ankh_fx = {}
	if modifiers != null:
		modifiers.jobs.clear()
		modifiers.row_reverts.clear()
		if modifiers.fx != null:
			for L in modifiers.fx.linen:
				var voice = L.get("voice")
				if voice != null:
					voice.stop()
			modifiers.fx.linen.clear()
			modifiers.fx.heating.clear()
			modifiers.fx.forge.clear()
			modifiers.fx.veil.clear()
			modifiers.fx.turns.clear()


func _start_boss(id: String, from_score: int, target: int) -> void:
	boss_resume = ""
	boss_next = ""
	CodexData.note_boss(id)
	if id == "set" and set_fx == null:
		_build_set_fx()
	if id == "sobek" and sobek_fx == null:
		_build_sobek_fx()
	boss = BossFight.new()
	add_child(boss)
	boss.setup(self, id, from_score, target)
	if not staged:
		boss_music.start(id)


## Boss day of the daily event (GDD §8.4): starts the other god with `points` to score and `par` s for 3 stars
## (<= 0 falls back to Journey.BOSS_PAR_PER_1000). Sets `stage` so goal text, progress, star rule and victory poster apply.
func _start_event_boss(points: int, par: float) -> void:
	if boss != null:
		return
	var other: String = Journey.BOSSES.get(god_id, "")
	if not BossFight.can_fight(other):
		return
	var p: float = par if par > 0.0 else float(points) * Journey.BOSS_PAR_PER_1000 / 1000.0
	stage = {"id": "event_boss", "region": god_id, "god": god_id, "index": 4, "level": phase,
		"goal": {"type": "boss", "boss": other, "target": points}, "par": p}
	_start_boss(other, score, points)


## True while this phase owes an Endless boss that has not been fought yet.
func _boss_due() -> bool:
	return Journey.boss_trials and stage.is_empty() and not daily \
		and (phase % BossFight.ENDLESS_EVERY == 0 or cards.boss_forced()) and boss_beaten != phase


## The stones and the run are at rest: the boss cutscene may start behind the posters.
func _boss_at_rest() -> bool:
	return not (spells.aiming_spell != "" or board.drag_active or board.move_pending() or board.chain > 1 or board.any_clearing() \
		or board._board_settling() or spells.ankh_phase != "" or rhythm_game != null)


## Starts the 5 s notice before an Endless boss: the rival is already drawn (`boss_next`) and the stack waits at once.
func _start_boss_notice(id: String) -> void:
	boss_next = id
	boss_notice_t = 0.0
	boss_notice = load("res://scripts/ui/boss_notice.gd").new()
	hud.add_child(boss_notice)
	if reward_ribbon != null and reward_ribbon.get_parent() == hud:
		hud.move_child(boss_notice, reward_ribbon.get_index())
	boss_notice.play(self, id)
	board.rise_held = true
	board.input_locked = false


## Frees the notice (at the cutscene's covered or when the run drops it): the board is held only as the run asks.
func _clear_boss_notice() -> void:
	if boss_notice != null and is_instance_valid(boss_notice):
		boss_notice.queue_free()
	boss_notice = null
	boss_notice_t = 0.0
	if board != null and is_instance_valid(board):
		board.input_locked = false
		board.rise_held = board_held()


## True while the notice stands still: pause, choice, count back, phase banner, Ankh, shop freeze or rhythm game.
func _boss_notice_held() -> bool:
	return paused or game_over or choosing_upgrade or counting or phase_held() \
		or spells.ankh_phase != "" or (shop != null and shop.freezes()) or rhythm_game != null


func _step_boss_notice(delta: float) -> void:
	if boss_notice == null or _boss_notice_held():
		return
	boss_notice_t += delta
	if is_instance_valid(boss_notice):
		boss_notice.step(boss_notice_t, delta)
	if boss_notice_t < BOSS_NOTICE_FOR:
		return
	if not board.input_locked:
		board.release()
		board.input_locked = true
	if not BossFight.can_fight(boss_next) or boss_next == god_id or not _boss_at_rest():
		return
	var from := Data.phase_start_points(phase)
	var target := Data.phase_start_points(phase + 1) - from
	_open_boss(boss_next, from, target, true)


func _update_boss(delta: float) -> void:
	if boss == null:
		if boss_scene != null:
			return
		if boss_notice != null:
			if not _boss_due():
				_clear_boss_notice()
				boss_next = ""
				return
			_step_boss_notice(delta)
			return
		if intro_active or choosing_upgrade or phase_held() or rewards.busy():
			return   # a resumed run first shows the choice it was closed on
		if _boss_due():
			var from := Data.phase_start_points(phase)
			var target := Data.phase_start_points(phase + 1) - from
			var resume: bool = BossFight.can_fight(boss_resume) and boss_resume != god_id
			if resume:
				if _boss_at_rest():
					_start_boss(boss_resume, from, target)
				return
			var id: String = boss_next if BossFight.can_fight(boss_next) and boss_next != god_id else BossFight.draw_rival(god_id, rng_curses)
			if not BossFight.can_fight(id):
				boss_next = ""
				return
			_start_boss_notice(id)
		return
	if boss.waiting:
		return
	if boss.update(delta):
		boss.defeat(_boss_defeated)
func _boss_defeated() -> void:
	boss_music.stop()
	Save.stat_add("boss_wins")
	Save.stat_add("boss_wins_" + boss.id)
	run_tally.boss_won()
	if not stage.is_empty():
		_stage_won()
		return
	boss_beaten = phase
	cards.on_boss_won()
	boss_curse_t = BossFight.CURSE_EVERY
	boss_last_curse = ""
	boss_last_drawn = ""
	boss.leave()
	boss = null
	board.running = not paused and not game_over
	_check_phase()


# ---------------- Journey stages ----------------


func _goal_value() -> int:
	match String(stage.goal.type):
		"score", "boss":
			return score
		"symbol":
			return stage_symbols
		"chains":
			return chains_made
		"survive":
			return int(run_time)
	return 0


func _goal_target() -> int:
	match String(stage.goal.type):
		"score", "boss":
			return int(stage.goal.target)
		"symbol", "chains":
			return int(stage.goal.count)
		"survive":
			return int(stage.goal.seconds)
	return 1


func _goal_progress_text() -> String:
	if stage.goal.type == "survive":
		return "%s / %s" % [Journey.clock(mini(_goal_value(), _goal_target())), Journey.clock(_goal_target())]
	return "%s / %s" % [StoneUi.group(mini(_goal_value(), _goal_target())), StoneUi.group(_goal_target())]


func _check_stage() -> void:
	if stage.is_empty() or paused or game_over or choosing_upgrade or boss != null:
		return
	if board.chain > 1 or board.any_clearing():
		return
	if _goal_value() >= _goal_target():
		_stage_won()


func _stage_won() -> void:
	if game_over:
		return
	if event_run != null:
		event_run.fight_won()
		return
	game_over = true
	Engine.time_scale = 1.0
	_clear_boss_notice()
	boss_next = ""
	_portrait_trigger_emotion("victory", 0.0, true)
	_end_sequence()
	_end_aim_ui()
	board.running = false
	finalized = true
	if not probe_lock:
		Save.clear_run(true)
	Settings.set_playing(false)
	var stars := Journey.stars_for(stage, run_time if boss == null else boss.win_time, scales_run)
	var first := not daily and int(Save.journey.get(String(stage.id), 0)) == 0
	if not daily:
		Save.journey_record(String(stage.id), stars)
	var reward := 10 * stars + 10 * int(stage.index) + (40 if first else 0) + run_coins   # + coin blocks' coins
	Save.add_gold(reward)
	Save.record_stage(String(stage.id), stars, score, phase, god_id, chain_peak, board_seed, _run_facts(reward), ad_continue_used)
	Achievements.check()
	_shake(0.6)
	Settings.haptic(80, 0.7)
	_show_stage_won(stars, reward, first)


func _stage_lost() -> void:
	if game_over:
		return
	if event_run != null:
		event_run.fight_lost()
		return
	game_over = true
	Engine.time_scale = 1.0
	_clear_boss_notice()
	boss_next = ""
	_portrait_trigger_emotion("defeat", 0.0, true)
	_end_sequence()
	_drop_aim()   # the continue may bring the stage back
	board.running = false
	finalized = true
	if not probe_lock:
		Save.clear_run(true)
	Settings.set_playing(false)
	Save.record_stage(String(stage.id), 0, score, phase, god_id, chain_peak, board_seed, _run_facts(0), ad_continue_used)
	Achievements.check()
	_shake(1.0)
	_sfx("gameover", 1.0, 0.0)
	_show_stage_lost()


func _stage_continue() -> void:
	ad_continue_used = true
	_back_from_the_fall(Board.REVIVE_ROWS, tr("REVIVE_AD"))


func _vault_continue() -> void:
	if not continue_offer or not cards.pay_vault():
		return
	_back_from_the_fall(CardEffects.VAULT_ROWS, tr("VAULT_SAVED"))
	shop.commit()


func _back_from_the_fall(rows: int, banner: String) -> void:
	game_over = false
	_portrait_emotion_reset()
	finalized = false
	Settings.set_playing(true)
	_close_results()
	board.revive_rows(rows)
	tower_alarm.hold = true
	board.running = rhythm_game == null
	continue_offer = false
	if modifiers != null and modifiers.seq_goal_active():
		modifiers.reset_seq_goal_timer()
	_save_run()   # an app closed right after the ad does not lose the continue
	_banner(banner)


func _show_stage_won(stars: int, reward: int, first: bool) -> void:
	_open_results()
	var secs := run_time if boss == null else boss.win_time
	var rocks: bool = stage.goal.type == "survive"
	var freed := Journey.next_god(String(stage.region)) if int(stage.index) == 4 and first else ""
	var poster := _poster("won", {"title": tr("STAGE_CLEARED"), "goal": Journey.goal_text(stage), "stars": stars, "conds": Journey.star_texts(stage),
		"freed": freed, "freed_text": tr("STAGE_FREED") % Data.god_name(freed) if freed != "" else "",
		"stats": [[tr("OVER_STAT_ROCKS"), StoneUi.group(scales_run), false, scales_run] if rocks else [tr("OVER_STAT_TIME"), Journey.clock(secs), false, -1],
			[tr("OVER_STAT_POINTS"), StoneUi.group(score), false, score], [tr("OVER_STAT_GOLD"), "+%s" % StoneUi.group(reward), true, reward]]})
	var all := Journey.stages()
	var i := all.find(stage)
	var nxt: Dictionary = all[i + 1] if i >= 0 and i + 1 < all.size() else {}
	var retry := func(): play_stage.emit(String(stage.id), god_id)
	if nxt.is_empty():
		_result_button(poster, tr("STAGE_RETRY"), "lapis", 40, Rect2(96, 1002, 528, 116), retry)
		_result_button(poster, tr("OVER_MENU"), "sand", 34, Rect2(192, 1140, 336, 100), func(): back_to_menu.emit())
		return
	_result_button(poster, tr("STAGE_NEXT"), "lapis", 40, Rect2(96, 1002, 528, 116),
		func(): play_stage.emit(String(nxt.id), String(nxt.god)))   # the Duat has no god of its own: the gate asks (main.gd)
	_result_button(poster, tr("STAGE_RETRY"), "sand", 34, Rect2(18, 1140, 336, 100), retry)
	_result_button(poster, tr("OVER_MENU"), "sand", 34, Rect2(366, 1140, 336, 100), func(): back_to_menu.emit())


func _show_stage_lost() -> void:
	_open_results()
	var poster := _poster("lost", {"title": tr("STAGE_LOST"), "goal": Journey.goal_text(stage), "progress": float(_goal_value()) / float(maxi(1, _goal_target())),
		"progress_text": tr("STAGE_PROGRESS") % _goal_progress_text()})
	var retry := func(): play_stage.emit(String(stage.id), god_id)
	if ad_continue_used:
		_result_button(poster, tr("STAGE_RETRY"), "lapis", 40, Rect2(96, 1002, 528, 116), retry)
		_result_button(poster, tr("OVER_MENU"), "sand", 34, Rect2(192, 1140, 336, 100), func(): back_to_menu.emit())
		return
	_result_button(poster, tr("OVER_CONTINUE_AD"), "gold", 30, Rect2(96, 1004, 528, 112), func(): RunRewards.watch(self, _stage_continue))
	_result_button(poster, tr("STAGE_RETRY"), "lapis", 34, Rect2(18, 1140, 336, 100), retry)
	_result_button(poster, tr("OVER_MENU"), "sand", 34, Rect2(366, 1140, 336, 100), func(): back_to_menu.emit())


func _close_results() -> void:
	if results != null:
		results.queue_free()
		results = null


## Shrinks a button label until it fits `max_w` pixels (StoneUi.fit works on Labels only).
func _fit_button(b: Button, max_w: float) -> void:
	var f: Font = b.get_theme_font("font")
	var sz := b.get_theme_font_size("font_size")
	while sz > 12 and f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > max_w:
		sz -= 1
	b.add_theme_font_size_override("font_size", sz)
