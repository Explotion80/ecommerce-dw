CREATE TABLE IF NOT EXISTS source.categories (
  category_id    INT PRIMARY KEY,
  category_name  VARCHAR(100),
  parent_category VARCHAR(100)          -- np. Elektronika > Telefony
);

CREATE TABLE IF NOT EXISTS source.products (
  product_id    INT PRIMARY KEY,
  product_name  VARCHAR(200),
  category_id   INT,
  brand         VARCHAR(100),
  unit_price    NUMERIC(10,2),          -- cena sprzedaży
  unit_cost     NUMERIC(10,2),          -- koszt zakupu (do zysku)
  created_at    TIMESTAMP
);

CREATE TABLE IF NOT EXISTS source.customers (
  customer_id   INT PRIMARY KEY,
  first_name    VARCHAR(100),
  last_name     VARCHAR(100),
  email         VARCHAR(200),
  phone         VARCHAR(30),
  gender        VARCHAR(10),
  birth_date    VARCHAR(20),            -- celowo tekst: różne formaty dat
  registered_at TIMESTAMP
);

CREATE TABLE IF NOT EXISTS source.addresses (
  address_id    INT PRIMARY KEY,
  customer_id   INT,
  street        VARCHAR(200),
  city          VARCHAR(100),
  postal_code   VARCHAR(10),
  voivodeship   VARCHAR(50),            -- województwo
  country       VARCHAR(50)
);

CREATE TABLE IF NOT EXISTS source.orders (
  order_id      INT PRIMARY KEY,
  customer_id   INT,
  address_id    INT,                    -- adres dostawy
  order_date    TIMESTAMP,
  status        VARCHAR(30),            -- delivered / cancelled / returned
  payment_method VARCHAR(30),
  shipping_cost NUMERIC(10,2)
);

CREATE TABLE IF NOT EXISTS source.order_items (
  order_item_id INT,                    -- celowo bez PK: będą duplikaty
  order_id      INT,
  product_id    INT,
  quantity      INT,
  unit_price    NUMERIC(10,2),          -- cena w chwili zakupu
  discount_pct  NUMERIC(5,2)            -- rabat w %
);