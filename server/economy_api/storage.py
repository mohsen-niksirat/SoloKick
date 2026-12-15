"""One SQL dialect for SoloKick's SQLite dev store and PostgreSQL."""
import os
import sqlite3
from contextlib import contextmanager

URL = os.getenv("SOLOKICK_DATABASE_URL", "")
if URL:
    import psycopg
    from psycopg.rows import dict_row


class Postgres:
    def __init__(self, raw):
        self.raw = raw

    def execute(self, sql, params=()):
        try:
            return self.raw.execute(sql.replace("?", "%s"), params)
        except psycopg.IntegrityError as exc:
            raise sqlite3.IntegrityError(str(exc)) from exc

    def executemany(self, sql, rows):
        for row in rows:
            self.execute(sql, row)

    def executescript(self, sql):
        self.raw.execute(sql.replace("INTEGER PRIMARY KEY AUTOINCREMENT", "BIGSERIAL PRIMARY KEY"))


@contextmanager
def connection(path, write=False):
    if URL:
        with psycopg.connect(URL, row_factory=dict_row, connect_timeout=5) as raw:
            yield Postgres(raw)
        return
    db = sqlite3.connect(path, timeout=10)
    db.row_factory = sqlite3.Row
    try:
        with db:
            if write:
                db.execute("BEGIN IMMEDIATE")
            yield db
    finally:
        db.close()


def lock(sql):
    return sql + " FOR UPDATE" if URL else sql
