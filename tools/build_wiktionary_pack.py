#!/usr/bin/env python3
"""Build a compact app pack from the licensed CSTR English Wiktionary SQLite.

Input is the decompressed database from:
https://huggingface.co/datasets/cstr/en-wiktionary-sqlite-full
The output keeps English glosses, sense-level usage labels, and inflected-form
aliases. It excludes examples, attestations, audio, images, and other fields.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import re
import sqlite3
import time
from pathlib import Path
from typing import Any

SOURCE_PAGE = "https://huggingface.co/datasets/cstr/en-wiktionary-sqlite-full"
SOURCE_FILE = "en_wiktionary_normalized_full.db.gz"
SOURCE_SNAPSHOT = "2025-11-21"
SOURCE_FILE_SHA256 = "fa5139faea3f3db4db7d46a1cf1f36169bec8c9fe1978796696edc8d73bb50c7"
SOURCE_COMMIT = "122382309e635e67dc0da4a074fe4ede90306cc1"
SLANG_MARKERS = re.compile(
    r"\b(?:slang|colloquial|informal|vulgar|offensive|internet|texting|sms|chat|"
    r"dialectal|regional|aave|african[- ]american vernacular)\b",
    re.IGNORECASE,
)
WORD_NORMALIZER = re.compile(r"\s+")


def normalize_word(word: str) -> str:
    return WORD_NORMALIZER.sub(" ", word.replace("’", "'").strip().lower())


def unique_labels(*values: Any) -> str:
    labels: list[str] = []
    seen: set[str] = set()
    for value in values:
        if not isinstance(value, str):
            continue
        for part in value.split(";"):
            label = WORD_NORMALIZER.sub(" ", part).strip()
            key = label.casefold()
            if label and key not in seen:
                seen.add(key)
                labels.append(label)
    return "; ".join(labels)


def is_slang_label(labels: str) -> int:
    return int(bool(SLANG_MARKERS.search(labels)))


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build(source_path: Path, database_path: Path, archive_path: Path) -> dict[str, Any]:
    if not source_path.is_file():
        raise SystemExit(f"Source SQLite database not found: {source_path}")
    database_path.parent.mkdir(parents=True, exist_ok=True)
    archive_path.parent.mkdir(parents=True, exist_ok=True)
    database_build_path = database_path.with_name(database_path.name + ".building")
    archive_build_path = archive_path.with_name(archive_path.name + ".building")
    manifest_path = archive_path.with_suffix(archive_path.suffix + ".manifest.json")
    manifest_build_path = manifest_path.with_name(manifest_path.name + ".building")
    for temporary_path in (database_build_path, archive_build_path, manifest_build_path):
        if temporary_path.exists():
            temporary_path.unlink()

    source = sqlite3.connect(f"file:{source_path}?mode=ro", uri=True)
    source.execute("PRAGMA query_only=ON")
    output = sqlite3.connect(database_build_path)
    output.execute("PRAGMA page_size=4096")
    output.execute("PRAGMA journal_mode=OFF")
    output.execute("PRAGMA synchronous=OFF")
    output.execute("PRAGMA temp_store=MEMORY")
    output.execute("PRAGMA cache_size=-100000")
    output.execute("""
        CREATE TABLE senses (
            id INTEGER PRIMARY KEY,
            term TEXT NOT NULL,
            term_norm TEXT NOT NULL,
            pos TEXT NOT NULL,
            definition TEXT NOT NULL,
            labels TEXT NOT NULL,
            slang_relevant INTEGER NOT NULL
        )
    """)
    output.execute("""
        CREATE TABLE aliases (
            form_norm TEXT NOT NULL,
            lemma_norm TEXT NOT NULL,
            form TEXT NOT NULL,
            PRIMARY KEY(form_norm, lemma_norm)
        ) WITHOUT ROWID
    """)
    output.execute("CREATE TABLE pack_info (key TEXT PRIMARY KEY, value TEXT NOT NULL)")

    source_query = """
        WITH tag_labels AS (
          SELECT st.sense_id, group_concat(t.tag, '; ') AS labels
          FROM sense_tags st JOIN tags t ON t.id = st.tag_id GROUP BY st.sense_id
        ), raw_labels AS (
          SELECT sense_id, group_concat(raw_tag, '; ') AS labels
          FROM sense_raw_tags GROUP BY sense_id
        ), category_labels AS (
          SELECT sc.sense_id, group_concat(c.category, '; ') AS labels
          FROM sense_categories sc JOIN categories c ON c.id = sc.category_id
          GROUP BY sc.sense_id
        )
        SELECT e.word, e.pos, s.qualifier, g.gloss_text,
               COALESCE(tl.labels, ''), COALESCE(rl.labels, ''),
               COALESCE(cl.labels, '')
        FROM entries e
        JOIN senses s ON s.entry_id = e.id
        JOIN glosses g ON g.sense_id = s.id
        LEFT JOIN tag_labels tl ON tl.sense_id = s.id
        LEFT JOIN raw_labels rl ON rl.sense_id = s.id
        LEFT JOIN category_labels cl ON cl.sense_id = s.id
        WHERE e.lang_code = 'en' AND e.lang = 'English'
          AND e.word IS NOT NULL AND trim(e.word) != ''
          AND g.gloss_text IS NOT NULL AND trim(g.gloss_text) != ''
        ORDER BY e.id, s.id, g.gloss_order
    """
    insert_sql = """INSERT INTO senses
        (term, term_norm, pos, definition, labels, slang_relevant)
        VALUES (?, ?, ?, ?, ?, ?)"""
    cursor = source.execute(source_query)
    definitions_count = 0
    slang_count = 0
    batch: list[tuple[str, str, str, str, str, int]] = []
    started = time.monotonic()
    while rows := cursor.fetchmany(12000):
        for term, pos, qualifier, gloss, tags, raw_tags, categories in rows:
            if not isinstance(term, str) or not isinstance(gloss, str):
                continue
            term = WORD_NORMALIZER.sub(" ", term.strip())
            normalized = normalize_word(term)
            gloss = WORD_NORMALIZER.sub(" ", gloss.strip())
            if not normalized or not gloss:
                continue
            labels = unique_labels(qualifier, tags, raw_tags, categories)
            relevant = is_slang_label(labels)
            batch.append((term, normalized, pos or "", gloss, labels, relevant))
            definitions_count += 1
            slang_count += relevant
        output.executemany(insert_sql, batch)
        output.commit()
        batch.clear()
        if definitions_count and definitions_count % 120000 == 0:
            print(
                f"definitions={definitions_count:,} slang-labeled={slang_count:,}",
                flush=True,
            )

    output.execute("CREATE INDEX idx_senses_term_norm ON senses(term_norm)")
    output.execute("CREATE INDEX idx_senses_slang_term ON senses(slang_relevant, term_norm)")

    alias_sql = """SELECT DISTINCT e.word, f.form_text
        FROM forms f JOIN entries e ON e.id = f.entry_id
        WHERE e.lang_code = 'en' AND e.lang = 'English'
          AND f.form_text IS NOT NULL AND trim(f.form_text) != ''
    """
    alias_cursor = source.execute(alias_sql)
    alias_batch: list[tuple[str, str, str]] = []
    alias_count = 0
    while rows := alias_cursor.fetchmany(20000):
        for lemma, form in rows:
            if not isinstance(lemma, str) or not isinstance(form, str):
                continue
            lemma_norm = normalize_word(lemma)
            form_norm = normalize_word(form)
            if not lemma_norm or not form_norm or lemma_norm == form_norm:
                continue
            alias_batch.append((form_norm, lemma_norm, form.strip()))
        output.executemany("INSERT OR IGNORE INTO aliases VALUES (?, ?, ?)", alias_batch)
        output.commit()
        alias_count += output.execute("SELECT changes()").fetchone()[0]
        alias_batch.clear()
    output.execute("CREATE INDEX idx_aliases_form_norm ON aliases(form_norm)")

    entries_count = output.execute("SELECT COUNT(DISTINCT term_norm) FROM senses").fetchone()[0]
    slang_terms_count = output.execute(
        "SELECT COUNT(DISTINCT term_norm) FROM senses WHERE slang_relevant = 1"
    ).fetchone()[0]
    alias_count = output.execute("SELECT COUNT(*) FROM aliases").fetchone()[0]
    unique_aliases = output.execute("SELECT COUNT(DISTINCT form_norm) FROM aliases").fetchone()[0]
    unique_lookup_terms = output.execute(
        "SELECT COUNT(*) FROM (SELECT term_norm FROM senses UNION SELECT form_norm FROM aliases)"
    ).fetchone()[0]
    metadata = {
        "source": "English Wiktionary via cstr/en-wiktionary-sqlite-full",
        "source_page": SOURCE_PAGE,
        "source_file": SOURCE_FILE,
        "source_snapshot": SOURCE_SNAPSHOT,
        "source_file_sha256": SOURCE_FILE_SHA256,
        "source_commit": SOURCE_COMMIT,
        "license": "CC BY-SA 4.0; see bundled notice",
        "definition_senses": str(definitions_count),
        "total_records": str(definitions_count + alias_count),
        "distinct_headwords_with_definitions": str(entries_count),
        "unique_lookup_terms": str(unique_lookup_terms),
        "slang_labeled_senses": str(slang_count),
        "distinct_slang_headwords": str(slang_terms_count),
        "inflection_alias_rows": str(alias_count),
        "distinct_inflection_forms": str(unique_aliases),
        "examples_included": "no",
    }
    output.executemany("INSERT INTO pack_info(key, value) VALUES (?, ?)", metadata.items())
    output.commit()
    output.execute("ANALYZE")
    output.execute("VACUUM")
    output.close()
    source.close()

    with database_build_path.open("rb") as source_file, archive_build_path.open("wb") as archive_file:
        with gzip.GzipFile(
            filename="", fileobj=archive_file, mode="wb", compresslevel=6, mtime=0
        ) as compressed:
            while chunk := source_file.read(1024 * 1024):
                compressed.write(chunk)
    archive_size = archive_build_path.stat().st_size
    if archive_size >= 2 * 1024 * 1024 * 1024:
        raise SystemExit(f"Compressed pack exceeds GitHub's per-asset 2 GiB limit: {archive_size}")
    manifest = {
        **metadata,
        "archive": archive_path.name,
        "archive_bytes": archive_size,
        "archive_sha256": sha256_file(archive_build_path),
        "database_bytes": database_build_path.stat().st_size,
        "built_unix": int(time.time()),
        "elapsed_seconds": round(time.monotonic() - started, 1),
    }
    manifest_build_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    database_build_path.replace(database_path)
    archive_build_path.replace(archive_path)
    manifest_build_path.replace(manifest_path)
    print(json.dumps(manifest, ensure_ascii=False, indent=2))
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="decompressed CSTR Wiktionary SQLite database")
    parser.add_argument("database", type=Path, help="output indexed SQLite database")
    parser.add_argument("archive", type=Path, help="gzip-compressed output database")
    args = parser.parse_args()
    build(args.source, args.database, args.archive)


if __name__ == "__main__":
    main()
