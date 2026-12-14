# Przyszłe agregaty H3 — zakres architektury

**Uzupełnienie SP-00, 14 grudnia 2026:** techniczna możliwość agregacji H3 nie oznacza prawa użycia dowolnego źródła muzyki. Dla danych Spotify własne rankingi słuchalności, heatmapy utworów i profilowanie gustu pozostają wstrzymane do wyjaśnienia warunków/uzyskania właściwych uprawnień. Zgoda użytkownika i anonimizacja nie znoszą ograniczeń dostawcy. Szczegóły: [plan Spotify](PLAN_INTEGRACJI_SPOTIFY.md). Ogólne planowanie H3 nie stanowi zgody na zbieranie tych danych.

H3 nie jest dodane do obecnego klienta ani gatewaya. Ta notatka rezerwuje kierunek funkcji, nie deklaruje wdrożenia statystyk.

## Rozdzielenie danych

- MapLibre rysuje tło i warstwy; OpenFreeMap zapewnia kafelki, bez danych społecznościowych Echoes.
- Obecny dostęp do pojedynczych profili/wiadomości pozostaje ograniczony serwerowo do 3 km.
- H3 służy przyszłym komórkom agregacji. Poziom komórki dobieramy do gęstości i zoomu; nie utożsamiamy heksagonu z granicą miasta.
- Id miasta i jego granice administracyjne pochodzą z oddzielnego, wersjonowanego i licencjonowanego źródła. Wymagamy rzeczywistej granicy, a nie nazwy najbliższego miasta.

## Kontrakt przyszłej warstwy

Zbiorczy wynik może zawierać: identyfikator komórki/miasta, przedział czasu, przedział liczby aktywnych uczestników, top utworów (id katalogowe, licznik unikalnych uczestników). Bez identyfikatorów kont, dokładnego GPS, wiadomości i historii pojedynczej osoby. Nie interpretujemy liczników jako liczby wszystkich zainstalowanych aplikacji.

Agregujemy tylko dopuszczoną publiczną aktywność. Duszek, cofnięcie zgody muzycznej i usuwanie konta muszą respektować ustalone zasady wycofania z agregatów. Przed publikacją wybieramy minimalną liczebność grupy i ograniczenia czasowe, aby nie pokazywać preferencji jednej osoby. Osobny endpoint agregatów nie rozszerza uprawnień do indywidualnych profili poza 3 km.

Przedziały np. aktualnie / godzina / doba wymagają definicji, retencji i deduplikacji: jedna osoba nie może nabić wyniku przez spam lub wiele urządzeń. Trzeba określić źródło katalogu muzycznego, licencję okładek i dostępność metadanych. Nie włączamy zbierania danych na zapas przed ustaleniem funkcji i zgód.

## Odbiór przed wdrożeniem

1. Wybrać wersję h3-js i rozdzielczości; pomierzyć inicjalizację, CPU, pamięć oraz koszty zapisu/odczytu na Workers Free i CloudKit.
2. Zaprojektować indeks/agregator i migrację; nie zastępować działającego LOCATION NEAR bez dowodu korzyści. Dodać testy granic miast, komórek, antypołudnika i progów prywatności.
3. Przetestować zgody/duszka/usunięcie/duplikaty i limity; dopiero potem ewentualny schema/import i uruchomienie agregatów.
4. Warstwę mapy zasilamy zbiorczym GeoJSON. Obecny adapter MapLibre pozostaje niezależny od sposobu obliczania statystyk.

Źródła: https://h3geo.org/docs/highlights/aggregation/ , https://h3geo.org/docs/highlights/indexing/ . h3-js: Apache-2.0; zachować LICENSE/NOTICE przy dystrybucji. Obecnie brak nowych zależności, rekordów lub kosztów backendu.
