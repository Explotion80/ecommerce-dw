-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 6e: staging - zamówienia
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 03_addresses.sql i 04_order_items.sql
-- (koszt dostawy zależy od wartości koszyka, a ten liczymy
--  z już wyczyszczonych pozycji - dlatego zamówienia są na końcu)
--
-- DQ: status 'Delivered' / 'DELIVERED ', płatność 'BLIK' / NULL,
--       brak adresu dostawy (NULL), brak kosztu dostawy (NULL)
-- =============================================

DROP TABLE IF EXISTS staging.orders;

CREATE TABLE staging.orders (
  order_id               INT           PRIMARY KEY,
  customer_id            INT           NOT NULL,
  address_id             INT           NOT NULL,
  order_date             TIMESTAMP     NOT NULL,
  status                 VARCHAR(30)   NOT NULL,   -- delivered / shipped / cancelled / returned
  payment_method         VARCHAR(30)   NOT NULL,
  shipping_cost          NUMERIC(10,2) NOT NULL,
  is_address_estimated   BOOLEAN       NOT NULL,   -- TRUE = wzięty adres główny klienta
  is_shipping_estimated  BOOLEAN       NOT NULL,   -- TRUE = koszt dostawy wyliczony przez nas
  _loaded_at             TIMESTAMP     NOT NULL DEFAULT now()
);

INSERT INTO staging.orders (order_id, customer_id, address_id, order_date, status,
                            payment_method, shipping_cost,
                            is_address_estimated, is_shipping_estimated)
WITH main_address AS (
  -- adres główny klienta = jego pierwszy adres (najniższy address_id)
  SELECT customer_id, min(address_id) AS address_id
  FROM staging.addresses
  GROUP BY customer_id
),
basket AS (
  -- wartość koszyka każdego zamówienia (po rabatach)
  SELECT order_id,
         sum(quantity * unit_price * (1 - discount_pct / 100)) AS basket_value
  FROM staging.order_items
  GROUP BY order_id
),
avg_paid_shipping AS (
  -- średni PŁATNY koszt dostawy (pomijamy darmowe i brakujące)
  SELECT round(avg(shipping_cost), 2) AS value
  FROM raw.orders
  WHERE shipping_cost > 0
)
SELECT
  o.order_id,
  o.customer_id,
  COALESCE(o.address_id, ma.address_id),
  o.order_date,
  lower(trim(o.status)),                                  -- 'DELIVERED ' -> 'delivered'
  COALESCE(lower(trim(o.payment_method)), 'nieznana'),    -- 'BLIK' -> 'blik'
  -- brak kosztu dostawy: stosujemy regułę sklepu
  -- (koszyk od 300 zł = darmowa dostawa, poniżej = średnia płatna stawka)
  CASE WHEN o.shipping_cost IS NOT NULL       THEN o.shipping_cost
       WHEN COALESCE(b.basket_value, 0) >= 300 THEN 0
       ELSE (SELECT value FROM avg_paid_shipping) END,
  o.address_id    IS NULL,
  o.shipping_cost IS NULL
FROM raw.orders o
LEFT JOIN main_address ma ON ma.customer_id = o.customer_id
LEFT JOIN basket       b  ON b.order_id     = o.order_id;


-- Szybki podgląd: statusy i metody płatności po czyszczeniu
SELECT 'status' AS kolumna, status AS wartosc, count(*) AS zamowien
FROM staging.orders GROUP BY status
UNION ALL
SELECT 'payment_method', payment_method, count(*)
FROM staging.orders GROUP BY payment_method
ORDER BY 1, 3 DESC;
