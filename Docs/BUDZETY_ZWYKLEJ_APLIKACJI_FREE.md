# Budżety zwykłej aplikacji na Workers Free

7 grudnia 2026. **Poprawka wdrożona w istniejącej bramce Development.** [Weryfikacja](evidence/application-admission-local-verification-20261207.json).

## Wykryty problem

GatewayLimits używał tych samych limitów dla krótkich prób i stałej aplikacji: 2000 żądań / 300 ciężkich żądań na dobę dla całej instancji, a także 12 ciężkich żądań na minutę wspólnej sieci. Wszystkie trasy `/v1/community/` są „ciężkie”, także odczyty. Dwa konta z tego samego Wi-Fi mogły więc zostać ograniczone podczas normalnego odświeżania. To limit naszego kodu, nie CloudKit lub planu dostawcy. Nie przypisujemy mu bez odczytu liczników przyczyn dawnych błędów.

CommunitySession odświeża mapę co 15 s, otwarty czat równocześnie co 15 s, a widoczną obecność co 30 s. Przy ustabilizowanej pętli daje to orientacyjnie 4/6/10 żądań na minutę dla: ukrytej mapy / widocznej mapy / widocznej mapy z czatem. Nie obejmuje logowania, ponowień, stron dodatkowych, zmian utworu, ruchu i ręcznych akcji.

## Poprawka

| Zaufany tryb wdrożenia | Wszystkie / dobę | Ciężkie / dobę | Sieć / min | Ciężkie sieci / min |
| --- | ---: | ---: | ---: | ---: |
| development — krótkie próby | 2000 | 300 | 120 | 12 |
| application — zwykła aplikacja | 10000 | 8000 | 120 | 60 |

Profil wybiera Runtime z zaakceptowanego trybu wdrożenia, a nie klient. Zachowano tabele i istniejące liczniki; aktualizacja niczego nie zeruje. Odmowa nadal poprzedza checkpoint i wywołania dostawcy. Pozostają limity kont, sesje, uprawnienia, radius, retencja i usuwanie. Nie zmieniono schematu, flag, odbiorcy lub zakresu sekretów.

To budżet do ograniczonych testów i małego ruchu. Przy 10 żądaniach/min 8000 pozwala arytmetycznie na 800 łącznych minut takiego ruchu na dobę, przed innymi operacjami. Nie oznacza obsługi 800 użytkowników ani gwarantowanej pojemności. Wspólny IP ma nadal limit; większa liczba użytkowników jednego Wi-Fi wymaga oceny oddzielnie. Po przekroczeniu budżetu operacje są odmawiane do końca okna/doby; nie uruchamiamy opłat.

## Weryfikacja

Pełny lokalny backend: **1120/1120**, Node 24.22.3, zero błędów/pominięć. Sześć nowych testów obejmuje oba profile, wspólną sieć A/B, dobowe ograniczenia, UTC reset i zachowanie istniejących liczników. Rzeczywisty lokalny workerd potwierdza wybór profilu przez Runtime obu środowisk aplikacji; wszystkie połączenia dostawców są zablokowane.

Osobny workerd/SQLite przyjął 1200 prób admission w syntetycznej godzinie dwóch klientów: 12234 odczytane / 5158 zapisanych wierszy, 20480 B bazy. To **wyłącznie koszt admission**, bez pełnych sesji, polityk, CloudKit, checkpointów i alarmów; nie ekstrapolować go jako pełnej wydajności lub kosztu aplikacji. Błąd początkowego adaptera testowego (odroczone CREATE zamiast eager exec) poprawiono; pełny następny przebieg przeszedł.

## Limity dostawcy i pozostały odbiór

Dokumentacja odczytana 7 grudnia: Workers Free ma 100000 żądań/dobę i 10 ms CPU wejścia, współdzielone w ramach konta. [Workers limits](https://developers.cloudflare.com/workers/platform/limits/). SQLite Durable Objects Free: 100000 żądań i 13000 GB-s/dobę, 5 mln rows read i 100000 rows written/dobę, 5 GB łącznie. Przekroczenie limitu odmawia operacji; dobowe limity odnawiają się o 00:00 UTC. Delete i setAlarm również zużywają zapisy. [DO pricing](https://developers.cloudflare.com/durable-objects/platform/pricing/). Pojedynczy obiekt Free ma limit 1 GB. [DO limits](https://developers.cloudflare.com/durable-objects/platform/limits/).

Rzeczywisty pomiar pełnego nowego Runtime przy wielu kontach nadal jest wymagany. Obecny limit retencji to do 180 kroków/dobę po najwyżej 25 rekordów, czyli teoretycznie 4500 rekordów przed błędami i innymi opóźnieniami. Nie jest gwarancją fizycznego usunięcia dokładnie w chwili TTL przy dowolnym obciążeniu.

PITR obejmuje całą bazę SQLite; dokumentacja opisuje do 30 dni historii i brak obsługi PITR w lokalnym emulatorze. [Storage/PITR](https://developers.cloudflare.com/durable-objects/api/sqlite-storage-api/). Obecne testy przywracania SQLite i zewnętrzny checkpoint nie są rzeczywistą próbą przywrócenia u dostawcy. Nie przywracać aktywnej instancji z kontem właściciela w celu testu.

## Przygotowany artefakt i aktualizacja

Nowy `index.mjs`: 783054 B, SHA256 `5fd763187b833f3abb256ea606601a077a0cf650dbe51b3b25b4321392e7f431`. Dwa Wasm i metadata z bundlera są bajtowo identyczne z wcześniej wdrożonym pakietem. Różnica kodu dotyczy wyłącznie powyższych profili i ich wyboru przez Runtime.

Docelowo aktualizujemy sam kod istniejącego `echoes-lifecycle-development` na Free. Zachować istniejące pięć sekretów, wszystkie zmienne, authority/namespace/checkpoint, ustawienia routingu i wyłączone zdjęcia. Nie wgrywać nieaktywnych metadata bundlera jako aktywnej konfiguracji. Nie resetować liczników, kont, sesji ani bazy; bez zmian Apple/Production. Edytor panelu działa i ma istniejący kod; aktualizacja bez nowego tokenu jest preferowana, jeżeli daje się zweryfikować pełny plik przed Deploy. Ewentualny nowy klucz wdrożeniowy jest odrębną operacją.


## Rzeczywiste wdrożenie

[Odbiór wdrożenia](evidence/application-admission-deployment-result-20261207.json): pełny kod pobrany po uploadzie odpowiada wskazanemu SHA. Zachowano ustawienia i pięć istniejących sekretów bez pobierania lub przekazywania ich wartości. Trasa jest aktywna, preview URL wyłączone, namespace/authority/checkpoint i dane zachowane. Zdjęcia i narzędzia operatora nadal wyłączone. GET /health i POST /v1/auth/challenge dały 200 / protocol 1. Workers Free, bez zmian Production lub opłat.

Użyto jednego tokenu na najwyżej 30 minut, wyłącznie tej usługi. Następnie potwierdzono jego unieważnienie w panelu i usunięto lokalny plik. Łącznie 9 żądań konfiguracyjnych, 1 upload / 0 rollback oraz 2 kontrole aplikacji. Pierwsze 4 żądania zakończyły się przed uploadem: Cloudflare zwrócił główny moduł jako multipartowy tekst bez filename. Jednym dodatkowym odczytem potwierdzono pełny stary SHA; parser przyjmuje teraz tekst i File, co zweryfikowano lokalnie również na rzeczywistej odpowiedzi. Kontynuacja nie powtarzała sprawdzonych operacji i zachowała wspólny limit. Artefakt modułu pozostał identyczny.

Wartość id odpowiedzi upload jest nazwą skryptu, a nie UUID wersji; dowód rozróżnia te pola. Test normalnej aplikacji A/B uruchomiono po wdrożeniu. Bazowy odczyt potwierdził 1 dotychczasowe konto. [A/B zatrzymano przed treścią](evidence/ordinary-application-ab-attempt-20261207.json): po poprawnym zwrocie credential Apple kontrola jego stanu zgłosiła -7084; klient nie uzyskał sesji, a odczyt serwera nadal pokazał 1 konto właściciela. Nie ponawiano logowania ani nie zapisywano profili/wiadomości. Nie jest to dowód błędu nowych budżetów ani odbiór A/B.
