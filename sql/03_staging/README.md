# Krok 6: warstwa staging (czyszczenie danych)

W plikach SQL problemy jakości danych są oznaczone w komentarzach `DQ:` (data quality).

Staging bierze surową kopię z `raw` i zamienia ją w dane, którym można ufać:
poprawne typy, jeden zapis tej samej wartości, brak duplikatów, klucze główne.
Wszystko w SQL, pełne przeładowanie (DROP + CREATE + INSERT), więc każdy plik
można uruchamiać wiele razy.

## Kolejność uruchamiania

| Plik | Co robi | Oczekiwany wynik na dole |
|---|---|---|
| `01_categories_products.sql` | kategorie i produkty | lista marek, bez par ADIDAS / Adidas, 5× „Nieznana” |
| `02_customers.sql` | klienci | płeć tylko K / M, 37 odgadniętych z imienia |
| `03_addresses.sql` | adresy dostawy | dokładnie 16 województw |
| `04_order_items.sql` | pozycje zamówień + tabela odrzuconych | 340 duplikatów, 137 złych ilości, 4 produkty spoza katalogu |
| `05_orders.sql` | zamówienia | 4 statusy, płatności małymi literami |
| `06_control.sql` | kontrola (3 zapytania, każde uruchom osobno) | A: wszędzie TRUE, C: same zera |

Kolejność ma znaczenie: `04` sprawdza produkty w `staging.products` (plik 01),
a `05` liczy wartość koszyka z `staging.order_items` (plik 04) i bierze adres
główny klienta ze `staging.addresses` (plik 03).

## Trzy rodzaje decyzji

Przy każdym problemie jakości danych trzeba zdecydować, co z nim zrobić:

1. **Naprawić**, gdy wiemy, jak powinno być: wielkość liter, spacje, format
   telefonu, kod pocztowy bez myślnika, data w innym formacie, `PL` → `Polska`.
2. **Uzupełnić i oznaczyć flagą**, gdy wartości brakuje, ale da się ją rozsądnie
   oszacować. Kolumny `is_..._estimated` mówią, które wartości są nasze, a nie
   ze źródła:
   - brak kosztu produktu → cena × średni stosunek koszt/cena w kategorii,
   - brak ceny w pozycji → cena z katalogu,
   - brak płci → odgadnięta z imienia (kończy się na „a” = K, inaczej M),
   - brak adresu dostawy → pierwszy adres klienta,
   - brak kosztu dostawy → reguła sklepu (od 300 zł za darmo, poniżej średnia stawka),
   - rabat 110% → 0 (`is_discount_fixed`).
3. **Odrzucić**, gdy wiersz jest bezużyteczny: duplikat, ilość 0 lub ujemna,
   produkt 999, którego nie ma w katalogu. Takie wiersze nie znikają, tylko
   trafiają do `staging.rejected_rows` z powodem i kopią całego wiersza.
   Dlatego zawsze: **raw = staging + odrzucone**.

Braków, których nie da się zgadnąć (e-mail, telefon, data urodzenia), nie
wymyślamy: zostaje NULL. Dla tekstów opisowych zamiast NULL wpisujemy etykietę
(`Nieznana` marka, płatność `nieznana`), żeby w Power BI nie było
pustych kafelków.

## Nowe konstrukcje SQL

**`CREATE TABLE` z typami zamiast `CREATE TABLE AS`.** W raw kopiowaliśmy
wszystko jak leci. W staging sami ustalamy reguły tabeli:
- `PRIMARY KEY` – wartość musi być unikalna i niepusta (to on pilnuje, że nie ma duplikatów),
- `NOT NULL` – kolumna nie może być pusta,
- `DEFAULT now()` – jeśli nie podamy wartości, baza wpisze ją sama,
- `CHECK (quantity > 0)` – baza odrzuci wiersz, który łamie warunek.

Potem `INSERT INTO tabela (kolumny) SELECT ...` wstawia wynik zapytania.
Jeśli jakaś reguła czyszcząca przepuści błędną wartość, INSERT skończy się błędem.
To dobrze: wolimy głośny błąd niż ciche złe dane.

**`WITH nazwa AS (SELECT ...)`** (CTE) – nazwane zapytanie pomocnicze. Działa
jak tymczasowa tabelka, z której korzysta zapytanie główne. Pozwala czyścić
etapami: najpierw kolumny, potem słowniki, na końcu złączenie.

**Funkcje tekstowe**
- `trim(x)` – usuwa spacje z początku i końca,
- `lower(x)` / `upper(x)` – małe / wielkie litery,
- `initcap(x)` – każde słowo od wielkiej litery (`bielsko-biała` → `Bielsko-Biała`),
- `left(x, 2)`, `right(x, 3)`, `substr(x, 3)` – wycinanie fragmentu tekstu,
- `replace(x, 'woj.', '')` – zamiana fragmentu na inny,
- `regexp_replace(x, '[^0-9]', '', 'g')` – usuwa wszystko, co nie jest cyfrą.

**Obsługa NULL**
- `COALESCE(a, b, c)` – pierwsza wartość, która nie jest NULL,
- `NULLIF(a, '')` – zamienia pusty tekst na NULL,
- `a IS DISTINCT FROM b` – „różne”, ale poprawnie traktuje NULL
  (zwykłe `NULL <> 'x'` daje NULL, a nie TRUE).

**`CASE WHEN ... THEN ... ELSE ... END`** – „jeżeli… to…”. Warunki są
sprawdzane po kolei, wygrywa pierwszy spełniony.

**`LIKE '____-__-__'`** – dopasowanie do wzorca; `_` to dokładnie jeden znak.
Rozpoznajemy tak format daty, a `to_date(tekst, 'DD.MM.YYYY')` zamienia tekst
na prawdziwą datę.

**`LEFT JOIN`** – dołącza dane z drugiej tabeli, ale zachowuje wszystkie
wiersze z pierwszej. Gdy nie ma dopasowania, kolumny z drugiej tabeli są NULL.
Tak wykrywamy produkt 999: po `LEFT JOIN staging.products` jego `p.product_id` jest NULL.

**Słowniki zbudowane z danych**
- `DISTINCT ON (lower(brand)) ... ORDER BY lower(brand), cnt DESC` – zostawia
  jeden wiersz na każdą markę, ten najczęstszy. Tak wybieramy poprawny zapis
  (`Adidas` wygrywa z `ADIDAS` 8:1).
- `mode() WITHIN GROUP (ORDER BY voivodeship)` – najczęstsza wartość w grupie.
  Tak budujemy słownik miasto → województwo i uzupełniamy brakujące województwa.

**`row_number() OVER (PARTITION BY order_item_id)`** – numeruje wiersze osobno
w każdej grupie o tym samym `order_item_id`. Oryginał dostaje 1, duplikat 2.

**`CREATE TEMP TABLE`** – tabela tymczasowa, znika po zamknięciu połączenia.
Liczymy w niej powód odrzucenia raz i używamy go dwa razy: złe wiersze idą
do `rejected_rows`, dobre do `staging.order_items`.

**`to_jsonb(wiersz)`** – zamienia cały wiersz w jeden tekst JSON, np.
`{"order_id": 24, "quantity": 0, ...}`. Dzięki temu jedna tabela odrzuconych
pomieści wiersze z dowolnej tabeli.

## Wyniki na danych z generatora (setseed 0.42)

- order_items: 34 319 w raw → 33 838 w staging + 481 odrzuconych,
- pozostałe tabele: tyle samo wierszy co w raw,
- 34 zamówienia nie mają już żadnej pozycji (wszystkie były złe). Zostają w
  `staging.orders`, ale nie pojawią się w sprzedaży.
