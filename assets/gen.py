# two threads, each looping into the cloth and through the other: a lockstitch, one stitch, large
W, HALO = 40, 56
BG, UP, LOW = "#f4efe6", "#2f4858", "#c2703d"
TOP, BOT = 150, 362          # the two faces of the cloth
uL, uR = 148, 296            # upper thread's loop legs (comes down at uL, back up at uR)
lL, lR = 216, 364            # lower thread's loop legs (comes up at lL, back down at lR)
ub, lt = 296, 206            # how deep each loop reaches: upper's bottom, lower's top
r = 34
def upper():
    return (f"M 28 {TOP} L {uL-r} {TOP} Q {uL} {TOP} {uL} {TOP+r} L {uL} {ub-(uR-uL)/2} "
            f"A {(uR-uL)/2} {(uR-uL)/2} 0 0 0 {uR} {ub-(uR-uL)/2} L {uR} {TOP+r} Q {uR} {TOP} {uR+r} {TOP} L 484 {TOP}")
def lower():
    return (f"M 28 {BOT} L {lL-r} {BOT} Q {lL} {BOT} {lL} {BOT-r} L {lL} {lt+(lR-lL)/2} "
            f"A {(lR-lL)/2} {(lR-lL)/2} 0 0 1 {lR} {lt+(lR-lL)/2} L {lR} {BOT-r} Q {lR} {BOT} {lR+r} {BOT} L 484 {BOT}")
# where lower's left leg (x=lL, a straight run) crosses the upper loop's bottom arc: draw that piece of the leg over
cy = ub - (uR-uL)/2  # the arc's center height; the arc passes x=lL somewhere below it
import math
R = (uR-uL)/2; cx = (uL+uR)/2
y_cross = cy + math.sqrt(max(R*R - (lL-cx)**2, 0))
over_a, over_b = min(y_cross + 30, BOT - r), y_cross - 30
def stroke(d, color, w, cap="round"):
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="round"/>'
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
<rect width="512" height="512" fill="{BG}"/>
{stroke(lower(), LOW, W)}
{stroke(upper(), BG, HALO)}
{stroke(upper(), UP, W)}
{stroke(f"M {lL} {over_a} L {lL} {over_b}", BG, HALO, "butt")}
{stroke(f"M {lL} {over_a+4} L {lL} {over_b-4}", LOW, W, "butt")}
</svg>'''
open("lockstitch.svg","w").write(svg)
print(y_cross)
