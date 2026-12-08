-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.2a: quality - rozpoczęcie nowego uruchomienia testów
-- Uruchamiać w bazie: ecommerce_dw (Query Tool, całość: F5)
-- Wymaga: 01_create_dq_tables.sql
--
-- Uruchamiasz ZAWSZE PRZED plikami z testami (03, 04, ...).
-- Dodaje jeden wiersz do quality.dq_runs i w ten sposób tworzy nowy
-- numer run_id. Każdy plik z testami zapisuje wyniki pod NAJNOWSZYM
-- run_id, więc wszystkie testy z jednego przebiegu są razem.
--
-- Gdy chcesz zostawić notatkę, wpisz ją zamiast NULL, np.
--   VALUES ('po zmianie czyszczenia telefonów')
-- =============================================

INSERT INTO quality.dq_runs (note)
VALUES (NULL)
RETURNING run_id, started_at;   -- RETURNING pokazuje, jaki numer dostał nowy przebieg
