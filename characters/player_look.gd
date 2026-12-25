class_name PlayerLook
## Modelled looks: a separate body, kit, boots and head in place of the painted
## base body. Every piece is skinned to the base character's own skeleton and
## binds to it by bone name, as the hair does, so bones, rest poses and
## animations are untouched. A look is one glTF file; each of its meshes takes
## the material of the same name from the look's materials folder.

const LOOKS := {
	"ronaldo_2008": "res://assets/characters/ronaldo_2008/ronaldo_2008.gltf",
}
## Meshes of the base character that a modelled look replaces.
const BASE_MESHES: Array[String] = ["SuperHero_Male", "Eyes", "Eyebrows"]


static func available(look: String) -> bool:
	return LOOKS.has(look) and ResourceLoader.exists(LOOKS[look])


## Puts the look on the character and hides the base body. False, with nothing
## changed, if there is no such look.
static func dress(model: Node3D, skeleton: Skeleton3D, look: String) -> bool:
	if not available(look):
		return false
	for mesh_name in BASE_MESHES:
		var base := model.find_child(mesh_name, true, false) as MeshInstance3D
		if base:
			base.visible = false
	var materials: String = LOOKS[look].get_base_dir().path_join("materials")
	var src: Node = (load(LOOKS[look]) as PackedScene).instantiate()
	for piece: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		piece.owner = null
		piece.get_parent().remove_child(piece)
		piece.name = "Look" + piece.name
		skeleton.add_child(piece)
		piece.skeleton = NodePath("..")
		var material := materials.path_join(String(piece.name).trim_prefix("Look").to_snake_case() + ".tres")
		if ResourceLoader.exists(material):
			piece.material_override = load(material)
	src.free()
	return true
