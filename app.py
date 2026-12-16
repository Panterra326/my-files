"""Интернет-магазин компьютеров и комплектующих «МойКомп».

Сервер на Flask отдаёт страницы из папки site и обслуживает API:
  GET  /api/meta                      категории, бренды, способы доставки, услуги
  GET  /api/products                  каталог с фильтрами, сортировкой и фасетами
  GET  /api/products/<slug>           карточка товара: характеристики, состав, отзывы
  POST /api/products/<slug>/reviews   новый отзыв
  POST /api/build/check               проверка совместимости сборки (модуль compat.py)
  POST /api/builds, GET /api/builds/<code>   сохранение сборки и загрузка по коду
  POST /api/cart/quote                расчёт корзины по ценам и остаткам из базы
  POST /api/orders                    оформление заказа
  GET  /api/orders/track              статус заказа по номеру и телефону
  /api/staff/...                      панель менеджера (нужен вход)

Данные хранятся в SQLite: database/moicomp.db. Запуск: python app.py
"""
import os
import re
import secrets
import sqlite3
import sys
import threading
import webbrowser
from datetime import date, datetime, timedelta
from functools import wraps

# Flask и его зависимости лежат в папке vendor: сайт запускается без pip install
sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), "vendor"))

from flask import Flask, jsonify, request, session
from werkzeug.exceptions import HTTPException
from werkzeug.security import check_password_hash

import compat
import db

STATUS = {
    "new": "Новый", "confirmed": "Подтверждён", "assembling": "Собирается",
    "ready": "Готов к выдаче", "shipped": "Передан в доставку", "done": "Выполнен", "cancelled": "Отменён",
}
# Какие статусы можно поставить из текущего
NEXT_STATUS = {
    "new": ["confirmed", "cancelled"],
    "confirmed": ["assembling", "ready", "shipped", "cancelled"],
    "assembling": ["ready", "shipped", "cancelled"],
    "ready": ["done", "cancelled"],
    "shipped": ["done", "cancelled"],
    "done": [], "cancelled": [],
}
# Характеристики, по которым в каталоге строятся фильтры
FACETS = {
    "cpu": ["socket", "cores"], "mb": ["socket", "form", "mem_type"], "ram": ["mem_type", "capacity"],
    "gpu": ["chip", "vram"], "storage": ["kind", "capacity"], "psu": ["wattage", "psu_form"],
    "case": ["psu_form"], "cooler": ["cooler_type"], "pc": ["purpose"],
}
SORTS = {
    "popular": "p.is_featured DESC, rating_count DESC, p.id",
    "cheap": "p.price, p.id", "expensive": "p.price DESC, p.id", "name": "p.name",
}
MAX_QTY = 10

app = Flask(__name__, static_folder="site", static_url_path="")
app.json.ensure_ascii = False
app.json.sort_keys = False
app.teardown_appcontext(db.close)


def load_secret():
    """Ключ подписи cookie сессии менеджера: создаётся один раз и хранится рядом с базой"""
    path = os.path.join(db.ROOT, "database", "secret.key")
    if not os.path.exists(path):
        with open(path, "w") as f:
            f.write(secrets.token_hex(32))
    with open(path) as f:
        return f.read().strip()


app.secret_key = load_secret()
app.config.update(SESSION_COOKIE_HTTPONLY=True, SESSION_COOKIE_SAMESITE="Strict")


# ---------------------------------------------------------------- ошибки
class Fail(Exception):
    """Ошибка, текст которой показывается покупателю"""
    def __init__(self, text, code=400, **data):
        super().__init__(text)
        self.code, self.data = code, data


@app.errorhandler(Fail)
def fail_response(e):
    return jsonify(error=str(e), **e.data), e.code


@app.errorhandler(Exception)
def unexpected(e):
    if isinstance(e, HTTPException):
        if request.path.startswith("/api/"):
            return jsonify(error=e.description), e.code
        return e
    app.logger.exception(e)
    if isinstance(e, sqlite3.Error):
        return jsonify(error="Ошибка базы данных"), 500
    return jsonify(error="Внутренняя ошибка сервера"), 500


@app.after_request
def api_headers(resp):
    if request.path.startswith("/api/"):
        resp.headers["Cache-Control"] = "no-store"
    resp.headers["X-Content-Type-Options"] = "nosniff"
    return resp


@app.get("/")
def home():
    return app.send_static_file("index.html")


def body():
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        raise Fail("Ожидался JSON-объект")
    return data


def as_int(v, default=0):
    try:
        return int(v)
    except (TypeError, ValueError):
        return default


# ---------------------------------------------------------------- справочники
@app.get("/api/meta")
def meta():
    cats = db.rows("SELECT c.code, c.name, c.name_one, c.icon, COUNT(p.id) AS count, MIN(p.price) AS price_from, "
                   "(SELECT slug FROM products WHERE category_id = c.id ORDER BY is_featured DESC, id LIMIT 1) AS cover "
                   "FROM categories c LEFT JOIN products p ON p.category_id = c.id GROUP BY c.id ORDER BY c.sort_order")
    return jsonify(
        categories=[{"code": c["code"], "name": c["name"], "one": c["name_one"], "icon": c["icon"],
                     "count": c["count"], "priceFrom": c["price_from"], "cover": c["cover"]} for c in cats],
        delivery=db.rows("SELECT code, name, price, free_from AS freeFrom, days_text AS days, "
                         "needs_address AS needsAddress FROM delivery_methods ORDER BY price"),
        services=db.rows("SELECT code, name, price, description FROM services"),
        statuses=STATUS,
        slots=compat.SLOTS,
    )


# ---------------------------------------------------------------- каталог
PRODUCT_SELECT = (
    "SELECT p.id, p.slug, c.code AS cat, b.name AS brand, p.name, p.short_text, p.price, p.old_price, p.stock, "
    "p.images, p.is_featured, p.warranty_months, "
    "(SELECT ROUND(AVG(rating), 1) FROM reviews r WHERE r.product_id = p.id) AS rating, "
    "(SELECT COUNT(*) FROM reviews r WHERE r.product_id = p.id) AS rating_count "
    "FROM products p JOIN categories c ON c.id = p.category_id JOIN brands b ON b.id = p.brand_id "
)


def product_cards(where_sql="", args=(), order="p.id", limit=None):
    sql = PRODUCT_SELECT + where_sql + f" ORDER BY {order}" + (" LIMIT ?" if limit else "")
    items = db.rows(sql, (*args, limit) if limit else args)
    if not items:
        return []
    marks = ",".join("?" * len(items))
    specs = {}
    for s in db.rows(f"SELECT product_id, code, label, value FROM specs WHERE product_id IN ({marks}) ORDER BY position",
                     [i["id"] for i in items]):
        specs.setdefault(s["product_id"], {})[s["code"]] = s["value"]
    return [{
        "id": i["id"], "slug": i["slug"], "cat": i["cat"], "brand": i["brand"], "name": i["name"],
        "short": i["short_text"], "price": i["price"], "old": i["old_price"], "stock": i["stock"],
        "images": i["images"], "featured": bool(i["is_featured"]), "warranty": i["warranty_months"],
        "rating": i["rating"], "reviews": i["rating_count"], "specs": specs.get(i["id"], {}),
    } for i in items]


@app.get("/api/products")
def products():
    a = request.args
    where, args = ["1 = 1"], []
    cat = a.get("cat", "")
    if cat:
        where.append("c.code = ?")
        args.append(cat)
    if a.get("q", "").strip():
        # SQLite LIKE не учитывает регистр кириллицы, поэтому ищем и по исходной строке, и с заглавной буквы
        words = a["q"].strip()[:60].split()
        for w in words:
            variants = {w, w.lower(), w[:1].upper() + w[1:].lower()}
            where.append("(" + " OR ".join(["p.name LIKE ? OR p.short_text LIKE ?"] * len(variants)) + ")")
            for v in variants:
                args += [f"%{v}%", f"%{v}%"]
    if a.get("brand"):
        names = a["brand"].split(",")[:20]
        where.append(f"b.name IN ({','.join('?' * len(names))})")
        args += names
    if a.get("min"):
        where.append("p.price >= ?")
        args.append(as_int(a["min"]))
    if a.get("max"):
        where.append("p.price <= ?")
        args.append(as_int(a["max"]))
    if a.get("stock") == "1":
        where.append("p.stock > 0")
    if a.get("featured") == "1":
        where.append("p.is_featured = 1")
    if a.get("sale") == "1":
        where.append("p.old_price IS NOT NULL")
    # фильтры по характеристикам: s.socket=AM5,LGA1700
    for key, val in a.items():
        if key.startswith("s.") and val:
            vals = val.split(",")[:20]
            where.append(f"p.id IN (SELECT product_id FROM specs WHERE code = ? AND value IN ({','.join('?' * len(vals))}))")
            args += [key[2:], *vals]
    order = SORTS.get(a.get("sort"), SORTS["popular"])
    items = product_cards("WHERE " + " AND ".join(where), args, order)

    facets = []
    if cat in FACETS:
        for code in FACETS[cat]:
            vals = db.rows("SELECT s.value, s.num, s.label, COUNT(*) AS n FROM specs s JOIN products p ON p.id = s.product_id "
                           "JOIN categories c ON c.id = p.category_id WHERE c.code = ? AND s.code = ? "
                           "GROUP BY s.value ORDER BY s.num, s.value", (cat, code))
            if vals:
                facets.append({"code": code, "label": vals[0]["label"], "values": [{"value": v["value"], "count": v["n"]} for v in vals]})
    scope = "WHERE c.code = ?" if cat else ""
    brands = db.rows("SELECT b.name, COUNT(*) AS n FROM products p JOIN brands b ON b.id = p.brand_id "
                     f"JOIN categories c ON c.id = p.category_id {scope} GROUP BY b.id ORDER BY b.name", (cat,) if cat else ())
    bounds = db.row(f"SELECT MIN(price) AS lo, MAX(price) AS hi FROM products p JOIN categories c ON c.id = p.category_id {scope}",
                    (cat,) if cat else ())
    return jsonify(items=items, total=len(items), facets=facets,
                   brands=[{"name": b["name"], "count": b["n"]} for b in brands], price=bounds)


@app.get("/api/products/<slug>")
def product(slug):
    found = product_cards("WHERE p.slug = ?", (slug,))
    if not found:
        raise Fail("Товар не найден", 404)
    p = found[0]
    extra = db.row("SELECT description FROM products WHERE id = ?", (p["id"],))
    p["description"] = extra["description"]
    p["specList"] = db.rows("SELECT code, label, value FROM specs WHERE product_id = ? ORDER BY position", (p["id"],))
    p["reviewList"] = db.rows("SELECT author, rating, body, created_at AS at FROM reviews WHERE product_id = ? "
                              "ORDER BY created_at DESC", (p["id"],))
    if p["cat"] == "pc":
        parts = db.rows("SELECT part_id FROM pc_parts WHERE pc_id = ?", (p["id"],))
        cards = {c["id"]: c for c in product_cards(f"WHERE p.id IN ({','.join('?' * len(parts))})", [x["part_id"] for x in parts])}
        p["parts"] = [cards[x["part_id"]] for x in parts]
        p["partsTotal"] = sum(c["price"] for c in p["parts"])
    else:
        # готовые компьютеры, в которые входит этот товар
        p["inPcs"] = product_cards("WHERE p.id IN (SELECT pc_id FROM pc_parts WHERE part_id = ?)", (p["id"],))
    p["related"] = product_cards("WHERE c.code = ? AND p.id <> ?", (p["cat"], p["id"]),
                                 "ABS(p.price - %d), p.id" % p["price"], 4)
    return jsonify(p)


@app.post("/api/products/<slug>/reviews")
def add_review(slug):
    d = body()
    pid = db.value("SELECT id FROM products WHERE slug = ?", (slug,))
    if not pid:
        raise Fail("Товар не найден", 404)
    author = str(d.get("author", "")).strip()
    text = str(d.get("body", "")).strip()
    rating = as_int(d.get("rating"))
    if not 2 <= len(author) <= 60:
        raise Fail("Укажите имя от 2 до 60 символов", field="author")
    if not 1 <= rating <= 5:
        raise Fail("Поставьте оценку от 1 до 5", field="rating")
    if not 10 <= len(text) <= 1000:
        raise Fail("Отзыв должен содержать от 10 до 1000 символов", field="body")
    with db.write() as c:
        c.execute("INSERT INTO reviews (product_id, author, rating, body) VALUES (?, ?, ?, ?)", (pid, author, rating, text))
    return jsonify(ok=True), 201


# ---------------------------------------------------------------- конфигуратор
def selection_from(d):
    parts = d.get("parts")
    if not isinstance(parts, dict):
        raise Fail("Неверный формат сборки")
    return {slot: as_int(pid) for slot, pid in parts.items() if slot in compat.SLOTS and as_int(pid) > 0}


@app.post("/api/build/check")
def build_check():
    return jsonify(compat.check(selection_from(body())))


def new_build_code():
    alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   # без похожих символов O/0 и I/1
    return "".join(secrets.choice(alphabet) for _ in range(6))


@app.post("/api/builds")
def build_save():
    sel = selection_from(body())
    result = compat.check(sel)
    if not result["parts"]:
        raise Fail("Добавьте в сборку хотя бы одну деталь")
    with db.write() as c:
        for _ in range(5):
            code = new_build_code()
            try:
                bid = c.execute("INSERT INTO builds (code, total, power) VALUES (?, ?, ?)",
                                (code, result["total"], result["power"])).lastrowid
                break
            except sqlite3.IntegrityError:
                continue
        else:
            raise Fail("Не удалось сохранить сборку, попробуйте ещё раз", 500)
        c.executemany("INSERT INTO build_items (build_id, slot, product_id) VALUES (?, ?, ?)",
                      [(bid, slot, pid) for slot, pid in result["parts"].items()])
    return jsonify(code=code, ready=result["ready"]), 201


@app.get("/api/builds/<code>")
def build_load(code):
    b = db.row("SELECT id, code, created_at FROM builds WHERE code = ?", (code.upper(),))
    if not b:
        raise Fail("Сборка с таким кодом не найдена", 404)
    items = db.rows("SELECT slot, product_id FROM build_items WHERE build_id = ?", (b["id"],))
    return jsonify(code=b["code"], created=b["created_at"], parts={i["slot"]: i["product_id"] for i in items})


# ---------------------------------------------------------------- корзина
def find_promo(code, amount):
    """(процент, None) для действующего промокода или (0, текст ошибки)"""
    p = db.row("SELECT percent, min_total, valid_until, is_active FROM promo_codes WHERE code = ?", (code,))
    if not p or not p["is_active"]:
        return 0, "Такого промокода нет"
    if p["valid_until"] and p["valid_until"] < date.today().isoformat():
        return 0, "Срок действия промокода истёк"
    if amount < p["min_total"]:
        return 0, f"Промокод действует для заказа от {p['min_total']:,} ₽".replace(",", " ")
    return p["percent"], None


def price_cart(d):
    """Считает корзину только по данным из базы. Цены из браузера не используются"""
    raw_items = d.get("items") or []
    raw_builds = d.get("builds") or []
    if not isinstance(raw_items, list) or not isinstance(raw_builds, list):
        raise Fail("Неверный формат корзины")

    wanted = {}                       # product_id -> qty (товары и детали сборок вместе)
    for it in raw_items[:50]:
        if isinstance(it, dict) and as_int(it.get("id")) > 0:
            pid = as_int(it["id"])
            wanted[pid] = wanted.get(pid, 0) + max(1, min(as_int(it.get("qty"), 1), MAX_QTY))
    builds = []
    for b in raw_builds[:5]:
        if not isinstance(b, dict):
            continue
        row = db.row("SELECT id, code FROM builds WHERE code = ?", (str(b.get("code", "")).upper(),))
        if row:
            parts = [r["product_id"] for r in db.rows("SELECT product_id FROM build_items WHERE build_id = ? "
                                                      "ORDER BY rowid", (row["id"],))]
            builds.append({"id": row["id"], "code": row["code"], "parts": parts, "assembly": bool(b.get("assembly"))})
    ids = set(wanted) | {p for b in builds for p in b["parts"]}
    cards = {c["id"]: c for c in product_cards(f"WHERE p.id IN ({','.join('?' * len(ids))})", list(ids))} if ids else {}

    demand = {}
    for pid, qty in wanted.items():
        if pid in cards:
            demand[pid] = demand.get(pid, 0) + qty
    for b in builds:
        for pid in b["parts"]:
            demand[pid] = demand.get(pid, 0) + 1

    lines, problems, amount = [], [], 0
    for pid, qty in wanted.items():
        c = cards.get(pid)
        if not c:
            continue
        lines.append({"id": pid, "slug": c["slug"], "name": c["name"], "cat": c["cat"], "price": c["price"], "qty": qty,
                      "stock": c["stock"], "sum": c["price"] * qty, "images": c["images"]})
        amount += c["price"] * qty
    services = {s["code"]: s for s in db.rows("SELECT code, name, price FROM services")}
    build_lines = []
    for b in builds:
        parts = [cards[p] for p in b["parts"] if p in cards]
        total = sum(p["price"] for p in parts)
        check = compat.check({p["cat"]: p["id"] for p in parts})
        fee = services["assembly"]["price"] if b["assembly"] else 0
        build_lines.append({"code": b["code"], "id": b["id"], "assembly": b["assembly"], "assemblyPrice": services["assembly"]["price"],
                            "ready": check["ready"], "power": check["power"],
                            "parts": [{"id": p["id"], "slug": p["slug"], "name": p["name"], "cat": p["cat"], "price": p["price"],
                                       "stock": p["stock"]} for p in parts],
                            "sum": total + fee})
        amount += total + fee
    for pid, need in demand.items():
        c = cards[pid]
        if c["stock"] < need:
            problems.append({"id": pid, "stock": c["stock"],
                             "text": f"{c['name']}: " + ("нет в наличии" if c["stock"] == 0 else f"на складе только {c['stock']} шт.")})

    promo, percent, promo_error = None, 0, None
    if d.get("promo"):
        promo = str(d["promo"]).strip().upper()[:30]
        percent, promo_error = find_promo(promo, amount)
        if promo_error:
            promo = None
    discount = amount * percent // 100

    delivery = db.row("SELECT code, name, price, free_from, needs_address FROM delivery_methods WHERE code = ?",
                      (str(d.get("delivery") or "pickup"),))
    if not delivery:
        raise Fail("Выберите способ получения")
    after = amount - discount
    delivery_cost = 0 if not lines and not build_lines else (
        0 if delivery["free_from"] and after >= delivery["free_from"] else delivery["price"])
    return {
        "lines": lines, "builds": build_lines, "problems": problems,
        "count": sum(l["qty"] for l in lines) + len(build_lines),
        "itemsTotal": amount, "promo": promo, "percent": percent, "promoError": promo_error,
        "discount": discount, "delivery": {"code": delivery["code"], "name": delivery["name"], "cost": delivery_cost,
                                           "needsAddress": bool(delivery["needs_address"])},
        "total": after + delivery_cost, "demand": demand,
    }


@app.post("/api/cart/quote")
def cart_quote():
    q = price_cart(body())
    q.pop("demand")
    return jsonify(q)


# ---------------------------------------------------------------- заказ
def check_customer(d):
    c = d.get("customer") or {}
    name = re.sub(r"\s+", " ", str(c.get("name", ""))).strip()
    phone = re.sub(r"\D", "", str(c.get("phone", "")))
    if len(phone) == 11 and phone[0] == "8":
        phone = "7" + phone[1:]
    email = str(c.get("email", "")).strip().lower()
    errors = {}
    if not 2 <= len(name) <= 80 or re.search(r"[<>0-9]", name):
        errors["name"] = "Укажите имя и фамилию"
    if len(phone) != 11 or phone[0] != "7":
        errors["phone"] = "Номер телефона должен содержать 11 цифр"
    if not re.fullmatch(r"[^\s@]{1,64}@[^\s@]+\.[a-zа-я]{2,}", email):
        errors["email"] = "Проверьте адрес электронной почты"
    return name, phone, email, errors


@app.post("/api/orders")
def place_order():
    d = body()
    name, phone, email, errors = check_customer(d)
    payment = d.get("payment")
    if payment not in ("card", "cash"):
        errors["payment"] = "Выберите способ оплаты"
    address = re.sub(r"\s+", " ", str(d.get("address") or "")).strip()[:200]
    comment = str(d.get("comment") or "").strip()[:500] or None
    if errors:
        raise Fail("Проверьте данные покупателя", fields=errors)

    with db.write() as c:
        # корзина пересчитывается внутри транзакции: остатки читаются уже под блокировкой
        q = price_cart(d)
        if not q["lines"] and not q["builds"]:
            raise Fail("Корзина пуста")
        if q["delivery"]["needsAddress"] and len(address) < 8:
            raise Fail("Проверьте данные покупателя", fields={"address": "Укажите адрес доставки"})
        if q["problems"]:
            raise Fail("Часть товаров закончилась на складе", 409, problems=q["problems"])
        if d.get("promo") and not q["promo"]:
            raise Fail(q["promoError"] or "Промокод не действует", field="promo")

        for pid, qty in q["demand"].items():
            # условие stock >= ? и ограничение CHECK (stock >= 0) не дают уйти в минус
            if c.execute("UPDATE products SET stock = stock - ? WHERE id = ? AND stock >= ?", (qty, pid, qty)).rowcount != 1:
                raise Fail("Товар закончился во время оформления, обновите корзину", 409)
        number = str(10000 + (c.execute("SELECT COALESCE(MAX(id), 0) + 1 AS n FROM orders").fetchone()["n"]))
        oid = c.execute(
            "INSERT INTO orders (number, customer_name, phone, email, delivery_code, address, payment, promo_code, "
            "items_total, discount, delivery_cost, total, comment) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (number, name, phone, email, q["delivery"]["code"], address or None, payment, q["promo"],
             q["itemsTotal"], q["discount"], q["delivery"]["cost"], q["total"], comment)).lastrowid
        for l in q["lines"]:
            c.execute("INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES (?, ?, ?, ?, ?)",
                      (oid, l["id"], l["name"], l["price"], l["qty"]))
        for b in q["builds"]:
            for p in b["parts"]:
                c.execute("INSERT INTO order_items (order_id, product_id, build_id, name, price, qty) VALUES (?, ?, ?, ?, ?, 1)",
                          (oid, p["id"], b["id"], p["name"], p["price"]))
            if b["assembly"]:
                c.execute("INSERT INTO order_items (order_id, service_code, build_id, name, price, qty) "
                          "SELECT ?, code, ?, name || ' (сборка ' || ? || ')', price, 1 FROM services WHERE code = 'assembly'",
                          (oid, b["id"], b["code"]))
        c.execute("INSERT INTO order_history (order_id, status, note) VALUES (?, 'new', 'Заказ оформлен на сайте')", (oid,))
    return jsonify(number=number, total=q["total"], status="new", statusLabel=STATUS["new"], phone4=phone[-4:]), 201


def order_view(o, full=False):
    items = db.rows("SELECT oi.name, oi.price, oi.qty, oi.build_id, oi.service_code, p.slug, p.images, b.code AS build "
                    "FROM order_items oi LEFT JOIN products p ON p.id = oi.product_id "
                    "LEFT JOIN builds b ON b.id = oi.build_id WHERE oi.order_id = ? ORDER BY oi.id", (o["id"],))
    hist = db.rows("SELECT status, note, changed_by, changed_at FROM order_history WHERE order_id = ? ORDER BY changed_at, id", (o["id"],))
    v = {
        "number": o["number"], "created": o["created_at"], "status": o["status"], "statusLabel": STATUS[o["status"]],
        "delivery": db.value("SELECT name FROM delivery_methods WHERE code = ?", (o["delivery_code"],)),
        "deliveryCode": o["delivery_code"], "address": o["address"],
        "payment": "Картой онлайн" if o["payment"] == "card" else "При получении",
        "itemsTotal": o["items_total"], "discount": o["discount"], "promo": o["promo_code"],
        "deliveryCost": o["delivery_cost"], "total": o["total"],
        "items": [{"name": i["name"], "price": i["price"], "qty": i["qty"], "slug": i["slug"], "images": i["images"],
                   "build": i["build"], "service": bool(i["service_code"])} for i in items],
        "history": [{"status": h["status"], "label": STATUS.get(h["status"], h["status"]), "note": h["note"],
                     "at": h["changed_at"], **({"by": h["changed_by"]} if full else {})} for h in hist],
    }
    if full:
        v.update(name=o["customer_name"], phone=o["phone"], email=o["email"], comment=o["comment"],
                 next=[{"code": s, "label": STATUS[s]} for s in NEXT_STATUS[o["status"]]])
    else:
        v["name"] = o["customer_name"].split(" ")[0]
    return v


@app.get("/api/orders/track")
def track():
    number = re.sub(r"\D", "", request.args.get("number", ""))
    phone4 = re.sub(r"\D", "", request.args.get("phone", ""))[-4:]
    if not number or len(phone4) != 4:
        raise Fail("Введите номер заказа и последние 4 цифры телефона")
    o = db.row("SELECT * FROM orders WHERE number = ?", (number,))
    # одинаковый ответ и для чужого телефона, и для несуществующего номера
    if not o or not o["phone"].endswith(phone4):
        raise Fail("Заказ не найден. Проверьте номер и телефон", 404)
    return jsonify(order_view(o))


# ---------------------------------------------------------------- панель менеджера
def staff_only(view):
    @wraps(view)
    def wrapper(*a, **kw):
        if not session.get("staff"):
            raise Fail("Нужно войти в панель менеджера", 401)
        return view(*a, **kw)
    return wrapper


@app.post("/api/staff/login")
def staff_login():
    d = body()
    s = db.row("SELECT login, password_hash, full_name FROM staff WHERE login = ?", (str(d.get("login", "")).strip(),))
    if not s or not check_password_hash(s["password_hash"], str(d.get("password", ""))):
        raise Fail("Неверный логин или пароль", 401)
    session.clear()
    session["staff"] = s["login"]
    session["staff_name"] = s["full_name"]
    return jsonify(login=s["login"], name=s["full_name"])


@app.post("/api/staff/logout")
def staff_logout():
    session.clear()
    return jsonify(ok=True)


@app.get("/api/staff/me")
@staff_only
def staff_me():
    return jsonify(login=session["staff"], name=session.get("staff_name"))


@app.get("/api/staff/summary")
@staff_only
def staff_summary():
    week = (datetime.now() - timedelta(days=7)).strftime("%Y-%m-%d %H:%M:%S")
    return jsonify(
        byStatus={r["status"]: r["n"] for r in db.rows("SELECT status, COUNT(*) AS n FROM orders GROUP BY status")},
        weekOrders=db.value("SELECT COUNT(*) FROM orders WHERE created_at >= ? AND status <> 'cancelled'", (week,)),
        weekRevenue=db.value("SELECT COALESCE(SUM(total), 0) FROM orders WHERE created_at >= ? AND status <> 'cancelled'", (week,)),
        lowStock=db.value("SELECT COUNT(*) FROM products WHERE stock <= 2"),
    )


@app.get("/api/staff/orders")
@staff_only
def staff_orders():
    status = request.args.get("status")
    where, args = ("WHERE o.status = ?", (status,)) if status in STATUS else ("", ())
    items = db.rows("SELECT o.number, o.created_at, o.status, o.customer_name, o.phone, o.total, d.name AS delivery, "
                    "(SELECT SUM(qty) FROM order_items WHERE order_id = o.id AND product_id IS NOT NULL) AS units "
                    f"FROM orders o JOIN delivery_methods d ON d.code = o.delivery_code {where} ORDER BY o.id DESC", args)
    for i in items:
        i["statusLabel"] = STATUS[i["status"]]
    return jsonify(items=items)


@app.get("/api/staff/orders/<number>")
@staff_only
def staff_order(number):
    o = db.row("SELECT * FROM orders WHERE number = ?", (number,))
    if not o:
        raise Fail("Заказ не найден", 404)
    return jsonify(order_view(o, full=True))


@app.post("/api/staff/orders/<number>/status")
@staff_only
def staff_set_status(number):
    d = body()
    new = d.get("status")
    note = str(d.get("note") or "").strip()[:300] or None
    with db.write() as c:
        o = c.execute("SELECT id, status FROM orders WHERE number = ?", (number,)).fetchone()
        if not o:
            raise Fail("Заказ не найден", 404)
        if new not in NEXT_STATUS[o["status"]]:
            raise Fail(f"Из статуса «{STATUS[o['status']]}» нельзя перейти в «{STATUS.get(new, new)}»", 409)
        if new == "cancelled":
            # товары отменённого заказа возвращаются на склад
            c.execute("UPDATE products SET stock = stock + (SELECT SUM(qty) FROM order_items oi "
                      "WHERE oi.order_id = ? AND oi.product_id = products.id) "
                      "WHERE id IN (SELECT product_id FROM order_items WHERE order_id = ?)", (o["id"], o["id"]))
        c.execute("UPDATE orders SET status = ? WHERE id = ?", (new, o["id"]))
        c.execute("INSERT INTO order_history (order_id, status, note, changed_by) VALUES (?, ?, ?, ?)",
                  (o["id"], new, note, session["staff"]))
    return staff_order(number)


@app.get("/api/staff/stock")
@staff_only
def staff_stock():
    return jsonify(items=db.rows("SELECT p.id, p.slug, p.name, c.name AS category, p.price, p.stock, "
                                 "(SELECT COALESCE(SUM(oi.qty), 0) FROM order_items oi JOIN orders o ON o.id = oi.order_id "
                                 " WHERE oi.product_id = p.id AND o.status <> 'cancelled') AS sold "
                                 "FROM products p JOIN categories c ON c.id = p.category_id ORDER BY p.stock, p.name"))


@app.post("/api/staff/stock/<int:pid>")
@staff_only
def staff_set_stock(pid):
    stock = as_int(body().get("stock"), -1)
    if not 0 <= stock <= 9999:
        raise Fail("Остаток должен быть от 0 до 9999")
    with db.write() as c:
        if c.execute("UPDATE products SET stock = ? WHERE id = ?", (stock, pid)).rowcount != 1:
            raise Fail("Товар не найден", 404)
    return jsonify(id=pid, stock=stock)


def table_names():
    return [r["name"] for r in db.rows("SELECT name FROM sqlite_master WHERE type = 'table' "
                                       "AND name NOT LIKE 'sqlite_%' ORDER BY rowid")]


@app.get("/api/staff/db")
@staff_only
def staff_db():
    return jsonify(file=db.DB_FILE, size=os.path.getsize(db.DB_FILE),
                   tables=[{"name": t, "rows": db.value(f'SELECT COUNT(*) FROM "{t}"')} for t in table_names()])


@app.get("/api/staff/db/<name>")
@staff_only
def staff_db_table(name):
    if name not in table_names():   # имя таблицы проверяется по списку, поэтому его можно подставить в SQL
        raise Fail("Нет такой таблицы", 404)
    cur = db.conn().execute(f'SELECT * FROM "{name}" ORDER BY rowid DESC LIMIT 200')
    cols = [c[0] for c in cur.description]
    data = [[("•••• (хеш скрыт)" if col == "password_hash" else v) for col, v in r.items()] for r in cur.fetchall()]
    return jsonify(columns=cols, rows=data)


if __name__ == "__main__":
    if db.create_if_missing():
        print("Создан файл базы данных:", db.DB_FILE)
    port = int(os.environ.get("PORT", 8010))
    url = f"http://localhost:{port}"
    print(f"МойКомп: {url}   база: {db.DB_FILE}")
    print("Панель менеджера: " + url + "/manager.html   (логин manager, пароль moikomp2026)")
    if not os.environ.get("NO_BROWSER"):
        threading.Timer(1.2, webbrowser.open, (url,)).start()
    app.run(host="127.0.0.1", port=port, debug=False, threaded=True)
