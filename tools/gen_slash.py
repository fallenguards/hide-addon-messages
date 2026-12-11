"""Writes Slash.tga: the red diagonal line drawn over the chat bubble (the button and the marks after lines).
32 by 32, a dark edge so it reads on a red bubble too. Usage: python tools/gen_slash.py"""
import math
import os
import struct

SIZE, SS = 32, 4
# from the top right to the bottom left: the bubble's tail, at its bottom right, stays in view
A, B = (26.0, 5.0), (5.0, 26.0)
RED, EDGE = (232, 28, 28), (20, 0, 0)
HALF, RIM = 1.8, 3.0


def dist(px, py):
    ax, ay, bx, by = A[0], A[1], B[0], B[1]
    t = ((px - ax) * (bx - ax) + (py - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2)
    t = max(0.0, min(1.0, t))
    return math.hypot(px - (ax + t * (bx - ax)), py - (ay + t * (by - ay)))


pixels = bytearray()
for y in range(SIZE):
    for x in range(SIZE):
        line = rim = 0
        for sy in range(SS):
            for sx in range(SS):
                d = dist(x + (sx + 0.5) / SS, y + (sy + 0.5) / SS)
                if d < HALF:
                    line += 1
                elif d < RIM:
                    rim += 1
        n = SS * SS
        alpha = (line + rim * 0.75) / n
        if alpha == 0:
            pixels.extend([0, 0, 0, 0])
            continue
        w = line / (line + rim * 0.75)
        r, g, b = (round(RED[i] * w + EDGE[i] * (1 - w)) for i in range(3))
        pixels.extend([b, g, r, round(255 * alpha)])

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Slash.tga")
with open(out, "wb") as f:
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28))
    f.write(pixels)
print(out, len(pixels) + 18, "bytes")
