"""Проверка совместимости комплектующих в конфигураторе.

Сборка - это словарь «слот -> товар». Каждое правило сравнивает характеристики
двух или трёх деталей (таблица specs) и возвращает текст проблемы или None.
Ошибка (error) означает, что компьютер не соберётся или не запустится,
предупреждение (warn) - что собрать можно, но есть риск: перегрев, нехватка запаса мощности.
"""
import math

from db import rows

# Порядок слотов в конфигураторе; слот совпадает с кодом категории товара
SLOTS = ["cpu", "mb", "ram", "gpu", "storage", "psu", "case", "cooler"]
REQUIRED = {"cpu", "mb", "ram", "storage", "psu", "case", "cooler"}


def load_parts(ids):
    """Товары с характеристиками: {id: {"id", "cat", "name", "price", "stock", "s": {code: значение}}}"""
    ids = [int(i) for i in ids if i]
    if not ids:
        return {}
    marks = ",".join("?" * len(ids))
    parts = {}
    for r in rows(f"SELECT p.id, p.name, p.price, p.stock, c.code AS cat FROM products p "
                  f"JOIN categories c ON c.id = p.category_id WHERE p.id IN ({marks})", ids):
        parts[r["id"]] = {**r, "s": {}}
    for r in rows(f"SELECT product_id, code, value, num FROM specs WHERE product_id IN ({marks})", ids):
        parts[r["product_id"]]["s"][r["code"]] = r["num"] if r["num"] is not None else r["value"]
    return parts


def _list(text):
    return [x.strip() for x in str(text).split(",")]


# ---------------------------------------------------------------- правила
# Каждое правило: (слоты, функция). Функция получает детали в порядке слотов.

def r_socket(cpu, mb):
    if cpu["s"]["socket"] != mb["s"]["socket"]:
        return "error", f"Сокет процессора {cpu['s']['socket']} не совпадает с сокетом платы {mb['s']['socket']}"


def r_memory_type(ram, mb):
    if ram["s"]["mem_type"] != mb["s"]["mem_type"]:
        return "error", f"Плата поддерживает только {mb['s']['mem_type']}, а выбрана память {ram['s']['mem_type']}"


def r_memory_slots(ram, mb):
    if ram["s"]["modules"] > mb["s"]["mem_slots"]:
        return "error", f"В комплекте {int(ram['s']['modules'])} модуля, а на плате {int(mb['s']['mem_slots'])} слота"
    if ram["s"]["capacity"] > mb["s"]["mem_max"]:
        return "error", f"Плата поддерживает до {int(mb['s']['mem_max'])} ГБ памяти"


def r_board_form(mb, case):
    if mb["s"]["form"] not in _list(case["s"]["forms"]):
        return "error", f"Плата {mb['s']['form']} не помещается в корпус (поддержка: {case['s']['forms']})"


def r_gpu_length(gpu, case):
    if gpu["s"]["length"] > case["s"]["gpu_max"]:
        return "error", f"Видеокарта длиной {int(gpu['s']['length'])} мм не помещается: в корпусе до {int(case['s']['gpu_max'])} мм"


def r_cooler_socket(cooler, cpu):
    if cpu["s"]["socket"] not in _list(cooler["s"]["sockets"]):
        return "error", f"Кулер не крепится на сокет {cpu['s']['socket']}"


def r_cooler_size(cooler, case):
    if cooler["s"]["radiator"]:
        if cooler["s"]["radiator"] > case["s"]["rad_max"]:
            limit = f"до {int(case['s']['rad_max'])} мм" if case["s"]["rad_max"] else "не поддерживается"
            return "error", f"Радиатор {int(cooler['s']['radiator'])} мм не устанавливается в корпус (радиатор {limit})"
    elif cooler["s"]["height"] > case["s"]["cooler_max"]:
        return "error", f"Кулер высотой {int(cooler['s']['height'])} мм не помещается: в корпусе до {int(case['s']['cooler_max'])} мм"


def r_cooler_tdp(cooler, cpu):
    if cooler["s"]["cooler_tdp"] < cpu["s"]["tdp"]:
        return "warn", (f"Кулер рассчитан на {int(cooler['s']['cooler_tdp'])} Вт, а процессор выделяет до {int(cpu['s']['tdp'])} Вт: "
                        "под нагрузкой частоты будут снижаться")


def r_psu_form(psu, case):
    if case["s"]["psu_form"] == "SFX" and psu["s"]["psu_form"] != "SFX":
        return "error", "В корпус помещается только компактный блок питания SFX"


def r_m2(storage, mb):
    if storage["s"]["drive_form"] == "M.2 2280" and not mb["s"]["m2"]:
        return "error", "На плате нет разъёма M.2"


def r_drive_bay(storage, case):
    if storage["s"]["drive_form"] == '3.5"' and not case["s"]["bays35"]:
        return "error", 'В корпусе нет отсека 3,5" для жёсткого диска'


RULES = [
    (("cpu", "mb"), r_socket),
    (("ram", "mb"), r_memory_type),
    (("ram", "mb"), r_memory_slots),
    (("mb", "case"), r_board_form),
    (("gpu", "case"), r_gpu_length),
    (("cooler", "cpu"), r_cooler_socket),
    (("cooler", "case"), r_cooler_size),
    (("cooler", "cpu"), r_cooler_tdp),
    (("psu", "case"), r_psu_form),
    (("storage", "mb"), r_m2),
    (("storage", "case"), r_drive_bay),
]


def run_rules(build, only_slot=None):
    """Все проблемы сборки: [{level, text, slots}]. only_slot - проверять только правила с этим слотом"""
    found = []
    for slots, rule in RULES:
        if only_slot and only_slot not in slots:
            continue
        if all(s in build for s in slots):
            res = rule(*(build[s] for s in slots))
            if res:
                found.append({"level": res[0], "text": res[1], "slots": list(slots)})
    return found


# ---------------------------------------------------------------- питание
def power_estimate(build):
    """Оценка потребления сборки под полной нагрузкой, Вт"""
    w = 0
    if "cpu" in build:
        w += build["cpu"]["s"]["tdp"]
    if "gpu" in build:
        w += build["gpu"]["s"]["power"]
    if "mb" in build:
        w += 45
    if "ram" in build:
        w += 5 * build["ram"]["s"]["modules"]
    if "storage" in build:
        w += 10 if build["storage"]["s"]["kind"] == "HDD" else 7
    if "cooler" in build:
        w += 15 if build["cooler"]["s"]["radiator"] else 5
    if "case" in build:
        w += 3 * build["case"]["s"]["fans"]
    return int(w)


def recommended_psu(build, load):
    """Рекомендуемая мощность блока: запас 30% к нагрузке, округление до 50 Вт,
    но не меньше рекомендации производителя видеокарты"""
    need = math.ceil(load * 1.3 / 50) * 50
    if "gpu" in build:
        need = max(need, int(build["gpu"]["s"]["psu_min"]))
    return need


def power_problems(build, load, need):
    if "psu" not in build or load == 0:
        return []
    have = build["psu"]["s"]["wattage"]
    if have < load:
        return [{"level": "error", "slots": ["psu"],
                 "text": f"Блок питания {int(have)} Вт слабее нагрузки сборки ({load} Вт)"}]
    if have < need:
        return [{"level": "warn", "slots": ["psu"],
                 "text": f"Мало запаса мощности: рекомендуется блок от {need} Вт"}]
    return []


# ---------------------------------------------------------------- итог
def check(selection):
    """selection: {slot: product_id}. Возвращает проблемы, мощность, сумму и
    для каждого слота причину, по которой каждый товар категории не подходит к остальной сборке"""
    parts = load_parts(selection.values())
    build = {}
    for slot, pid in selection.items():
        p = parts.get(int(pid)) if pid else None
        if p and p["cat"] == slot:
            build[slot] = p

    load = power_estimate(build)
    need = recommended_psu(build, load)
    problems = run_rules(build) + power_problems(build, load, need)

    missing = [s for s in SLOTS if s in REQUIRED and s not in build]
    if "cpu" in build and "gpu" not in build and build["cpu"]["s"]["igpu"] == "нет":
        missing.append("gpu")
        problems.append({"level": "error", "slots": ["gpu", "cpu"],
                         "text": "У процессора нет встроенной графики: нужна видеокарта"})

    # Совместимость каждого товара с уже выбранными деталями
    fits = {}
    candidates = rows("SELECT p.id, c.code AS cat FROM products p JOIN categories c ON c.id = p.category_id "
                      "WHERE c.code IN (" + ",".join("?" * len(SLOTS)) + ")", SLOTS)
    pool = load_parts([c["id"] for c in candidates])
    for c in candidates:
        slot = c["cat"]
        trial = {**build, slot: pool[c["id"]]}
        issues = run_rules(trial, only_slot=slot)
        if slot == "psu":
            t_load = power_estimate(trial)
            issues += power_problems(trial, t_load, recommended_psu(trial, t_load))
        bad = [i for i in issues if i["level"] == "error"]
        warn = [i for i in issues if i["level"] == "warn"]
        fits.setdefault(slot, {})[str(c["id"])] = (
            {"ok": False, "why": bad[0]["text"]} if bad else
            {"ok": True, "why": warn[0]["text"]} if warn else {"ok": True})

    errors = [p for p in problems if p["level"] == "error"]
    return {
        "parts": {slot: p["id"] for slot, p in build.items()},
        "total": sum(p["price"] for p in build.values()),
        "power": load,
        "psuNeed": need if build else 0,
        "problems": problems,
        "missing": missing,
        "ready": not missing and not errors,
        "outOfStock": [p["id"] for p in build.values() if p["stock"] < 1],
        "fits": fits,
    }
