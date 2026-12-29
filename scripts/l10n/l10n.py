#!/usr/bin/env python3
"""
CS3 (owner instructions 2026-12-10, Language and Country §1/§5.5; Deep Engineering §3): the string-catalogue machinery.

Catalogue layout (designed so CS3 part B can add the bulk per language without merge conflicts):

  * The Xcode string catalogues (.xcstrings) are BUILD ARTEFACTS of two sources:
      - English source keys: extracted by Xcode from the code (Localizable, Shell), or generated here from stable IDs
        (`sources`: CaseContext from CaseProfessionalContext.swift, WorkCenterJobs from WCJobDefinitionsData.swift);
      - translations: one flat JSON file per catalogue per language, `l10n/translations/<Catalogue>/<lang>.json`.
  * `merge` writes the translation files into the catalogues deterministically (same input -> same bytes, in Xcode's own
    JSON layout). Two people translating two languages touch two different files; if two branches both changed a
    catalogue, resolve by taking either side and re-running `merge` (the catalogue is regenerated, never hand-merged).
  * `check` validates every catalogue for each of the 11 locales and writes docs/localization/COVERAGE.md.

Translation file format:
    {"_meta": {"state": "needs_review", "source": "machine draft …"},
     "plain.key": "Übersetzung",
     "plural.key": {"one": "%lld Fall", "other": "%lld Fälle"}}

Commands:
    l10n.py sources                 regenerate the English source entries of the generated tables
    l10n.py core-keys               rebuild l10n/core-surfaces.json from the core-surface source files
    l10n.py export <lang> [--all]   write l10n/work/<lang>.json: core keys still untranslated in <lang> (en + comment)
    l10n.py merge                   merge every translation file into its catalogue
    l10n.py glossary                merge l10n/glossary/<lang>.json into docs/localization/glossary.json + GLOSSARY.md
    l10n.py validate <lang>         check one language's translation files (writes nothing; safe in parallel)
    l10n.py check [--no-write] [--coverage PATH]
                                    validate all catalogues x 11 locales; exit 1 on broken substitutions or missing core
                                    keys; writes docs/localization/COVERAGE.md (or PATH)
"""

import collections
import glob
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
L10N = os.path.join(ROOT, "l10n")

LOCALES = ["en", "de", "es", "fr", "hi", "it", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"]
TARGETS = LOCALES[1:]
NATIVE = {"en": "English", "de": "Deutsch", "es": "Español", "fr": "Français", "hi": "हिन्दी", "it": "Italiano",
          "ja": "日本語", "ko": "한국어", "pt-BR": "Português (Brasil)", "zh-Hans": "简体中文", "zh-Hant": "繁體中文"}

CATALOGUES = collections.OrderedDict([
    ("Localizable", "Kalsmritikosh/Localizable.xcstrings"),
    ("Shell", "Kalsmritikosh/Localization/Shell.xcstrings"),
    ("CaseContext", "Kalsmritikosh/Localization/CaseContext.xcstrings"),
    ("WorkCenterJobs", "Kalsmritikosh/Localization/WorkCenterJobs.xcstrings"),
    ("Help", "Kalsmritikosh/Localization/Help.xcstrings"),
    ("InfoPlist", "Kalsmritikosh/InfoPlist.xcstrings"),
    ("AppShortcuts", "Kalsmritikosh/AppShortcuts.xcstrings"),
    ("ShareInfoPlist", "KalsmritikoshShare/InfoPlist.xcstrings"),
    ("NetworkHelperInfoPlist", "KalsmritikoshNetworkHelper/InfoPlist.xcstrings"),
    ("ViewerInfoPlist", "KalsmritikoshViewer/KalsmritikoshViewer-InfoPlist.xcstrings"),
    ("Viewer", "KalsmritikoshViewer/Viewer.xcstrings"),
])
GENERATED = {"CaseContext", "WorkCenterJobs", "Help", "Viewer"}
# CS3c — the Help table's English: rendered from the registry by HelpRegistryTests.helpSourceMatches (drift-checked).
HELP_SOURCE = os.path.join(L10N, "help-source.json")
# The English each Help translation was made from; a translation whose English changed since is not merged (stale).
HELP_ENGLISH = os.path.join(L10N, "translations", "Help", "_english.json")

# Plural categories each language needs (CLDR cardinal rules as Xcode uses them for integers).
PLURALS = {"en": ["one", "other"], "de": ["one", "other"], "es": ["one", "other"], "fr": ["one", "other"],
           "hi": ["one", "other"], "it": ["one", "other"], "ja": ["other"], "ko": ["other"], "pt-BR": ["one", "other"],
           "zh-Hans": ["other"], "zh-Hant": ["other"]}

# Core-surface source files (part A scope). "path:a-b" limits a file to a line range.
CORE_FILES = [
    "Kalsmritikosh/UI/RootView.swift", "Kalsmritikosh/UI/HomeView.swift", "Kalsmritikosh/UI/OnboardingView.swift",
    "Kalsmritikosh/UI/WorkProfilePicker.swift", "Kalsmritikosh/UI/LanguageChooser.swift",
    "Kalsmritikosh/UI/CaseContextViews.swift", "Kalsmritikosh/UI/CasesView.swift", "Kalsmritikosh/UI/NavigationAreas.swift",
    "Kalsmritikosh/UI/PaletteCatalog.swift", "Kalsmritikosh/UI/CaseMapWorkspaceView.swift",
    "Kalsmritikosh/UI/CaseMapCanvas.swift", "Kalsmritikosh/UI/CaseMapInspector.swift",
    "Kalsmritikosh/UI/CaseFileView.swift:1-842", "Kalsmritikosh/UI/CaseFileView.swift:1176-1305",
    # The map toolbar, footer, hover card, story layouts and the inspector's blocks (seen in the renders).
    "Kalsmritikosh/UI/CaseMapWorkCommands.swift", "Kalsmritikosh/UI/CaseMapItemWorkBlock.swift",
    "Kalsmritikosh/UI/CaseMapStoryViews.swift", "Kalsmritikosh/UI/CaseMapPresentations.swift",
    "Kalsmritikosh/UI/CaseMapAccessibility.swift", "Kalsmritikosh/UI/CaseMapVersionBar.swift",
    "Kalsmritikosh/UI/CaseMapOriginsBlock.swift", "Kalsmritikosh/UI/CaseMapDrawStoryViews.swift",
]
# Common buttons, errors and alerts used everywhere (their keys in Localizable).
COMMON_KEYS = ["OK", "Cancel", "Done", "Save", "Close", "Delete", "Continue", "Back", "Open", "Edit", "Remove", "Add",
               "Undo", "Retry", "Try again", "Copy", "Export…", "Share…", "Help", "Settings", "Search", "Clear", "Apply",
               "Confirm", "Finish", "Skip", "Not now", "Later", "Yes", "No", "Show", "Hide", "More", "Less", "Next",
               "Previous", "Choose…", "Change…", "History", "Reset", "Something went wrong", "Error", "Warning"]
SHOULD_NOT_TRANSLATE = os.path.join(L10N, "do-not-translate.json")
CORE_SURFACES = os.path.join(L10N, "core-surfaces.json")
COVERAGE_MD = os.path.join(ROOT, "docs", "localization", "COVERAGE.md")


# ---------------------------------------------------------------- Xcode-identical JSON

def dump(o, ind=0):
    sp = "  " * ind
    if isinstance(o, dict):
        if not o:
            return "{\n\n" + sp + "}"
        items = [sp + "  " + json.dumps(k, ensure_ascii=False) + " : " + dump(v, ind + 1) for k, v in o.items()]
        return "{\n" + ",\n".join(items) + "\n" + sp + "}"
    if isinstance(o, list):
        if not o:
            return "[\n\n" + sp + "]"
        return "[\n" + ",\n".join(sp + "  " + dump(v, ind + 1) for v in o) + "\n" + sp + "]"
    return json.dumps(o, ensure_ascii=False)


def load_catalogue(name):
    with open(os.path.join(ROOT, CATALOGUES[name]), encoding="utf-8") as f:
        return json.load(f, object_pairs_hook=collections.OrderedDict)


def save_catalogue(name, d):
    path = os.path.join(ROOT, CATALOGUES[name])
    text = dump(d)
    with open(path, encoding="utf-8") as f:
        if f.read() == text:
            return False
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    return True


def sort_key(k):
    return (k.casefold(), k)


def insert_sorted(strings, key, value):
    """Insert a new key at its place among existing ones (Xcode keeps its own order; we only add)."""
    if key in strings:
        strings[key] = value
        return strings
    items = list(strings.items())
    pos = len(items)
    for i, (k, _) in enumerate(items):
        if sort_key(k) > sort_key(key):
            pos = i
            break
    items.insert(pos, (key, value))
    return collections.OrderedDict(items)


# ---------------------------------------------------------------- placeholders

SPEC = re.compile(r"%(?:(\d+)\$)?([-+ #0]*\d*(?:\.\d+)?)(lld|llu|ld|lu|hhd|hd|d|i|u|x|X|o|f|e|g|@|c|s|S|%)")


def placeholders(s):
    """The placeholders of a format string as a sorted list of (position, type); %% is not a placeholder."""
    out, n = [], 0
    for m in SPEC.finditer(s):
        typ = m.group(3)
        if typ == "%":
            continue
        n += 1
        pos = int(m.group(1)) if m.group(1) else n
        kind = "int" if typ in ("lld", "llu", "ld", "lu", "hhd", "hd", "d", "i", "u", "x", "X", "o") else \
               "float" if typ in ("f", "e", "g") else "object" if typ in ("@", "s", "S", "c") else typ
        out.append((pos, kind))
    return sorted(out)


def unit_values(loc):
    """Every string value of one localization (plain or every plural form)."""
    if not loc:
        return []
    if "stringUnit" in loc:
        return [loc["stringUnit"].get("value", "")]
    if "stringSet" in loc:
        return list(loc["stringSet"].get("values", []))
    out = []
    for var in (loc.get("variations") or {}).values():
        for form in var.values():
            out += unit_values(form)
    return out


def plural_forms(loc):
    return sorted(((loc or {}).get("variations") or {}).get("plural", {}).keys())


def english_value(key, entry):
    en = (entry.get("localizations") or {}).get("en")
    vals = unit_values(en)
    if not vals:
        return key
    if en and "variations" in en:
        return en["variations"].get("plural", {}).get("other", {}).get("stringUnit", {}).get("value", vals[0])
    return vals[0]


def has_letters(s):
    s = SPEC.sub("", s)
    return any(ch.isalpha() for ch in s)


URL = re.compile(r"(?:https?|kalsmritikosh|mailto):[^\s\"”)]+")


# ---------------------------------------------------------------- sources

def unescape_swift(s):
    s = re.sub(r"\\u\{([0-9a-fA-F]+)\}", lambda m: chr(int(m.group(1), 16)), s)
    return s.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


def generated_sources():
    """English source entries of the generated tables: {table: OrderedDict(key -> (english, comment))}."""
    out = {"CaseContext": collections.OrderedDict(), "WorkCenterJobs": collections.OrderedDict(),
           "Help": collections.OrderedDict(), "Viewer": collections.OrderedDict()}
    # iOS gap C11 (2026-12-13) — the iPhone/iPad companion's own words: every ViewerText literal of the viewer target.
    vlit = re.compile(r'ViewerText\.(?:text|format)\(\s*"([^"]+)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*[,)]')
    for f in sorted(glob.glob(os.path.join(ROOT, "KalsmritikoshViewer", "*.swift"))):
        for m in vlit.finditer(open(f, encoding="utf-8").read()):
            out["Viewer"][m.group(1)] = (unescape_swift(m.group(2)), "iPhone/iPad companion (Investigations Made Easy viewer). Keep %1$@-style placeholders and the ▸ menu paths as given.")
    # Help (CS3c) — every topic field, tutorial step, control tooltip and case-map explanation, by stable key.
    if os.path.exists(HELP_SOURCE):
        with open(HELP_SOURCE, encoding="utf-8") as f:
            for key, en in json.load(f, object_pairs_hook=collections.OrderedDict).items():
                out["Help"][key] = (en, help_comment(key))
    # CaseContext — literal keys, assignment types.
    ctx_files = glob.glob(os.path.join(ROOT, "Kalsmritikosh", "**", "*.swift"), recursive=True)
    # CaseReportText (love programme L3 / export language): the case report's fixed words, same table.
    lit = re.compile(r'(?:CaseContextText|CaseReportText|LegalNoticeText)\.(?:text|format)\(\s*"([^"]+)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*[,)]')
    pack = re.compile(r'PackText\(\s*"([^"]+)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*\)')
    for f in sorted(ctx_files):
        src = open(f, encoding="utf-8").read()
        for m in lit.finditer(src):
            comment = "Professional context of a case (CS2)."
            if m.group(1).startswith("legal."):
                comment = LEGAL_COMMENT
            elif m.group(1).startswith("report."):
                comment = ("Case report text, written in the export language when the report is issued. Keep Markdown marks "
                           "(**bold**, _italic_, “quotes”) and every placeholder as given.")
            out["CaseContext"][m.group(1)] = (unescape_swift(m.group(2)), comment)
        # CS4 — procedure-pack words (the PackText literals of the bundled packs).
        for m in pack.finditer(src):
            out["CaseContext"][m.group(1)] = (unescape_swift(m.group(2)), "Country procedure pack (CS4): a term, field, rule or label of a pilot pack. Keep official terms (CNR, Line of enquiry…) as given.")
    # Owner 2026-12-12: the legal notices (Settings ▸ Legal & Privacy) in the interface language — the bodies are the
    # constants of LegalNotice.swift, by property name; the English text governs.
    for prop, en in legal_notice_bodies().items():
        out["CaseContext"][f"legal.{prop}"] = (en, LEGAL_COMMENT)
    pc = open(os.path.join(ROOT, "SyncCore/CaseDomain/CaseIdentity.swift"), encoding="utf-8").read()
    for m in re.finditer(r'a\(\.(\w+),\s*"(\w+)",\s*"((?:[^"\\]|\\.)*)"', pc):
        out["CaseContext"][f"context.assignment.{m.group(1)}.{m.group(2)}"] = (
            unescape_swift(m.group(3)), f"Assignment type of the profession '{m.group(1)}' (New case sheet, case header).")
    # WorkCenterJobs — every [key, English] pair of the explicit definitions, plus the engine's own keys.
    data = open(os.path.join(ROOT, "Kalsmritikosh/WorkCenter/WCJobDefinitionsData.swift"), encoding="utf-8").read()
    js = data[data.index('##"""') + 5:data.rindex('"""##')]
    doc = json.loads(js)
    pairs = collections.OrderedDict()

    def walk(o, ctx):
        if isinstance(o, dict):
            for k, v in o.items():
                walk(v, ctx + [k])
        elif isinstance(o, list):
            if len(o) == 2 and all(isinstance(x, str) for x in o) and o[0].startswith("wc."):
                key, en = o
                if key in pairs and pairs[key][0] != en:
                    pairs[key + "#conflict"] = (en, "")
                pairs.setdefault(key, (en, "Work Center job text (" + ".".join(c for c in ctx if not c.isdigit())[-60:] + ")."))
            else:
                for v in o:
                    walk(v, ctx)
    walk(doc, [])
    conflicts = [k for k in pairs if k.endswith("#conflict")]
    if conflicts:
        print("WorkCenterJobs: keys with two English values:", conflicts[:5], file=sys.stderr)
    for k in conflicts:
        del pairs[k]
    for f in ["Kalsmritikosh/WorkCenter/WCJobDefinitions.swift", "Kalsmritikosh/WorkCenter/WorkCenterEngine.swift",
              "Kalsmritikosh/UI/WorkCenterView.swift"]:
        p = os.path.join(ROOT, f)
        if not os.path.exists(p):
            continue
        src = open(p, encoding="utf-8").read()
        for m in re.finditer(r'lookup\(\s*"(wc\.[^"\\]+)"\s*,\s*"((?:[^"\\]|\\.)*)"', src):
            pairs[m.group(1)] = (unescape_swift(m.group(2)), "Work Center screen text.")
    eng = open(os.path.join(ROOT, "Kalsmritikosh/WorkCenter/WorkCenterEngine.swift"), encoding="utf-8").read()
    i = eng.index("static func englishName(_ code: String) -> String {")
    # Only englishName's own switch: stop at its `default:` (the next function, `icon`, holds SF Symbol names).
    j = eng.index("default:", i)
    for m in re.finditer(r'case "(\w+)":\s*return "((?:[^"\\]|\\.)*)"', eng[i:j]):
        pairs[f"wc.docType.{m.group(1)}"] = (unescape_swift(m.group(2)), f"Name of the document type {m.group(1)}.")
    out["WorkCenterJobs"] = pairs
    return out


LEGAL_COMMENT = ("Legal notice (Settings ▸ Legal & Privacy, owner 2026-12-12), shown as a machine translation; the English text "
                 "governs. Translate faithfully and completely; keep Investigations Made Easy, Apple, App Store, Anthropic (Claude), "
                 "amounts, numbers and plan names exactly as given.")
LEGAL_NOTICE_PROPS = ["disclaimerHeadline", "accuracyStatement", "aiOutputStatement", "privacyStatement", "termsStatement",
                      "noRelationshipStatement", "sopStatement", "liabilityStatement", "responsibilityStatement",
                      "subscriptionStatement", "changesStatement", "thirdPartyStatement"]


def swift_multiline_value(body, indent):
    """The value of a Swift multi-line string literal: indentation of the closing delimiter removed, a line ending in a
    backslash joined to the next without a line break."""
    out = ""
    lines = body.split("\n")
    for i, line in enumerate(lines):
        line = line[len(indent):] if line.startswith(indent) else line.lstrip()
        if line.endswith("\\") and not line.endswith("\\\\"):
            out += line[:-1]
        else:
            out += line + ("\n" if i < len(lines) - 1 else "")
    return unescape_swift(out)


def legal_notice_bodies():
    src = open(os.path.join(ROOT, "Kalsmritikosh/Core/LegalNotice.swift"), encoding="utf-8").read()
    found = collections.OrderedDict()
    for m in re.finditer(r'public static let (\w+)\s*=\s*"""\n(.*?)\n([ \t]*)"""', src, re.S):
        found[m.group(1)] = swift_multiline_value(m.group(2), m.group(3))
    for m in re.finditer(r'public static let (\w+)\s*=\s*"((?:[^"\\]|\\.)*)"', src):
        found.setdefault(m.group(1), unescape_swift(m.group(2)))
    missing = [p for p in LEGAL_NOTICE_PROPS if p not in found]
    if missing:
        print("LegalNotice.swift: constants not found:", missing, file=sys.stderr)
    return collections.OrderedDict((p, found[p]) for p in LEGAL_NOTICE_PROPS if p in found)


def help_comment(key):
    parts = key.split(".")
    if parts[1] == "kind":
        return "Help: the title of a section of the Guide."
    if parts[1] == "tutorialPath":
        return "Help: the name of a tutorial."
    if parts[1] == "tutorial":
        return f"Help: a tutorial step's {parts[-1]} (step '{parts[2]}'). Keep control names in quotation marks as the controls show them."
    if parts[1] == "control":
        return "Help: the tooltip and VoiceOver hint of the control named in the key. Keep control names as the controls show them."
    if parts[1] == "caseMap":
        return f"Help: the case map's explanation of a {parts[2]} ('{parts[3]}')."
    field = parts[-1] if not parts[-1].isdigit() else parts[-2]
    return f"Help topic '{'.'.join(parts[1:-1] if field in ('title', 'summary') else parts[1:-2])}': its {field}. Keep control names in quotation marks as the controls show them."


def help_english():
    if not os.path.exists(HELP_ENGLISH):
        return {}
    with open(HELP_ENGLISH, encoding="utf-8") as f:
        return json.load(f)


def cmd_sources():
    for table, entries in generated_sources().items():
        d = load_catalogue(table)
        old = d["strings"]
        new = collections.OrderedDict()
        for key in sorted(entries, key=sort_key):
            en, comment = entries[key]
            entry = collections.OrderedDict(old.get(key, {}))
            entry["comment"] = comment
            entry["extractionState"] = "manual"
            locs = collections.OrderedDict(entry.get("localizations", {}))
            enloc = locs.get("en")
            if not (enloc and "variations" in enloc):
                locs["en"] = {"stringUnit": collections.OrderedDict([("state", "translated"), ("value", en)])}
            entry["localizations"] = collections.OrderedDict(sorted(locs.items()))
            # Xcode's own key order inside an entry.
            ordered = collections.OrderedDict()
            for k in ("comment", "extractionState", "localizations", "shouldTranslate"):
                if k in entry:
                    ordered[k] = entry[k]
            new[key] = ordered
        removed = [k for k in old if k not in entries]
        d["strings"] = new
        changed = save_catalogue(table, d)
        print(f"{table}: {len(new)} source keys ({'written' if changed else 'unchanged'}; {len(removed)} no longer in the code removed)")


# ---------------------------------------------------------------- core keys

def swift_literal_regex(s):
    parts, buf, i = [], "", 0
    while i < len(s):
        if s.startswith("\\(", i):
            depth, j = 1, i + 2
            while j < len(s) and depth:
                depth += {"(": 1, ")": -1}.get(s[j], 0)
                j += 1
            parts += [("lit", buf), ("arg", None)]
            buf, i = "", j
            continue
        if s[i] == "\\" and i + 1 < len(s):
            m = re.match(r"\\u\{([0-9a-fA-F]+)\}", s[i:])
            if m:
                buf += chr(int(m.group(1), 16))
                i += len(m.group(0))
                continue
            buf += {"n": "\n", "t": "\t", '"': '"', "\\": "\\"}.get(s[i + 1], s[i + 1])
            i += 2
            continue
        buf += s[i]
        i += 1
    parts.append(("lit", buf))
    rx = "^" + "".join(re.escape(v.replace("%", "%%")) if k == "lit" else r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f|lf|u|llu)"
                       for k, v in parts) + "$"
    return rx, any(k == "arg" for k, _ in parts), buf if len(parts) == 1 else None


def cmd_core_keys():
    cat = load_catalogue("Localizable")["strings"]
    keys = list(cat.keys())
    lit = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
    found = set()
    per_file = collections.OrderedDict()
    for spec in CORE_FILES:
        path, rng = (spec.split(":") + [None])[:2]
        lines = open(os.path.join(ROOT, path), encoding="utf-8").read().split("\n")
        if rng:
            a, b = map(int, rng.split("-"))
            lines = lines[a - 1:b]
        src = "\n".join(lines)
        here = set()
        for m in lit.finditer(src):
            s = m.group(1)
            if not s.strip():
                continue
            rx, has_arg, plain = swift_literal_regex(s)
            if not has_arg:
                if plain in cat:
                    here.add(plain)
            else:
                r = re.compile(rx)
                here.update(k for k in keys if r.match(k))
        per_file[spec] = len(here)
        found |= here
    found |= {k for k in COMMON_KEYS if k in cat}
    core = collections.OrderedDict([
        ("_about", "Core surfaces of CS3 part A (generated by scripts/l10n/l10n.py core-keys). '*' = every key of the catalogue."),
        ("Shell", "*"), ("CaseContext", "*"), ("InfoPlist", "*"), ("AppShortcuts", "*"), ("ShareInfoPlist", "*"),
        ("NetworkHelperInfoPlist", "*"), ("ViewerInfoPlist", "*"), ("Viewer", "*"),
        ("Localizable", sorted(found, key=sort_key)),
    ])
    with open(CORE_SURFACES, "w", encoding="utf-8") as f:
        f.write(json.dumps(core, ensure_ascii=False, indent=1) + "\n")
    for k, v in per_file.items():
        print(f"  {k}: {v}")
    print(f"core Localizable keys: {len(found)}")


def core_keys():
    with open(CORE_SURFACES, encoding="utf-8") as f:
        core = json.load(f)
    out = {}
    for name in CATALOGUES:
        spec = core.get(name)
        if spec == "*":
            out[name] = set(load_catalogue(name)["strings"].keys())
        elif isinstance(spec, list):
            out[name] = set(spec)
        else:
            out[name] = set()
    return out


def do_not_translate():
    if not os.path.exists(SHOULD_NOT_TRANSLATE):
        return {}
    with open(SHOULD_NOT_TRANSLATE, encoding="utf-8") as f:
        d = json.load(f)
    return {k: v for k, v in d.items() if not k.startswith("_")}


# ---------------------------------------------------------------- export / merge

def translation_files():
    out = []
    for path in sorted(glob.glob(os.path.join(L10N, "translations", "*", "*.json"))):
        cat = os.path.basename(os.path.dirname(path))
        lang = os.path.splitext(os.path.basename(path))[0]
        if lang.startswith("_"):      # bookkeeping (Help/_english.json), not a language
            continue
        out.append((cat, lang, path))
    return out


def load_translations(cat, lang):
    p = os.path.join(L10N, "translations", cat, f"{lang}.json")
    if not os.path.exists(p):
        return {}
    with open(p, encoding="utf-8") as f:
        return json.load(f, object_pairs_hook=collections.OrderedDict)


def cmd_export(lang, everything=False):
    core = core_keys()
    dnt = do_not_translate()
    work = collections.OrderedDict()
    for name in CATALOGUES:
        cat = load_catalogue(name)["strings"]
        have = load_translations(name, lang)
        rows = []
        for key, entry in cat.items():
            if key not in core[name] and not everything:
                continue
            if key in have or key in dnt.get(name, {}) or entry.get("shouldTranslate") is False:
                continue
            en = english_value(key, entry)
            if not has_letters(en):
                continue
            row = collections.OrderedDict([("key", key), ("en", en)])
            enloc0 = (entry.get("localizations") or {}).get("en") or {}
            if "stringSet" in enloc0:
                row["set"] = enloc0["stringSet"]["values"]
            if entry.get("comment"):
                row["comment"] = entry["comment"]
            enloc = (entry.get("localizations") or {}).get("en")
            if enloc and "variations" in enloc:
                row["plural"] = {f: unit_values(v)[0] for f, v in enloc["variations"]["plural"].items()}
                row["needs"] = PLURALS[lang]
            rows.append(row)
        if rows:
            work[name] = rows
    os.makedirs(os.path.join(L10N, "work"), exist_ok=True)
    out = os.path.join(L10N, "work", f"{lang}.json")
    with open(out, "w", encoding="utf-8") as f:
        f.write(json.dumps(work, ensure_ascii=False, indent=1) + "\n")
    print(f"{out}: " + ", ".join(f"{k} {len(v)}" for k, v in work.items()))


def localization_for(value, state):
    if isinstance(value, list):   # an App Shortcuts phrase set
        return {"stringSet": collections.OrderedDict([("state", state), ("values", value)])}
    if isinstance(value, dict):
        plural = collections.OrderedDict()
        for form in ("zero", "one", "two", "few", "many", "other"):
            if form in value:
                plural[form] = {"stringUnit": collections.OrderedDict([("state", state), ("value", value[form])])}
        return {"variations": {"plural": plural}}
    return {"stringUnit": collections.OrderedDict([("state", state), ("value", value)])}


# One universal app (owner 2026-12-26): English text that names the Mac gets an iPhone/iPad wording through the catalogue's
# "vary by device" — the Mac keeps its exact text ("mac"), every other device reads "other". Applied on every merge, so a
# regenerated catalogue never loses it. A plural string cannot be varied (a fallback cannot be varied further): left as is.
# Most specific first: a longer phrase is replaced before a shorter one inside it (PlatformWording.rules: the same list).
DEVICE_RULES = [
    (r"\bTouch ID or your Mac password\b", "Face ID, Touch ID or the device passcode"),
    (r"\bwhen the Mac sleeps or the screen locks\b", "when the screen locks"),
    (r"\bthe Mac's start-up disk\b", "the device's storage"),
    (r"\bwhen macOS allows it\b", "when the system allows it"),
    (r"\bmacOS hands\b", "The system hands"),
    (r"\bthe Macs signed in\b", "the devices signed in"),
    (r"\bthe team's Macs\b", "the team's devices"),
    (r"\bseveral Macs\b", "several devices"),
    (r"\bThe app relaunches\b", "The app switches to it"),
    (r"\bFinder tags\b", "tags"),
    (r"\bthe Finder\b", "the Files app"),
    (r"\bFinder\b", "Files"),
    (r"\bRight-click\b", "Touch and hold"),
    (r"\bright-click\b", "touch and hold"),
    (r"\bControl-click\b", "Touch and hold"),
    (r"\bcontrol-click\b", "touch and hold"),
    (r"\bthis Mac\b", "this device"),
    (r"\bThis Mac\b", "This device"),
    (r"\byour Mac\b", "your device"),
    (r"\bYour Mac\b", "Your device"),
    (r"\bmy Mac\b", "my device"),
    (r"\bEach Mac\b", "Each device"),
    (r"\ba Mac that\b", "a device that"),
    (r"\bthe Mac's\b", "the device's"),
    (r"\bThe Mac's\b", "The device's"),
    (r"\banother Mac\b", "another device"),
    (r"\bAnother Mac\b", "Another device"),
    (r"\ba new Mac\b", "a new device"),
    (r"\bthe new Mac\b", "the new device"),
    (r"\bthe old Mac\b", "the old device"),
    (r"\bThe old Mac\b", "The old device"),
]


# Only the universal app's own catalogues: in the iPhone companion (Viewer) "your Mac" means the Mac.
DEVICE_VARIED = {"Localizable", "Shell", "CaseContext", "WorkCenterJobs", "Help"}


def device_wording(text):
    for pattern, replacement in DEVICE_RULES:
        text = re.sub(pattern, replacement, text)
    return text


def apply_device_variations(strings):
    varied = 0
    for key in list(strings.keys()):
        entry = strings[key]
        locs = entry.get("localizations") or {}
        en = locs.get("en")
        if en is None:
            en = collections.OrderedDict([("stringUnit", collections.OrderedDict([("state", "translated"), ("value", key)]))])
        if "stringUnit" not in en:
            continue                      # already varied, or plural (cannot be varied by device)
        value = en["stringUnit"].get("value", "")
        other = device_wording(value)
        if other == value:
            continue
        mac = collections.OrderedDict(en)
        oth = collections.OrderedDict([("stringUnit", collections.OrderedDict(en["stringUnit"]))])
        oth["stringUnit"]["value"] = other
        new_locs = collections.OrderedDict(locs)
        new_locs["en"] = collections.OrderedDict([("variations", collections.OrderedDict(
            [("device", collections.OrderedDict([("mac", mac), ("other", oth)]))]))])
        e = collections.OrderedDict(entry)
        e["localizations"] = collections.OrderedDict(sorted(new_locs.items(), key=lambda kv: kv[0]))
        strings[key] = e
        varied += 1
    return varied


def cmd_merge():
    dnt = do_not_translate()
    by_cat = collections.defaultdict(list)
    for cat, lang, path in translation_files():
        by_cat[cat].append(lang)
    made_from = help_english()
    for name in CATALOGUES:
        d = load_catalogue(name)
        strings = d["strings"]
        applied = skipped = stale = 0
        # do-not-translate marks
        for key in dnt.get(name, {}):
            if key in strings and strings[key].get("shouldTranslate") is not False:
                e = collections.OrderedDict(strings[key])
                e["shouldTranslate"] = False
                strings[key] = e
        for lang in sorted(by_cat.get(name, [])):
            tr = load_translations(name, lang)
            state = (tr.get("_meta") or {}).get("state", "needs_review")
            for key, value in tr.items():
                if key.startswith("_"):
                    continue
                if key not in strings:
                    skipped += 1
                    continue
                entry = collections.OrderedDict(strings[key])
                locs = collections.OrderedDict(entry.get("localizations", {}))
                if name == "Help" and lang != "en" and made_from.get(key) != english_value(key, entry):
                    # The English changed since this was translated: the new English shows until it is translated again.
                    locs.pop(lang, None)
                    entry["localizations"] = locs
                    strings[key] = entry
                    stale += 1
                    continue
                st = "translated" if lang == "en" else state
                locs[lang] = localization_for(value, st)
                entry["localizations"] = collections.OrderedDict(sorted(locs.items(), key=lambda kv: kv[0]))
                strings[key] = entry
                applied += 1
        if name in DEVICE_VARIED:
            apply_device_variations(strings)
        changed = save_catalogue(name, d)
        if applied or skipped or changed or stale:
            extra = f", {stale} stale (English changed since translated; not merged)" if stale else ""
            print(f"{name}: {applied} translations merged, {skipped} keys not in the catalogue{extra}{' (written)' if changed else ''}")


# ---------------------------------------------------------------- check

def other_languages_on():
    """Owner 2026-12-22: this release ships English only — `InterfaceLanguage.otherLanguagesOn` is the switch. While it is
    off, a core key without a translation (a new or changed English sentence) is LISTED as to be translated before the
    languages are turned on, not failed; every other check (substitutions, plurals, links) still fails."""
    src = open(os.path.join(ROOT, "Kalsmritikosh/Localization/InterfaceLanguage.swift"), encoding="utf-8").read()
    return re.search(r"static let otherLanguagesOn = true", src) is not None


def cmd_check(write=True, out_path=None):
    core = core_keys()
    languages_on = other_languages_on()
    to_translate = collections.OrderedDict()
    dnt = do_not_translate()
    failures, report = [], []
    totals = collections.OrderedDict((l, [0, 0]) for l in TARGETS)            # core: translated, needed
    all_totals = collections.OrderedDict((l, [0, 0]) for l in TARGETS)        # every key
    fallbacks = collections.Counter()
    rows = []
    sources = generated_sources()
    gen_cov = {}
    for t, entries in sources.items():
        have = set(load_catalogue(t)["strings"].keys())
        gen_cov[t] = (len(set(entries) & have), len(entries))
        if set(entries) - have:
            failures.append(f"{t}: {len(set(entries) - have)} generated keys missing from the catalogue (run `l10n.py sources`)")
        if t == "Help":
            cat = load_catalogue(t)["strings"]
            changed = [k for k, (en, _) in entries.items() if k in cat and english_value(k, cat[k]) != en]
            if changed:
                failures.append(f"Help: {len(changed)} keys whose English differs from l10n/help-source.json (run `l10n.py sources` then `merge`)")
    help_ids = set(re.findall(r'id: "([a-z0-9-]+)"', open(os.path.join(ROOT, "Kalsmritikosh/UI/Help/HelpRegistry.swift"), encoding="utf-8").read()))
    for name in CATALOGUES:
        strings = load_catalogue(name)["strings"]
        per = collections.OrderedDict((l, [0, 0, 0, 0]) for l in TARGETS)  # translated, translatable, core translated, core needed
        for key, entry in strings.items():
            en = english_value(key, entry)
            en_loc = (entry.get("localizations") or {}).get("en")
            en_forms = plural_forms(en_loc)
            en_ph = placeholders(en)
            locs = entry.get("localizations") or {}
            valid_fallback = entry.get("shouldTranslate") is False or key in dnt.get(name, {}) or not has_letters(en)
            if valid_fallback:
                fallbacks[name] += 1
            for m in re.findall(r"kalsmritikosh://help/([a-z0-9-]+)", en):
                if m not in help_ids:
                    failures.append(f"{name} '{key}': help link to unknown topic '{m}'")
            for lang in TARGETS:
                loc = locs.get(lang)
                vals = unit_values(loc)
                is_core = key in core[name]
                if not valid_fallback:
                    per[lang][1] += 1
                    if is_core:
                        per[lang][3] += 1
                if not vals:
                    if is_core and not valid_fallback:
                        if languages_on:
                            failures.append(f"{name} [{lang}] missing core key: {key!r}")
                        else:
                            to_translate.setdefault(f"{name}: {key}", []).append(lang)
                    continue
                if not valid_fallback:
                    per[lang][0] += 1
                    if is_core:
                        per[lang][2] += 1
                # substitutions
                if loc and "variations" in loc:
                    forms = plural_forms(loc)
                    need = PLURALS[lang]
                    if "other" not in forms:
                        failures.append(f"{name} [{lang}] '{key}': plural without 'other'")
                    if en_forms and not set(need) <= set(forms) and not (lang in ("ja", "ko", "zh-Hans", "zh-Hant")):
                        failures.append(f"{name} [{lang}] '{key}': plural forms {forms}, needs {need}")
                    for form, v in loc["variations"].get("plural", {}).items():
                        val = unit_values(v)[0]
                        ph = placeholders(val)
                        # a plural form may drop the number ("one" -> "Ein Fall") but never change or add a placeholder
                        if not set(ph) <= set(en_ph) or (form == "other" and ph != en_ph):
                            failures.append(f"{name} [{lang}] '{key}' ({form}): placeholders {ph} != source {en_ph}")
                else:
                    if en_forms:
                        failures.append(f"{name} [{lang}] '{key}': the source has plural forms, the translation has none")
                    for val in vals:
                        if loc and "stringSet" in loc:
                            continue
                        if placeholders(val) != en_ph:
                            failures.append(f"{name} [{lang}] '{key}': placeholders {placeholders(val)} != source {en_ph}")
                for u in URL.findall(en):
                    if not any(u in v for v in vals):
                        failures.append(f"{name} [{lang}] '{key}': link {u} changed or dropped")
        for lang in TARGETS:
            totals[lang][0] += per[lang][2]
            totals[lang][1] += per[lang][3]
            all_totals[lang][0] += per[lang][0]
            all_totals[lang][1] += per[lang][1]
        rows.append((name, len(strings), per))
    # ------------------------------------------------------------ report
    def pct(a, b):
        return "—" if b == 0 else f"{100.0 * a / b:.1f} %"
    out = ["# Interface language coverage (generated)", "",
           "Generated by `python3 scripts/l10n/l10n.py check` — do not edit by hand. Interface languages only: search, OCR, "
           "speech, AI and content translation are declared separately in `LANGUAGE_SUPPORT.md`; validated country "
           "workflows are a separate list (CS4).", "",
           "**State of every non-English translation: machine draft (`needs_review`) until a native professional reviewer "
           "signs it off (owner task).** A key without a translation shows its English text.", "",
           "Valid source-language fallbacks are not counted as missing: keys marked do-not-translate (product and file "
           "names, identifiers, native language names, official acronyms — `l10n/do-not-translate.json`) and keys with no "
           "words (`%@ · %@`, `—`).", "",
           "## Core surfaces (CS3 part A scope; a missing key fails CI)", "",
           "| Language | Translated | Needed | Coverage |", "|---|---:|---:|---:|"]
    for lang in TARGETS:
        a, b = totals[lang]
        out.append(f"| {NATIVE[lang]} ({lang}) | {a} | {b} | {pct(a, b)} |")
    out += ["", "## Every key in every catalogue (reported, not failed)", "",
            "| Language | Translated | Translatable | Coverage |", "|---|---:|---:|---:|"]
    for lang in TARGETS:
        a, b = all_totals[lang]
        out.append(f"| {NATIVE[lang]} ({lang}) | {a} | {b} | {pct(a, b)} |")
    out += ["", "## Per catalogue", "", "| Catalogue | Keys | Valid fallbacks | " + " | ".join(TARGETS) + " |",
            "|---|---:|---:|" + "---:|" * len(TARGETS)]
    for name, n, per in rows:
        out.append(f"| {name} (`{CATALOGUES[name]}`) | {n} | {fallbacks[name]} | " +
                   " | ".join(pct(per[l][0], per[l][1]) for l in TARGETS) + " |")
    out += ["", "## Generated template coverage", "",
            "Keys the generators emit that are present in their catalogue (the English source of every Work Center job "
            "and every professional-context label):", ""]
    for t, (a, b) in gen_cov.items():
        out.append(f"- {t}: {a} / {b}")
    if not languages_on:
        # Help sentences whose English changed since they were translated (merge leaves them in English).
        made_from = help_english()
        for k, (en, _) in sources.get("Help", {}).items():
            if made_from.get(k) is not None and made_from.get(k) != en:
                to_translate.setdefault(f"Help: {k}", []).extend(TARGETS)
        out += ["", "## English only in this release (owner 2026-12-22)", "",
                "`InterfaceLanguage.otherLanguagesOn` is off: the app shows English on every device and the ten translations "
                "are kept for a later release. Sentences to translate before the languages are turned on "
                f"(not failed while off): **{len(to_translate)}**", ""]
        out += [f"- {k} ({len(v)} languages)" for k, v in to_translate.items()]
    out += ["", f"## Checks", "", f"- Broken substitutions, plural forms, help links and missing core keys found: **{len(failures)}**"]
    if failures:
        out += [f"  - {f}" for f in failures[:50]]
    text = "\n".join(out) + "\n"
    if write:
        target = out_path or COVERAGE_MD
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, "w", encoding="utf-8") as f:
            f.write(text)
    if not out_path:
        print(text)
    if failures:
        print(f"FAILED: {len(failures)} problem(s)", file=sys.stderr)
        return 1
    print("All catalogues pass: no broken substitution, plural or help link; every core key translated in every language.")
    return 0


def cmd_validate(lang):
    """Check one language's translation files against the catalogues' English, writing nothing (safe to run in parallel)."""
    problems, n = [], 0
    for name in CATALOGUES:
        tr = load_translations(name, lang)
        if not tr:
            continue
        strings = load_catalogue(name)["strings"]
        for key, value in tr.items():
            if key.startswith("_"):
                continue
            n += 1
            if key not in strings:
                problems.append(f"{name}: unknown key {key!r}")
                continue
            entry = strings[key]
            en = english_value(key, entry)
            enloc = (entry.get("localizations") or {}).get("en") or {}
            src_ph = placeholders(en)
            if "variations" in enloc:
                if not isinstance(value, dict):
                    problems.append(f"{name} {key!r}: needs plural forms {PLURALS[lang]}")
                    continue
                missing = [f for f in PLURALS[lang] if f not in value]
                if missing:
                    problems.append(f"{name} {key!r}: plural forms missing {missing}")
                for form, v in value.items():
                    ph = placeholders(v)
                    if not set(ph) <= set(src_ph) or (form == "other" and ph != src_ph):
                        problems.append(f"{name} {key!r} ({form}): placeholders {ph} != {src_ph}")
            elif "stringSet" in enloc:
                if not isinstance(value, list) or not all("${applicationName}" in v for v in value):
                    problems.append(f"{name} {key!r}: needs a list of phrases, each with ${{applicationName}}")
            else:
                if not isinstance(value, str):
                    problems.append(f"{name} {key!r}: needs a plain string")
                    continue
                if placeholders(value) != src_ph:
                    problems.append(f"{name} {key!r}: placeholders {placeholders(value)} != {src_ph}")
                for u in URL.findall(en):
                    if u not in value:
                        problems.append(f"{name} {key!r}: link {u} missing")
    for p in problems:
        print(p)
    print(f"{lang}: {n} translations checked, {len(problems)} problem(s)")
    return 1 if problems else 0


def cmd_glossary():
    """Merge l10n/glossary/<lang>.json into docs/localization/glossary.json (perLanguage) and write GLOSSARY.md."""
    gpath = os.path.join(ROOT, "docs", "localization", "glossary.json")
    with open(gpath, encoding="utf-8") as f:
        g = json.load(f, object_pairs_hook=collections.OrderedDict)
    per = collections.OrderedDict()
    for lang in TARGETS:
        p = os.path.join(L10N, "glossary", f"{lang}.json")
        if os.path.exists(p):
            with open(p, encoding="utf-8") as f:
                per[lang] = json.load(f, object_pairs_hook=collections.OrderedDict)
    g["perLanguage"] = per
    with open(gpath, "w", encoding="utf-8") as f:
        f.write(json.dumps(g, ensure_ascii=False, indent=1) + "\n")
    md = ["# Interface glossary", "",
          "Generated from `docs/localization/glossary.json` by `python3 scripts/l10n/l10n.py glossary` (the per-language terms "
          "come from `l10n/glossary/<lang>.json`). Keyed by stable concept ID; the catalogue keys built from each concept are "
          "listed in the JSON. **Every non-English term is a machine draft until a native professional reviewer signs it off.**", "",
          "Kept in the original language in every interface language:", "",
          "- Names: " + ", ".join(g["keepOriginalEverywhere"]["names"]),
          "- Official acronyms: " + ", ".join(g["keepOriginalEverywhere"]["acronyms"]),
          "- Never translated: " + "; ".join(g["keepOriginalEverywhere"]["never"]), ""]
    langs = [l for l in TARGETS if l in per]
    md.append("| Concept ID | English | " + " | ".join(langs) + " |")
    md.append("|---|---|" + "---|" * len(langs))
    for cid, c in g["concepts"].items():
        row = [f"`{cid}`", c["en"] + (f" (keep: {', '.join(c['keepOriginal'])})" if c.get("keepOriginal") else "")]
        for l in langs:
            t = per[l].get(cid, {})
            term = t.get("term", "—") if isinstance(t, dict) else str(t)
            row.append(term.replace("|", "/"))
        md.append("| " + " | ".join(row) + " |")
    md += ["", "## Accepted synonyms (the ⌘K palette also matches the noun aliases in the Shell table)", ""]
    for cid, c in g["concepts"].items():
        syn = []
        if c.get("synonymsEn"):
            syn.append("en: " + ", ".join(c["synonymsEn"]))
        for l in langs:
            t = per[l].get(cid, {})
            if isinstance(t, dict) and t.get("synonyms"):
                syn.append(f"{l}: " + ", ".join(t["synonyms"]))
        if syn:
            md.append(f"- `{cid}` — " + " · ".join(syn))
    with open(os.path.join(ROOT, "docs", "localization", "GLOSSARY.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(md) + "\n")
    print(f"glossary: {len(g['concepts'])} concepts x {len(langs)} languages")


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    cmd = argv[1]
    if cmd == "sources":
        cmd_sources()
    elif cmd == "core-keys":
        cmd_core_keys()
    elif cmd == "export":
        cmd_export(argv[2], "--all" in argv)
    elif cmd == "merge":
        cmd_merge()
    elif cmd == "glossary":
        cmd_glossary()
    elif cmd == "validate":
        return cmd_validate(argv[2])
    elif cmd == "check":
        out = argv[argv.index("--coverage") + 1] if "--coverage" in argv else None
        return cmd_check(write="--no-write" not in argv, out_path=out)
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
