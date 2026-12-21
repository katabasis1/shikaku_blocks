extends Node
## Аналитика (этап 16.1): цели Яндекс Метрики.
##
## Счётчик и его номер — в оболочке экспорта web/shell.html (METRIKA_ID; там же цели загрузки load_done и
## load_error), отсюда игра шлёт свои цели через window.ShikakuMetrika.goal. Вне веба, без оболочки или с
## METRIKA_ID = 0 цели только пишутся в журнал journal (selftest, отладка) — игра от Метрики не зависит.
##
## Параметры вложены по имени цели и уровню: {"level_win": {"L0012": {"stars": 3, …}}}. В Метрике (отчёт
## «Параметры визитов») это дерево level_win → L0012 → stars → 3: воронка по уровням без отдельной цели на каждый
## уровень (у счётчика их не больше 200). Время — интервалами (span), а не секундами: иначе в отчёте тысячи строк.
## Список целей для создания в Метрике и отчёты для этапа 17 — README, раздел «Аналитика».
##
## Попытка — от начала уровня до итога: level_win (победа), level_exit (ушёл в меню, на карту, закрыл сцену) или
## level_restart («Заново» посреди уровня; «Заново» из окна победы — уже не попытка), level_skip (пропустил уровень
## за рекламу в окне «Сердца закончились», 21.3; ещё outs — сколько раз за сессию кончились сердца). Внутри попытки: first_move
## (первый свой ход, через сколько секунд), dead_end — раз за попытку (сколько всего ошибок — в итоге), hint —
## каждая (бесплатная или за рекламу). Сердца (20.1e): heart_lost — каждое сгоревшее (сколько осталось),
## hearts_out — сердца кончились (сколько блоков на поле), revive — каждое нажатие «Продолжить» в окне «Сердца
## закончились» (чем кончилось); в итогах попытки на уровне с сердцами — hearts «осталось/всего». Отмены у игрока
## нет (20.1a) — цели undo больше нет. Ежедневная задача — цели daily_start / daily_win / daily_exit /
## daily_restart, ключ "day" вместо номера уровня. «Лаборатория» (отладка) не считается. «Заморозка» серии задачи дня
## (21.4) — цель streak_freeze: окно «Серия под угрозой» показано и чем кончилось (STREAK_FREEZE_RESULTS), значение —
## длина спасаемой серии. Стики-баннер на компьютере (21.8, флаг sticky_banner) — цель sticky_banner раз за сессию:
## показал ли его Яндекс (YSDK.banner_result_of).
##
## Версия и ошибки (21.9): номер версии — application/config/version в project.godot (version(); он же — первый раздел
## CHANGELOG.md, сверяет check_gd.py), уходит в game_ready и в цели error. Ошибки у игроков ловит ErrorLogger
## (Logger Godot 4.5+, OS.add_logger в _init — Analytics первая в автозагрузке, чтобы видеть и ошибки при загрузке
## GameState): ошибки движка, скриптов и шейдеров, предупреждения — нет. Logger зовут из любого потока, поэтому он
## только копит ошибки под мьютексом, а цели шлёт главный поток (flush_errors). Цель error — {"error": {версия:
## {вид: "файл:строка текст"}}}, в отчёте «error → 1.0.0 → script → где и что»; одинаковые — один раз, всего не
## больше ERROR_LIMIT за запуск. Ошибки JS страницы шлёт оболочка web/shell.html той же целью (вид js) и с тем же
## лимитом — общим для игры и страницы (ShikakuMetrika.goal пропускает лишние error).
##
## Флаги и эксперименты (21.2): game_ready уносит флаги Remote Config, которыми живёт этот запуск (YSDK.flag_values),
## и откуда они (YSDK.flags_from): {"game_ready": {"boot", "version", "flags": {"from": "sdk", "hearts": "0", …}}}.
## Параметры визита — на весь визит, поэтому любой отчёт делится на группы эксперимента сегментом «game_ready →
## flags → hearts → 0». Флаги приходят после init SDK, а меню бывает на экране раньше — game_ready ждёт их
## (сигнал YSDK.flags_settled), но не дольше READY_FLAGS_WAIT_SEC: потом уходит с from = "wait" (группа неизвестна).

## Границы интервалов секунд (span): "0-3", "3-5", …, "120-300", "300+". Те же — в web/shell.html (SPAN_EDGES),
## сверяет tools/check_shell.py.
const SPAN_EDGES: Array[int] = [3, 5, 10, 20, 30, 60, 120, 300]
## game_ready ждёт флаги Remote Config не дольше стольких секунд (21.2), потом уходит с flags.from = "wait".
const READY_FLAGS_WAIT_SEC := 5.0
## Сколько последних целей помнит журнал.
const JOURNAL_SIZE := 200
## Ключ ежедневной задачи вместо номера уровня.
const DAILY_KEY := "day"
## Итоги нажатия «Продолжить» в окне «Сердца закончились» (цель revive, 20.1e): rewarded — досмотрел рекламу,
## сердце дано; free — сердце дано бесплатно (рекламы нет или она не показалась, флаг revive_free_on_fail);
## closed — закрыл рекламу раньше награды; not_shown — реклама не показалась, а бесплатное уже брали.
const REVIVE_RESULTS: Array[String] = ["rewarded", "free", "closed", "not_shown"]
## Итоги окна «Серия под угрозой» (цель streak_freeze, 21.4): offer — окно показано; rewarded — досмотрел рекламу,
## серия спасена; closed — закрыл рекламу раньше награды; not_shown — реклама не показалась; declined — «Начать новую
## серию» (задача дня без спасения). «Не сейчас» — без цели: предложение остаётся.
const STREAK_FREEZE_RESULTS: Array[String] = ["offer", "rewarded", "closed", "not_shown", "declined"]
## Цель error (21.9): не больше ERROR_LIMIT за запуск (то же число — ERROR_LIMIT в web/shell.html, сверяет
## check_shell.py), текст «место текст» — не длиннее ERROR_TEXT_MAX.
const ERROR_LIMIT := 5
const ERROR_TEXT_MAX := 140
## Имена навыков обучения (биты Tutorial) в цели tutorial_step.
const SKILL_NAMES := {
	Tutorial.DRAG: "drag", Tutorial.ROTATE: "rotate", Tutorial.ONE_NUMBER: "one_number", Tutorial.SOLO: "solo",
	Tutorial.UNDO: "undo", Tutorial.HINT: "hint", Tutorial.HEARTS: "hearts",
}

## Последние цели: {"goal": имя, "params": параметры} — старые в начале.
var journal: Array[Dictionary] = []
## Сколько целей ушло в Метрику за запуск.
var sent: int = 0
## Ключ открытой попытки ("L0012" или DAILY_KEY); "" — попытки нет.
var run_key: String = ""
## Открытая попытка — ежедневная задача.
var run_daily: bool = false
## Сколько целей error ушло за запуск (не больше ERROR_LIMIT).
var errors_sent: int = 0

var _js = null  # JavaScriptObject window.ShikakuMetrika (только в вебе); без типа — как YSDK._bridge
var _ready_sent: bool = false
## game_ready ждёт флаги (21.2): boot посчитан в момент загрузки, цель уйдёт, когда флаги известны или по таймеру.
var _ready_waiting: bool = false
var _ready_boot: String = ""
var _ready_timer: SceneTreeTimer = null  # таймер ожидания флагов; цель ушла раньше — отключаем, чтобы не сработал зря
var _run_start_ms: int = 0
var _first_move: bool = false
var _dead_ends: int = 0
var _hints: int = 0
var _logger: ErrorLogger = null
var _error_keys: Dictionary = {}


func _init() -> void:
	# Как можно раньше: ошибки при загрузке следующих автозагрузок (GameState, сохранение) тоже в Метрику.
	_logger = ErrorLogger.new(self)
	OS.add_logger(_logger)


func _ready() -> void:
	if OS.has_feature("web") and Engine.has_singleton(&"JavaScriptBridge"):
		_js = Engine.get_singleton(&"JavaScriptBridge").get_interface("ShikakuMetrika")
	if _js != null:
		_js.setVersion(version())  # ошибки JS страницы — под той же версией


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _logger != null:
		OS.remove_logger(_logger)


## Цели уходят в Метрику: веб, оболочка web/shell.html и номер счётчика в ней.
func is_enabled() -> bool:
	return _js != null and int(_js.id) > 0


## Цель goal_id с параметрами params: в журнал и, если счётчик есть, в Метрику.
func goal(goal_id: String, params: Dictionary = {}) -> void:
	journal.append({"goal": goal_id, "params": params})
	if journal.size() > JOURNAL_SIZE:
		journal.pop_front()
	if is_enabled():
		_js.goal(goal_id, JSON.stringify(params) if not params.is_empty() else "")
		sent += 1


## Последняя цель goal_id из журнала ({} — не было).
func last(goal_id: String) -> Dictionary:
	for i in range(journal.size() - 1, -1, -1):
		if journal[i]["goal"] == goal_id:
			return journal[i]
	return {}


## Сколько раз в журнале цель goal_id.
func count(goal_id: String) -> int:
	var n := 0
	for e in journal:
		if e["goal"] == goal_id:
			n += 1
	return n


## Интервал секунд sec: "0-3", "3-5", …, "300+".
static func span(sec: float) -> String:
	var lo := 0
	for edge in SPAN_EDGES:
		if sec < edge:
			return "%d-%d" % [lo, edge]
		lo = edge
	return "%d+" % lo


## Ключ уровня n в параметрах: "L0012" (нули — чтобы в отчёте уровни шли по порядку).
static func level_key(n: int) -> String:
	return "L%04d" % n


## Номер версии игры (21.9): application/config/version в project.godot — единственное место (первый раздел
## CHANGELOG.md — тот же, сверяет check_gd.py). Виден в окне настроек, уходит в game_ready и error.
static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## Игра загрузилась (меню на экране или, в первый запуск нового игрока, уровень — 20.6; YSDK.loading_ready): цель
## game_ready один раз за запуск, boot — сколько секунд от старта движка (от открытия страницы — load_done из
## оболочки), version — номер версии (21.9: в Метрике видно, сколько игроков уже на новой), flags — флаги запуска
## (21.2, ready_params). Флагов ещё нет (SDK грузится) — цель ждёт их не дольше READY_FLAGS_WAIT_SEC; boot — всё равно
## на момент загрузки.
func game_ready() -> void:
	if _ready_sent or _ready_waiting:
		return
	_ready_boot = span(Time.get_ticks_msec() / 1000.0)
	if not YSDK.flags_from.is_empty():
		_send_game_ready()
		return
	_ready_waiting = true
	YSDK.flags_settled.connect(_send_game_ready, CONNECT_ONE_SHOT)
	_ready_timer = get_tree().create_timer(READY_FLAGS_WAIT_SEC, true, false, true)
	_ready_timer.timeout.connect(_send_game_ready, CONNECT_ONE_SHOT)


## game_ready уходит (флаги известны или ждать хватит); второй раз — ничего.
func _send_game_ready() -> void:
	if _ready_sent:
		return
	_ready_sent = true
	_ready_waiting = false
	if YSDK.flags_settled.is_connected(_send_game_ready):
		YSDK.flags_settled.disconnect(_send_game_ready)
	if _ready_timer != null and _ready_timer.timeout.is_connected(_send_game_ready):
		_ready_timer.timeout.disconnect(_send_game_ready)
	_ready_timer = null
	goal("game_ready", {"game_ready": ready_params(_ready_boot, version(), YSDK.flags_from, YSDK.flag_values())})


## Параметры game_ready (21.2): boot, version и flags — значения флагов (строками, ключи — как YSDK.flag_defaults)
## и откуда они: from — YSDK.flags_from ("sdk", "error", "local"), пусто — "wait" (не дождались).
static func ready_params(boot: String, ver: String, from: String, values: Dictionary) -> Dictionary:
	var flags := values.duplicate()
	flags["from"] = from if not from.is_empty() else "wait"
	return {"boot": boot, "version": ver, "flags": flags}


# --- Ошибки (21.9) --------------------------------------------------------------

## Ошибка вида kind ("engine", "script", "shader") в месте where ("game.gd:120") с текстом text: цель error, если
## такой ещё не было (вид и текст error_text) и ERROR_LIMIT не исчерпан. true — цель ушла (в журнал и Метрику).
func report_error(kind: String, where: String, text: String) -> bool:
	if errors_sent >= ERROR_LIMIT:
		return false
	var msg := error_text(where, text)
	var key := kind + " " + msg
	if msg.is_empty() or _error_keys.has(key):
		return false
	_error_keys[key] = true
	errors_sent += 1
	var ver := version()
	goal("error", {"error": {ver if not ver.is_empty() else "?": {kind: msg}}})
	return true


## Текст в цели error: «место текст» одной строкой, пробелы схлопнуты, числа от 5 цифр (номера объектов, адреса —
## у одной и той же ошибки разные) — «#», не длиннее ERROR_TEXT_MAX (обрезанный — с «…»).
static func error_text(where: String, text: String) -> String:
	var s := (where.strip_edges() + " " + text.strip_edges()).strip_edges()
	s = RegEx.create_from_string("\\d{5,}").sub(s, "#", true)
	s = RegEx.create_from_string("\\s+").sub(s, " ", true)
	if s.length() > ERROR_TEXT_MAX:
		s = s.left(ERROR_TEXT_MAX - 1) + "…"
	return s


## Главный поток: ошибки, накопленные ErrorLogger, — в цели error (ErrorLogger зовёт через call_deferred).
func flush_errors() -> void:
	if _logger == null:
		return
	for e: Dictionary in _logger.take():
		report_error(e["kind"], e["where"], e["text"])


# --- Попытка уровня -----------------------------------------------------------

## Начало попытки: уровень n или ежедневная задача (daily). replay — уровень (или задача дня) уже пройден.
## Незакрытая прошлая попытка закрывается как выход.
func run_start(n: int, daily: bool, replay: bool) -> void:
	if not run_key.is_empty():
		run_end(&"exit", -1, -1)
	run_daily = daily
	run_key = DAILY_KEY if daily else level_key(n)
	_run_start_ms = Time.get_ticks_msec()
	_first_move = false
	_dead_ends = 0
	_hints = 0
	_run_goal("start", "replay" if replay else "new")


## Свой ход (перетаскиванием, не подсказкой): первый за попытку — first_move через сколько секунд.
func run_move() -> void:
	if run_key.is_empty() or _first_move:
		return
	_first_move = true
	goal("first_move", {"first_move": {run_key: span(_run_seconds())}})


## Ошибка — тупиковый ход (20.1a): dead_end — первая за попытку, число — в итоге (dead).
func run_dead_end() -> void:
	if run_key.is_empty():
		return
	_dead_ends += 1
	if _dead_ends == 1:
		goal("dead_end", {"dead_end": {run_key: 1}})


## Сгорело сердце (20.1e; только на уровне с сердцами): heart_lost — каждое, left — сколько осталось.
func run_heart_lost(left: int) -> void:
	if run_key.is_empty():
		return
	goal("heart_lost", {"heart_lost": {run_key: left}})


## Сердца кончились (20.1e): hearts_out — каждый раз (и после возрождения), placed из total блоков на поле.
func run_hearts_out(placed: int, total: int) -> void:
	if run_key.is_empty():
		return
	goal("hearts_out", {"hearts_out": {run_key: "%d/%d" % [placed, total]}})


## «Продолжить» в окне «Сердца закончились» (20.1e): revive — чем кончилось (REVIVE_RESULTS).
func run_revive(result: String) -> void:
	if run_key.is_empty():
		return
	goal("revive", {"revive": {run_key: result}})


## Подсказка (поставила блок или откатила тупик): каждая; paid — после рекламы за награду.
func run_hint(paid: bool) -> void:
	if run_key.is_empty():
		return
	_hints += 1
	goal("hint", {"hint": {run_key: "ad" if paid else "free"}})


## Победа: level_win (daily_win) — звёзды, время, подсказки, ошибки; extra — добавить (сердца — hearts, серия дня —
## streak; Game._analytics_extra).
func run_win(stars: int, extra: Dictionary = {}) -> void:
	if run_key.is_empty():
		return
	var info := {"stars": stars, "time": span(_run_seconds()), "hint": _hints, "dead": _dead_ends}
	info.merge(extra)
	_run_goal("win", info)
	run_key = ""


## Попытка закончилась без победы: reason — &"exit" (ушёл), &"restart" («Заново») или &"skip" (пропустил за рекламу,
## 21.3); placed из total блоков на поле (-1 — неизвестно); extra — добавить (сердца — hearts, пропуск — outs). Попытки
## нет — ничего.
func run_end(reason: StringName, placed: int, total: int, extra: Dictionary = {}) -> void:
	if run_key.is_empty():
		return
	var info := {"time": span(_run_seconds()), "hint": _hints, "dead": _dead_ends}
	if placed >= 0 and total > 0:
		info["placed"] = "%d/%d" % [placed, total]
	info.merge(extra)
	_run_goal(String(reason), info)
	run_key = ""


func _run_seconds() -> float:
	return (Time.get_ticks_msec() - _run_start_ms) / 1000.0


## Цель попытки: level_<what> или daily_<what> с параметрами {цель: {ключ попытки: value}}.
func _run_goal(what: String, value: Variant) -> void:
	var goal_id := ("daily_" if run_daily else "level_") + what
	goal(goal_id, {goal_id: {run_key: value}})


# --- Прочее -------------------------------------------------------------------

## Навык обучения skill (бит Tutorial) пройден впервые (GameState.learn): tutorial_step — навык и уровень
## (ключ открытой попытки; вне уровня — "menu").
func tutorial_step(skill: int) -> void:
	var skill_name: String = SKILL_NAMES.get(skill, str(skill))
	goal("tutorial_step", {"tutorial_step": {skill_name: run_key if not run_key.is_empty() else "menu"}})


## Итог рекламы (YSDK): kind — YSDK.AD_INTERSTITIAL / AD_REWARDED, result — "shown", "rewarded", "closed",
## "not_shown" (Яндекс не показал), "timeout" (не открылась за YSDK.AD_OPEN_TIMEOUT_MS).
func ad(kind: StringName, result: String) -> void:
	var goal_id := "ad_" + String(kind)
	goal(goal_id, {goal_id: result})


## «Заморозка» серии задачи дня (21.4): streak_freeze — result (STREAK_FREEZE_RESULTS) и длина спасаемой серии:
## {"streak_freeze": {"rewarded": 5}} — в отчёте streak_freeze → rewarded → 5.
func streak_freeze(result: String, streak: int) -> void:
	goal("streak_freeze", {"streak_freeze": {result: streak}})


## Стики-баннер на компьютере (21.8): итог просьбы показать — "shown" или причина (YSDK.banner_result_of:
## adv_is_not_connected, unknown, error). Раз за сессию: {"sticky_banner": "shown"}.
func sticky_banner(result: String) -> void:
	goal("sticky_banner", {"sticky_banner": result})


## Итог запроса отзыва (YSDK, feedback): "sent", "closed" или причина отказа Яндекса (no_auth, game_rated, …).
func review(result: String) -> void:
	goal("review", {"review": result})


## Ловец ошибок (21.9, Godot 4.5+). Методы Logger зовут из любого потока: здесь только очередь под мьютексом и один
## отложенный вызов flush_errors на пачку; цели шлёт главный поток. print и push_error отсюда нельзя (Godot их не
## пропустит — рекурсия).
class ErrorLogger extends Logger:
	## Вид ошибки в цели error по Logger.ErrorType; предупреждений здесь нет — их не шлём (ошибки JS страницы — "js").
	const KINDS := {ERROR_TYPE_ERROR: "engine", ERROR_TYPE_SCRIPT: "script", ERROR_TYPE_SHADER: "shader"}
	## Сколько ошибок держать до отложенного flush_errors (остальные этой пачки — мимо: целей всё равно не больше 5).
	const QUEUE_MAX := 32

	var _mutex := Mutex.new()
	var _queue: Array[Dictionary] = []
	var _scheduled: bool = false
	var _target: WeakRef

	func _init(target: Object) -> void:
		_target = weakref(target)

	func _log_message(_message: String, _error: bool) -> void:
		pass  # обычный вывод (print, printerr) — не ошибки

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		var kind: String = KINDS.get(error_type, "")
		if kind.is_empty():
			return  # предупреждение
		# Место: первый кадр скрипта, если стек есть (отладочная сборка или always_track_call_stacks), иначе — где
		# сообщил движок (у ошибок GDScript это и есть файл скрипта).
		var where: String = "%s:%d" % [file.get_file(), line] if not file.is_empty() else function
		for bt: ScriptBacktrace in script_backtraces:
			if bt != null and bt.get_frame_count() > 0:
				where = "%s:%d" % [bt.get_frame_file(0).get_file(), bt.get_frame_line(0)]
				break
		var text: String = rationale if not rationale.is_empty() else code
		_mutex.lock()
		if _queue.size() < QUEUE_MAX:
			_queue.append({"kind": kind, "where": where, "text": text})
		var schedule := not _scheduled
		_scheduled = true
		_mutex.unlock()
		if schedule:
			var target: Object = _target.get_ref()
			if target != null:
				target.call_deferred(&"flush_errors")

	## Забрать накопленные ошибки (главный поток); следующая ошибка снова позовёт flush_errors.
	func take() -> Array[Dictionary]:
		_mutex.lock()
		var out := _queue
		_queue = []
		_scheduled = false
		_mutex.unlock()
		return out
