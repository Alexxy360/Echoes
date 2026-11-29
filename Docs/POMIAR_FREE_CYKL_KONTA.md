# Rzeczywisty pomiar Free i koszt metadanych SQL

29 listopada 2026, odczyt panelu około01:54–01:57UTC (02:54–02:57 w Polsce), baza94cac01. To pomiar istniejącej próby jednego konta, nie test obciążenia ani odbiór pojemności aplikacji społecznościowej. [Dowody](evidence/lifecycle-free-metrics-and-sql-metadata.json).

## Co pokazał hosting

Panel dotyczył `echoes-lifecycle-development`, aktywnej wersji8415d82c i namespace `bd06dae982424319823d1a2cad3f56b2`. Okno „Last24hours” obejmowało około7godzin działania tej usługi. Worker odczytano z filtrem aktywnych wersji; namespace z filtrem wszystkich wersji i jedną aktywną wersją.

| Warstwa i miara | Wartość wyświetlona |
| --- | --- |
| Worker: wywołania / błędy platformy | 4 / 0 |
| Worker: CPU P50 / P99 | 1,43 / 3,88ms |
| Durable Object: wywołania | 426 |
| W tym alarm / RPC / HTTP | 418 / 5 / 3 |
| Durable Object: CPU P50 / P99 | 6,29 / 10,6ms |
| Durable Object: czas rozliczeniowy | 4,15GB-s |
| Durable Object: wiersze odczytane / zapisane | około581tys. / 607 |
| SQLite: zajęte miejsce | 344,06kB |

Odczytano też dokładny ID jedynej instancji nazwanej `echoes-auth-authority-development-v1`; jest zapisany w dowodzie. Wcześniejszy raport prawidłowo opisywał brak ID w użytym wtedy DataStudio; to późniejsza obserwacja panelu, bez zmiany instancji lub danych.

Zero błędów platformy nie oznacza zera odmów aplikacji: wcześniejszy challenge503/PUBLIC_REGISTRY_UNVERIFIED pozostaje faktem. Zaokrąglone wartości panelu i percentyle małej próby nie dowodzą wydajności przy wielu kontach. Alarmy są wspólne dla instancji; tych wartości nie należy mnożyć przez liczbę użytkowników. Liczników innych przedziałów i agregatów „Subrequests” nie utożsamiamy z liczbą wywołań Apple w zatwierdzonym inwentarzu.

Limit CPU wejściowego Workera różni się od limitu Durable Object. Dzienny Free obejmuje5mln odczytanych i100tys. zapisanych wierszy; także alarmy i `setAlarm()` zużywają odpowiednie limity. Przekroczenie Free powoduje odmowy operacji. To nie pomiar maksymalnej liczby użytkowników. [Źródło Cloudflare](https://developers.cloudflare.com/durable-objects/platform/pricing/).

![Wykres CPU przed poprawką](evidence/lifecycle-worker-cpu-metrics.jpg)

Zrzut wykonany później ma filtr wszystkich wersji; pokazuje te same wartości CPU, nie stanowi osobnego pomiaru poprawki. Pierwsze pliki zrzutów obejmowały ekran ładowania i zostały zastąpione obejrzanym pełnym wykresem.

## Potwierdzona przyczyna i poprawka lokalna

W izolowanym workerd/SQLite, z siecią zewnętrzną zablokowaną i syntetycznym stanem, pojedynczy alarm wykonał42instrukcje SQL i1055odczytów wierszy. Aż1014odczytów pochodziło z powtarzanych kontroli istnienia tabel przez `sqlite_master`. Ten koszt występuje także przy braku treści społecznościowych.

Osiem miejsc w siedmiu modułach używa teraz wspólnego odczytu `PRAGMA main.table_list`. Wynik jest sprawdzany za każdym razem, bez cache; widoki i tabele tymczasowe nie zastępują tabel głównej bazy. Brak/nieprawidłowe metadata powodują odmowę, zamiast cichego pominięcia sprzątania. Częściowo obecny schemat zgłoszeń nadal jest błędem. [Semantyka SQLite](https://www.sqlite.org/pragma.html#pragma_table_list), [liczniki SQL Cloudflare](https://developers.cloudflare.com/durable-objects/api/sqlite-storage-api/).

Ten sam lokalny alarm po zmianie: **41odczytów zamiast1055 (−96,11%)**, nadal42instrukcje. Pozostałe29instrukcji wraz z licznikami oraz wszystkie mutacje są identyczne. Nie zmieniono częstotliwości alarmu,24h Apple, sesji, TTL, retencji, autoryzacji ani aktywnego wdrożenia.

Dodano3testy: rzeczywiste zmiany/rollback schematu, odmowa nieprawidłowych metadanych oraz rozliczanie SQL w workerd (idle alarm poniżej100odczytów, metadata0read/0write, zachowany następny alarm). Pełne **1032/1032** przeszło na Node22.23.5 i24.22.3,0skip. Nieaktywny pakiet lifecycle zbudowany, bez wdrożenia. Pierwszy lokalny meter wymagał poprawienia własnego brakującego handlera alarmu; nie był to błąd produktu.

Poprawka nie została jeszcze zmierzona w hostingu. Aktywna próba nadal używa Runtime14129b1; nie aktualizujemy go w trakcie rzeczywistej doby. Wniosek o oszczędności dotyczy konkretnego lokalnego alarmu, a nie wszystkich zapytań, zimnego startu lub przyszłego obciążenia. Dalej wymagane są zdalny pomiar poprawki, pozostałe funkcje Runtime, retencja i A/B.
