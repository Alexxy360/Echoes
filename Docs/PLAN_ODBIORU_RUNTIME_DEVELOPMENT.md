# Plan odbioru Runtime po zaliczeniu transportu zdjęć

Baza:0d80f9c. Ten dokument ustala następny etap przed zmianami. Nie jest zgodą na wdrożenie, sekrety, telefon lub operacje CloudKit.

1. Dodać wybór izolowanego checkpointu przez zaufane GATEWAY_TRIAL_ID (UUID); brak/empty zachowuje dotychczasową nazwę. Błędne wartości odmawiają konfiguracji. Runtime odcina trwające operacje po zmianie tego scope.
2. Przygotować osobny nieaktywny Worker echoes-lifecycle-development z własnym namespace SQLite i tym samym produkcyjnym Runtime. Jego cienka warstwa wymaga poprawnego niepustego trial UUID; usunięcie tego ustawienia nie może przełączyć go na globalny checkpoint. Nie zmieniać istniejącej usługi/namespace, nie dodawać diagnostycznego endpointu lub fikcyjnego erasure.
3. Dodać podpisany wybór istniejącego pełnego ekranu Gateway w Debug, działający także po zimnym starcie bez launch env. Zachować osobną izolację starego auth-only trial. Przygotować nieaktywny Info.plist dla nowego origin; brak aktywacji blokuje natywne źródła i sieć. Release i zwykły klient bez zmian do R-09.
4. Sprawdzić lokalnie: domyślny/izolowany checkpoint, złe UUID, zmianę scope podczas pracy i rzeczywiste operacje istniejącego Runtime z modelem dostawcy. Zbudować nieaktywny pakiet nowej usługi, Debug/Release i obejrzeć zimny start w symulatorze. Nie instalować na telefonie lub wdrażać.
5. Na gotowym kodzie przygotować osobny konkretny zakres cyklu konta: izolowany namespace/checkpoint, istniejące klucze SIWA i CloudKit jako sekrety, własne konto testowe z rzeczywistego SIWA, prawdziwe odnowienie po24h bez zmiany czasu/polityki i usunięcie przez produkcyjne koordynatory/revoke. Wcześniej potwierdzić Free, aktualną konfigurację i inwentarz; świeże prywatne scope zależą od nowego backend accountID, nie wolno kasować dawnych profili. Dwa zwykłe A/B, kontakt, pełna społeczność, retencja/PITR i TestFlight pozostają osobnymi bramkami.
6. Każdy etap zapisuje rzeczywiste dowody, dziennik/plan i commit/push. Nie uznawać lokalnego modelu albo nowego nieaktywnego pakietu za odbiór hostingu.

Przygotowywany trial UUID: 373e6e88-9751-4cdd-aa50-80d0da85f4a2
Jego checkpoint: community-registry-checkpoint-trial-v1-373e6e88-9751-4cdd-aa50-80d0da85f4a2
Nowa usługa i namespace jeszcze nie istnieją w Cloudflare. Wszystkie flagi pozostają0, brak sekretów i publicznej trasy.

## Wynik przygotowania — 28 listopada 2026

Kroki 1–4 wykonano lokalnie. Runtime otrzymuje dokładny checkpoint z zaufanej konfiguracji; zmiana scope podczas odpowiedzi odcina następny zapis. Osobny entrypoint wymaga poprawnego UUID przed utworzeniem tabel. Istniejący community Worker zachowuje domyślny checkpoint i namespace. Nowy pakiet używa tych samych tras, koordynatorów i modułów Wasm.

Końcowe **1027/1027** testów na Node 22.23.5 i 24.22.3, bez skipów. Rzeczywisty lokalny workerd ładuje oba nieaktywne pakiety i odmawia operacji; aktywny wariant syntetyczny dociera do Runtime i odmawia wyzwania, gdy kontrolny CloudKit jest nieosiągalny. Modele dostawców sprawdzają poprawny protokół izolowanego checkpointu. Te wyniki nie są odbiorem hostingu.

Debug Simulator i unsigned Release: BUILD SUCCEEDED. Po instalacji w wcześniej zatwierdzonym iPhone 17 Pro / iOS 26.1 obejrzano start oraz ponowny zimny start bez selektora env: „Logowanie nieaktywne”, bez arkuszy zgód. Sprawdzono enabled=false w gotowym plist; nie wykonywano przechwytywania ruchu sieciowego. Proces zatrzymano. Flagi trial i nowy origin nie występują w plist/pliku wykonywalnym Release. Projekt do kompilacji trial jest lokalną kopią; zastany projekt użytkownika zachowano. Pakiet lifecycle zbudowano, nie wdrożono.

[Dowody, SHA źródeł, logów i zrzutów](evidence/runtime-development-preparation.json). Nie ponawiano wcześniejszych, niezmienionych testów jednostkowych pakietów Swift; ten etap obejmuje kompilacje i obserwację ekranu, bez logowania, telefonu, CloudKit lub nowych zdalnych uprawnień.

**Dalej krok 5:** przygotować kompletny zakres i obsługę jednej próby cyklu konta. Musi obejmować rzeczywiste odczekanie 24 godzin, odnowienie i revoke przez istniejące komponenty, własny świeży backend accountID oraz bezpieczne zakończenie/cleanup. Zanim poprosimy o zgodę, potrzebne są gotowe inwentarz, aktywacja, limity i procedura dowodów. Obecny plik konfiguracyjny nie daje takiej zgody.

Zakres kroku5 jest przygotowany w [ZAKRES_CYKLU_KONTA_DEVELOPMENT.md](ZAKRES_CYKLU_KONTA_DEVELOPMENT.md), z istniejącym Runtime, bez nowego endpointu diagnostycznego. Lokalny generator nie wykonuje SQL/sieci; zgoda na wykonanie nadal nie została udzielona. [Wynik przygotowania](evidence/runtime-lifecycle-scope-preparation.json).

Krok5 rozpoczęty28listopada: [rzeczywiste zasoby i nieaktywny telefon gotowe](WYNIK_PRZYGOTOWANIA_CYKLU_KONTA.md), transfer sekretów zatrzymany przez automatyczną kontrolę do jawnego potwierdzenia pięciu nazw i usługi. Jedno okno od28listopada19:29:40CET do30listopada01:29:40CET, bez resetu; rzeczywiste logowanie i doba jeszcze nie rozpoczęte.
