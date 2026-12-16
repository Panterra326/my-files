-- База данных интернет-магазина «МойКомп» (SQLite 3)
-- Создаётся сервером автоматически при первом запуске: python app.py
PRAGMA foreign_keys = ON;

-- ============================================================ справочники
CREATE TABLE categories (
    id          INTEGER PRIMARY KEY,
    code        TEXT    NOT NULL UNIQUE,      -- cpu, gpu, pc ...
    name        TEXT    NOT NULL,             -- «Процессоры»
    name_one    TEXT    NOT NULL,             -- «Процессор»
    icon        TEXT    NOT NULL,             -- имя иконки из assets/icons.svg
    sort_order  INTEGER NOT NULL
);

CREATE TABLE brands (
    id       INTEGER PRIMARY KEY,
    name     TEXT NOT NULL UNIQUE,
    country  TEXT
);

-- ============================================================ товары
CREATE TABLE products (
    id               INTEGER PRIMARY KEY,
    slug             TEXT    NOT NULL UNIQUE,                 -- адрес товара: product.html?p=slug
    category_id      INTEGER NOT NULL REFERENCES categories(id),
    brand_id         INTEGER NOT NULL REFERENCES brands(id),
    name             TEXT    NOT NULL,
    short_text       TEXT    NOT NULL,
    description      TEXT    NOT NULL,
    price            INTEGER NOT NULL CHECK (price > 0),       -- рубли
    old_price        INTEGER CHECK (old_price IS NULL OR old_price > price),
    stock            INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0), -- остаток на складе
    warranty_months  INTEGER NOT NULL DEFAULT 12,
    images           INTEGER NOT NULL DEFAULT 1,              -- число фото в assets/img/p
    is_featured      INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX idx_products_category ON products(category_id);

-- Характеристики: value выводится на сайте, num используется в фильтрах и проверке совместимости
CREATE TABLE specs (
    product_id  INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    code        TEXT    NOT NULL,
    label       TEXT    NOT NULL,
    value       TEXT    NOT NULL,
    num         REAL,
    position    INTEGER NOT NULL,
    PRIMARY KEY (product_id, code)
);
CREATE INDEX idx_specs_code ON specs(code, value);

-- Состав готовых компьютеров
CREATE TABLE pc_parts (
    pc_id    INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    part_id  INTEGER NOT NULL REFERENCES products(id),
    qty      INTEGER NOT NULL DEFAULT 1 CHECK (qty > 0),
    PRIMARY KEY (pc_id, part_id)
);

CREATE TABLE reviews (
    id          INTEGER PRIMARY KEY,
    product_id  INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    author      TEXT    NOT NULL,
    rating      INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
    body        TEXT    NOT NULL,
    created_at  TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);

-- ============================================================ конфигуратор
CREATE TABLE builds (
    id          INTEGER PRIMARY KEY,
    code        TEXT    NOT NULL UNIQUE,   -- короткий код для ссылки builder.html?b=CODE
    total       INTEGER NOT NULL,
    power       INTEGER NOT NULL,          -- оценка потребления, Вт
    created_at  TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);

CREATE TABLE build_items (
    build_id    INTEGER NOT NULL REFERENCES builds(id) ON DELETE CASCADE,
    slot        TEXT    NOT NULL,          -- cpu, mb, ram, gpu, storage, psu, case, cooler
    product_id  INTEGER NOT NULL REFERENCES products(id),
    PRIMARY KEY (build_id, slot)
);

-- ============================================================ продажи
CREATE TABLE services (
    code         TEXT    PRIMARY KEY,
    name         TEXT    NOT NULL,
    price        INTEGER NOT NULL,
    description  TEXT    NOT NULL
);

CREATE TABLE delivery_methods (
    code           TEXT    PRIMARY KEY,
    name           TEXT    NOT NULL,
    price          INTEGER NOT NULL,
    free_from      INTEGER,               -- бесплатно при сумме заказа от
    days_text      TEXT    NOT NULL,
    needs_address  INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE promo_codes (
    code         TEXT    PRIMARY KEY,
    percent      INTEGER NOT NULL CHECK (percent BETWEEN 1 AND 50),
    min_total    INTEGER NOT NULL DEFAULT 0,
    valid_until  TEXT,
    is_active    INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE orders (
    id              INTEGER PRIMARY KEY,
    number          TEXT    NOT NULL UNIQUE,
    created_at      TEXT    NOT NULL DEFAULT (datetime('now', 'localtime')),
    status          TEXT    NOT NULL DEFAULT 'new'
                    CHECK (status IN ('new','confirmed','assembling','ready','shipped','done','cancelled')),
    customer_name   TEXT    NOT NULL,
    phone           TEXT    NOT NULL,
    email           TEXT    NOT NULL,
    delivery_code   TEXT    NOT NULL REFERENCES delivery_methods(code),
    address         TEXT,
    payment         TEXT    NOT NULL CHECK (payment IN ('card','cash')),
    promo_code      TEXT    REFERENCES promo_codes(code),
    items_total     INTEGER NOT NULL,
    discount        INTEGER NOT NULL DEFAULT 0,
    delivery_cost   INTEGER NOT NULL DEFAULT 0,
    total           INTEGER NOT NULL,
    comment         TEXT
);

-- Строка заказа: товар или услуга (сборка, установка ОС)
CREATE TABLE order_items (
    id            INTEGER PRIMARY KEY,
    order_id      INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_id    INTEGER REFERENCES products(id),
    service_code  TEXT    REFERENCES services(code),
    build_id      INTEGER REFERENCES builds(id),
    name          TEXT    NOT NULL,
    price         INTEGER NOT NULL,
    qty           INTEGER NOT NULL CHECK (qty > 0),
    CHECK ((product_id IS NULL) <> (service_code IS NULL))
);

-- История статусов заказа
CREATE TABLE order_history (
    id          INTEGER PRIMARY KEY,
    order_id    INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    status      TEXT    NOT NULL,
    note        TEXT,
    changed_by  TEXT,
    changed_at  TEXT    NOT NULL DEFAULT (datetime('now', 'localtime'))
);

-- Сотрудники магазина (вход в панель менеджера)
CREATE TABLE staff (
    id             INTEGER PRIMARY KEY,
    login          TEXT NOT NULL UNIQUE,
    password_hash  TEXT NOT NULL,
    full_name      TEXT NOT NULL
);

-- ============================================================ начальные данные
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (1, 'pc', 'Готовые компьютеры', 'Компьютер', 'device-desktop', 1);
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (2, 'cpu', 'Процессоры', 'Процессор', 'cpu', 2);
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (3, 'mb', 'Материнские платы', 'Материнская плата', 'cpu-2', 3);
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (4, 'ram', 'Оперативная память', 'Оперативная память', 'device-sd-card', 4);
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (5, 'gpu', 'Видеокарты', 'Видеокарта', 'device-gamepad-2', 5);
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (6, 'storage', 'Накопители', 'Накопитель', 'database', 6);
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (7, 'psu', 'Блоки питания', 'Блок питания', 'plug', 7);
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (8, 'case', 'Корпуса', 'Корпус', 'box', 8);
INSERT INTO categories (id, code, name, name_one, icon, sort_order) VALUES (9, 'cooler', 'Охлаждение', 'Кулер', 'propeller', 9);
INSERT INTO brands (id, name, country) VALUES (1, 'AMD', 'США');
INSERT INTO brands (id, name, country) VALUES (2, 'Intel', 'США');
INSERT INTO brands (id, name, country) VALUES (3, 'MSI', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (4, 'ASUS', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (5, 'GIGABYTE', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (6, 'ASRock', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (7, 'Kingston', 'США');
INSERT INTO brands (id, name, country) VALUES (8, 'G.Skill', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (9, 'Corsair', 'США');
INSERT INTO brands (id, name, country) VALUES (10, 'Palit', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (11, 'Sapphire', 'Гонконг');
INSERT INTO brands (id, name, country) VALUES (12, 'Samsung', 'Южная Корея');
INSERT INTO brands (id, name, country) VALUES (13, 'WD', 'США');
INSERT INTO brands (id, name, country) VALUES (14, 'Crucial', 'США');
INSERT INTO brands (id, name, country) VALUES (15, 'Seagate', 'США');
INSERT INTO brands (id, name, country) VALUES (16, 'DeepCool', 'Китай');
INSERT INTO brands (id, name, country) VALUES (17, 'be quiet!', 'Германия');
INSERT INTO brands (id, name, country) VALUES (18, 'Seasonic', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (19, 'Fractal Design', 'Швеция');
INSERT INTO brands (id, name, country) VALUES (20, 'Lian Li', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (21, 'Cooler Master', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (22, 'Thermalright', 'Тайвань');
INSERT INTO brands (id, name, country) VALUES (23, 'Noctua', 'Австрия');
INSERT INTO brands (id, name, country) VALUES (24, 'ARCTIC', 'Швейцария');
INSERT INTO brands (id, name, country) VALUES (25, 'МойКомп', 'Россия');

INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (1, 'ryzen-5-7500f', 2, 1, 'AMD Ryzen 5 7500F OEM', '6 ядер Zen 4 для недорогой игровой сборки на AM5', 'AMD Ryzen 5 7500F OEM устанавливается в сокет AM5 и имеет 6 ядер и 12 потоков. Частота в режиме буста достигает 5,0 ГГц, объём кэша третьего уровня 32 МБ. Встроенной графики нет, поэтому для сборки понадобится видеокарта. Для охлаждения подойдёт кулер, рассчитанный не менее чем на 65 Вт.', 12490, NULL, 14, 36, 1, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (2, 'ryzen-5-8600g', 2, 1, 'AMD Ryzen 5 8600G BOX', 'Процессор со встроенной графикой Radeon 760M: компьютер без видеокарты', 'AMD Ryzen 5 8600G BOX устанавливается в сокет AM5 и имеет 6 ядер и 12 потоков. Частота в режиме буста достигает 5,0 ГГц, объём кэша третьего уровня 16 МБ. Встроенная графика Radeon 760M позволяет вывести изображение без видеокарты. Для охлаждения подойдёт кулер, рассчитанный не менее чем на 65 Вт.', 17490, NULL, 9, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (3, 'ryzen-5-9600x', 2, 1, 'AMD Ryzen 5 9600X BOX', '6 ядер Zen 5: высокая производительность на ядро при TDP 65 Вт', 'AMD Ryzen 5 9600X BOX устанавливается в сокет AM5 и имеет 6 ядер и 12 потоков. Частота в режиме буста достигает 5,4 ГГц, объём кэша третьего уровня 32 МБ. Встроенная графика Radeon позволяет вывести изображение без видеокарты. Для охлаждения подойдёт кулер, рассчитанный не менее чем на 65 Вт.', 21990, NULL, 11, 36, 1, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (4, 'ryzen-7-9800x3d', 2, 1, 'AMD Ryzen 7 9800X3D BOX', 'Лучший игровой процессор: 96 МБ кэша 3D V-Cache', 'AMD Ryzen 7 9800X3D BOX устанавливается в сокет AM5 и имеет 8 ядер и 16 потоков. Частота в режиме буста достигает 5,2 ГГц, объём кэша третьего уровня 96 МБ. Встроенная графика Radeon позволяет вывести изображение без видеокарты. Для охлаждения подойдёт кулер, рассчитанный не менее чем на 120 Вт.', 52990, 56990, 4, 36, 2, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (5, 'ryzen-9-9950x', 2, 1, 'AMD Ryzen 9 9950X BOX', '16 ядер и 32 потока для рендера, монтажа и компиляции', 'AMD Ryzen 9 9950X BOX устанавливается в сокет AM5 и имеет 16 ядер и 32 потоков. Частота в режиме буста достигает 5,7 ГГц, объём кэша третьего уровня 64 МБ. Встроенная графика Radeon позволяет вывести изображение без видеокарты. Для охлаждения подойдёт кулер, рассчитанный не менее чем на 170 Вт.', 58990, NULL, 3, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (6, 'core-i5-14400f', 2, 2, 'Intel Core i5-14400F BOX', '10 ядер (6P + 4E) для игровых сборок на LGA1700 с памятью DDR4', 'Intel Core i5-14400F BOX устанавливается в сокет LGA1700 и имеет 10 ядер и 16 потоков. Частота в режиме буста достигает 4,7 ГГц, объём кэша третьего уровня 20 МБ. Встроенной графики нет, поэтому для сборки понадобится видеокарта. Для охлаждения подойдёт кулер, рассчитанный не менее чем на 148 Вт.', 14990, NULL, 12, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (7, 'core-ultra-7-265k', 2, 2, 'Intel Core Ultra 7 265K BOX', '20 ядер Arrow Lake и нейропроцессор NPU, разблокированный множитель', 'Intel Core Ultra 7 265K BOX устанавливается в сокет LGA1851 и имеет 20 ядер и 20 потоков. Частота в режиме буста достигает 5,5 ГГц, объём кэша третьего уровня 30 МБ. Встроенная графика Intel Graphics позволяет вывести изображение без видеокарты. Для охлаждения подойдёт кулер, рассчитанный не менее чем на 250 Вт.', 33990, NULL, 5, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (8, 'msi-pro-b650m-a', 3, 3, 'MSI PRO B650M-A WIFI', 'Надёжная mATX-плата для AM5 с Wi-Fi 6E и двумя M.2', 'Плата форм-фактора mATX на чипсете AMD B650 для процессоров с сокетом AM5. Поддерживает память DDR5 (4 слота, до 192 ГБ) и 2 накопителя M.2. Беспроводной модуль Wi-Fi 6E уже установлен.', 15990, NULL, 10, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (9, 'asus-tuf-b650-plus', 3, 4, 'ASUS TUF GAMING B650-PLUS WIFI', 'ATX-плата с усиленным питанием для Ryzen 7 и Ryzen 9', 'Плата форм-фактора ATX на чипсете AMD B650 для процессоров с сокетом AM5. Поддерживает память DDR5 (4 слота, до 192 ГБ) и 2 накопителя M.2. Беспроводной модуль Wi-Fi 6 уже установлен.', 19990, NULL, 7, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (10, 'gigabyte-x870-aorus-elite', 3, 5, 'GIGABYTE X870 AORUS ELITE WIFI7', 'Флагманский чипсет X870, USB4, четыре M.2 и Wi-Fi 7', 'Плата форм-фактора ATX на чипсете AMD X870 для процессоров с сокетом AM5. Поддерживает память DDR5 (4 слота, до 256 ГБ) и 4 накопителя M.2. Беспроводной модуль Wi-Fi 7 уже установлен.', 29990, NULL, 4, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (11, 'asrock-b650i-lightning', 3, 6, 'ASRock B650I Lightning WiFi', 'Mini-ITX плата для компактных сборок на AM5', 'Плата форм-фактора Mini-ITX на чипсете AMD B650 для процессоров с сокетом AM5. Поддерживает память DDR5 (2 слота, до 96 ГБ) и 3 накопителя M.2. Беспроводной модуль Wi-Fi 6E уже установлен.', 18490, NULL, 3, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (12, 'msi-pro-b760m-p-ddr4', 3, 3, 'MSI PRO B760M-P DDR4', 'Доступная mATX-плата для Intel 12-14 поколения с памятью DDR4', 'Плата форм-фактора mATX на чипсете Intel B760 для процессоров с сокетом LGA1700. Поддерживает память DDR4 (2 слота, до 64 ГБ) и 2 накопителя M.2. Подключение к сети выполняется по кабелю.', 10490, NULL, 8, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (13, 'asus-prime-z890-p', 3, 4, 'ASUS PRIME Z890-P WIFI', 'ATX-плата для Intel Core Ultra 200S с разгоном и Wi-Fi 7', 'Плата форм-фактора ATX на чипсете Intel Z890 для процессоров с сокетом LGA1851. Поддерживает память DDR5 (4 слота, до 192 ГБ) и 4 накопителя M.2. Беспроводной модуль Wi-Fi 7 уже установлен.', 24990, NULL, 5, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (14, 'kingston-fury-ddr4-16', 4, 7, 'Kingston FURY Beast 16 ГБ (2×8 ГБ) DDR4-3200', 'Двухканальный комплект DDR4 для офисных и игровых ПК', 'Комплект из 2 модулей общим объёмом 16 ГБ стандарта DDR4. Частота 3200 МГц, тайминг CL16. Два модуля включают двухканальный режим, который заметно ускоряет работу процессора.', 4490, NULL, 20, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (15, 'kingston-fury-ddr4-32', 4, 7, 'Kingston FURY Beast 32 ГБ (2×16 ГБ) DDR4-3200', '32 ГБ DDR4 для платформ Intel LGA1700', 'Комплект из 2 модулей общим объёмом 32 ГБ стандарта DDR4. Частота 3200 МГц, тайминг CL16. Два модуля включают двухканальный режим, который заметно ускоряет работу процессора.', 8490, NULL, 9, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (16, 'kingston-fury-ddr5-32', 4, 7, 'Kingston FURY Beast 32 ГБ (2×16 ГБ) DDR5-6000', 'Оптимальная частота 6000 МГц для процессоров Ryzen', 'Комплект из 2 модулей общим объёмом 32 ГБ стандарта DDR5. Частота 6000 МГц, тайминг CL36. Два модуля включают двухканальный режим, который заметно ускоряет работу процессора.', 13990, NULL, 18, 36, 1, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (17, 'gskill-trident-z5-32', 4, 8, 'G.Skill Trident Z5 RGB 32 ГБ (2×16 ГБ) DDR5-6400', 'Низкие задержки CL32 и RGB-подсветка', 'Комплект из 2 модулей общим объёмом 32 ГБ стандарта DDR5. Частота 6400 МГц, тайминг CL32. Два модуля включают двухканальный режим, который заметно ускоряет работу процессора.', 17490, NULL, 6, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (18, 'corsair-vengeance-64', 4, 9, 'Corsair Vengeance 64 ГБ (2×32 ГБ) DDR5-6000', '64 ГБ для монтажа видео, 3D и виртуальных машин', 'Комплект из 2 модулей общим объёмом 64 ГБ стандарта DDR5. Частота 6000 МГц, тайминг CL30. Два модуля включают двухканальный режим, который заметно ускоряет работу процессора.', 27990, NULL, 4, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (19, 'palit-rtx-5060-dual', 5, 10, 'Palit GeForce RTX 5060 Dual 8 ГБ', 'Игры в Full HD на высоких настройках, DLSS 4', 'Видеокарта на графическом процессоре GeForce RTX 5060 с 8 ГБ видеопамяти. Длина карты 250 мм: перед покупкой проверьте, что она поместится в корпус. Потребление до 145 Вт, производитель рекомендует блок питания от 550 Вт.', 34990, NULL, 9, 36, 1, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (20, 'sapphire-rx-9060-xt', 5, 11, 'Sapphire PULSE Radeon RX 9060 XT 16 ГБ', '16 ГБ видеопамяти для Full HD и QHD', 'Видеокарта на графическом процессоре Radeon RX 9060 XT с 16 ГБ видеопамяти. Длина карты 240 мм: перед покупкой проверьте, что она поместится в корпус. Потребление до 160 Вт, производитель рекомендует блок питания от 500 Вт.', 41990, NULL, 6, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (21, 'msi-rtx-5070-ventus', 5, 3, 'MSI GeForce RTX 5070 VENTUS 2X OC 12 ГБ', 'Компактная карта длиной 242 мм для игр в QHD', 'Видеокарта на графическом процессоре GeForce RTX 5070 с 12 ГБ видеопамяти. Длина карты 242 мм: перед покупкой проверьте, что она поместится в корпус. Потребление до 250 Вт, производитель рекомендует блок питания от 650 Вт.', 62990, NULL, 7, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (22, 'sapphire-rx-9070-xt', 5, 11, 'Sapphire PULSE Radeon RX 9070 XT 16 ГБ', 'Максимум кадров в QHD, 16 ГБ GDDR6', 'Видеокарта на графическом процессоре Radeon RX 9070 XT с 16 ГБ видеопамяти. Длина карты 280 мм: перед покупкой проверьте, что она поместится в корпус. Потребление до 304 Вт, производитель рекомендует блок питания от 750 Вт.', 72990, 76990, 5, 36, 1, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (23, 'gigabyte-rtx-5070-ti', 5, 5, 'GIGABYTE GeForce RTX 5070 Ti WINDFORCE OC 16 ГБ', 'Игры в 4K и работа с нейросетями, 16 ГБ GDDR7', 'Видеокарта на графическом процессоре GeForce RTX 5070 Ti с 16 ГБ видеопамяти. Длина карты 304 мм: перед покупкой проверьте, что она поместится в корпус. Потребление до 300 Вт, производитель рекомендует блок питания от 750 Вт.', 94990, NULL, 3, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (24, 'asus-tuf-rtx-5080', 5, 4, 'ASUS TUF Gaming GeForce RTX 5080 OC 16 ГБ', 'Флагманская производительность в 4K с трассировкой лучей', 'Видеокарта на графическом процессоре GeForce RTX 5080 с 16 ГБ видеопамяти. Длина карты 348 мм: перед покупкой проверьте, что она поместится в корпус. Потребление до 360 Вт, производитель рекомендует блок питания от 850 Вт.', 139990, NULL, 0, 36, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (25, 'kingston-nv3-1tb', 6, 7, 'Kingston NV3 1 ТБ M.2 NVMe', 'Быстрый и недорогой системный SSD PCIe 4.0', 'NVMe SSD объёмом 1 ТБ в форм-факторе M.2 2280. Скорость чтения до 6000 МБ/с, записи до 4000 МБ/с.', 6490, NULL, 25, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (26, 'samsung-990-pro-1tb', 6, 12, 'Samsung 990 PRO 1 ТБ M.2 NVMe', 'Один из самых быстрых SSD PCIe 4.0: до 7450 МБ/с', 'NVMe SSD объёмом 1 ТБ в форм-факторе M.2 2280. Скорость чтения до 7450 МБ/с, записи до 6900 МБ/с.', 11990, NULL, 10, 36, 2, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (27, 'wd-black-sn850x-2tb', 6, 13, 'WD_BLACK SN850X 2 ТБ M.2 NVMe', '2 ТБ для большой библиотеки игр', 'NVMe SSD объёмом 2 ТБ в форм-факторе M.2 2280. Скорость чтения до 7300 МБ/с, записи до 6600 МБ/с.', 17990, NULL, 6, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (28, 'crucial-mx500-1tb', 6, 14, 'Crucial MX500 1 ТБ 2.5" SATA', 'SATA SSD для обновления старых компьютеров', 'SATA SSD объёмом 1 ТБ в форм-факторе 2.5". Скорость чтения до 560 МБ/с, записи до 510 МБ/с.', 7490, NULL, 8, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (29, 'seagate-barracuda-2tb', 6, 15, 'Seagate BarraCuda 2 ТБ 3.5" HDD', 'Жёсткий диск 7200 об/мин для фото, видео и резервных копий', 'HDD объёмом 2 ТБ в форм-факторе 3.5". Скорость чтения до 220 МБ/с, записи до 220 МБ/с.', 6990, NULL, 11, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (30, 'deepcool-pf550', 7, 16, 'DeepCool PF550 550 Вт', 'Блок питания 80 PLUS для офисных и начальных игровых ПК', 'Блок питания стандарта ATX мощностью 550 Вт с сертификатом 80 PLUS. Кабели закреплены несъёмно.', 4290, NULL, 15, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (31, 'bequiet-system-power-10-650', 7, 17, 'be quiet! System Power 10 650 Вт', 'Тихий блок 80 PLUS Bronze с вентилятором 120 мм', 'Блок питания стандарта ATX мощностью 650 Вт с сертификатом 80 PLUS Bronze. Кабели закреплены несъёмно.', 6490, NULL, 9, 36, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (32, 'corsair-rm750e', 7, 9, 'Corsair RM750e 750 Вт', '80 PLUS Gold, полностью модульный, ATX 3.1 с разъёмом 12V-2x6', 'Блок питания стандарта ATX мощностью 750 Вт с сертификатом 80 PLUS Gold. Модульные кабели позволяют подключить только нужные провода и упростить укладку.', 10990, NULL, 12, 36, 2, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (33, 'seasonic-focus-gx-850', 7, 18, 'Seasonic FOCUS GX-850 850 Вт', '80 PLUS Gold, гарантия 10 лет, для RTX 5070 Ti и RTX 5080', 'Блок питания стандарта ATX мощностью 850 Вт с сертификатом 80 PLUS Gold. Модульные кабели позволяют подключить только нужные провода и упростить укладку.', 13990, NULL, 6, 120, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (34, 'bequiet-dark-power-13-1000', 7, 17, 'be quiet! Dark Power 13 1000 Вт', '80 PLUS Titanium для топовых сборок', 'Блок питания стандарта ATX мощностью 1000 Вт с сертификатом 80 PLUS Titanium. Модульные кабели позволяют подключить только нужные провода и упростить укладку.', 27990, NULL, 2, 120, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (35, 'corsair-sf750', 7, 9, 'Corsair SF750 750 Вт SFX', 'Компактный блок SFX 80 PLUS Platinum для Mini-ITX корпусов', 'Блок питания стандарта SFX мощностью 750 Вт с сертификатом 80 PLUS Platinum. Модульные кабели позволяют подключить только нужные провода и упростить укладку.', 15990, NULL, 3, 84, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (36, 'msi-mag-forge-120a', 8, 3, 'MSI MAG FORGE 120A AIRFLOW', 'Сетчатая передняя панель и 6 ARGB-вентиляторов в комплекте', 'Корпус поддерживает материнские платы ATX, mATX, Mini-ITX, видеокарты длиной до 330 мм и процессорные кулеры высотой до 160 мм. Можно установить радиатор жидкостного охлаждения до 360 мм. Блок питания: ATX.', 5990, NULL, 13, 12, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (37, 'deepcool-cc560', 8, 16, 'DeepCool CC560 V2', 'Строгий корпус с закалённым стеклом и 4 вентиляторами', 'Корпус поддерживает материнские платы ATX, mATX, Mini-ITX, видеокарты длиной до 370 мм и процессорные кулеры высотой до 163 мм. Можно установить радиатор жидкостного охлаждения до 360 мм. Блок питания: ATX.', 5490, NULL, 10, 12, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (38, 'fractal-north', 8, 19, 'Fractal Design North Charcoal Black', 'Скандинавский дизайн: передняя панель из ореха', 'Корпус поддерживает материнские платы ATX, mATX, Mini-ITX, видеокарты длиной до 355 мм и процессорные кулеры высотой до 170 мм. Можно установить радиатор жидкостного охлаждения до 360 мм. Блок питания: ATX.', 14990, NULL, 5, 24, 2, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (39, 'lian-li-o11-evo', 8, 20, 'Lian Li O11 Dynamic EVO', 'Аквариум с двумя стёклами для эффектных сборок с СЖО', 'Корпус поддерживает материнские платы ATX, mATX, Mini-ITX, видеокарты длиной до 422 мм и процессорные кулеры высотой до 167 мм. Можно установить радиатор жидкостного охлаждения до 360 мм. Блок питания: ATX.', 15490, NULL, 4, 12, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (40, 'cm-masterbox-q300l', 8, 21, 'Cooler Master MasterBox Q300L', 'Небольшой корпус для плат mATX и Mini-ITX', 'Корпус поддерживает материнские платы mATX, Mini-ITX, видеокарты длиной до 360 мм и процессорные кулеры высотой до 157 мм. Можно установить радиатор жидкостного охлаждения до 240 мм. Блок питания: ATX.', 4990, NULL, 9, 12, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (41, 'fractal-terra', 8, 19, 'Fractal Design Terra Jade', 'Корпус объёмом 10,4 л для Mini-ITX и блока SFX', 'Корпус поддерживает материнские платы Mini-ITX, видеокарты длиной до 322 мм и процессорные кулеры высотой до 77 мм. Жидкостное охлаждение с радиатором не устанавливается. Блок питания: SFX.', 17990, NULL, 3, 24, 3, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (42, 'deepcool-ak400', 9, 16, 'DeepCool AK400', 'Башенный кулер с 4 тепловыми трубками', 'Воздушный кулер для сокетов AM5, AM4, LGA1700, LGA1851, рассчитан на процессоры с тепловыделением до 220 Вт. Высота 155 мм.', 2490, NULL, 22, 24, 1, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (43, 'thermalright-pa120-se', 9, 22, 'Thermalright Peerless Assassin 120 SE', 'Двухбашенный кулер с двумя вентиляторами 120 мм', 'Воздушный кулер для сокетов AM5, AM4, LGA1700, LGA1851, рассчитан на процессоры с тепловыделением до 245 Вт. Высота 155 мм.', 3490, NULL, 14, 24, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (44, 'noctua-nh-d15-g2', 9, 23, 'Noctua NH-D15 G2', 'Тихий воздушный кулер для процессоров до 250 Вт', 'Воздушный кулер для сокетов AM5, AM4, LGA1700, LGA1851, рассчитан на процессоры с тепловыделением до 250 Вт. Высота 168 мм.', 14990, NULL, 3, 72, 2, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (45, 'noctua-nh-l9a-am5', 9, 23, 'Noctua NH-L9a-AM5', 'Низкопрофильный кулер высотой 37 мм для компактных корпусов', 'Воздушный кулер для сокетов AM5, рассчитан на процессоры с тепловыделением до 65 Вт. Высота 37 мм.', 5490, NULL, 6, 72, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (46, 'arctic-liquid-freezer-iii-360', 9, 24, 'ARCTIC Liquid Freezer III 360', 'Жидкостное охлаждение с радиатором 360 мм', 'Жидкостный кулер для сокетов AM5, AM4, LGA1700, LGA1851, рассчитан на процессоры с тепловыделением до 300 Вт. Радиатор 360 мм устанавливается на переднюю или верхнюю панель корпуса.', 9990, NULL, 7, 72, 1, 0);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (47, 'moikomp-start', 1, 25, 'МойКомп Старт', 'Для учёбы, офиса и дома: тихий, без отдельной видеокарты', 'МойКомп Старт. Для учёбы, офиса и дома: тихий, без отдельной видеокарты. Компьютер собирается в нашей мастерской из новых комплектующих, проходит двухчасовой стресс-тест и поставляется с гарантией 3 года на всю сборку. Цена уже включает сборку и ниже, чем при покупке тех же комплектующих по отдельности с оплатой сборки.', 65990, NULL, 6, 36, 2, 0);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (47, 2, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (47, 8, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (47, 16, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (47, 25, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (47, 30, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (47, 40, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (47, 42, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (48, 'moikomp-igrok', 1, 25, 'МойКомп Игрок', 'Игры в Full HD на высоких настройках', 'МойКомп Игрок. Игры в Full HD на высоких настройках. Компьютер собирается в нашей мастерской из новых комплектующих, проходит двухчасовой стресс-тест и поставляется с гарантией 3 года на всю сборку. Цена уже включает сборку и ниже, чем при покупке тех же комплектующих по отдельности с оплатой сборки.', 96990, NULL, 5, 36, 2, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (48, 1, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (48, 8, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (48, 16, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (48, 19, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (48, 25, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (48, 31, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (48, 36, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (48, 42, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (49, 'moikomp-igrok-pro', 1, 25, 'МойКомп Игрок Pro', 'Игры в QHD с высокой частотой кадров', 'МойКомп Игрок Pro. Игры в QHD с высокой частотой кадров. Компьютер собирается в нашей мастерской из новых комплектующих, проходит двухчасовой стресс-тест и поставляется с гарантией 3 года на всю сборку. Цена уже включает сборку и ниже, чем при покупке тех же комплектующих по отдельности с оплатой сборки.', 189990, NULL, 3, 36, 2, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (49, 4, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (49, 9, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (49, 17, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (49, 22, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (49, 26, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (49, 32, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (49, 37, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (49, 43, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (50, 'moikomp-kompakt', 1, 25, 'МойКомп Компакт', 'Мощный компьютер объёмом 10 литров', 'МойКомп Компакт. Мощный компьютер объёмом 10 литров. Компьютер собирается в нашей мастерской из новых комплектующих, проходит двухчасовой стресс-тест и поставляется с гарантией 3 года на всю сборку. Цена уже включает сборку и ниже, чем при покупке тех же комплектующих по отдельности с оплатой сборки.', 164990, NULL, 2, 36, 3, 0);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (50, 3, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (50, 11, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (50, 16, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (50, 21, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (50, 26, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (50, 35, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (50, 41, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (50, 45, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (51, 'moikomp-studiya', 1, 25, 'МойКомп Студия', 'Рабочая станция для монтажа, 3D и нейросетей', 'МойКомп Студия. Рабочая станция для монтажа, 3D и нейросетей. Компьютер собирается в нашей мастерской из новых комплектующих, проходит двухчасовой стресс-тест и поставляется с гарантией 3 года на всю сборку. Цена уже включает сборку и ниже, чем при покупке тех же комплектующих по отдельности с оплатой сборки.', 260990, NULL, 2, 36, 3, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (51, 5, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (51, 10, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (51, 18, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (51, 23, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (51, 27, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (51, 33, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (51, 38, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (51, 46, 1);
INSERT INTO products (id, slug, category_id, brand_id, name, short_text, description, price, old_price, stock, warranty_months, images, is_featured) VALUES (52, 'moikomp-ultra', 1, 25, 'МойКомп Ультра', 'Топовая сборка для игр в 4K', 'МойКомп Ультра. Топовая сборка для игр в 4K. Компьютер собирается в нашей мастерской из новых комплектующих, проходит двухчасовой стресс-тест и поставляется с гарантией 3 года на всю сборку. Цена уже включает сборку и ниже, чем при покупке тех же комплектующих по отдельности с оплатой сборки.', 278990, NULL, 1, 36, 2, 0);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (52, 7, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (52, 13, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (52, 17, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (52, 24, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (52, 27, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (52, 34, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (52, 39, 1);
INSERT INTO pc_parts (pc_id, part_id, qty) VALUES (52, 46, 1);

INSERT INTO specs (product_id, code, label, value, num, position) VALUES (1, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (1, 'cores', 'Ядра', '6', 6, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (1, 'threads', 'Потоки', '12', 12, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (1, 'base_ghz', 'Базовая частота', '3,7 ГГц', 3.7, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (1, 'boost_ghz', 'Частота в бусте', '5,0 ГГц', 5.0, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (1, 'l3', 'Кэш L3', '32 МБ', 32, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (1, 'tdp', 'Тепловыделение (TDP)', '65 Вт', 65, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (1, 'igpu', 'Встроенная графика', 'нет', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (2, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (2, 'cores', 'Ядра', '6', 6, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (2, 'threads', 'Потоки', '12', 12, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (2, 'base_ghz', 'Базовая частота', '4,3 ГГц', 4.3, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (2, 'boost_ghz', 'Частота в бусте', '5,0 ГГц', 5.0, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (2, 'l3', 'Кэш L3', '16 МБ', 16, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (2, 'tdp', 'Тепловыделение (TDP)', '65 Вт', 65, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (2, 'igpu', 'Встроенная графика', 'Radeon 760M', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (3, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (3, 'cores', 'Ядра', '6', 6, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (3, 'threads', 'Потоки', '12', 12, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (3, 'base_ghz', 'Базовая частота', '3,9 ГГц', 3.9, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (3, 'boost_ghz', 'Частота в бусте', '5,4 ГГц', 5.4, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (3, 'l3', 'Кэш L3', '32 МБ', 32, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (3, 'tdp', 'Тепловыделение (TDP)', '65 Вт', 65, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (3, 'igpu', 'Встроенная графика', 'Radeon', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (4, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (4, 'cores', 'Ядра', '8', 8, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (4, 'threads', 'Потоки', '16', 16, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (4, 'base_ghz', 'Базовая частота', '4,7 ГГц', 4.7, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (4, 'boost_ghz', 'Частота в бусте', '5,2 ГГц', 5.2, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (4, 'l3', 'Кэш L3', '96 МБ', 96, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (4, 'tdp', 'Тепловыделение (TDP)', '120 Вт', 120, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (4, 'igpu', 'Встроенная графика', 'Radeon', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (5, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (5, 'cores', 'Ядра', '16', 16, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (5, 'threads', 'Потоки', '32', 32, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (5, 'base_ghz', 'Базовая частота', '4,3 ГГц', 4.3, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (5, 'boost_ghz', 'Частота в бусте', '5,7 ГГц', 5.7, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (5, 'l3', 'Кэш L3', '64 МБ', 64, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (5, 'tdp', 'Тепловыделение (TDP)', '170 Вт', 170, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (5, 'igpu', 'Встроенная графика', 'Radeon', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (6, 'socket', 'Сокет', 'LGA1700', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (6, 'cores', 'Ядра', '10', 10, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (6, 'threads', 'Потоки', '16', 16, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (6, 'base_ghz', 'Базовая частота', '2,5 ГГц', 2.5, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (6, 'boost_ghz', 'Частота в бусте', '4,7 ГГц', 4.7, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (6, 'l3', 'Кэш L3', '20 МБ', 20, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (6, 'tdp', 'Тепловыделение (TDP)', '148 Вт', 148, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (6, 'igpu', 'Встроенная графика', 'нет', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (7, 'socket', 'Сокет', 'LGA1851', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (7, 'cores', 'Ядра', '20', 20, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (7, 'threads', 'Потоки', '20', 20, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (7, 'base_ghz', 'Базовая частота', '3,9 ГГц', 3.9, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (7, 'boost_ghz', 'Частота в бусте', '5,5 ГГц', 5.5, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (7, 'l3', 'Кэш L3', '30 МБ', 30, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (7, 'tdp', 'Тепловыделение (TDP)', '250 Вт', 250, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (7, 'igpu', 'Встроенная графика', 'Intel Graphics', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (8, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (8, 'chipset', 'Чипсет', 'AMD B650', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (8, 'form', 'Форм-фактор', 'mATX', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (8, 'mem_type', 'Тип памяти', 'DDR5', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (8, 'mem_slots', 'Слоты памяти', '4', 4, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (8, 'mem_max', 'Макс. объём памяти', '192 ГБ', 192, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (8, 'm2', 'Разъёмы M.2', '2', 2, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (8, 'wifi', 'Wi-Fi', 'Wi-Fi 6E', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (9, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (9, 'chipset', 'Чипсет', 'AMD B650', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (9, 'form', 'Форм-фактор', 'ATX', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (9, 'mem_type', 'Тип памяти', 'DDR5', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (9, 'mem_slots', 'Слоты памяти', '4', 4, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (9, 'mem_max', 'Макс. объём памяти', '192 ГБ', 192, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (9, 'm2', 'Разъёмы M.2', '2', 2, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (9, 'wifi', 'Wi-Fi', 'Wi-Fi 6', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (10, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (10, 'chipset', 'Чипсет', 'AMD X870', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (10, 'form', 'Форм-фактор', 'ATX', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (10, 'mem_type', 'Тип памяти', 'DDR5', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (10, 'mem_slots', 'Слоты памяти', '4', 4, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (10, 'mem_max', 'Макс. объём памяти', '256 ГБ', 256, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (10, 'm2', 'Разъёмы M.2', '4', 4, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (10, 'wifi', 'Wi-Fi', 'Wi-Fi 7', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (11, 'socket', 'Сокет', 'AM5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (11, 'chipset', 'Чипсет', 'AMD B650', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (11, 'form', 'Форм-фактор', 'Mini-ITX', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (11, 'mem_type', 'Тип памяти', 'DDR5', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (11, 'mem_slots', 'Слоты памяти', '2', 2, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (11, 'mem_max', 'Макс. объём памяти', '96 ГБ', 96, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (11, 'm2', 'Разъёмы M.2', '3', 3, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (11, 'wifi', 'Wi-Fi', 'Wi-Fi 6E', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (12, 'socket', 'Сокет', 'LGA1700', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (12, 'chipset', 'Чипсет', 'Intel B760', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (12, 'form', 'Форм-фактор', 'mATX', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (12, 'mem_type', 'Тип памяти', 'DDR4', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (12, 'mem_slots', 'Слоты памяти', '2', 2, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (12, 'mem_max', 'Макс. объём памяти', '64 ГБ', 64, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (12, 'm2', 'Разъёмы M.2', '2', 2, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (12, 'wifi', 'Wi-Fi', 'нет', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (13, 'socket', 'Сокет', 'LGA1851', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (13, 'chipset', 'Чипсет', 'Intel Z890', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (13, 'form', 'Форм-фактор', 'ATX', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (13, 'mem_type', 'Тип памяти', 'DDR5', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (13, 'mem_slots', 'Слоты памяти', '4', 4, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (13, 'mem_max', 'Макс. объём памяти', '192 ГБ', 192, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (13, 'm2', 'Разъёмы M.2', '4', 4, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (13, 'wifi', 'Wi-Fi', 'Wi-Fi 7', NULL, 8);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (14, 'mem_type', 'Тип памяти', 'DDR4', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (14, 'capacity', 'Объём', '16 ГБ', 16, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (14, 'modules', 'Модулей в комплекте', '2', 2, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (14, 'freq', 'Частота', '3200 МГц', 3200, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (14, 'cl', 'Тайминг CL', '16', 16, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (15, 'mem_type', 'Тип памяти', 'DDR4', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (15, 'capacity', 'Объём', '32 ГБ', 32, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (15, 'modules', 'Модулей в комплекте', '2', 2, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (15, 'freq', 'Частота', '3200 МГц', 3200, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (15, 'cl', 'Тайминг CL', '16', 16, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (16, 'mem_type', 'Тип памяти', 'DDR5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (16, 'capacity', 'Объём', '32 ГБ', 32, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (16, 'modules', 'Модулей в комплекте', '2', 2, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (16, 'freq', 'Частота', '6000 МГц', 6000, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (16, 'cl', 'Тайминг CL', '36', 36, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (17, 'mem_type', 'Тип памяти', 'DDR5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (17, 'capacity', 'Объём', '32 ГБ', 32, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (17, 'modules', 'Модулей в комплекте', '2', 2, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (17, 'freq', 'Частота', '6400 МГц', 6400, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (17, 'cl', 'Тайминг CL', '32', 32, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (18, 'mem_type', 'Тип памяти', 'DDR5', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (18, 'capacity', 'Объём', '64 ГБ', 64, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (18, 'modules', 'Модулей в комплекте', '2', 2, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (18, 'freq', 'Частота', '6000 МГц', 6000, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (18, 'cl', 'Тайминг CL', '30', 30, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (19, 'chip', 'Графический процессор', 'GeForce RTX 5060', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (19, 'vram', 'Видеопамять', '8 ГБ', 8, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (19, 'length', 'Длина', '250 мм', 250, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (19, 'power', 'Потребление', '145 Вт', 145, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (19, 'psu_min', 'Рекомендуемый БП', '550 Вт', 550, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (20, 'chip', 'Графический процессор', 'Radeon RX 9060 XT', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (20, 'vram', 'Видеопамять', '16 ГБ', 16, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (20, 'length', 'Длина', '240 мм', 240, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (20, 'power', 'Потребление', '160 Вт', 160, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (20, 'psu_min', 'Рекомендуемый БП', '500 Вт', 500, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (21, 'chip', 'Графический процессор', 'GeForce RTX 5070', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (21, 'vram', 'Видеопамять', '12 ГБ', 12, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (21, 'length', 'Длина', '242 мм', 242, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (21, 'power', 'Потребление', '250 Вт', 250, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (21, 'psu_min', 'Рекомендуемый БП', '650 Вт', 650, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (22, 'chip', 'Графический процессор', 'Radeon RX 9070 XT', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (22, 'vram', 'Видеопамять', '16 ГБ', 16, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (22, 'length', 'Длина', '280 мм', 280, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (22, 'power', 'Потребление', '304 Вт', 304, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (22, 'psu_min', 'Рекомендуемый БП', '750 Вт', 750, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (23, 'chip', 'Графический процессор', 'GeForce RTX 5070 Ti', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (23, 'vram', 'Видеопамять', '16 ГБ', 16, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (23, 'length', 'Длина', '304 мм', 304, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (23, 'power', 'Потребление', '300 Вт', 300, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (23, 'psu_min', 'Рекомендуемый БП', '750 Вт', 750, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (24, 'chip', 'Графический процессор', 'GeForce RTX 5080', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (24, 'vram', 'Видеопамять', '16 ГБ', 16, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (24, 'length', 'Длина', '348 мм', 348, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (24, 'power', 'Потребление', '360 Вт', 360, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (24, 'psu_min', 'Рекомендуемый БП', '850 Вт', 850, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (25, 'kind', 'Тип', 'NVMe SSD', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (25, 'capacity', 'Объём', '1 ТБ', 1000, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (25, 'read', 'Чтение', '6000 МБ/с', 6000, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (25, 'write', 'Запись', '4000 МБ/с', 4000, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (25, 'drive_form', 'Форм-фактор', 'M.2 2280', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (26, 'kind', 'Тип', 'NVMe SSD', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (26, 'capacity', 'Объём', '1 ТБ', 1000, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (26, 'read', 'Чтение', '7450 МБ/с', 7450, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (26, 'write', 'Запись', '6900 МБ/с', 6900, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (26, 'drive_form', 'Форм-фактор', 'M.2 2280', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (27, 'kind', 'Тип', 'NVMe SSD', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (27, 'capacity', 'Объём', '2 ТБ', 2000, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (27, 'read', 'Чтение', '7300 МБ/с', 7300, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (27, 'write', 'Запись', '6600 МБ/с', 6600, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (27, 'drive_form', 'Форм-фактор', 'M.2 2280', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (28, 'kind', 'Тип', 'SATA SSD', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (28, 'capacity', 'Объём', '1 ТБ', 1000, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (28, 'read', 'Чтение', '560 МБ/с', 560, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (28, 'write', 'Запись', '510 МБ/с', 510, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (28, 'drive_form', 'Форм-фактор', '2.5"', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (29, 'kind', 'Тип', 'HDD', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (29, 'capacity', 'Объём', '2 ТБ', 2000, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (29, 'read', 'Чтение', '220 МБ/с', 220, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (29, 'write', 'Запись', '220 МБ/с', 220, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (29, 'drive_form', 'Форм-фактор', '3.5"', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (30, 'wattage', 'Мощность', '550 Вт', 550, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (30, 'cert', 'Сертификат', '80 PLUS', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (30, 'modular', 'Модульные кабели', 'нет', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (30, 'psu_form', 'Стандарт БП', 'ATX', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (31, 'wattage', 'Мощность', '650 Вт', 650, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (31, 'cert', 'Сертификат', '80 PLUS Bronze', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (31, 'modular', 'Модульные кабели', 'нет', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (31, 'psu_form', 'Стандарт БП', 'ATX', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (32, 'wattage', 'Мощность', '750 Вт', 750, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (32, 'cert', 'Сертификат', '80 PLUS Gold', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (32, 'modular', 'Модульные кабели', 'да', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (32, 'psu_form', 'Стандарт БП', 'ATX', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (33, 'wattage', 'Мощность', '850 Вт', 850, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (33, 'cert', 'Сертификат', '80 PLUS Gold', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (33, 'modular', 'Модульные кабели', 'да', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (33, 'psu_form', 'Стандарт БП', 'ATX', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (34, 'wattage', 'Мощность', '1000 Вт', 1000, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (34, 'cert', 'Сертификат', '80 PLUS Titanium', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (34, 'modular', 'Модульные кабели', 'да', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (34, 'psu_form', 'Стандарт БП', 'ATX', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (35, 'wattage', 'Мощность', '750 Вт', 750, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (35, 'cert', 'Сертификат', '80 PLUS Platinum', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (35, 'modular', 'Модульные кабели', 'да', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (35, 'psu_form', 'Стандарт БП', 'SFX', NULL, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (36, 'forms', 'Поддержка плат', 'ATX, mATX, Mini-ITX', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (36, 'gpu_max', 'Макс. длина видеокарты', '330 мм', 330, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (36, 'cooler_max', 'Макс. высота кулера', '160 мм', 160, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (36, 'rad_max', 'Макс. радиатор СЖО', '360 мм', 360, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (36, 'psu_form', 'Стандарт БП', 'ATX', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (36, 'bays35', 'Отсеки 3,5"', '2', 2, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (36, 'fans', 'Вентиляторы в комплекте', '6', 6, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (37, 'forms', 'Поддержка плат', 'ATX, mATX, Mini-ITX', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (37, 'gpu_max', 'Макс. длина видеокарты', '370 мм', 370, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (37, 'cooler_max', 'Макс. высота кулера', '163 мм', 163, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (37, 'rad_max', 'Макс. радиатор СЖО', '360 мм', 360, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (37, 'psu_form', 'Стандарт БП', 'ATX', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (37, 'bays35', 'Отсеки 3,5"', '2', 2, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (37, 'fans', 'Вентиляторы в комплекте', '4', 4, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (38, 'forms', 'Поддержка плат', 'ATX, mATX, Mini-ITX', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (38, 'gpu_max', 'Макс. длина видеокарты', '355 мм', 355, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (38, 'cooler_max', 'Макс. высота кулера', '170 мм', 170, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (38, 'rad_max', 'Макс. радиатор СЖО', '360 мм', 360, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (38, 'psu_form', 'Стандарт БП', 'ATX', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (38, 'bays35', 'Отсеки 3,5"', '2', 2, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (38, 'fans', 'Вентиляторы в комплекте', '2', 2, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (39, 'forms', 'Поддержка плат', 'ATX, mATX, Mini-ITX', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (39, 'gpu_max', 'Макс. длина видеокарты', '422 мм', 422, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (39, 'cooler_max', 'Макс. высота кулера', '167 мм', 167, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (39, 'rad_max', 'Макс. радиатор СЖО', '360 мм', 360, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (39, 'psu_form', 'Стандарт БП', 'ATX', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (39, 'bays35', 'Отсеки 3,5"', '2', 2, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (39, 'fans', 'Вентиляторы в комплекте', 'нет', 0, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (40, 'forms', 'Поддержка плат', 'mATX, Mini-ITX', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (40, 'gpu_max', 'Макс. длина видеокарты', '360 мм', 360, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (40, 'cooler_max', 'Макс. высота кулера', '157 мм', 157, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (40, 'rad_max', 'Макс. радиатор СЖО', '240 мм', 240, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (40, 'psu_form', 'Стандарт БП', 'ATX', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (40, 'bays35', 'Отсеки 3,5"', '1', 1, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (40, 'fans', 'Вентиляторы в комплекте', '1', 1, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (41, 'forms', 'Поддержка плат', 'Mini-ITX', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (41, 'gpu_max', 'Макс. длина видеокарты', '322 мм', 322, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (41, 'cooler_max', 'Макс. высота кулера', '77 мм', 77, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (41, 'rad_max', 'Макс. радиатор СЖО', 'нет', 0, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (41, 'psu_form', 'Стандарт БП', 'SFX', NULL, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (41, 'bays35', 'Отсеки 3,5"', 'нет', 0, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (41, 'fans', 'Вентиляторы в комплекте', 'нет', 0, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (42, 'cooler_type', 'Тип', 'Воздушный', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (42, 'sockets', 'Совместимые сокеты', 'AM5, AM4, LGA1700, LGA1851', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (42, 'cooler_tdp', 'Отводимая мощность', '220 Вт', 220, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (42, 'height', 'Высота', '155 мм', 155, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (42, 'radiator', 'Радиатор', 'нет', 0, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (43, 'cooler_type', 'Тип', 'Воздушный', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (43, 'sockets', 'Совместимые сокеты', 'AM5, AM4, LGA1700, LGA1851', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (43, 'cooler_tdp', 'Отводимая мощность', '245 Вт', 245, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (43, 'height', 'Высота', '155 мм', 155, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (43, 'radiator', 'Радиатор', 'нет', 0, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (44, 'cooler_type', 'Тип', 'Воздушный', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (44, 'sockets', 'Совместимые сокеты', 'AM5, AM4, LGA1700, LGA1851', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (44, 'cooler_tdp', 'Отводимая мощность', '250 Вт', 250, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (44, 'height', 'Высота', '168 мм', 168, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (44, 'radiator', 'Радиатор', 'нет', 0, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (45, 'cooler_type', 'Тип', 'Воздушный', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (45, 'sockets', 'Совместимые сокеты', 'AM5', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (45, 'cooler_tdp', 'Отводимая мощность', '65 Вт', 65, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (45, 'height', 'Высота', '37 мм', 37, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (45, 'radiator', 'Радиатор', 'нет', 0, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (46, 'cooler_type', 'Тип', 'Жидкостный', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (46, 'sockets', 'Совместимые сокеты', 'AM5, AM4, LGA1700, LGA1851', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (46, 'cooler_tdp', 'Отводимая мощность', '300 Вт', 300, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (46, 'height', 'Высота', '-', 0, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (46, 'radiator', 'Радиатор', '360 мм', 360, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (47, 'purpose', 'Назначение', 'Офис и учёба', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (47, 'cpu_name', 'Процессор', 'AMD Ryzen 5 8600G', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (47, 'gpu_name', 'Видеокарта', 'встроенная Radeon 760M', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (47, 'ram_total', 'Оперативная память', '32 ГБ DDR5', 32, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (47, 'ssd_total', 'Накопитель', '1 ТБ NVMe SSD', 1000, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (47, 'psu_w', 'Блок питания', '550 Вт', 550, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (47, 'case_name', 'Корпус', 'Cooler Master MasterBox Q300L', NULL, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (48, 'purpose', 'Назначение', 'Игры Full HD', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (48, 'cpu_name', 'Процессор', 'AMD Ryzen 5 7500F', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (48, 'gpu_name', 'Видеокарта', 'GeForce RTX 5060 8 ГБ', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (48, 'ram_total', 'Оперативная память', '32 ГБ DDR5', 32, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (48, 'ssd_total', 'Накопитель', '1 ТБ NVMe SSD', 1000, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (48, 'psu_w', 'Блок питания', '650 Вт', 650, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (48, 'case_name', 'Корпус', 'MSI MAG FORGE 120A AIRFLOW', NULL, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (49, 'purpose', 'Назначение', 'Игры QHD', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (49, 'cpu_name', 'Процессор', 'AMD Ryzen 7 9800X3D', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (49, 'gpu_name', 'Видеокарта', 'Radeon RX 9070 XT 16 ГБ', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (49, 'ram_total', 'Оперативная память', '32 ГБ DDR5', 32, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (49, 'ssd_total', 'Накопитель', '1 ТБ NVMe SSD', 1000, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (49, 'psu_w', 'Блок питания', '750 Вт', 750, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (49, 'case_name', 'Корпус', 'DeepCool CC560 V2', NULL, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (50, 'purpose', 'Назначение', 'Компактный', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (50, 'cpu_name', 'Процессор', 'AMD Ryzen 5 9600X', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (50, 'gpu_name', 'Видеокарта', 'GeForce RTX 5070 12 ГБ', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (50, 'ram_total', 'Оперативная память', '32 ГБ DDR5', 32, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (50, 'ssd_total', 'Накопитель', '1 ТБ NVMe SSD', 1000, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (50, 'psu_w', 'Блок питания', '750 Вт', 750, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (50, 'case_name', 'Корпус', 'Fractal Design Terra Jade', NULL, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (51, 'purpose', 'Назначение', 'Работа', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (51, 'cpu_name', 'Процессор', 'AMD Ryzen 9 9950X', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (51, 'gpu_name', 'Видеокарта', 'GeForce RTX 5070 Ti 16 ГБ', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (51, 'ram_total', 'Оперативная память', '64 ГБ DDR5', 64, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (51, 'ssd_total', 'Накопитель', '2 ТБ NVMe SSD', 2000, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (51, 'psu_w', 'Блок питания', '850 Вт', 850, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (51, 'case_name', 'Корпус', 'Fractal Design North Charcoal Black', NULL, 7);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (52, 'purpose', 'Назначение', 'Игры 4K', NULL, 1);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (52, 'cpu_name', 'Процессор', 'Intel Core Ultra 7 265K', NULL, 2);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (52, 'gpu_name', 'Видеокарта', 'GeForce RTX 5080 16 ГБ', NULL, 3);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (52, 'ram_total', 'Оперативная память', '32 ГБ DDR5', 32, 4);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (52, 'ssd_total', 'Накопитель', '2 ТБ NVMe SSD', 2000, 5);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (52, 'psu_w', 'Блок питания', '1000 Вт', 1000, 6);
INSERT INTO specs (product_id, code, label, value, num, position) VALUES (52, 'case_name', 'Корпус', 'Lian Li O11 Dynamic EVO', NULL, 7);

INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (48, 'Артём Ж.', 5, 'Взял сыну для учёбы и игр. Собрано аккуратно, провода уложены, в Cyberpunk на высоких 60+ кадров.', '2026-09-28 18:40:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (48, 'Наталья В.', 4, 'Привезли на следующий день. Тихий, только подсветку пришлось выключить в BIOS, ярковата.', '2026-10-06 11:12:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (49, 'Денис Ш.', 5, '9800X3D с 9070 XT отлично работают в QHD. Температуры под нагрузкой до 75 градусов.', '2026-10-02 21:05:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (51, 'Ольга Р.', 5, 'Монтирую 4K в DaVinci Resolve, рендер стал в три раза быстрее, чем на старом ПК.', '2026-09-19 14:30:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (4, 'Кирилл П.', 5, 'Лучший процессор для игр, прирост в стратегиях огромный.', '2026-09-30 20:15:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (1, 'Михаил Т.', 5, 'За свои деньги лучше нет. Ставил на B650 с BIOS из коробки, всё завелось.', '2026-10-09 09:48:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (19, 'Егор Л.', 4, 'Холодная и тихая. Для Full HD хватает, но 8 ГБ памяти уже впритык.', '2026-10-11 16:22:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (16, 'Сергей Н.', 5, 'EXPO включился сразу, стабильно на 6000.', '2026-10-03 13:05:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (38, 'Анна К.', 5, 'Очень красивый корпус, дерево вживую ещё лучше. Собирать удобно.', '2026-09-25 19:40:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (32, 'Павел Д.', 5, 'При обычной нагрузке вентилятор не крутится вообще.', '2026-10-12 22:10:00');
INSERT INTO reviews (product_id, author, rating, body, created_at) VALUES (42, 'Ринат Г.', 4, 'Хорошо держит Ryzen 5, крепление на AM5 простое.', '2026-10-08 17:35:00');
INSERT INTO services (code, name, price, description) VALUES ('assembly', 'Сборка и стресс-тест', 2990, 'Собираем компьютер из выбранных комплектующих, укладываем кабели, обновляем BIOS и проверяем под нагрузкой 2 часа');
INSERT INTO services (code, name, price, description) VALUES ('os', 'Установка Windows и драйверов', 1490, 'Устанавливаем операционную систему покупателя, драйверы и проверяем работу всех устройств');
INSERT INTO delivery_methods (code, name, price, free_from, days_text, needs_address) VALUES ('pickup', 'Самовывоз из магазина', 0, NULL, 'сегодня или завтра', 0);
INSERT INTO delivery_methods (code, name, price, free_from, days_text, needs_address) VALUES ('courier', 'Курьер по Саранску', 490, 50000, '1-2 дня', 1);
INSERT INTO delivery_methods (code, name, price, free_from, days_text, needs_address) VALUES ('post', 'Транспортная компания по России', 990, NULL, '3-7 дней', 1);
INSERT INTO promo_codes (code, percent, min_total, valid_until, is_active) VALUES ('MOIKOMP5', 5, 10000, NULL, 1);
INSERT INTO promo_codes (code, percent, min_total, valid_until, is_active) VALUES ('STUDENT7', 7, 30000, '2027-06-30', 1);
INSERT INTO promo_codes (code, percent, min_total, valid_until, is_active) VALUES ('UPGRADE10', 10, 100000, '2026-12-31', 1);
INSERT INTO promo_codes (code, percent, min_total, valid_until, is_active) VALUES ('SUMMER2026', 8, 0, '2026-08-31', 1);
INSERT INTO promo_codes (code, percent, min_total, valid_until, is_active) VALUES ('OLDCODE', 15, 0, NULL, 0);
INSERT INTO staff (login, password_hash, full_name) VALUES ('manager', 'scrypt:32768:8:1$MEi7qYqxwAQVtJjx$2f95b00378795d522d98628577bdad480f6e78370a7e88c30c7c367bb2db6829f51485b16ea288d75cef5e838aa81786c68d4e43b4ae9f8962ab63961c918bb1', 'Ковалёва Дарья Сергеевна');

-- Демонстрационные заказы, чтобы в панели менеджера были записи
INSERT INTO orders (id, number, created_at, status, customer_name, phone, email, delivery_code, address, payment, promo_code, items_total, discount, delivery_cost, total) VALUES (1, '10001', '2026-10-14 12:31:00', 'done', 'Илья Корнилов', '79271234501', 'ilya.kornilov@mail.ru', 'pickup', NULL, 'card', NULL, 96990, 0, 0, 96990);
INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES (1, 48, 'МойКомп Игрок', 96990, 1);
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (1, 'new', NULL, NULL, '2026-10-14 12:31:00');
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (1, 'confirmed', 'Покупатель подтвердил заказ по телефону', 'manager', '2026-10-14 12:50:00');
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (1, 'ready', NULL, 'manager', '2026-10-15 10:05:00');
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (1, 'done', 'Выдан в магазине', 'manager', '2026-10-15 18:20:00');
INSERT INTO orders (id, number, created_at, status, customer_name, phone, email, delivery_code, address, payment, promo_code, items_total, discount, delivery_cost, total) VALUES (2, '10002', '2026-10-17 09:15:00', 'shipped', 'Марина Сафонова', '79063334412', 'safonova.m@yandex.ru', 'courier', 'г. Саранск, ул. Гагарина, д. 96, кв. 14', 'cash', NULL, 42470, 0, 490, 42960);
INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES (2, 1, 'AMD Ryzen 5 7500F OEM', 12490, 1);
INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES (2, 8, 'MSI PRO B650M-A WIFI', 15990, 1);
INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES (2, 16, 'Kingston FURY Beast 32 ГБ (2×16 ГБ) DDR5-6000', 13990, 1);
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (2, 'new', NULL, NULL, '2026-10-17 09:15:00');
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (2, 'confirmed', NULL, 'manager', '2026-10-17 09:40:00');
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (2, 'shipped', 'Курьер привезёт с 14:00 до 18:00', 'manager', '2026-10-18 11:00:00');
INSERT INTO orders (id, number, created_at, status, customer_name, phone, email, delivery_code, address, payment, promo_code, items_total, discount, delivery_cost, total) VALUES (3, '10003', '2026-10-19 19:02:00', 'assembling', 'Тимур Абдулов', '79875550190', 'timur.abd@gmail.com', 'pickup', NULL, 'card', NULL, 260990, 0, 0, 260990);
INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES (3, 51, 'МойКомп Студия', 260990, 1);
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (3, 'new', NULL, NULL, '2026-10-19 19:02:00');
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (3, 'confirmed', NULL, 'manager', '2026-10-20 10:10:00');
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (3, 'assembling', 'Сборка и стресс-тест 2 часа', 'manager', '2026-10-20 12:30:00');
INSERT INTO orders (id, number, created_at, status, customer_name, phone, email, delivery_code, address, payment, promo_code, items_total, discount, delivery_cost, total) VALUES (4, '10004', '2026-10-21 08:47:00', 'new', 'Светлана Горшкова', '79172001133', 'gorshkova.sv@mail.ru', 'post', 'г. Рузаевка, ул. Ленина, д. 12', 'card', NULL, 31470, 0, 990, 32460);
INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES (4, 26, 'Samsung 990 PRO 1 ТБ M.2 NVMe', 11990, 2);
INSERT INTO order_items (order_id, product_id, name, price, qty) VALUES (4, 28, 'Crucial MX500 1 ТБ 2.5" SATA', 7490, 1);
INSERT INTO order_history (order_id, status, note, changed_by, changed_at) VALUES (4, 'new', NULL, NULL, '2026-10-21 08:47:00');
