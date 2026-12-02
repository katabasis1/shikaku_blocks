class_name Cell
extends Control
## Число на поле — «гнездо» (docs/STYLE.md, раздел 6). Вид рисует shaders/nest.gdshader в узле
## Badge/Nest, цифру — Badge/Number (cell.tscn). Ячейки под всеми клетками рисует шейдер поля
## (Board/Frame), поэтому Cell создаётся только на клетках с числом.
## 14.2: ореол магнита пульсирует (униформа pulse, JuiceConfig.pulse_freq; при «Меньше движения» — нет),
## на «щелчок» допустимого места гнездо подпрыгивает (hop).
## 14.6b: на появлении уровня число выпрыгивает снизу после своей ячейки (appear).
## 20.2: причина тупика — числу больше негде встать (alarm): красная трубка вокруг сжатого гнезда, П14.

## Режимы выделения числа во время перетаскивания блока (Board.emphasize_area).
const EMPHASIS_NONE := 0
## Число той же площади, что и блок в руке, — магнит: гнездо ×1,08 и выше на 4 px, ореол и белое кольцо.
const EMPHASIS_MATCH := 1
## Число другой площади: гнездо приглушается, чтобы не отвлекать.
const EMPHASIS_DIM := 2

## Приглушённое гнездо: 55 % (было 40 % — по срезу 13.1 число «3» почти не читалось; на эталоне A3B
## гнёзда не приглушены, 55 % — компромисс: фокус на магните остаётся, число читается).
const DIM_COLOR := Color(1, 1, 1, 0.55)
const MAGNET_SCALE := 1.08
## Подъём гнезда-магнита, логические px экрана.
const MAGNET_LIFT := 4.0
## Щелчок магнита (STYLE, раздел 12: отклик 0,08–0,12 с).
const MAGNET_TIME := 0.12
## Обводка цифры в гнезде (0,035 C) — в той же мере, что Block.DIGIT_OUTLINE (0,042 C).
const DIGIT_OUTLINE := 7
## Подскок гнезда-магнита на «щелчок» места (hop), логические px экрана — выше MAGNET_LIFT на столько.
const HOP_LIFT := 6.0
## Причина тупика (20.2): после подскока (alarm_pop) гнездо пружинит обратно за столько секунд.
const ALARM_SETTLE := 0.22
## Подсказка, ступень 1 (20.3, look): прыжок гнезда вдвое выше и дольше «щелчка» места (snap_hop, snap_time) ...
const LOOK_HOP_K := 2.0
## ... раз в столько секунд (после прыжка).
const LOOK_PERIOD := 1.2

@onready var badge: Control = $Badge
@onready var nest: ColorRect = $Badge/Nest
@onready var number_label: Label = $Badge/Number

var value: int = 0

var _emphasis: int = EMPHASIS_NONE
var _emphasis_tween: Tween
## Сила магнита в шейдере (0 — нет, 1 — ореол и кольцо).
var _ring: float = 0.0
## Локальных px поля в логическом px экрана (Board.set_px -> set_px).
var _px: float = 1.0
var _hop_tween: Tween
## Пульс ореола: время с начала магнита, частота (0 — не пульсирует), текущее значение 0…1.
var _pulse_t: float = 0.0
var _pulse_freq: float = 0.0
var _pulse: float = 0.0
## Появление (14.6b): твин, место числа на поле (Board ставит position до appear), подъём сейчас, px экрана.
var _appear_tween: Tween
var _home := Vector2.ZERO
var _rise: float = 0.0
## Причина тупика (20.2): сила подсветки 0…1 (униформа alarm), твины подсветки и подскока, пульс свечения —
## время, частота (0 — не пульсирует), значение 0…1 (униформа alarm_pulse).
var _alarm: float = 0.0
var _alarm_tween: Tween
var _alarm_pop_tween: Tween
var _alarm_t: float = 0.0
var _alarm_freq: float = 0.0
var _alarm_pulse: float = 0.0
var _look_tween: Tween
var _looking := false


func _ready() -> void:
	set_process(false)


## v > 0 — число, ShikakuSolver.ANY — «?» (механика 19.3: площадь не показана), 0 — пусто.
func set_value(v: int) -> void:
	value = v
	badge.visible = v > 0 or v == ShikakuSolver.ANY
	if not badge.visible:
		return
	var col := Palette.color_for(v)
	nest.color = col
	number_label.text = "?" if v == ShikakuSolver.ANY else str(v)
	number_label.add_theme_color_override("font_color", col)
	number_label.add_theme_color_override("font_outline_color", Palette.nest_digit_outline(v))
	number_label.add_theme_color_override("font_shadow_color", Palette.nest_digit_shadow(v))
	number_label.add_theme_constant_override("outline_size", DIGIT_OUTLINE)
	number_label.add_theme_constant_override("shadow_outline_size", DIGIT_OUTLINE)


## px = 1 / масштаб поля: кант, тень, ореол и кольцо гнезда заданы в логических px.
func set_px(px: float) -> void:
	_px = px
	if _rise != 0.0:
		_set_rise(_rise)
	var mat := nest.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("px", px)
	if _emphasis == EMPHASIS_MATCH and not (_emphasis_tween and _emphasis_tween.is_running()) and not is_hopping():
		badge.position.y = -MAGNET_LIFT * _px


func set_emphasis(mode: int) -> void:
	_stop_look()
	if mode == _emphasis:
		return
	_emphasis = mode
	if _emphasis_tween and _emphasis_tween.is_valid():
		_emphasis_tween.kill()
	if _hop_tween and _hop_tween.is_valid():
		_hop_tween.kill()
	var on := mode == EMPHASIS_MATCH
	_pulse_t = 0.0
	_pulse_freq = Juice.shared_config().pulse_freq if on and not GameState.reduce_motion else 0.0
	_update_process()
	_emphasis_tween = create_tween().set_parallel()
	_emphasis_tween.tween_property(badge, "scale", Vector2.ONE * (MAGNET_SCALE if on else 1.0), MAGNET_TIME) \
			.set_trans(Tween.TRANS_BACK if on else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_emphasis_tween.tween_property(badge, "position:y", -MAGNET_LIFT * _px if on else 0.0, MAGNET_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_emphasis_tween.tween_method(_set_ring, _ring, 1.0 if on else 0.0, MAGNET_TIME)
	_emphasis_tween.tween_property(badge, "modulate", DIM_COLOR if mode == EMPHASIS_DIM else Color.WHITE, 0.15)
	if _pulse_freq <= 0.0 and _pulse > 0.0:
		_emphasis_tween.tween_method(_set_pulse, _pulse, 0.0, MAGNET_TIME)


## Подсказка, ступень 1 (20.3, Board.look_at): «посмотри сюда» — гнездо как магнит (EMPHASIS_MATCH: ×1,08, выше,
## ореол и кольцо, пульс) и раз в LOOK_PERIOD подпрыгивает (hop: snap_hop и snap_time ×LOOK_HOP_K). «Меньше движения» и
## «Без эффектов» — без прыжков (пульс гасит сам set_emphasis). Держится, пока поле не изменится или игрок не возьмёт
## блок: любой set_emphasis снимает (Board.emphasize_area, Board.clear_look).
func look() -> void:
	set_emphasis(EMPHASIS_MATCH)
	_looking = true
	var c := Juice.shared_config()
	if GameState.reduce_motion or c.snap_hop <= 0.0 or c.snap_time <= 0.0:
		return
	var extra := c.snap_hop * LOOK_HOP_K
	var time := c.snap_time * LOOK_HOP_K
	_look_tween = create_tween().set_loops()
	_look_tween.tween_interval(0.18)  # hop ждёт, пока включится магнит (модуляция — 0,15 с)
	_look_tween.tween_callback(func() -> void: hop(extra, time))
	_look_tween.tween_interval(LOOK_PERIOD)


## Снять «посмотри сюда» (20.3): гнездо — обычное.
func clear_look() -> void:
	if _looking:
		set_emphasis(EMPHASIS_NONE)


## Подсвечено ли «посмотри сюда» (20.3; selftest).
func is_looking() -> bool:
	return _looking


func _stop_look() -> void:
	_looking = false
	if _look_tween and _look_tween.is_valid():
		_look_tween.kill()
	_look_tween = null


## «Щелчок» допустимого места (14.2, Board.snap_preview): гнездо-магнит подпрыгивает — крупнее на долю extra
## и выше на HOP_LIFT — и пружинит обратно за time. Пока магнит ещё включается — не мешает ему.
func hop(extra: float, time: float) -> void:
	if _emphasis != EMPHASIS_MATCH or (_emphasis_tween and _emphasis_tween.is_running()):
		return
	if _hop_tween and _hop_tween.is_valid():
		_hop_tween.kill()
	var base_y := -MAGNET_LIFT * _px
	_hop_tween = create_tween().set_parallel()
	_hop_tween.tween_property(badge, "scale", Vector2.ONE * MAGNET_SCALE * (1.0 + extra), time * 0.35) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hop_tween.tween_property(badge, "position:y", base_y - HOP_LIFT * _px, time * 0.35) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hop_tween.chain().tween_property(badge, "scale", Vector2.ONE * MAGNET_SCALE, time * 0.65) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hop_tween.tween_property(badge, "position:y", base_y, time * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Гнездо подпрыгивает сейчас (selftest).
func is_hopping() -> bool:
	return _hop_tween != null and _hop_tween.is_running()


## Пульс ореола сейчас, 0…1 (selftest).
func pulse() -> float:
	return _pulse


func _process(delta: float) -> void:
	if _pulse_freq > 0.0:
		_pulse_t += delta
		_set_pulse(0.5 - 0.5 * cos(TAU * _pulse_freq * _pulse_t))
	if _alarm_freq > 0.0:
		_alarm_t += delta
		_set_alarm_pulse(0.5 - 0.5 * cos(TAU * _alarm_freq * _alarm_t))


## _process нужен, пока пульсирует ореол магнита или свечение причины тупика.
func _update_process() -> void:
	set_process(_pulse_freq > 0.0 or _alarm_freq > 0.0)


func _set_pulse(v: float) -> void:
	_pulse = v
	var mat := nest.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("pulse", v)


func _set_ring(v: float) -> void:
	_ring = v
	var mat := nest.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("ring", v)


## Причина тупика (20.2, Board.alarm_numbers — в миг трещины неверного блока): этому числу больше негде встать.
## Гнездо сжимается, вокруг — красная трубка цвета «сюда нельзя» (Palette.GHOST_BAD) с белой кромкой и розовым
## свечением (режим alarm шейдера гнезда, референс П14). Проявляется за alarm_in, гнездо подпрыгивает до
## ×(1 + alarm_pop) и пружинит обратно; держится alarm_hold и гаснет за alarm_out; свечение пульсирует
## (alarm_pulse_freq). «Меньше движения» — без подскока и пульса. Обычные твины (не Juice): hit-stop объяснение не
## держит. Повторный вызов — заново; снимает сразу clear_alarm.
func alarm() -> void:
	var c := Juice.shared_config()
	_kill_alarm()
	var mat := nest.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("alarm_color", Palette.GHOST_BAD)
	var reduced := GameState.reduce_motion
	_alarm_t = 0.0
	_alarm_freq = 0.0 if reduced else c.alarm_pulse_freq
	_set_alarm_pulse(0.0)
	_update_process()
	_alarm_tween = create_tween()
	_alarm_tween.tween_method(_set_alarm, _alarm, 1.0, maxf(c.alarm_in, 0.01)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if c.alarm_hold > 0.0:
		_alarm_tween.tween_interval(c.alarm_hold)
	_alarm_tween.tween_method(_set_alarm, 1.0, 0.0, maxf(c.alarm_out, 0.01)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_alarm_tween.tween_callback(_stop_alarm_pulse)
	if reduced or c.alarm_pop <= 0.0:
		return
	_alarm_pop_tween = create_tween()
	_alarm_pop_tween.tween_property(badge, "scale", Vector2.ONE * (1.0 + c.alarm_pop), maxf(c.alarm_in, 0.01)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_alarm_pop_tween.tween_property(badge, "scale", Vector2.ONE, ALARM_SETTLE) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Снять подсветку причины тупика сразу (Board.clear_alarm: игрок взял блок, подсказка, новый уровень).
func clear_alarm() -> void:
	var popping := _alarm_pop_tween != null and _alarm_pop_tween.is_running()
	_kill_alarm()
	if popping:
		badge.scale = Vector2.ONE
	_set_alarm(0.0)
	_stop_alarm_pulse()


## Сила подсветки причины тупика сейчас, 0…1 (selftest).
func alarm_level() -> float:
	return _alarm


## Подсветка причины тупика идёт (проявляется, держится или гаснет; selftest).
func is_alarmed() -> bool:
	return _alarm > 0.0 or (_alarm_tween != null and _alarm_tween.is_running())


## Пульс свечения причины тупика сейчас, 0…1 (selftest).
func alarm_pulse() -> float:
	return _alarm_pulse


func _kill_alarm() -> void:
	for t: Tween in [_alarm_tween, _alarm_pop_tween]:
		if t and t.is_valid():
			t.kill()
	_alarm_tween = null
	_alarm_pop_tween = null


func _stop_alarm_pulse() -> void:
	_alarm_freq = 0.0
	_set_alarm_pulse(0.0)
	_update_process()


func _set_alarm(v: float) -> void:
	_alarm = v
	var mat := nest.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("alarm", v)


func _set_alarm_pulse(v: float) -> void:
	_alarm_pulse = v
	var mat := nest.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("alarm_pulse", v)


## Появление уровня (14.6b, PLAN 4.4: «числа выпрыгивают по очереди»; числа — группа «Появление и переходы»
## в JuiceConfig). Board зовёт с delay = intro_cell_step · (x + y) + intro_number_delay — после своей ячейки.
## Число выпрыгивает снизу: подъём intro_number_rise px экрана → 0 и ×intro_number_from → 1 за intro_number_time
## с дожимом (TRANS_BACK), проявляясь за первую треть. «Меньше движения» — только проявление, без прыжка.
## Сдвиг — свойство position самой Cell (её больше никто не двигает; гнездо Badge двигает магнит), в px экрана:
## поле вписывается под экран уже после setup, поэтому px пересчитывается на каждом шаге.
## Твин — через Juice (hit-stop его останавливает); ввод не ждёт: магнит и «щелчок» работают на Badge.
func appear(delay: float) -> void:
	var c := Juice.shared_config()
	if _appear_tween and _appear_tween.is_valid():
		_appear_tween.kill()
	_home = position - Vector2(0.0, _rise * _px)  # вызов повторно, пока число ещё поднималось
	_rise = 0.0
	modulate.a = 0.0
	var reduced := GameState.reduce_motion
	var time := maxf(c.intro_number_time, 0.01)
	scale = Vector2.ONE if reduced else Vector2.ONE * c.intro_number_from
	_set_rise(0.0 if reduced else c.intro_number_rise)
	_appear_tween = _effect_tween().set_parallel()
	_appear_tween.tween_property(self, "modulate:a", 1.0, time if reduced else time * 0.35).set_delay(delay)
	if reduced:
		return
	_appear_tween.tween_property(self, "scale", Vector2.ONE, time).set_delay(delay) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_appear_tween.tween_method(_set_rise, c.intro_number_rise, 0.0, time).set_delay(delay) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Число ещё появляется (selftest).
func is_appearing() -> bool:
	return _appear_tween != null and _appear_tween.is_running()


## Подъём числа при появлении сейчас, px экрана (0 — на месте; selftest).
func rise() -> float:
	return _rise


func _set_rise(v: float) -> void:
	_rise = v
	position = _home + Vector2(0.0, v * _px)


## Твин эффекта: через Juice (его останавливает hit-stop), вне игры (отдельный тест поля) — обычный.
func _effect_tween() -> Tween:
	var j := Juice.of(self)
	return j.tween(self) if j != null else create_tween()
