# GT7 Race Tactician — guida al progetto

App Flutter (Android-first) che legge la telemetria UDP di Gran Turismo 7 e
fornisce al pilota, in tempo reale, consumi, tempi medi e strategia di sosta.

> **Leggi anche `docs/implementation_plan.md`** prima di modificare la logica di
> gara: contiene le decisioni prese, gli step già fatti e cosa resta aperto.

## Regola sull'interfaccia

**L'aspetto dell'app non deve cambiare.** Impaginazione, numero e posizione dei
widget, font, colori ed etichette sono frutto di settimane di messa a punto.

Il vincolo è sul **risultato visivo**, non sul codice: aggiornare getter,
parametri e logica di lettura dentro un widget è legittimo, e necessario quando
cambia il modello di calcolo. A non dover cambiare è ciò che il pilota vede.
Garantiscilo con un test sull'output (esempio: `test/fuel_stop_box_test.dart`),
non lasciando il file intatto.

## Struttura

Monorepo: app Flutter alla radice, logica riusabile in `packages/`.

| Percorso | Ruolo | Dipendenze |
| --- | --- | --- |
| `lib/` | Shell app, runtime controller, UI dashboard | tutti i package |
| `packages/gt7_telemetry` | Trasporto UDP, decrypt, parsing, filtro pacchetti | Dart puro |
| `packages/ps_discovery` | Discovery LAN e handshake PlayStation | Dart puro |
| `packages/gt7_domain` | Modello di gara, consumi, previsioni stint | **Dart puro, nessuna dipendenza** |
| `packages/gt7_design_system` | Tema, colori, widget primitivi | Flutter |

`gt7_domain` non conosce né Flutter né la telemetria: è testabile con `dart test`
puro e va tenuto così.

## Flusso dei dati

```
UDP :33740                     Gt7TelemetryClient
   │                                  │
   ▼                                  ▼
Gt7PacketCodec ──► Gt7TelemetryPacket ──► RaceTelemetryProcessor
 (decrypt+parse)                          (lib/app/telemetry/)
                                              │
                    ┌─────────────────────────┼──────────────────────────┐
                    │ delta metri             │ rilevamento box          │ lap history
                    ▼                         ▼                          ▼
                              Race  (packages/gt7_domain)
                                │
              ┌─────────────────┼──────────────────┐
              ▼                 ▼                  ▼
        RaceOdometer   FuelConsumptionModel   StintPlanner
       (metri, giro,      (litri/metro,        (giro del pit,
        trackLength)     finestra mobile)      stint, refuel)
                                │
                                ▼
                     RaceViewState ──► widget dashboard
```

`RaceTelemetryProcessor` è il solo punto in cui un `Gt7TelemetryPacket` viene
tradotto in aggiornamenti di dominio. Il controller (`AppRuntimeController`) si
occupa solo di connessione, ciclo di vita, logging e pubblicazione dello stato.

## Principi da rispettare

**La distanza è l'unica verità.** Consumi, autonomia, stint e giro della sosta
si calcolano in metri e si convertono in numeri di giro solo per la UI. Non
reintrodurre medie "per giro": la sosta ai box non avviene a fine giro (nei log
reali cade 21 m *dopo* il traguardo) e ogni modello per-giro sbaglia.

**`RaceOdometer` è la sola sorgente della distanza.** Non duplicare contatori di
metri nel controller o nei widget.

**La lunghezza pista non è nella telemetria.** Viene derivata dal primo giro
pulito osservato dall'inizio alla fine, scartando i giri con sosta. Un giro
osservato solo in parte misura sempre *più corto* del vero, mai più lungo: per
questo un giro pulito successivo più lungo del 5% sostituisce il riferimento.

**Il pilota legge numeri di giro.** La formula è
`giro sosta = giri completati + floor((metri nel giro + autonomia) / lunghezza giro)`.

**Condizioni variabili.** Consumi e tempi sul giro usano una finestra mobile
(default 5 giri) così che pioggia o pista che si asciuga si riflettano in fretta.

**`timeOfDayMs` è inaffidabile** (orologio di gioco accelerato). Per i tempi usa
`packetId`, che avanza a 60 Hz fissi. Vedi `docs/distance_calculation.md`.

## Rilevamento box

GT7 non dice se l'auto è ai box. Si inferisce, in ordine di affidabilità:

1. **carburante in aumento** — accade solo durante il rifornimento;
2. **auto ferma** dopo il via (~1,5 s sotto 1 km/h);
3. **velocità costante e bassa** (~2 s, 20–90 km/h) — limitatore pit lane.

Prima del via la partenza lanciata è anch'essa a velocità costante: il segnale 3
è quindi soppresso finché `currentLap < 1` e nei primi 500 m del giro 1.
Verificato sui log: prima del traguardo GT7 riporta `currentLap = 0` e l'auto
percorre 70–150 m a 112–156 km/h.

## Comandi

```powershell
flutter pub get
flutter analyze
flutter test --concurrency=1
```

Test dei package (Dart puro, più rapidi):

```powershell
Push-Location packages\gt7_domain; dart test; Pop-Location
Push-Location packages\gt7_telemetry; dart test; Pop-Location
```

`--concurrency=1` evita conflitti di copia file sotto `build\test_cache` su
Windows.

### Attenzione: `dart run` dalla radice non funziona

Il build hook di `objective_c` (dipendenza transitiva) fallisce su Windows. Gli
script di analisi vanno eseguiti dalla cartella del package Dart puro:

```powershell
Push-Location packages\gt7_telemetry
dart run tool/analyze_log.dart ../../samplelogs/high_speedring_2.gt7log
dart run tool/analyze_start.dart ../../samplelogs/high_speedring_2.gt7log
Pop-Location
```

## Log di esempio

`samplelogs/*.gt7log` sono catture UDP grezze (non decifrate) di sessioni reali.
Formato: timestamp `int64` big-endian in microsecondi, lunghezza `uint16`
big-endian, payload cifrato.

**Possono essere incompleti**: sessione iniziata a metà, troncata, o vuota
(`session_1782834387699472.gt7log` è a 0 byte). I test devono verificare
invarianti e plausibilità, mai valori esatti di fine gara.

| Log | Contenuto utile |
| --- | --- |
| `high_speedring_2` | 8 giri da 4322 m, **un rifornimento al giro 8 a 21 m dal traguardo** |
| `session_1782835674099836` | 11 giri da 5340 m, nessuna sosta |
| `session_1782834387699472` | vuoto — caso limite |

## Stato dei test

`test/runtime_shell_test.dart` ha 8 test rossi **preesistenti**: cercano
etichette UI ("Search PS", "LAST") rimosse da rinomine precedenti. Non sono
correlati alla logica di gara.

## Lingua

L'utente scrive in italiano; il codice, i commenti e i nomi sono in inglese.
