#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 Kindle 端 KUAL 扩展部署到 USB 盘，强制 LF 换行并确保 IMAGE_URL 正确。"""
import glob
import json
import os
import sys
import xml.etree.ElementTree as ET

BASE = os.path.dirname(os.path.abspath(__file__))
# 兼容两种摆放位置：仓库根目录（kindle/ 在同级）或外层目录（kindle/ 在 repo/ 下）
REPO_DIR = BASE if os.path.isdir(os.path.join(BASE, "kindle")) else os.path.join(BASE, "repo")
SRC_DIR = os.path.join(REPO_DIR, "kindle")
PY_DEFAULT_URL = "https://huangxiaoyao.github.io/kindle-calendar/today.png"


def detect_kindle_drive():
    candidates = []
    for letter in "DEFGHIJKLMNOPQRSTUVWXYZ":
        root = f"{letter}:\\"
        if not os.path.isdir(root):
            continue
        # Kindle U 盘根目录特征：有 documents 和 system 目录，或 volume 标记
        if os.path.isdir(os.path.join(root, "documents")) and (
            os.path.isdir(os.path.join(root, "system")) or os.path.isdir(os.path.join(root, "extensions"))
        ):
            candidates.append(root)
    return candidates


def normalize_lf(data_bytes):
    text = data_bytes.decode("utf-8-sig")
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    return text.encode("utf-8")


def main():
    print("=" * 52)
    print("  Kindle 豆瓣电影日历锁屏 · 一键部署")
    print("=" * 52)

    auto_yes = ("--yes" in sys.argv) or ("-y" in sys.argv)
    pos_args = [a for a in sys.argv[1:] if not a.startswith("-")]
    drive = pos_args[0].strip() if pos_args else None
    if drive:
        drive = drive.rstrip("\\/") + "\\"
        if not os.path.isdir(drive):
            print(f"错误：找不到盘符 {drive}，请确认 Kindle 已连接并开启 U 盘模式。")
            sys.exit(1)
    else:
        found = detect_kindle_drive()
        if not found:
            print("没有自动找到 Kindle U 盘。")
            inp = input("请手动输入 Kindle 盘符（例如 E:），或直接回车取消：").strip()
            if not inp:
                sys.exit(0)
            drive = inp.rstrip("\\/") + "\\"
            if not os.path.isdir(drive):
                print(f"错误：找不到 {drive}")
                sys.exit(1)
        elif len(found) == 1:
            drive = found[0]
            print(f"自动检测到 Kindle 磁盘：{drive}")
        else:
            print("检测到多个疑似设备：", found)
            inp = input("请输入 Kindle 盘符（例如 E:）：").strip()
            drive = inp.rstrip("\\/") + "\\"

    # 确认配置中的 IMAGE_URL（默认极狐 GitLab）
    cfg_src = os.path.join(SRC_DIR, "bin", "config.sh")
    cfg_text = normalize_lf(open(cfg_src, "rb").read()).decode("utf-8")
    cur_url = ""
    for ln in cfg_text.splitlines():
        if ln.startswith("IMAGE_URL="):
            cur_url = ln.split("=", 1)[1].strip().strip('"')

    print(f"\n默认图片下载地址：\n  {cur_url}")
    inp = "" if auto_yes else input("直接回车使用上面的默认地址；或粘贴新的完整图片地址（https:// 开头）：").strip()
    if inp and (inp.startswith("http://") or inp.startswith("https://")):
        img_url = inp
    else:
        img_url = cur_url

    print(f"最终图片下载地址：\n  {img_url}")

    root_dir = drive if drive.endswith("\\") else drive + "\\"
    dest_dir = os.path.join(root_dir, "extensions", "kindle-calendar")
    print(f"\n正在部署到：{dest_dir}")
    for root, dirs, files in os.walk(SRC_DIR):
        rel = os.path.relpath(root, SRC_DIR)
        out_root = dest_dir if rel == "." else os.path.join(dest_dir, rel)
        os.makedirs(out_root, exist_ok=True)
        for fn in files:
            src_p = os.path.join(root, fn)
            dst_p = os.path.join(out_root, fn)
            raw = open(src_p, "rb").read()
            if fn.endswith((".sh", ".json", ".xml", ".txt", ".md")):
                raw = normalize_lf(raw)
            if fn == "config.sh":
                txt = raw.decode("utf-8")
                lines = []
                replaced = False
                for ln in txt.splitlines():
                    if ln.startswith("IMAGE_URL="):
                        lines.append(f'IMAGE_URL="{img_url}"')
                        replaced = True
                    else:
                        lines.append(ln)
                if not replaced:
                    lines.insert(0, f'IMAGE_URL="{img_url}"')
                raw = ("\n".join(lines) + "\n").encode("utf-8")
            open(dst_p, "wb").write(raw)

    # 把 Top 50 离线精选卡片直接拷进 Kindle 根目录 kindle-calendar/top50/
    # 若本地没有散图目录（例如直接下载仓库 ZIP 的用户），自动从 docs/offline_top50.tar.gz 解压
    import shutil
    import tarfile
    import tempfile
    repo_root = REPO_DIR
    png_src = os.path.join(repo_root, "data", "top50_png")
    tmp_dir = None
    src_pngs = sorted(glob.glob(os.path.join(png_src, "*.png"))) if os.path.isdir(png_src) else []
    if len(src_pngs) < 50:
        pack_file = os.path.join(repo_root, "docs", "offline_top50.tar.gz")
        if os.path.isfile(pack_file):
            tmp_dir = tempfile.mkdtemp(prefix="kc_top50_")
            with tarfile.open(pack_file, "r:gz") as tf:
                tf.extractall(tmp_dir)
            png_src = tmp_dir
            print("本地无散图目录，已从离线压缩包 offline_top50.tar.gz 自动解压。")

    png_dst = os.path.join(root_dir, "kindle-calendar", "top50")
    if os.path.isdir(png_src):
        os.makedirs(png_dst, exist_ok=True)
        copied = 0
        for fn in sorted(os.listdir(png_src)):
            if fn.lower().endswith(".png"):
                with open(os.path.join(png_src, fn), "rb") as fi, \
                        open(os.path.join(png_dst, fn), "wb") as fo:
                    fo.write(fi.read())
                copied += 1
        print(f"离线 Top 50 图库已拷入：{png_dst}（共 {copied} 张，免联网每天轮换）")
    if tmp_dir:
        shutil.rmtree(tmp_dir, ignore_errors=True)

    # 校验 JSON / XML 可解析且无 CRLF
    json.load(open(os.path.join(dest_dir, "menu.json"), encoding="utf-8"))
    ET.parse(os.path.join(dest_dir, "config.xml"))
    for root, _, files in os.walk(dest_dir):
        for fn in files:
            p = os.path.join(root, fn)
            if fn.endswith((".sh", ".json", ".xml")):
                b = open(p, "rb").read()
                assert b"\r" not in b, f"CRLF remained in {p}"

    print("\n部署成功！所有脚本均已转为 UTF-8 (无 BOM) + LF 换行。")
    print("\n接下来在 Kindle 上操作（记得先安全弹出 USB）：")
    print("  1. 打开 KUAL → 「豆瓣电影日历锁屏」")
    print("  2. 点「恢复自动锁屏 (关防休眠)」（如果开了宝宝乐园防休眠，这步必须点）")
    print("  3. 点「立即联网更新今天 (含天气)」立即出在线图（脚本会自己开/关 Wi-Fi）")
    print("  4. 按电源键锁屏查看效果；确认满意后点「启动每日自动更新」")
    print("\n离线机制说明：")
    print("  - 已内置 50 张豆瓣 Top 50 经典电影卡，不开 Wi-Fi 也会每天自动轮换一张。")
    print("  - 联网拉取为「偷开 Wi-Fi」：脚本自己打开的 Wi-Fi，拉完（无论成败）会自动关回。")
    print("  - 在线失败后 2 小时内不再重复偷开 Wi-Fi，避免耗电。")
    print("\n想还原官方屏保：KUAL → 豆瓣电影日历锁屏 →「还原官方屏保并停止」")


if __name__ == "__main__":
    main()
