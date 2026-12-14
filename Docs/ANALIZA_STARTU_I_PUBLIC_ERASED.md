# Analiza startu i konfliktu obecności — 14 grudnia 2026

Zgłoszenie obejmuje trzy kolejne warianty ekranu ładowania oraz komunikat „Stan zmienił się”. Są to dwa osobne błędy. Wcześniejsze testy poszczególnych widoków nie sprawdzały rzeczywistej kompozycji głównego ekranu; nie wystarczały do potwierdzenia poprawnego startu.

## Start aplikacji

Ekran marki znajdował się w korzeniu stosu nawigacji, w przejściu do okolicy i nad mapą. Nawigacja dodawała tytuł, bezpieczne obszary i animację przesunięcia; mapa udostępniała własny pasek narzędzi, zanim zakończyła przygotowanie. Stąd czarne pasy, powtórzenie i widoczne krawędzie mapy na zrzutach właściciela.

Teraz zwykła aplikacja ma jedną warstwę startową ponad nawigacją. Gotowa mapa jest jej korzeniem, bez nawigacyjnego przejścia z formularza konta. Mapa powstaje po przygotowaniu sesji, prywatnego profilu, zapamiętanej zgody i połączenia społecznościowego. Potwierdzenie zasad jest pokazywane wyłącznie przy rzeczywistym braku zgody właściwego konta. Błędy mają osobny ekran i jawne ponowienie; nie udają gotowej mapy.

Pierwszy przebieg testów całego korzenia wykrył dodatkowo wyścig aktywacji: scena mogła stać się aktywna przed zakończeniem asynchronicznego tworzenia runtime, a kod po await sprawdzał wcześniejszą wartość sceny. Aktywacja obserwuje teraz łącznie aktualną scenę i dostępność runtime. Zastępowana praca startowa czeka na zakończenie poprzedniego dostawcy i odrzuca jego spóźnione wyniki.

Sześć testów rzeczywistego korzenia z syntetycznymi dostawcami przeszło bez błędów: odtworzony profil, pierwsza zgoda, błąd profilu i ponowienie, błąd bootstrapu i ponowienie, konflikt pierwszego ukrycia oraz tło podczas przygotowania. Sprawdzają pełne wymiary ekranu, brak paska nawigacji/mapy/ustawień podczas ładowania i pojedyncze wejście na mapę. Testy nie używają kont iCloud ani backendu.

## Rzeczywista odpowiedź serwera

Nowa diagnostyka Debug wypisuje tylko zamknięty kod błędu, stałą ścieżkę operacji i status HTTP. Nie wypisuje tokenów, GPS, nazw profilu ani treści wiadomości. Na istniejącym iPhonie podczas zwykłego startu potwierdzono:

```text
operation=/v1/community/stop status=409 code=PUBLIC_ERASED
```

Interfejs wcześniej łączył ten kod z PUBLIC_CONFLICT, PUBLIC_PENDING i COMMUNITY_STALE w jeden komunikat. Nie oznaczał on automatycznie zmiany konta Apple.

Odtworzony błąd backendu: po potwierdzonym sprzątaniu obecności nowe żądanie zastępowało trwały zamiar lokalny. Jeżeli po tej rezerwacji zapis CloudKit nie doszedł do skutku, pozostał stary znacznik retencji z poprzednim kluczem. Następne wejście odrzucało go jako PUBLIC_ERASED, a sprzątanie tła jako PUBLIC_SCOPE. Sam upływ czasu nie naprawiał rozbieżności.

Odczyt samych metadanych serwera potwierdził jeden rekord obecności w stanie pending/fencing z równymi zachowanymi tagami oczekiwanym i ostatnio zapisanym. Mechanizm tła pracował: 46 prób retencji z limitu180, więc wyczerpanie planu Free nie było przyczyną. Nie odczytywano treści, sekretów ani dokładnej lokalizacji.

Naprawa dopuszcza uzgodnienie poprzedniej wersji tylko dla aktywnego właściciela, aktualnego zamiaru presence/pending, identycznych trwałych i zdalnych tagów oraz dokładnie sprawdzonego znacznika retencji bez treści. Zachowuje CAS, checkpoint i ponowną kontrolę tożsamości. Znacznik usunięcia konta, obcy właściciel, dodatkowa treść albo niezgodny tag nadal blokują operację. Sprzątanie tła może zastąpić wyłącznie taki potwierdzony znacznik nowym znacznikiem bez treści.

Stan wdrożenia i końcowy wynik telefonu zostaną zapisane w dzienniku i pliku dowodowym tego etapu; sam test lokalny nie jest potwierdzeniem naprawienia konta na serwerze.
