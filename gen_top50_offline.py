#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
生成豆瓣经典 Top 50 离线滚动卡片（01.png ~ 50.png），并打包到 docs/offline_top50.tar.gz。
卡片不印具体日期，顶部大数字为榜单排名 01~50，避免离线显示过期日期。
"""
import json
import os
import re
import tarfile

from PIL import Image, ImageDraw

import generate as g

BASE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(BASE, "data", "top50_png")
PACK_PATH = os.path.join(g.DOCS_DIR, "offline_top50.tar.gz")

# 个别条目手工精修，确保 50 句台词干净、不重复、无节日注脚残留
OVERRIDES = {
    14: "我们也许进化了，但内心深处仍旧是动物。",
    16: "我不想生存，我想生活！",
    17: "那漫天飘扬的纸飞机，是我对你最诚挚的敬意。",
    23: "我真正的残疾并不是坐在轮椅中，而是失去她。",
    25: "那一年，我还相信魔法。",
    27: "如果你有梦想的话，就要去捍卫它。",
    32: "就算是最渺小的人，也能改变未来的走向。",
    36: "幸福是每一个微小生活愿望的达成。",
    43: "留口气活着很重要，可有些事比活着留口气更重要。",
    50: "做人不开心，就算长生不死也没有用。",
}


def clean_quote(rank, raw):
    if rank in OVERRIDES:
        return OVERRIDES[rank]
    q = raw
    if "  " in q:
        head, tail = q.split("  ", 1)
        if not re.search(r"[，。！？]", head) and len(head) <= 26 and tail:
            q = tail.strip()
    # 去掉「XXX日 每年M月D日 」「XXX 2017年9月1日 」这类节日注脚前缀
    q = re.sub(r"^[^\s，。“”]{2,24}\s+每年\d{1,2}月\d{1,2}日\s+", "", q)
    q = re.sub(r"^[^\s，。“”]{2,30}\s+\d{4}年\d{1,2}月\d{1,2}日\s+", "", q)
    q = re.sub(r"^[^\s，。“”]{2,24}\s+\d{4}年\d{1,2}月\d{1,2}日\s+", "", q)
    return q.strip()


def draw_clapper_icon(dr, x, y):
    # 场记板小图标
    dr.rectangle((x, y + 8, x + 34, y + 32), outline=0, width=2)
    dr.polygon([(x, y + 8), (x + 2, y), (x + 36, y), (x + 34, y + 8)], outline=0)
    dr.line((x + 4, y + 2, x + 9, y + 8), fill=0, width=2)
    dr.line((x + 14, y + 2, x + 19, y + 8), fill=0, width=2)
    dr.line((x + 24, y + 2, x + 29, y + 8), fill=0, width=2)


def draw_offline_footer(img):
    dr = ImageDraw.Draw(img)
    y0 = 706
    dr.line((36, y0, g.W - 36, y0), fill=0, width=2)
    draw_clapper_icon(dr, 50, y0 + 22)
    dr.text((106, y0 + 13), "豆瓣经典电影 TOP 50", font=g.font_sans(21, True), fill=0)
    dr.text((106, y0 + 45), "离线精选图库 · 每天自动轮换一部", font=g.font_sans(17), fill=40)
    bx0, by0, bx1, by1 = 456, y0 + 24, 564, y0 + 64
    dr.rounded_rectangle((bx0, by0, bx1, by1), radius=8, outline=0, width=2)
    txt = "离线精选"
    f_b = g.font_sans(19, True)
    tw = dr.textlength(txt, font=f_b)
    dr.text((bx0 + (bx1 - bx0 - tw) / 2, by0 + 8), txt, font=f_b, fill=0)


def render_one(item, rank, out_path):
    title_cn, title_en, quote, _, rating = g.parse_entry(item)
    quote = item["quote"]
    poster = g.fetch_poster(item)

    img = Image.new("L", (g.W, g.H), 255)
    dr = ImageDraw.Draw(img)

    # 顶部：大号排名 + 榜单说明（不写具体日期，离线看也不过期）
    rank_str = f"{rank:02d}"
    dr.text((36, 18), rank_str, font=g.font_serif(90), fill=0)
    rx = 36 + dr.textlength(rank_str, font=g.font_serif(90)) + 22
    dr.text((rx, 36), "豆瓣经典 TOP 50", font=g.font_sans(21, True), fill=0)
    dr.text((rx, 70), f"Top 250 精选佳片 · 第 {rank} 部", font=g.font_sans(17), fill=60)

    if rating:
        dr.rounded_rectangle((466, 36, 564, 80), radius=8, outline=0, width=2)
        f_r = g.font_sans(22, True)
        txt = f"★ {rating}"
        tw = dr.textlength(txt, font=f_r)
        dr.text((466 + (98 - tw) / 2, 45), txt, font=f_r, fill=0)
    dr.line((36, 120, g.W - 36, 120), fill=0, width=3)

    box_w, box_h = 528, 372
    p = poster.copy()
    p.thumbnail((box_w, box_h), Image.Resampling.LANCZOS)
    px = (g.W - p.width) // 2
    py = 136 + (box_h - p.height) // 2
    img.paste(p, (px, py))
    dr.rectangle((px - 1, py - 1, px + p.width, py + p.height), outline=130, width=1)

    # 片名（优先用 clean title_cn，过长时缩字号）
    f_title = g.font_sans(22, True)
    if dr.textlength(title_cn, font=f_title) > 520:
        f_title = g.font_sans(19, True)
    tw = dr.textlength(title_cn, font=f_title)
    dr.text(((g.W - tw) / 2, 520), title_cn, font=f_title, fill=0)
    q_start_y = 560

    is_en_quote = not g.has_cjk(quote)
    f_q = g.font_serif(24) if is_en_quote else g.font_kai(25)
    max_w = 500
    lines = g.wrap_cn(quote, f_q, max_w, dr)
    if not is_en_quote and len(lines) == 2 and len(lines[1]) < len(lines[0]) * 0.65:
        q_clean = "".join(lines)
        mid = len(q_clean) // 2
        best = None
        for i, ch in enumerate(q_clean):
            if ch in "，,；;、。 " and 4 < i < len(q_clean) - 3:
                cand = abs(i + 1 - mid)
                if best is None or cand < best[0]:
                    best = (cand, i + 1)
        cut = best[1] if best else mid
        cand_lines = [q_clean[:cut], q_clean[cut:]]
        if dr.textlength(cand_lines[0], font=f_q) <= max_w and dr.textlength(cand_lines[1], font=f_q) <= max_w:
            lines = cand_lines
    if len(lines) > 3:
        f_q = g.font_serif(21) if is_en_quote else g.font_kai(22)
        lines = g.wrap_cn(quote, f_q, max_w, dr)
    lines = lines[:3]
    lh = 35 if f_q.size >= 24 else 31
    qy = q_start_y
    for ln in lines:
        lw = dr.textlength(ln, font=f_q)
        dr.text(((g.W - lw) / 2, qy), ln, font=f_q, fill=0)
        qy += lh

    draw_offline_footer(img)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img.save(out_path, format="PNG", optimize=True)
    g.check_png_fmt(out_path) if hasattr(g, "check_png_fmt") else None
    import struct
    with open(out_path, "rb") as f:
        head = f.read(26)
    bw, bh, bd, ct = struct.unpack(">IIBB", head[16:26])
    assert (bw, bh, bd, ct) == (600, 800, 8, 0), f"bad PNG: {(bw, bh, bd, ct)}"


def main():
    items = json.load(open(os.path.join(g.DATA_DIR, "top50_movies.json"), encoding="utf-8"))
    os.makedirs(OUT_DIR, exist_ok=True)
    for it in items:
        rank = int(it["rank"])
        q = clean_quote(rank, it.get("quote") or it.get("comment", ""))
        it["quote"] = q
    json.dump(items, open(os.path.join(g.DATA_DIR, "top50_movies.json"), "w", encoding="utf-8"),
              ensure_ascii=False, indent=2)

    for it in items:
        rank = int(it["rank"])
        out = os.path.join(OUT_DIR, f"{rank:02d}.png")
        render_one(it, rank, out)
        print(f"rendered {rank:02d}: {it['title']} | {it['quote']}")

    os.makedirs(g.DOCS_DIR, exist_ok=True)
    with tarfile.open(PACK_PATH, "w:gz") as tf:
        for it in items:
            fn = f"{int(it['rank']):02d}.png"
            tf.add(os.path.join(OUT_DIR, fn), arcname=fn)
    sz_kb = os.path.getsize(PACK_PATH) // 1024
    print(f"pack saved: {PACK_PATH} ({sz_kb} KB)")


if __name__ == "__main__":
    main()
