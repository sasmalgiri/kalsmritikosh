#!/usr/bin/env bash
# CS3 (owner instructions 2026-12-10, Language and Country §5.5) — every string catalogue, for each of the 11 interface
# locales: no broken substitution (placeholder count/type), plural forms where the source has them, valid help links,
# the generated tables complete (Work Center jobs, professional context), and every core-surface key translated (a
# do-not-translate name or a key with no words is a valid source-language fallback, not a missing translation). The
# remaining coverage per language is REPORTED in docs/localization/COVERAGE.md, which must be current.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
TMP="$(mktemp "${TMPDIR:-/tmp}/cs3-coverage.XXXXXX")"   # portable: GNU mktemp needs the X's (CI 48722494406 got an empty path)
trap 'rm -f "$TMP"' EXIT
if ! python3 scripts/l10n/l10n.py check --coverage "$TMP" > /dev/null; then
  python3 scripts/l10n/l10n.py check --no-write | grep -E "^\s+- |FAILED" | head -40
  echo "::error::CS3 localization: a catalogue has a broken substitution, plural or help link, or a core key is missing."
  exit 1
fi
if ! diff -q "$TMP" docs/localization/COVERAGE.md > /dev/null; then
  # Show what differs (python3 $(python3 --version 2>&1)): the committed list is generated on macOS.
  python3 --version
  diff -u docs/localization/COVERAGE.md "$TMP" | head -60
  echo "::error::CS3 localization: docs/localization/COVERAGE.md is out of date — run: python3 scripts/l10n/l10n.py check"
  exit 1
fi
echo "Localization catalogues clean: 11 locales, no broken substitution, every core key translated; coverage list current."
