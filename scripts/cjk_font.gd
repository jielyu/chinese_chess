extends RefCounted
## 创建优先使用系统中文字体的 Font，避免默认字体缺少汉字字形。

const PREFERRED := [
	"PingFang TC", "Heiti TC", "Songti TC", "STHeiti",
	"PingFang SC", "Hiragino Sans GB", "Heiti SC", "Songti SC",
	"Microsoft JhengHei", "Noto Sans CJK TC", "Source Han Sans TC",
	"Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "WenQuanYi Micro Hei",
]


static func make() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(PREFERRED)
	return f