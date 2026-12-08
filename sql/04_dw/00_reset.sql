-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 7.0: dw - usunięcie starych tabel (pełne przeładowanie)
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
--
-- Dlaczego osobny plik?
-- Tabela faktów ma klucze obce (FOREIGN KEY) do wymiarów. Dopóki fakt
-- istnieje, PostgreSQL nie pozwoli usunąć wymiaru, na który fakt wskazuje.
-- Dlatego kasujemy w odwrotnej kolejności: najpierw fakt, potem wymiary.
-- Potem pliki 01-05 budują wszystko od nowa.
-- =============================================

DROP TABLE IF EXISTS dw.fact_sales;      -- najpierw fakt (on wskazuje na wymiary)

DROP TABLE IF EXISTS dw.dim_date;
DROP TABLE IF EXISTS dw.dim_customer;
DROP TABLE IF EXISTS dw.dim_product;
DROP TABLE IF EXISTS dw.dim_location;

-- Podgląd: w schemacie dw nie powinno być żadnych tabel (0 wierszy)
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'dw';
