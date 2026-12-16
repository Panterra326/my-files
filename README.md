# МойКомп

Интернет-магазин готовых компьютеров и комплектующих с конфигуратором ПК.
Клиент: HTML, CSS, JavaScript. Сервер: Python (Flask). База данных: SQLite.

## Запуск

Нужен Python 3.9 или новее.

```
python app.py
```

Сайт откроется в браузере на http://localhost:8000 (другой порт: `set PORT=8010` перед запуском).
Остановить сервер: Ctrl+C.

Панель менеджера: http://localhost:8000/manager.html, логин `manager`, пароль `moikomp2026`.

## База данных

- Файл `database/moicomp.db` создаётся при первом запуске из скрипта `database/moicomp.sql`.
- 15 таблиц: каталог (categories, brands, products, specs, pc_parts, reviews), конфигуратор (builds, build_items),
  продажи (services, delivery_methods, promo_codes, orders, order_items, order_history), сотрудники (staff).
- При заказе остатки на складе списываются в одной транзакции, при отмене заказа возвращаются.
- Чтобы вернуть базу в исходное состояние, остановите сервер и удалите `database/moicomp.db`.

## Структура

- `app.py` - сервер Flask: страницы из `site/` и API (`/api/products`, `/api/build/check`, `/api/cart/quote`, `/api/orders`, `/api/staff/...`).
- `compat.py` - правила совместимости комплектующих и расчёт мощности блока питания.
- `db.py` - подключение к SQLite и транзакции.
- `database/moicomp.sql` - схема базы и начальные данные.
- `site/` - страницы, стили, скрипты, фото товаров, шрифты и иконки.
- `vendor/` - Flask и его зависимости.

## Промокоды для проверки

`MOIKOMP5` (5% от 10 000 ₽), `STUDENT7` (7% от 30 000 ₽), `UPGRADE10` (10% от 100 000 ₽), `SUMMER2026` (истёк), `OLDCODE` (отключён).
