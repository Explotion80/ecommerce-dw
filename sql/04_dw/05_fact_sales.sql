-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 7.5: dw - tabela faktów: sprzedaż
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 01-04 (wszystkie wymiary)
--
-- ZIARNO (grain) tabeli: jeden wiersz = jedna pozycja zamówienia,
-- czyli "ten produkt, w tej ilości, w tym zamówieniu".
-- Każdą liczbę w tej tabeli liczymy na poziomie pozycji.
--
-- Tabela faktów zawiera dwa rodzaje kolumn:
--   * klucze (…_key) - wskazują na wiersze w wymiarach,
--   * miary - liczby, które sumujemy w raportach (ilość, przychód, zysk).
-- =============================================

CREATE TABLE dw.fact_sales (
  order_item_id    INT           PRIMARY KEY,    -- jedna pozycja = jeden wiersz (ziarno)

  -- klucze obce (FOREIGN KEY): wartość MUSI istnieć w danym wymiarze
  date_key         INT           NOT NULL REFERENCES dw.dim_date (date_key),
  customer_key     INT           NOT NULL REFERENCES dw.dim_customer (customer_key),
  product_key      INT           NOT NULL REFERENCES dw.dim_product (product_key),
  location_key     INT           NOT NULL REFERENCES dw.dim_location (location_key),

  -- wymiar zdegenerowany: numer zamówienia bez własnej tabeli wymiaru
  order_id         INT           NOT NULL,
  -- cechy zamówienia trzymane od razu w fakcie (za mało, żeby robić z nich wymiar)
  order_status     VARCHAR(30)   NOT NULL,       -- delivered / shipped / cancelled / returned
  payment_method   VARCHAR(30)   NOT NULL,
  is_sale          BOOLEAN       NOT NULL,       -- TRUE = liczy się do sprzedaży (delivered, shipped)

  -- miary
  quantity         INT           NOT NULL,
  unit_price       NUMERIC(10,2) NOT NULL,       -- cena w chwili zakupu
  discount_pct     NUMERIC(5,2)  NOT NULL,
  gross_amount     NUMERIC(12,2) NOT NULL,       -- ilość x cena (przed rabatem)
  discount_amount  NUMERIC(12,2) NOT NULL,       -- ile klient zaoszczędził
  revenue          NUMERIC(12,2) NOT NULL,       -- przychód = brutto - rabat
  cost             NUMERIC(12,2) NOT NULL,       -- ilość x koszt zakupu
  profit           NUMERIC(12,2) NOT NULL,       -- zysk = przychód - koszt

  _loaded_at       TIMESTAMP     NOT NULL DEFAULT now()
);

INSERT INTO dw.fact_sales (order_item_id, date_key, customer_key, product_key, location_key,
                           order_id, order_status, payment_method, is_sale,
                           quantity, unit_price, discount_pct,
                           gross_amount, discount_amount, revenue, cost, profit)
WITH lines AS (
  -- Krok 1: pozycja + dane jej zamówienia + policzone kwoty
  SELECT
    i.order_item_id,
    i.order_id,
    o.order_date,
    o.customer_id,
    o.address_id,
    o.status,
    o.payment_method,
    i.product_id,
    i.quantity,
    i.unit_price,
    i.discount_pct,
    round(i.quantity * i.unit_price, 2)                              AS gross_amount,
    round(i.quantity * i.unit_price * (1 - i.discount_pct / 100), 2) AS revenue
  FROM staging.order_items i
  JOIN staging.orders      o ON o.order_id = i.order_id
)
SELECT
  l.order_item_id,
  -- Krok 2: zamiana kluczy naturalnych (id ze sklepu) na klucze zastępcze.
  -- LEFT JOIN + COALESCE(..., -1): gdy wymiar nie zna wartości,
  -- wiersz trafia do członka "nieznany" zamiast zniknąć.
  to_char(l.order_date, 'YYYYMMDD')::int,      -- klucz daty liczymy wprost z daty
  COALESCE(dc.customer_key, -1),
  COALESCE(dp.product_key,  -1),
  COALESCE(dl.location_key, -1),

  l.order_id,
  l.status,
  l.payment_method,
  l.status IN ('delivered', 'shipped'),

  l.quantity,
  l.unit_price,
  l.discount_pct,
  l.gross_amount,
  l.gross_amount - l.revenue,
  l.revenue,
  round(l.quantity * COALESCE(dp.unit_cost, 0), 2),
  l.revenue - round(l.quantity * COALESCE(dp.unit_cost, 0), 2)
FROM lines l
LEFT JOIN dw.dim_customer dc ON dc.customer_id = l.customer_id
LEFT JOIN dw.dim_product  dp ON dp.product_id  = l.product_id
LEFT JOIN dw.dim_location dl ON dl.address_id  = l.address_id;


-- Indeksy na kluczach obcych.
-- Indeks to "spis treści" kolumny: baza szybciej znajduje wiersze
-- dla danego klienta czy dnia, zamiast czytać całą tabelę.
-- Klucz główny ma indeks automatycznie, klucze obce nie.
CREATE INDEX ix_fact_sales_date     ON dw.fact_sales (date_key);
CREATE INDEX ix_fact_sales_customer ON dw.fact_sales (customer_key);
CREATE INDEX ix_fact_sales_product  ON dw.fact_sales (product_key);
CREATE INDEX ix_fact_sales_location ON dw.fact_sales (location_key);
CREATE INDEX ix_fact_sales_order    ON dw.fact_sales (order_id);


-- Szybki podgląd: sprzedaż w podziale na status zamówienia
SELECT order_status,
       is_sale,
       count(*)               AS pozycji,
       count(DISTINCT order_id) AS zamowien,
       sum(quantity)          AS sztuk,
       sum(revenue)           AS przychod,
       sum(profit)            AS zysk
FROM dw.fact_sales
GROUP BY order_status, is_sale
ORDER BY przychod DESC;
