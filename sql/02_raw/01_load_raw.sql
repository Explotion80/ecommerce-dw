-- Krok 5: ładowanie source -> raw (pełne przeładowanie)
DROP TABLE IF EXISTS raw.categories, raw.products, raw.customers,
                     raw.addresses, raw.orders, raw.order_items;

CREATE TABLE raw.categories  AS SELECT *, now() AS _loaded_at, 'source.categories'  AS _source FROM source.categories;
CREATE TABLE raw.products    AS SELECT *, now() AS _loaded_at, 'source.products'    AS _source FROM source.products;
CREATE TABLE raw.customers   AS SELECT *, now() AS _loaded_at, 'source.customers'   AS _source FROM source.customers;
CREATE TABLE raw.addresses   AS SELECT *, now() AS _loaded_at, 'source.addresses'   AS _source FROM source.addresses;
CREATE TABLE raw.orders      AS SELECT *, now() AS _loaded_at, 'source.orders'      AS _source FROM source.orders;
CREATE TABLE raw.order_items AS SELECT *, now() AS _loaded_at, 'source.order_items' AS _source FROM source.order_items;

-- Kontrola: liczba wierszy source vs raw musi być równa
SELECT 'order_items' AS tabela,
       (SELECT count(*) FROM source.order_items) AS source,
       (SELECT count(*) FROM raw.order_items)    AS raw
UNION ALL
SELECT 'orders', (SELECT count(*) FROM source.orders), (SELECT count(*) FROM raw.orders)
UNION ALL
SELECT 'customers', (SELECT count(*) FROM source.customers), (SELECT count(*) FROM raw.customers);