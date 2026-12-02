-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 4: Generator danych sklepu (schemat source)
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
--
-- Co robi ten skrypt:
--   1. Czyści tabele w schemacie source (można go uruchamiać wiele razy)
--   2. Ustawia "ziarno" losowania, żeby za każdym razem wyszły te same dane
--   3. Wypełnia tabele: kategorie, produkty, klienci, adresy, zamówienia,
--      pozycje zamówień (lata 2024-2025, z sezonowością)
--   4. CELOWO psuje część danych ("brud"), żeby było co czyścić w staging
--
-- Wszystko w czystym SQL: generate_series() tworzy wiersze, random() losuje.
-- Konstrukcja WITH ... AS MATERIALIZED (...) wymusza, żeby PostgreSQL
-- policzył wylosowane wartości raz i zapamiętał je, zanim użyje ich dalej.
-- =============================================


-- =============================================
-- 0. Czyszczenie tabel i ziarno losowania
-- =============================================
TRUNCATE source.order_items, source.orders, source.addresses,
         source.customers, source.products, source.categories;

-- setseed(liczba od -1 do 1): od tego momentu random() zwraca
-- zawsze ten sam ciąg liczb, więc dane są powtarzalne.
SELECT setseed(0.42);


-- =============================================
-- 1. Kategorie (12 sztuk, w 6 kategoriach nadrzędnych)
-- =============================================
INSERT INTO source.categories (category_id, category_name, parent_category) VALUES
  ( 1, 'Smartfony',      'Elektronika'),
  ( 2, 'Laptopy',        'Elektronika'),
  ( 3, 'Audio',          'elektronika'),          -- BRUD: mała litera
  ( 4, 'Telewizory',     'Elektronika'),
  ( 5, 'Małe AGD',       'Dom i ogród'),
  ( 6, 'Meble',          'Dom i ogród'),
  ( 7, 'Odzież damska',  'Moda'),
  ( 8, 'Odzież męska',   'Moda '),                -- BRUD: spacja na końcu
  ( 9, 'Obuwie',         'Moda'),
  (10, 'Sport',          'Sport i turystyka'),
  (11, 'Książki',        'Kultura i rozrywka'),
  (12, 'Zabawki',        'Dziecko');


-- =============================================
-- 2. Produkty (200 sztuk)
-- Każda kategoria ma swoje rodzaje produktów, marki i przedział cen.
-- Koszt zakupu (unit_cost) to 45-75% ceny, więc marża jest zawsze dodatnia.
-- =============================================
INSERT INTO source.products (product_id, product_name, category_id, brand,
                             unit_price, unit_cost, created_at)
WITH cfg (category_id, nouns, brands, price_min, price_max) AS (
  VALUES
  ( 1, ARRAY['Smartfon'],                                   ARRAY['Samsung','Apple','Xiaomi','Motorola','Oppo'],    699, 5499),
  ( 2, ARRAY['Laptop','Notebook'],                          ARRAY['Lenovo','Dell','HP','Asus','Acer'],             1999, 7999),
  ( 3, ARRAY['Słuchawki','Głośnik','Soundbar'],             ARRAY['Sony','JBL','Philips','Marshall'],                99, 1499),
  ( 4, ARRAY['Telewizor'],                                  ARRAY['Samsung','LG','Philips','Sony'],                1299, 6999),
  ( 5, ARRAY['Ekspres do kawy','Odkurzacz','Blender','Czajnik'], ARRAY['Philips','Bosch','DeLonghi','Tefal'],        79, 2499),
  ( 6, ARRAY['Krzesło','Biurko','Regał','Komoda'],          ARRAY['Black Red White','Agata','VOX','Forte'],         149, 1999),
  ( 7, ARRAY['Sukienka','Bluzka','Kurtka damska','Spódnica'], ARRAY['Reserved','Mohito','Orsay','House'],            49,  499),
  ( 8, ARRAY['Koszula','Kurtka męska','Spodnie','Bluza'],   ARRAY['Reserved','Wólczanka','Vistula','House'],         59,  599),
  ( 9, ARRAY['Buty sportowe','Trampki','Botki','Sandały'],  ARRAY['Nike','Adidas','CCC','Wojas'],                    99,  699),
  (10, ARRAY['Rower','Hulajnoga','Hantle','Mata do jogi','Plecak turystyczny'], ARRAY['Kross','Spokey','Head','Martes'], 49, 3499),
  (11, ARRAY['Książka','Poradnik','Powieść'],               ARRAY['Znak','Helion','Albatros','Rebis'],               19,   89),
  (12, ARRAY['Klocki','Lalka','Puzzle','Gra planszowa'],    ARRAY['LEGO','Trefl','Mattel','Hasbro'],                 29,  599)
),
p AS MATERIALIZED (
  SELECT
    gs AS product_id,
    c.category_id,
    c.nouns [1 + floor(random() * array_length(c.nouns, 1))::int]  AS noun,
    c.brands[1 + floor(random() * array_length(c.brands, 1))::int] AS brand,
    -- model np. "K42": losowa litera + liczba
    chr(65 + floor(random() * 26)::int) || (10 + floor(random() * 90)::int) AS model,
    -- cena "marketingowa" kończąca się na ,99 (np. 1299.99)
    (greatest(round((c.price_min + random() * (c.price_max - c.price_min)) / 10) * 10, 20) - 0.01)::numeric(10,2) AS price,
    random() AS r_cost,
    random() AS r_dirt,
    timestamp '2022-01-01' + random() * (timestamp '2023-12-31' - timestamp '2022-01-01') AS created_at
  FROM generate_series(1, 200) AS gs
  JOIN cfg c ON c.category_id = 1 + (gs - 1) % 12     -- produkty rozdzielone po równo między kategorie
)
SELECT
  product_id,
  noun || ' ' || brand || ' ' || model,
  category_id,
  CASE WHEN r_dirt < 0.03 THEN NULL                   -- BRUD: brak marki
       WHEN r_dirt < 0.08 THEN upper(brand)           -- BRUD: marka WIELKIMI literami
       ELSE brand END,
  price,
  CASE WHEN r_dirt > 0.985 THEN NULL                  -- BRUD: brak kosztu (3 produkty)
       ELSE round(price * (0.45 + r_cost * 0.30)::numeric, 2) END,
  created_at
FROM p;


-- =============================================
-- 3. Klienci (2000 osób, polskie imiona i nazwiska)
-- Nazwiska mają formę męską i żeńską (Kowalski / Kowalska) - ta sama
-- pozycja w obu tablicach to to samo nazwisko.
-- =============================================
INSERT INTO source.customers (customer_id, first_name, last_name, email, phone,
                              gender, birth_date, registered_at)
WITH n AS MATERIALIZED (
  SELECT
    gs AS customer_id,
    CASE WHEN random() < 0.52 THEN 'K' ELSE 'M' END AS g,
    1 + floor(random() * 25)::int AS i_first,
    1 + floor(random() * 30)::int AS i_last,
    (ARRAY['gmail.com','wp.pl','onet.pl','o2.pl','interia.pl','outlook.com'])[1 + floor(random() * 6)::int] AS domain,
    (500000000 + floor(random() * 399999999))::bigint::text AS phone9,   -- 9 cyfr, zaczyna się od 5-8
    date '1955-01-01' + floor(random() * (date '2006-12-31' - date '1955-01-01'))::int AS bd,
    timestamp '2022-01-01' + random() * (timestamp '2025-12-15' - timestamp '2022-01-01') AS registered_at,
    random() AS r_email, random() AS r_phone, random() AS r_gender, random() AS r_bd
  FROM generate_series(1, 2000) AS gs
),
names AS (
  SELECT n.*,
    CASE WHEN g = 'K' THEN
      (ARRAY['Anna','Maria','Katarzyna','Małgorzata','Agnieszka','Barbara','Ewa','Krystyna','Magdalena','Joanna',
             'Aleksandra','Monika','Zofia','Natalia','Julia','Karolina','Marta','Beata','Dorota','Paulina',
             'Weronika','Justyna','Alicja','Hanna','Wiktoria'])[i_first]
    ELSE
      (ARRAY['Piotr','Krzysztof','Andrzej','Tomasz','Paweł','Jan','Michał','Marcin','Jakub','Adam',
             'Łukasz','Mateusz','Marek','Grzegorz','Wojciech','Kamil','Dawid','Bartosz','Szymon','Filip',
             'Maciej','Rafał','Sebastian','Antoni','Kacper'])[i_first]
    END AS first_name,
    CASE WHEN g = 'K' THEN
      (ARRAY['Nowak','Kowalska','Wiśniewska','Wójcik','Kowalczyk','Kamińska','Lewandowska','Zielińska','Szymańska','Woźniak',
             'Dąbrowska','Kozłowska','Jankowska','Mazur','Wojciechowska','Kwiatkowska','Krawczyk','Kaczmarek','Piotrowska','Grabowska',
             'Zając','Pawłowska','Michalska','Król','Wieczorek','Jabłońska','Wróbel','Nowakowska','Majewska','Olszewska'])[i_last]
    ELSE
      (ARRAY['Nowak','Kowalski','Wiśniewski','Wójcik','Kowalczyk','Kamiński','Lewandowski','Zieliński','Szymański','Woźniak',
             'Dąbrowski','Kozłowski','Jankowski','Mazur','Wojciechowski','Kwiatkowski','Krawczyk','Kaczmarek','Piotrowski','Grabowski',
             'Zając','Pawłowski','Michalski','Król','Wieczorek','Jabłoński','Wróbel','Nowakowski','Majewski','Olszewski'])[i_last]
    END AS last_name
  FROM n
),
e AS (
  -- e-mail bez polskich znaków: jan.kowalski123@wp.pl
  SELECT names.*,
    translate(first_name, 'ąćęłńóśźżĄĆĘŁŃÓŚŹŻ', 'acelnoszzACELNOSZZ') || '.' ||
    translate(last_name,  'ąćęłńóśźżĄĆĘŁŃÓŚŹŻ', 'acelnoszzACELNOSZZ') ||
    customer_id || '@' || domain AS email_base
  FROM names
)
SELECT
  customer_id,
  first_name,
  last_name,
  CASE WHEN r_email < 0.02 THEN NULL                      -- BRUD: brak e-maila
       WHEN r_email < 0.06 THEN upper(email_base)         -- BRUD: WIELKIE litery
       WHEN r_email < 0.10 THEN email_base                -- BRUD: Jan.Kowalski123@wp.pl
       WHEN r_email < 0.11 THEN ' ' || lower(email_base)  -- BRUD: spacja na początku
       ELSE lower(email_base) END,
  CASE WHEN r_phone < 0.08 THEN NULL                      -- BRUD: brak telefonu
       -- BRUD (celowy): różne formaty zapisu tego samego numeru
       WHEN r_phone < 0.58 THEN substr(phone9,1,3) || ' ' || substr(phone9,4,3) || ' ' || substr(phone9,7,3)
       WHEN r_phone < 0.78 THEN '+48 ' || substr(phone9,1,3) || ' ' || substr(phone9,4,3) || ' ' || substr(phone9,7,3)
       WHEN r_phone < 0.93 THEN phone9
       ELSE substr(phone9,1,3) || '-' || substr(phone9,4,3) || '-' || substr(phone9,7,3) END,
  CASE WHEN r_gender < 0.02 THEN NULL                     -- BRUD: brak płci
       WHEN r_gender < 0.05 THEN lower(g)                 -- BRUD: 'k' / 'm'
       ELSE g END,
  -- BRUD (celowy): data urodzenia jako tekst w różnych formatach
  CASE WHEN r_bd < 0.70 THEN to_char(bd, 'YYYY-MM-DD')    -- 1985-03-17
       WHEN r_bd < 0.85 THEN to_char(bd, 'DD.MM.YYYY')    -- 17.03.1985
       WHEN r_bd < 0.95 THEN to_char(bd, 'DD/MM/YYYY')    -- 17/03/1985
       WHEN r_bd < 0.97 THEN ''                           -- pusty tekst
       ELSE NULL END,
  registered_at
FROM e;


-- =============================================
-- 4. Adresy (każdy klient ma 1-3 adresy dostawy)
-- 75% klientów: 1 adres, 20%: 2 adresy, 5%: 3 adresy.
-- Miasta ze wszystkich 16 województw. "weight" = jak często miasto
-- się pojawia (Warszawa częściej niż Suwałki).
-- =============================================
INSERT INTO source.addresses (address_id, customer_id, street, city, postal_code,
                              voivodeship, country)
WITH cities (city_id, city, voivodeship, postal_prefix, weight) AS (
  VALUES
  ( 1, 'Warszawa',                'mazowieckie',          '00', 20),
  ( 2, 'Radom',                   'mazowieckie',          '26',  3),
  ( 3, 'Płock',                   'mazowieckie',          '09',  2),
  ( 4, 'Kraków',                  'małopolskie',          '30',  9),
  ( 5, 'Tarnów',                  'małopolskie',          '33',  2),
  ( 6, 'Nowy Sącz',               'małopolskie',          '33',  1),
  ( 7, 'Katowice',                'śląskie',              '40',  5),
  ( 8, 'Gliwice',                 'śląskie',              '44',  3),
  ( 9, 'Częstochowa',             'śląskie',              '42',  3),
  (10, 'Bielsko-Biała',           'śląskie',              '43',  2),
  (11, 'Poznań',                  'wielkopolskie',        '60',  7),
  (12, 'Kalisz',                  'wielkopolskie',        '62',  2),
  (13, 'Konin',                   'wielkopolskie',        '62',  1),
  (14, 'Wrocław',                 'dolnośląskie',         '50',  8),
  (15, 'Wałbrzych',               'dolnośląskie',         '58',  2),
  (16, 'Legnica',                 'dolnośląskie',         '59',  2),
  (17, 'Łódź',                    'łódzkie',              '90',  7),
  (18, 'Piotrków Trybunalski',    'łódzkie',              '97',  1),
  (19, 'Gdańsk',                  'pomorskie',            '80',  6),
  (20, 'Gdynia',                  'pomorskie',            '81',  3),
  (21, 'Słupsk',                  'pomorskie',            '76',  1),
  (22, 'Szczecin',                'zachodniopomorskie',   '70',  4),
  (23, 'Koszalin',                'zachodniopomorskie',   '75',  2),
  (24, 'Bydgoszcz',               'kujawsko-pomorskie',   '85',  4),
  (25, 'Toruń',                   'kujawsko-pomorskie',   '87',  3),
  (26, 'Lublin',                  'lubelskie',            '20',  4),
  (27, 'Zamość',                  'lubelskie',            '22',  1),
  (28, 'Rzeszów',                 'podkarpackie',         '35',  3),
  (29, 'Przemyśl',                'podkarpackie',         '37',  1),
  (30, 'Białystok',               'podlaskie',            '15',  3),
  (31, 'Suwałki',                 'podlaskie',            '16',  1),
  (32, 'Olsztyn',                 'warmińsko-mazurskie',  '10',  3),
  (33, 'Elbląg',                  'warmińsko-mazurskie',  '82',  1),
  (34, 'Kielce',                  'świętokrzyskie',       '25',  3),
  (35, 'Ostrowiec Świętokrzyski', 'świętokrzyskie',       '27',  1),
  (36, 'Opole',                   'opolskie',             '45',  2),
  (37, 'Nysa',                    'opolskie',             '48',  1),
  (38, 'Zielona Góra',            'lubuskie',             '65',  2),
  (39, 'Gorzów Wielkopolski',     'lubuskie',             '66',  2)
),
-- "rozmnażamy" każde miasto tyle razy, ile wynosi jego waga,
-- i numerujemy: losując numer 1..N, duże miasta trafiają się częściej
city_pool AS (
  SELECT row_number() OVER (ORDER BY c.city_id, k) AS pool_no, c.*
  FROM cities c
  CROSS JOIN LATERAL generate_series(1, c.weight) AS k
),
cust AS MATERIALIZED (
  SELECT customer_id,
         CASE WHEN r < 0.75 THEN 1 WHEN r < 0.95 THEN 2 ELSE 3 END AS n_addr
  FROM (SELECT customer_id, random() AS r FROM source.customers ORDER BY customer_id) x
),
a AS MATERIALIZED (
  SELECT
    row_number() OVER (ORDER BY cust.customer_id, k)::int AS address_id,
    cust.customer_id,
    1 + floor(random() * (SELECT count(*) FROM city_pool))::int AS pool_no,
    (ARRAY['ul. Marszałkowska','ul. Długa','ul. Polna','ul. Leśna','ul. Słoneczna','ul. Krótka',
           'ul. Szkolna','ul. Ogrodowa','ul. Lipowa','ul. Kościuszki','ul. Mickiewicza',
           'ul. Sienkiewicza','al. Jana Pawła II','ul. Piłsudskiego','ul. Kwiatowa'])[1 + floor(random() * 15)::int]
      || ' ' || (1 + floor(random() * 150)::int)
      || CASE WHEN random() < 0.6 THEN '/' || (1 + floor(random() * 80)::int) ELSE '' END AS street,
    lpad(floor(random() * 1000)::int::text, 3, '0') AS postal_suffix,
    random() AS r_city, random() AS r_voiv, random() AS r_postal, random() AS r_country
  FROM cust
  CROSS JOIN LATERAL generate_series(1, cust.n_addr) AS k
)
SELECT
  a.address_id,
  a.customer_id,
  a.street,
  CASE WHEN a.r_city < 0.04 THEN upper(cp.city)             -- BRUD: WARSZAWA
       WHEN a.r_city < 0.08 THEN lower(cp.city)             -- BRUD: warszawa
       WHEN a.r_city < 0.11 THEN '  ' || cp.city || ' '     -- BRUD: spacje
       ELSE cp.city END,
  CASE WHEN a.r_postal < 0.03 THEN cp.postal_prefix || a.postal_suffix          -- BRUD: bez myślnika (00950)
       ELSE cp.postal_prefix || '-' || a.postal_suffix END,
  CASE WHEN a.r_voiv < 0.01 THEN NULL                       -- BRUD: brak województwa
       WHEN a.r_voiv < 0.05 THEN upper(cp.voivodeship)      -- BRUD: MAZOWIECKIE
       WHEN a.r_voiv < 0.09 THEN initcap(cp.voivodeship)    -- BRUD: Mazowieckie
       WHEN a.r_voiv < 0.11 THEN 'woj. ' || cp.voivodeship  -- BRUD: woj. mazowieckie
       WHEN a.r_voiv < 0.13 THEN cp.voivodeship || ' '      -- BRUD: spacja na końcu
       ELSE cp.voivodeship END,
  CASE WHEN a.r_country < 0.03 THEN 'PL'                    -- BRUD: różne zapisy kraju
       WHEN a.r_country < 0.05 THEN 'Poland'
       ELSE 'Polska' END
FROM a
JOIN city_pool cp ON cp.pool_no = a.pool_no;


-- =============================================
-- 5. Zamówienia (2024-2025, ok. 16 tys.)
-- Liczba zamówień dziennie zależy od:
--   - miesiąca (listopad i grudzień = szczyt przedświąteczny),
--   - Black Friday (ostatni piątek listopada = 3x więcej),
--   - dnia tygodnia (w weekend trochę mniej),
--   - roku (2025 o 15% lepszy niż 2024 - sklep rośnie).
-- Klienci są losowani nierówno: część kupuje często, część raz.
-- =============================================
INSERT INTO source.orders (order_id, customer_id, address_id, order_date, status,
                           payment_method, shipping_cost)
WITH cal AS MATERIALIZED (
  SELECT
    d::date AS day,
    round(
      20                                                          -- średnio ok. 20 zamówień dziennie
      * CASE extract(month FROM d)::int
          WHEN 1 THEN 0.80 WHEN 2 THEN 0.75 WHEN 3 THEN 0.90 WHEN 4  THEN 0.95
          WHEN 5 THEN 1.00 WHEN 6 THEN 0.95 WHEN 7 THEN 0.90 WHEN 8  THEN 0.95
          WHEN 9 THEN 1.00 WHEN 10 THEN 1.05 WHEN 11 THEN 1.50 WHEN 12 THEN 1.70 END
      * CASE WHEN d::date IN (date '2024-11-29', date '2025-11-28') THEN 3 ELSE 1 END   -- Black Friday
      * CASE WHEN extract(isodow FROM d) IN (6, 7) THEN 0.90 ELSE 1 END                 -- weekend
      * CASE WHEN extract(year FROM d) = 2025 THEN 1.15 ELSE 1 END                     -- wzrost r/r
      * (0.80 + random() * 0.40)                                                       -- losowy szum ±20%
    )::int AS n_orders
  FROM generate_series(date '2024-01-01', date '2025-12-31', interval '1 day') AS d
),
o AS MATERIALIZED (
  SELECT
    row_number() OVER (ORDER BY cal.day, k)::int AS order_id,
    cal.day + make_interval(secs => 6 * 3600 + floor(random() * 18 * 3600)) AS order_date,   -- godz. 6:00-24:00
    -- power(random(), 1.3) przesuwa losowanie w stronę niskich numerów,
    -- więc część klientów zamawia dużo częściej niż reszta (przyda się do RFM)
    1 + floor(power(random(), 1.3) * 2000)::int AS customer_id,
    random() AS r_addr, random() AS r_addr2, random() AS r_status, random() AS r_pay, random() AS r_dirt
  FROM cal
  CROSS JOIN LATERAL generate_series(1, cal.n_orders) AS k
),
ca AS (
  -- lista adresów każdego klienta, np. {12, 13}
  SELECT customer_id, array_agg(address_id ORDER BY address_id) AS addrs
  FROM source.addresses
  GROUP BY customer_id
)
SELECT
  o.order_id,
  o.customer_id,
  CASE WHEN o.r_dirt < 0.005 THEN NULL                                 -- BRUD: brak adresu dostawy
       WHEN o.r_addr < 0.70 THEN ca.addrs[1]                           -- najczęściej adres główny
       ELSE ca.addrs[1 + floor(o.r_addr2 * cardinality(ca.addrs))::int] END,
  o.order_date,
  CASE
    WHEN o.order_date >= timestamp '2025-12-28' THEN 'shipped'        -- ostatnie dni: jeszcze w drodze
    WHEN o.r_status < 0.86 THEN
      CASE WHEN o.r_dirt > 0.98 THEN 'Delivered'                      -- BRUD: wielka litera
           WHEN o.r_dirt > 0.97 THEN 'DELIVERED '                     -- BRUD: wielkie + spacja
           ELSE 'delivered' END
    WHEN o.r_status < 0.93 THEN 'cancelled'
    ELSE 'returned'
  END,
  CASE WHEN o.r_dirt BETWEEN 0.50 AND 0.51 THEN NULL                   -- BRUD: brak metody płatności
       WHEN o.r_pay < 0.35 THEN 'blik'
       WHEN o.r_pay < 0.65 THEN 'karta'
       WHEN o.r_pay < 0.80 THEN 'przelew'
       WHEN o.r_pay < 0.92 THEN 'pobranie'
       WHEN o.r_pay < 0.95 THEN 'BLIK'                                 -- BRUD: inna pisownia
       ELSE 'paypal' END,
  NULL                                   -- koszt dostawy uzupełnimy w kroku 7 (zależy od wartości koszyka)
FROM o
JOIN ca ON ca.customer_id = o.customer_id
ORDER BY o.order_id;


-- =============================================
-- 6. Pozycje zamówień (1-5 produktów w zamówieniu)
-- 1 pozycja: 40%, 2: 30%, 3: 15%, 4: 10%, 5: 5%.
-- Cena w chwili zakupu = cena z katalogu, w 2025 o 5% wyższa (inflacja).
-- Rabaty częstsze i większe w listopadzie i grudniu.
-- =============================================
INSERT INTO source.order_items (order_item_id, order_id, product_id, quantity,
                                unit_price, discount_pct)
WITH o AS MATERIALIZED (
  SELECT order_id, order_date, random() AS r_n
  FROM source.orders
  ORDER BY order_id
),
it AS MATERIALIZED (
  SELECT
    o.order_id, o.order_date, k,
    -- power(..., 1.4): produkty o niskich numerach to "bestsellery"
    1 + floor(power(random(), 1.4) * 200)::int AS product_id,
    random() AS r_qty, random() AS r_disc, random() AS r_dirt
  FROM o
  CROSS JOIN LATERAL generate_series(1,
    CASE WHEN o.r_n < 0.40 THEN 1 WHEN o.r_n < 0.70 THEN 2 WHEN o.r_n < 0.85 THEN 3
         WHEN o.r_n < 0.95 THEN 4 ELSE 5 END) AS k
)
SELECT
  row_number() OVER (ORDER BY it.order_id, it.k)::int AS order_item_id,
  it.order_id,
  it.product_id,
  CASE WHEN it.r_dirt < 0.002 THEN 0                                    -- BRUD: ilość 0
       WHEN it.r_dirt < 0.004 THEN -1                                   -- BRUD: ilość ujemna
       WHEN it.r_qty  < 0.75 THEN 1
       WHEN it.r_qty  < 0.92 THEN 2
       WHEN it.r_qty  < 0.98 THEN 3
       ELSE 4 END,
  CASE WHEN it.r_dirt > 0.998 THEN NULL                                 -- BRUD: brak ceny
       WHEN extract(year FROM it.order_date) = 2025 THEN round(p.unit_price * 1.05, 2)
       ELSE p.unit_price END,
  CASE
    WHEN extract(month FROM it.order_date) IN (11, 12) THEN             -- sezon: więcej rabatów
      CASE WHEN it.r_disc < 0.45 THEN 0 WHEN it.r_disc < 0.65 THEN 10
           WHEN it.r_disc < 0.85 THEN 15 WHEN it.r_disc < 0.95 THEN 20 ELSE 30 END
    ELSE
      CASE WHEN it.r_disc < 0.70 THEN 0 WHEN it.r_disc < 0.85 THEN 5
           WHEN it.r_disc < 0.93 THEN 10 WHEN it.r_disc < 0.98 THEN 15 ELSE 20 END
  END
FROM it
JOIN source.products p ON p.product_id = it.product_id
ORDER BY 1;

-- BRUD: kilka pozycji wskazuje na produkt, którego nie ma w katalogu
UPDATE source.order_items SET product_id = 999
WHERE order_item_id % 7919 = 0;

-- BRUD: kilka rabatów powyżej 100% (błąd systemu)
UPDATE source.order_items SET discount_pct = 110
WHERE order_item_id % 9973 = 0;


-- =============================================
-- 7. Koszt dostawy: darmowa od 300 zł, inaczej 9.99-19.99 zł
-- (liczony po pozycjach, bo zależy od wartości koszyka)
-- =============================================
UPDATE source.orders o
SET shipping_cost =
  CASE WHEN t.basket >= 300 THEN 0
       -- stawka zależna od numeru zamówienia (reszta z dzielenia przez 4),
       -- zamiast random(): wynik nie zależy od kolejności aktualizacji wierszy
       ELSE (ARRAY[9.99, 12.99, 14.99, 19.99])[1 + o.order_id % 4] END
FROM (
  SELECT order_id,
         sum(quantity * unit_price * (1 - discount_pct / 100)) AS basket
  FROM source.order_items
  GROUP BY order_id
) t
WHERE t.order_id = o.order_id;

-- BRUD: ok. 1% zamówień bez kosztu dostawy
UPDATE source.orders SET shipping_cost = NULL
WHERE order_id % 97 = 0;


-- =============================================
-- 8. Data rejestracji nie może być późniejsza niż pierwsze zamówienie.
-- Jeśli wylosowaliśmy taką sytuację, cofamy rejestrację o 1-180 dni
-- przed pierwszym zakupem.
-- =============================================
UPDATE source.customers c
SET registered_at = f.first_order - (1 + (c.customer_id * 37) % 180) * interval '1 day'
FROM (
  SELECT customer_id, min(order_date) AS first_order
  FROM source.orders
  GROUP BY customer_id
) f
WHERE f.customer_id = c.customer_id
  AND c.registered_at > f.first_order;


-- =============================================
-- 9. BRUD: zdublowane pozycje zamówień (ok. 1%)
-- Ten sam wiersz wstawiony drugi raz - typowy błąd przy eksporcie danych.
-- Robimy to na końcu, żeby duplikaty nie wpłynęły na koszt dostawy.
-- =============================================
INSERT INTO source.order_items
SELECT * FROM source.order_items
WHERE order_item_id % 100 = 37;


-- =============================================
-- 10. Podsumowanie (pgAdmin pokaże ten wynik na dole)
-- =============================================
SELECT 'categories'  AS tabela, count(*) AS wierszy FROM source.categories
UNION ALL SELECT 'products',    count(*) FROM source.products
UNION ALL SELECT 'customers',   count(*) FROM source.customers
UNION ALL SELECT 'addresses',   count(*) FROM source.addresses
UNION ALL SELECT 'orders',      count(*) FROM source.orders
UNION ALL SELECT 'order_items', count(*) FROM source.order_items;


/* =============================================
   ZAPYTANIA KONTROLNE
   Zaznacz myszką jedno zapytanie i naciśnij F5 - pgAdmin uruchomi
   tylko zaznaczony fragment.
   =============================================

-- a) Sezonowość: liczba zamówień i sprzedaż w każdym miesiącu
SELECT to_char(o.order_date, 'YYYY-MM') AS miesiac,
       count(DISTINCT o.order_id)        AS zamowien,
       round(sum(i.quantity * i.unit_price * (1 - i.discount_pct / 100))) AS sprzedaz_zl
FROM source.orders o
JOIN source.order_items i ON i.order_id = o.order_id
GROUP BY 1
ORDER BY 1;

-- b) Statusy zamówień (widać brudne warianty 'Delivered', 'DELIVERED ')
SELECT status, count(*) FROM source.orders GROUP BY status ORDER BY 2 DESC;

-- c) Klienci wg województwa (widać różne zapisy tego samego województwa)
SELECT a.voivodeship, count(*) AS adresow
FROM source.addresses a
GROUP BY 1
ORDER BY 1;

-- d) Formaty daty urodzenia
SELECT CASE WHEN birth_date IS NULL         THEN 'NULL'
            WHEN birth_date = ''            THEN 'pusty tekst'
            WHEN birth_date LIKE '____-__-__' THEN 'RRRR-MM-DD'
            WHEN birth_date LIKE '__.__.____' THEN 'DD.MM.RRRR'
            WHEN birth_date LIKE '__/__/____' THEN 'DD/MM/RRRR' END AS format,
       count(*)
FROM source.customers
GROUP BY 1
ORDER BY 2 DESC;

-- e) Zdublowane pozycje zamówień (ten sam order_item_id więcej niż raz)
SELECT order_item_id, count(*)
FROM source.order_items
GROUP BY order_item_id
HAVING count(*) > 1
ORDER BY order_item_id;

-- f) Podejrzane ilości i rabaty
SELECT * FROM source.order_items
WHERE quantity <= 0 OR discount_pct > 100 OR unit_price IS NULL;

-- g) Pozycje z produktem spoza katalogu
SELECT i.*
FROM source.order_items i
LEFT JOIN source.products p ON p.product_id = i.product_id
WHERE p.product_id IS NULL;

-- h) E-maile z wielkimi literami lub spacjami
SELECT customer_id, email
FROM source.customers
WHERE email <> lower(trim(email));

-- i) Marża produktów (koszt zawsze niższy od ceny, kilka bez kosztu)
SELECT category_id, count(*) AS produktow,
       round(avg(unit_price), 2) AS sr_cena,
       round(avg(1 - unit_cost / unit_price) * 100, 1) AS sr_marza_pct,
       count(*) FILTER (WHERE unit_cost IS NULL) AS bez_kosztu
FROM source.products
GROUP BY 1
ORDER BY 1;
*/
