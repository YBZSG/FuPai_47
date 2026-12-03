class_name ChartWriter
extends RefCounted

static func serialize(document: ChartDocument) -> String:
	return JSON.stringify(document.data, "  ", false, true) + "\n"

static func save(document: ChartDocument, path: String) -> Dictionary:
	var errors := ChartReader.validate(document.data)
	if not errors.is_empty(): return {"errors": errors}
	# Stage the complete bytes alongside the destination before replacement.
	var staged := "%s.writing-%d-%d" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null: return {"errors": ["无法写入 %s" % staged]}
	file.store_string(serialize(document))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(staged))
		return {"errors": ["写入失败 %s" % error_string(error)]}
	error = DirAccess.rename_absolute(ProjectSettings.globalize_path(staged), ProjectSettings.globalize_path(path))
	if error != OK: DirAccess.remove_absolute(ProjectSettings.globalize_path(staged))
	return {"errors": [] if error == OK else ["替换失败 %s" % error_string(error)]}
