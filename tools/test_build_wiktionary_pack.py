import gzip
import sqlite3
import tempfile
import unittest
from pathlib import Path

from build_wiktionary_pack import build


class WiktionaryPackBuilderTest(unittest.TestCase):
    def test_keeps_english_glosses_labels_and_form_aliases(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "source.sqlite"
            connection = sqlite3.connect(source)
            connection.executescript(
                """
                CREATE TABLE entries (id INTEGER, word TEXT, pos TEXT, lang_code TEXT, lang TEXT);
                CREATE TABLE senses (id INTEGER, entry_id INTEGER, qualifier TEXT);
                CREATE TABLE glosses (id INTEGER, sense_id INTEGER, gloss_text TEXT, gloss_order INTEGER);
                CREATE TABLE tags (id INTEGER, tag TEXT);
                CREATE TABLE sense_tags (sense_id INTEGER, tag_id INTEGER);
                CREATE TABLE sense_raw_tags (id INTEGER, sense_id INTEGER, raw_tag TEXT);
                CREATE TABLE categories (id INTEGER, category TEXT);
                CREATE TABLE sense_categories (sense_id INTEGER, category_id INTEGER);
                CREATE TABLE forms (id INTEGER, entry_id INTEGER, form_text TEXT, sense_index TEXT);
                INSERT INTO entries VALUES (1, 'low-key', 'adjective', 'en', 'English');
                INSERT INTO entries VALUES (2, 'bonjour', 'interjection', 'fr', 'French');
                INSERT INTO senses VALUES (11, 1, 'informal');
                INSERT INTO senses VALUES (12, 1, NULL);
                INSERT INTO senses VALUES (21, 2, NULL);
                INSERT INTO glosses VALUES (101, 11, 'quietly; not openly', 1);
                INSERT INTO glosses VALUES (102, 12, 'at a low musical pitch', 1);
                INSERT INTO glosses VALUES (201, 21, 'hello', 1);
                INSERT INTO tags VALUES (1, 'slang');
                INSERT INTO sense_tags VALUES (11, 1);
                INSERT INTO categories VALUES (1, 'English slang');
                INSERT INTO sense_categories VALUES (11, 1);
                INSERT INTO forms VALUES (1, 1, 'low-keyed', '1');
                """
            )
            connection.commit()
            connection.close()

            database = root / "pack.sqlite"
            archive = root / "pack.sqlite.gz"
            manifest = build(source, database, archive)
            self.assertEqual(manifest["definition_senses"], "2")
            self.assertEqual(manifest["total_records"], "3")
            self.assertEqual(manifest["slang_labeled_senses"], "1")
            self.assertEqual(manifest["inflection_alias_rows"], "1")
            with sqlite3.connect(database) as connection:
                rows = connection.execute(
                    "SELECT term, definition, slang_relevant FROM senses ORDER BY id"
                ).fetchall()
                self.assertEqual(rows[0], ("low-key", "quietly; not openly", 1))
                self.assertEqual(rows[1], ("low-key", "at a low musical pitch", 0))
                self.assertEqual(
                    connection.execute("SELECT form_norm, lemma_norm FROM aliases").fetchone(),
                    ("low-keyed", "low-key"),
                )
                columns = {
                    row[1]
                    for row in connection.execute("PRAGMA table_info(senses)").fetchall()
                }
                self.assertNotIn("examples", columns)
            with gzip.open(archive, "rb") as compressed:
                self.assertTrue(compressed.read(16).startswith(b"SQLite format 3"))

    def test_failed_build_preserves_previous_outputs(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "invalid-source.sqlite"
            sqlite3.connect(source).close()
            database = root / "pack.sqlite"
            archive = root / "pack.sqlite.gz"
            manifest = archive.with_suffix(archive.suffix + ".manifest.json")
            database.write_bytes(b"previous database")
            archive.write_bytes(b"previous archive")
            manifest.write_text("previous manifest", encoding="utf-8")

            with self.assertRaises(sqlite3.OperationalError):
                build(source, database, archive)

            self.assertEqual(database.read_bytes(), b"previous database")
            self.assertEqual(archive.read_bytes(), b"previous archive")
            self.assertEqual(manifest.read_text(encoding="utf-8"), "previous manifest")


if __name__ == "__main__":
    unittest.main()
