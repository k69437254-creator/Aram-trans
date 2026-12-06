#!/usr/bin/env python3
"""Build a compact contextual slang glossary from LM-Lexicon/Slang.

The generated app asset contains terms, concise definitions and context cue words;
raw user-written example sentences are not redistributed.
"""
from __future__ import annotations

import html
import json
import re
import sys
import urllib.request
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSET = ROOT / "assets/data/slang_glossary.json"
SOURCE_URL = "https://huggingface.co/datasets/LM-Lexicon/Slang/resolve/main/train.jsonl"
TARGET_UNIQUE_TERMS = 10_000
TERM_RE = re.compile(r"^[a-z][a-z' -]*[a-z]$|^[a-z]{2,}$")
WORD_RE = re.compile(r"[a-z]+(?:'[a-z]+)?")
SPACE_RE = re.compile(r"\s+")
STOP = set("a an the and or but if so as at by for from in into of on onto to with without about above after before between during through under over up down out off is are was were be been being am do does did have has had can could may might must should would will shall it its this that these those i me my mine you your yours he she they them we us our not no yes when where why how what which who whom whose there here also just very really too than then than".split())


def clean(value: object) -> str:
    if not isinstance(value, str):
        return ""
    value = html.unescape(value)
    value = re.sub(r"<[^>]*>", " ", value)
    return SPACE_RE.sub(" ", value).strip()


def cues_from(context: str, term: str) -> list[str]:
    term_words = set(WORD_RE.findall(term))
    counts: dict[str, int] = defaultdict(int)
    for word in WORD_RE.findall(context.lower()):
        if word not in STOP and word not in term_words and len(word) >= 3:
            counts[word] += 1
    return [w for w, _ in sorted(counts.items(), key=lambda pair: (-pair[1], pair[0]))[:6]]


def score_definition(term: str, definition: str, context: str) -> float:
    words = WORD_RE.findall(definition.lower())
    if not 3 <= len(words) <= 32 or len(definition) > 240:
        return -1
    if not re.search(r"[.!?]?$", definition):
        pass
    alpha = sum(ch.isalpha() for ch in definition)
    if not definition or alpha / len(definition) < 0.60:
        return -1
    if re.search(r"https?://|www\.|\b(?:http|www)\b", definition, re.I):
        return -1
    if re.search(r"\b(?:urban dictionary|definition of this term|i don't know)\b", definition, re.I):
        return -1
    if term in definition.lower() and len(words) < 12:
        return -1
    score = 2.0
    score += 1.0 if 25 <= len(definition) <= 150 else 0
    score += 1.0 if re.search(r"\b(?:means|refers to|used to|used for|someone|person|expression|phrase|term|slang|an insult|a word|a name|describes|to describe)\b", definition, re.I) else 0
    score += min(len(cues_from(context, term)), 6) * 0.15
    score += min(len(WORD_RE.findall(term)), 4) * 0.08
    return score


def fetch_records():
    request = urllib.request.Request(SOURCE_URL, headers={"User-Agent": "Aram-trans-glossary-builder/1.0"})
    with urllib.request.urlopen(request, timeout=90) as response:
        for raw in response:
            try:
                item = json.loads(raw)
            except (ValueError, UnicodeDecodeError):
                continue
            yield item


def main() -> None:
    existing = json.loads(ASSET.read_text(encoding="utf-8"))
    if not isinstance(existing, list):
        raise SystemExit("Expected the existing glossary to be a JSON list")
    base_terms = {clean(row.get("match", "")).lower() for row in existing if isinstance(row, dict)}
    best: dict[str, list[tuple[float, str, list[str]]]] = defaultdict(list)
    rows_seen = 0
    for row in fetch_records():
        rows_seen += 1
        term = clean(row.get("term", "")).lower()
        definition = clean(row.get("definition", ""))
        context = clean(row.get("context", "")).lower()
        if not (2 <= len(term) <= 52 and len(term.split()) <= 5 and TERM_RE.fullmatch(term)):
            continue
        if term in base_terms:
            continue
        if not (10 <= len(context) <= 600 and term in context):
            continue
        if not (10 <= len(definition) <= 240):
            continue
        score = score_definition(term, definition, context)
        if score < 0:
            continue
        cues = cues_from(context, term)
        choices = best[term]
        signature = re.sub(r"[^a-z0-9]+", " ", definition.lower()).strip()
        if any(re.sub(r"[^a-z0-9]+", " ", old[1].lower()).strip() == signature for old in choices):
            continue
        choices.append((score, definition, cues))
        choices.sort(key=lambda item: (-item[0], item[1].lower()))
        del choices[3:]

    needed = TARGET_UNIQUE_TERMS - len(base_terms)
    candidates = sorted(
        best.items(),
        key=lambda item: (-item[1][0][0], -len(item[0].split()), item[0]),
    )
    chosen = candidates[:needed]
    if len(chosen) != needed:
        raise SystemExit(f"Not enough quality terms: need {needed}, found {len(chosen)} from {rows_seen} rows")

    output = list(existing)
    for term, senses in chosen:
        for _, definition, cues in senses:
            entry = {"match": term, "expand": definition}
            if cues:
                entry["cues"] = cues
            output.append(entry)

    unique = {clean(row.get("match", "")).lower() for row in output if isinstance(row, dict)}
    if len(unique) != TARGET_UNIQUE_TERMS:
        raise SystemExit(f"Expected {TARGET_UNIQUE_TERMS} unique terms, got {len(unique)}")
    ASSET.write_text(json.dumps(output, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Processed {rows_seen:,} source rows; wrote {len(unique):,} unique terms and {len(output):,} senses to {ASSET}")


if __name__ == "__main__":
    main()
