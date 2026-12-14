# SP-00 — plan integracji Spotify z Echoes

Stan: plan, bez wdrożonego połączenia. Weryfikacja dokumentacji: 14 grudnia 2026, Europe/Warsaw. Baza kodu: 48d1445. Celem pierwszej wersji jest odczyt bieżącego utworu i świadome udostępnienie go w Echoes, bez własnego odtwarzacza.

## 1. Warunki dostępu przed inwestowaniem w integrację

Spotify ogłosiło 8 grudnia 2026 poziomy Personal / Business / Partner. Personal to użytek osobisty, nie publiczny produkt komercyjny. Publiczna integracja wymaga Business, weryfikacji zarejestrowanej firmy (KYB) i akceptacji integracji. Dawny próg 250 tys. użytkowników miesięcznie został zniesiony. Właściciel Personal potrzebuje Premium. [Porównanie poziomów](https://developer.spotify.com/personal/documentation/web-api/concepts/access-tiers), [komunikat 8 grudnia](https://developer.spotify.com/blog/2026-12-08-updates-to-spotify-for-developers).

Dokumenty Spotify są obecnie niespójne co do liczby testerów: porównanie wymienia właściciela i do pięciu dodatkowych kont, komunikat ogólny mówi o pięciu użytkownikach. Do czasu odczytu Dashboard planujemy konserwatywnie najwyżej pięć łącznie; nie utożsamiamy tego z otwartym TestFlight. Nie zakładamy, że każdy odbiorca odczytu metadanych musi mieć Premium — wymóg właściciela Personal i wymogi odtwarzania to różne rzeczy.

Właściciel Echoes wcześniej potwierdził wydawanie jako osoba fizyczna bez organizacji. Dlatego możliwość uzyskania Business jest otwartą zależnością. W odpowiedzi pracownika Spotify z 11 grudnia kwalifikacja sole traders nadal wymagała wyjaśnienia. Nie obiecujemy akceptacji osoby fizycznej/JDG ani terminu rozpatrzenia. [Oficjalny wątek](https://community.spotify.com/forum/en/discussion/7564912/changes-to-spotify-for-developers-new-tiers-and-updated-terms).

Nowa polityka dotyczy nowych deweloperów od rejestracji, istniejących od 7 stycznia 2027. Plan nie opiera się na starszych ograniczeniach z lutego jako jedynym aktualnym źródle.

## 2. Granice produktu i zarabianie

Projektujemy wariant bez streamingu: metadane plus otwarcie utworu w Spotify. Monetyzację niezależnych funkcji Echoes oceniamy oddzielnie; nie sprzedajemy dostępu do danych/funkcji Spotify za paywallem. Własny streaming i odsłuchy nie są częścią MVP.

Polityka III.13 ogranicza tworzenie pochodnych metryk słuchalności i profilowanie. Dlatego rankingi miast, muzyczne heatmapy, procent zgodności gustów i własne podsumowania z danych Spotify mają status **wstrzymane do wyjaśnienia/odpowiedniego uprawnienia Spotify**, nawet przy zgodzie użytkownika i anonimizacji. H3 tego nie rozwiązuje. Zwykła prezentacja bieżącego utworu innym osobom też wymaga rzetelnego opisu we wniosku i przeglądu zasad udostępniania danych. Nie zakładamy, że techniczna odpowiedź API oznacza zgodę na dowolny produkt. [Developer Policy](https://developer.spotify.com/business/documentation/policy), w szczególności I, II.4, III.9/13, IV.

## 3. Co już jest w kodzie i co trzeba zmienić

- `Echo/Services/MusicService.swift` używa MediaPlayer / systemMusicPlayer. Nie czyta Spotify. Spotify nie zacznie działać od samego dodania uprawnienia biblioteki iOS.
- `AppServices.run()` przekazuje obecnie tytuł i ID z tego jednego źródła do sesji; pętla raz na sekundę nie może oznaczać odpytania Spotify co sekundę.
- `EchoesCore/Community.swift`, `MusicLink` i modele obecności zakładają Apple Music oraz numeryczny ID. Linki Spotify wymagają jawnego dostawcy i innej walidacji.
- Warstwa `GatewayCommunityAPI.swift`, trwałe rekordy, host/HTTP backendu i ich walidatory również muszą rozumieć dostawcę. Nie wkładamy ID Spotify do `appleMusicID` ani nie usuwamy walidacji.
- Konto → Muzyka otrzyma ustawienia źródła; publiczny widok profilu i znacznik mapy mają zachować oznaczenie źródła. Logowanie Apple do Echoes pozostaje niezależne od dodatkowego połączenia Spotify.

## 4. Kolejność wdrożenia i warunki ukończenia

### SP-01 — dostęp, produkt i konfiguracja

1. Odczytać poziom i możliwości istniejącego konta Spotify Developer albo przygotować rejestrację, bez kupowania usług.
2. Potwierdzić możliwość testowego odczytu `currently-playing`, dostępny budżet oraz docelową ścieżkę Business. Gdy publiczny dostęp nie jest dostępny, jawnie oznaczyć integrację jako zamknięty prototyp; nie blokować reszty Echoes.
3. Przygotować opis mapy społecznościowej, przechowywania, rozłączania, monetyzacji i użycia wielu dostawców do przeglądu Spotify.
4. Zarejestrować callback dopiero przy wdrożeniu. Preferować HTTPS Universal Link na kontrolowanej domenie; jeżeli na początku nie ma domeny, osobny schemat aplikacji dopuszczony dla mobile, dokładnie zgodny z Dashboard. Zweryfikować konfigurację Development/Release, przechwytywanie callbacku i cold/warm return. [Redirect URIs](https://developer.spotify.com/business/documentation/web-api/concepts/redirect_uri).

Odbiór: wiadomo, kto może testować i jakie funkcje są dopuszczone; publiczne wydanie ma osobną, niespełnioną jeszcze bramkę Business.

### SP-02 — wspólny model utworu i źródła

1. Dodać `MusicProvider` (`appleMusic`, `spotify`) i `NowPlayingSnapshot`: provider, providerTrackID, title, artist, isPlaying, observedAt, ewentualnie duration/progress i opcjonalny adres okładki. Czas odbioru i świeżość nie są liczbą odsłuchań.
2. Wyodrębnić dotychczasowe źródło Apple i nowy adapter Spotify za wspólnym interfejsem. Jedno jawnie wybrane źródło naraz; bez arbitralnego przełączania na podstawie dwóch równoczesnych odczytów.
3. Dodać wersjonowany kontrakt API i rekordów z dostawcą. Stare rekordy bez niego interpretować jako Apple Music. Najpierw wdrożyć zgodny czytnik backendu, potem zapis klienta; rollback nadal czyta starsze dane.
4. Link konstruować z walidowanego typu/ID i dozwolonego hosta. Nie przyjmować dowolnego URL od klienta. Limit długości i typy nadal obowiązują.

Odbiór: testy Apple Music nadal przechodzą; ID/link Spotify nie może zostać otwarty w Apple Music ani użyty jako dowolny odnośnik.

### SP-03 — bezpieczne połączenie Spotify

1. Authorization Code + PKCE S256 przez systemowy `ASWebAuthenticationSession`; bez wbudowanego formularza hasła. Losowe jednorazowe state i verifier, limit czasu, kontrola callbacku, unieważnienie po anulowaniu/wylogowaniu/zmianie konta Echoes.
2. MVP prosi tylko o `user-read-currently-playing`. Nie prosimy na zapas o e-mail, historię, playlisty ani sterowanie odtwarzaniem. Jeżeli wiązanie kont wymaga `/me`, najpierw sprawdzić minimalny zakres; bez pobierania niepotrzebnych pól.
3. Client ID jest publiczny. Client Secret nie trafia do aplikacji. Tokeny wyłącznie w Keychain, przypisane do konta Echoes i środowiska; bez iCloud synchronizacji, publicznego CloudKit, Git, logów i raportów błędów.
4. Odnowienie tokenu pojedynczym wspólnym zadaniem, obsługa rotacji/wygaśnięcia, brak pętli odnowień. Spóźniona odpowiedź starego konta nie przywraca połączenia. Nie zastępujemy sesji Echoes tokenem Spotify.

Odbiór: poprawne logowanie, anulowanie, błędny callback/state, brak sieci, wygasły token, odmowa zakresu i dwa konta; bez sekretów w artefaktach. [PKCE](https://developer.spotify.com/personal/documentation/web-api/concepts/authorization-code-pkce-flow).

### SP-04 — odczyt bieżącej muzyki

1. Użyć `GET /v1/me/player/currently-playing`, nie App Remote jako obowiązkowej zależności. Web API odczytuje stan konta; utwór może grać na innym urządzeniu Spotify Connect. Nie obiecujemy, że dowodzi grania na danym iPhonie.
2. Rozróżniać: odtwarzanie, pauza, HTTP 204/brak treści, puste item, podcast, plik lokalny, reklama/nieobsługiwany typ, tryb prywatny/brak udostępnionego stanu i błędy. Brak danych nie jest błędem logowania do Echoes.
3. Proponowany punkt startowy: jedno żądanie przy aktywacji funkcji, później zwykle 15–30 s w aktywnej aplikacji z losowym rozłożeniem, dopasowaniem do budżetu i końca utworu. To ustawienie projektu, nie gwarancja czasu rzeczywistego ani oficjalny limit Spotify. Jedno żądanie naraz; bez odpytywania dla każdego znacznika mapy.
4. HTTP 401: najwyżej jedno odnowienie i kontrolowane ponowienie; 403: wyjaśnić brak dostępu bez wylogowania Echoes; 429: respektować Retry-After i odróżniać QUOTA_EXCEEDED; brak sieci/5xx: ograniczony backoff. Niepublikowanie starego utworu jako bieżącego.
5. Wstępny TTL odczytu 60 s, do kalibracji w teście. Serwerowy termin ważności muzyki musi być oddzielny od ważności obecności. Pauza/brak stanu usuwa bieżący utwór, nie cały profil.

Odbiór: play/pause/skip, zmiana urządzenia, offline, stary stan i limity nie psują mapy/czatu ani nie pozostawiają fałszywego „teraz słucha”. [Endpoint](https://developer.spotify.com/business/documentation/web-api/reference/get-the-users-currently-playing-track), [limity Personal](https://developer.spotify.com/personal/documentation/web-api/concepts/rate-limits-personal).

### SP-05 — publikacja, prywatność i UX

1. Konto → Muzyka: wybór Apple Music/Spotify; „Połącz Spotify”, osobny przełącznik „Udostępniaj słuchany utwór”, podgląd własnego utworu i „Odłącz Spotify”. Połączenie nie włącza automatycznie publikowania ani widoczności.
2. Duszek, blokady, sesja, ograniczenie 3 km i świeży GPS nadal kontrolują udostępnienie. Tokeny Spotify nie są przesyłane innym użytkownikom. Do gatewaya trafiają tylko niezbędne metadane, bez historii, surowej odpowiedzi, danych urządzeń i postępu odtwarzania.
3. Dopiero po potwierdzeniu zasad publicznego udostępniania: oznaczenie Spotify, tytuł/wykonawca, odnośnik do Spotify w profilu/mapie. Okładki jako opcjonalny drugi krok — źródło, cache i branding sprawdzone osobno; bez przechowywania binariów w rekordach obecności.
4. Żadnego nowego pełnego ładowania mapy. Status/problem Spotify wyświetlać przy ustawieniach muzyki; odświeżanie ciche. Callback logowania nie resetuje kamery, zasad ani pseudonimu.
5. Odłączenie, cofnięcie zgody i usunięcie konta zatrzymują pracę, czyszczą Keychain i usuwają opublikowane metadane przez istniejącą kolejkę; przy braku sieci trwałe zadanie usunięcia i TTL zapobiegają bezterminowemu ujawnieniu. W instrukcji uwzględnić również zarządzanie zgodą po stronie Spotify, nie wymyślać nieudokumentowanego endpointu revoke.
6. Uzupełnić rzeczywistą politykę prywatności i opis w panelu bocznym; wskazać dostawców, cel, udostępnianie i retencję. Nie przechowywać historii „na zapas”.

Odbiór: po rozłączeniu żaden późny callback nie przywraca utworu; inne konto nie widzi starego połączenia; podstawowe funkcje działają bez Spotify.

### SP-06 — działanie w tle i koszty

MVP działa podczas aktywnego korzystania z Echoes. Po wyjściu przestaje odpytywać Spotify; powrót uruchamia odczyt w tle względem UI, bez ekranu startowego. iOS nie zapewnia aplikacji społecznościowej ciągłego wykonywania kodu po minimalizacji; samo SDK tego nie znosi. Nie używamy fikcyjnego audio ani lokalizacji do utrzymywania procesu. [Spotify iOS SDK](https://github.com/spotify/ios-sdk), [lifecycle SDK](https://developer.spotify.com/personal/documentation/ios/concepts/application-lifecycle).

Stały odczyt po zamknięciu Echoes to odrębny projekt serwerowego zbierania danych: tokeny na serwerze, nowe zgody, zadania, budżety, retencja, zgodność i osobne uprawnienia. Nie jest elementem prostego połączenia API ani obietnicą darmowej usługi.

Przykład rachunku, nie deklaracja limitu dostawcy: 15 s oznacza 240 odczytów/h/osobę; 100 jednoczesnych osób przez godzinę to 24 tys. odczytów Spotify. Odczyty lokalne nie są automatycznie żądaniami Cloudflare; publikowanie tylko zmian/niezbędnych heartbeatów. Aktualne limity sprawdzamy w Dashboard, nie deklarujemy stałej ceny obsługi dowolnej skali.

### SP-07 — odbiór i wdrożenie etapami

- Deterministyczne testy OAuth, stanu dostawcy, parsera, limitów/odnowienia, wygaszania i odrzucania starych odpowiedzi.
- Testy zgodności kontraktu klient/backend/CloudKit, starych rekordów i rollbacku; regresja Apple Music.
- UI na normalnej czcionce: połączenie/anulowanie/rozłączenie, duszek, zmiana konta, powrót z tła, zachowany kadr/szkic, brak ponownej akceptacji zasad.
- Jeden ograniczony odbiór prawdziwego API na dopuszczonych kontach: play, skip, pause, powrót i odłączenie; tylko potrzebne interakcje właściciela przy Spotify. Najpierw gotowy lokalny kod i testy, dopiero konkretne konfiguracje zewnętrzne.
- Flaga funkcji z bezpiecznym wyłączeniem. Osobne commity/push: SP-02 model, SP-03 OAuth, SP-04 odczyt, SP-05 publikacja/UX, SP-07 wynik odbioru. Każdy etap z wpisem dziennika; brak oznaczania planu jako wdrożenia.
- Publiczne TestFlight/App Store z tą integracją dopiero po potwierdzeniu właściwego dostępu i zasad. Dostęp Personal nie jest rozwiązaniem do skalowania komercyjnej aplikacji.

## 5. Co jeszcze można wykorzystać

Możliwości API nie oznaczają automatycznie zgody na każdy produkt. Poniższe rozszerzenia wymagają uprawnień użytkownika i dostępności w uzyskanym poziomie Spotify. [Referencja Business](https://developer.spotify.com/business/documentation/web-api/reference), [zakresy](https://developer.spotify.com/business/documentation/web-api/concepts/scopes).

| Funkcja Echoes | Możliwość i priorytet | Dodatkowy zakres / uwagi |
| --- | --- | --- |
| Utwór słuchany teraz + przejście do Spotify | Pierwsza wersja | user-read-currently-playing; publikacja innym dopiero po przeglądzie zasad |
| Okładka, wykonawca, album, link | Po MVP | Dane katalogowe, branding, cache i dostępność; nie są zdjęciem profilowym |
| Prywatna lista top utworów/artystów użytkownika | Opcjonalna prezentacja gotowego wyniku Spotify | user-top-read; nie jest oficjalną topką Polski/świata, bez własnego punktowania |
| Prywatne „ostatnio słuchane” | Później | user-read-recently-played; nie pełna historia ani dowód aktualnego grania |
| Wyświetlenie własnych playlist | Później | playlist-read-private/collaborative tylko gdy potrzebne |
| Zapis odkrytego utworu do biblioteki | Dobry drugi etap | user-library-modify; jedno jawne polecenie użytkownika, poprawny aktualny endpoint |
| Dodanie utworu do wybranej własnej playlisty | Dobry drugi etap | playlist-modify-public/private według wybranej playlisty; bez automatycznych zmian |
| Wyszukanie utworu lub wykonawcy | Opcjonalne | Oficjalny katalog i przekierowanie do źródła |
| Sterowanie Spotify / kolejka | Osobny etap | user-modify-playback-state, wymagania Player/Premium i ponowna ocena komercyjności |
| Własny streaming/odsłuchy fragmentów | Poza MVP | Osobne zasady, dostępność i ograniczenia licencyjne; nie obiecujemy 30 s dla każdego utworu |
| Zgodność gustu %, rankingi miast, mapa popularności, statystyki słuchania | Wstrzymane | Wymaga wyjaśnienia/uprawnień dla pochodnych metryk i profilowania; zgoda i H3 nie wystarczą |
| Oficjalne rankingi Polski/świata | Osobne źródło do ustalenia | API top użytkownika i katalog/search nie dostarczają automatycznie oficjalnych charts; nie scrapujemy Spotify Charts |
| BPM, analiza audio, rekomendacje | Nie stanowią podstawy planu | Weryfikacja dostępności danego poziomu i dozwolonego celu; nie zakładamy dostępu po dodaniu Client ID |

## 6. Co będzie potrzebne od właściciela

Na etapie planu niczego nie trzeba logować ani przekazywać. Przed prawdziwym testem: konto Spotify Developer z odpowiednim dostępem, Premium właściciela Personal, publiczny Client ID i potwierdzony callback. Hasło wpisujesz wyłącznie w oknie Spotify; Client Secret i tokeny nigdy do czatu/Git. Później: prawdziwy adres wsparcia/polityki i rozstrzygnięta kwalifikacja Business. Dostęp Apple Individual nie zastępuje wymogów Spotify.

Rekomendowana kolejność: najpierw wyjaśnić SP-01, potem SP-02 → SP-03 → SP-04 (odczyt prywatny) → SP-05 (dopuszczona publikacja) → SP-07. Nie zaczynać od własnego odtwarzacza, analityki gustu ani stałego pollingu na serwerze.
