# Odbiór query po uwzględnieniu zgrubnego indeksu Apple

7 grudnia 2026. **Przygotowane offline, bez nowych danych chmurowych lub permitu.** Dwa wcześniej zatwierdzone zestawy zostały zamknięte:160rekordów usuniętych,16batch,0pending. Oba zachowują wynik niezaliczony. [Wynik i przyczyna](evidence/full-query-coarse-index-investigation-20261207.json).

## Konkretny zakres

Jeden nowy inwentarz SHA `a30856a46ca616bb503ed0c039a310c032dae243b6830cbf69e21b65dc54b62d`, **80 własnych syntetycznych rekordów** (40obecności+40wiadomości) w publicznym CloudKit **Development**, `iCloud.mpvEcho.Echo` / zespół `22YC9RAP4P`, obecny schemat64a26322…. Istniejący klucz administratora e6017216… pozostaje lokalnie poza Git. Bez nowych uprawnień, kluczy, importów lub przekazywania sekretów.

Jedno nieprzedłużane okno do **30minut**, maksymalnie **32wywołania batch łącznie ze sprzątaniem**, zwykle11. Create-only każdej nazwy najwyżej raz, dwie partie po40. Bez ponawiania create/query po błędzie na tym samym inwentarzu. Po dokładnym odczycie wszystkich seedów czekamy30sekund przed pierwszym query, aby umożliwić aktualizację indeksów; to oczekiwanie nie jest gwarancją aktualności indeksu. Kontrola uprawnień/czasu przed i po oczekiwaniu.

Pełne predykaty pozostają identyczne z aplikacją: NEAR3500m, erased=0, expiry, aktywność/czas, sortowanie po czasie i recordSortKey, strona25, te same filtry każdej kontynuacji, **bez IN**. Query pobiera wyłącznie ownerKey, ID/typ i systemowe metadane. Cutoff7dni w przyszłości oraz co najmniej24godziny marginesu po końcu okna wykluczają zwykłe treści aplikacji z życiem do2h. Ręczne obce dane z przyszłymi datami mogłyby zwrócić minimalne metadane; pierwszy obcy ID zatrzymuje próbę. Nigdy nie pobierać jego pełnych pól, zmieniać lub usuwać.

## Poprawione kryterium

Apple [dokumentuje rozdzielczość indeksu lokalizacji nie mniejszą niż10km](https://developer.apple.com/documentation/cloudkit/ckquery?language=objc). W poprzedniej próbie prawdziwa pierwsza strona zawierała znany syntetyczny punkt3596m mimo NEAR3500m. Błędne było założenie testu o dokładnym odcięciu3500m; odczekanie30s tego nie zmieniło. Nie jest to dowód obejścia filtra3km aplikacji.

Dla każdego typu nadal wymagamy **wszystkich34 obowiązkowych wyników**, prawidłowej kolejności, pełnej kontynuacji i co najmniej dwóch stron. Dopuszczalny jest dodatkowo wyłącznie jeden wskazany własny punkt near-outside (3596m), w prawidłowym miejscu sortowania; wynik ma więc34lub35rekordów. Daleki punkt157km, erased, nieaktywne/wygasłe/przyszłe oraz jakiekolwiek nieznane ID są nadal zabronione. Brak obowiązkowego wyniku, duplikat, zmiana ownerKey, zła kolejność, zły/cykliczny kursor lub pole poza zakresem nie zaliczają próby. To rozróżnienie szerokiej listy kandydatów od osobnej autoryzacji3km, nie rozszerzenie promienia aplikacji.

Lokalny test rzeczywistego `CommunityCoordinator` podaje zgrubne wyniki z2999/3001/3400/3596m: mapa i czat oddają wyłącznie2999m. Kod produktu i promień3000m nie zmieniły się. Kontrola ta jest lokalna; nie udaje rzeczywistego wieloużytkownikowego odbioru bramki.

Po query warunkowe usunięcie tylko80nazw inwentarza z weryfikacją pełnych własnych pól/markerów i świeżych changeTag, następnie potwierdzenie nieobecności. Nowe nazwy i okno nie są rozszerzeniem starych zakończonych zgód. Minimalna diagnostyka odpowiedzi pozostaje lokalna; nie zapisuje sekretów, GPS lub treści użytkowników. Błąd zatrzymuje zależne próby i pozostaje wynikiem niezaliczonym.

Bez telefonu, symulatorów, logowania, prywatnej bazy iCloud, GPS/Muzyki/zdjęć/ASSET, zmian bieżącego konta Echoes, Cloudflare, Firebase, Production, publikacji aplikacji i opłat. Działający stały backend pozostaje dostępny. Lokalnie28/28testów narzędzia i polityki3km; bajty obu generatorów i stare hashv1 zachowane. Pełny odbiór query nadal wymaga tej jednej świeżej zgody.
