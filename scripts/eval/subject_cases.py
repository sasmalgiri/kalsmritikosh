#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Subject cases (owner 2026-12-22: "test it with more different types of cases on various subjects, with all types of
different file as input including audio and video so everything can be tested") — builds the documents of each case from
its spec (/tmp/subject-cases-specs/<id>.json, format in that folder's SCHEMA.md; specs and answer keys are kept outside
the repository) into /tmp/subject-cases/<id>/, and /tmp/subject-cases/questions.json for scripts/eval/five-cases-live.sh
(run it with CASE_ROOT=/tmp/subject-cases).

File kinds: born-digital PDF, image-only scanned PDF, phone photo, handwritten note, DOCX, XLSX, PPTX, CSV, plain text,
HTML, e-mail (.eml) with attachments, recorded interview (.m4a, several voices) and video (.mp4: a still screen with a
spoken sound track). Needs Pillow, python-docx, openpyxl, python-pptx and the macOS tools say, afconvert, swiftc.

Owner's follow-up (same day): "4 case of each persona … police, lawyer, pharmaceutical etc all type of cases" — 36 cases,
four per profession, each spec naming its profession ("persona"), which the live run picks in the app.

Usage: python3 scripts/eval/subject_cases.py [case-id ...]      (default: every spec)
"""

import csv
import glob
import html
import io
import json
import os
import random
import shutil
import subprocess
import sys
import wave
from datetime import datetime
from email.message import EmailMessage
from email.utils import format_datetime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import format_corpus as fc  # noqa: E402  (render, photo_of, handwriting_wobble, run)

# The bench (scripts/eval/bench.sh) keeps the specs in ~/CaseBench/specs and passes both folders in.
SPECS = os.environ.get("SUBJECT_SPECS", "/tmp/subject-cases-specs")
OUT = os.environ.get("SUBJECT_OUT", "/tmp/subject-cases")
random.seed(20261222)

VOICES = {"Daniel": "Daniel", "Samantha": "Samantha", "Aman": "Aman", "Karen": "Karen", "Moira": "Moira",
          "Rishi": "Rishi", "Fred": "Fred"}
HAND_FONTS = ["Noteworthy-Light", "BradleyHandITCTT-Bold", "Chalkboard"]


def tmp(name):
    return os.path.join(fc.TMP, name)


def speech_wav(turns, stem):
    """Each turn spoken by its voice, joined into one 22.05 kHz mono WAV with a short pause between turns."""
    parts = []
    for i, t in enumerate(turns):
        aiff = tmp(f"{stem}-{i}.aiff")
        wav = tmp(f"{stem}-{i}.wav")
        fc.run(["say", "-v", VOICES.get(t.get("voice", "Daniel"), "Daniel"), "-o", aiff, t["text"]])
        fc.run(["afconvert", "-f", "WAVE", "-d", "LEI16@22050", "-c", "1", aiff, wav])
        parts.append(wav)
    out = tmp(f"{stem}.wav")
    with wave.open(out, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
        for p in parts:
            with wave.open(p, "rb") as r:
                w.writeframes(r.readframes(r.getnframes()))
            w.writeframes(b"\x00\x00" * int(22050 * 0.6))
    return out


def build(f, folder):
    """Write one FILE of the spec into `folder` (also used for e-mail attachments, written to the temp folder)."""
    kind, name = f["kind"], f["name"]
    dst = os.path.join(folder, name)
    stem = os.path.splitext(name)[0] + f"-{random.randint(0, 1 << 30)}"
    if kind == "pdf":
        fc.render([dict(kind="pdf", out=dst, pages=f["pages"], size=11)])
    elif kind == "scanpdf":
        images = []
        for i, page in enumerate(f["pages"]):
            png, jpg = tmp(f"{stem}-{i}.png"), tmp(f"{stem}-{i}.jpg")
            fc.render([dict(kind="png", out=png, lines=page, size=30, width=1700, height=2200)])
            fc.photo_of(png, jpg, rotate=random.choice([0, 0.6, -0.8]), contrast=0.9, noise=14, quality=55, scale=0.75)
            images.append(jpg)
        fc.render([dict(kind="pdfimg", out=dst, images=images, jpegQuality=0.6)])
    elif kind == "photo":
        png = tmp(f"{stem}.png")
        fc.render([dict(kind="png", out=png, lines=f["lines"], size=40)])
        fc.photo_of(png, dst, rotate=random.choice([2.5, -3, 4]), contrast=0.7, blur=0.5, noise=16, quality=62, scale=0.85)
    elif kind == "handnote":
        png = tmp(f"{stem}.png")
        fc.render([dict(kind="png", out=png, lines=f["lines"], font=random.choice(HAND_FONTS), size=54)])
        fc.handwriting_wobble(png, dst)
    elif kind == "docx":
        import docx
        d = docx.Document()
        if f.get("heading"):
            d.add_heading(f["heading"], 1)
        for p in f.get("paragraphs", []):
            d.add_paragraph(p)
        d.save(dst)
    elif kind == "xlsx":
        import openpyxl
        wb = openpyxl.Workbook()
        wb.remove(wb.active)
        for s in f["sheets"]:
            ws = wb.create_sheet(s["name"][:31])
            for row in s["rows"]:
                ws.append(row)
        wb.save(dst)
    elif kind == "pptx":
        from pptx import Presentation
        prs = Presentation()
        for s in f["slides"]:
            slide = prs.slides.add_slide(prs.slide_layouts[1])
            slide.shapes.title.text = s["title"]
            body = slide.placeholders[1].text_frame
            for i, b in enumerate(s.get("bullets", [])):
                (body.paragraphs[0] if i == 0 else body.add_paragraph()).text = b
        prs.save(dst)
    elif kind == "csv":
        with open(dst, "w", newline="", encoding="utf-8") as h:
            csv.writer(h).writerows(f["rows"])
    elif kind == "text":
        with open(dst, "w", encoding="utf-8") as h:
            h.write(f["text"])
    elif kind == "html":
        body = "\n".join(f"<p>{html.escape(p)}</p>" for p in f.get("paragraphs", []))
        with open(dst, "w", encoding="utf-8") as h:
            h.write(f"<!doctype html><html><head><meta charset='utf-8'><title>{html.escape(f['title'])}</title></head>"
                    f"<body><h1>{html.escape(f['title'])}</h1>\n{body}\n</body></html>\n")
    elif kind == "eml":
        m = EmailMessage()
        m["From"], m["To"], m["Subject"] = f["from"], f["to"], f["subject"]
        m["Date"] = format_datetime(datetime.fromisoformat(f["date"].replace("Z", "+00:00")))
        m["Message-ID"] = f"<{stem}@mail.example.org>"
        m.set_content(f["body"])
        for a in f.get("attachments", []):
            path = build(a, fc.TMP)
            ext = os.path.splitext(a["name"])[1].lower()
            mt = {".pdf": ("application", "pdf"), ".jpg": ("image", "jpeg"), ".png": ("image", "png"),
                  ".docx": ("application", "vnd.openxmlformats-officedocument.wordprocessingml.document"),
                  ".xlsx": ("application", "vnd.openxmlformats-officedocument.spreadsheetml.sheet"),
                  ".csv": ("text", "csv"), ".txt": ("text", "plain")}.get(ext, ("application", "octet-stream"))
            data = open(path, "rb").read()
            if mt[0] == "text":
                m.add_attachment(data.decode("utf-8"), subtype=mt[1], filename=a["name"])
            else:
                m.add_attachment(data, maintype=mt[0], subtype=mt[1], filename=a["name"])
        with open(dst, "wb") as h:
            h.write(bytes(m))
    elif kind == "audio":
        wav = speech_wav(f["turns"], stem)
        fc.run(["afconvert", "-f", "m4af", "-d", "aac", wav, dst])
    elif kind == "video":
        wav = speech_wav(f["turns"], stem)
        m4a = tmp(f"{stem}.m4a")
        fc.run(["afconvert", "-f", "m4af", "-d", "aac", wav, m4a])
        fc.render([dict(kind="video", out=dst, lines=f["screen"], size=26, width=960, height=540, seconds=4, audio=m4a)])
    else:
        raise SystemExit(f"unknown kind {kind} ({name})")
    return dst


def main():
    wanted = set(sys.argv[1:])
    specs = sorted(glob.glob(os.path.join(SPECS, "s*.json")))
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(fc.TMP, exist_ok=True)
    qpath = os.path.join(OUT, "questions.json")
    questions = json.load(open(qpath)) if os.path.exists(qpath) else {}
    for p in specs:
        spec = json.load(open(p, encoding="utf-8"))
        if wanted and spec["id"] not in wanted:
            continue
        folder = os.path.join(OUT, spec["id"])
        shutil.rmtree(folder, ignore_errors=True)
        os.makedirs(folder)
        for f in spec["files"]:
            build(f, folder)
        questions[spec["id"]] = dict(title=spec["title"], subject=spec["subject"], persona=spec.get("persona", "investigator"),
                                     questions=[dict(id=q["id"], text=q["text"]) for q in spec["questions"]])
        print(f"{spec['id']}: {len(os.listdir(folder))} files")
    with open(qpath, "w", encoding="utf-8") as h:
        json.dump(questions, h, ensure_ascii=False, indent=1)
    shutil.rmtree(fc.TMP, ignore_errors=True)


if __name__ == "__main__":
    main()
