# Fonts

Shared font files. Packages symlink the ones they use into `contents/fonts/`.

## sf_pro_clock.ttf

The digital clocks' time and the World Clock's city code and offset
(`clock-digital`, `city-digital`; the digits are drawn by
`1-common/components/CondensedNumber.qml`). It is Apple's variable SF Pro cut
down to printable ASCII (114 KB instead of 21 MB), with the weight and width
axes kept and the optical size fixed at Display. The family is "SF Pro Clock".

The width axis gives SF Pro's real Condensed and Compressed designs, so the
digits aren't a squeezed normal width. The clocks use width 45, weight 520
for the time and normal width, weight 510 for the labels, fitted to a
screenshot of Apple's World Clock widget.

Rebuild it from a newer SF Pro download with `make_clock_font.py` (the usage
is at the top of the script).
