-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.6: quality - eksport wyników dla agenta AI (raport jakości danych)
-- Uruchamiać w bazie: ecommerce_dw (Query Tool, całość: F5)
-- Wymaga: co najmniej jednego przebiegu testów (run_quality.sql)
--
-- Zwraca wyniki OSTATNIEGO przebiegu, a obok wynik tego samego testu
-- z POPRZEDNIEGO przebiegu. Dzięki temu agent widzi trend: co się
-- poprawiło, co pogorszyło, co jest nowe.
--
-- Jak wyeksportować do CSV w pgAdmin:
--   po F5, w panelu Data Output kliknij ikonę "Save results to file"
--   (strzałka w dół) -> zapisze się plik .csv. Ten plik wrzucasz do czatu
--   ze skillem "data-quality-report".
-- =============================================

WITH runs AS (
    -- tylko przebiegi, które mają jakiekolwiek wyniki
    -- (pusty przebieg, np. przerwany błędem, pomijamy)
    SELECT DISTINCT run_id FROM quality.dq_results
),
latest AS (
    SELECT max(run_id) AS run_id FROM runs
),
previous AS (
    SELECT max(run_id) AS run_id FROM runs WHERE run_id < (SELECT run_id FROM latest)
)
SELECT
    cur.run_id,
    to_char(r.started_at, 'YYYY-MM-DD HH24:MI')        AS started_at,
    cur.layer,
    cur.table_name,
    cur.test_category,
    cur.test_name,
    cur.failed_rows,
    cur.status,
    prev.failed_rows                                    AS prev_failed_rows,
    prev.status                                         AS prev_status,
    CASE
        WHEN prev.result_id IS NULL                 THEN 'nowy test'
        WHEN cur.failed_rows > prev.failed_rows     THEN 'gorzej'
        WHEN cur.failed_rows < prev.failed_rows     THEN 'lepiej'
        ELSE 'bez zmian'
    END                                                 AS trend,
    cur.description
FROM quality.dq_results cur
JOIN quality.dq_runs    r    ON r.run_id = cur.run_id
LEFT JOIN quality.dq_results prev
       ON prev.run_id     = (SELECT run_id FROM previous)
      AND prev.layer      = cur.layer
      AND prev.table_name = cur.table_name
      AND prev.test_name  = cur.test_name
WHERE cur.run_id = (SELECT run_id FROM latest)
ORDER BY CASE cur.status WHEN 'FAIL' THEN 1 WHEN 'WARN' THEN 2 ELSE 3 END,
         cur.layer, cur.table_name, cur.test_name;
