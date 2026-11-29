# Końcowe sprzątanie checkpointu próby konta

Przygotowanie 29 listopada 2026 w istniejącym zakresie [jednej próby konta](ZAKRES_CYKLU_KONTA_DEVELOPMENT.md). Test odnowienia pozostaje od 29 listopada 20:01; efektywny koniec okna 30 listopada 01:29 Europe/Warsaw. Nie wykonano tu operacji CloudKit ani zmiany aktywnego Workera.

Po odnowieniu i zakończeniu usuwania konta należy zatrzymać aplikację, wyłączyć trasę/preview oraz flagi i odłączyć pięć aktywnych sekretów zgodnie z zaakceptowanym zakresem. Tymczasowy token wdrożenia jest już unieważniony — użyć panelu, bez tworzenia zamiennika. Zapis zamknięcia powstaje dopiero po obserwacji rzeczywistego stanu.

Operator sprzątania pozostaje prywatnie poza Git, w katalogu próby `runtime-lifecycle-20261128`, jako `checkpoint-cleanup-operator.mjs`. Jego SHA i granice w [dowodach](evidence/lifecycle-checkpoint-cleanup-preparation.json). Domyślne uruchomienie tylko wyświetla przygotowany, nieaktywny stan. `execute` wymaga świeżego prywatnego `checkpoint-cleanup-observation.json` i jednorazowego intentu; drugi proces/ponowienie nie nadpisuje istniejącej próby.

## Obserwacja przed operacją

Operator zapisuje z aktualnego panelu service=`echoes-lifecycle-development`, namespace=`bd06dae982424319823d1a2cad3f56b2`, stałą nazwę obiektu, route/preview off, 0 sekretów i wszystkie flagi wyłączone. Z tego samego nazwanego obiektu pobiera tylko poniższe metadane:

```sql
SELECT json_object(
  'accounts',(SELECT count(*) FROM auth_accounts_v1),
  'registeredRecords',(SELECT count(*) FROM public_records_v1),
  'pendingCheckpoint',pending_value IS NOT NULL,
  'pendingExpectedTag',pending_expected_tag IS NOT NULL,
  'confirmed',json(confirmed_value),
  'confirmedTag',confirmed_tag
) AS cleanup_metadata
FROM public_registry_checkpoint_v1 WHERE singleton=1 LIMIT 1;
```

To przygotowany SELECT, **jeszcze niewykonany**. Użyć wyłącznie nowego namespace i stałego nazwanego obiektu tej próby. Nie odczytywać tokenów, ciphertext, subject hash ani pól prywatnych profili. W prywatnym znormalizowanym zapisie liczby 0/1 dla pending zamienić na odpowiadające booleans; dodać version=1, czas obserwacji UTC i potwierdzone powyższe pola zamknięcia. Plik 0600, bez symlinka, do 8192 B. Nie tworzyć go teraz z danymi przykładowymi.

Wymagane 0 kont, 0 zarejestrowanych rekordów oraz brak obu pending. Jeśli usuwanie nie osiągnęło takiego stanu, zachować checkpoint i wyjaśnić wynik; nie resetować SQLite. Potwierdzenie UI jest zaufaną obserwacją operatora — skrypt nie odczytuje niezależnie panelu Cloudflare i nie dowodzi globalnego zatrzymania wszystkich połączeń dostawcy.

## Zakres wykonania

Skrypt odrzuca starszy niż 5 min zapis, inny namespace/serwis/obiekt, aktywną trasę/sekrety/flagę, niepuste konta/registry, pending i inną tożsamość checkpointu. Sprawdza pierwotny receipt bootstrapu oraz fingerprint już istniejącego klucza Development. Nie korzysta z klucza SIWA ani nie przesyła klucza ponownie do Cloudflare.

Najwyżej 3 kolejne operacje na dokładnie jednym ID: exact lookup; po zgodności całych wartości i tagu `delete` z recordChangeTag; końcowe exact lookup wymagające NOT_FOUND. Rekord nieobecny na początku kończy się bez delete. Endpoint i środowisko są stałe: iCloud.mpvEcho.Echo / Development / public. Brak forceDelete, create, query, dowolnego URL i innych rekordów. Sprzątanie samo nie oznacza, że test odnowienia lub serwerowego Apple revoke przeszedł.

Niepewny wynik zapisuje się jako incomplete, bez automatycznego nowego attemptu. Przed dalszą operacją rozliczyć intenty/stan i pozostały budżet; nie omijać blokady przez usunięcie pliku. NOT_FOUND dotyczy logicznego rekordu, nie kopii historycznych lub fizycznego usunięcia u dostawcy.

Weryfikacja przygotowania: składnia Node22, 1 poprawny syntetyczny zapis i 16 niepoprawnych odmów; rzeczywiste `execute` bez zapisu zamknięcia odmówiło z 0 żądań i bez utworzenia intentu lub odczytu PEM. Pełnej maszyny awarii IO nie testowano. Żaden z tych wyników nie zalicza jeszcze rzeczywistego sprzątania.
