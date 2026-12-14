# UI-08 — panel boczny Echoes

Zakres uzgodniony 14 grudnia 2026: menu ☰ w lewym górnym rogu, informacje ogólne poza Kontem, przyszły kontakt do pomocy.

1. Dodać wysuwany panel w istniejącym kontenerze nawigacji, bez przebudowy sesji/mapy. Zamknięcie przyciskiem, dotknięciem tła i przejściem aplikacji w tło; uwzględnić Reduce Motion i dostępność.
2. Przenieść istniejące informacje o prywatności, zasady społeczności i licencje mapy na osobne ekrany menu. Dodać Pomoc i kontakt oraz O aplikacji. Używać rzeczywistego opcjonalnego supportURL; bez wymyślania adresu wsparcia lub zatwierdzonej polityki prawnej.
3. W Koncie zachować profil, widoczność/duszka, Muzykę, blokady oraz zarządzanie danymi/usuwanie. Informacje ogólne nie mają się tam powtarzać.
4. Zastąpić stały pasek podpisów mapy krótką atrybucją początkową (5 s), z dalszym dostępem przez menu i istniejącą informację MapLibre. Pełne licencje zachować w pakiecie. Nie zmieniać dostawcy ani dodawać oznaczeń Apple Maps.
5. Zweryfikować menu, wszystkie ekrany, dostęp do zarządzania kontem i powrót z tła; sprawdzić kompilacje Debug/Release. Udokumentować wyniki, zachować niezależne zmiany właściciela, commit i push.

Backend, CloudKit, uprawnienia, sekrety, zbieranie danych i płatne usługi są poza zakresem. Adres wsparcia i pełne dokumenty publikacyjne pozostają do dostarczenia przed wydaniem.
