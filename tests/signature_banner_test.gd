extends SceneTree
const Banner = preload("res://scripts/ui/signature_banner.gd")
func _initialize() -> void:
	var abilities: Array = [{"theme": "fire", "name": "화염 스윙"}, {"theme": "ice", "name": "빙결 커브"}]
	var ok: bool = Banner.COLORS.size() == 6 and Banner.caption_for(abilities) == "화염 스윙 / 빙결 커브" and Banner.caption_for([]).is_empty() and Banner.caption_for([{"theme": "unknown"}]).is_empty()
	print("Signature banner mapping: ", ok)
	quit(0 if ok else 1)
