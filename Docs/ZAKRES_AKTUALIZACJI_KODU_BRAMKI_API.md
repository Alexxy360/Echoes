# Aktualizacja samego kodu bramki przez API

7 grudnia 2026. Przygotowane, jeszcze niezatwierdzone. Zgoda na poprawkę a1c1ee9 została już przyjęta. Zmienia się tylko sposób jej wgrania i powstaje jeden tymczasowy klucz wdrożeniowy. Edytor przeglądarkowy nie wykonał zweryfikowanej podmiany; nie naciśnięto Deploy. Panel potwierdził dotychczasową aktywną cb7c7d81.

## Konkretny zakres

- Utworzyć najwyżej jeden token Cloudflare z rolą **Individual Workers Editor**, ograniczony wyłącznie do **echoes-lifecycle-development** w dotychczasowym koncie. Maksymalnie 30 min od utworzenia. Przy szerszym zakresie zatrzymać się przed utworzeniem. Token daje możliwość zmiany kodu i konfiguracji tej jednej usługi; lokalnie zapis0600 pozaGit, bez ujawniania w czacie. Po wykorzystaniu unieważnić go w panelu i usunąć lokalną kopię.
- Workers Free, ten sam aktywny Development, authority/namespace/checkpoint i pięć sekretów. Bez odczytu lub transferu ich wartości: upload używa keep_bindings secret_text. Nie odczytuje lokalnych kluczy Apple, JSONsymmetric lub danych kont. Nie zmienia kontenera, schematu, praw Apple, danychSQL, routingu, planu, zdjęć lub Production.
- Przed mutacją: sprawdzić token, ustawienia, trasę i pobrany kod. Kod początkowy musi mieć SHA745ec2b29b1e972d997ffa8a6c31ef48c3482ed1f0529f6ed92f2626efe45d8f. Inny stan zatrzymuje próbę.
- Jedno wgranie już zatwierdzonego index.mjs,783054B/SHA5fd763187b833f3abb256ea606601a077a0cf650dbe51b3b25b4321392e7f431, z dwoma niezmienionymiWasm. Metadane odpowiadają istniejącemu aktywnemu Runtime; nie wgrywać flag0 z nieaktywnego bundlera. Bez migracjiDO. Nie zerować liczników, sesji lub kont.
- Po uploadzie pobrać pełny kod i porównaćSHA, ustawienia oraz trasę. Najwyżej GET/health i POST/challenge(logowanie), bez tożsamości, GPS lub konta. Challenge to zwykły krótki nonce, bez logowania Apple. Do12żądań konfiguracyjnych i2kontroli aplikacji łącznie. Bez automatycznego ponowienia uploadu po niepewnym wyniku.
- Dopuszczone wyłącznie jedno dodatkowe wgranie poprzedniego, lokalnie sprawdzonego modułu jako rollback, jeśli kontrola po aktualizacji nie przejdzie i świeży kod nadal odpowiada naszej nowej wersji. Zachować te same sekrety i ustawienia. Inny kod/konfiguracja zatrzymuje rollback; bez wyłączania działającego Workera lub odłączania jego sekretów.

Operator przygotowany lokalnie, SHA256: 23230bfa8324280ceb63e866dc8e2efcf9baf274a7c68bb6831430a9e7de1395. Dry-run sprawdził hashe wszystkich plików i prawdziwą serializację/odczyt multipart;0żądań i0załadowanych sekretów. Osobny odbiór aplikacji A/B pozostaje zgodny z już zatwierdzonym zakresem; obie aplikacje zainstalowano bez uruchamiania, więc60minjeszcze nie rozpoczęto.
