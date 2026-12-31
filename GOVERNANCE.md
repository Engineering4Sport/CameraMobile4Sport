# Governance — Engineering4Sport, Engineering4Volleyball & GoGoShawk Lab

> **Uwaga GitHub:** Plik `GOVERNANCE.md` nie jest domyślnie dziedziczony przez GitHub z organizacyjnego repozytorium `.github`. W ekosystemie Engineering4Sport jest utrzymywany i linkowany **jawnie** w repozytoriach.

## 1. Hierarchia ekosystemu i Single Source of Truth (SSoT)

`Engineering4Sport` → `Engineering4Volleyball` → `GoGoShawk Lab` (`https://github.com/The-GoGoShawk-Labs`) → `VolleyLive` (produkt) & `GoGoShawk` (społeczność).

- **Engineering4Sport** (*Engineering for Change*): parasol misyjny, właściciel bazowego frameworku `CameraMobile4Sport`, polityk licencyjnych, standardów uznawania wkładu oraz otwartego środowiska agentowego AI/MCP.
- **Engineering4Volleyball**: warstwa dyscyplinowa piłki siatkowej (specyfikacje modeli meczowych, CLA, współpraca z klubami i SZPS).
- **GoGoShawk Lab (`The-GoGoShawk-Labs`)**: laboratorium społecznościowe oparte na *Fab Charter* (otwarty dostęp, bezpieczeństwo, operacje, dzielenie wiedzy), rozwijające **VolleyLive** i otwarty hardware.
- **VolleyLive**: aplikacja ściśle siatkarska (siatkówka halowa i plażowa: sety, rotacje, integracje ligowe, IMOPEKSIS).
- **GoGoShawk**: ramię społecznościowe dla rodziców i młodych zawodników (kanał YouTube, edukacja, mikro-zadania „Prompt → Wynik”).
- **SSoT**: GitHub stanowi jedyne źródło prawdy dla kodu, plików CAD, licencji i wydań; Google Drive służy wyłącznie do prywatnych dokumentów operacyjnych i finansowych.

## 2. Granice architektury i kierunek zależności

Zależności są ściśle jednokierunkowe: **aplikacje dyscyplinowe zależą od frameworku `CameraMobile4Sport` (`cm4s_*`), nigdy odwrotnie**:

- `cm4s_core` (czysty Dart): `MatchStateContract`, `ScoreboardOverlayContract`, `StreamSessionConfig`, `OfflineEventQueue`.
- `cm4s_streaming`: kamera, enkoder RTMP/RTMPS, lokalny zapis MP4, P2P (WebSocket + QR), YouTube Live OAuth 2.0 + PKCE (RFC 8252).
- `cm4s_ui_kit`: komponenty operatorskie Portrait/Landscape i tokeny wizualne bez logiki sportu i warstwy sieciowej.
- `VolleyLive`: wyłącznie domena siatkówki (halowa/plażowa), tablice wyników, rotacje, SZPS, UX zgodny z IMOPEKSIS.

### Ochrona przed Google Play *Repetitive Content*
- W `VolleyLive` nie utrzymuje się interfejsów ani logiki innych dyscyplin (koszykówki, piłki nożnej, sportu ogólnego).
- Każda przyszła aplikacja dyscyplinowa (np. `SoccerLive`) musi wnosić odrębną logikę gry, dedykowany UX i unikalne materiały sklepowe.

## 3. Model licencyjny (rozdział według artefaktu)

| Typ artefaktu | Licencja | Wymogi operacyjne |
| :--- | :--- | :--- |
| Kod aplikacji, framework, firmware, workflowy n8n/MCP | **Apache-2.0** (lub MIT) | Brak efektu wirusowego dla kodu; pełny tekst `LICENSE` w repozytorium. |
| Hardware, konstrukcje mechaniczne, CAD 3D, PCB (`hardware/`) | **CERN-OHL-S-2.0** | Silna wzajemność: wymagane `Complete Source` + eksporty otwarte **STEP** (CAD) i **PDF** (schematy PCB), wyodrębnienie `Available Components` w BOM, trwały adres `Source Location` utrzymywany **≥ 3 lata** od dystrybucji, nagłówki `SPDX-License-Identifier: CERN-OHL-S-2.0` oraz `CHANGELOG.md` z datą i opisem modyfikacji. |
| Dokumentacja, instrukcje i materiały edukacyjne (`docs/`) | **CC BY-SA 4.0** | Uznanie autorstwa i zachowanie otwartości pochodnych materiałów. |

## 4. Zgodność z IMOPEKSIS, SDT/RECIPE i ochroną małoletnich

- **IMOPEKSIS & nauka o motywacji (SDT, CLT, RECIPE, CLA):** zakaz *dark patterns*, sztucznych *streaków*, powiadomień FOMO i presyjnych rankingów młodych zawodników; podstawowa transmisja i neutralna tablica wyników w `VolleyLive` pozostają bezpłatne i otwarte.
- **Ochrona małoletnich i wizerunku:** przestrzeganie Standardów Ochrony Małoletnich, art. 81 PrAut (domyślnie szeroki kadr całego boiska, zgoda rodzica na zbliżenia i wywiady), polityki anty-sharentingowej oraz **Google Play Families Policy**.
- **Próg wieku cyfrowego:** jednolity bezpieczny próg **16 lat** (art. 8 RODO w Polsce) dla samodzielnych publikacji i profili zawodników (z monitorowaniem projektu UD492 — 15 lat).

## 5. AI, prywatność i polityka kluczy API

- **Edge-first (*privacy by design*) & EU AI Act:** surowe wideo z udziałem małoletnich nie opuszcza urządzenia ani sieci lokalnej bez podstawy prawnej; treści generowane przez AI są jawnie oznaczane.
- **Zakaz współdzielenia kont i kluczy API:** wolontariusze nie otrzymują surowych kluczy API komercyjnych dostawców; orkiestrator chmurowy jest finansowany z wydzielonego budżetu projektowego z twardymi limitami wydatków (*spend caps*), a mikro-zadania społecznościowe działają w modelu „Prompt → Wynik” na zanonimizowanych danych.

## 6. Standard pracy i uznawania wkładu

- **Conventional Commits:** `feat:`, `fix:`, `style:`, `refactor:`, `perf:`, `docs:`, `chore:`, `ci:`, `build:` oraz sprzętowe `hardware:`, `cad:`.
- **Migracja repozytorium GitHub:** po przemianowaniu `The-GoGoShawk-Labs/CameraMobile4Sport` → `The-GoGoShawk-Labs/VolleyLive` **nie wolno** tworzyć nowego repozytorium o nazwie `CameraMobile4Sport` w organizacji `The-GoGoShawk-Labs` (zrywa przekierowania). Framework `CameraMobile4Sport` należy utrzymywać wyłącznie w nadrzędnej organizacji `Engineering4Sport`.
- **Uznawanie wkładu (także pozakodowego):** `CITATION.cff` (v1.2.0), **All Contributors** oraz weryfikowalne odznaki **Open Badges 3.0** (W3C VC).
