#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Release list A6 (owner 2026-12-21: "recheck with different cases with all 9 domains … our app should be able to handle
any type of case in the world") — 36 world cases: the nine persona domains × four countries each (India, Germany, Japan,
Brazil, with Saudi Arabia (Arabic) and China spread across the domains — every country in six cases).

Each case is the mix a real case has, in its country's language, script, date and money formats:
  letter.docx        born-digital letter: case number, the payment sentence (payee inside a running sentence)
  receipt-scan.pdf   image-only scan of a receipt (receipt number R-…)          → a machine reading, a person checks it
  mail.eml           e-mail with a statement PDF (S-…) and a phone photo (N-…) attached
  ledger.xlsx        spreadsheet of the payments (the amount, the ledger code G-…)
  from-lawyer.zip    a lawyer's ZIP: a note (L-…) and a nested ZIP with an annex.docx (A-…)
  locked.pdf         a password-protected PDF                                    → said as needing a password
  handnote.png       handwriting (Latin-script countries: Germany, Brazil)       → a machine reading, a person checks it
  interview.m4a      a recorded interview (journalist cases)                     → transcribed, a person checks it
The manifest (cases.json) gives, per case and file, what must be found by search, what a person must check, and the
reviewer's corrected reading of each scan. Output: /tmp/kals-world-cases (not committed; WorldCasesTests is skipped without it).

Needs: Pillow, python-docx, openpyxl (as scripts/eval/format_corpus.py) and the macOS tools it uses (swiftc for the page
renderer, say, afconvert).
"""

import io
import json
import os
import random
import shutil
import subprocess
import sys
import zipfile
from datetime import datetime, timezone
from email.message import EmailMessage
from email.utils import format_datetime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import format_corpus as fc  # noqa: E402  (render, photo_of, handwriting_wobble, run)

OUT = "/tmp/kals-world-cases"
random.seed(20261222)

DOMAINS = [
    ("investigator", "investigator.internal"),
    ("lawyer", "lawyer.contractReview"),
    ("compliance", "compliance.disciplinary"),
    ("forensicAccountant", "forensicAccountant.investigativeAccounting"),
    ("siu", "siu.investigation"),
    ("journalist", "journalist.investigativeReporting"),
    ("researcher", "researcher.reproducibility"),
    ("genealogist", "genealogist.relationship"),
    ("individual", "individual.dispute"),
]

# English titles of each domain's letter (for the record); the letter carries the country's own title.
TITLES = {
    "hi": ["जाँच ज्ञापन", "समझौता अनुबंध", "अनुशासनात्मक सुनवाई सूचना", "लेखा परीक्षा निष्कर्ष", "दावा मूल्यांकन",
           "स्रोत साक्षात्कार टिप्पणी", "अभिलेख उद्धरण", "पारिवारिक रजिस्टर उद्धरण", "धनवापसी अनुरोध"],
    "de": ["Ermittlungsvermerk", "Vergleichsvereinbarung", "Ladung zur Anhörung", "Prüfungsfeststellung", "Schadensgutachten",
           "Gesprächsnotiz mit der Quelle", "Archivauszug", "Auszug aus dem Familienregister", "Erstattungsantrag"],
    "ja": ["調査メモ", "和解契約書", "懲戒聴聞通知", "監査所見", "保険金請求査定", "情報源インタビュー記録", "記録抜粋", "戸籍抄本", "返金請求書"],
    "pt": ["Memorando de investigação", "Acordo de transação", "Notificação de audiência disciplinar", "Constatação de auditoria",
           "Avaliação de sinistro", "Nota de entrevista com a fonte", "Extrato de arquivo", "Extrato do registro familiar",
           "Pedido de reembolso"],
    "ar": ["مذكرة تحقيق", "اتفاقية تسوية", "إشعار جلسة تأديبية", "نتيجة تدقيق", "تقييم مطالبة", "ملاحظة مقابلة مع المصدر",
           "مستخرج من الأرشيف", "مستخرج من السجل العائلي", "طلب استرداد"],
    "zh": ["调查备忘录", "和解协议", "纪律听证通知", "审计发现", "理赔评估", "消息来源访谈记录", "档案摘录", "家庭登记摘录", "退款申请"],
}

COUNTRY = {
    "IN": dict(lang="hi", font=None, rtl=False, voice="Lekha",
               names=[("राजेश कुमार", "सुनीता देवी"), ("अमित शर्मा", "प्रिया नायर"), ("विकास गुप्ता", "अनीता राव"),
                      ("सुरेश पटेल", "कविता जोशी"), ("मनोज सिंह", "रेखा मेहता"), ("दीपक वर्मा", "पूजा अय्यर")],
               money=lambda n: "₹" + f"{n:,}".replace(",", "X").replace("X", ","),  # 1,25,000-style below
               date="14/03/2026",
               label="मामला संख्या", receipt="रसीद", stmt="विवरण", note="टिप्पणी", ledger="खाता",
               sentence="{payer} ने {date} को {payee} को {amount} का भुगतान किया।",
               received="{payer} से {amount} प्राप्त हुए।",
               mail_body="कृपया संलग्न विवरण और फ़ोटो देखें।",
               speech="मामला संख्या {ref_spoken}। {payer} ने {payee} को भुगतान किया।"),
    "DE": dict(lang="de", font="Noteworthy-Light", rtl=False, voice="Anna",
               names=[("Jürgen Müller", "Sabine Schröder"), ("Klaus Weiß", "Monika Größer"), ("Stefan Köhler", "Petra Bäumer"),
                      ("Uwe Fröhlich", "Heike Strauß"), ("Dieter Jäger", "Ursula Hölzl"), ("Rainer Böhm", "Gisela Kühn")],
               money=lambda n: f"{n:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".") + " €",
               date="03.02.2026",
               label="Aktenzeichen", receipt="Quittung", stmt="Kontoauszug", note="Notiz", ledger="Buchung",
               sentence="{payer} überwies am {date} {amount} an {payee}.",
               received="{amount} erhalten von {payer}.",
               mail_body="Anbei der Kontoauszug und ein Foto der Notiz.",
               speech="Aktenzeichen {ref_spoken}. {payer} überwies das Geld an {payee}."),
    "JP": dict(lang="ja", font=None, rtl=False, voice="Kyoko",
               names=[("山田太郎", "佐藤花子"), ("鈴木一郎", "高橋美咲"), ("田中健", "伊藤由美"),
                      ("渡辺誠", "中村さくら"), ("小林隆", "加藤恵"), ("吉田浩", "山本愛")],
               money=lambda n: f"¥{n:,}",
               date="2026年3月5日",
               label="事件番号", receipt="領収書", stmt="明細書", note="メモ", ledger="帳簿",
               sentence="{payer}は{date}に{payee}に{amount}を支払った。",
               received="{payer}より{amount}を受領しました。",
               mail_body="明細書と写真を添付します。",
               speech="事件番号{ref_spoken}。{payer}は{payee}に支払いました。"),
    "BR": dict(lang="pt", font="Noteworthy-Light", rtl=False, voice="Luciana",
               names=[("João Conceição", "Maria Assunção"), ("Antônio Ribeirão", "Lúcia Gonçalves"), ("José Simões", "Fátima Araújo"),
                      ("Sebastião Brandão", "Conceição Magalhães"), ("Luís Guimarães", "Inês Falcão"), ("André Estêvão", "Débora Lourenço")],
               money=lambda n: "R$ " + f"{n:,.2f}".replace(",", "X").replace(".", ",").replace("X", "."),
               date="21/04/2026",
               label="Processo", receipt="Recibo", stmt="Extrato", note="Nota", ledger="Lançamento",
               sentence="{payer} pagou {amount} a {payee} em {date}.",
               received="Recebemos {amount} de {payer}.",
               mail_body="Seguem em anexo o extrato e uma foto da nota.",
               speech="Processo {ref_spoken}. {payer} pagou a {payee}."),
    "SA": dict(lang="ar", font=None, rtl=True, voice="Majed",
               names=[("خالد العتيبي", "نورة القحطاني"), ("فهد الدوسري", "سارة الشمري"), ("سلطان الحربي", "منى الزهراني"),
                      ("عبدالله المطيري", "هند الغامدي"), ("ماجد السبيعي", "ريم العنزي"), ("تركي الشهري", "لمى الرشيدي")],
               money=lambda n: f"{n:,} ريال",
               date="2026/07/09",
               label="رقم القضية", receipt="إيصال", stmt="كشف حساب", note="ملاحظة", ledger="قيد",
               sentence="دفع {payer} مبلغ {amount} إلى {payee} بتاريخ {date}.",
               received="استلمنا {amount} من {payer}.",
               mail_body="مرفق كشف الحساب وصورة الملاحظة.",
               speech="رقم القضية {ref_spoken}. دفع {payer} المبلغ إلى {payee}."),
    "CN": dict(lang="zh", font=None, rtl=False, voice="Tingting",
               names=[("王伟", "李娜"), ("张强", "刘芳"), ("陈杰", "杨静"), ("赵磊", "黄丽"), ("周涛", "吴敏"), ("徐明", "孙燕")],
               money=lambda n: f"人民币¥{n:,}元",
               date="2026年6月18日",
               label="案件编号", receipt="收据", stmt="对账单", note="备注", ledger="账目",
               sentence="{payer}于{date}向{payee}支付了{amount}。",
               received="收到{payer}支付的{amount}。",
               mail_body="附件为对账单和备注照片。",
               speech="案件编号{ref_spoken}。{payer}向{payee}支付了款项。"),
}


def indian(n):
    s = str(n)
    if len(s) <= 3:
        return "₹" + s
    head, tail = s[:-3], s[-3:]
    groups = []
    while len(head) > 2:
        groups.insert(0, head[-2:]); head = head[:-2]
    if head:
        groups.insert(0, head)
    return "₹" + ",".join(groups) + "," + tail


COUNTRY["IN"]["money"] = indian

ROTATION = ["IN", "DE", "JP", "BR", "SA", "CN"]


def spoken(ref):
    return " ".join(ref.replace("-", " "))


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    tmp = fc.TMP
    import docx
    import openpyxl
    cases = []
    used = {cc: 0 for cc in COUNTRY}
    for d, (persona, assignment) in enumerate(DOMAINS):
        # Starts 0, 4, 2, 0, 4, 2 … of four consecutive countries: every country in exactly six cases.
        countries = [ROTATION[(4 * d + k) % len(ROTATION)] for k in range(4)]
        for cc in countries:
            c = COUNTRY[cc]
            payer, payee = c["names"][used[cc] % len(c["names"])]
            used[cc] += 1
            n = random.randint(1000, 9999)
            ref = f"{cc}-{d + 1}{n}"
            amount = c["money"](random.choice([48500, 125000, 350000, 86000, 12450, 15000, 4750]))
            keys = {k: f"{k}-{random.randint(10000, 99999)}" for k in ("R", "S", "N", "G", "L", "A", "H")}
            title = TITLES[c["lang"]][d]
            sentence = c["sentence"].format(payer=payer, payee=payee, amount=amount, date=c["date"])
            folder = os.path.join(OUT, ref)
            os.makedirs(folder)
            files = []

            def add(name, role, found=(), check=False, reviewer=None, withheld=(), password=None):
                files.append(dict(name=name, role=role, found=list(found), personChecks=check,
                                  reviewerText=reviewer, withheldUntilChecked=list(withheld), password=password))

            # 1. Born-digital letter.
            doc = docx.Document()
            doc.add_heading(title, 1)
            for line in (f"{c['label']} {ref}", c["date"], sentence):
                p = doc.add_paragraph(line)
                if c["rtl"]:
                    p.paragraph_format.alignment = 2
            doc.save(os.path.join(folder, f"{ref}-letter.docx"))
            add(f"{ref}-letter.docx", "letter", found=[ref, payee])

            # 2. Scanned receipt (image-only PDF).
            receipt_lines = [f"{c['receipt']} {keys['R']}", f"{c['label']} {ref}", c["received"].format(payer=payer, amount=amount), c["date"]]
            fc.render([dict(kind="png", out=os.path.join(tmp, f"{ref}-receipt.png"), lines=receipt_lines, rtl=c["rtl"], size=40)])
            scan = os.path.join(tmp, f"{ref}-receipt.jpg")
            fc.photo_of(os.path.join(tmp, f"{ref}-receipt.png"), scan, contrast=0.95, noise=12, quality=60, scale=0.8)
            fc.render([dict(kind="pdfimg", out=os.path.join(folder, f"{ref}-receipt-scan.pdf"), images=[scan], jpegQuality=0.6)])
            add(f"{ref}-receipt-scan.pdf", "scan", check=True, reviewer="\n".join(receipt_lines), withheld=[keys["R"]])

            # 3. E-mail with a statement PDF and a phone photo.
            fc.render([dict(kind="pdf", out=os.path.join(tmp, f"{ref}-statement.pdf"),
                            lines=[f"{c['stmt']} {keys['S']}", f"{c['label']} {ref}", sentence], rtl=c["rtl"], size=14)])
            fc.render([dict(kind="png", out=os.path.join(tmp, f"{ref}-note.png"),
                            lines=[f"{c['note']} {keys['N']}", f"{c['label']} {ref}"], rtl=c["rtl"], size=44)])
            photo = os.path.join(tmp, f"{ref}-photo.jpg")
            fc.photo_of(os.path.join(tmp, f"{ref}-note.png"), photo, rotate=3, contrast=0.6, blur=0.6, noise=15, quality=60, scale=0.8)
            m = EmailMessage()
            m["From"] = f"Case Desk <desk-{cc.lower()}@example.org>"
            m["To"] = "investigator@example.org"
            m["Subject"] = f"{title} {ref}"
            m["Date"] = format_datetime(datetime(2026, 3, 14, 10, 0, tzinfo=timezone.utc))
            m["Message-ID"] = f"<{ref}@example.org>"
            m.set_content(f"{c['label']} {ref}\n{c['mail_body']}")
            m.add_attachment(open(os.path.join(tmp, f"{ref}-statement.pdf"), "rb").read(), maintype="application", subtype="pdf",
                             filename=f"{c['stmt']}-{ref}.pdf")
            m.add_attachment(open(photo, "rb").read(), maintype="image", subtype="jpeg", filename=f"{ref}-photo.jpg")
            with open(os.path.join(folder, f"{ref}-mail.eml"), "wb") as f:
                f.write(bytes(m))
            add(f"{ref}-mail.eml", "mail", found=[keys["S"]], check=True, withheld=[keys["N"]],
                reviewer="\n".join([f"{c['note']} {keys['N']}", f"{c['label']} {ref}"]))

            # 4. Spreadsheet.
            wb = openpyxl.Workbook()
            ws = wb.active
            ws.title = c["ledger"]
            ws.append(["#", c["label"], "payer", "payee", "amount", "code"])
            ws.append([1, ref, payer, payee, amount, keys["G"]])
            wb.save(os.path.join(folder, f"{ref}-ledger.xlsx"))
            add(f"{ref}-ledger.xlsx", "ledger", found=[keys["G"]])

            # 5. A lawyer's ZIP with a nested ZIP.
            annex = docx.Document()
            annex.add_paragraph(f"{c['label']} {ref} — {keys['A']}")
            annex_bytes = io.BytesIO(); annex.save(annex_bytes)
            inner = io.BytesIO()
            with zipfile.ZipFile(inner, "w") as z:
                z.writestr("annex.docx", annex_bytes.getvalue())
            with zipfile.ZipFile(os.path.join(folder, f"{ref}-from-lawyer.zip"), "w", zipfile.ZIP_DEFLATED) as z:
                z.writestr("note.txt", f"{c['label']} {ref}\n{c['note']} {keys['L']}\n{sentence}\n")
                z.writestr("annexes.zip", inner.getvalue())
            add(f"{ref}-from-lawyer.zip", "archive", found=[keys["L"], keys["A"]])

            # 6. A password-protected PDF.
            fc.render([dict(kind="pdf", out=os.path.join(folder, f"{ref}-locked.pdf"), lines=[f"{c['label']} {ref}", sentence],
                            rtl=c["rtl"], size=14, password="world-2026")])
            add(f"{ref}-locked.pdf", "locked", password="world-2026")

            # 7. Handwriting (Latin scripts: the Mac has handwriting fonts for them).
            if c["font"]:
                hand = [f"{c['note']} {keys['H']}", f"{c['label']} {ref}", f"{payer} → {payee}"]
                fc.render([dict(kind="png", out=os.path.join(tmp, f"{ref}-hand.png"), lines=hand, font=c["font"], size=54)])
                fc.handwriting_wobble(os.path.join(tmp, f"{ref}-hand.png"), os.path.join(folder, f"{ref}-handnote.png"))
                add(f"{ref}-handnote.png", "handwriting", check=True, reviewer="\n".join(hand), withheld=[keys["H"]])

            # 8. A recorded interview (journalist cases).
            if persona == "journalist":
                aiff = os.path.join(tmp, f"{ref}.aiff")
                fc.run(["say", "-v", c["voice"], "-o", aiff, c["speech"].format(ref_spoken=spoken(ref), payer=payer, payee=payee)])
                fc.run(["afconvert", "-f", "m4af", "-d", "aac", aiff, os.path.join(folder, f"{ref}-interview.m4a")])
                add(f"{ref}-interview.m4a", "recording", check=True)

            cases.append(dict(id=ref, persona=persona, assignment=assignment, country=cc, language=c["lang"], title=title,
                              payer=payer, payee=payee, amount=amount, date=c["date"], keys=keys, files=files))
    with open(os.path.join(OUT, "cases.json"), "w", encoding="utf-8") as f:
        json.dump(cases, f, ensure_ascii=False, indent=1)
    shutil.rmtree(tmp, ignore_errors=True)
    print(f"{len(cases)} cases, {sum(len(c['files']) for c in cases)} files → {OUT}")


if __name__ == "__main__":
    main()
