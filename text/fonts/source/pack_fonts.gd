extends SceneTree
## Rebuild the standalone FontFiles used while the project theme initializes.

const FONTS := "res://text/fonts/"
const SOURCES := FONTS + "source/"

func _initialize() -> void:
	var files := {
		"PixelOperator.ttf": "pixel_operator.res",
		"PixelOperator-Bold.ttf": "pixel_operator_bold.res",
		"Perfect DOS VGA 437 Win.ttf": "perfect_dos_vga_437_win.res",
		"notebook_glyphs.fnt": "notebook_glyphs.res",
	}
	for source: String in files:
		var font := FontFile.new()
		var is_operator := source.begins_with("PixelOperator")
		var license_file := "PixelOperator-CC0.txt" if is_operator else "PerfectDOS-licenca.txt"
		font.set_meta("licenca", FileAccess.get_file_as_bytes(FONTS + license_file).get_string_from_ascii())
		if source.ends_with(".ttf"):
			font.data = FileAccess.get_file_as_bytes(SOURCES + source)
			if font.data.is_empty():
				push_error("Could not read " + source)
				quit(1)
				return
			font.hinting = TextServer.HINTING_NONE
			font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
			font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			font.set_meta("credito", "Jayvee Enaguas" if is_operator else "Zeh Fernando")
		else:
			var error := font.load_bitmap_font(SOURCES + source)
			if error != OK:
				push_error(source + " " + error_string(error))
				quit(1)
				return
			font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
			# Declare the bitmap repertoire so shaping tries it in fallback order.
			font.set_script_support_override("Latn", true)
			font.set_script_support_override("Zyyy", true)
			font.set_meta("credito", "Glifos do caderno R06 sobre a célula de Perfect DOS VGA 437 Win, de Zeh Fernando.")
		font.resource_name = (font.get_font_name() + " " + font.get_font_style_name()).strip_edges()
		var result := ResourceSaver.save(font, FONTS + files[source], ResourceSaver.FLAG_COMPRESS)
		if result != OK:
			push_error(files[source] + " " + error_string(result))
			quit(1)
			return
	quit()
