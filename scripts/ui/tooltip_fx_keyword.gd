extends RichTextEffect
## Motion follows the mechanic. Never hide a glyph or displace it by more than a pixel.
var bbcode := "rune_ink"

func _process_custom_fx(glyph: CharFXTransform) -> bool:
	var t := glyph.elapsed_time
	var i := float(glyph.relative_index)
	var wave := sin(3.0*t - 0.65*i)
	var flash := pow(maxf(0.0, wave), 6.0)
	var accent := Color("#ffcd67")
	var light := flash
	match glyph.env.get("motif", ""):
		"flame":
			var flicker := sin(6.0*t + 2.4*i)
			glyph.offset.y -= maxf(0, flicker)*0.95
			light = maxf(flicker, 0.0)
			accent = Color("#ff6c12")
		"heat":
			glyph.offset.y -= maxf(0, wave)*0.7
			light = 0.5 + 0.5*sin(3.0*t)
			accent = Color("#ff6116")
		"tide":
			glyph.offset.y += wave*0.95
			accent = Color("#36cbef")
		"wind":
			glyph.offset.x += flash
			glyph.offset.y -= 0.5*wave
			accent = Color("#52d8ce")
		"rewind":
			glyph.offset.x -= pow(maxf(0, sin(4.0*t + 0.7*i)), 4.0)
			accent = Color("#a787f2")
		"stone":
			glyph.offset.y += pow(maxf(0, sin(2.2*t)), 12.0)*0.75
			accent = Color("#271522")
		"soul":
			glyph.offset.y -= 0.8*sin(2.0*t - 0.28*i)
			accent = Color("#ce8fff")
		"gem":
			light = pow(maxf(0, sin(2.2*t - i*0.9)), 10.0)
			accent = Color("#5affee")
		"score":
			glyph.offset.y -= flash*0.85
			accent = Color("#44e489")
		"expand":
			glyph.offset.x += (1.0 if i >= 3 else -1.0)*maxf(0, sin(2.5*t))*0.65
			accent = Color("#54d5c6")
		"echo":
			light = pow(absf(sin(2.3*t - i*0.35)), 8.0)
			glyph.offset.y -= 0.6*light
			accent = Color("#ff8ac6")
		"forge":
			var strike := pow(maxf(0, sin(3.4*t)), 16.0)
			glyph.offset.y += strike
			light = strike
		"surge":
			light = pow(maxf(0, sin(6.0*t - i)), 4.0)
			glyph.offset.x += sin(i*3.0 + t*12.0)*light
			accent = Color("#fe5286")
		"seal":
			light = 0.5 + 0.5*sin(2.6*t)
			accent = Color("#b384ff")
		"spark":
			light = pow(maxf(0, sin(4.5*t - i*1.3)), 8.0)
			glyph.offset.y -= light*0.7
		"fade":
			glyph.offset.y += flash*0.7
			accent = Color("#63364b")
		"prism":
			accent = Color.from_hsv(fposmod(t*0.23+i*0.1, 1.0), 0.85, 0.9)
			light = 0.85
		"chain":
			glyph.offset.x += flash*0.65
		"relic":
			light = pow(maxf(0, sin(2.1*t - 0.42*i)), 5.0)
			accent = Color("#ffb932")
	accent.a = glyph.color.a
	glyph.color = glyph.color.lerp(accent, light*0.30)
	return true
