extends Node
## Debug console of the game (docs/debug-tools.md): one list of text commands, used by the panel (F1), by the command line and by a session
## that stays open (tools/debug/dbg.py). A command is a method c_NAME(args) and one line of HELP. Never exported.

const Watch = preload("res://tools/debug/watch.gd")
const Panel_ = preload("res://tools/debug/panel.gd")
const RunState = preload("res://scripts/run_state.gd")
const RunRewards = preload("res://scripts/modes/run_rewards.gd")
const FairDraw = preload("res://scripts/modes/fair_draw.gd")
const Modifiers = preload("res://scripts/modes/modifiers.gd")
const DailyEvent = preload("res://scripts/modes/daily_event.gd")
const Missions = preload("res://scripts/modes/missions.gd")
const Guard = preload("res://scripts/ui/text_guard.gd")
const Facts = preload("res://scripts/transitions/facts_data.gd")

## name: [group, arguments, what it does]
const HELP := {
	"go": ["Ir para", "TELA", "abre uma tela do menu: title missions first_steps gods event journey duat achievements altar settings settings_sound credits curiosities"],
	"run": ["Ir para", "[ra|anubis|set] [FASE]", "partida infinita, já no tabuleiro"],
	"stage": ["Ir para", "ID [deus]", "fase da Jornada (ra_1 ... anubis_trial, duat_belly)"],
	"boss": ["Ir para", "[ra|anubis|set] [deus]", "a luta do deus contra o outro (set: contra o Set, com o próprio Set ou com o deus pedido)"],
	"bossintro": ["Ir para", "[deus]", "no tabuleiro atual, a abertura da luta contra o deus, como no Infinito (a pilha recomeça)"],
	"bossnotice": ["Ir para", "[deus]", "no tabuleiro atual, o aviso de 5 s antes da luta contra o deus (padrão ra), como no Infinito (a pilha não sobe)"],
	"daily": ["Ir para", "[AAAA-MM-DD]", "o evento diário, de hoje ou do dia pedido"],
	"lesson": ["Ir para", "", "a lição do começo"],
	"loading": ["Ir para", "[desert|grains|marble|suns] [s]", "a tela de carregamento, pulada aos s segundos (padrão 1.5)"],
	"back": ["Ir para", "", "o botão voltar do Android"],
	"intro": ["Ir para", "on|off", "mostra ou pula a entrada da partida (padrão off)"],
	"phase": ["Partida", "N", "fase N: pontos, velocidade e símbolos dela, sem abrir as paradas; limpa recompensas e faixa"],
	"near": ["Partida", "", "a 10 pontos da próxima fase, ou do objetivo da Jornada"],
	"score": ["Partida", "N", "pontos"],
	"charge": ["Partida", "[magia|all] [0-100]", "carga das magias (padrão: todas a 100)"],
	"level": ["Partida", "magia|all N", "nível da magia"],
	"relic": ["Partida", "ID ... | none | all", "põe relíquias na partida"],
	"reward": ["Partida", "relic|spell|cursed [N]", "enfileira N recompensas de verdade na faixa (relíquia, magia ou com a maldição)"],
	"fair": ["Partida", "", "chama a faixa da Feira do Nilo (pelo menos 500 moedas na bolsa)"],
	"seq": ["Partida", "N", "sequência em N"],
	"hour": ["Partida", "0-1", "hora do céu (0 manhã, 1 noite)"],
	"music": ["Partida", "[ID | end | info]", "música da partida: toca a música ID, pula para o fim (end) ou mostra o estado (info)"],
	"coins": ["Partida", "N", "ouro do perfil"],
	"god": ["Partida", "on|off", "imortal: a pilha nunca derruba"],
	"mods": ["Partida", "1,5 | none", "modificadores do evento diário nesta partida"],
	"curse": ["Partida", "NOME", "maldição do boss agora (scorch bind doom blue zenith sunrise eye falcon drumbeat signal mallet order)"],
	"cast": ["Partida", "magia|1-4 [coluna|limpo|pick]", "carrega e lança a magia, com o desenho certo; limpo = a Batucada liga sem a tela de desenho e sem a nota dele (para filmar); pick = o Bloco Escamoso de Sobek deixa a escolha aberta"],
	"bite": ["Partida", "", "Sobek: dá uma mordida da Onda Faminta (falha sem onda)"],
	"rhythm": ["Partida", "hit|miss", "responde o bloco aceso do Ritmo (acerto ou erro)"],
	"marks": ["Partida", "C L [C L ...]", "põe os blocos do Ritmo ativo nas casas escolhidas"],
	"tempo": ["Partida", "hit miss ...", "toca com o dedo os blocos do Ritmo na hora certa (hit), cedo demais (early) ou não toca (miss)"],
	"strike": ["Partida", "C L [C L]", "Set: abre a magia 1 e escolhe os blocos com o dedo"],
	"drums": ["Partida", "C L [C L ...]", "a magia 3 do Set nas casas escolhidas (o nível é o número de blocos)"],
	"wardrum": ["Partida", "C L", "a maldição do tambor (boss Set) na casa escolhida"],
	"touch": ["Partida", "C L | signal | order N", "o dedo toca o bloco da casa, o bloco do sinal do Set ou o bloco N da ordem dele"],
	"dice": ["Partida", "N", "os sorteios do tabuleiro (casas das maldições) saem sempre iguais"],
	"setlook": ["Partida", "copy|rhythm A|B, drum 0-5", "Set: visual dos protótipos das magias"],
	"trace": ["Partida", "magia|1-4 [parte 0..1] [hold|lift]", "carrega, abre a mira e desenha o guia com o dedo até a fração parte (padrão 1); hold segura o dedo no fim (padrão), lift solta"],
	"board": ["Tabuleiro", "LINHAS | NOME", "monta o tabuleiro. Linhas separadas por / (de cima para baixo) ou um pronto: match3 line4 line5 chain2 chain3 specials empty"],
	"dump": ["Tabuleiro", "", "escreve o tabuleiro no formato que board aceita"],
	"height": ["Tabuleiro", "N [semente]", "pilha nova com N linhas"],
	"put": ["Tabuleiro", "PEÇA coluna linha", "uma peça na casa (coluna 0-5, linha 0 topo - 11 base); s2 = areia com o símbolo 2"],
	"swap": ["Tabuleiro", "coluna linha", "troca a casa com a da direita"],
	"match": ["Tabuleiro", "", "faz a primeira jogada que combina"],
	"rise": ["Tabuleiro", "on|off|now", "a subida da pilha"],
	"wave": ["Tabuleiro", "TIPO [N]", "onda agora: apep mummy sand seal ink metal chameleon"],
	"card": ["Tabuleiro", "TIPO [s]", "a carta de aviso da onda, faltando s segundos (padrão 9)"],
	"waves": ["Tabuleiro", "on|off", "liga ou desliga todas as ondas"],
	"hint": ["Partida", "on|off", "a dica de jogada (dois blocos que brilham sozinhos); off para filmar um efeito sem ela"],
	"curses": ["Partida", "on|off|next NOME [C L]", "as maldições que o boss lança sozinho; off para testar uma de cada vez; next = o relógio dele corre, a pedida sai no próximo zero (drumbeat aceita a casa) e as seguintes ficam seguras"],
	"stops": ["Partida", "on|off", "as paradas do jogo (escolha de magia, relíquia, feira); off deixa a partida seguir direto"],
	"open": ["Telas", "TELA", "por cima da partida: upgrade relic cursed fair pause powers settings over offer won lost"],
	"equip": ["Telas", "[ID]", "o visual da entrada e da pausa: desert grains marble suns (marble deixa a pausa de tinta)"],
	"pick": ["Telas", "N | LINHA COL", "pega a carta N da escolha aberta; nas recompensas, COL (única linha) ou LINHA COL (a maldição é a última coluna)"],
	"confirm": ["Telas", "", "confirma a tela única das recompensas"],
	"lang": ["Telas", "pt|en", "idioma"],
	"text": ["Telas", "0|1|2", "tamanho do texto"],
	"set": ["Telas", "ALVO VALOR", "muda qualquer valor: set game.score 500, set opt.reduce_motion on"],
	"screen": ["Telas", "LxA | phone | tall | tablet", "tamanho da tela"],
	"audit": ["Telas", "[N]", "textos cortados, sobrepostos ou fora da tela; falha com mais de N (padrão 0)"],
	"ui": ["Telas", "", "botões e textos na tela, com a posição"],
	"tap": ["Telas", "x y | \"texto\"", "toca na tela ou no botão com esse texto"],
	"tapribbon": ["Telas", "", "toca a faixa na tela (abre a tela única das recompensas ou a feira)"],
	"drag": ["Telas", "x1 y1 x2 y2 [s]", "arrasta o dedo"],
	"speed": ["Tempo", "X", "velocidade da partida: 0.25, 1, 4..."],
	"freeze": ["Tempo", "[on|off]", "congela a partida"],
	"step": ["Tempo", "[N]", "avança N quadros com a partida congelada"],
	"ff": ["Tempo", "S", "avança S segundos da partida de uma vez"],
	"rewardtime": ["Tempo", "S", "deixa S segundos na faixa das recompensas ou da feira"],
	"wait": ["Tempo", "S", "espera S segundos"],
	"until": ["Tempo", "EXPR [s]", "espera a expressão ficar verdadeira (padrão 30 s)"],
	"seed": ["Tempo", "N", "fixa o acaso: as próximas partidas nascem iguais"],
	"date": ["Tempo", "AAAA-MM-DD [HH:MM] | now", "finge que é essa data (evento diário e missões)"],
	"snap": ["Estado", "[nome]", "guarda a partida inteira"],
	"load": ["Estado", "[nome]", "volta à partida guardada (nome ou arquivo)"],
	"rewind": ["Estado", "[S]", "volta S segundos na partida (padrão 5)"],
	"profile": ["Estado", "new|mid|max|mine", "perfil do jogador: novo, meio do jogo, tudo aberto, ou uma cópia do seu"],
	"gods": ["Estado", "unlock ID|all | lock ID|all", "o que está aberto no perfil; abre ou fecha deuses comprados (anubis, set)"],
	"missions": ["Missões", "fill daily|weekly|first|all [0-100] | claim daily|weekly|first N | new", "as missões do dia, da semana e as iniciais: lista, preenche, recebe ou apaga o progresso"],
	"state": ["Ver", "", "resumo da partida"],
	"get": ["Ver", "EXPR", "valor de qualquer coisa: game.score, board.types, spells.get_level(\"sun_beam\")"],
	"expect": ["Ver", "EXPR", "confere; se for falso, a execução termina com erro"],
	"shot": ["Ver", "NOME", "foto da tela"],
	"film": ["Ver", "NOME S [N]", "grava S segundos em fotos (uma a cada N quadros) sem parar o console"],
	"strip": ["Ver", "NOME N DT", "N fotos a cada DT segundos, numa imagem só"],
	"pillar": ["Ver", "NOME", "troca os pilares da partida, também os que o perfil não comprou"],
	"layers": ["Ver", "NOME [NÓ ...]", "fotos cruas da mesma cena com tudo, sem o HUD dos pilares e depois sem o efeito (os nós) ou, se não há nó, sem a sombra e sem os pilares; é o que dbg pillars compara"],
	"info": ["Ver", "[on|off]", "números da partida por cima do jogo"],
	"grid": ["Ver", "[on|off]", "casas do tabuleiro, com o estado de cada peça"],
	"guide": ["Ver", "[on|off]", "Sobek: desenho provisório das regras dele (onde e quando agem); não é a arte"],
	"perf": ["Vigias", "S", "tempo dos quadros por S segundos"],
	"cost": ["Vigias", "[S]", "quanto cada script da partida gasta por quadro, em S segundos de jogo (padrão 3)"],
	"leaks": ["Vigias", "N comando / comando", "repete N vezes e conta o que ficou na memória"],
	"sounds": ["Vigias", "on|off|list", "anota cada som que toca"],
	"problems": ["Vigias", "", "erros e travamentos vistos até agora"],
	"watch": ["Vigias", "on|off", "os vigias de erro e travamento (padrão on)"],
	"bot": ["Vigias", "on|off [intervalo]", "joga sozinho"],
	"monkey": ["Vigias", "S [semente]", "toques ao acaso em tudo por S segundos"],
	"fuzz": ["Vigias", "S [semente]", "partidas ao acaso por S segundos: fases, blocos, magias, pausa, guardar e voltar"],
	"hot": ["Vigias", "on|off", "shader ou texto salvo no disco muda no jogo aberto"],
	"reload": ["Vigias", "", "lê de novo agora os shaders e os textos"],
	"help": ["Ver", "[comando]", "esta lista"],
	"quit": ["Ver", "", "fecha"],
}
const WAVES := {"apep": ["apep", "drop_scales"], "mummy": ["mummy", "drop_mummies"], "sand": ["sand", "drop_sand"], "seal": ["seal", "drop_seal"],
	"ink": ["ink", "drop_ink"], "metal": ["metal", "drop_metal"], "chameleon": ["chameleon", "drop_chameleon"]}
## One letter per special block. The number after it is the symbol it carries.
const SP := {"r": "scale", "m": "mummy", "b": "mummy", "s": "sand", "l": "seal", "i": "ink", "t": "metal", "c": "chameleon", "$": "coin",
	"*": "radiant", "g": "gold", "e": "eclipse", "v": "vessel", "k": "livingink", "w": "wild"}
## Ready boards: [rows, the swap that starts them (column, row)]
const BOARDS := {
	"match3": ["001024/123412", [2, 10]],
	"line4": ["0...../0...../10.123/023412", [0, 10]],
	"line5": ["0...../0...../10.123/023412/042315", [0, 9]],
	"chain2": ["411232/001023", [2, 11]],
	"chain3": [".42.../411232/001023", [2, 11]],
	"specials": ["r m s1 l i2 t/c3 $1 *4 e v0 b/0 1 2 3 4 0/1 2 0 4 3 1/3 0 1 2 0 4", []],
	"empty": ["......", []],
}
const LINKS := ["SET_PRIVACY_POLICY", "SET_TERMS", "SET_RATE", "SET_CONTACT", "CREDITS_SOURCE", "CREDITS_LICENSE", "QUIT_YES"]
const STEP := 1.0 / 60.0

var out := ""                      # folder of what this session writes
var box := ""                      # mailbox of a session that stays open
var watch                          # tools/debug/watch.gd
var panel = null
var failed := 0
var busy := false                  # a list of commands is running
var last := ""                     # the command running, for the log of a problem
var speed := 1.0
var frozen := false
var fast_clock := false
var keep_intro := false
var immortal := false
var no_stops := false              # the choices of the run never open by themselves
var no_hint := false               # the idle hint never lights up (films)
var no_curses := false             # the boss casts nothing by himself
var clock_runs := false            # with no_curses: his clock still counts down
var next_curse: Array = []         # the curse that leaves when it gets to zero: [name, column, row]
var fixed_seed := -1               # the stack of the next runs (command seed)
var bot := 0.0
var last_shot := ""
var _bot_t := 0.0
var _dice := RandomNumberGenerator.new()
var _err := ""
var _hot := {}                     # file -> time of its last save
var _hot_t := 0.0

var main: Node:
	get: return get_tree().current_scene
var game:
	get:
		var c = main.current if main != null and is_instance_valid(main.current) else null
		return c if c != null and "board" in c and not c.is_queued_for_deletion() else null
var menu:
	get:
		var c = main.current if main != null and is_instance_valid(main.current) else null
		return c if c != null and "stack" in c else null


func begin(args: PackedStringArray) -> void:
	process_priority = 1000          # after the game: what it sees is the finished frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	var opt := func(k: String, d := "") -> String:
		var i := args.find(k)
		return args[i + 1] if i >= 0 and i + 1 < args.size() else d
	out = opt.call("--out", ProjectSettings.globalize_path("res://captures/debug/live"))
	box = opt.call("--box")
	var engine_args: PackedStringArray = OS.get_cmdline_args()
	fast_clock = ("--fixed-fps" in engine_args or "--fast-clock" in args) \
		and not ("--write-movie" in engine_args) and not ("--real" in args)
	DirAccess.make_dir_recursive_absolute(out)
	Save.path = "user://debug_save.json"
	Save.run_path = "user://debug_run.json"
	Save.tutorial_done = true
	watch = Watch.new()
	add_child(watch)
	watch.setup(self)
	var with_panel := "--panel" in args
	if (not with_panel or "--away" in args) and DisplayServer.get_name() != "headless":
		get_window().borderless = true
		get_window().position = Vector2i(-4000, 0)
		_resize(Vector2i(720, 1280))
	if get_tree().change_scene_to_file("res://main.tscn") != OK:
		push_error("main.tscn did not open")
	while main == null or main.current == null:
		await get_tree().process_frame
	if with_panel:
		panel = Panel_.new()
		panel.visible = false            # a window made visible first would live inside the game's own
		panel.force_native = true
		add_child(panel)
		panel.setup(self)
	var todo: String = opt.call("--do")
	if todo != "":
		await run(todo, true)
	if "--quit" in args:
		quit()
	elif box != "":
		_put(box.path_join("ready"), str(OS.get_process_id()))


func quit() -> void:
	var n: int = watch.problems.size()
	print("DEBUG: %d falhas, %d problemas" % [failed, n])
	get_tree().quit(1 if failed > 0 or n > 0 else 0)


# =====================================================================================================
# The list of commands
# =====================================================================================================

## Runs "phase 8; wave ink; shot x" and answers what each one said. `aloud` = also printed as it goes, so a run that hangs shows where.
func run(text: String, aloud := false) -> String:
	busy = true
	var said: Array = []
	for line in _split(text, [";", "\n"]):
		var one: String = line.strip_edges()
		if one == "" or one.begins_with("#"):
			continue
		var words := _split(one, [" "])
		var cmd := words[0].to_lower()
		_err = ""
		last = one
		if aloud:
			say("> " + one)
		var r = ""
		if not HELP.has(cmd):
			_err = "não existe. Parecidos: %s" % ", ".join(HELP.keys().filter(func(k): return k.similarity(cmd) > 0.4))
		else:
			var rest := Array(words).slice(1)
			if cmd not in ["get", "expect", "until", "set", "leaks"]:      # these keep the quotes: they are part of the expression
				rest = rest.map(func(w): return w.trim_prefix("\"").trim_suffix("\""))
			r = await call("c_" + cmd, rest)
			if cmd in ["set", "score", "phase", "near", "get", "load", "rewind"]:
				watch.forget_score()
		if _err != "":
			failed += 1
			r = "ERRO " + _err
		if r != null and str(r) != "":
			said.append("%s: %s" % [one if one.length() < 60 else one.left(57) + "...", r])
			if aloud:
				say("  %s" % r)
	busy = false
	return "\n".join(said)


## Cuts at the marks that are not inside "quotes".
func _split(text: String, marks: Array) -> PackedStringArray:
	var parts := PackedStringArray()
	var cur := ""
	var quoted := false
	for ch in text:
		if ch == "\"":
			quoted = not quoted
		if ch in marks and not quoted:
			if cur != "":
				parts.append(cur)
			cur = ""
		else:
			cur += ch
	if cur != "":
		parts.append(cur)
	return parts


func fail(text: String) -> String:
	_err = text
	return ""


func _in_run() -> bool:
	if game == null:
		fail("não há partida aberta (use run, stage, boss ou daily)")
	return game != null


func frames(n := 1) -> void:
	for i in n:
		await get_tree().process_frame


func _eval(text: String) -> Variant:
	var g = game
	var names := {"game": g, "board": g.board if g != null else null, "spells": g.spells if g != null else null, "shop": g.shop if g != null else null,
		"boss": g.boss if g != null else null, "main": main, "menu": menu, "kit": self, "Save": Save, "Data": Data, "Settings": Settings, "opt": Settings.values,
		"Locale": Locale, "Missions": Missions, "Achievements": Achievements, "Engine": Engine, "DisplayServer": DisplayServer, "tree": get_tree()}
	var e := Expression.new()
	if e.parse(text, PackedStringArray(names.keys())) != OK:
		fail(e.get_error_text())
		return null
	var v = e.execute(names.values(), self, false)
	if e.has_execute_failed():
		fail("%s: %s" % [text, e.get_error_text()])
		return null
	return v


# =====================================================================================================
# Go to
# =====================================================================================================

func c_go(a: Array) -> String:
	var s: String = a[0] if not a.is_empty() else "title"
	if not s in ["title", "missions", "first_steps", "gods", "event", "journey", "duat", "achievements", "altar", "settings", "settings_sound", "credits", "curiosities"]:
		return fail("tela desconhecida: " + s)
	var way := {"title": [], "duat": ["journey", "duat"], "settings_sound": ["settings", "settings_sound"], "credits": ["settings", "credits"]}
	normal()
	main.show_menu(way.get(s, [s]))
	await frames(3)
	return ""


func _entered() -> String:
	while game == null or not game.is_built:
		await get_tree().process_frame
	if fast_clock and game.run_music != null:
		game.run_music.free_clock = true
	if panel == null:
		game.live_mode = true        # a window nobody is looking at must not pause the run
	if not keep_intro and game.intro_active:
		await frames(1)
		game.skip_intro()
	await frames(2)
	return ""


func c_run(a: Array) -> String:
	normal()
	Save.clear_all_runs()
	Save.tutorial_done = true
	main.start_game(a[0] if not a.is_empty() else "ra")
	await _entered()
	if fixed_seed >= 0:
		c_height([6, fixed_seed])
	return c_phase([a[1]]) if a.size() > 1 else ""


func c_stage(a: Array) -> String:
	if a.is_empty() or Journey.stage(a[0]).is_empty():
		return fail("fases: " + ", ".join(Journey.stages().map(func(s): return s.id)))
	normal()
	Save.clear_all_runs()
	Save.tutorial_done = true
	var own := String(Journey.stage(a[0]).god)
	main.start_stage(a[0], a[1] if a.size() > 1 else (own if own != "" else "ra"))
	return await _entered()


func c_boss(a: Array) -> String:
	var who: String = a[0] if not a.is_empty() else "ra"
	if who in ["set", "horus", "sobek"]:
		normal()
		Save.clear_all_runs()
		Save.tutorial_done = true
		main.start_game(a[1] if a.size() > 1 else who)
		await _entered()
		game._start_boss(who, 0, 3000)
		await frames(2)
		return ""
	return await c_stage([("%s_trial" % who)])


func c_bossintro(a: Array) -> String:
	if not _in_run():
		return ""
	var who: String = String(a[0]) if not a.is_empty() else "ra"
	if not BossFight.can_fight(who):
		return fail("deus da luta: " + ", ".join(Journey.CURSES.keys()))
	normal()
	if game.boss_scene != null:
		return fail("a abertura já está tocando")
	if game.boss != null:
		game.boss.leave()
		game.boss = null
	game._open_boss(who, game.score, 3000, true)
	await frames(2)
	return ""


func c_bossnotice(a: Array) -> String:
	if not _in_run():
		return ""
	var who: String = String(a[0]) if not a.is_empty() else "ra"
	if not BossFight.can_fight(who):
		return fail("deus da luta: " + ", ".join(Journey.CURSES.keys()))
	if who == game.god_id:
		return fail("o deus do aviso não pode ser o seu")
	if not game.stage.is_empty() or game.daily:
		return fail("o aviso é só no Infinito")
	normal()
	if game.boss_scene != null:
		return fail("a abertura já está tocando")
	if game.boss != null:
		game.boss.leave()
		game.boss = null
	game._clear_boss_notice()
	game.boss_resume = ""
	game.boss_beaten = 0
	if not game._boss_due():
		game.cards.mask_phase = int(game.phase)
	if not game._boss_due():
		return fail("esta partida não pode ter chefe agora")
	game._start_boss_notice(who)
	await frames(2)
	return ""


func c_daily(a: Array) -> String:
	if not a.is_empty():
		c_date([a[0], "13:00"])
	normal()
	Save.clear_all_runs()
	Save.tutorial_done = true
	Save.daily_events.clear()
	main.start_game("ra", true)
	await _entered()
	var ev := DailyEvent.current()
	return "evento %d, %s, modificadores %s%s" % [ev.id, ev.god, ev.mods, ", boss " + ev.boss if ev.boss != "" else ""]


func c_lesson(_a: Array) -> String:
	normal()
	main.start_lesson("ra", main.show_menu)
	return await _entered()


## The loading screen is off in this console: here it is switched on for one entry.
func c_loading(a: Array) -> String:
	normal()
	var was: bool = Settings.get_value("infinite_loading")
	if not a.is_empty():
		Save.active_transition = a[0]
	Settings.values["infinite_loading"] = true
	Save.tutorial_done = true
	Save.clear_all_runs()
	var host = main.transition_host
	host.without_screen = true
	main.start_game("ra")
	host.without_screen = false
	var from := Time.get_ticks_msec()
	await c_wait([a[1] if a.size() > 1 else "1.5"])
	while host.is_busy() and not host._run_whole():
		await get_tree().process_frame
	Settings.values["infinite_loading"] = was
	host._begin_exit()
	while host.is_busy():
		await get_tree().process_frame
	await _entered()
	return "%d ms até o tabuleiro" % (Time.get_ticks_msec() - from)


func c_back(_a: Array) -> String:
	_tell(get_tree().root, NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	return ""


## The way a window tells its nodes: one by one, without locking the tree as propagate_notification does.
func _tell(n: Node, what: int) -> void:
	n.notification(what)
	if is_instance_valid(n):
		for ch in n.get_children():
			if is_instance_valid(ch) and not ch is Window:
				_tell(ch, what)


func c_intro(a: Array) -> String:
	keep_intro = _on(a, true)
	return ""


func _on(a: Array, toggle_from: bool) -> bool:
	return toggle_from if a.is_empty() else a[0] in ["on", "1", "true", "sim"]


# =====================================================================================================
# The run
# =====================================================================================================

func c_phase(a: Array) -> String:
	if not _in_run():
		return ""
	var g = game
	var n := maxi(1, int(a[0]) if not a.is_empty() else 1)
	g.phase = n
	if g.stage.is_empty():
		_points(Data.phase_start_points(n))
		g.board.types = 6 if n >= Data.LOTUS_PHASE else 5
	g._apply_rise()
	g.relic_offers_pending = 0
	g.shop_pending = false
	g.upgrade_due = false
	if g.rewards != null:
		g.rewards.items.clear()
		g.rewards.prizes.clear()
		g.rewards.showing = ""
		g.rewards.left = 0.0
		g.rewards._gap = 0.0
		if g.reward_ribbon != null:
			g.reward_ribbon._clear()
	g.phase_hold = 0.0
	g.phase_banner_due = false
	g.apep_armed = false
	g.sand_armed = false
	for k in WAVES:
		if k in ["apep", "metal", "sand"]:
			continue
		g.set(k + "_next_count", Data.call(k + "_count_for_phase", n))
	return ""


## Points without what they would open by themselves: the next upgrade stays ahead of them.
func _points(n: int) -> void:
	var g = game
	g.score = n
	watch.forget_score()
	g.shown_score = float(n)
	g.spells.next_upgrade_score = (n / Data.SPELL_UPGRADE_SCORE_STEP + 1) * Data.SPELL_UPGRADE_SCORE_STEP


func c_score(a: Array) -> String:
	if _in_run():
		_points(int(a[0]) if not a.is_empty() else 0)
	return ""


func c_near(_a: Array) -> String:
	if not _in_run():
		return ""
	var g = game
	if g.stage.is_empty():
		_points(Data.phase_start_points(g.phase + 1) - 10)
		return "faltam 10 pontos para a fase %d" % (g.phase + 1)
	match String(g.stage.goal.type):
		"score", "boss":
			g.score = g._goal_target() - 10
			if g.boss != null:
				g.score += g.boss.from_score
		"symbol":
			g.stage_symbols = g._goal_target() - 1
		"chains":
			g.chains_made = g._goal_target() - 1
		"survive":
			g.run_time = g._goal_target() - 2.0
	return g._goal_progress_text()


func _spells(who: String) -> Array:
	if who == "all":
		return game.spells.order
	if who in game.spells.order:
		return [who]
	if who.is_valid_int() and int(who) >= 1 and int(who) <= game.spells.order.size():
		return [game.spells.order[int(who) - 1]]
	fail("magias desta partida: " + ", ".join(game.spells.order))
	return []


func c_charge(a: Array) -> String:
	if _in_run():
		for sid in _spells(a[0] if not a.is_empty() else "all"):
			game.spells.spells[sid].charge = float(a[1]) if a.size() > 1 else 100.0
			game.spells.spells[sid].cooldown = 0.0
	return ""


func c_level(a: Array) -> String:
	if a.size() < 2:
		return fail("falta o nível")
	if _in_run():
		for sid in _spells(a[0]):
			game.spells.spells[sid].level = clampi(int(a[1]), 1, int(game.spells._spell_def(sid).max_level))
	return ""


func _relic_ids() -> Array:
	return (Data.RELICS + Data.CURSED_RELICS).map(func(r): return r.id)


func c_relic(a: Array) -> String:
	if not _in_run():
		return ""
	for id in a:
		if id == "none":
			game.relics.clear()
		elif id == "all":
			game.relics = _relic_ids()
		elif Data.relic(id).is_empty():
			return fail("relíquias: " + ", ".join(_relic_ids()))
		else:
			game.relics.append(id)
	game._recompute_relic_mods()
	game._apply_rise()
	return ", ".join(game.relics)


func c_seq(a: Array) -> String:
	if _in_run():
		game.seq_level = int(a[0]) if not a.is_empty() else 1
		game.seq_timer = game._seq_window()
		game.seq_pop = 1.0
	return ""


func c_hour(a: Array) -> String:
	if _in_run():
		game.hour = clampf(float(a[0]) if not a.is_empty() else 0.0, 0.0, 1.0)
		game._apply_daylight(true)
	return ""


func c_music(a: Array) -> String:
	if not _in_run():
		return ""
	var g = game
	var what: String = String(a[0]) if not a.is_empty() else "info"
	if what == "info":
		return str(g.run_music.info())
	if what == "end":
		var info: Dictionary = g.run_music.info()
		var id: String = String(info["song"])
		if id == "":
			return fail("não há música tocando")
		g.run_music.play_song(id, maxf(0.0, float(info["end"]) - 2.0))
		return ""
	var mid: String = what.to_lower()
	if not g.run_music.SONGS.has(mid):
		return fail("músicas: " + ", ".join(g.run_music.SONGS.keys()))
	g.run_music.play_song(mid)
	return ""


func c_coins(a: Array) -> String:
	Save.coins = int(a[0]) if not a.is_empty() else 0
	Save.shop_coins = Save.coins
	Save.stats_changed.emit()
	return ""


func c_god(a: Array) -> String:
	immortal = _on(a, not immortal)
	return "on" if immortal else "off"


func c_hint(a: Array) -> String:
	no_hint = not _on(a, no_hint)
	return ""


func c_curses(a: Array) -> String:
	if not a.is_empty() and a[0] == "next":
		if a.size() < 2 or game.boss == null or not a[1] in Journey.CURSES[game.boss.id]:
			return fail("curses next NOME, com uma maldição do boss desta luta")
		next_curse = a.slice(1)
		no_curses = true
		clock_runs = true
		game.boss_curse_t = 0.8
		return ""
	clock_runs = false
	next_curse = []
	no_curses = not _on(a, no_curses)
	return ""


func c_stops(a: Array) -> String:
	no_stops = not _on(a, no_stops)
	if not no_stops and game != null:
		_points(game.score)
	return ""


func c_reward(a: Array) -> String:
	if not _in_run():
		return ""
	var kind: String = String(a[0]).to_lower() if not a.is_empty() else "relic"
	if not (kind in ["relic", "spell", "cursed"]):
		return fail("reward relic|spell|cursed [N]")
	var n := maxi(1, int(a[1]) if a.size() > 1 and String(a[1]).is_valid_int() else 1)
	var g = game
	var made := 0
	for i in n:
		if kind == "spell":
			var eligible: Array = g.spells.eligible_upgrades()
			if eligible.is_empty():
				continue
			var drawn: Dictionary = FairDraw.upgrades(g.rng_relics, eligible, g.upgrade_owed)
			g.upgrade_owed = drawn.owed
			g.rewards.add({"kind": "spell", "n": g.spells.next_upgrade_score, "ids": drawn.picks.duplicate(), "cursed": ""})
			made += 1
			continue
		var waiting: Dictionary = g._waiting_relics()
		var offer: Array = g._roll_relic_offer()
		var ids: Array = []
		var cursed := ""
		for id in offer:
			var sid := String(id)
			if g._is_cursed_relic(sid):
				cursed = sid
			else:
				ids.append(sid)
		if kind == "cursed" and cursed == "":
			var pool: Array = []
			for c in Data.CURSED_RELICS:
				var cid := String(c.id)
				if not (cid in g.relics) and not waiting.has(cid) and g._relic_usable(cid):
					pool.append(cid)
			if pool.is_empty():
				continue
			cursed = FairDraw.cursed(g.rng_relics, pool)
		if ids.is_empty() and cursed == "":
			continue
		g.rewards.add({"kind": "relic", "n": g.phase, "ids": ids, "cursed": cursed})
		made += 1
	if made == 0:
		return fail("nenhuma recompensa para enfileirar")
	return ""


func c_fair(_a: Array) -> String:
	if not _in_run():
		return ""
	Save.shop_coins = maxi(Save.shop_coins, 500)
	Save.stats_changed.emit()
	game.shop_pending = true
	return ""


func c_rewardtime(a: Array) -> String:
	if not _in_run():
		return ""
	if game.rewards == null:
		return fail("esta partida não tem recompensas")
	game.rewards.left = maxf(0.0, float(a[0]) if not a.is_empty() else 0.0)
	return ""


func c_mods(a: Array) -> String:
	if _in_run():
		game.event_mods = [] if a.is_empty() or a[0] == "none" else Array(a[0].split(",")).map(func(s): return int(s))
		game.start_modifiers()
	return ""


func c_curse(a: Array) -> String:
	if not _in_run():
		return ""
	if game.boss == null:
		return fail("só numa luta de boss (boss ra, boss anubis)")
	var has: Array = Journey.CURSES[game.boss.id]
	if a.is_empty() or not a[0] in has:
		return fail("maldições deste boss: " + ", ".join(has))
	game.boss.cast(a[0])
	return ""


func c_cast(a: Array) -> String:
	if not _in_run():
		return ""
	var g = game
	if a.is_empty() or _spells(a[0]).is_empty() or a[0] == "all":
		return fail("magias desta partida: " + ", ".join(g.spells.order))
	var sid: String = _spells(a[0])[0]
	c_charge([sid])
	if sid == "rhythm":
		g._begin_spell_aim(sid)
		if g.rhythm_game == null:
			return fail("o Ritmo não abriu (pausa, escolha, selo no tabuleiro ou outra mira)")
		return ""
	if sid == "drumming" and a.size() > 1 and a[1] == "limpo":
		g.spells.cast_drumming(g.board)   # what _cast_drawing_spell does for it, without the guide and the grade of the drawing
		return ""
	g._begin_spell_aim(sid)
	if g.spells.aiming_spell != sid:
		return fail("a mira não abriu (pausa, escolha, selo no tabuleiro ou outra mira)")
	await frames(2)
	var col := clampi(int(a[1]) if a.size() > 1 and String(a[1]).is_valid_int() else 2, 0, Board.COLS - 1)
	var mid: Vector2 = g.BOARD_POS + Vector2(Board.COLS, Board.ROWS) * Board.CELL * 0.5
	match sid:
		"sun_beam":
			g._fire_sun_beam(col)
		"line_cut":
			var r: int = maxi(0, g.board.top_idle_row()) + 1
			g.aim_strokes = [[g.BOARD_POS + g.board.cell_center(Vector2i(0, r)), g.BOARD_POS + g.board.cell_center(Vector2i(Board.COLS - 1, r))]]
			g._finish_line_cut()
		"mummy_path":
			for r in range(Board.ROWS - 1, -1, -1):
				for c in Board.COLS:
					if g.mummy_pick.size() < g.spells.mummy_target_count() and g.board.can_mummy_target(Vector2i(c, r)):
						g.mummy_pick.append(g.board.grid[r][c])
			g._cast_mummy_path()
		"copy_beat":
			for r in range(Board.ROWS - 1, -1, -1):
				for c in Board.COLS:
					if g.copy_beat_pick.size() < g.spells.copy_beat_target_count() and g.board.can_copy_beat_target(Vector2i(c, r)):
						g.copy_beat_pick.append(g.board.grid[r][c])
			g._cast_copy_beat()
		"pull_strings":
			for r in range(Board.ROWS - 1, -1, -1):
				for c in Board.COLS:
					if g.pull_strings_pick.size() < g.spells.pull_strings_target_count() and g.board.can_pull_strings_target(Vector2i(c, r), g.spells.pull_strings_allow_negative()):
						g.pull_strings_pick.append(g.board.grid[r][c])
			g._cast_pull_strings()
		"taut_string":
			for r in range(Board.ROWS - 1, -1, -1):
				for c in Board.COLS:
					if g.taut_string_pick.size() < g.spells.taut_string_count() * 2 and g.board.can_taut_string_target(Vector2i(c, r)):
						g.taut_string_pick.append(g.board.grid[r][c])
			g._cast_taut_string()
		"hungry_wave":
			if not g._cast_hungry_wave(col):
				g._drop_aim()
				return fail("a coluna %d não tem bloco para a onda" % col)
		"scaly_block":
			g.aim_strokes = g.spells.stencil_segments(sid).map(func(s): return [mid + s[0], mid + s[1]])
			g._cast_drawing_spell(sid)
			if a.size() > 1 and String(a[1]) == "pick":
				return ""
			var target := Vector2i(-1, -1)
			if a.size() > 2 and String(a[1]).is_valid_int() and String(a[2]).is_valid_int():
				target = Vector2i(int(a[1]), int(a[2]))
			else:
				for r in range(Board.ROWS - 1, -1, -1):
					for c in Board.COLS:
						if target.x < 0 and g.board.sobek.can_make_scaly(Vector2i(c, r)):
							target = Vector2i(c, r)
			if not g._place_scaly(target):
				return fail("a casa %d %d não pode virar bloco escamoso" % [target.x, target.y])
		_:
			g.aim_strokes = g.spells.stencil_segments(sid).map(func(s): return [mid + s[0], mid + s[1]])
			g._cast_drawing_spell(sid)
	return ""


func c_bite(_a: Array) -> String:
	if not _in_run():
		return ""
	if not game.board.sobek.wave_active():
		return fail("não há onda faminta ativa")
	if not game.board.sobek.bite():
		return fail("a onda não pode morder agora")
	return ""


## Sobek: tries the card once and answers true when it was refused at the card, with the charge kept and no cooldown.
func card_refused(sid: String) -> bool:
	if game == null:
		return false
	var before: float = game.spells.get_charge(sid)
	game._begin_spell_aim(sid)
	return game.spells.aiming_spell == "" and game.spells.get_charge(sid) == before and float(game.spells.spells[sid].cooldown) == 0.0


func c_rhythm(a: Array) -> String:
	if not _in_run():
		return ""
	if game.rhythm_game == null:
		return fail("não há Ritmo ativo")
	var ok: bool = a.is_empty() or a[0] != "miss"
	if not game.rhythm_game.answer(ok):
		return fail("o Ritmo já não tem bloco aceso para responder")
	return "acerto" if ok else "erro"


## Moves the blocks of the running Ritmo to chosen cells, so a check or a film is always the same.
func c_marks(a: Array) -> String:
	if not _in_run():
		return ""
	var R = game.rhythm_game
	if R == null:
		return fail("não há Ritmo ativo")
	for i in mini(a.size() / 2, R.cells.size()):
		R.cells[i] = Vector2i(int(a[i * 2]), int(a[i * 2 + 1]))
	if game.set_fx != null:
		game.set_fx.rhythm.now.clear()
		game.set_fx.rhythm.map(R)
	return str(R.cells)


## The finger taps each lit block: hit = at the moment, early = half a beat before, miss = lets it pass.
func c_tempo(a: Array) -> String:
	if not _in_run():
		return ""
	var g = game
	var R = g.rhythm_game
	if R == null:
		return fail("não há Ritmo ativo")
	g._finger_setup()
	for i in mini(a.size(), R.cells.size()):
		while not R.is_lit(i):
			await frames()
		var at: Vector2 = g.board.position + g.board.cell_center(R.cells[i])
		if a[i] == "miss":
			while String(R.results[i]) == "":
				await frames()
			continue
		while R.moment_time(i) - R.elapsed > (0.45 if a[i] == "early" else 0.02) + 0.15:
			await frames()                       # the finger comes only for the tap: it would hide the block
		await g._finger_move(at + Vector2(18, 26), 0.13, false)
		await g._finger_press(true)
		await frames(4)
		await g._finger_press(false)
		g._finger = Vector2(-99, -99)
		g._finger_layer.queue_redraw()
	g._finger = Vector2(-99, -99)
	g._finger_layer.queue_redraw()
	return " ".join(R.results)


func c_strike(a: Array) -> String:
	if not _in_run():
		return ""
	var g = game
	c_charge(["copy_beat"])
	g._begin_spell_aim("copy_beat")
	if g.spells.aiming_spell != "copy_beat":
		return fail("a mira não abriu")
	g._finger_setup()
	for i in range(0, a.size() - 1, 2):
		var c := Vector2i(int(a[i]), int(a[i + 1]))
		await g._finger_move(g.board.position + g.board.cell_center(c) + Vector2(8, 12), 0.35, false)
		await g._finger_press(true)
		await frames(5)
		await g._finger_press(false)
	g._finger = Vector2(-99, -99)
	g._finger_layer.queue_redraw()
	return ""


## Spell 3 on chosen blocks: what board.mark_drum_blocks does, without the draw.
func c_drums(a: Array) -> String:
	if not _in_run():
		return ""
	for i in range(0, a.size() - 1, 2):
		var b = game.board.grid[int(a[i + 1])][int(a[i])]
		if not game.board._drum_candidate(b):
			return fail("a casa %s %s não pode virar tambor" % [a[i], a[i + 1]])
		b.drum = 1
		b.drum_lv = clampi(a.size() / 2, 1, 3)
		b.pop = Board.POP_TIME
	return ""


## The curse "drumbeat" on a chosen block: what board.cast_drumbeat does, without the draw.
func c_wardrum(a: Array) -> String:
	if not _in_run():
		return ""
	if a.size() < 2 or game.boss == null or game.boss.id != "set":
		return fail("só na luta contra o Set: boss set; wardrum C L")
	var c := Vector2i(int(a[0]), int(a[1]))
	var b = game.board.grid[c.y][c.x]
	if not game.board._set_plain(b):
		return fail("a casa não tem um bloco comum parado")
	game.boss.cast("drumbeat")
	game.boss.casting = ""                 # he does everything he does for a curse, and the drum goes to the chosen block
	while game.boss != null and game.boss.release_t >= 0.0:
		await frames()
	if game.boss == null or not game.board._set_plain(b):
		return ""
	b.war_drum = Board.DRUM_BEATS
	b.war_drum_t = Board.DRUM_EVERY
	game.board.set_drumbeat_started.emit(c)
	return ""


func c_dice(a: Array) -> String:
	if not _in_run():
		return ""
	game.board.rng.seed = int(a[0]) if not a.is_empty() else 7
	return ""


func c_touch(a: Array) -> String:
	if not _in_run():
		return ""
	if not a.is_empty() and a[0] in ["signal", "order"]:
		var p := Vector2i(-1, -1)
		if a[0] == "signal":
			p = game.board.set_block_cell(game.board.signal_block)
		elif game.board.order_cells.size() == 3:
			p = game.board.order_cells[clampi(int(a[1]) - 1 if a.size() > 1 else 0, 0, 2)]
		if p.x < 0:
			return fail("não há bloco de %s agora" % a[0])
		a = [p.x, p.y]
	var g = game
	g._finger_setup()
	var c := Vector2i(int(a[0]), int(a[1]))
	await g._finger_move(g.board.position + g.board.cell_center(c) + Vector2(10, 14), 0.22, false)
	await g._finger_press(true)
	await frames(4)
	await g._finger_press(false)
	g._finger = Vector2(-99, -99)
	g._finger_layer.queue_redraw()
	return ""


func c_setlook(a: Array) -> String:
	if not _in_run():
		return ""
	if game.set_fx == null or a.size() < 2:
		return fail("só numa partida de Set: setlook copy A")
	game.set_fx.set_look(a[0], a[1])
	return ""


## Drives the aim with a real finger along the drawing stencil: joined segments are one stroke, lifted between
## strokes. Stops after `part` of the total length and leaves the finger down (hold) or lifts it.
func c_trace(a: Array) -> String:
	if not _in_run():
		return ""
	var g = game
	if a.is_empty() or _spells(a[0]).is_empty() or a[0] == "all":
		return fail("magias desta partida: " + ", ".join(g.spells.order))
	var sid: String = _spells(a[0])[0]
	var segs: Array = g.spells.stencil_segments(sid)
	if segs.is_empty():
		var drawing: Array = g.spells.order.filter(func(s: String) -> bool: return not g.spells.stencil_segments(s).is_empty())
		return fail("trace só em magia de desenho: " + (", ".join(drawing) if not drawing.is_empty() else "nenhuma nesta partida"))
	var part := 1.0
	var hold := true
	for w in a.slice(1):
		if w == "hold" or w == "lift":
			hold = w == "hold"
		elif w.is_valid_float():
			part = clampf(float(w), 0.0, 1.0)
		else:
			return fail("trace 1-4 [parte 0..1] [hold|lift]")
	var mid: Vector2 = g._draw_mid()
	var strokes: Array = []
	for s in segs:
		var p0: Vector2 = mid + s[0]
		var p1: Vector2 = mid + s[1]
		if not strokes.is_empty():
			var last: Vector2 = strokes.back().back()
			if last.distance_to(p0) < 0.5:
				strokes.back().append(p1)
				continue
			if last.distance_to(p1) < 0.5:
				strokes.back().append(p0)
				continue
		strokes.append([p0, p1])
	var total := 0.0
	for st in strokes:
		for i in range(1, st.size()):
			total += (st[i] as Vector2).distance_to(st[i - 1])
	var left: float = maxf(0.0, total * part)
	c_charge([sid])
	g._begin_spell_aim(sid)
	if g.spells.aiming_spell != sid:
		return fail("a mira não abriu (pausa, escolha, selo no tabuleiro ou outra mira)")
	await frames(1)
	if g.spells.aiming_spell != sid:
		return ""
	var at: Vector2 = strokes[0][0]
	g._on_aim_input(_trace_ev(at, 1))
	await frames(1)
	if g.spells.aiming_spell != sid:
		return ""
	for si in strokes.size():
		if left <= 0.001:
			break
		var st: Array = strokes[si]
		if si > 0:
			g._on_aim_input(_trace_ev(at, 0))
			await frames(1)
			if g.spells.aiming_spell != sid:
				return ""
			at = st[0]
			g._on_aim_input(_trace_ev(at, 1))
			await frames(1)
			if g.spells.aiming_spell != sid:
				return ""
		for i in range(1, st.size()):
			if left <= 0.001:
				break
			var nxt: Vector2 = st[i]
			var d: float = at.distance_to(nxt)
			if d <= 0.0:
				continue
			if d > left:
				at = at.lerp(nxt, left / d)
				left = 0.0
			else:
				left = maxf(0.0, left - d)
				at = nxt
			g._on_aim_input(_trace_ev(at))
			await frames(1)
			if g.spells.aiming_spell != sid:
				return ""
	if not hold and g.spells.aiming_spell == sid:
		g._on_aim_input(_trace_ev(at, 0))
	return ""


## One finger event for `trace`: press = 1, release = 0, motion = -1.
func _trace_ev(at: Vector2, press := -1) -> InputEvent:
	if press >= 0:
		var bt := InputEventMouseButton.new()
		bt.button_index = MOUSE_BUTTON_LEFT
		bt.pressed = press > 0
		bt.position = at
		bt.global_position = at
		return bt
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	return mv


# =====================================================================================================
# The board
# =====================================================================================================

func _block(token: String) -> Variant:
	if token == "." or token == "":
		return null
	var b = game.board
	if token.is_valid_int():
		return b.new_block(clampi(int(token), 0, 5))
	var k := token[0]
	if not SP.has(k):
		fail("peça desconhecida: %s (use 0-5, . ou %s)" % [token, " ".join(SP.keys())])
		return null
	var t: int = int(token.substr(1)) if token.length() > 1 else _dice.randi_range(0, b.types - 1)
	var made: Dictionary = b.new_block(clampi(t, 0, 5))
	made.sp = SP[k]
	made.fire = k == "b"
	return made


## The stones on screen go away at once, without breaking.
func _wipe() -> void:
	var g = game
	g._drop_pieces()
	g.board._empty_grid()
	g.board._clear_pending()
	g.board.release()
	g.board.chain = 1
	g.board.over = false
	g.board.grace = 0.0
	g.board.rise_offset = 0.0


func c_board(a: Array) -> String:
	if not _in_run():
		return ""
	var text := " ".join(a)
	var swap: Array = []
	if BOARDS.has(text):
		swap = BOARDS[text][1]
		text = BOARDS[text][0]
	var rows := text.split("/", false)
	if rows.is_empty() or rows.size() > Board.ROWS:
		return fail("de 1 a %d linhas, ou um pronto: %s" % [Board.ROWS, " ".join(BOARDS.keys())])
	var made: Array = []
	for row in rows:
		var cells: Array = Array(row.split(" ", false)) if " " in row.strip_edges() else Array(row.strip_edges().split(""))
		if cells.size() != Board.COLS:
			return fail("a linha \"%s\" tem %d casas, são %d" % [row, cells.size(), Board.COLS])
		made.append(cells.map(_block))
		if _err != "":
			return ""
	_wipe()
	var b = game.board
	for i in made.size():
		b.grid[Board.ROWS - made.size() + i] = made[i]
	b.start_drawn_rows()
	b._new_next_row()
	b.rise_pause = 1e9
	await frames(2)
	return "a jogada é swap %d %d; a subida fica parada (rise on)" % swap if not swap.is_empty() else ""


func c_dump(_a: Array) -> String:
	if not _in_run():
		return ""
	var letters := {}
	for k in SP:
		if k != "b":
			letters[SP[k]] = k
	var rows: Array = []
	for row in game.board.grid:
		if rows.is_empty() and row.all(func(b): return b == null):
			continue
		rows.append(" ".join(row.map(func(b): return "." if b == null else (str(b.t) if b.sp == "" else ("b" if b.fire else letters.get(b.sp, "?")) + str(b.t)))))
	return "/".join(rows) if not rows.is_empty() else ". . . . . ."


func c_height(a: Array) -> String:
	if _in_run():
		_wipe()
		game.board.setup(int(a[1]) if a.size() > 1 else -1, clampi(int(a[0]) if not a.is_empty() else 6, 2, Board.ROWS - 1))
		await frames(2)
	return ""


func c_put(a: Array) -> String:
	if not _in_run():
		return ""
	if a.size() < 3:
		return fail("put PEÇA coluna linha")
	var at := Vector2i(int(a[1]), int(a[2]))
	if at.x < 0 or at.x >= Board.COLS or at.y < 0 or at.y >= Board.ROWS:
		return fail("coluna 0-5, linha 0-11")
	var made = _block(a[0])
	if _err == "":
		game.board.grid[at.y][at.x] = made
	return ""


func c_swap(a: Array) -> String:
	if not _in_run():
		return ""
	if a.size() < 2 or not game.board.try_swap(int(a[1]), int(a[0])):
		return fail("essa troca não pode")
	return ""


func c_match(_a: Array) -> String:
	if not _in_run():
		return ""
	var mv: Array = game.board.find_player_move()
	if mv.is_empty():
		return fail("nenhuma jogada combina agora")
	_move(mv)
	return "%s com %s" % mv


func _move(mv: Array) -> void:
	var d: Vector2i = mv[1] - mv[0]
	if d.y == 0:
		game.board.try_swap(mv[0].y, mv[0].x)
	elif d.x == 0:
		game.board.try_swap_vertical(mv[0].y, mv[0].x, 1)
	else:
		game.board.try_swap_diagonal(mv[0], d)


func c_rise(a: Array) -> String:
	if not _in_run():
		return ""
	match a[0] if not a.is_empty() else "now":
		"on":
			game.board.rise_pause = 0.0
		"off":
			game.board.rise_pause = 1e9
		_:
			if not game.board.raise_now():
				return fail("a pilha não pode subir agora")
	return ""


func _wave_live(k: String) -> bool:
	var g = game
	if g.boss != null or g.tutorial != null:
		return false
	if k == "apep":
		return g.stage.has("apep") if not g.stage.is_empty() else g.phase >= Data.APEP_FIRST_LEVEL
	return Data.call(k + "_wave_active", g.phase, g.time)


func c_wave(a: Array) -> String:
	if not _in_run():
		return ""
	if a.is_empty() or not WAVES.has(a[0]):
		return fail("ondas: " + " ".join(WAVES.keys()))
	var k: String = a[0]
	var n := int(a[1]) if a.size() > 1 else maxi(1, int(game.get(k + "_next_count")))
	if _wave_live(k):
		game.set(k + "_armed", true)
		game.set(k + "_next_count", n)
		game.set(k + "_timer", 0.01)
		return "pela onda do jogo"
	return "%d no tabuleiro, sem aviso: a onda não existe na fase %d" % [game.board.call(WAVES[k][1], n), game.phase]


func c_card(a: Array) -> String:
	if not _in_run():
		return ""
	if a.is_empty() or not WAVES.has(a[0]):
		return fail("ondas: " + " ".join(WAVES.keys()))
	if not _wave_live(a[0]):
		return fail("a onda não existe na fase %d" % game.phase)
	game.set(a[0] + "_timer", float(a[1]) if a.size() > 1 else 9.0)
	return ""


func c_waves(a: Array) -> String:
	if _in_run():
		for k in WAVES:
			game.set(k + "_timer", game.get(k + "_interval") if _on(a, true) else 1e9)
	return ""


# =====================================================================================================
# Screens
# =====================================================================================================

## Puts the loading and pause look on, without writing the save.
func c_equip(a: Array) -> String:
	var ids: Array = load("res://scripts/transitions/trans_data.gd").ids()
	if a.is_empty():
		return Save.active_transition
	if not a[0] in ids:
		return fail("equip: " + ", ".join(ids))
	Save.active_transition = a[0]
	return ""


func c_open(a: Array) -> String:
	if not _in_run():
		return ""
	var g = game
	var what: String = a[0] if not a.is_empty() else ""
	if g.choosing_upgrade and what in ["upgrade", "relic", "cursed", "fair"]:
		return fail("já há uma escolha aberta")
	match what:
		"upgrade":
			g._open_upgrade_modal(g.spells.order.slice(0, 3))
		"relic":
			g._open_relic_modal(["feather_of_maat", "golden_scarab", "double_crown"])
		"cursed":
			g._open_relic_modal(["feather_of_maat", "golden_scarab", "double_crown", "red_crown_of_set"])
		"fair":
			Save.shop_coins = maxi(Save.shop_coins, 500)
			g._open_shop()
		"pause":
			g._toggle_pause()
		"powers", "settings":
			if not g.paused:
				g._toggle_pause()
			var p = g.pause_layer
			p.finish()
			if p.page != "" and p.page != what:
				p.close_page()
				p.finish()
			p.open_page(what)
			p.finish()
		"over":
			g.ad_continue_used = true
			g.free_retries = 0
			g._on_topped_out()
		"offer":
			g.ad_continue_used = false
			g.free_retries = 0
			g._on_topped_out()
		"won", "lost":
			if g.stage.is_empty():
				return fail("só numa fase da Jornada (stage ra_1)")
			if what == "won":
				g._stage_won()
			else:
				g._stage_lost()
		_:
			return fail("telas: upgrade relic cursed fair pause powers settings over offer won lost")
	await frames(2)
	return ""


func c_pick(a: Array) -> String:
	if not _in_run():
		return ""
	if game.reward_layer != null:
		var screen = game.reward_layer
		for i in 600:
			if not is_instance_valid(screen) or screen.can_pick():
				break
			await get_tree().process_frame
		if not is_instance_valid(screen):
			return ""
		var row := 0
		var col := int(a[0]) if not a.is_empty() else 0
		if a.size() > 1:
			row = int(a[0])
			col = int(a[1])
		var options: Array = game.rewards.options(row)
		if col < 0 or col >= options.size():
			return fail("a linha %d não tem a coluna %d" % [row, col])
		screen.pick(row, String(options[col]))
		return ""
	var layer = game.upgrade_layer if game.upgrade_layer != null else game.relic_layer
	if layer == null:
		return fail("nenhuma escolha aberta")
	for i in 600:
		if not is_instance_valid(layer) or layer.can_pick():
			break
		await get_tree().process_frame
	layer.choose(int(a[0]) if not a.is_empty() else 0)
	return ""


func c_confirm(_a: Array) -> String:
	if not _in_run():
		return ""
	var screen = game.reward_layer
	if screen == null:
		return fail("nenhuma tela de recompensas aberta")
	for i in 600:
		if not is_instance_valid(screen) or screen.can_pick():
			break
		await get_tree().process_frame
	if is_instance_valid(screen):
		screen.confirm()
	return ""


func c_lang(a: Array) -> String:
	Settings.set_value("language", "en" if not a.is_empty() and a[0] == "en" else "pt_BR")
	Locale.apply(Settings.get_value("language"))
	await frames(2)
	return ""


func c_text(a: Array) -> String:
	Settings.set_value("text_size", clampi(int(a[0]) if not a.is_empty() else 0, 0, 2))
	await frames(2)
	return ""


## set game.board.types 6 | set opt.reduce_motion on | set game.spells.spells.sun_beam.charge 50
func c_set(a: Array) -> String:
	if a.size() < 2:
		return fail("set ALVO VALOR")
	var raw := " ".join(a.slice(1))
	var v = raw.trim_prefix("\"").trim_suffix("\"") if a[0].begins_with("opt.") and not raw.is_valid_float() and not raw in ["true", "false"] else _eval(raw)
	if _err != "":
		return ""
	if a[0].begins_with("opt."):
		Settings.set_value(a[0].trim_prefix("opt."), v)
		return ""
	var cut: int = a[0].rfind(".")
	if cut < 0:
		return fail("o alvo precisa de um dono: game.score")
	var owner_ = _eval(a[0].left(cut))
	if _err != "" or owner_ == null:
		return fail("não achei " + a[0].left(cut))
	var prop: String = a[0].substr(cut + 1)
	if not (prop in owner_):
		return fail("%s não tem %s" % [a[0].left(cut), prop])
	if owner_ is Object:
		owner_.set(prop, type_convert(v, typeof(owner_.get(prop))) if owner_.get(prop) != null else v)
	else:
		owner_[prop] = type_convert(v, typeof(owner_[prop]))
	return ""


func _resize(size: Vector2i) -> void:
	get_window().size = size


func c_screen(a: Array) -> String:
	var named := {"phone": Vector2i(720, 1280), "tall": Vector2i(720, 1600), "tablet": Vector2i(960, 1280)}
	var want: Vector2i = named.get(a[0] if not a.is_empty() else "phone", Vector2i.ZERO)
	if want == Vector2i.ZERO:
		var wh: PackedStringArray = a[0].split("x")
		if wh.size() != 2 or int(wh[0]) < 200 or int(wh[1]) < 200:
			return fail("screen 720x1600, phone, tall ou tablet")
		want = Vector2i(int(wh[0]), int(wh[1]))
	_resize(want)
	await frames(4)
	return str(get_window().size)


func c_audit(a: Array) -> String:
	await frames(3)
	var bad: Array = Guard.audit(main)
	if bad.is_empty():
		return "nenhum texto fora do lugar"
	if bad.size() <= (int(a[0]) if not a.is_empty() else 0):
		return "%d, dentro do aceito" % bad.size()
	failed += 1
	return "%d textos com problema\n" % bad.size() + "\n".join(bad.slice(0, 30).map(func(v): return "   %s \"%s\" %s %s" % [v.kind, String(v.text).left(40), v.get("detail", ""), v.get("path", "")]))


func _centre(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)


func controls() -> Array:
	var screen := get_viewport().get_visible_rect()
	return main.find_children("*", "Control", true, false).filter(func(c): return c.is_visible_in_tree() and screen.has_point(_centre(c)) \
		and (c is BaseButton or c is Label or c is RichTextLabel or c.gui_input.get_connections().size() > 0))


static func text_of(c: Control) -> String:
	return String(c.text) if "text" in c else ""


func c_ui(_a: Array) -> String:
	return "\n" + "\n".join(controls().map(func(c):
		var p := _centre(c)
		return "   %4d,%4d %-12s %s%s" % [p.x, p.y, c.get_class(), text_of(c).replace("\n", " ").left(60), " (apagado)" if c is BaseButton and c.disabled else ""]))


func c_tap(a: Array) -> String:
	var at := Vector2.ZERO
	if a.size() >= 2 and a[0].is_valid_float() and a[1].is_valid_float():
		at = Vector2(float(a[0]), float(a[1]))
	else:
		var want := " ".join(a).to_lower()
		var found := controls().filter(func(c): return want in text_of(c).to_lower())
		var buttons := found.filter(func(c): return c is BaseButton)
		if found.is_empty():
			return fail("nada na tela com \"%s\"" % want)
		at = _centre((buttons if not buttons.is_empty() else found)[0])
	await finger([at])
	return "%d,%d" % [at.x, at.y]


func c_tapribbon(_a: Array) -> String:
	if not _in_run():
		return ""
	if game.rewards == null or not game.rewards.tap():
		return fail("não há faixa na tela para tocar")
	await frames(2)
	return ""


func c_drag(a: Array) -> String:
	if a.size() < 4:
		return fail("drag x1 y1 x2 y2 [s]")
	var from := Vector2(float(a[0]), float(a[1]))
	var to := Vector2(float(a[2]), float(a[3]))
	var n := maxi(2, roundi((float(a[4]) if a.size() > 4 else 0.25) * 60.0))
	await finger(range(n + 1).map(func(i): return from.lerp(to, float(i) / n)))
	return ""


## A finger goes down on the first point, passes by the others and leaves on the last.
func finger(points: Array) -> void:
	_mouse(points[0], true)
	for p in points.slice(1):
		await get_tree().process_frame
		var mv := InputEventMouseMotion.new()
		mv.position = p
		mv.global_position = p
		mv.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(mv, true)
	await frames(2)
	_mouse(points.back(), false)
	await frames(2)


func _mouse(at: Vector2, down: bool) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	get_viewport().push_input(mv, true)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	get_viewport().push_input(ev, true)


# =====================================================================================================
# Time
# =====================================================================================================

## The run at its own pace again: a new screen never opens frozen or fast.
func normal() -> void:
	speed = 1.0
	if frozen:
		c_freeze(["off"])
	bot = 0.0


func c_speed(a: Array) -> String:
	speed = clampf(float(a[0]) if not a.is_empty() else 1.0, 0.05, 32.0)
	_hold(speed < 1.0 or frozen)
	return "x%s" % speed


func c_freeze(a: Array) -> String:
	frozen = _on(a, not frozen)
	_hold(frozen or speed < 1.0)
	return "congelado" if frozen else "andando"


## The run stops living by the engine's clock: it only moves by the steps given here.
func _hold(on: bool) -> void:
	if game != null:
		game.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


func c_step(a: Array) -> String:
	if _in_run():
		if not frozen:
			c_freeze(["on"])
		for i in maxi(1, int(a[0]) if not a.is_empty() else 1):
			advance(STEP)
			await get_tree().process_frame
	return ""


func c_ff(a: Array) -> String:
	if not _in_run():
		return ""
	var n := roundi((float(a[0]) if not a.is_empty() else 1.0) * 60.0)
	var from := Time.get_ticks_msec()
	var held: bool = game.process_mode == Node.PROCESS_MODE_DISABLED
	for i in n:
		if game == null:
			break
		advance(STEP)
		watch.look(STEP)
		if i % 12 == 11:
			await get_tree().process_frame
	if game != null and not held:
		_hold(speed < 1.0 or frozen)
	return "%.1f s em %d ms" % [n * STEP, Time.get_ticks_msec() - from]


## One more frame of `delta` for everything of the run that lives by the frame clock: scripts and tweens. Particles and animations of the
## engine keep the real clock.
func advance(delta: float) -> void:
	var g = game
	if g == null:
		return
	_tick(g, delta, g.process_mode == Node.PROCESS_MODE_DISABLED)
	for tw in get_tree().get_processed_tweens():
		if tw.is_valid() and tw.is_running():
			tw.custom_step(delta)


func _tick(n: Node, delta: float, held: bool) -> void:
	if not is_instance_valid(n) or n.is_queued_for_deletion():
		return
	if n != game and n.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	if n.get_script() != null and n.is_processing() and (held or n.can_process()) and n.has_method("_process"):
		n._process(delta)
	if is_instance_valid(n):
		for ch in n.get_children():
			_tick(ch, delta, held)


func c_wait(a: Array) -> String:
	await get_tree().create_timer(maxf(0.0, float(a[0]) if not a.is_empty() else 1.0), true, false, true).timeout
	return ""


func c_until(a: Array) -> String:
	var limit := 30.0
	if a.size() > 1 and a[-1].is_valid_float():
		limit = float(a.pop_back())
	var text := " ".join(a)
	var t := 0.0
	while t < limit:
		var v = _eval(text)
		if _err != "":
			return ""
		if v:
			return "%.1f s" % t
		await get_tree().process_frame
		t += get_process_delta_time() / maxf(0.05, Engine.time_scale)
	return fail("não aconteceu em %s s" % limit)


func c_seed(a: Array) -> String:
	seed(int(a[0]) if not a.is_empty() else 7)
	_dice.seed = int(a[0]) if not a.is_empty() else 7
	fixed_seed = int(a[0]) if not a.is_empty() else 7
	return ""


func c_date(a: Array) -> String:
	Missions.forced_now = -1
	if a.is_empty() or a[0] == "now":
		DailyEvent.forced_now = -1
		return ""
	var t := Time.get_unix_time_from_datetime_string("%sT%s:00" % [a[0], a[1] if a.size() > 1 else "13:00"])
	if t <= 0:
		return fail("date 2026-12-26 13:00")
	DailyEvent.forced_now = int(t)
	return ""


# =====================================================================================================
# States
# =====================================================================================================

func c_snap(a: Array) -> String:
	if not _in_run():
		return ""
	var path := _snap_path(a[0] if not a.is_empty() else "quick")
	_put(path, JSON.stringify(RunState.serialize(game)))
	return path


func _snap_path(n: String) -> String:
	if n.is_absolute_path():
		return n
	var dir := ProjectSettings.globalize_path("res://captures/debug/snaps")
	DirAccess.make_dir_recursive_absolute(dir)
	return dir.path_join(n.validate_filename() + ".json")


func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		fail("não gravei " + path)
		return
	f.store_string(text)
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func c_load(a: Array) -> String:
	var path := _snap_path(a[0] if not a.is_empty() else "quick")
	var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not d is Dictionary:
		return fail("não há " + path)
	return await restore(d)


func restore(d: Dictionary) -> String:
	normal()
	main.continue_game(d)
	return await _entered()


func c_rewind(a: Array) -> String:
	var d: Dictionary = watch.past(float(a[0]) if not a.is_empty() else 5.0)
	if d.is_empty():
		return fail("ainda não há o que voltar")
	return await restore(d)


func c_profile(a: Array) -> String:
	var kind: String = a[0] if not a.is_empty() else "mid"
	if not kind in ["new", "mid", "max", "mine"]:
		return fail("new, mid, max ou mine")
	Save._reset_fields()
	Save.clear_all_runs()
	Save.tutorial_done = kind != "new"
	match kind:
		"mine":
			var copy := Save.read_json("user://mine.json")
			if copy.is_empty():
				return fail("sem cópia do seu perfil (dbg play --mine)")
			var own := Save.path
			Save.path = "user://mine.json"
			Save.load_data()
			Save.path = own
		"mid":
			Save.coins = 3200
			Save.shop_coins = 400
			Save.runs = 18
			Save.best = 31400
			Save.best_level = 6
			Save.best_chain = 5
			Save.total_score = 240000
			Save.ascension_unlocked = Data.ascension_unlocked(6)
			for id in ["ra_1", "ra_2", "ra_3", "ra_trial", "anubis_1"]:
				Save.journey[id] = 2
			for d in Achievements.defs.slice(0, 120):
				Save.achievements[d.id] = 1780000000
		"max":
			Save.coins = 999999
			Save.shop_coins = 9999
			Save.runs = 2600
			Save.best = 480000
			Save.best_level = 32
			Save.best_chain = 14
			Save.total_score = 60000000
			Save.ascension_unlocked = Data.ASCENSION_MAX
			Save.unlocked_filters = [Save.INK_FILTER_ID]
			Save.unlocked_transitions = ["desert", "grains", "marble", "suns"]
			Save.unlocked_bases = Save.BASE_IDS.duplicate()
			Save.unlocked_gods = Data.GOD_PRICE.keys()
			for s in Journey.stages():
				Save.journey[s.id] = 3
			for d in Achievements.defs:
				Save.achievements[d.id] = 1780000000
			for f in Facts.ALL:
				Save.seen_curiosities.append(String(f.id))
	Save.stats_changed.emit()
	if menu != null:
		return await c_go(["title"])
	return ""


func c_gods(a: Array) -> String:
	var what := String(a[0]).to_lower() if not a.is_empty() else ""
	if what in ["unlock", "lock"]:
		if a.size() < 2:
			return fail("gods unlock ID|all | lock ID|all")
		var ids: Array = []
		var target := String(a[1]).to_lower()
		if target == "all":
			ids = Data.GOD_PRICE.keys()
		elif Data.GOD_PRICE.has(target):
			ids = [target]
		else:
			return fail("deuses comprados: " + ", ".join(Data.GOD_PRICE.keys()))
		for gid in ids:
			var id := String(gid)
			if what == "unlock":
				if not (id in Save.unlocked_gods):
					Save.unlocked_gods.append(id)
			else:
				Save.unlocked_gods.erase(id)
		Save.save_data()
	elif what != "":
		return fail("gods [unlock ID|all | lock ID|all]")
	var lines: Array = []
	for g in Data.ACTIVE_GOD_IDS:
		var gid := String(g)
		lines.append("   %s %s" % [gid, "aberto" if Save.is_god_unlocked(gid) else "fechado"])
	return "\n" + "\n".join(lines)


func c_missions(a: Array) -> String:
	var sub: String = String(a[0]).to_lower() if not a.is_empty() else "list"
	if sub == "new":
		Save.missions = {}
		Save.save_data()
		return "progresso apagado"
	if sub == "fill":
		if a.size() < 2 or not (String(a[1]).to_lower() in [Missions.DAILY, Missions.WEEKLY, Missions.FIRST, "all"]):
			return fail("missions fill daily|weekly|first|all [0-100]")
		var kind := String(a[1]).to_lower()
		var pct := 100
		if a.size() > 2:
			if not String(a[2]).is_valid_int():
				return fail("missions fill daily|weekly|first|all [0-100]")
			pct = clampi(String(a[2]).to_int(), 0, 100)
		if kind == Missions.FIRST:
			for step in Missions.FIRST_STEPS:
				var goal := int(step.goal)
				_fill_first(String(step.id), clampi(floori(float(goal) * pct / 100.0), 0, goal))
		else:
			var kinds: Array = [Missions.DAILY, Missions.WEEKLY] if kind == "all" else [kind]
			for k in kinds:
				var id: int = Missions._current_id(k)
				var ms: Array = Missions.missions(k, id)
				var rec: Dictionary = Missions._open(k, id, ms.size())
				var p: Array = rec["p"]
				for i in ms.size():
					var goal := int(ms[i].goal)
					p[i] = clampi(floori(float(goal) * pct / 100.0), 0, goal)
		Save.save_data()
		return "missões a %d%%" % pct
	if sub == "claim":
		if a.size() < 3 or not (String(a[1]).to_lower() in [Missions.DAILY, Missions.WEEKLY, Missions.FIRST]):
			return fail("missions claim daily|weekly|first N")
		var kind := String(a[1]).to_lower()
		if not String(a[2]).is_valid_int():
			return fail("missions claim daily|weekly|first N")
		var idx := String(a[2]).to_int()
		var ms: Array = Missions.missions(kind)
		if idx < 0 or idx >= ms.size():
			return fail("missão %d não existe" % idx)
		var paid: int = Missions.claim(kind, idx)
		return ("%d de ouro" % paid) if paid > 0 else "nada a receber"
	if sub != "list" and not a.is_empty():
		return fail("missions [fill daily|weekly|first|all [0-100] | claim daily|weekly|first N | new]")
	var lines: Array = []
	for k in [Missions.DAILY, Missions.WEEKLY, Missions.FIRST]:
		var ms: Array = Missions.list(k)
		var title := "diárias" if k == Missions.DAILY else ("semanais" if k == Missions.WEEKLY else "iniciais")
		lines.append("%s (%d):" % [title, ms.size()])
		for m in ms:
			lines.append("   %d  %d/%d  %d de ouro  %s, %s  %s" % [int(m.index), int(m.progress), int(m.goal), int(m.reward),
				"feita" if bool(m.done) else "pendente", "paga" if bool(m.claimed) else "não paga", Missions.text(m)])
	return "\n" + "\n".join(lines)


## Raises the lifetime value behind a starter mission to at least `v`; never lowers one.
func _fill_first(id: String, v: int) -> void:
	match id:
		"seq":
			Save.stat_max("seq_best", v)
		"god":
			if v >= 1 and not ("anubis" in Save.unlocked_gods):
				Save.unlocked_gods.append("anubis")
		"phase":
			Save.stat_max("phase_best_ra", v)
		"matches":
			Save.stat_max("matches", v)
		"mummies", "mummies2":
			if Save.stat("blocks_mummy") + Save.stat("blocks_mummyblue") < v:
				Save.stat_max("blocks_mummy", maxi(0, v - Save.stat("blocks_mummyblue")))
		"chain":
			var best := 0
			for g in Data.GOD_IDS:
				best = maxi(best, Save.stat("chain_best_" + String(g)))
			if best < v:
				Save.stat_max("chain_best_ra", v)
		"perfect":
			Save.stat_max("drawings_perfect", v)
		"daily":
			Save.stat_max("daily_stars", v)
		"spells":
			var total := 0
			for k in Save.stats:
				if String(k).begins_with("spell_cast_"):
					total += Save.stat(String(k))
			if total < v:
				var keys: Array = Save.stats.keys().filter(func(k): return String(k).begins_with("spell_cast_"))
				keys.sort()
				var key: String = "spell_cast_line_cut" if keys.is_empty() else String(keys[0])
				Save.stat_max(key, Save.stat(key) + (v - total))


# =====================================================================================================
# Seeing
# =====================================================================================================

func state() -> Dictionary:
	var g = game
	if g == null:
		return {"tela": "menu/" + "/".join(menu.stack) if menu != null else "?"}
	var b = g.board
	var d := {"deus": g.god_id, "fase": g.phase, "pontos": g.score, "tempo": snappedf(g.run_time, 0.1), "sequência": g.seq_level, "cadeia": b.chain,
		"altura": Board.ROWS - maxi(0, range(Board.ROWS).filter(func(r): return b.row_occupied(r)).min() if not b.is_empty() else Board.ROWS),
		"tabuleiro": "rodando" if b.running else "parado", "semente": g.board_seed}
	var why: Array = []
	for k in {"paused": 0, "choosing_upgrade": 0, "game_over": 0, "counting": 0, "intro_active": 0}:
		if g.get(k):
			why.append(k)
	if g.phase_held():
		why.append("phase_held")
	if g.spells.aiming_spell != "":
		why.append("mira " + g.spells.aiming_spell)
	if g.spells.ankh_phase != "":
		why.append("ankh " + g.spells.ankh_phase)
	d["estado"] = ", ".join(why) if not why.is_empty() else "jogando"
	d["magias"] = ", ".join(g.spells.order.map(func(s): return "%s %d%% n%d" % [s, g.spells.get_charge(s), g.spells.get_level(s)]))
	var waves: Array = []
	for k in WAVES:
		if _wave_live(k) and g.get(k + "_timer") < 1e6:
			waves.append("%s %.0f s" % [k, g.get(k + "_timer")])
	d["ondas"] = ", ".join(waves) if not waves.is_empty() else "nenhuma"
	if not g.relics.is_empty():
		d["relíquias"] = ", ".join(g.relics)
	if not g.stage.is_empty():
		d["objetivo"] = "%s: %s" % [g.stage.id, g._goal_progress_text()]
	if not g.event_mods.is_empty():
		d["modificadores"] = str(g.event_mods)
	return d


func c_state(_a: Array) -> String:
	var d := state()
	return "\n" + "\n".join(d.keys().map(func(k): return "   %s: %s" % [k, d[k]]))


func c_get(a: Array) -> String:
	var v = _eval(" ".join(a))
	return str(v)


func c_expect(a: Array) -> String:
	var text := " ".join(a)
	var v = _eval(text)
	if _err != "":
		return ""
	return "ok" if v else fail("falso")


func picture() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func c_shot(a: Array) -> String:
	if DisplayServer.get_name() == "headless":
		return fail("sem janela não há foto (tire o --headless)")
	await frames(2)
	last_shot = out.path_join((a[0] if not a.is_empty() else "shot").validate_filename() + ".png")
	(await picture()).save_png(last_shot)
	return last_shot


var _film := {}


## Pictures of every Nth frame in OUT/NAME/00000.jpg, while the next commands run (`film stop` ends it early). ffmpeg makes the video.
func c_film(a: Array) -> String:
	if DisplayServer.get_name() == "headless":
		return fail("sem janela não há filme (tire o --headless)")
	if a.is_empty() or a[0] == "stop":
		_film = {}
		return ""
	var dir := out.path_join(a[0].validate_filename())
	DirAccess.make_dir_recursive_absolute(dir)
	_film = {"dir": dir, "left": int((float(a[1]) if a.size() > 1 else 5.0) * 60.0), "n": 0, "every": maxi(1, int(a[2]) if a.size() > 2 else 2), "k": 0}
	_roll()
	return dir


func _roll() -> void:
	var F := _film
	while not F.is_empty() and F == _film and F.left > 0:
		await RenderingServer.frame_post_draw
		if F.k % F.every == 0:
			get_viewport().get_texture().get_image().save_jpg("%s/%05d.jpg" % [F.dir, F.n], 0.93)
			F.n += 1
		F.k += 1
		F.left -= 1
		await get_tree().process_frame
	if F == _film:
		_film = {}


func c_pillar(a: Array) -> String:
	if not _in_run():
		return ""
	var id: String = a[0] if not a.is_empty() else ""
	if not id in game.PILLAR_STYLES:
		return fail("pilar desconhecido: %s. Há: %s" % [id, " ".join(game.PILLAR_STYLES)])
	if not Save.has_pillar(id):
		Save.unlocked_pillars.append(id)
	Settings.set_value("pillar_style", id)
	await frames(2)
	return "" if game.pillar_key.begins_with(id + "_") else fail("o jogo não trocou para " + id)


## The nodes that are drawn under `n`, the first ones of each branch: a plain Node (scripts/fx/apep_alarm.gd) has nothing to hide itself.
func _drawn(n: Node) -> Array:
	if n is CanvasItem or n is Node3D or n is CanvasLayer:
		return [n]
	var all: Array = []
	for ch in n.get_children():
		all.append_array(_drawn(ch))
	return all


## One frozen moment seen in layers. Nothing moves between the pictures, so what differs from one to the other is the layer that left.
func c_layers(a: Array) -> String:
	if DisplayServer.get_name() == "headless":
		return fail("sem janela não há foto (tire o --headless)")
	if not _in_run():
		return ""
	var g = game
	var id: String = a[0].validate_filename()
	var fx: Array = []
	for text in a.slice(1):
		var n = _eval(text)
		if _err != "":
			return ""
		if n is Node:
			fx.append_array(_drawn(n))
	var held := frozen
	c_freeze(["on"])
	var clock := Engine.time_scale
	Engine.time_scale = 0.0                 # the shaders and the particles too
	var walls: Array = [g.pillar_root] if g.pillar_root != null else g.well_rocks
	var hidden: Array = []
	var size := Vector2i.ZERO
	var steps := [["tudo", []], ["sem_hud", [g.left_pillar, g.right_pillar]]]
	steps.append_array([["sem_efeito", fx]] if not fx.is_empty() else [["sem_sombra", []], ["sem_pilar", walls]])
	var shadows: bool = g.sun_light.shadow_enabled
	for step in steps:
		if step[0] == "sem_sombra":            # the shadow of a pillar on the stones is not the pillar over them
			g.sun_light.shadow_enabled = false
		for n in step[1]:
			if n.visible:
				n.visible = false
				hidden.append(n)
		await frames(3)
		var im: Image = await picture()
		im.convert(Image.FORMAT_RGB8)
		size = im.get_size()
		var f := FileAccess.open(out.path_join("%s.%s.rgb" % [id, step[0]]), FileAccess.WRITE)      # raw: a PNG takes ten times longer
		f.store_buffer(im.get_data())
		f.close()
	for n in hidden:
		n.visible = true
	g.sun_light.shadow_enabled = shadows
	Engine.time_scale = clock
	c_freeze(["on" if held else "off"])
	var at := func(c: Control, x: float, y: float, w: float, h: float) -> Array:
		var o: Vector2 = c.get_global_transform_with_canvas() * Vector2(x, y)
		return [o.x - w * 0.5, o.y - h * 0.5, w, h]
	var hud := {}
	for i in 4:
		hud["carta %d" % (i + 1)] = at.call(g.left_pillar, g.SPELL_X, g.SPELL_Y0 + g.SPELL_DY * i, 84.0, 84.0)
	hud["seta de subir"] = at.call(g.right_pillar, g.RP_X, g.RP_TOP - 40.0, 40.0, 44.0)
	hud["trilho"] = at.call(g.right_pillar, g.RP_X, (g.RP_TOP + g.RP_BOT) * 0.5, 40.0, g.RP_BOT - g.RP_TOP)
	hud["SUBIR"] = at.call(g.right_pillar, g.RP_X, g.RP_BOT + g.RP_R + 32.0, 72.0, 36.0)
	var corner: Vector2 = g.board.get_global_transform_with_canvas() * Vector2.ZERO
	var tops: Array = []
	for c in Board.COLS:
		var r: int = 0
		while r < Board.ROWS and (g.board.grid[r][c] == null or g.board.grid[r][c].is_empty()):
			r += 1
		tops.append(corner.y + r * 80.0 - g.board.rise_offset)
	var tris := {}
	for n in walls:
		for mi in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
			var side := "esquerdo" if (mi.global_transform * mi.get_aabb()).get_center().x < 3.0 else "direito"
			for k in mi.mesh.get_surface_count():
				var arr: Array = mi.mesh.surface_get_arrays(k)
				tris[side] = int(tris.get(side, 0)) + (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
	_put(out.path_join(id + ".json"), JSON.stringify({"size": [size.x, size.y], "hud": hud, "board": [corner.x, corner.y], "tops": tops, "tris": tris, "fx": fx.size(), "hour": g.hour,
		"styles": g.PILLAR_STYLES, "sold": Save.PILLAR_IDS, "plates": g.wall_carving.LOOKS.keys(),
		"named": g.PILLAR_STYLES.filter(func(st): return tr("SET_PILLAR_" + st.to_upper()) != "SET_PILLAR_" + st.to_upper())}))
	return "%d nós de efeito" % fx.size()


func c_strip(a: Array) -> String:
	if DisplayServer.get_name() == "headless":
		return fail("sem janela não há foto (tire o --headless)")
	var n := clampi(int(a[1]) if a.size() > 1 else 8, 2, 40)
	var dt := float(a[2]) if a.size() > 2 else 0.1
	var pics: Array = []
	for i in n:
		var im: Image = await picture()
		im.convert(Image.FORMAT_RGB8)
		im.resize(im.get_width() / 3, im.get_height() / 3, Image.INTERPOLATE_BILINEAR)
		pics.append(im)
		if i < n - 1:
			await c_wait([str(dt)])
	var w: int = pics[0].get_width()
	var h: int = pics[0].get_height()
	var cols := mini(n, 8)
	var sheet := Image.create(cols * w, ceili(float(n) / cols) * h, false, Image.FORMAT_RGB8)
	for i in n:
		sheet.blit_rect(pics[i], Rect2i(0, 0, w, h), Vector2i(i % cols * w, i / cols * h))
	last_shot = out.path_join((a[0] if not a.is_empty() else "strip").validate_filename() + ".png")
	sheet.save_png(last_shot)
	return last_shot


func c_info(a: Array) -> String:
	watch.show_info = _on(a, not watch.show_info)
	return ""


func c_grid(a: Array) -> String:
	watch.show_grid = _on(a, not watch.show_grid)
	return ""


func c_guide(a: Array) -> String:
	if not _in_run():
		return ""
	var there: Node = game.get_node_or_null("SobekGuide")
	if _on(a, there == null) == (there != null):
		return ""
	if there != null:
		there.free()
		return ""
	var g = load("res://tools/debug/sobek_guide.gd").new()
	g.name = "SobekGuide"
	g.setup(game)
	return ""


func c_help(a: Array) -> String:
	var said: Array = []
	var group := ""
	for k in HELP:
		if not a.is_empty() and k != a[0]:
			continue
		if HELP[k][0] != group:
			group = HELP[k][0]
			said.append("\n" + group)
		said.append("  %-30s %s" % ["%s %s" % [k, HELP[k][1]], HELP[k][2]])
	return "\n".join(said)


func c_quit(_a: Array) -> String:
	quit()
	return ""


# =====================================================================================================
# Watchers (the work is in watch.gd)
# =====================================================================================================

func c_perf(a: Array) -> String:
	return await watch.perf(float(a[0]) if not a.is_empty() else 5.0)


## Runs the frames itself, with a clock around each script. What the engine does by its own (drawing, particles) is not here: see perf.
func c_cost(a: Array) -> String:
	if not _in_run():
		return ""
	var was := frozen
	c_freeze(["on"])
	var spent := {}
	var n := maxi(30, roundi((float(a[0]) if not a.is_empty() else 3.0) * 60.0))
	for i in n:
		if game == null:
			break
		_timed(game, spent)
		await get_tree().process_frame
	if not was:
		c_freeze(["off"])
	var names := spent.keys()
	names.sort_custom(func(x, y): return spent[x][0] > spent[y][0])
	var sum := 0.0
	for k in names:
		sum += spent[k][0]
	return "%.2f ms por quadro\n" % (sum / 1000.0 / n) + "\n".join(names.slice(0, 12).map(func(k): return "   %7.3f ms  %3.0f%%  %s (%.1f por quadro)" % [spent[k][0] / 1000.0 / n,
		100.0 * spent[k][0] / maxf(1.0, sum), k, float(spent[k][1]) / n]))


func _timed(n: Node, spent: Dictionary) -> void:
	if n.get_script() != null and n.is_processing() and n.has_method("_process"):
		var t := Time.get_ticks_usec()
		n._process(STEP)
		t = Time.get_ticks_usec() - t
		var k: String = n.get_script().resource_path.trim_prefix("res://")
		k = k if k != "" else "(classe dentro de outro script) " + n.get_parent().name
		var one: Array = spent.get(k, [0, 0])
		spent[k] = [one[0] + t, one[1] + 1]
	if is_instance_valid(n):
		for ch in n.get_children():
			_timed(ch, spent)


func c_leaks(a: Array) -> String:
	if a.size() < 2:
		return fail("leaks 5 run ra / go title")
	var cmds := " ".join(a.slice(1)).replace(" / ", ";")
	await run(cmds)            # the first time fills the caches
	busy = true
	await frames(10)
	var from: Dictionary = watch.counts()
	var n := maxi(1, int(a[0]))
	for i in n:
		await run(cmds)
		busy = true
	await frames(10)
	var to: Dictionary = watch.counts()
	var grew: Array = []
	for k in to:
		grew.append("%s %+.1f por vez (%d)" % [k, float(to[k] - from[k]) / n, to[k]])
	return ", ".join(grew)


func c_sounds(a: Array) -> String:
	if not a.is_empty() and a[0] == "list":
		return "\n" + "\n".join(watch.sounds)
	watch.listen(_on(a, true))
	return ""


func c_problems(_a: Array) -> String:
	return "nenhum" if watch.problems.is_empty() else "\n" + "\n".join(watch.problems.map(func(p): return "   %s: %s%s" % [p.kind, p.text, "  [%s]" % p.snap if p.snap != "" else ""]))


func c_watch(a: Array) -> String:
	watch.on = _on(a, not watch.on)
	return ""


func c_bot(a: Array) -> String:
	bot = (float(a[1]) if a.size() > 1 else 0.35) if _on(a, bot <= 0.0) else 0.0
	return ""


func c_hot(a: Array) -> String:
	_hot.clear()
	if _on(a, true):
		_changed()
	return ""


func c_reload(_a: Array) -> String:
	return ", ".join(_reload(_live_files()))


func _live_files() -> Array:
	var files: Array = ["res://locale/strings.csv"]
	for dir in ["res://scripts", "res://prototypes", "res://tools/debug"]:
		_shaders(dir, files)
	return files


func _shaders(dir: String, files: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["gdshader", "gdshaderinc"]:
			files.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_shaders(dir.path_join(d), files)


## Files saved since the last look (the first look only takes note of them).
func _changed() -> Array:
	var first := _hot.is_empty()
	var new: Array = []
	for f in _live_files():
		var t := FileAccess.get_modified_time(f)
		if not first and _hot.get(f, 0) != t:
			new.append(f)
		_hot[f] = t
	return new


## The new text goes into the shader the materials already use, so the change is on screen in the next frame.
func _reload(files: Array) -> Array:
	var done: Array = []
	for f: String in files:
		if f.ends_with(".csv"):
			for loc in Locale._translations.values():
				TranslationServer.remove_translation(loc)
			Locale._translations.clear()
			Locale._keys.clear()
			Locale._load_csv()
			Locale.changed.emit(Locale.current)
			done.append(f.get_file())
		elif ResourceLoader.has_cached(f):
			var text := FileAccess.get_file_as_string(f)
			var res = load(f)
			if res.code != text:
				res.code = text
				done.append(f.get_file())
	return done


func _process(delta: float) -> void:
	var real := delta / maxf(0.05, Engine.time_scale)
	if game != null:
		if immortal:
			game.board.grace = 0.0
		if no_curses and game.boss != null:
			if not clock_runs:
				game.boss_curse_t = BossFight.CURSE_EVERY
			elif game.boss_curse_t < 0.05:           # the frame before the boss would draw one himself
				game.boss_curse_t = BossFight.CURSE_EVERY
				if next_curse.size() >= 3 and next_curse[0] == "drumbeat":
					c_wardrum(next_curse.slice(1))
				elif not next_curse.is_empty():
					game.boss.cast(next_curse[0])
				next_curse = []
		if no_hint:
			game.last_move = game.time - game.stall_time
		if no_stops and not game.choosing_upgrade:
			game.spells.next_upgrade_score = 1 << 40
			game.relic_offers_pending = 0
			game.shop_pending = false
			game.upgrade_due = false
		if game.process_mode == Node.PROCESS_MODE_DISABLED and not frozen and speed < 1.0:
			advance(delta * speed)
		elif speed > 1.0 and not frozen:
			var more := delta * (speed - 1.0)
			while more > 0.0001 and game != null:
				advance(minf(more, delta))
				more -= delta
		if bot > 0.0 and not frozen:
			_bot_t -= real * speed
			if _bot_t <= 0.0:
				_bot_t = bot
				play_one()
	if not _hot.is_empty():
		_hot_t -= real
		if _hot_t <= 0.0:
			_hot_t = 0.5
			var new := _reload(_changed())
			if not new.is_empty():
				say("recarregado: " + ", ".join(new))
	if box != "" and not busy:
		_read_box()


func say(text: String) -> void:
	print(text)
	if panel != null:
		panel.log_line(text)


## One move of the player that plays alone: a match when there is one, a card when a choice is open, or a row from below.
func play_one() -> void:
	var g = game
	if g == null or g.game_over or g.paused or g.intro_active or g.counting:
		return
	if g.shop.visiting():
		g.shop.visit_ui.request_exit()
		return
	var layer = g.upgrade_layer if g.upgrade_layer != null else g.relic_layer
	if layer != null:
		if layer.can_pick():
			layer.choose(_dice.randi_range(0, layer.cards.size() - 1))
		return
	if not g.board.running or g.board.move_pending() or g.spells.aiming_spell != "":
		return
	var mv: Array = g.board.find_player_move()
	if not mv.is_empty():
		_move(mv)
	elif g.board.column_top(0) > 5 or not g.board.row_occupied(6):
		g.board.raise_now()
	else:
		g.board.try_swap(_dice.randi_range(5, Board.ROWS - 1), _dice.randi_range(0, Board.COLS - 2))


## Touches anywhere, on any screen. It never touches what would leave the game: links and "quit".
func c_monkey(a: Array) -> String:
	var secs := float(a[0]) if not a.is_empty() else 20.0
	_dice.seed = int(a[1]) if a.size() > 1 else randi()
	var before: int = watch.problems.size()
	var from := Engine.get_process_frames()
	var taps := 0
	var t := 0.0
	while t < secs:
		var f := Engine.get_process_frames()
		var screen := get_viewport().get_visible_rect().size
		var spots := controls().filter(func(c): return not c is Label and not c is RichTextLabel)
		var at := Vector2(_dice.randf() * screen.x, _dice.randf() * screen.y)
		if not spots.is_empty() and _dice.randf() < 0.6:
			at = _centre(spots[_dice.randi_range(0, spots.size() - 1)])
		if _dice.randf() < 0.05:
			await c_back([])
		elif not _leaves(at):
			taps += 1
			if _dice.randf() < 0.3:
				var to := at + Vector2.from_angle(_dice.randf() * TAU) * _dice.randf_range(40.0, 300.0)
				await finger(range(7).map(func(i): return at.lerp(to, i / 6.0)))
			else:
				await finger([at])
		await frames(_dice.randi_range(1, 20))
		t += float(Engine.get_process_frames() - f) * STEP
	return "%d toques em %d quadros, %d problemas (semente %d)" % [taps, Engine.get_process_frames() - from, watch.problems.size() - before, _dice.seed]


## True when the control under the finger would open a web page or close the game.
func _leaves(at: Vector2) -> bool:
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	get_viewport().push_input(mv, true)
	var c: Node = get_viewport().gui_get_hovered_control()
	var over := c
	while over != null:
		var path: String = over.get_script().resource_path if over.get_script() != null else ""
		if "curiosity_overlay" in path or "credits" in path:
			return c is BaseButton
		over = over.get_parent()
	if c is Control and text_of(c) != "":
		return LINKS.any(func(k): return StoneUi.sentence(tr(k)) == text_of(c) or tr(k) == text_of(c))
	return menu != null and "credits" in menu.stack


## Runs made of random states, played by the bot. Every one starts from its own number, printed with whatever goes wrong.
func c_fuzz(a: Array) -> String:
	var secs := float(a[0]) if not a.is_empty() else 60.0
	var seed_ := int(a[1]) if a.size() > 1 else randi() % 100000
	var before: int = watch.problems.size()
	var t := 0.0
	var runs := 0
	while t < secs:
		var id := seed_ + runs
		runs += 1
		seed(id)
		_dice.seed = id
		var god_: String = ["ra", "anubis"][_dice.randi_range(0, 1)]
		watch.tag = "fuzz %d" % id
		if _dice.randf() < 0.15:
			await c_boss([god_])
		elif _dice.randf() < 0.15:
			var all := Journey.stages()
			await c_stage([all[_dice.randi_range(0, all.size() - 1)].id, god_])
		else:
			await c_run([god_, str(_dice.randi_range(1, 16))])
		if _dice.randf() < 0.3:
			var pair := [Modifiers.IDS[_dice.randi_range(0, Modifiers.IDS.size() - 1)], Modifiers.IDS[_dice.randi_range(0, Modifiers.IDS.size() - 1)]]
			if pair[0] != pair[1] and Modifiers.can_join(pair, game.boss != null):
				c_mods([",".join(pair.map(str))])
		for i in _dice.randi_range(0, 4):
			c_relic([_relic_ids()[_dice.randi_range(0, _relic_ids().size() - 1)]])
		bot = 0.3
		var left := minf(secs - t, 40.0)
		while left > 0.0 and game != null and not game.game_over:
			var dt := _dice.randf_range(0.2, 2.5)
			await c_wait([str(dt)])
			left -= dt
			t += dt
			await _shake_run()
		t += 0.5
		bot = 0.0
		if game != null and game.paused:
			game._toggle_pause()
	watch.tag = ""
	return "%d partidas, %d problemas (sementes %d a %d)" % [runs, watch.problems.size() - before, seed_, seed_ + runs - 1]


## Something a player, a wave or the phone could do now.
func _shake_run() -> void:
	var g = game
	if g == null or g.game_over:
		return
	match _dice.randi_range(0, 9):
		0, 1:
			c_wave([WAVES.keys()[_dice.randi_range(0, WAVES.size() - 1)], str(_dice.randi_range(1, 4))])
		2, 3:
			if not g.paused and not g.choosing_upgrade and not g.seal_blocking() and g.spells.aiming_spell == "" and g.spells.ankh_phase == "":
				await c_cast([g.spells.order[_dice.randi_range(0, 3)], str(_dice.randi_range(0, 5))])
		4:
			if not g.choosing_upgrade and not g.paused:
				g._toggle_pause()
				await c_wait(["0.4"])
				if game != null and game.paused:
					game._toggle_pause()
		5:
			if g.stage.is_empty():
				c_near([])
		6:
			if not g._in_choice() and g.spells.ankh_phase == "" and not g.counting:
				var kept: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
				await restore(kept)
				bot = 0.3
		7:
			g.spells.ankh_pick_choice(0)
			g.spells.ankh_place(g.board, Vector2i(_dice.randi_range(0, 5), Board.ROWS - 1))
		8:
			g.board.raise_now()
	_err = ""


# =====================================================================================================
# A session that stays open: commands come as files, answers go out as files
# =====================================================================================================

func _read_box() -> void:
	var files := Array(DirAccess.get_files_at(box)).filter(func(f): return f.ends_with(".cmd"))
	if files.is_empty():
		return
	files.sort()
	var path: String = box.path_join(files[0])
	var text := FileAccess.get_file_as_string(path)
	DirAccess.remove_absolute(path)
	var was := failed
	var seen: int = watch.problems.size()
	var said := await run(text)
	for p in watch.problems.slice(seen):
		said += "\nPROBLEMA %s: %s" % [p.kind, p.text]
	_put(path.trim_suffix(".cmd") + ".ans", "%d\n%s" % [failed - was, said])


## A material with this shader, for trying one on any node: get board.set("material", kit.new_mat("res://..."))
func new_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m
