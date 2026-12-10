# Miary DAX: model ecommerce_dw (krok 9.3)

Wszystkie miary są w osobnej tabeli `_Miary`. Kwoty w `fact_sales` liczymy w SQL,
a w Power BI tylko je sumujemy.

**Zasada sprzedaży:** fakt zawiera wszystkie pozycje, także anulowane i zwrócone.
Miary sprzedażowe liczą tylko wiersze z `is_sale = TRUE` (statusy delivered i shipped),
dokładnie jak kontrola w SQL.

Wynik kontrolny (bez filtrów): Przychód **62 743 130,83 zł**, Zysk **23 757 032,38 zł**,
Marża % **37,86%**.

## Podstawowe

```dax
Przychód =
CALCULATE (
    SUM ( fact_sales[revenue] ),
    fact_sales[is_sale] = TRUE ()
)
```

```dax
Koszt =
CALCULATE (
    SUM ( fact_sales[cost] ),
    fact_sales[is_sale] = TRUE ()
)
```

```dax
Zysk = [Przychód] - [Koszt]
```

```dax
Marża % = DIVIDE ( [Zysk], [Przychód] )
```

```dax
Liczba zamówień =
CALCULATE (
    DISTINCTCOUNT ( fact_sales[order_id] ),
    fact_sales[is_sale] = TRUE ()
)
```

```dax
Sprzedane sztuki =
CALCULATE (
    SUM ( fact_sales[quantity] ),
    fact_sales[is_sale] = TRUE ()
)
```

```dax
Średnia wartość zamówienia = DIVIDE ( [Przychód], [Liczba zamówień] )
```

```dax
Rabaty =
CALCULATE (
    SUM ( fact_sales[discount_amount] ),
    fact_sales[is_sale] = TRUE ()
)
```

```dax
Liczba klientów =
CALCULATE (
    DISTINCTCOUNT ( fact_sales[customer_key] ),
    fact_sales[is_sale] = TRUE ()
)
```

## Klienci (strona Customer, krok 10.2)

```dax
Przychód na klienta = DIVIDE ( [Przychód], [Liczba klientów] )
```

```dax
Zamówienia na klienta = DIVIDE ( [Liczba zamówień], [Liczba klientów] )
```

`ALLSELECTED` = „wszyscy klienci wybrani fragmentatorami”. Dzięki temu udział
liczy się względem bieżącego wyboru (np. tylko kobiety), a nie całej bazy.

```dax
Udział w przychodzie % =
DIVIDE ( [Przychód], CALCULATE ( [Przychód], ALLSELECTED ( dim_customer ) ) )
```

```dax
Udział klientów % =
DIVIDE ( [Liczba klientów], CALCULATE ( [Liczba klientów], ALLSELECTED ( dim_customer ) ) )
```

## Jakość danych (strona Data Quality, krok 10.5)

Tabele `dq_latest` (= widok `quality.v_dq_latest`, ostatnie uruchomienie testów)
i `dq_history` (= `quality.dq_results`, wszystkie uruchomienia). Nie mają relacji
z gwiazdą, bo opisują dane, a nie sprzedaż.

```dax
Testy = COUNTROWS ( dq_latest )
```

```dax
Testy PASS = CALCULATE ( [Testy], dq_latest[status] = "PASS" ) + 0
```

```dax
Testy WARN = CALCULATE ( [Testy], dq_latest[status] = "WARN" ) + 0
```

```dax
Testy FAIL = CALCULATE ( [Testy], dq_latest[status] = "FAIL" ) + 0
```

`+ 0` zamienia pustą wartość na zero: gdy nie ma żadnego FAIL, karta pokaże „0”,
a nie „(Puste)”.

```dax
Testy PASS % = DIVIDE ( [Testy PASS], [Testy] )
```

```dax
Data testów = MAX ( dq_latest[tested_at] )
```

```dax
Testy (historia) = COUNTROWS ( dq_history )
```

## Porównanie rok do roku

Działa dzięki oznaczeniu `dim_date` jako tabeli dat. Dane mamy za 2024 i 2025,
więc porównanie ma sens dla 2025.

```dax
Przychód rok wcześniej =
CALCULATE ( [Przychód], SAMEPERIODLASTYEAR ( dim_date[full_date] ) )
```

```dax
Przychód r/r % =
IF (
    HASONEVALUE ( dim_date[year] ),
    DIVIDE ( [Przychód] - [Przychód rok wcześniej], [Przychód rok wcześniej] )
)
```

`HASONEVALUE` sprawdza, czy w kontekście jest dokładnie jeden rok. W wierszu „Suma”
macierzy są oba lata naraz i porównanie nie ma sensu (wychodziło 120,1%), więc miara
zwraca wtedy pusto. Dla roku i dla miesięcy w roku działa normalnie.

## Zwroty i anulacje

Liczone na wszystkich zamówieniach (bez filtra `is_sale`), bo pytamy,
jaka część wszystkich zamówień skończyła się zwrotem lub anulacją.

```dax
Wskaźnik zwrotów % =
DIVIDE (
    CALCULATE ( DISTINCTCOUNT ( fact_sales[order_id] ), fact_sales[order_status] = "returned" ),
    DISTINCTCOUNT ( fact_sales[order_id] )
)
```

```dax
Wskaźnik anulacji % =
DIVIDE (
    CALCULATE ( DISTINCTCOUNT ( fact_sales[order_id] ), fact_sales[order_status] = "cancelled" ),
    DISTINCTCOUNT ( fact_sales[order_id] )
)
```

## Formatowanie

| Miara | Format |
|---|---|
| Przychód, Koszt, Zysk, Rabaty, Średnia wartość zamówienia, Przychód rok wcześniej, Przychód na klienta | Waluta (zł), 2 miejsca po przecinku |
| Marża %, Przychód r/r %, Wskaźnik zwrotów %, Wskaźnik anulacji %, Udział w przychodzie %, Udział klientów % | Procent, 1 miejsce |
| Liczba zamówień, Sprzedane sztuki, Liczba klientów | Liczba całkowita, separator tysięcy |
| Zamówienia na klienta | Liczba dziesiętna, 1 miejsce |
