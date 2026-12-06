# R-02 — pełne query, przygotowanie lokalne

6 grudnia 2026. **Przygotowane offline; brak zgody, aktywnego okna i rzeczywistych żądań Apple dla tego inwentarza.** [Weryfikacja](evidence/full-community-query-local-verification.json). Poprzedni ograniczony protokół v1 i jego zatwierdzone hashe pozostają zgodne.

## Co sprawdza v2

80 własnych syntetycznych rekordów: po40obecności i wiadomości, w istniejących typach Development/public. Dla każdego typu34oczekiwane wyniki wymuszają co najmniej dwie strony po25wyników. Predykaty, sortowanie, desiredKeys=ownerKey i rozmiar strony są dokładnie porównywane z rzeczywistym CloudKitPublicClient.regionalCandidates, również dla kontynuacji. Nie dodajemy IN do listy testowych ID.

Zestaw obejmuje równe daty/recordSortKey, starszy wpis, expiry przed/równo/po cutoff, erased, nieaktywną obecność/przyszłą wiadomość, punkty3400/3600m wokół szerokiego indeksu3500m oraz2900/3100m wokół polityki aplikacji3000m. Współrzędne są jawnie syntetyczne, bez GPS. To kandydaci indeksu: punkt3100m powinien trafić do szerokiego query; jego ukrycie przez dokładną politykę i pełny przepływ kont nadal wymagają osobnego rzeczywistego odbioru. Nie przedstawiamy tego jako fizycznego pomiaru3km lub kompletnego A/B.

## Ograniczenia i dostęp

- Stały kontener iCloud.mpvEcho.Echo, zespół22YC9RAP4P, Development/public, schemat64a26322…. Brak importu, nowych ról lub kluczy; przyszły test korzysta z istniejącego lokalnego klucza administratora. Nie przekazujemy go Cloudflare.
- Query odczytuje ownerKey i identyfikator/typ z metadanymi systemowymi, bez nazw/tekstu/pozycji w odpowiedzi. Cutoff jest7dni po przygotowaniu; permit musi utrzymywać co najmniej24godziny marginesu do końca całego okna. Zwykłe treści serwisu mają maksymalnie2godziny życia. Nie oznacza to indeksowej izolacji po ID: ręcznie zapisane przyszłe dane mogłyby zwrócić nieoczekiwane metadane. Pierwszy obcy ID, niewłaściwe pole, brak, duplikat, zła kolejność lub cykl kontynuacji zatrzymuje query; nigdy nie modyfikujemy obcego ID.
- Jedno nowe, osobno zatwierdzone okno do30minut; zwykle11, maksymalnie32wywołania batch łącznie ze sprzątaniem. Tworzenie w dwóch odrębnych partiach po40utrzymuje dotychczasowy limit podpisywanego body64KiB. Każdy rekord jest tworzony najwyżej raz. Nie ma ponowienia query/create ani nowego okna po błędzie.
- Lookup/delete obejmują wyłącznie dokładny inwentarz. Cleanup potwierdza pełne własne pola i świeże tagi, usuwa warunkowo i sprawdza NOT_FOUND. Zmienione rekordy lub niepewne spóźnione operacje pozostają jawnie pending. Restart dopuszcza tylko cleanup po nowej konkretnej zgodzie; nie powtarza pełnej próby.
- Prywatne pliki nadal mają limit64KiB; mały manifest zawiera purpose/seed/hash, a pełny deterministyczny plan jest odtwarzany i sprawdzany względem SQLite. Wyłącznie plan SQLite i odpowiedź HTTP tego dużego trybu mają limit256KiB. V1 zachowuje dotychczasowe limity/kształt i hash. Domyślna komenda prepare nadal przygotowuje v1.

## Przygotowanie bez klucza i sieci

`node gateway/scripts/community-query-cli.mjs prepare-full <prywatny-katalog>`

`node gateway/scripts/community-query-cli.mjs inspect <katalog-inwentarza> <SHA256>`

Obie komendy tworzą/odczytują wyłącznie lokalny inwentarz i journal; networkRequests=0, windowActivated=false. Inwentarz z tej weryfikacji ma SHA800d8b55…,80rekordów i nie został uruchomiony. Polecenia run/cleanup nadal wymagają jawnego opt-in, pełnego permitu z dokładnym purpose/hash/oknem/kluczem i prywatnego PEM. Plik permit jest atestacją operatora, nie dowodem zgody użytkownika.

Przed rzeczywistą próbą przygotować konkretny przeglądalny zakres i świeżą zgodę obejmującą query bez IN oraz wszystkie zapisy/usunięcia. Najpierw dokończyć wymagany odbiór ACL zwykłego konta A. Ten dokument nie rozszerza zgód A ani nie uruchamia kolejnego pytania. Nie używać starych permitów. Bez fizycznego telefonu, prywatnej bazy iCloud, Muzyki, zdjęć/ASSET, checkpointu społeczności, zmian Firebase, Production i opłat.

## Granica dowodu

Lokalnie1089/1089na Node22 i24, bez skip/fail, w tym9nowych testów; model Apple jest jawnie syntetyczny. Zweryfikowano rzeczywisty signer/HTTP codec przez podstawiony transport, trwały SQLite, duże strony, obcy wynik, odrzucenie drugiej partii i jednorazowość. Pełny odbiór planera/indeksów Apple, rzeczywistej polityki bramki, A/B i retencji nadal niezaliczony. Nie ponawiano niezmienionych kompilacji iOS lub testów Swift.
