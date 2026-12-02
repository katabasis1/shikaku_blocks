#!/usr/bin/env python3
"""20.2, строка 14 (docs/shader_refs/PROMPTS.md, П14): «причина тупика» — числу больше негде встать. Кадр для
генератора изображений и сравнение с референсом; всё — настоящими шейдерами через переводчик tools/shader_preview.py
(Godot в песочнице нет).

Уровень 12 (5×6), как кадр «Тупик и подсказка» (tools/dead_hint_preview.py): на поле верные 6 и 8, жёлтый 1×4 лёг
лёжа на нижний ряд и треснул (униформа crack = 1) — жёлтой 4 в (2, 4) больше негде встать (ShikakuSolver.dead).
Экран 720×1280 (поле — как в shader_preview.render: клетка 104 px), кадр — его часть CROP, увеличенная вдвое,
1280×1500: так был сделан вход генератора dead_number_input.jpg (сверено: отличие 0,9 из 255 — сжатие JPEG).
Гнездо мёртвого числа — униформы alarm (0…1) и alarm_pulse nest.gdshader, как ставит Cell.alarm (20.2).

    python3 tools/dead_number_preview.py                 # -> /tmp/dead_number_frame.png (подсветка alarm = 1)
    python3 tools/dead_number_preview.py --input         # -> docs/shader_refs/dead_number_input.jpg (alarm = 0)
    python3 tools/dead_number_preview.py --shader ФАЙЛ   # кадр другим вариантом шейдера гнезда (путь к .gdshader)
    python3 tools/dead_number_preview.py --pulse 0.5     # пульс свечения (alarm_pulse)
    python3 tools/dead_number_preview.py --cmp           # -> docs/shader_refs/dead_number_cmp.jpg

Сравнение: референс (docs/shader_refs/dead_number.jpg, П14, приведённый к 1280×1500 — генератор сжал кадр по
ширине, сетка после этого совпадает), «до» — dead_number_input.jpg, «после» — кадр текущим шейдером; ниже — гнездо
крупно (×2) в том же порядке. Печатает среднее отличие от референса (0–255) в окне гнезда WINDOW — до и после.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shader_preview as sp  # noqa: E402

ROOT = sp.ROOT
REFS = os.path.join(ROOT, "docs", "shader_refs")
LEVEL = 12
PLACED = [0, 1]                    # верные блоки на поле (6 и 8)
WRONG = (0, 5, 4, 1, 0, 0)         # жёлтый 1×4 лёжа на нижнем ряду, цифра — в его клетке (0, 0)
DEAD = (2, 4)                      # клетка числа без места (жёлтая 4, 2×2)
SCREEN_W, SCREEN_H = 720, 1280
CROP = (40, 150, 680, 900)         # часть экрана в кадре, ×2
W, H = 1280, 1500
ZOOM = 2
FONT = os.path.join(ROOT, "assets", "fonts", "nunito_extrabold.ttf")


def board_origin(cols, rows):
    """Левый верх сетки на экране и масштаб поля — как shader_preview.render (центр BOARD_C, клетка CELL_PX)."""
    return sp.BOARD_C[0] - cols * sp.CELL_PX / 2, sp.BOARD_C[1] - rows * sp.CELL_PX / 2, sp.CELL_PX / sp.CELL


def window():
    """Окно гнезда мёртвого числа на кадре: клетка и ещё по 0,45 клетки с каждой стороны (свечение)."""
    cols, rows, _ = sp.load_level(LEVEL)
    ox, oy, s = board_origin(cols, rows)
    cx = (ox + (DEAD[0] + 0.5) * sp.CELL * s - CROP[0]) * 2
    cy = (oy + (DEAD[1] + 0.5) * sp.CELL * s - CROP[1]) * 2
    h = int(sp.CELL * s * 2 * 0.95)
    return int(cx - h), int(cy - h), int(cx + h), int(cy + h)


def render(alarm=1.0, pulse=0.0, shader="nest"):
    """Кадр 1280×1500; shader — имя в shaders/ или путь к другому .gdshader гнезда."""
    name = os.path.splitext(os.path.abspath(shader))[0] if shader.endswith(".gdshader") else shader
    cols, rows, rects = sp.load_level(LEVEL)
    cv = sp.background(SCREEN_W, SCREEN_H)
    ox, oy, s = board_origin(cols, rows)
    px = 1.0 / s
    m = (sp.BD["FRAME_MARGIN"] + sp.BD["PAD"]) * px
    fw, fh = cols * sp.CELL + 2 * m, rows * sp.CELL + 2 * m + sp.BD["FRAME_DEPTH"] * px
    sp.draw_rect(cv, "board", ox - m * s, oy - m * s, fw, fh, s, (1, 1, 1, 1), {
        "frame_size": (fw, fh), "grid": (float(cols), float(rows)), "px": px, "margin": sp.BD["FRAME_MARGIN"],
        "pad": sp.BD["PAD"], "rim": sp.BD["RIM"], "lip": sp.BD["FRAME_DEPTH"]})
    blocks = [rects[i] for i in PLACED] + [WRONG]
    covered = set()
    for rx, ry, rw, rh, *_ in blocks:
        covered |= {(x, y) for x in range(rx, rx + rw) for y in range(ry, ry + rh)}
    for rx, ry, rw, rh, nx, ny in rects:
        if (nx, ny) in covered:
            continue
        area = rw * rh
        col = sp.color_for(area)
        bx, by = nx * sp.CELL, ny * sp.CELL
        params = {"px": px, "ring": 0.0, "margin": 48.0}
        if (nx, ny) == DEAD:
            params.update({"alarm": alarm, "alarm_pulse": pulse, "alarm_color": sp.GHOST_BAD})
        sp.draw_rect(cv, name if (nx, ny) == DEAD else "nest", ox + (bx - 48) * s, oy + (by - 48) * s,
                     sp.CELL + 96, sp.CELL + 96, s, col[:3] + (1.0,), params)
        sp.draw_digit(cv, str(area), ox + (bx + 50) * s, oy + (by + 50) * s, 40 * s, col, sp.darkened(col, 0.42),
                      sp.CL["DIGIT_OUTLINE"] * s, sp.darkened(col, 0.5)[:3] + (0.35,), (0, 2 * s))
    for b in sorted(blocks, key=lambda r: (r[1], r[0])):
        rx, ry, rw, rh, nx, ny = b
        wrong = b is WRONG
        num = (nx, ny) if wrong else (nx - rx, ny - ry)
        if wrong:
            sp.draw_block = _with_crack(sp.draw_block)
        sp.draw_block(cv, ox + rx * sp.CELL * s, oy + ry * sp.CELL * s, s, rw, rh, rw * rh, num, False)
        if wrong:
            sp.draw_block = sp.draw_block.orig
    return cv.image().crop(CROP).resize((W, H), Image.LANCZOS)


def _with_crack(draw_block):
    """draw_block, у которого шейдер блока получает crack = 1 (как Block.crack после тупика)."""
    orig_rect = sp.draw_rect

    def rect(cv, shader, *a, **kw):
        if shader == "block":
            a = list(a)
            a[6] = dict(a[6], crack=1.0)
        return orig_rect(cv, shader, *a, **kw)

    def wrapped(*a, **kw):
        sp.draw_rect = rect
        try:
            return draw_block(*a, **kw)
        finally:
            sp.draw_rect = orig_rect
    wrapped.orig = draw_block
    return wrapped


def score(a, b):
    """Среднее отличие (0–255) в окне гнезда."""
    x0, y0, x1, y1 = window()
    A, B = np.asarray(a, float), np.asarray(b, float)
    return float(np.abs(A[y0:y1, x0:x1] - B[y0:y1, x0:x1]).mean())


def compare(after):
    ref = Image.open(os.path.join(REFS, "dead_number.jpg")).convert("RGB").resize((W, H), Image.LANCZOS)
    before = Image.open(os.path.join(REFS, "dead_number_input.jpg")).convert("RGB")
    trio = [("референс П14", ref), ("до", before), ("после", after)]
    k = 0.4
    tw, th = int(W * k), int(H * k)
    box = window()
    zs = (box[2] - box[0]) * ZOOM // 2
    gap = 10
    out_w = 3 * tw + 2 * gap
    out = Image.new("RGB", (out_w, 36 + th + gap + zs), (30, 30, 30))
    d = ImageDraw.Draw(out)
    f = ImageFont.truetype(FONT, 22)
    gx = (out_w - (3 * zs + 2 * gap)) // 2
    for i, (title, im) in enumerate(trio):
        out.paste(im.resize((tw, th), Image.LANCZOS), (i * (tw + gap), 36))
        d.text((i * (tw + gap) + 10, 6), title, fill=(255, 255, 255), font=f)
        out.paste(im.crop(box).resize((zs, zs), Image.LANCZOS), (gx + i * (zs + gap), 36 + th + gap))
    path = os.path.join(REFS, "dead_number_cmp.jpg")
    out.save(path, quality=90, optimize=True)
    print("гнездо: отличие от референса: до %5.1f  после %5.1f" % (score(ref, before), score(ref, after)))
    print("->", os.path.relpath(path, ROOT), out.size)


def main(argv):
    shader = argv[argv.index("--shader") + 1] if "--shader" in argv else "nest"
    pulse = float(argv[argv.index("--pulse") + 1]) if "--pulse" in argv else 0.0
    if "--input" in argv:
        img = render(0.0, 0.0, shader)
        path = os.path.join(REFS, "dead_number_input.jpg")
        img.save(path, quality=92, optimize=True)
        print("->", os.path.relpath(path, ROOT), img.size)
        return
    img = render(1.0, pulse, shader)
    if "--cmp" in argv:
        compare(img)
    else:
        img.save("/tmp/dead_number_frame.png")
        print("-> /tmp/dead_number_frame.png", img.size)


if __name__ == "__main__":
    main(sys.argv[1:])
