# UI-07 — MapLibre, styl Echoes i ekran Konta

Plan przyjęty 14 grudnia 2026. Baza: 1bc001e. Każdy większy etap: wpis w DZIENNIK_ZMIAN.md, commit i push codex/foundation-hardening.

1. Zapisać plan i punkt powrotu. Zachować niezacommitowane zmiany projektu właściciela.
2. Przypiąć MapLibre Native przez Swift Package Manager. Przygotować lokalny, wersjonowany styl Echoes na bazie OpenFreeMap: granat, turkus, koral, spokojne etykiety, bez zbędnych POI. Zachować atrybucję OpenStreetMap/OpenMapTiles oraz licencje. Dostawca nie otrzyma tokenów Echoes ani danych profili; standardowe pobrania kafelków ujawniają dostawcy IP i obszar mapy. Nie dodawać geokodowania, analityki ani pobierania offline.
3. Zastąpić widok MapKit natywnym adapterem MapLibre. Zachować kadr przy kartach i wznowieniu, przycisk pozycji, znacznik własnej pozycji, przybliżone pozycje uczestników, promień 3 km i otwieranie profili. Nie resetować kamery przy odświeżeniu osób. Błędy dostawcy umożliwiają ponowienie; nie wyświetlać rutynowych loaderów. Nie zmieniać autoryzacji lub CloudKit.
4. Konto: ekran początkowy z kartami kategorii; każda kategoria otwiera osobny ekran: profil, widoczność/duszek, muzyka, prywatność i dane, blokady, pomoc. Istniejące funkcje i granice dostępu pozostają zachowane; zdjęcia nadal według istniejących wyłączonych flag. Granatowe tła, spójne karty i akcenty Echoes. Zamknąć wrażliwe ekrany po zmianie dostępu/przejściu w tło.
5. H3: zapisać osobny przyszły projekt (bez dodawania zależności backendu): komórki do agregacji aktywności, granice/id miast jako osobne dane, top utworów, przedziały czasu, deduplikacja użytkowników, minimalna liczebność agregatu, respektowanie duszka i zgody muzycznej. Globalny agregat nie daje dostępu do indywidualnych profili poza 3 km. Pomiar kosztów Workers/CloudKit przed migracją indeksów.
6. Odbiór: kompilacja Debug/Release, lokalny symulator i rzeczywiste renderowanie kafelków, kadr/przełączanie kart/wznowienie, znaczniki, nawigacja Konta i duszek. Dostosować istniejące testy do MapLibre i ekranów kategorii, bez osłabiania reguł prywatności. Zainstalować podpisany Debug na dotychczasowym iPhonie, jeśli dostępny. Zachować wyniki, ograniczenia i push.

Kryterium zakończenia: działająca mapa OpenFreeMap w stylu Echoes oraz Konto bez rozwiniętych wszystkich formularzy; aktualne testy najważniejszych przepływów i commit na zdalnym repo. Brak zmian Production, płatnych usług, kluczy i rekordów testowych w chmurze. OpenFreeMap obecnie zezwala na bezpłatne użycie komercyjne, bez SLA; nie obiecujemy niezmiennej dostępności lub warunków w przyszłości.

Źródła: https://openfreemap.org/quick_start/ , https://openfreemap.org/ , https://github.com/maplibre/maplibre-native , https://github.com/maplibre/maplibre-gl-native-distribution .

## Wykonanie UI-07

Etapy 1–6 ukończone lokalnie: MapLibre/OpenFreeMap, oryginalny styl, kategorie Konta i plan H3. 9 scenariuszy UI przyjętych etapami oraz Debug/Release; podpisany Debug zainstalowany na iPhonie. Ekran telefonu zablokował automatyczne uruchomienie. Szczegóły w DZIENNIK_ZMIAN.md i evidence/ui07-maplibre-account-20261214.json. Ręczny odbiór i zdalny CI pozostają niepotwierdzone.
