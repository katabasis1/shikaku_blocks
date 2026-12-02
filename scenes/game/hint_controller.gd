class_name HintController
extends Node
## Подсказка: FREE_PER_LEVEL бесплатно на уровень, дальше — за rewarded-рекламу
## (только в Яндекс Играх). Ставит блок на место из решения от текущей расстановки. Тупика на поле не бывает
## (20.1a: ошибочный блок сам возвращается в лоток), поэтому и откатывать нечего; ошибочный блок, который ещё
## трескается, подсказка сначала возвращает (Game.flush_mistake).
##
## 20.3: две ступени. Первое нажатие на поле — бесплатное «посмотри сюда» (look): гнездо числа, с которого начать
## (look_target: число с единственным местом — вынужденный ход решателя; нет такого — с наименьшим числом мест),
## подсвечено как магнит и подпрыгивает (Board.look_at, Cell.look), над полем — подпись; звезду не забирает, рекламы не
## просит. Второе нажатие на том же поле — блок этого числа на место (give: бесплатные, дальше реклама, минус звезда).
## Поле изменилось (лёг блок) — снова с первой ступени. Флаг hint_step1_free = 0 — сразу блок, как до 20.3.

## Бесплатных подсказок на уровень по умолчанию. YSDK может заменить число remote flag-ом.
const FREE_PER_LEVEL := 1
## Подпись ступени 1 держится столько секунд.
const LOOK_TOAST := 2.4

## Сколько подсказок взято на этом уровне (каждая — минус звезда, не ниже 1: Hearts.stars).
var used: int = 0
## Ждём ответа рекламы за подсказку.
var ad_pending: bool = false
## Текущая подсказка дана за рекламу (give(true)) — для цели hint в Метрике.
var _paid: bool = false
## Сколько раз на уровне показана ступень 1 «посмотри сюда» (20.3; звёзд не забирает).
var looks: int = 0
## Ступень 1 показана на поле с этим числом ходов (Game.moves.size()); -1 — не показана.
var _look_moves: int = -1
## Клетка числа ступени 1: ступень 2 на том же поле ставит его блок.
var _look_cell := Board.NO_LOOK

var _game: Game


func setup(game: Game) -> void:
	_game = game


## Новый уровень.
func reset() -> void:
	used = 0
	ad_pending = false
	looks = 0
	_look_moves = -1
	_look_cell = Board.NO_LOOK


## Сколько бесплатных подсказок осталось на уровне (счётчик на кнопке, 13.2b).
func free_left() -> int:
	return maxi(0, YSDK.free_hints_per_level() - used)


## Следующая подсказка — только после рекламы (значок на кнопке). Ступень 1 (20.3) — без рекламы.
func needs_ad() -> bool:
	return YSDK.is_rewarded_available() and used >= YSDK.free_hints_per_level() and not next_is_look()


## Следующее нажатие — ступень 1 «посмотри сюда» (20.3): флаг hint_step1_free и на этом поле её ещё не было.
func next_is_look() -> bool:
	return YSDK.hint_step1_free() and _look_moves != _game.moves.size()


## Нажатие «Подсказки» сейчас сработает: уровень идёт и сердца не кончились (Game.can_play), не пауза, блок не
## в руке, реклама не ждёт ответа. Эффекты ввод не держат (14.8c).
func can_request() -> bool:
	var g := _game
	return g.can_play() and not (g.paused or g.drag.is_busy() or ad_pending)


## Кнопка подсказки или клавиша H.
func request() -> void:
	if not can_request():
		return
	var g := _game
	if next_is_look() and look():
		return
	if needs_ad():
		ad_pending = true
		YSDK.show_rewarded(_on_ad_finished.bind(g.session))
		return
	give()


## Ступень 1 (20.3): подсветить число, с которого начать (look_target), и подписать: одно место — «У этого числа
## только одно место», иначе — «Начни с этого числа». Ошибочный блок сначала возвращается в гнездо. Показать нечего
## (решатель не дошёл до кандидатов) — false, на этом поле ступени 1 больше нет: request сразу даёт блок.
func look() -> bool:
	var g := _game
	if g.drag.is_busy():
		return false
	g.flush_mistake()  # ошибочный блок ещё на поле — сначала в гнездо
	if not g.can_play():
		return false
	_look_moves = g.moves.size()
	var s := g.solve(g.placed_rects(), g.remaining_pieces())
	var p := look_target(s)
	if p == Board.NO_LOOK or not g.board.look_at(p):
		_look_cell = Board.NO_LOOK
		return false
	_look_cell = p
	looks += 1
	var forced := int(s.places.get(p, 0)) == 1
	g.toast.show_text(tr("У этого числа только одно место") if forced else tr("Начни с этого числа"), LOOK_TOAST)
	Audio.play(Audio.HINT, 0.0)
	Analytics.run_hint_look()
	GameState.hint_used.emit(g.level)  # кнопку нашли — обучение больше не зовёт к ней
	g.update_hud()
	return true


## Число ступени 1 (20.3): из непокрытых — с наименьшим числом мест (ShikakuSolver.places), но хотя бы с одним; при
## равенстве — первое по порядку чисел уровня. Одно место — вынужденный ход: так число встаёт в любом решении.
## Чисел с местом нет — Board.NO_LOOK.
static func look_target(s: ShikakuSolver) -> Vector2i:
	var best := Board.NO_LOOK
	var best_n := 0
	for p: Vector2i in s.places:
		var n := int(s.places[p])
		if n >= 1 and (best == Board.NO_LOOK or n < best_n):
			best = p
			best_n = n
	return best


## Подсказка без проверки рекламы: поставить верный блок. paid — после рекламы за награду
## (Метрика, 16.1: цель hint — "ad" или "free").
func give(paid := false) -> void:
	var g := _game
	if g.drag.is_busy():
		return
	g.flush_mistake()  # ошибочный блок ещё на поле — сначала в гнездо
	if not g.can_play():
		return
	_paid = paid
	var s := g.solve(g.placed_rects(), g.remaining_pieces())
	if s.status == ShikakuSolver.SOLVED:
		# 20.3: после «посмотри сюда» на том же поле — блок того самого числа.
		var own: Array[Rect2i] = []
		if _look_moves == g.moves.size():
			for r: Rect2i in s.solution:
				if r.has_point(_look_cell):
					own.append(r)
		if (not own.is_empty() and _place(own)) or _place(s.solution):
			return
	# Решатель не уложился в лимит (на уровнях игры такого не бывает) — эталонное решение.
	if _place(g.level_data.solution):
		return
	Audio.play(Audio.MISS)  # ставить нечего (поле разошлось с эталоном, а решатель не успел)
	Fx.hop(g.hint_button)


func _on_ad_finished(rewarded: bool, session: int) -> void:
	if session != _game.session:
		return  # уровень уже перезапущен или сменился
	ad_pending = false
	if _game.finished:
		return
	if rewarded:
		give(true)
	else:
		_game.toast.show_text(tr("Подсказка откроется после просмотра рекламы"), 2.0)


## Ставит блок из лотка на его место в решении rects. false — подходящего нет.
## 14.6g (PLAN 4.4), переделано 12.10: блок сразу взлетает из гнезда и летит на место за hint_float_time (0,3 с).
## Искра (HintSpark) летит вместе с ним — по прямой из середины блока в середину места, тем же ходом, под блоком:
## видно только её золотой след, — и вспыхивает в миг касания. Было: искра от кнопки 0,42 с, блок ждал её и только
## потом вплывал 0,36 с — долго. Ход засчитан сразу — ввод не ждёт. «Меньше движения» и «без эффектов» — без искры.
func _place(rects: Array) -> bool:
	var g := _game
	var m := g.tray.find_move(rects, g.board)
	if m.is_empty():
		return false
	var i: int = m.slot
	var r: Rect2i = m.rect
	var b: Block = g.tray.blocks[i]
	_use()
	Audio.play(Audio.HINT, 0.0)  # перелив (15.1) — пока блок летит, «искры» звука — в миг касания (hint_float_time)
	if r.size != b.cells:
		b.rotate_cells()
	# Середина блока в гнезде (уже повёрнутого) — отсюда вместе с ним летит искра.
	var from := b.get_global_transform() * (Vector2(b.cells) * Block.CELL * 0.5)
	var ft := Block.cfg().hint_float_time
	g.commit_place(b, i, r, ft)
	if ft > 0.0 and not GameState.reduce_motion:
		HintSpark.fly(g.fx_layer, from, g.board.cell_center_global(r), ft, 0.0, g.juice, g.board.holds.bind(b, r))
	return true


func _use() -> void:
	used += 1
	Analytics.run_hint(_paid)
	GameState.hint_used.emit(_game.level)
