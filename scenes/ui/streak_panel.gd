class_name StreakPanel
extends Control
## Окно «Серия под угрозой» (21.4, PLAN 21.4): «заморозка» серии задачи дня за рекламу. Открывает меню (Menu) по
## нажатию «ЗАДАЧА ДНЯ», когда пропущен ровно один день — вчерашний — и серию можно спасти
## (GameState.freezable_streak, флаги streak_freeze и streak_freeze_min, реклама за награду есть — Menu.freeze_offer).
## Вид — как «Сердца закончились» (HeartsPanel): карточка CandyCard с фиолетовой шапкой шириной SettingsPanel.CARD_W,
## заголовок ужимается под ширину (SettingsPanel.title_size), появление — AnimationPlayer «show». Под шапкой —
## пояснение и кнопки:
##   «СПАСТИ СЕРИЮ / СЕРИЯ N» — зелёная таблетка 400×110 со значком рекламы в правом верхнем углу (ad.png, как у
##     «Продолжить» за рекламу: MODERATION 4.5.1 — кнопка говорит, что это реклама и что за неё дают);
##   «НАЧАТЬ НОВУЮ СЕРИЮ» — светлая 400×80: задача дня без спасения, серия начнётся с 1; когда спасти нельзя (реклама
##     пропала) — главная, зелёная NEW_MAIN во всю ширину карточки шрифтом MAIN_FONT (см. константы);
##   «Не сейчас» — ссылка CardLink: окно закрывается, игрок остаётся в меню (предложение не пропадает). Esc — то же.
## Окно ничего не решает само: рекламу, GameState.freeze_streak и переход в задачу дня делает меню. Пока идёт
## реклама (set_busy) кнопки выключены, Esc не действует. Звук клика у кнопок играет окно.

signal save_pressed
signal new_streak_pressed
signal closed

## Закрыл рекламу раньше награды (переводится при показе). Не показалась — HeartsPanel.NOTE_FAILED (тот же текст).
const NOTE_CLOSED := "Серия сохраняется, если досмотреть рекламу до конца"  # msgid
## Не показалась, и рекламы за награду больше нет — «Спасти серию» ушла, «Попробуй ещё раз» не к месту.
const NOTE_NO_AD := "Реклама сейчас недоступна. Можно начать новую серию"  # msgid
## Обычное пояснение.
const TEXT := "Вчера задача дня не решена. Посмотри рекламу — и серия продолжится"  # msgid
## «Начать новую серию»: второстепенная (спасти можно) и главная (нельзя) — размер и шрифт. Надпись длинная: главная —
## во всю ширину карточки (SettingsPanel.CARD_W − 2·CARD_PAD) и мельче темы (46). В 400×110 ru и en не влезают даже
## ужатыми до PillButton.MIN_FONT_K (ru — 472 px при месте 345), а свой текст Button шире кнопки раздул бы карточку.
const NEW_MINOR := Vector2(400.0, 80.0)
const NEW_MAIN := Vector2(480.0, 110.0)
const MINOR_FONT := 30
const MAIN_FONT := 36

@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var card: CandyCard = %Card
@onready var title_label: Label = %Title
@onready var text_label: Label = %Text
@onready var save_button: PillButton = %SaveButton
@onready var ad_badge: TextureRect = %SaveAdBadge
@onready var new_button: PillButton = %NewButton
@onready var later_button: Button = %LaterButton

## Какую серию спасаем (число на кнопке и в Метрике).
var streak: int = 0
## Кнопка «Спасти серию» есть (реклама есть).
var can_save := true
## Ждём рекламу: кнопки выключены.
var busy := false
## Пояснение вместо обычного (msgid; "" — TEXT).
var note := ""


func _ready() -> void:
	hide()
	save_button.pressed.connect(_on_save_pressed)
	new_button.pressed.connect(_on_new_pressed)
	later_button.pressed.connect(_on_later_pressed)
	card.resized.connect(_on_card_resized)
	ad_badge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	SoftShadow.attach(ad_badge, HeartsPanel.BADGE_SHAPE, HeartsPanel.BADGE_ROUND,
			Vector2(0.0, CandyButton.BADGE_SHADOW_OFFSET), CandyButton.BADGE_SHADOW_BLUR,
			CandyButton.BADGE_SHADOW_STRENGTH)


## Показать окно: спасаем серию n дней.
func open(n: int) -> void:
	streak = n
	busy = false
	note = ""
	can_save = true
	_sync()
	show()
	_on_card_resized()
	anim.play(&"show")


func close() -> void:
	busy = false
	hide()


## Есть ли «Спасти серию» (реклама пропала — кнопка уходит, «Начать новую серию» становится главной).
func set_can_save(on: bool) -> void:
	can_save = on
	_sync()


## Пояснение вместо обычного: msgid (NOTE_CLOSED, HeartsPanel.NOTE_FAILED, NOTE_NO_AD) или "" — обычное.
func set_note(msgid: String) -> void:
	note = msgid
	_sync()


## Ждём рекламу (on) — кнопки выключены.
func set_busy(on: bool) -> void:
	busy = on
	_sync()


func _sync() -> void:
	save_button.visible = can_save
	ad_badge.visible = can_save
	new_button.tone = PillButton.Tone.LIGHT if can_save else PillButton.Tone.GREEN
	new_button.custom_minimum_size = NEW_MINOR if can_save else NEW_MAIN
	new_button.add_theme_font_size_override(&"font_size", MINOR_FONT if can_save else MAIN_FONT)
	save_button.disabled = busy
	new_button.disabled = busy
	later_button.disabled = busy
	_update_texts()


func _update_texts() -> void:
	var title := tr("СЕРИЯ ПОД УГРОЗОЙ")
	title_label.text = title
	title_label.add_theme_font_size_override(&"font_size",
			SettingsPanel.title_size(title_label.get_theme_font(&"font"), title))
	save_button.subtitle = tr("СЕРИЯ %d") % streak
	text_label.text = tr(note if not note.is_empty() else TEXT)


func _unhandled_input(event: InputEvent) -> void:
	# Esc — «Не сейчас»; пока идёт реклама — ничего, но и до меню не доходит.
	if not is_visible_in_tree() or not event.is_action_pressed(&"ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	_on_later_pressed()


func _notification(what: int) -> void:
	# Язык сменился, пока окно открыто, — перерисовать тексты, заданные из кода.
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible:
		_update_texts()


func _on_save_pressed() -> void:
	if busy or not can_save:
		return
	Audio.play(Audio.CLICK)
	save_pressed.emit()


func _on_new_pressed() -> void:
	if busy:
		return
	Audio.play(Audio.CLICK)
	new_streak_pressed.emit()


func _on_later_pressed() -> void:
	if busy:
		return
	Audio.play(Audio.CLICK)
	close()
	closed.emit()


func _on_card_resized() -> void:
	card.pivot_offset = card.size * 0.5
