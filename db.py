"""Работа с базой данных SQLite. База целиком хранится в файле database/moicomp.db"""
import os
import sqlite3
from contextlib import contextmanager

from flask import g

ROOT = os.path.dirname(os.path.abspath(__file__))
DB_FILE = os.environ.get("MOIKOMP_DB", os.path.join(ROOT, "database", "moicomp.db"))
SQL_FILE = os.path.join(ROOT, "database", "moicomp.sql")


def _dict_row(cursor, row):
    return {col[0]: value for col, value in zip(cursor.description, row)}


def open_connection():
    # autocommit: транзакции открываются только явно, в блоке write()
    conn = sqlite3.connect(DB_FILE, timeout=15, isolation_level=None)
    conn.row_factory = _dict_row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def create_if_missing():
    """При первом запуске создаёт файл базы из скрипта moicomp.sql. Возвращает True, если база создана"""
    if os.path.exists(DB_FILE):
        return False
    os.makedirs(os.path.dirname(DB_FILE), exist_ok=True)
    with open(SQL_FILE, encoding="utf-8") as f:
        script = f.read()
    conn = open_connection()
    try:
        conn.executescript(script)
    except sqlite3.Error:
        conn.close()
        os.remove(DB_FILE)   # недоделанная база не должна остаться на диске
        raise
    conn.close()
    return True


def conn():
    """Подключение, общее для всего HTTP-запроса"""
    if "conn" not in g:
        g.conn = open_connection()
    return g.conn


def close(_error=None):
    c = g.pop("conn", None)
    if c is not None:
        c.close()


def rows(sql, args=()):
    return conn().execute(sql, args).fetchall()


def row(sql, args=()):
    return conn().execute(sql, args).fetchone()


def value(sql, args=()):
    r = conn().execute(sql, args).fetchone()
    return next(iter(r.values())) if r else None


@contextmanager
def write():
    """Транзакция на запись: либо выполняются все изменения внутри блока, либо ни одного.
    BEGIN IMMEDIATE сразу блокирует базу на запись, поэтому одновременные заказы
    не могут продать один и тот же последний товар со склада"""
    c = conn()
    c.execute("BEGIN IMMEDIATE")
    try:
        yield c
    except BaseException:
        c.execute("ROLLBACK")
        raise
    c.execute("COMMIT")
