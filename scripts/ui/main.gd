extends Control

@onready var status_label: Label = %Status


func _on_system_check_pressed() -> void:
	status_label.text = "System check passed."
