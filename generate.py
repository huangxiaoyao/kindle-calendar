#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Kindle 8 (600x800) 豆瓣电影日历锁屏图生成器（云端 GitHub Actions / 本地通用）
输出：8-bit 灰度 PNG（mode='L', bit_depth=8, color_type=0）到 docs/today.png
"""
import argparse
import datetime as dt
import hashlib
import io
import json
import math
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from PIL import Image, ImageDraw, ImageFont, ImageOps

Image.MAX_IMAGE_PIXELS = 200_000_000

BASE = os.path.dirname(os.path.abspath(__file__))
DATA_DIR = os.path.join(BASE, "data")
POSTER_DIR = os.path.join(DATA_DIR, "posters")
DOCS_DIR = os.path.join(BASE, "docs")
FONTS_DIR = os.path.join(BASE, "fonts")
TZ_BJ = dt.timezone(dt.timedelta(hours=8))

W, H = 600, 800

WMO_MAP = {
    0: ("晴", "sun"), 1: ("大部晴朗", "sun"), 2: ("局部多云", "cloud_sun"),
    3: ("阴", "cloud"), 45: ("雾", "cloud"), 48: ("雾凇", "cloud"),
    51: ("毛毛雨", "rain"), 53: ("小雨", "rain"), 55: ("小雨", "rain"),
    56: ("冻毛毛雨", "rain"), 57: ("冻毛毛雨", "rain"),
    61: ("小雨", "rain"), 63: ("中雨", "rain"), 65: ("大雨", "rain"),
    66: ("冻雨", "rain"), 67: ("冻雨", "rain"),
    71: ("小雪", "cloud"), 73: ("中雪", "cloud"), 75: ("大雪", "cloud"), 77: ("雪粒", "cloud"),
    80: ("阵雨", "rain"), 81: ("阵雨", "rain"), 82: ("暴雨", "rain"),
    85: ("阵雪", "cloud"), 86: ("阵雪", "cloud"),
    95: ("雷阵雨", "rain"), 96: ("雷暴冰雹", "rain"), 99: ("雷暴冰雹", "rain"),
}

WEEKDAYS = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]

WIN_FONTS = r"C:\Windows\Fonts"


def pick_font(candidates, size):
    for path in candidates:
        if os.path.isfile(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                continue
    return ImageFont.load_default()


def font_kai(size):
    return pick_font([
        os.path.join(FONTS_DIR, "LXGWWenKai-Regular.ttf"),
        os.path.join(WIN_FONTS, "simkai.ttf"),
        os.path.join(WIN_FONTS, "STKAITI.TTF"),
        "/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc",
        "/usr/share/fonts/truetype/noto/NotoSerifCJK-Regular.ttc",
    ], size)


def font_serif(size):
    return pick_font([
        os.path.join(WIN_FONTS, "STSONG.TTF"),
        os.path.join(WIN_FONTS, "simsun.ttc"),
        os.path.join(FONTS_DIR, "LXGWWenKai-Regular.ttf"),
        "/usr/share/fonts/opentype/noto/NotoSerifCJK-Regular.ttc",
        "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
    ], size)


def font_sans(size, bold=False):
    paths = (
        [os.path.join(WIN_FONTS, "msyhbd.ttc"), os.path.join(WIN_FONTS, "simhei.ttf"),
         "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc",
         "/usr/share/fonts/truetype/noto/NotoSansCJK-Bold.ttc"]
        if bold else
        [os.path.join(WIN_FONTS, "msyh.ttc"),
         "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
         "/usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc"]
    )
    paths.append("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf")
    return pick_font(paths, size)


def http_get(url, headers=None, timeout=15):
    req = urllib.request.Request(url, headers=headers or {"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def load_year_items(year):
    cache_path = os.path.join(DATA_DIR, f"year_{year}.json")
    urls = [
        f"https://yes1am.github.io/douban-movie-calendar/douban-movie-calendar-{year}.json",
        f"https://raw.githubusercontent.com/yes1am/douban-movie-calendar/master/douban-movie-calendar-{year}.json",
    ]
    for u in urls:
        try:
            arr = json.loads(http_get(u, timeout=12).decode("utf-8"))
            if isinstance(arr, list) and len(arr) >= 300:
                os.makedirs(DATA_DIR, exist_ok=True)
                json.dump(arr, open(cache_path, "w", encoding="utf-8"), ensure_ascii=False)
                return arr, f"remote-{year}"
        except Exception as e:
            print(f"[warn] fetch {u} failed: {e}", file=sys.stderr)
    if os.path.isfile(cache_path):
        return json.load(open(cache_path, encoding="utf-8")), f"local-cache-{year}"
    return None, "none"


def select_movie(target_date):
    m, d = target_date.month, target_date.day
    items, source = load_year_items(target_date.year)
    yday = target_date.timetuple().tm_yday
    pool_path = os.path.join(DATA_DIR, "calendar_pool.json")
    pool = json.load(open(pool_path, encoding="utf-8"))
    if items:
        # 数据文件按 1月1日 往后顺序排列（平年365条，闰年366条），优先按年内日序精准取
        cand = items[yday - 1] if (len(items) in (365, 366) and yday <= len(items)) else None
        if cand is not None:
            _, _, q0, _, _ = parse_entry(cand)
            if not re.fullmatch(r"20\d{2}年豆瓣日历", q0) and len(q0) >= 4:
                return cand, source
        pat = re.compile(rf"^(?:\d{{4}}[.\-])?0*{m}\.0*{d}(?!\d)|^{target_date.year}-0*{m}-0*{d}")
        matches = [it for it in items if pat.match(str(it.get("comment", "")).strip())]
        if matches:
            return matches[0], source
        idx = min(len(items) - 1, yday - 1)
        return items[idx], source + "-by-index"

    # 跨年兜底或个别占位条目：从十年豆瓣库确定性轮换
    idx = (target_date.toordinal() * 37 + target_date.year * 13) % len(pool)
    for off in range(len(pool)):
        cand = pool[(idx + off) % len(pool)]
        _, _, q0, _, _ = parse_entry(cand)
        if not re.fullmatch(r"20\d{2}年豆瓣日历", q0) and len(q0) >= 4 and has_cjk(q0):
            return cand, "pool-fallback"
    return pool[idx], "pool-fallback"


def has_cjk(s):
    return bool(re.search(r"[\u4e00-\u9fff]", s))


def clean_holiday(text):
    t = re.split(r"[，,、]", text)[0].strip()
    t = re.sub(r"\d+", "", t).strip()
    if t and len(t) <= 5 and "年" not in t and "月" not in t and "日" not in t and "逝" not in t and "生" not in t:
        return t
    return ""


def parse_entry(item):
    raw_title = str(item.get("title", "未命名")).strip()
    if " " in raw_title:
        first_part, rest = raw_title.split(" ", 1)
        if re.search(r"[A-Za-z\u3040-\u30ff\uac00-\ud7af]", rest):
            title_cn, title_en = first_part.strip(), rest.strip()
        else:
            title_cn, title_en = raw_title, ""
    else:
        title_cn, title_en = raw_title, ""
    if not has_cjk(title_cn):
        title_cn, title_en = raw_title, ""

    comment = str(item.get("comment", "")).strip()
    holiday = ""
    extra_tags = []

    if "｜" in comment:
        parts = [p.strip() for p in comment.split("｜")]
        body = parts[1] if len(parts) >= 2 else ""
        if len(parts) >= 3:
            holiday = clean_holiday(parts[2])
    else:
        body = comment
        body = re.sub(r"[（(]豆瓣电影日历[^）)]*[）)]", "", body)
        body = re.sub(r"^\s*\d{4}[.\-]\d{1,2}[.\-]\d{1,2}\s*", "", body)

    for tag_m in re.finditer(r"【([^】]+)】", body):
        raw_tag = tag_m.group(1).strip()
        ch = clean_holiday(raw_tag)
        if ch and not holiday:
            holiday = ch
        short_raw = re.split(r"[，,]", raw_tag)[0].strip()
        if 2 <= len(short_raw) <= 8 and not re.search(r"\d{4}年", short_raw):
            extra_tags.append(short_raw)
    body = re.sub(r"【[^】]*】", " ", body)
    body = re.sub(r"^\s*\d{4}[.\-]\d{1,2}[.\-]\d{1,2}\s*", "", body)
    body = re.sub(r"----\s*豆友.*$", "", body)
    body = re.sub(r"豆瓣用户\s*\S+", "", body)
    body = re.sub(r"[（(]\s*\d{4}\s*\.\s*\d{1,2}\s*\.\s*\d{1,2}[^）)]*[）)]", " ", body)
    body = re.sub(r"^\s*(?:动画)?(?:导演|演员|编剧|作家|音乐人)[^\s“”\"]{0,20}\s*", "", body)
    # 去掉「（《你的名字。》上映5周年）」这类档期/周年注脚
    body = re.sub(r"[（(][^（）()]{0,40}?(?:上映|公映|首映|重映|引进)[^（）()]{0,8}周年[^（）()]*[）)]", " ", body)
    body = re.sub(r"[（(][^（）()]{0,30}?周年[）)]", " ", body)

    lines = [ln.strip() for ln in body.splitlines() if ln.strip()]
    cn_lines = [ln for ln in lines if has_cjk(ln)]
    en_quote_m = re.search(r'[“"]([A-Za-z][^”"]{3,120})[”"]', body)
    if en_quote_m and len(body.split(en_quote_m.group(0))[0].strip()) < 14:
        body_use = en_quote_m.group(1).strip()
    elif cn_lines:
        body_use = " ".join(cn_lines)
    else:
        body_joined = " ".join(lines)
        m_en_q = re.search(r'[“"]([^”"]{4,120})[”"]', body_joined)
        body_use = m_en_q.group(1).strip() if m_en_q else ""

    body_use = body_use.strip("“”\"' \t\r\n　|｜")
    body_use = re.sub(r"\s*——\s*", " ", body_use)
    body_use = re.sub(r"[“”]", "", body_use).strip()
    if not body_use:
        if extra_tags:
            holiday = holiday or extra_tags[0]
            body_use = f"今天是{extra_tags[0]}，也值得看一部好电影。"
        else:
            body_use = "今天，也值得看一部好电影。"

    if has_cjk(body_use):
        m_en = re.search(r"(?:[，。！？\s])[A-Za-z]{2,}|[A-Za-z]{3,}", body_use)
        if m_en:
            cand = body_use[:m_en.start()].strip(" ，,；;")
            if len(cand) >= 6 and has_cjk(cand):
                body_use = cand

    quote = body_use
    if len(quote) > 54:
        cut = max(quote.rfind("。", 0, 52), quote.rfind("！", 0, 52), quote.rfind("？", 0, 52))
        if cut >= 14:
            quote = quote[:cut + 1]
        else:
            cut2 = max(quote.rfind("，", 0, 52), quote.rfind("；", 0, 52))
            quote = (quote[:cut2 + 1] + "……") if cut2 >= 14 else (quote[:50] + "…")

    rating = str(item.get("rating", "")).strip()
    if rating in ("", "0", "0.0", "None"):
        rating = ""
    return title_cn, title_en, quote, holiday, rating


POSTER_HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                  "(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
    "Referer": "https://movie.douban.com/",
}

_POOL_CACHE = None


def _load_pool():
    global _POOL_CACHE
    if _POOL_CACHE is None:
        path = os.path.join(DATA_DIR, "calendar_pool.json")
        try:
            _POOL_CACHE = json.load(open(path, encoding="utf-8"))
        except Exception:
            _POOL_CACHE = []
    return _POOL_CACHE


def _image_ok(data):
    if not data or len(data) < 3000:
        return False
    try:
        im = Image.open(io.BytesIO(data))
        im.load()
        return im.width >= 80 and im.height >= 100
    except Exception:
        return False


def _upgrade_poster_url(url):
    """豆瓣海报小图升级为大图（l_ratio_poster），失败时仍会回退原图。"""
    for small in ("s_ratio_poster", "m_ratio_poster"):
        if small in url:
            return url.replace(small, "l_ratio_poster")
    return url


def _time_left(deadline, default):
    if deadline is None:
        return default
    return min(default, deadline - time.time())


def _download_poster(url, deadline=None):
    """下载并校验一张候选海报：升级大图 → 原图直连 → weserv 代理。
    受总时限 deadline（时间戳）约束；已确认 404 的图片 ID 不再浪费时间试代理。"""
    urls = []
    up = _upgrade_poster_url(url)
    if up != url:
        urls.append(up)
    urls.append(url)
    all_404 = True
    for u in urls:
        t = _time_left(deadline, 20)
        if t <= 2:
            return None
        try:
            data = http_get(u, headers=POSTER_HEADERS, timeout=t)
            if _image_ok(data):
                return data
            print(f"[warn] poster not an image: {u}", file=sys.stderr)
        except urllib.error.HTTPError as e:
            if e.code != 404:
                all_404 = False
            print(f"[warn] direct poster failed: {u} -> {e}", file=sys.stderr)
        except Exception as e:
            all_404 = False
            print(f"[warn] direct poster failed: {u} -> {e}", file=sys.stderr)
    if all_404:
        return None
    t = _time_left(deadline, 20)
    if t <= 2:
        return None
    try:
        prox = "https://images.weserv.nl/?url=" + urllib.parse.quote(up, safe="")
        data = http_get(prox, timeout=t)
        if _image_ok(data):
            return data
    except Exception as e:
        print(f"[warn] proxy poster failed: {url} -> {e}", file=sys.stderr)
    return None


def _pool_alternates(item):
    """同一部电影在豆瓣库里的其他海报地址（旧海报失效时经常还能找到可用图）。"""
    link = (item.get("link") or "").strip()
    title = str(item.get("title", "")).strip()
    cur = (item.get("image") or "").strip()
    out = []
    for it in _load_pool():
        if it is item:
            continue
        same_link = bool(link) and (it.get("link") or "").strip() == link
        same_title = bool(title) and str(it.get("title", "")).strip() == title
        if not (same_link or same_title):
            continue
        u = (it.get("image") or "").strip()
        if u and u != cur and u not in out:
            out.append(u)
    return out


def _imdb_poster_urls(title_cn, title_en):
    """IMDb 搜索建议接口兜底（m.media-amazon.com 可直连）。"""
    queries = []
    for q in (title_cn, title_en):
        q = re.sub(r"[。！？!?，,]+$", "", (q or "").strip())
        if q and q not in queries:
            queries.append(q)
    for q in queries[:2]:
        try:
            api = ("https://v3.sg.media-imdb.com/suggestion/x/"
                   + urllib.parse.quote(q, safe="") + ".json")
            res = json.loads(http_get(api, headers={"User-Agent": POSTER_HEADERS["User-Agent"]},
                                      timeout=12).decode("utf-8"))
        except Exception as e:
            print(f"[warn] imdb suggestion failed: {q} -> {e}", file=sys.stderr)
            continue
        for d in (res.get("d") or [])[:3]:
            img = (d.get("i") or {}).get("imageUrl")
            if img:
                return [img]
    return []


def fetch_poster(item, title_cn="", title_en=""):
    os.makedirs(POSTER_DIR, exist_ok=True)
    url = (item.get("image") or "").strip()
    key = hashlib.md5((url or item.get("link", "")).encode("utf-8")).hexdigest()
    cache_file = os.path.join(POSTER_DIR, f"{key}.jpg")
    if os.path.isfile(cache_file):
        try:
            if _image_ok(open(cache_file, "rb").read()):
                return ImageOps.autocontrast(Image.open(cache_file).convert("L"), cutoff=1)
        except Exception:
            pass
        print(f"[warn] cached poster invalid, refetch: {cache_file}", file=sys.stderr)

    data = None
    deadline = time.time() + 90  # 海报兜底总时限，避免坏链接把整次出图拖太久
    if url:
        data = _download_poster(url, deadline)
    if not data and time.time() < deadline:
        alts = _pool_alternates(item)
        if alts:
            print(f"[info] pool alternates: {len(alts)}", file=sys.stderr)
        for alt in alts[:3]:
            data = _download_poster(alt, deadline)
            if data:
                print(f"[info] poster fallback (pool): {alt}", file=sys.stderr)
                break
    if not data and time.time() < deadline:
        for alt in _imdb_poster_urls(title_cn or str(item.get("title", "")), title_en)[:1]:
            data = _download_poster(alt, deadline)
            if data:
                print(f"[info] poster fallback (imdb): {alt}", file=sys.stderr)
                break
    if data:
        try:
            im = Image.open(io.BytesIO(data)).convert("RGB")
            if im.width > 600:
                im = im.resize((600, max(1, round(im.height * 600 / im.width))),
                               Image.Resampling.LANCZOS)
            buf = io.BytesIO()
            im.save(buf, format="JPEG", quality=86)
            open(cache_file, "wb").write(buf.getvalue())
            data = buf.getvalue()
        except Exception:
            open(cache_file, "wb").write(data)
        return ImageOps.autocontrast(Image.open(io.BytesIO(data)).convert("L"), cutoff=1)

    # 海报彻底失败时的占位图
    ph = Image.new("L", (400, 380), 235)
    ImageDraw.Draw(ph).rectangle((0, 0, 399, 379), outline=100, width=2)
    return ph


def sky_from_cloud(cloud):
    if cloud < 25:
        return "晴", "sun"
    if cloud < 70:
        return "多云", "cloud_sun"
    return "阴", "cloud"


def fetch_weather(lat, lon, city, target_date=None):
    cache_file = os.path.join(DATA_DIR, "weather_cache.json")
    ds = target_date.isoformat() if target_date else dt.datetime.now(TZ_BJ).date().isoformat()
    url = (
        f"https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lon}"
        "&current=temperature_2m,relative_humidity_2m,weather_code,cloud_cover,apparent_temperature"
        "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,"
        "precipitation_sum,cloud_cover_mean"
        "&hourly=cloud_cover&timezone=Asia%2FShanghai"
        f"&start_date={ds}&end_date={ds}"
    )
    data = None
    stale = False
    try:
        data = json.loads(http_get(url, timeout=15).decode("utf-8"))
        os.makedirs(DATA_DIR, exist_ok=True)
        json.dump({"city": city, "fetched_at": dt.datetime.now(TZ_BJ).isoformat(), "data": data},
                  open(cache_file, "w", encoding="utf-8", newline="\n"), ensure_ascii=False)
    except Exception as e:
        print(f"[warn] weather fetch failed: {e}", file=sys.stderr)
        if os.path.isfile(cache_file):
            data = json.load(open(cache_file, encoding="utf-8"))["data"]
            stale = True

    if not data:
        return {"city": city, "label": "天气暂缺", "icon": "cloud", "tmin": "--", "tmax": "--",
                "rain_p": "--", "rain_mm": 0.0, "show_mm": False, "cloud": 0, "sky": "未知"}
    return interpret_weather(data, city, stale=stale)


def interpret_weather(data, city, stale=False):
    """把 Open-Meteo 原始数据解释成卡片展示用的字段（纯函数，便于测试）。"""
    d = data["daily"]
    current = data.get("current", {})
    code = int((d.get("weather_code") or [0])[0] or 0)
    tmax = round(d["temperature_2m_max"][0])
    tmin = round(d["temperature_2m_min"][0])
    rain_ps = d.get("precipitation_probability_max") or [0]
    rain_p = int(rain_ps[0]) if rain_ps and rain_ps[0] is not None else 0
    rain_mms = d.get("precipitation_sum") or [0]
    rain_mm = float((rain_mms[0] if rain_mms and rain_mms[0] is not None else 0) or 0)

    # 阴晴度：取白天 08:00–18:00 的平均云量（比只看正午某一小时稳定），
    # 缺失时退回日均 cloud_cover_mean，再退回实时 cloud_cover
    hourly = data.get("hourly", {})
    clouds = [c for c in (hourly.get("cloud_cover") or [])[:24] if c is not None]
    day_clouds = clouds[8:19]
    if day_clouds:
        cloud = sum(day_clouds) / len(day_clouds)
    elif d.get("cloud_cover_mean") and d["cloud_cover_mean"][0] is not None:
        cloud = d["cloud_cover_mean"][0]
    else:
        cloud = current.get("cloud_cover") or 0
    cloud = int(round(cloud))

    # 只有确有降水可能/雨量时才采用降水天气文案（避免「毛毛雨 + 降水 0%」自相矛盾）
    wet = code >= 51 and (rain_mm >= 0.5 or rain_p >= 30)
    if wet:
        label, icon = WMO_MAP.get(code, ("小雨", "rain"))
    else:
        label, icon = sky_from_cloud(cloud)
    sky = sky_from_cloud(cloud)[0]
    show_mm = rain_mm >= 0.1 and (wet or rain_mm >= 1.0)
    if stale:
        city = city + "(缓存)"
    return {"city": city, "label": label, "icon": icon, "tmin": tmin, "tmax": tmax,
            "rain_p": rain_p, "rain_mm": rain_mm, "show_mm": show_mm,
            "cloud": cloud, "sky": sky}


def wrap_cn(text, fnt, max_w, draw):
    lines, cur = [], ""
    for ch in text:
        test = cur + ch
        if draw.textlength(test, font=fnt) <= max_w or not cur:
            cur = test
        else:
            lines.append(cur)
            cur = ch
    if cur:
        lines.append(cur)
    return lines


def draw_weather_icon(draw, cx, cy, kind, r=20):
    if kind in ("sun", "cloud_sun"):
        if kind == "cloud_sun":
            cx -= 8
            cy -= 7
            r = int(r * 0.75)
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), outline=0, width=3)
        for i in range(8):
            a = math.pi * i / 4
            draw.line((cx + (r + 5) * math.cos(a), cy + (r + 5) * math.sin(a),
                       cx + (r + 10) * math.cos(a), cy + (r + 10) * math.sin(a)), fill=0, width=3)
    if kind in ("cloud", "cloud_sun", "rain"):
        ox = cx + 10 if kind == "cloud_sun" else cx
        oy = cy - 2 if kind == "rain" else (cy + 6 if kind == "cloud_sun" else cy)
        draw.ellipse((ox - 20, oy - 6, ox + 4, oy + 16), fill=255, outline=0, width=2)
        draw.ellipse((ox - 8, oy - 14, ox + 18, oy + 16), fill=255, outline=0, width=2)
        draw.rectangle((ox - 16, oy + 4, ox + 14, oy + 15), fill=255)
        draw.line((ox - 18, oy + 15, ox + 16, oy + 15), fill=0, width=3)
    if kind == "rain":
        for dx in (-12, 0, 12):
            draw.line((cx + dx, cy + 16, cx + dx - 4, cy + 26), fill=0, width=3)


def draw_weather_bar(img, w):
    dr = ImageDraw.Draw(img)
    y0 = 706
    dr.line((36, y0, W - 36, y0), fill=0, width=2)
    draw_weather_icon(dr, 68, y0 + 38, w["icon"], r=18)

    dr.text((106, y0 + 13), f"{w['city']} · {w['label']}", font=font_sans(22, True), fill=0)

    bx, by, bw = 356, y0 + 15, 202
    detail = f"{w['tmin']}° ~ {w['tmax']}°C   降水概率 {w['rain_p']}%"
    if w.get("show_mm"):
        detail += f" · {w['rain_mm']:.1f}mm"
    left_max = bx - 106 - 8
    f_d = font_sans(18)
    for size in (18, 17, 16, 15):
        f_d = font_sans(size)
        if dr.textlength(detail, font=f_d) <= left_max:
            break
    dr.text((106, y0 + 45 + (18 - f_d.size) // 2), detail, font=f_d, fill=40)

    dr.text((bx, by - 4), f"阴晴度  云量 {w['cloud']}%", font=font_sans(18), fill=0)
    tx, ty = bx, by + 29
    dr.rounded_rectangle((tx, ty, tx + bw, ty + 12), radius=6, outline=0, width=2)
    fill_w = int(bw * min(100, max(0, w["cloud"])) / 100)
    if fill_w > 4:
        dr.rounded_rectangle((tx + 2, ty + 2, tx + fill_w - 2, ty + 10), radius=4, fill=80)


def render(target_date, city, lat, lon, out_path):
    item, source = select_movie(target_date)
    title_cn, title_en, quote, holiday, rating = parse_entry(item)
    poster = fetch_poster(item, title_cn, title_en)
    weather = fetch_weather(lat, lon, city, target_date)

    img = Image.new("L", (W, H), 255)
    dr = ImageDraw.Draw(img)

    # 顶部日期栏
    dr.text((36, 18), str(target_date.day), font=font_serif(90), fill=0)
    dr.text((156, 36), f"{target_date.year}年{target_date.month}月", font=font_sans(21, True), fill=0)
    sub = WEEKDAYS[target_date.weekday()]
    dr.text((156, 70), sub, font=font_sans(17), fill=60)

    # 节日标签（来自豆瓣 comment 里的【元旦】等）
    sub_x = 156 + dr.textlength(sub, font=font_sans(17)) + 12
    if holiday and sub_x < 450:
        f_h = font_kai(16)
        hw = dr.textlength(holiday, font=f_h)
        dr.rounded_rectangle((sub_x, 68, sub_x + hw + 16, 94), radius=6, outline=60, width=1)
        dr.text((sub_x + 8, 70), holiday, font=f_h, fill=20)

    if rating:
        dr.rounded_rectangle((466, 36, 564, 80), radius=8, outline=0, width=2)
        f_r = font_sans(22, True)
        txt = f"★ {rating}"
        tw = dr.textlength(txt, font=f_r)
        dr.text((466 + (98 - tw) / 2, 45), txt, font=f_r, fill=0)
    dr.line((36, 120, W - 36, 120), fill=0, width=3)

    # 海报框（等比完整放入，不裁切）
    box_w, box_h = 528, 372
    p = poster.copy()
    p.thumbnail((box_w, box_h), Image.Resampling.LANCZOS)
    px = (W - p.width) // 2
    py = 136 + (box_h - p.height) // 2
    img.paste(p, (px, py))
    dr.rectangle((px - 1, py - 1, px + p.width, py + p.height), outline=130, width=1)

    # 片名（中英）与台词
    f_title = font_sans(22, True)
    if title_en and dr.textlength(title_cn, font=f_title) < 220:
        tw = dr.textlength(title_cn, font=f_title)
        dr.text(((W - tw) / 2, 516), title_cn, font=f_title, fill=0)
        t_en = title_en if len(title_en) <= 42 else title_en[:40] + "…"
        f_en = font_sans(14)
        ew = dr.textlength(t_en, font=f_en)
        dr.text(((W - ew) / 2, 546), t_en, font=f_en, fill=80)
        q_start_y = 574
    else:
        tw = dr.textlength(title_cn, font=f_title)
        dr.text(((W - tw) / 2, 520), title_cn, font=f_title, fill=0)
        q_start_y = 560

    is_en_quote = not has_cjk(quote)
    f_q = font_serif(24) if is_en_quote else font_kai(25)
    max_w = 500
    lines = wrap_cn(quote, f_q, max_w, dr)
    # 两行台词长短悬殊时，在靠近中部的标点处自然断行，避免拆词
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
        f_q = font_serif(21) if is_en_quote else font_kai(22)
        lines = wrap_cn(quote, f_q, max_w, dr)
    lines = lines[:3]
    lh = 35 if f_q.size >= 24 else 31
    qy = q_start_y
    for ln in lines:
        lw = dr.textlength(ln, font=f_q)
        dr.text(((W - lw) / 2, qy), ln, font=f_q, fill=0)
        qy += lh

    draw_weather_bar(img, weather)

    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    img.save(out_path, format="PNG", optimize=True)

    # 强制校验 8-bit 灰度 PNG（bit_depth=8, color_type=0）
    import struct
    with open(out_path, "rb") as f:
        head = f.read(26)
    bw, bh, bd, ct = struct.unpack(">IIBB", head[16:26])
    assert (bw, bh, bd, ct) == (600, 800, 8, 0), f"bad PNG format: {(bw, bh, bd, ct)}"

    status = {
        "date": target_date.isoformat(),
        "movie": title_cn,
        "rating": rating,
        "source": source,
        "quote": quote,
        "weather": (f"{city} {weather['label']} {weather['tmin']}~{weather['tmax']}C "
                    f"cloud={weather['cloud']}% rain={weather['rain_p']}% "
                    f"{weather.get('rain_mm', 0):.1f}mm"),
        "updated_at": dt.datetime.now(TZ_BJ).isoformat(),
    }
    json.dump(status, open(os.path.join(DOCS_DIR, "status.json"), "w", encoding="utf-8", newline="\n"),
              ensure_ascii=False, indent=2)
    print(json.dumps(status, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--date", default=None, help="YYYY-MM-DD，默认北京时间今天")
    ap.add_argument("--city", default="佛山")
    ap.add_argument("--lat", type=float, default=23.0218)
    ap.add_argument("--lon", type=float, default=113.1219)
    ap.add_argument("--out", default=os.path.join(DOCS_DIR, "today.png"))
    args = ap.parse_args()
    d = dt.date.fromisoformat(args.date) if args.date else dt.datetime.now(TZ_BJ).date()
    render(d, args.city, args.lat, args.lon, args.out)
