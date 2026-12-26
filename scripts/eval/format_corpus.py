#!/usr/bin/env python3
"""format_corpus.py — DEV-TIME ONLY generator of the multi-country format-coverage corpus (owner 2026-12-21:
"take more different types of cases in different countries and find out if all formats are able to read; is it really
asking a human for checking in case of parse fail or complex, scan image or handwriting? Put all types of files to it").

Everything is SYNTHETIC: fictional people, companies, case numbers and amounts. The app never runs this script; it writes
KalsmritikoshTests/Fixtures/FormatCorpus/ (files + manifest.json) that FormatCorpusTests ingests through the production
IngestCoordinator.

Tools used (all built into macOS or already installed for earlier fixture scripts — no new dependency):
  * Core Text through scripts/eval/format_corpus_render.swift (page pictures, born-digital / scanned / mixed / password
    PDFs, short videos) — Core Text shapes Devanagari and joins Arabic right-to-left; Pillow here has no complex-script
    layout (no raqm), so Pillow is used only to degrade, convert and assemble pictures.
  * textutil (.doc Word 97 binary, .odt, .rtf), sips (.heic), say + afconvert (speech), bsdtar (.7z), sqlite3 (python).
  * python-docx, openpyxl, python-pptx, xlwt, Pillow (already used by scripts/gen-legacy-fixtures.sh and others).
  * Hand-written containers where macOS has no writer: OLE2/CFB (.msg, .ppt, a password-protected .docx/.xlsx
    envelope), Matroska/WebM (EBML header + tracks), AVI (RIFF, Motion-JPEG + PCM), .ods, .epub, .emlx.
Not generatable here (recorded in the manifest as such): .mp3 (no MP3 encoder on macOS), .pst (no writer), .rar
(no writer; the existing licensed fixture KalsmritikoshTests/Fixtures/Archives/homebrew-container.rar is referenced),
.key/.pages/.numbers (needs driving Keynote/Pages/Numbers through Automation permission), .nsf (no writer).

Run:  python3 scripts/eval/format_corpus.py
"""

import io
import json
import os
import plistlib
import random
import shutil
import sqlite3
import struct
import subprocess
import sys
import tempfile
import zipfile
from email.message import EmailMessage
from email.utils import format_datetime
from datetime import datetime, timezone, timedelta

from PIL import Image, ImageFilter, ImageEnhance, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(REPO, "KalsmritikoshTests", "Fixtures", "FormatCorpus")
RENDER = os.path.join(HERE, "format_corpus_render.swift")
TMP = tempfile.mkdtemp(prefix="format-corpus-")
random.seed(20261221)

# ---------------------------------------------------------------------------------------------------------------------
# The seven countries. Each has a case reference (ASCII — the script-independent key), a title word in its own script
# that stands alone on a line (`title`), and a name inside a running sentence (`inline` — for CJK this is the test of
# whether search finds a word with no spaces around it).
# ---------------------------------------------------------------------------------------------------------------------
C = {
    "IN": dict(country="India", lang="hi", locale="hi-IN", voice="Lekha", rtl=False,
               ref="IN-4417", title="भुगतान", inline="सुनीता",
               lines=["भुगतान", "मामला संख्या IN-4417", "दिनांक: 14/03/2026",
                      "राजेश कुमार वर्मा ने सुनीता देवी को ₹1,25,000 का भुगतान किया।",
                      "Payment voucher IN-4417 dated 14/03/2026 for ₹1,25,000 (Rajesh Kumar Verma to Sunita Devi)."],
               speech="मामला संख्या चार चार एक सात। राजेश कुमार वर्मा ने सुनीता देवी को एक लाख पच्चीस हज़ार रुपये का भुगतान किया।",
               speech_key="भुगतान"),
    "DE": dict(country="Germany", lang="de", locale="de-DE", voice="Anna", rtl=False,
               ref="DE-5582", title="Überweisungsbeleg", inline="Schröder",
               lines=["Überweisungsbeleg", "Aktenzeichen DE-5582", "Datum: 03.02.2026",
                      "Herr Jürgen Müller überwies 4.750,00 € an die Bäckerei Schröder GmbH in Würzburg.",
                      "Grund: Rückzahlung der Kaution für die Wohnung in der Königstraße 12."],
               speech="Aktenzeichen D E fünf fünf acht zwei. Herr Jürgen Müller überwies viertausendsiebenhundertfünfzig Euro an die Bäckerei Schröder.",
               speech_key="Bäckerei"),
    "JP": dict(country="Japan", lang="ja", locale="ja-JP", voice="Kyoko", rtl=False,
               ref="JP-6613", title="請求書", inline="佐藤花子",
               lines=["請求書", "事件番号 JP-6613", "日付: 2026年3月5日",
                      "山田太郎は佐藤花子に¥350,000を支払った。",
                      "支払期限は2026年3月31日です。"],
               speech="事件番号ジェイピー六六一三。山田太郎は佐藤花子に三十五万円を支払いました。",
               speech_key="山田"),
    "BR": dict(country="Brazil", lang="pt", locale="pt-BR", voice="Luciana", rtl=False,
               ref="BR-7729", title="Comprovante de pagamento", inline="Conceição",
               lines=["Comprovante de pagamento", "Processo BR-7729", "Data: 21/04/2026",
                      "João Conceição pagou R$ 12.450,00 à Construtora Ribeirão Ltda.",
                      "Referente à reforma do apartamento em São Paulo."],
               speech="Processo B R sete sete dois nove. João Conceição pagou doze mil quatrocentos e cinquenta reais à Construtora Ribeirão.",
               speech_key="Construtora"),
    "CN": dict(country="China", lang="zh-Hans", locale="zh-CN", voice="Tingting", rtl=False,
               ref="CN-8834", title="付款凭证", inline="李娜",
               lines=["付款凭证", "案件编号 CN-8834", "日期：2026年6月18日",
                      "王伟向李娜支付了人民币¥86,000元。",
                      "付款用途：设备采购合同。"],
               speech="案件编号 C N 八八三四。王伟向李娜支付了人民币八万六千元。",
               speech_key="王伟"),
    "SA": dict(country="Saudi Arabia / UAE", lang="ar", locale="ar-SA", voice="Majed", rtl=True,
               ref="SA-9241", title="إيصال دفع", inline="العتيبي",
               lines=["إيصال دفع", "رقم القضية SA-9241", "التاريخ: 2026/07/09",
                      "دفع خالد العتيبي مبلغ 15,000 ريال سعودي إلى شركة النخيل للتجارة.",
                      "المبلغ بالأرقام العربية: ١٥٬٠٠٠ ريال."],
               speech="رقم القضية تسعة اثنان أربعة واحد. دفع خالد العتيبي خمسة عشر ألف ريال إلى شركة النخيل.",
               speech_key="النخيل"),
    "US": dict(country="United States / United Kingdom", lang="en", locale="en-US", voice="Samantha (English (US))", rtl=False,
               ref="US-3306", title="Remittance advice", inline="Thornbury",
               lines=["Remittance advice", "Case number US-3306", "Date: 03/14/2026",
                      "Margaret Thornbury paid $8,920.50 to Riverside Plumbing LLC of Dayton, Ohio.",
                      "UK office: Alistair Penhallow received £2,150.00 on 14 March 2026."],
               speech="Case number U S three three zero six. Margaret Thornbury paid eight thousand nine hundred and twenty dollars to Riverside Plumbing.",
               speech_key="Riverside"),
}

MANIFEST = []


def path(name):
    return os.path.join(OUT, name)


def add(file, fmt, cc, variant, expected_outcome, keys=None, note="", generated=True, human_check=None, phone=None):
    """One manifest row. `keys` = the texts that must be findable when the file is read. `expected_outcome` is one of:
    read | read+review (machine reading a person must check) | partly read+review | not read+reason | kept, not read."""
    c = C.get(cc, {})
    MANIFEST.append(dict(
        file=file, format=fmt, country=c.get("country", cc), countryCode=cc, language=c.get("lang", "mixed"),
        variant=variant, expectedKeys=keys if keys is not None else ([c["ref"], c["title"], c["inline"]] if c else []),
        expectedOutcome=expected_outcome,
        humanCheckExpected=human_check if human_check is not None else (expected_outcome != "read"),
        generated=generated, note=note, phoneKind=phone))


def write_text(name, text, encoding="utf-8", bom=False):
    with open(path(name), "wb") as f:
        if bom and encoding == "utf-16":
            f.write(text.encode("utf-16"))  # Python writes the BOM for "utf-16"
        else:
            f.write(text.encode(encoding))


def run(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if r.returncode != 0:
        raise SystemExit(f"FAILED {' '.join(cmd)}\n{r.stdout}\n{r.stderr}")
    return r.stdout


def render(jobs):
    spec = os.path.join(TMP, f"jobs-{random.randint(0, 1 << 30)}.json")
    with open(spec, "w") as f:
        json.dump(jobs, f, ensure_ascii=False)
    binary = os.path.join(TMP, "format_corpus_render")
    if not os.path.exists(binary):
        env = dict(os.environ, CLANG_MODULE_CACHE_PATH="/tmp/swiftmc")
        os.makedirs("/tmp/swiftmc", exist_ok=True)
        run(["xcrun", "swiftc", "-O", "-module-cache-path", "/tmp/swiftmc", "-parse-as-library", RENDER, "-o", binary], env=env)
    run([binary, spec])


# ---------------------------------------------------------------------------------------------------------------------
# Picture degradation (a phone photo of a page: rotated, low contrast, soft, noisy, JPEG).
# ---------------------------------------------------------------------------------------------------------------------
def photo_of(src_png, dst, rotate=0, contrast=1.0, blur=0.0, noise=0, quality=70, scale=1.0, fmt="JPEG"):
    im = Image.open(src_png).convert("RGB")
    if scale != 1.0:
        im = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
    if contrast != 1.0:
        im = ImageEnhance.Contrast(im).enhance(contrast)
    if blur:
        im = im.filter(ImageFilter.GaussianBlur(blur))
    if noise:
        px = im.load()
        for _ in range(im.width * im.height // 40):
            x, y = random.randrange(im.width), random.randrange(im.height)
            v = random.randint(-noise, noise)
            r, g, b = px[x, y]
            px[x, y] = (max(0, min(255, r + v)), max(0, min(255, g + v)), max(0, min(255, b + v)))
    if rotate:
        im = im.rotate(rotate, expand=True, fillcolor=(205, 200, 190))
    kw = dict(quality=quality) if fmt in ("JPEG", "WEBP") else {}
    im.save(dst, fmt, **kw)


def handwriting_wobble(src_png, dst):
    """Synthetic pen strokes: a gentle horizontal wave plus ink bleed, on top of a handwriting font."""
    im = Image.open(src_png).convert("L")
    w, h = im.size
    out = Image.new("L", (w, h), 255)
    import math
    for y in range(h):
        shift = int(4 * math.sin(y / 23.0))
        row = im.crop((0, y, w, y + 1))
        out.paste(row, (shift, y))
    out = out.filter(ImageFilter.GaussianBlur(0.8))
    out = ImageEnhance.Contrast(out).enhance(1.4)
    out.convert("RGB").save(dst, "PNG")


# ---------------------------------------------------------------------------------------------------------------------
# OLE2 / Compound File Binary writer (mini stream only: every stream < 4096 bytes) — a Python port of
# KalsmritikoshTests/Support/CFBFixtureWriter.swift.
# ---------------------------------------------------------------------------------------------------------------------
def cfb(nodes):
    """nodes: list of (name, bytes) for streams or (name, [children]) for storages."""
    SECT, MINI = 512, 64
    FATSECT, END, FREE = 0xFFFFFFFD, 0xFFFFFFFE, 0xFFFFFFFF
    entries = [dict(name="Root Entry", type=5, child=-1, right=-1, start=0, size=0)]
    mini = bytearray()

    def siblings(ns):
        if not ns:
            return -1
        idx = []
        for name, data in ns:
            if isinstance(data, (bytes, bytearray)):
                assert len(data) < 4096, name
                start = len(mini) // MINI
                mini.extend(data)
                if len(mini) % MINI:
                    mini.extend(b"\0" * (MINI - len(mini) % MINI))
                entries.append(dict(name=name, type=2, child=-1, right=-1, start=start, size=len(data)))
            else:
                entries.append(dict(name=name, type=1, child=-1, right=-1, start=0, size=0))
            idx.append(len(entries) - 1)
        for (name, data), i in zip(ns, idx):
            if not isinstance(data, (bytes, bytearray)):
                entries[i]["child"] = siblings(data)
        for a, b in zip(idx, idx[1:]):
            entries[a]["right"] = b
        return idx[0]

    entries[0]["child"] = siblings(nodes)
    import math
    dir_s = max(1, math.ceil(len(entries) / 4))
    mini_count = len(mini) // MINI
    mini_s = math.ceil(len(mini) / SECT)
    minifat_s = 0 if mini_count == 0 else math.ceil(mini_count * 4 / SECT)
    nonfat = dir_s + mini_s + minifat_s
    fat_s = 1
    while fat_s < math.ceil((fat_s + nonfat) / 128):
        fat_s += 1
    first_dir, first_mini = fat_s, fat_s + dir_s
    first_minifat = first_mini + mini_s
    total = fat_s + nonfat
    entries[0]["start"] = END if mini_s == 0 else first_mini
    entries[0]["size"] = len(mini)
    fat = [FREE] * (fat_s * 128)
    for s in range(fat_s):
        fat[s] = FATSECT

    def chain(start, count):
        if count <= 0:
            return
        for i in range(count - 1):
            fat[start + i] = start + i + 1
        fat[start + count - 1] = END
    chain(first_dir, dir_s); chain(first_mini, mini_s); chain(first_minifat, minifat_s)
    minifat = [FREE] * (minifat_s * 128)
    for e in entries:
        if e["type"] == 2:
            n = max(1, math.ceil(e["size"] / MINI))
            for i in range(n - 1):
                minifat[e["start"] + i] = e["start"] + i + 1
            minifat[e["start"] + n - 1] = END
    out = bytearray(512 + total * SECT)
    out[0:8] = bytes([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1])
    struct.pack_into("<HHHHH", out, 24, 0x3E, 3, 0xFFFE, 9, 6)
    struct.pack_into("<I", out, 40, 0)
    struct.pack_into("<II", out, 44, fat_s, first_dir)
    struct.pack_into("<I", out, 56, 4096)
    struct.pack_into("<II", out, 60, END if minifat_s == 0 else first_minifat, minifat_s)
    struct.pack_into("<II", out, 68, END, 0)
    for i in range(109):
        struct.pack_into("<I", out, 76 + i * 4, i if i < fat_s else FREE)
    off = lambda s: 512 + s * SECT
    for i, v in enumerate(fat):
        struct.pack_into("<I", out, off(0) + i * 4, v)
    for i, v in enumerate(minifat):
        struct.pack_into("<I", out, off(first_minifat) + i * 4, v)
    out[off(first_mini):off(first_mini) + len(mini)] = mini
    for k, e in enumerate(entries):
        base = off(first_dir) + k * 128
        name = e["name"][:31].encode("utf-16-le")
        out[base:base + len(name)] = name
        struct.pack_into("<H", out, base + 64, len(name) + 2)
        out[base + 66] = e["type"]; out[base + 67] = 1
        struct.pack_into("<iii", out, base + 68, -1, e["right"], e["child"])
        struct.pack_into("<I", out, base + 116, e["start"])
        struct.pack_into("<Q", out, base + 120, e["size"])
    return bytes(out)


def msg_bytes(subject, sender, sender_email, to, body, attachments=()):
    u = lambda pid, s: (f"__substg1.0_{pid:04X}001F", s.encode("utf-16-le"))
    b = lambda pid, d: (f"__substg1.0_{pid:04X}0102", d)
    nodes = [u(0x0037, subject), u(0x0C1A, sender), u(0x0C1F, sender_email), u(0x5D01, sender_email),
             u(0x0E04, to), u(0x1000, body), ("__properties_version1.0", b"\0" * 32)]
    for i, (fname, data) in enumerate(attachments):
        nodes.append((f"__attach_version1.0_#{i:08X}", [u(0x3707, fname), u(0x3704, fname[:12]), b(0x3701, data),
                                                         ("__properties_version1.0", b"\0" * 8)]))
    return cfb(nodes)


def ppt_bytes(slides):
    """A minimal 'PowerPoint Document' record stream: SlideListWithText holding per slide a SlidePersistAtom, then a
    title (TextHeaderAtom 0) and a body (TextHeaderAtom 1) as TextCharsAtom (UTF-16)."""
    def rec(ver_inst, rtype, payload):
        return struct.pack("<HHI", ver_inst, rtype, len(payload)) + payload
    inner = b""
    for i, (title, body) in enumerate(slides):
        inner += rec(0, 0x03F3, struct.pack("<IIiII", 0, 0, 0, 256 + i, 0))
        inner += rec(0, 0x0F9F, struct.pack("<I", 0)) + rec(0, 0x0FA0, title.encode("utf-16-le"))
        inner += rec(0, 0x0F9F, struct.pack("<I", 1)) + rec(0, 0x0FA0, body.encode("utf-16-le"))
    slwt = rec(0x000F, 0x0FF0, inner)
    doc = rec(0x000F, 0x03E8, slwt)
    current_user = struct.pack("<IIIHHBBH", 20, 0x0, 0, 8, 0, 3, 0, 0)
    return cfb([("Current User", current_user), ("PowerPoint Document", doc)])


def encrypted_office_envelope():
    """The OLE2 envelope Office writes around a password-protected .docx/.xlsx: EncryptionInfo (agile, XML descriptor)
    and EncryptedPackage (here random bytes — without the password the content is unreadable either way)."""
    info = struct.pack("<HHI", 4, 4, 0x40) + (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<encryption xmlns="http://schemas.microsoft.com/office/2006/encryption">'
        '<keyData saltSize="16" blockSize="16" keyBits="256" hashSize="64" cipherAlgorithm="AES" cipherChaining="ChainingModeCBC" hashAlgorithm="SHA512" saltValue="AAAAAAAAAAAAAAAAAAAAAA=="/>'
        '</encryption>').encode()
    package = struct.pack("<Q", 2048) + bytes(random.getrandbits(8) for _ in range(2048))
    return cfb([("EncryptionInfo", info), ("EncryptedPackage", package),
                ("\x06DataSpaces", [("Version", b"\x3c\x00\x00\x00" + "Microsoft.Container.DataSpaces".encode("utf-16-le") + b"\x01\x00\x00\x00" * 3)])])


# ---------------------------------------------------------------------------------------------------------------------
# Hand-made media containers.
# ---------------------------------------------------------------------------------------------------------------------
def ebml_id(i):
    return i.to_bytes((i.bit_length() + 7) // 8, "big")


def ebml_size(n):
    for length in range(1, 9):
        if n < (1 << (7 * length)) - 1:
            return ((1 << (7 * length)) | n).to_bytes(length, "big")
    raise ValueError


def ebml(i, payload):
    return ebml_id(i) + ebml_size(len(payload)) + payload


def uint(n):
    return n.to_bytes(max(1, (n.bit_length() + 7) // 8), "big")


def matroska(doc_type, seconds, title):
    header = ebml(0x1A45DFA3, ebml(0x4286, uint(1)) + ebml(0x42F7, uint(1)) + ebml(0x42F2, uint(4)) + ebml(0x42F3, uint(8))
                  + ebml(0x4282, doc_type.encode()) + ebml(0x4287, uint(4)) + ebml(0x4285, uint(2)))
    info = ebml(0x1549A966, ebml(0x2AD7B1, uint(1000000)) + ebml(0x4489, struct.pack(">d", seconds * 1000.0))
                + ebml(0x7BA9, title.encode()) + ebml(0x4D80, b"format_corpus") + ebml(0x5741, b"format_corpus"))
    vcodec = b"V_VP9" if doc_type == "webm" else b"V_MPEG4/ISO/AVC"
    acodec = b"A_OPUS" if doc_type == "webm" else b"A_AAC"
    video = ebml(0xAE, ebml(0xD7, uint(1)) + ebml(0x73C5, uint(1)) + ebml(0x83, uint(1)) + ebml(0x86, vcodec)
                 + ebml(0xE0, ebml(0xB0, uint(640)) + ebml(0xBA, uint(360))))
    audio = ebml(0xAE, ebml(0xD7, uint(2)) + ebml(0x73C5, uint(2)) + ebml(0x83, uint(2)) + ebml(0x86, acodec)
                 + ebml(0xE1, ebml(0xB5, struct.pack(">f", 48000.0)) + ebml(0x9F, uint(1))))
    tracks = ebml(0x1654AE6B, video + audio)
    segment = ebml(0x18538067, info + tracks)
    return header + segment


def avi_mjpeg_pcm(jpeg_frames, fps, wav_path):
    """A RIFF AVI: one Motion-JPEG video stream and one 16-bit PCM audio stream (from a WAV file)."""
    import wave
    with wave.open(wav_path) as w:
        ch, sw, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        pcm = w.readframes(n)
    width, height = Image.open(io.BytesIO(jpeg_frames[0])).size

    def chunk(fourcc, data):
        pad = b"\0" if len(data) % 2 else b""
        return fourcc + struct.pack("<I", len(data)) + data + pad

    def lst(fourcc, data):
        return b"LIST" + struct.pack("<I", len(data) + 4) + fourcc + data
    usec = int(1_000_000 / fps)
    avih = struct.pack("<IIIIIIIIII4I", usec, 0, 0, 0x10, len(jpeg_frames), 0, 2, 0, width, height, 0, 0, 0, 0)
    vstrh = b"vids" + b"MJPG" + struct.pack("<IHHIIIIIIIIhhhh", 0, 0, 0, 0, 1, fps, 0, len(jpeg_frames), 0, 0xFFFFFFFF, 0, 0, 0, width, height)
    vstrf = struct.pack("<IiiHH4sIiiII", 40, width, height, 1, 24, b"MJPG", width * height * 3, 0, 0, 0, 0)
    block = ch * sw
    astrh = b"auds" + b"\0\0\0\0" + struct.pack("<IHHIIIIIIIIhhhh", 0, 0, 0, 0, 1, rate, 0, len(pcm) // block, 0, 0xFFFFFFFF, block, 0, 0, 0, 0)
    astrf = struct.pack("<HHIIHH", 1, ch, rate, rate * block, block, sw * 8)
    hdrl = lst(b"hdrl", chunk(b"avih", avih) + lst(b"strl", chunk(b"strh", vstrh) + chunk(b"strf", vstrf))
               + lst(b"strl", chunk(b"strh", astrh) + chunk(b"strf", astrf)))
    movi_data = b""
    index = b""
    offset = 4
    per_frame = len(pcm) // max(1, len(jpeg_frames))
    per_frame -= per_frame % block
    for i, jpg in enumerate(jpeg_frames):
        c = chunk(b"00dc", jpg)
        index += b"00dc" + struct.pack("<III", 0x10, offset, len(jpg))
        movi_data += c; offset += len(c)
        a = pcm[i * per_frame:(i + 1) * per_frame] if i < len(jpeg_frames) - 1 else pcm[i * per_frame:]
        c = chunk(b"01wb", a)
        index += b"01wb" + struct.pack("<III", 0x10, offset, len(a))
        movi_data += c; offset += len(c)
    body = b"AVI " + hdrl + lst(b"movi", movi_data) + chunk(b"idx1", index)
    return b"RIFF" + struct.pack("<I", len(body)) + body


# ---------------------------------------------------------------------------------------------------------------------
def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    eng = C["US"]

    # ---- 1. Pictures of pages (Core Text) and born-digital / password / mixed PDFs --------------------------------
    jobs = []
    for cc, c in C.items():
        jobs.append(dict(kind="png", out=os.path.join(TMP, f"{cc}-page.png"), lines=c["lines"], rtl=c["rtl"], size=40))
        jobs.append(dict(kind="pdf", out=path(f"{cc}-native.pdf"), lines=c["lines"], rtl=c["rtl"], size=14))
    # handwriting (Latin scripts have macOS handwriting fonts; Bradley Hand / Noteworthy)
    jobs.append(dict(kind="png", out=os.path.join(TMP, "US-hand.png"), lines=["Witness note - case US-3306",
                     "I saw Margaret Thornbury hand over the cheque", "on 14 March 2026 at about 4 pm.", "Signed: D. Okafor"],
                     font="BradleyHandITCTT-Bold", size=54))
    jobs.append(dict(kind="png", out=os.path.join(TMP, "DE-hand.png"), lines=["Notiz zum Aktenzeichen DE-5582",
                     "Herr Müller hat die Kaution am 03.02.2026", "persönlich überwiesen.  gez. K. Weiß"],
                     font="Noteworthy-Light", size=54))
    jobs.append(dict(kind="png", out=os.path.join(TMP, "BR-hand.png"), lines=["Recado - processo BR-7729",
                     "O Sr. Conceição pagou a construtora", "em 21/04/2026.  Ass.: M. Araújo"], font="Noteworthy-Light", size=54))
    # password PDF, mixed PDF, a 62-page register scan
    jobs.append(dict(kind="pdf", out=path("DE-password.pdf"), lines=C["DE"]["lines"], size=14, password="Kalsmriti-2026"))
    jobs.append(dict(kind="pdf", out=path("US-password.pdf"), lines=eng["lines"], size=14, password="corpus-pass"))
    jobs.append(dict(kind="pdfmix", out=path("IN-mixed-native-and-scan.pdf"),
                     pages=[["Exhibit B - native page", "Case IN-4417 cover sheet", "Prepared 15/03/2026 by the Mumbai office."],
                            ["Scanned annexure", "Receipt R-5531 for ₹48,200 paid by Sunita Devi", "Received 16/03/2026"]],
                     size=40))
    jobs.append(dict(kind="pdfimg", out=path("US-scan-62-pages.pdf"),
                     pages=[["SYNTHETIC LAND REGISTER", f"Register entry {81000 + n}", f"Page {n} of 62", "Case US-3306"] for n in range(1, 63)],
                     size=60, width=827, height=1169, jpegQuality=0.45))
    jobs.append(dict(kind="png", out=os.path.join(TMP, "US-strip.png"), lines=["Dispatch code 873142"], size=30, width=600, height=60))
    jobs.append(dict(kind="png", out=os.path.join(TMP, "blank.png"), lines=[], size=30))
    # TIFF frames
    jobs.append(dict(kind="png", out=os.path.join(TMP, "tiff-1.png"), lines=["Fax page 1 of 2", "Case DE-5582", "Kaution 4.750,00 €"], size=48))
    jobs.append(dict(kind="png", out=os.path.join(TMP, "tiff-2.png"), lines=["Fax page 2 of 2", "Empfänger: Bäckerei Schröder", "Bestätigung R-9917"], size=48))
    jobs.append(dict(kind="png", out=os.path.join(TMP, "embedded.png"), lines=["Picture inside the document", "Hidden reference PIC-4040"], size=44, width=900, height=400))
    render(jobs)

    # ---- 2. Degraded copies: scans, phone photos, handwriting ---------------------------------------------------
    for cc, c in C.items():
        src = os.path.join(TMP, f"{cc}-page.png")
        # a clean scan as a picture-only PDF
        scan = os.path.join(TMP, f"{cc}-scan.jpg")
        photo_of(src, scan, contrast=0.95, noise=12, quality=60, scale=0.8)
        # phone photo: rotated 4 degrees, low contrast, soft
        photo_of(src, path(f"{cc}-photo-rotated-lowcontrast.jpg"), rotate=4, contrast=0.45, blur=1.0, noise=20, quality=55, scale=0.75)
        add(f"{cc}-photo-rotated-lowcontrast.jpg", "jpg", cc, "phone photo (rotated 4°, low contrast, blurred)", "read+review", phone="photo")
        add(f"{cc}-native.pdf", "pdf", cc, "born-digital PDF", "read", phone="file")
    render([dict(kind="pdfimg", out=path(f"{cc}-scan.pdf"), images=[os.path.join(TMP, f"{cc}-scan.jpg")], jpegQuality=0.6) for cc in C])
    for cc in C:
        add(f"{cc}-scan.pdf", "pdf", cc, "image-only scanned PDF", "read+review", phone="scan")
    for cc, font in [("US", "Bradley Hand"), ("DE", "Noteworthy"), ("BR", "Noteworthy")]:
        handwriting_wobble(os.path.join(TMP, f"{cc}-hand.png"), path(f"{cc}-handwriting.png"))
    add("US-handwriting.png", "png", "US", "handwriting (Bradley Hand + synthetic pen wobble)", "partly read+review",
        keys=["US-3306", "Thornbury", "cheque"], phone="photo")
    add("DE-handwriting.png", "png", "DE", "handwriting (Noteworthy + wobble), umlauts", "partly read+review",
        keys=["DE-5582", "Müller", "Kaution"], phone="photo")
    photo_of(os.path.join(TMP, "BR-hand.png"), os.path.join(TMP, "BR-hand.jpg"), contrast=0.9, noise=10, quality=60)
    handwriting_wobble(os.path.join(TMP, "BR-hand.png"), os.path.join(TMP, "BR-hand-w.png"))
    render([dict(kind="pdfimg", out=path("BR-handwriting-scan.pdf"), images=[os.path.join(TMP, "BR-hand-w.png")], jpegQuality=0.6)])
    add("BR-handwriting-scan.pdf", "pdf", "BR", "handwritten note scanned to PDF", "partly read+review",
        keys=["BR-7729", "Conceição", "construtora"], phone="scan")
    add("DE-password.pdf", "pdf", "DE", "password-protected PDF (user password)", "not read+reason",
        note="password Kalsmriti-2026", phone="file")
    add("US-password.pdf", "pdf", "US", "password-protected PDF (user password)", "not read+reason", note="password corpus-pass", phone="file")
    add("IN-mixed-native-and-scan.pdf", "pdf", "IN", "page 1 born-digital, page 2 scan", "partly read+review",
        keys=["IN-4417", "R-5531", "Sunita"], phone="file")
    add("US-scan-62-pages.pdf", "pdf", "US", "62-page image-only register scan", "read+review",
        keys=["81001", "81041", "81062"], phone="scan")

    # ---- pictures in every format ---------------------------------------------------------------------------------
    Image.open(os.path.join(TMP, "IN-page.png")).convert("RGB").save(path("IN-page.png"))
    add("IN-page.png", "png", "IN", "clean page picture (Devanagari + English)", "read+review", phone="photo")
    Image.open(os.path.join(TMP, "SA-page.png")).convert("RGB").save(path("SA-page.png"))
    add("SA-page.png", "png", "SA", "clean page picture (Arabic, right-to-left)", "read+review", phone="photo")
    Image.open(os.path.join(TMP, "JP-page.png")).convert("RGB").save(path("JP-page.webp"), "WEBP", quality=70)
    add("JP-page.webp", "webp", "JP", "clean page picture (Japanese)", "read+review", phone="photo")
    Image.open(os.path.join(TMP, "CN-page.png")).convert("RGB").save(path("CN-page.gif"))
    add("CN-page.gif", "gif", "CN", "page picture saved as GIF (Simplified Chinese)", "read+review", phone="photo")
    bmp = Image.open(os.path.join(TMP, "BR-page.png")).convert("L")
    bmp.resize((bmp.width * 2 // 3, bmp.height * 2 // 3), Image.LANCZOS).save(path("BR-page.bmp"))
    add("BR-page.bmp", "bmp", "BR", "page picture saved as BMP (Portuguese)", "read+review", phone="photo")
    run(["sips", "-s", "format", "heic", os.path.join(TMP, "DE-page.png"), "--out", path("DE-page.heic")])
    add("DE-page.heic", "heic", "DE", "HEIC photo of a page (German)", "read+review", phone="photo")
    frames = [Image.open(os.path.join(TMP, f"tiff-{i}.png")).convert("L") for i in (1, 2)]
    frames[0].save(path("DE-fax-2-frames.tiff"), save_all=True, append_images=frames[1:], compression="tiff_lzw")
    add("DE-fax-2-frames.tiff", "tiff", "DE", "two-frame TIFF fax", "read+review", keys=["DE-5582", "Schröder", "R-9917"], phone="scan")
    Image.open(os.path.join(TMP, "US-strip.png")).convert("RGB").save(path("US-narrow-strip.png"))
    add("US-narrow-strip.png", "png", "US", "narrow 600x60 strip (below the default size threshold)", "partly read+review",
        keys=["873142"], phone="photo")
    Image.open(os.path.join(TMP, "blank.png")).convert("RGB").save(path("US-blank-page.png"))
    add("US-blank-page.png", "png", "US", "blank page (no text at all)", "not read+reason", keys=[], phone="photo")
    run(["sips", "-r", "90", path("US-photo-rotated-lowcontrast.jpg"), "--out", path("US-photo-sideways.jpg")])
    add("US-photo-sideways.jpg", "jpg", "US", "photo turned 90° (sideways)", "read+review", phone="photo")

    # ---- 3. Office documents -----------------------------------------------------------------------------------------
    import docx
    from docx.shared import Inches
    for cc, c in C.items():
        d = docx.Document()
        d.add_heading(c["lines"][0], 1)
        for line in c["lines"][1:]:
            p = d.add_paragraph(line)
            if c["rtl"]:
                p.paragraph_format.alignment = 2
        d.save(path(f"{cc}-letter.docx"))
        add(f"{cc}-letter.docx", "docx", cc, "Word document", "read", phone="file")
    d = docx.Document()
    d.add_paragraph("Kautionsrückzahlung DE-5582 — siehe Bild unten.")
    d.add_picture(os.path.join(TMP, "embedded.png"), width=Inches(4))
    d.save(path("DE-word-with-picture.docx"))
    add("DE-word-with-picture.docx", "docx", "DE", "Word file whose key text is only inside an embedded picture",
        "partly read+review", keys=["DE-5582", "PIC-4040"], note="PIC-4040 is only in the picture", phone="file")

    import openpyxl
    from openpyxl.drawing.image import Image as XLImage
    wb = openpyxl.Workbook(); ws = wb.active; ws.title = "Pagamentos"
    ws.append(["Processo", "Data", "Pagador", "Valor (R$)"])
    ws.append(["BR-7729", "21/04/2026", "João Conceição", 12450.00])
    ws.append(["BR-7729", "22/04/2026", "Construtora Ribeirão", 3100.50])
    ws.append(["Total", "", "", "=SUM(D2:D3)"])
    ws["F1"] = "Comprovante de pagamento"
    wb.save(path("BR-ledger-formulas.xlsx"))
    add("BR-ledger-formulas.xlsx", "xlsx", "BR", "spreadsheet with a SUM formula (no cached value)", "read",
        keys=["BR-7729", "Comprovante", "Conceição", "15550.5"], note="15550.5 is the formula result; openpyxl writes no cached value")
    wb = openpyxl.Workbook(); ws = wb.active; ws.title = "Kaution"
    ws.append(["Aktenzeichen", "Datum", "Betrag"]); ws.append(["DE-5582", "03.02.2026", "4.750,00 €"])
    ws.add_image(XLImage(os.path.join(TMP, "embedded.png")), "E2")
    wb.save(path("DE-sheet-with-picture.xlsx"))
    add("DE-sheet-with-picture.xlsx", "xlsx", "DE", "spreadsheet with an embedded picture holding text", "partly read+review",
        keys=["DE-5582", "PIC-4040"], note="PIC-4040 is only in the picture")

    import xlwt
    for cc in ("US", "DE"):
        c = C[cc]
        book = xlwt.Workbook(encoding="utf-8"); sh = book.add_sheet("Sheet1")
        for r, line in enumerate(c["lines"]):
            sh.write(r, 0, line)
        sh.write(len(c["lines"]), 0, 8920.5 if cc == "US" else 4750.0)
        book.save(path(f"{cc}-legacy.xls"))
        add(f"{cc}-legacy.xls", "xls", cc, "legacy Excel 97 (BIFF8) workbook", "read")

    from pptx import Presentation
    from pptx.util import Inches as PI
    for cc in ("JP", "SA"):
        c = C[cc]
        prs = Presentation()
        s = prs.slides.add_slide(prs.slide_layouts[1])
        s.shapes.title.text = c["lines"][0]
        s.placeholders[1].text = "\n".join(c["lines"][1:])
        prs.save(path(f"{cc}-slides.pptx"))
        add(f"{cc}-slides.pptx", "pptx", cc, "PowerPoint presentation", "read")
    prs = Presentation(); s = prs.slides.add_slide(prs.slide_layouts[5]); s.shapes.title.text = "請求書 JP-6613 — 添付画像"
    s.shapes.add_picture(os.path.join(TMP, "embedded.png"), PI(1), PI(2), width=PI(6))
    prs.save(path("JP-slides-with-picture.pptx"))
    add("JP-slides-with-picture.pptx", "pptx", "JP", "slide whose key text is only in a picture", "partly read+review",
        keys=["JP-6613", "PIC-4040"], note="PIC-4040 is only in the picture")
    with open(path("US-legacy.ppt"), "wb") as f:
        f.write(ppt_bytes([("Remittance advice", "Case number US-3306. Margaret Thornbury paid $8,920.50 to Riverside Plumbing LLC."),
                           ("Follow-up", "UK office: Alistair Penhallow received £2,150.00.")]))
    add("US-legacy.ppt", "ppt", "US", "legacy PowerPoint 97 (hand-built OLE2 record stream)", "read",
        keys=["US-3306", "Thornbury", "Penhallow"], note="synthetic minimal record stream, not written by PowerPoint")

    # textutil: Word 97 .doc, .odt, .rtf
    for cc, fmt in [("IN", "doc"), ("DE", "doc"), ("BR", "odt"), ("DE", "rtf"), ("JP", "rtf"), ("SA", "doc")]:
        c = C[cc]
        src = os.path.join(TMP, f"{cc}-{fmt}.txt")
        with open(src, "w", encoding="utf-8") as f:
            f.write("\n".join(c["lines"]) + "\n")
        name = f"{cc}-textutil.{fmt}"
        run(["textutil", "-convert", fmt, "-inputencoding", "UTF-8", src, "-output", path(name)])
        add(name, fmt, cc, {"doc": "legacy Word 97 .doc (textutil)", "odt": "OpenDocument text (textutil)", "rtf": "RTF (textutil)"}[fmt], "read")

    # ods + epub by hand
    ods_content = ('<?xml version="1.0" encoding="UTF-8"?><office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
                   'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" office:version="1.2">'
                   '<office:body><office:spreadsheet><table:table table:name="Pagamentos">'
                   + "".join(f'<table:table-row><table:table-cell office:value-type="string"><text:p>{l}</text:p></table:table-cell></table:table-row>' for l in C["BR"]["lines"])
                   + '</table:table></office:spreadsheet></office:body></office:document-content>')
    with zipfile.ZipFile(path("BR-planilha.ods"), "w") as z:
        z.writestr(zipfile.ZipInfo("mimetype"), "application/vnd.oasis.opendocument.spreadsheet")
        z.writestr("content.xml", ods_content)
        z.writestr("META-INF/manifest.xml", '<?xml version="1.0" encoding="UTF-8"?><manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0">'
                   '<manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.spreadsheet"/>'
                   '<manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/></manifest:manifest>')
    add("BR-planilha.ods", "ods", "BR", "OpenDocument spreadsheet (hand-built)", "read")
    with zipfile.ZipFile(path("CN-book.epub"), "w") as z:
        z.writestr(zipfile.ZipInfo("mimetype"), "application/epub+zip")
        z.writestr("META-INF/container.xml", '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
                   '<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>')
        z.writestr("OEBPS/content.opf", '<?xml version="1.0" encoding="UTF-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">'
                   '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">CN-8834</dc:identifier><dc:title>付款凭证</dc:title><dc:language>zh-CN</dc:language></metadata>'
                   '<manifest><item id="c1" href="c1.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="c1"/></spine></package>')
        z.writestr("OEBPS/c1.xhtml", '<?xml version="1.0" encoding="UTF-8"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>付款凭证</title></head><body>'
                   + "".join(f"<p>{l}</p>" for l in C["CN"]["lines"]) + "</body></html>")
    add("CN-book.epub", "epub", "CN", "EPUB 3 book (hand-built)", "read")

    # ---- 4. Plain and structured text -----------------------------------------------------------------------------
    for cc, c in C.items():
        write_text(f"{cc}-note.txt", "\n".join(c["lines"]) + "\n")
        add(f"{cc}-note.txt", "txt", cc, "UTF-8 text", "read", phone="file")
    write_text("SA-note-utf16.txt", "\n".join(C["SA"]["lines"]) + "\n", encoding="utf-16", bom=True)
    add("SA-note-utf16.txt", "txt", "SA", "UTF-16 text with BOM (Arabic)", "read", phone="file")
    write_text("JP-register-shiftjis.csv", "事件番号,日付,金額\nJP-6613,2026年3月5日,350000\n請求書,佐藤花子,山田太郎\n", encoding="shift_jis")
    add("JP-register-shiftjis.csv", "csv", "JP", "CSV in Shift_JIS (legacy Japanese encoding)", "read", keys=["JP-6613", "請求書", "佐藤花子"])
    write_text("DE-buchung-cp1252.csv", "Aktenzeichen;Datum;Betrag;Empfänger\nDE-5582;03.02.2026;4.750,00 €;Bäckerei Schröder\nÜberweisungsbeleg;;;\n", encoding="cp1252")
    add("DE-buchung-cp1252.csv", "csv", "DE", "CSV in Windows-1252, semicolon-separated, € and umlauts", "read",
        keys=["DE-5582", "Überweisungsbeleg", "Schröder"])
    write_text("IN-payments.csv", "Case,Date,Payer,Payee,Amount\nIN-4417,14/03/2026,राजेश कुमार वर्मा,सुनीता देवी,\"₹1,25,000\"\nभुगतान,,,,\n")
    add("IN-payments.csv", "csv", "IN", "UTF-8 CSV with Devanagari and ₹ (Indian digit grouping)", "read")
    write_text("CN-payments.csv", "案件编号,日期,付款人,收款人,金额\nCN-8834,2026年6月18日,王伟,李娜,86000\n付款凭证,,,,\n")
    add("CN-payments.csv", "csv", "CN", "UTF-8 CSV (Simplified Chinese)", "read")
    for cc in ("CN", "SA"):
        c = C[cc]
        direction = ' dir="rtl" lang="ar"' if c["rtl"] else ' lang="zh-CN"'
        write_text(f"{cc}-page.html", f"<!doctype html><html{direction}><head><meta charset='utf-8'><title>{c['title']}</title></head><body>"
                   + "".join(f"<p>{l}</p>" for l in c["lines"]) + "<script>var hidden='NOT-CONTENT-777';</script></body></html>")
        add(f"{cc}-page.html", "html", cc, "HTML page" + (" (right-to-left)" if c["rtl"] else ""), "read")
    write_text("US-notes.md", "# Remittance advice\n\n- Case number **US-3306**\n- Margaret Thornbury paid $8,920.50\n\n> Riverside Plumbing LLC\n")
    add("US-notes.md", "markdown", "US", "Markdown", "read", keys=["US-3306", "Remittance", "Thornbury"])
    write_text("JP-record.json", json.dumps({"事件番号": "JP-6613", "書類": "請求書", "支払人": "山田太郎", "受取人": "佐藤花子", "金額": "¥350,000"}, ensure_ascii=False, indent=2))
    add("JP-record.json", "json", "JP", "JSON object (Japanese keys and values)", "read")
    write_text("US-events.jsonl", "\n".join(json.dumps(r) for r in [
        {"case": "US-3306", "event": "Remittance advice issued", "payer": "Margaret Thornbury", "amount": 8920.50},
        {"case": "US-3306", "event": "Cheque cleared", "date": "2026-03-16"}]) + "\n")
    add("US-events.jsonl", "json", "US", "JSON Lines", "read", keys=["US-3306", "Remittance", "Thornbury"])
    write_text("DE-akte.xml", '<?xml version="1.0" encoding="UTF-8"?><akte id="DE-5582"><titel>Überweisungsbeleg</titel>'
               '<zahlung von="Jürgen Müller" an="Bäckerei Schröder GmbH" betrag="4.750,00 €" datum="03.02.2026"/></akte>')
    add("DE-akte.xml", "xml", "DE", "XML record (attributes carry the names)", "read")
    with open(path("US-settings.plist"), "wb") as f:
        plistlib.dump({"CaseNumber": "US-3306", "Title": "Remittance advice", "Payer": "Margaret Thornbury"}, f)
    add("US-settings.plist", "plist", "US", "XML property list", "read", keys=["US-3306", "Remittance", "Thornbury"])
    write_text("US-server.log", "2026-03-14T16:02:11Z INFO payment US-3306 posted by Thornbury\n2026-03-14T16:02:12Z WARN Remittance advice resent\n")
    add("US-server.log", "log", "US", "application log", "read", keys=["US-3306", "Remittance", "Thornbury"])
    db = sqlite3.connect(path("IN-ledger.sqlite"))
    db.execute("CREATE TABLE payments (id INTEGER PRIMARY KEY, case_ref TEXT, payer TEXT, payee TEXT, amount TEXT, note TEXT)")
    db.execute("INSERT INTO payments VALUES (1, 'IN-4417', 'राजेश कुमार वर्मा', 'सुनीता देवी', '₹1,25,000', 'भुगतान')")
    db.commit(); db.close()
    add("IN-ledger.sqlite", "sqlite", "IN", "SQLite database (one table)", "read")

    # ---- 5. Chats --------------------------------------------------------------------------------------------------
    write_text("WhatsApp Chat - Ravi Menon.txt",
               "14/03/2026, 10:02 - Ravi Menon: भुगतान हो गया? Case IN-4417\n"
               "14/03/2026, 10:05 - Sunita Devi: हाँ, ₹1,25,000 मिल गए। धन्यवाद सुनीता\n"
               "14/03/2026, 10:06 - Ravi Menon: <Media omitted>\n")
    add("WhatsApp Chat - Ravi Menon.txt", "chatExport", "IN", "WhatsApp export (Android, DD/MM/YYYY, Hindi + English)", "read")
    with zipfile.ZipFile(path("BR-WhatsApp-export.zip"), "w") as z:
        z.writestr("_chat.txt", "[21/04/26, 09:14:03] João Conceição: Comprovante de pagamento enviado, processo BR-7729\n"
                               "[21/04/26, 09:15:40] Construtora Ribeirão: Recebido, obrigado Sr. Conceição\n")
    write_text("_chat.txt", "[21/04/26, 09:14:03] João Conceição: Comprovante de pagamento enviado, processo BR-7729\n"
                            "[21/04/26, 09:15:40] Construtora Ribeirão: Recebido, obrigado Sr. Conceição\n")
    add("_chat.txt", "chatExport", "BR", "WhatsApp iPhone export, unzipped (_chat.txt, [DD/MM/YY, HH:MM:SS])", "read")
    add("BR-WhatsApp-export.zip", "zip", "BR", "WhatsApp iPhone export (_chat.txt inside a ZIP)", "read")

    # ---- 6. Email ---------------------------------------------------------------------------------------------------
    def mail(cc, attachments=(), subject=None):
        c = C[cc]
        m = EmailMessage()
        m["From"] = f"Case Desk <desk-{cc.lower()}@example.org>"; m["To"] = "investigator@example.org"
        m["Subject"] = subject or f"{c['title']} {c['ref']}"
        m["Date"] = format_datetime(datetime(2026, 3, 14, 10, 0, tzinfo=timezone.utc))
        m["Message-ID"] = f"<{cc}-{random.randint(1000, 9999)}@example.org>"
        m.set_content("\n".join(c["lines"]))
        for fname, data, maintype, subtype in attachments:
            m.add_attachment(data, maintype=maintype, subtype=subtype, filename=fname)
        return m
    for cc in C:
        with open(path(f"{cc}-mail.eml"), "wb") as f:
            f.write(bytes(mail(cc)))
        add(f"{cc}-mail.eml", "eml", cc, "e-mail (body in the country's language, UTF-8)", "read")
    att = [("IN-scan.pdf", open(path("IN-scan.pdf"), "rb").read(), "application", "pdf"),
           ("IN-letter.docx", open(path("IN-letter.docx"), "rb").read(), "application", "vnd.openxmlformats-officedocument.wordprocessingml.document"),
           ("IN-photo.jpg", open(path("IN-photo-rotated-lowcontrast.jpg"), "rb").read(), "image", "jpeg")]
    with open(path("IN-mail-with-attachments.eml"), "wb") as f:
        f.write(bytes(mail("IN", att, subject="Documents for IN-4417 (scan, letter, photo)")))
    add("IN-mail-with-attachments.eml", "eml", "IN", "e-mail with a scanned PDF, a Word letter and a photo attached",
        "read+review", note="the scan and photo attachments need a person's check")
    att = [("SA-scan.pdf", open(path("SA-scan.pdf"), "rb").read(), "application", "pdf"),
           ("SA-page.png", open(path("SA-page.png"), "rb").read(), "image", "png")]
    with open(path("SA-mail-with-attachments.eml"), "wb") as f:
        f.write(bytes(mail("SA", att)))
    add("SA-mail-with-attachments.eml", "eml", "SA", "Arabic e-mail with a scanned PDF and a picture attached", "read+review")
    with open(path("UK-mailbox.mbox"), "wb") as f:
        for cc in ("US", "DE", "JP"):
            msg = bytes(mail(cc))
            f.write(b"From desk@example.org Sat Mar 14 10:00:00 2026\n" + msg.replace(b"\nFrom ", b"\n>From ") + b"\n")
    add("UK-mailbox.mbox", "mbox", "US", "mbox with three messages (English, German, Japanese)", "read",
        keys=["US-3306", "DE-5582", "JP-6613", "Thornbury", "Schröder", "佐藤花子"])
    raw = bytes(mail("DE"))
    plist = plistlib.dumps({"date-received": 1773482400, "flags": 0}, fmt=plistlib.FMT_XML)
    with open(path("DE-message.emlx"), "wb") as f:
        f.write(f"{len(raw)}\n".encode() + raw + plist)
    add("DE-message.emlx", "appleMail", "DE", "Apple Mail .emlx", "read")
    with open(path("US-outlook.msg"), "wb") as f:
        f.write(msg_bytes("Remittance advice US-3306", "Margaret Thornbury", "m.thornbury@example.org", "Investigator",
                          "Case number US-3306. Margaret Thornbury paid $8,920.50 to Riverside Plumbing LLC.",
                          attachments=[("receipt.txt", "Receipt for US-3306 - Penhallow".encode())]))
    add("US-outlook.msg", "msg", "US", "Outlook .msg (hand-built OLE2, with a text attachment)", "read",
        keys=["US-3306", "Thornbury", "Penhallow"])

    # ---- 7. Archives -------------------------------------------------------------------------------------------------
    inner = io.BytesIO()
    with zipfile.ZipFile(inner, "w") as z:
        z.write(path("CN-note.txt"), "inner/CN-note.txt")
        z.write(path("JP-scan.pdf"), "inner/JP-scan.pdf")
    with zipfile.ZipFile(path("MIX-nested.zip"), "w", zipfile.ZIP_DEFLATED) as z:
        z.write(path("DE-letter.docx"), "docs/DE-letter.docx")
        z.write(path("US-note.txt"), "docs/US-note.txt")
        z.write(path("BR-page.bmp"), "pictures/BR-page.bmp")
        z.writestr("inner.zip", inner.getvalue())
    add("MIX-nested.zip", "zip", "MIX", "ZIP with a Word file, text, a picture and a nested ZIP (text + Japanese scan)",
        "read+review", keys=["DE-5582", "US-3306", "BR-7729", "CN-8834", "JP-6613"])
    staging = os.path.join(TMP, "7z"); os.makedirs(staging)
    shutil.copy(path("JP-note.txt"), staging); shutil.copy(path("JP-letter.docx"), staging)
    run(["bsdtar", "--format", "7zip", "-cf", path("JP-archive.7z"), "-C", staging, "JP-note.txt", "JP-letter.docx"])
    add("JP-archive.7z", "sevenZip", "JP", "7-Zip archive (bsdtar) with text and Word", "read")
    with zipfile.ZipFile(path("US-encrypted-member.zip"), "w") as z:
        zi = zipfile.ZipInfo("secret.txt"); zi.flag_bits |= 0x1   # the "encrypted" flag on a stored member (ZipCrypto)
        z.writestr(zi, bytes(random.getrandbits(8) for _ in range(64)))
        z.write(path("US-note.txt"), "readme.txt")
    # zipfile clears the flag on write: set general-purpose bit 0 (encrypted) on secret.txt in its local header and its
    # central-directory entry, as a ZipCrypto-protected member carries it.
    raw = bytearray(open(path("US-encrypted-member.zip"), "rb").read())
    local = raw.find(b"PK\x03\x04")
    struct.pack_into("<H", raw, local + 6, struct.unpack_from("<H", raw, local + 6)[0] | 1)
    central = raw.find(b"PK\x01\x02")
    struct.pack_into("<H", raw, central + 8, struct.unpack_from("<H", raw, central + 8)[0] | 1)
    open(path("US-encrypted-member.zip"), "wb").write(bytes(raw))
    add("US-encrypted-member.zip", "zip", "US", "ZIP with one password-protected member and one plain member",
        "partly read+review", keys=["US-3306"], note="secret.txt is marked encrypted")

    # ---- 8. Damaged, empty, protected, unknown -------------------------------------------------------------------
    data = open(path("US-native.pdf"), "rb").read()
    open(path("US-truncated.pdf"), "wb").write(data[: len(data) // 3])
    add("US-truncated.pdf", "pdf", "US", "PDF cut to a third of its bytes", "not read+reason", keys=[], phone="file")
    data = open(path("DE-letter.docx"), "rb").read()
    open(path("DE-truncated.docx"), "wb").write(data[: len(data) // 2])
    add("DE-truncated.docx", "docx", "DE", "Word file cut in half (broken ZIP)", "not read+reason", keys=[], phone="file")
    data = open(path("BR-ledger-formulas.xlsx"), "rb").read()
    open(path("BR-garbage.xlsx"), "wb").write(bytes(random.getrandbits(8) for _ in range(len(data))))
    add("BR-garbage.xlsx", "xlsx", "BR", "random bytes named .xlsx", "not read+reason", keys=[])
    data = open(path("JP-photo-rotated-lowcontrast.jpg"), "rb").read()
    open(path("JP-truncated.jpg"), "wb").write(data[: len(data) // 2])
    add("JP-truncated.jpg", "jpg", "JP", "JPEG cut in half (top half decodes)", "partly read+review", keys=[], phone="photo")
    for name, fmt in [("EMPTY-zero.pdf", "pdf"), ("EMPTY-zero.docx", "docx"), ("EMPTY-zero.txt", "txt"), ("EMPTY-zero.jpg", "jpg")]:
        open(path(name), "wb").close()
        add(name, fmt, "MIX", "zero-byte file", "not read+reason", keys=[], phone="file")
    open(path("US-password.docx"), "wb").write(encrypted_office_envelope())
    add("US-password.docx", "docx", "US", "password-protected Word file (Office encryption envelope)", "not read+reason", keys=[],
        note="hand-built OLE2 EncryptionInfo + EncryptedPackage; content random", phone="file")
    open(path("BR-password.xlsx"), "wb").write(encrypted_office_envelope())
    add("BR-password.xlsx", "xlsx", "BR", "password-protected Excel file (Office encryption envelope)", "not read+reason", keys=[])
    open(path("MIX-unknown.xyz"), "wb").write(b"\x00\x01KALS\x02" + bytes(random.getrandbits(8) for _ in range(500)))
    add("MIX-unknown.xyz", "unknown", "MIX", "a file type the app does not know", "kept, not read", keys=[])

    # ---- 9. Speech (say) and video ------------------------------------------------------------------------------------
    for cc, c in C.items():
        aiff = os.path.join(TMP, f"{cc}.aiff")
        run(["say", "-v", c["voice"], "-o", aiff, c["speech"]])
        run(["afconvert", "-f", "m4af", "-d", "aac", aiff, path(f"{cc}-voice.m4a")])
        add(f"{cc}-voice.m4a", "m4a", cc, f"voice note in {c['lang']} (say -v {c['voice']})", "read+review",
            keys=[c["speech_key"]], phone="audio")
    aiff = os.path.join(TMP, "US.aiff")
    run(["afconvert", "-f", "WAVE", "-d", "LEI16@16000", aiff, path("US-voice.wav")])
    add("US-voice.wav", "wav", "US", "WAV 16 kHz", "read+review", keys=["Riverside"], phone="audio")
    shutil.copy(aiff, path("US-voice.aiff")); add("US-voice.aiff", "aiff", "US", "AIFF (say)", "read+review", keys=["Riverside"], phone="audio")
    run(["afconvert", "-f", "caff", "-d", "aac", aiff, path("US-voice.caf")])
    add("US-voice.caf", "caf", "US", "CAF (AAC)", "read+review", keys=["Riverside"], phone="audio")
    run(["afconvert", "-f", "flac", "-d", "flac", aiff, path("US-voice.flac")])
    add("US-voice.flac", "flac", "US", "FLAC", "read+review", keys=["Riverside"], phone="audio")
    run(["afconvert", "-f", "adts", "-d", "aac", aiff, path("US-voice.aac")])
    add("US-voice.aac", "aac", "US", "raw AAC (ADTS)", "read+review", keys=["Riverside"], phone="audio")
    run(["afconvert", "-f", "3gpp", "-d", "aac", aiff, path("US-voice.3gp")])
    add("US-voice.3gp", "threegp", "US", "3GPP voice note", "read+review", keys=["Riverside"], phone="audio")
    de_wav = os.path.join(TMP, "DE.wav")
    run(["afconvert", "-f", "WAVE", "-d", "LEI16@16000", os.path.join(TMP, "DE.aiff"), de_wav])
    us_m4a = path("US-voice.m4a")
    render([dict(kind="video", out=path("US-clip.mov"), lines=["Case US-3306", "Riverside Plumbing"], size=36, audio=us_m4a, seconds=4),
            dict(kind="video", out=path("US-clip.mp4"), lines=["Case US-3306", "Riverside Plumbing"], size=36, audio=us_m4a, seconds=4),
            dict(kind="video", out=path("DE-clip.mp4"), lines=["Aktenzeichen DE-5582"], size=36, audio=path("DE-voice.m4a"), seconds=4)])
    add("US-clip.mov", "mov", "US", "QuickTime movie with English speech", "read+review", keys=["Riverside"], phone="video")
    add("US-clip.mp4", "mp4", "US", "MP4 movie with English speech", "read+review", keys=["Riverside"], phone="video")
    add("DE-clip.mp4", "mp4", "DE", "MP4 movie with German speech", "read+review", keys=["Bäckerei"], phone="video")
    # AVI: Motion-JPEG frames + PCM sound
    frame = Image.open(os.path.join(TMP, "US-page.png")).convert("RGB").resize((320, 452))
    buf = io.BytesIO(); frame.save(buf, "JPEG", quality=60)
    us_wav = path("US-voice.wav")
    import wave
    with wave.open(us_wav) as w:
        secs = w.getnframes() / w.getframerate()
    open(path("US-clip.avi"), "wb").write(avi_mjpeg_pcm([buf.getvalue()] * max(2, int(secs * 2)), 2, us_wav))
    add("US-clip.avi", "avi", "US", "AVI (hand-built RIFF: Motion-JPEG + PCM, English speech)", "read+review", keys=["Riverside"], phone="video")
    open(path("US-clip.mkv"), "wb").write(matroska("matroska", 7.5, "Case US-3306 interview"))
    add("US-clip.mkv", "mkv", "US", "Matroska header only (EBML + tracks, no frames)", "kept, not read", keys=[],
        note="macOS cannot open Matroska; the app should keep it and say the sound was not read")
    open(path("US-clip.webm"), "wb").write(matroska("webm", 7.5, "Case US-3306 interview"))
    add("US-clip.webm", "webm", "US", "WebM header only (EBML + tracks, no frames)", "kept, not read", keys=[])

    # ---- 10. Not generatable here -----------------------------------------------------------------------------------
    for fmt, why in [("mp3", "no MP3 encoder ships with macOS (afconvert cannot write MP3)"),
                     ("pst", "no PST writer available; the NDB B-trees are not synthesizable (see CAPABILITY_MATRIX)"),
                     ("rar", "no RAR writer; KalsmritikoshTests/Fixtures/Archives/homebrew-container.rar covers reading"),
                     ("keynote", "a .key package needs Keynote driven through Automation permission (not granted to agents)"),
                     ("pages/numbers", "not claimed by the app (no SourceType); generating one needs Pages/Numbers Automation"),
                     ("nsf", "no Lotus Notes writer")]:
        MANIFEST.append(dict(file=None, format=fmt, country="-", countryCode="-", language="-", variant="not generated",
                             expectedKeys=[], expectedOutcome="not generated", humanCheckExpected=False, generated=False, note=why))

    with open(path("manifest.json"), "w", encoding="utf-8") as f:
        json.dump(dict(generator="scripts/eval/format_corpus.py", date="2026-12-21", synthetic=True,
                       countries={k: dict(country=v["country"], language=v["lang"], locale=v["locale"], ref=v["ref"],
                                          title=v["title"], inline=v["inline"]) for k, v in C.items()},
                       files=MANIFEST), f, ensure_ascii=False, indent=1)
    total = sum(os.path.getsize(os.path.join(OUT, n)) for n in os.listdir(OUT))
    print(f"wrote {len([m for m in MANIFEST if m['file']])} files ({total / 1e6:.1f} MB) to {OUT}")
    shutil.rmtree(TMP, ignore_errors=True)


if __name__ == "__main__":
    main()
