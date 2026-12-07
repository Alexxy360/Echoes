# Odbiór pełnych zapytań i stronicowania Development

Przygotowano 7 grudnia 2026 po rzeczywistym przyjęciu bezpośredniego SDK A/B. **Brak nowej aktywacji i danych tego inwentarza.** Zwykła aplikacja pozostaje dostępna. To sprawdzenie R-02, nie ponowienie logowania lub odebranych prób SDK.

## Zakres do zatwierdzenia

- Wyłącznie `iCloud.mpvEcho.Echo`, zespół `22YC9RAP4P`, publiczna baza **Development**, obecny schemat `64a26322…`. Istniejący lokalny klucz administratora `e6017216…`, poza Git; bez przekazywania go Cloudflare, nowych kluczy, ról lub importów.
- Jeden podstawowy zestaw **80 własnych syntetycznych rekordów** (40 obecności + 40 wiadomości) oraz najwyżej jeden zapasowy, wyłącznie po potrzebnej poprawce technicznej w tym samym zakresie. Maksymalnie160rekordów, dwa kompletne przebiegi i64wywołania batch łącznie ze sprzątaniem. Gdy pierwszy zestaw zostanie w pełni przyjęty, zapasowego nie uruchamiać.
- Jedna sesja do **60 minut**; początkowe okno każdego zestawu do **30 minut**, bez przekroczenia końca sesji. Zwykły pełny przebieg to11batch. Nie ponawiać create/query na przerwanym inwentarzu. Ewentualne dokończenie tylko sprzątania po przerwaniu musi mieścić się w pozostałym wspólnym limicie64batch i60minut. Bez automatycznego przedłużania. Poprawka techniczna bez rozszerzenia tych granic nie wymaga kolejnej zgody na sam SHA.
- Inwentarz podstawowy SHA `29255b823884a4edbb70f3ba16fb108995b7c6f6c08ef2290fba92406246339d`; zapasowy SHA `cb8b15953e8ffae2207d53bb5f66950b7524970fb442ef763c5b0decd2daead8`. Prywatne lokalne plany/journal są w `/private/tmp/echoes-full-query-preparation-20261207`. Żaden nie ma permitu lub rozpoczętego okna.

## Co wykona narzędzie

1. Sprawdzić metadanymi nieobecność wyłącznie80wyliczonych nazw. Utworzyć je create-only w dwóch partiach po40; dokładnie odczytać i porównać własne pola oraz wersje.
2. Wykonać te same pełne predykaty co `CloudKitPublicClient.regionalCandidates`: NEAR3500m, erased=0, expiresAt>cutoff, aktywność albo czas wiadomości, sortowanie po czasie i recordSortKey, strona25wyników i powtórzenie filtrów przy kontynuacji. **Bez dodawania IN do listy testowych ID.** Po34oczekiwane wyniki obu typów wymagają co najmniej dwóch stron.
3. Zestaw obejmuje równe daty, granice wygaśnięcia, erased, nieaktywną obecność, przyszłą wiadomość i syntetyczne punkty2900/3100/3400/3600m od0,0. Nie używa GPS, prawdziwego pseudonimu lub treści; wartości są syntetyczne. Test3500m indeksu nie jest dowodem dokładnego ograniczenia dostępu przez bramkę do3000m.
4. Query pobiera wyłącznie `ownerKey` oraz ID/typ i systemowe metadane. Cutoff jest7dni po przygotowaniu i ma co najmniej24godziny marginesu po końcu okna; normalne dane aplikacji żyją najwyżej2godziny i nie kwalifikują się do tego przyszłego cutoff. Query bez IN nie gwarantuje izolacji po ID: ręcznie zapisany obcy rekord z przyszłymi datami mógłby ujawnić te minimalne metadane. Pierwszy nieoczekiwany ID/pole, brak, duplikat, zła kolejność lub cykl kontynuacji zatrzyma próbę. Nie pobierać jego pełnych pól i nigdy nie modyfikować/usunąć obcego ID.
5. Warunkowo posprzątać tylko własne80nazw po sprawdzeniu pełnych markerów/pól i świeżych changeTag, następnie potwierdzić ich nieobecność. Błąd lub niepewny wynik jest zapisywany jako niezaliczony/pending, nie jako sukces. Nie wyłączać działającego backendu właściciela.

## Gotowość i granice

Kod planu/transportu/runnera i testów jest bajtowo zgodny z [wcześniejszą weryfikacją](evidence/full-community-query-local-verification.json), później objętą pełnym lokalnym backendem1102/1102. Oba nowe inwentarze przygotowano offline,0żądań; nie powtarzano testów niezmienionego kodu. [Obsługa protokołu](PELNE_QUERY_DEVELOPMENT_OBSLUGA.md).

Bez telefonu, symulatorów, logowania, prywatnej bazy iCloud, GPS/Muzyki/zdjęć/ASSET, zmian obecnego konta Echoes, Cloudflare, Firebase, CloudKit Production, publikacji aplikacji i opłat. Ten zakres wymaga osobnej zgody, ponieważ zakończony odbiór A/B obejmował tylko swoje wskazane inwentarze, a tutaj tworzymy/usuwamy nowe dane i wykonujemy pełne query bez filtra ID.
