extends PanelContainer

signal choice_selected(choice_id: String)

@onready var _category_label: Label = %CategoryLabel
@onready var _title_label: Label = %TitleLabel
@onready var _desc_label: Label = %DescLabel
@onready var _pick_button: Button = %PickButton

var _choice_id: String = ""

func _ready() -> void:
	_pick_button.pressed.connect(func() -> void:
		choice_selected.emit(_choice_id)
	)

func bind(choice: Dictionary) -> void:
	_choice_id = String(choice.get("id", ""))
	_category_label.text = GameText.text("roguelite.draft.category.%s" % String(choice.get("category", "growth")), String(choice.get("category", "growth")).capitalize())
	_title_label.text = String(choice.get("title", _choice_id))
	_desc_label.text = String(choice.get("description", ""))
	_pick_button.text = GameText.text("roguelite.draft.pick", "Take This")