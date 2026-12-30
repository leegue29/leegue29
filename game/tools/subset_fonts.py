# -*- coding: utf-8 -*-
"""큰 가변 글꼴(TTF)에서 게임에 쓰는 글자만 남겨 assets/fonts/ 에 넣음 (Pillow 등 외부 도구 필요 없음).
글리프 번호는 그대로 두고 안 쓰는 글리프의 외곽선만 비움. cmap도 남긴 글자만 다시 써서 loc_check가 빠진 글자를 찾아낼 수 있음.
글꼴: Noto Sans KR / Noto Serif KR / Noto Sans SC (SIL OFL 1.1, 윈도우 11에 들어 있는 파일)
  python tools/subset_fonts.py
"""
import re, struct, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = Path("C:/Windows/Fonts")
OUT = ROOT / "assets/fonts"
FONTS = [("NotoSansKR-VF.ttf", "noto-sans-kr.ttf", "ko"), ("NotoSerifKR-VF.ttf", "noto-serif-kr.ttf", "ko"), ("NotoSansSC-VF.ttf", "noto-sans-sc.ttf", "zh")]
DROP = {"GSUB", "GPOS", "GDEF", "BASE", "vhea", "vmtx", "VVAR", "VORG", "DSIG", "kern"}


def wanted(kind):
    text = (ROOT / "localization/translations.csv").read_text(encoding="utf-8-sig")
    for p in list((ROOT / "scripts").rglob("*.gd")) + list((ROOT / "config").glob("*.json")):
        text += "".join(re.findall(r'"([^"\n]*)"', p.read_text(encoding="utf-8")))
    s = {ord(c) for c in text if ord(c) > 32} | set(range(32, 0x250)) | set(range(0x2010, 0x2040)) | set(range(0x2190, 0x21A0))
    s |= set(range(0x25A0, 0x2620)) | set(range(0x3000, 0x3020)) | set(range(0xFF01, 0xFF60))
    if kind == "ko":   # 자주 쓰는 한글 2350자는 모두 (번역이 조금 바뀌어도 다시 만들지 않게)
        for a in range(0xB0, 0xC9):
            for b in range(0xA1, 0xFF):
                try: s.add(ord(bytes([a, b]).decode("euc-kr")))
                except UnicodeDecodeError: pass
    return s


def read_cmap(d):
    n = struct.unpack(">H", d[2:4])[0]; m = {}
    for i in range(n):
        pid, eid, off = struct.unpack(">HHI", d[4 + i * 8:12 + i * 8]); fmt = struct.unpack(">H", d[off:off + 2])[0]
        if fmt == 12:
            for k in range(struct.unpack(">I", d[off + 12:off + 16])[0]):
                a, b, g = struct.unpack(">III", d[off + 16 + k * 12:off + 28 + k * 12])
                for c in range(a, b + 1): m[c] = g + c - a
            return m
    raise SystemExit("cmap 12가 없음")


def write_cmap(m):
    groups = []
    for c in sorted(m):
        if groups and groups[-1][1] == c - 1 and groups[-1][2] + c - groups[-1][0] == m[c]: groups[-1][1] = c
        else: groups.append([c, c, m[c]])
    sub = struct.pack(">HHIII", 12, 0, 16 + 12 * len(groups), 0, len(groups)) + b"".join(struct.pack(">III", *g) for g in groups)
    return struct.pack(">HHHHI", 0, 1, 3, 10, 12) + sub


def subset(src, dst, codes):
    d = src.read_bytes(); n = struct.unpack(">H", d[4:6])[0]; t = {}
    for i in range(n):
        tag, _, off, ln = struct.unpack(">4sIII", d[12 + i * 16:28 + i * 16]); t[tag.decode()] = d[off:off + ln]
    cm = {c: g for c, g in read_cmap(t["cmap"]).items() if c in codes}
    head = bytearray(t["head"]); num = struct.unpack(">H", t["maxp"][4:6])[0]
    long_loca = struct.unpack(">h", head[50:52])[0]
    loca = struct.unpack(">%dI" % (num + 1), t["loca"][:4 * num + 4]) if long_loca else [v * 2 for v in struct.unpack(">%dH" % (num + 1), t["loca"][:2 * num + 2])]
    glyf = t["glyf"]; keep = {0} | set(cm.values()); todo = list(keep)
    while todo:   # 조합 글리프가 부르는 조각도 남김
        g = todo.pop(); b = glyf[loca[g]:loca[g + 1]]
        if len(b) < 10 or struct.unpack(">h", b[:2])[0] >= 0: continue
        p = 10
        while True:
            fl, idx = struct.unpack(">HH", b[p:p + 4]); p += 4 + (4 if fl & 1 else 2) + (2 if fl & 8 else 4 if fl & 0x40 else 8 if fl & 0x80 else 0)
            if idx not in keep: keep.add(idx); todo.append(idx)
            if not fl & 0x20: break
    out = bytearray(); nl = []
    for g in range(num):
        nl.append(len(out))
        if g in keep:
            out += glyf[loca[g]:loca[g + 1]]; out += b"\0" * (-len(out) % 4)
    nl.append(len(out)); t["glyf"] = bytes(out); t["loca"] = struct.pack(">%dI" % (num + 1), *nl); head[50:52] = struct.pack(">h", 1)
    v = t["gvar"]; ax, sc, so, gc, fl, ao = struct.unpack(">HHIHHI", v[4:20])
    of = struct.unpack(">%dI" % (gc + 1), v[20:24 + 4 * gc]) if fl & 1 else [x * 2 for x in struct.unpack(">%dH" % (gc + 1), v[20:22 + 2 * gc])]
    data = bytearray(); no = []
    for g in range(gc):
        no.append(len(data))
        if g in keep:
            data += v[ao + of[g]:ao + of[g + 1]]; data += b"\0" * (-len(data) % 4)
    no.append(len(data)); shared = v[so:so + sc * ax * 2]; base = 20 + 4 * (gc + 1)
    t["gvar"] = v[:4] + struct.pack(">HHIHHI", ax, sc, base, gc, fl | 1, base + len(shared)) + struct.pack(">%dI" % (gc + 1), *no) + shared + bytes(data)
    t["cmap"] = write_cmap(cm); t["post"] = struct.pack(">I", 0x30000) + t["post"][4:32]
    for k in DROP: t.pop(k, None)
    head[8:12] = b"\0" * 4; t["head"] = bytes(head)
    tags = sorted(t); k = 1
    while k * 2 <= len(tags): k *= 2
    res = bytearray(struct.pack(">IHHHH", 0x10000, len(tags), k * 16, k.bit_length() - 1, len(tags) * 16 - k * 16)); pos = 12 + 16 * len(tags); body = bytearray()
    for tag in tags:
        b = t[tag]; pad = b + b"\0" * (-len(b) % 4); res += struct.pack(">4sIII", tag.encode(), sum(struct.unpack(">%dI" % (len(pad) // 4), pad)) & 0xFFFFFFFF, pos + len(body), len(b)); body += pad
    dst.write_bytes(bytes(res + body))
    print(dst.name, "%.1fMB" % (dst.stat().st_size / 1e6), "글자", len(cm), "없는 글자:", "".join(chr(c) for c in sorted(codes - set(cm)) if c > 0x2000 and not 0x2010 <= c < 0x2040)[:120])
    return t


if __name__ == "__main__":
    for s, o, kind in FONTS: tb = subset(SRC / s, OUT / o, wanted(kind))
    nm = tb["name"]; cnt, so = struct.unpack(">HH", nm[2:6])
    for i in range(cnt):
        p, e, l, nid, ln, off = struct.unpack(">HHHHHH", nm[6 + i * 12:18 + i * 12])
        if nid in (0, 13) and p == 3: print(nid, nm[so + off:so + off + ln].decode("utf-16-be")[:200])
