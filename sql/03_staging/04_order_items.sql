-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 6d: staging - pozycje zamówień
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 01_categories_products.sql (staging.products)
--
-- DQ: zdublowane wiersze, ilość 0 lub ujemna, produkt 999 spoza
--       katalogu, brak ceny (NULL), rabat 110%
--
-- Nowość: tabela staging.rejected_rows. Wierszy, których nie da się
-- naprawić, nie kasujemy po cichu - odkładamy je tam razem z powodem.
-- Dzięki temu zawsze się zgadza: raw = staging + odrzucone.
-- =============================================


-- =============================================
-- 1. Tabela na odrzucone wiersze
-- =============================================
DROP TABLE IF EXISTS staging.rejected_rows;

CREATE TABLE staging.rejected_rows (
  table_name  VARCHAR(50)  NOT NULL,   -- z której tabeli
  record_id   INT          NOT NULL,   -- id wiersza (tu: order_item_id)
  reason      VARCHAR(100) NOT NULL,   -- dlaczego odrzucony
  row_data    JSONB,                   -- cały oryginalny wiersz, do wglądu
  _loaded_at  TIMESTAMP    NOT NULL DEFAULT now()
);


-- =============================================
-- 2. Ocena każdego wiersza: czy jest dobry, a jeśli nie - dlaczego
-- TEMP TABLE = tabela tymczasowa. Istnieje tylko do zamknięcia połączenia
-- (zakładki zapytania w pgAdmin), potem znika sama. Liczymy powód raz
-- i używamy go w dwóch miejscach (pkt 3 i 4).
-- =============================================
DROP TABLE IF EXISTS pg_temp.items_checked;   -- pg_temp = schemat tabel tymczasowych

CREATE TEMP TABLE items_checked AS
WITH numbered AS (
  SELECT
    i.*,
    -- row_number() numeruje wiersze osobno w każdej grupie (PARTITION BY).
    -- Duplikat to ten sam order_item_id drugi raz -> dostaje numer 2.
    row_number() OVER (PARTITION BY i.order_item_id ORDER BY i.order_item_id) AS copy_no
  FROM raw.order_items i
)
SELECT
  n.*,
  -- CASE sprawdza warunki po kolei i bierze PIERWSZY spełniony.
  -- NULL = wiersz jest w porządku.
  CASE WHEN n.copy_no > 1                    THEN 'duplikat'
       WHEN n.quantity IS NULL
         OR n.quantity <= 0                  THEN 'ilość <= 0'
       WHEN p.product_id IS NULL             THEN 'produkt spoza katalogu'
       WHEN o.order_id   IS NULL             THEN 'zamówienie nie istnieje'
       END AS reject_reason,
  p.unit_price AS catalog_price               -- cena z katalogu, przyda się niżej
FROM numbered n
LEFT JOIN staging.products p ON p.product_id = n.product_id
LEFT JOIN raw.orders       o ON o.order_id   = n.order_id;


-- =============================================
-- 3. Złe wiersze -> rejected_rows
-- =============================================
INSERT INTO staging.rejected_rows (table_name, record_id, reason, row_data)
SELECT
  'order_items',
  order_item_id,
  reject_reason,
  -- to_jsonb(c) zamienia cały wiersz w jeden tekst JSON:
  -- {"order_id": 123, "quantity": -1, ...}
  -- a minus usuwa z niego nasze kolumny pomocnicze, zostaje oryginał z raw
  to_jsonb(c) - 'catalog_price' - 'copy_no' - 'reject_reason'
FROM items_checked c
WHERE reject_reason IS NOT NULL;


-- =============================================
-- 4. Dobre wiersze (po naprawie) -> staging.order_items
-- =============================================
DROP TABLE IF EXISTS staging.order_items;

CREATE TABLE staging.order_items (
  order_item_id       INT           PRIMARY KEY,
  order_id            INT           NOT NULL,
  product_id          INT           NOT NULL,
  quantity            INT           NOT NULL CHECK (quantity > 0),
  unit_price          NUMERIC(10,2) NOT NULL CHECK (unit_price > 0),
  discount_pct        NUMERIC(5,2)  NOT NULL CHECK (discount_pct BETWEEN 0 AND 100),
  is_price_estimated  BOOLEAN       NOT NULL,   -- TRUE = cena wzięta z katalogu
  is_discount_fixed   BOOLEAN       NOT NULL,   -- TRUE = błędny rabat wyzerowany
  _loaded_at          TIMESTAMP     NOT NULL DEFAULT now()
);
-- CHECK to "strażnik": jeśli jakiś błędny wiersz prześlizgnie się przez
-- nasze reguły, INSERT zakończy się błędem zamiast po cichu go zapisać.

INSERT INTO staging.order_items (order_item_id, order_id, product_id, quantity,
                                 unit_price, discount_pct,
                                 is_price_estimated, is_discount_fixed)
SELECT
  order_item_id,
  order_id,
  product_id,
  quantity,
  -- brak ceny -> bierzemy cenę z katalogu (przybliżenie, zaznaczone flagą)
  COALESCE(unit_price, catalog_price),
  -- rabat spoza zakresu 0-100% (lub NULL) to błąd systemu -> traktujemy jak brak rabatu
  CASE WHEN discount_pct BETWEEN 0 AND 100 THEN discount_pct ELSE 0 END,
  unit_price IS NULL,
  discount_pct IS NULL OR discount_pct NOT BETWEEN 0 AND 100
FROM items_checked
WHERE reject_reason IS NULL;


-- Szybki podgląd: ile wierszy odrzucono i z jakiego powodu
SELECT reason, count(*) AS wierszy
FROM staging.rejected_rows
GROUP BY reason
ORDER BY 2 DESC;
