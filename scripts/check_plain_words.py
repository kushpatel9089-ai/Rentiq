"""Automated plain-language checker for Rentiq Admin UI strings.

Scans shared/i18n/*.json, frontend/i18n/*.json, and visible text in simplified
Phase 2 HTML pages for banned technical words. Exits 1 if any are found.
"""
import json
import os
import re
import sys

BANNED_CASE_SENSITIVE = [
    r"\bAPI\b", r"\bJSON\b", r"\bUID\b", r"\bKYC\b", r"\bGSTIN\b", r"\bIST\b",
]
BANNED_INSENSITIVE = [
    r"\bdocument\b", r"\bcollection\b", r"\bfield\b", r"\bpayload\b",
    r"\bendpoint\b", r"\btoken\b", r"\bcache\b", r"\bquery\b", r"\benum\b",
    r"\bboolean\b", r"\bnull\b", r"\bundefined\b", r"\btimestamp\b",
    r"\bflag\b", r"\bconfig\b", r"\bschema\b", r"\bwebhook\b", r"\bcron\b",
    r"\bserver\b", r"\bdatabase\b", r"\b404\b", r"\b500\b", r"\bescrow\b",
    r"\bpayout\b", r"\bpayouts\b",
]


def check_text(label: str, text: str, errors: list) -> None:
    for pat in BANNED_CASE_SENSITIVE:
        if re.search(pat, text):
            errors.append(f"{label}: banned term matching {pat} in -> {text[:90]!r}")
    for pat in BANNED_INSENSITIVE:
        if re.search(pat, text, flags=re.IGNORECASE):
            errors.append(f"{label}: banned term matching {pat} in -> {text[:90]!r}")


def walk_json(prefix: str, obj, errors: list) -> None:
    if isinstance(obj, dict):
        for k, v in obj.items():
            walk_json(f"{prefix}.{k}", v, errors)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            walk_json(f"{prefix}[{i}]", v, errors)
    elif isinstance(obj, str):
        check_text(prefix, obj, errors)


def strip_html_to_visible(html: str) -> str:
    html = re.sub(r"<script\b[^>]*>.*?</script>", " ", html, flags=re.S | re.I)
    html = re.sub(r"<style\b[^>]*>.*?</style>", " ", html, flags=re.S | re.I)
    html = re.sub(r"<!--.*?-->", " ", html, flags=re.S)
    html = re.sub(r"<[^>]+>", " ", html)
    return re.sub(r"\s+", " ", html).strip()


def main() -> int:
    errors: list = []
    json_files = [
        "shared/i18n/strings_en.json",
        "shared/i18n/strings_hi.json",
        "frontend/i18n/strings_en.json",
        "frontend/i18n/strings_hi.json",
    ]
    for path in json_files:
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as f:
            walk_json(path, json.load(f), errors)

    # Check ALL website admin HTML pages (visible text only)
    pages_dir = os.path.join("frontend", "pages")
    if os.path.isdir(pages_dir):
        for page in sorted(os.listdir(pages_dir)):
            if not page.endswith(".html"):
                continue
            path = os.path.join(pages_dir, page)
            with open(path, encoding="utf-8") as f:
                visible = strip_html_to_visible(f.read())
            check_text(path, visible, errors)

    if errors:
        print(f"PLAIN-WORDS CHECK FAILED ({len(errors)} issue(s)):")
        for e in errors:
            print("  -", e)
        return 1
    print("PLAIN-WORDS CHECK PASSED: 0 banned technical words found.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
