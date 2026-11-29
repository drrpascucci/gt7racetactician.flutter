# Piano di test — gara di durata a tempo

Scenario: gara a tempo (es. 30'), che termina al **primo traguardo tagliato dopo
lo scadere del tempo**. Il numero di giri non è noto a priori: va stimato, e da
quella stima dipendono distanza finale, numero di soste, giro di sosta e litri.

## 1. Cosa fa oggi l'app (stato al merge `fefd574`)

| Punto | Codice | Problema |
| --- | --- | --- |
| Tempo trascorso per il planner | `Race.elapsedTimeMs()` = somma dei giri **completati** | Esclude il giro in corso: il tempo residuo è sovrastimato fino a un giro intero e salta a ogni traguardo |
| Tempo trascorso per la UI (`TIME REMAINING`) | `DateTime.now()` dal primo pacchetto con `currentLap > 0` | Orologio da parete: sbaglia in pausa, con il gioco in replay e con i replay a 2×. Va usato `packetId` (60 Hz), come per i tempi giro |
| Distanza finale | `StintPlanner._remainingMeters`: `ceil(tempoResiduo / giroMedio) * lunghezzaPista` | Conta giri interi **dalla posizione attuale**, non dal traguardo: il punto d'arrivo non cade sulla linea e `finishMeters` oscilla dentro il giro |
| Tempo perso ai box | non considerato nel tempo residuo | Ogni sosta (≈ `pitLaneTime` + rifornimento) toglie tempo e quindi distanza: si stimano giri e carburante in eccesso |
| Confine del giro | nessuna isteresi | Se il tempo scade vicino a un passaggio sul traguardo, la stima salta fra N e N+1 giri: la sosta e i litri sfarfallano |
| Leader | non gestito | La gara finisce quando il **leader** taglia il traguardo dopo lo scadere. Un pilota doppiato fa un giro in meno. La telemetria non riporta la posizione del leader |

## 2. Modello da adottare (ipotesi da validare con i test)

1. **Orologio di gara** = `(packetId − packetId al via) / 60`, dove il via è il
   primo passaggio sulla linea con `currentLap = 1` (il rodaggio della partenza
   lanciata è escluso, come per le distanze). Comprende soste e giro in corso.
2. **Traguardo finale** in metri dalla linea di partenza:
   `giroFinale = giriCompletati + ceil((tempoResiduo − tempoSosteFuture) / giroMedio + frazioneGiroInCorso)`,
   poi `finishMeters = giroFinale * lunghezzaPista`. Cade sempre su una linea.
3. **Tempo delle soste future** = soste ancora previste × (`pitLaneTime` +
   litri / portata di rifornimento). Il calcolo è circolare (soste ↔ distanza):
   si itera finché il numero di soste non cambia (2–3 iterazioni bastano).
4. **Caso peggiore per il carburante**: se il tempo scade entro una soglia
   (es. 15% di un giro) da un passaggio sul traguardo, si pianifica il
   carburante per il giro in più. Meglio un litro in più che restare a secco.
5. **Latch** come per le gare a giri: dentro un giro il giro finale può solo
   aumentare (più carburante), il giro di sosta solo anticipare.
6. Il **giro medio** usa la finestra mobile esistente, ma **senza i giri con
   sosta** (gonfierebbero la media e farebbero sottostimare i giri).
7. Pre-gara: prima del primo giro pulito non c'è giro medio → `UPDATING`,
   niente valori segnaposto (regola già in vigore).

## 3. Test di dominio (`packages/gt7_domain`, `dart test`)

Valori costruiti a mano, deterministici. Pista 3000 m, giro 100 s, 0,005 L/m
(15 L/giro), serbatoio 100 L, sosta 40 s, salvo dove indicato.

| # | Caso | Atteso |
| --- | --- | --- |
| D1 | 30', giro da 95 s, nessun giro fatto, nessuna sosta necessaria | 1800/95 = 18,95 → il tempo scade durante il giro 19 → **19 giri**, `finishMeters` = 57 000 m |
| D2 | Tempo residuo 450 s a metà giro (1500 m nel giro) | giri residui = ceil(450/100 + 0,5) = 5 → giro finale = completati + 5, sulla linea |
| D3 | `finishMeters` costante mentre l'auto avanza nel giro a passo costante | Nessuna variazione fra 0 m e 2999 m del giro (oggi varia) |
| D4 | Il tempo scade a 1 s da un passaggio sul traguardo | Carburante pianificato per il giro extra (caso peggiore) |
| D5 | Una sosta necessaria, 40 s di box | Rispetto a D1 un giro in meno se 40 s fanno perdere il passaggio |
| D6 | Iterazione soste↔distanza | Converge: con 2 soste lo stint plan non oscilla fra 1 e 2 soste |
| D7 | Giro con sosta nella finestra media | Escluso dal giro medio |
| D8 | Tempo scaduto, giro in corso | Giro finale = giro in corso; nessuna nuova sosta proposta; `STAY OUT` |
| D9 | Tempo scaduto e carburante insufficiente per chiudere il giro | `BOX` (unico caso in cui ha senso fermarsi) |
| D10 | Pioggia: giri che rallentano da 100 a 120 s | Giro finale diminuisce, la sosta può slittare in avanti solo al giro successivo (latch) |
| D11 | Giro medio non ancora disponibile | Piano vuoto → UI `UPDATING` |
| D12 | Riserva mezzo giro e litri a fine rifornimento | Stesse regole delle gare a giri (`pitLineReserveLaps`, `refuelTargetLitres`) applicate al giro finale stimato |
| D13 | Regressione gare a giri | Tutti i test attuali (`pit_stop_plan_test`, `race_domain_test`) invariati |

## 4. Test sui replay registrati (app, `flutter test`)

Non abbiamo una gara a tempo registrata, ma i log di Le Mans sono telemetria
reale: rigiocandoli con `raceType = timeRace` la fisica è vera e la fine gara
è "virtuale". Nuovo test `test/timed_race_replay_test.dart` (saltato se manca
la registrazione, come `le_mans_next_stop_replay_test.dart`).

| # | Log / configurazione | Verifiche |
| --- | --- | --- |
| R1 | Le Mans 2 con durata 20' | Orologio da `packetId` coerente con la somma dei tempi giro (± 0,5 s) |
| R2 | stesso | `finishMeters` sempre multiplo della lunghezza pista dopo il giro 1 |
| R3 | stesso | Giro finale stimato non cambia più di ±1 in tutta la gara e mai dentro un giro |
| R4 | stesso | Nessun `-1`, nessuno sfarfallio del riquadro NEXT STOP (come per le gare a giri) |
| R5 | stesso | Ai box: un solo totale litri stabile, sufficiente a raggiungere il traguardo stimato + mezzo giro |
| R6 | Le Mans 1 con durata 25' | Giro finale atteso = primo traguardo dopo i 25' calcolato offline sul log |
| R7 | Log vuoto | Nessun crash, `UPDATING` |
| R8 | Replay a 2× sull'emulatore | `TIME REMAINING` scorre al doppio, coerente con l'orologio di gioco e non con quello del telefono |

Per R6 serve uno strumento: `tool/analyze_log.dart --time-limit 25m` che stampi,
dal log, il primo passaggio sul traguardo dopo lo scadere (riferimento "vero").

## 5. Test UI (aspetto invariato)

- `RemainingRaceBox` in modalità tempo: `30m`, `59s`, bandiera a scadenza —
  test sull'output come `fuel_stop_box_test.dart`.
- Banner di giro: `NNm REMAINING` / `TIME EXPIRED`, mai in corsia box.
- `RaceProgressBar`: la fine barra è il traguardo stimato; deve muoversi solo a
  scatti di un giro, mai in modo continuo.
- Portrait e landscape: stesse verifiche dei test esistenti.

## 6. Prova in gara reale

Gara personalizzata in GT7 con durata a tempo, abbastanza lunga da richiedere
almeno una sosta (consumo carburante alto, es. ×3–×5).

1. Config app: `Time race`, durata uguale a quella del gioco, `pitLaneTime`
   misurato in una sosta di prova.
2. Relay acceso (`--ps <ip della PS>`): la sessione resta in `recordings/` e
   diventa il primo log di gara a tempo per i test R1–R8.
3. Durante la gara annotare: giro di sosta proposto, litri mostrati ai box,
   giro finale mostrato dalla barra a 10', 20' e all'ultimo giro.
4. A fine gara confrontare con la realtà: giro finale effettivo, carburante
   residuo al traguardo (obiettivo: > 0 e < 1 giro di carburante).
5. Ripetere con una sosta volutamente anticipata (usura gomme): i litri ai box
   devono adattarsi alla posizione reale.

Criteri di successo: carburante residuo fra mezzo giro e un giro, giro finale
stimato corretto dall'ultimo terzo di gara, nessun banner in corsia box, nessun
valore segnaposto.

## 7. Ordine di lavoro proposto

Step 1–5 fatti (vedi sotto); resta il 6.

1. Orologio di gara da `packetId` (dominio + UI) e test D2/D3/R1.
2. Traguardo sulla linea e giro medio senza soste (D1, D7, R2, R6).
3. Tempo delle soste e iterazione (D5, D6).
4. Caso peggiore e latch (D4, D10, R3, R4).
5. Fine gara a tempo scaduto (D8, D9).
6. Gara reale e nuovo log di riferimento.

## Avanzamento

- **Step 1 fatto** (branch `feature/gara-a-tempo`):
  - `Race.raceClockMs` è la somma dei tempi giro, giro in corso compreso, tutti calcolati da `packetId`.
  - Il planner e `TIME REMAINING` usano questo orologio, non più quello del telefono.
  - Il traguardo stimato cade sempre su una linea.
  - Test: D1, D2, D3, D8, D11 in `packages/gt7_domain/test/timed_race_test.dart`, e R1, R2, R3 in `test/timed_race_replay_test.dart`.
- **Step 2 e 3 fatti:**
  - Il giro medio esclude i giri con sosta (`Race.pitLaps`). Una sosta che attraversa il traguardo marca entrambi i giri.
  - Ogni sosta futura toglie tempo alla gara (`StintPlanner(pitStopTimeMs:)`). Il planner prende il numero minimo di soste che copre la distanza rimasta, una volta tolto il loro tempo.
  - Della sosta in corso conta solo la parte che resta (`stopUnderWayMs`).
  - Il tempo di una sosta è misurato sull'ultima sosta fatta (giri con sosta meno altrettanti giri puliti). Prima della prima sosta si usa il `pitLaneTime` impostato.
  - Test: D5, D6, D7, misura della perdita in `timed_race_test.dart`.
- **Replay** (`test/timed_race_replay_test.dart`, `pitLaneTime` 90 s):
  - **Le Mans 1 come gara di 25':** bandiera a fine giro 7, stima giusta dal giro 2.
  - **Le Mans 2 come gara di 20':** bandiera a fine giro 5, quello della sosta, stima giusta dal giro 2.
  - **Le Mans 1 come gara di 24':** il tempo scade 10 s prima del traguardo del giro 7 e la stima oscilla fra 6 e 7. Il test è saltato fino allo step 4.
- **Step 4 fatto:**
  - **Margine sul traguardo** (`flagMarginLaps` = 0,05 giri, circa 12 s a Le Mans): se il tempo scade così vicino a una linea, si pianifica il giro dopo. 0,15 giri era troppo: nella seconda gara a 20' prevedeva un giro in più per tutta la gara.
  - **Blocco anti-oscillazione:** dentro un giro la bandiera può solo spostarsi più avanti. Al giro nuovo può tornare indietro solo se lo scadere è lontano dalla linea più del doppio del margine.
  - **Posizione nel giro misurata col tempo** sui giri senza sosta: a Le Mans la quota di metri percorsi non segue la quota di tempo (rettilinei e chicane) e faceva oscillare la stima dentro il giro. Sui giri con sosta resta la posizione in metri.
  - **Sosta in corso:** conta la perdita già subita, cioè il tempo passato in corsia meno il tempo che un giro in gara impiegherebbe sulla stessa distanza.
  - **Le Mans 1 come gara di 24'** (il tempo scade 10 s prima della linea del giro 7): giro 6 fino alla sosta, poi giro 7 per prudenza, poi giro 6 allo scadere. Mai meno del vero, nessun andirivieni.
  - Test: D4, D10, isteresi, frazione del giro a tempo.
- **Step 5 fatto:**
  - **Tempo scaduto:** il giro in corso è l'ultimo. STAY OUT se il carburante basta (D8), BOX se non basta (D9).
  - **Dopo la bandiera** (un giro iniziato a tempo già scaduto) la gara è chiusa: nessuna distanza residua, nessuna sosta, traguardo fermo sulla linea appena tagliata. Il riquadro NEXT STOP mostra UPDATING, come dopo la bandiera di una gara a giri.
  - **Correzione valida anche per le gare a giri:** con un'auto che non arriva nemmeno al traguardo del giro in corso, il giro di sosta proposto era quello precedente (il riquadro avrebbe mostrato "L 4" al giro 5). Ora è il giro in corso, quindi BOX.
  - Replay: nel giro dopo la bandiera la gara risulta chiusa su tutte e tre le simulazioni.
- **Attenzione al `pitLaneTime`:** il default di 30 s è troppo basso per Le Mans, dove una sosta con rifornimento costa circa 90 s. Finché non c'è una sosta misurata, la stima vale quanto il valore impostato.

## Gara reale (step 6) — 29/11/2026

Le Mans, 30', BMW M Hybrid V8, cambiata al 100%, `pitLaneTime` 90 s.
Registrazione tagliata al solo tratto di gara:
`samplelogs/le_mans_30min_time_race.gt7log` (via `tool/trim_log.dart`).

| Giro | App | Realtà |
| --- | --- | --- |
| 2 | sosta a fine giro 3, bandiera a fine giro 8 | bandiera a fine giro 8 (giro 8 iniziato a 27'39") |
| 3 | BOX (51 L a bordo) | sosta |
| box 1 | 70 L, barra P 70L | rifornito a 71 L |
| 5 | BOX (46 L) | sosta |
| box 2 | 83 L, barra P 83L | rifornito a 86 L |
| 7–8 | STAY OUT, 0 soste | — |
| dopo la bandiera | gara chiusa, UPDATING | giro di rientro |

- **Carburante all'arrivo:** 15,8 L. Con gli 83 L richiesti sarebbero stati circa 13 L, poco più del mezzo giro di riserva (circa 11,75 L).
- **Consumo:** circa 23,5 L al giro. **Portata del rifornimento:** circa 3 L/s, misurata su entrambe le soste.
- **Nessun banner in corsia box.**
- **Problemi segnalati dal pilota e verificati sul replay** (corretti, vedi `test/le_mans_30min_next_stop_test.dart`):
  - **STOPS REMAINING mostrava 1 prima della prima di due soste.** Il conteggio ignorava le riserve. Ora è il numero di soste del piano.
  - **BOX appena usciti dalla prima sosta**, anche con 71 L a bordo. Le cause erano due:
    - il blocco anti-sfarfallio aveva memorizzato la sosta in corso;
    - il consumo veniva misurato su 150 m di ripartenza dai box.

    Ora il blocco non vale in corsia box e il consumo tiene quello di prima della sosta per un giro.
  - **BOX e STAY OUT alternati** nel primo chilometro dopo la seconda sosta: stessa causa.
  - **Soste con circa un giro di carburante residuo:** è l'effetto della riserva di mezzo giro, che ha anche imposto una seconda sosta. La riserva è ora configurabile (Settings → Race → Reserve, default 50%).
  - **UPDATING negli ultimi metri prima della bandiera:** l'auto era oltre la lunghezza pista misurata. Ora il riquadro resta su STAY OUT.
- **Prima del test:** la PS aveva cambiato IP (DHCP). Va fatta sempre l'autodiscovery prima di avviare il relay.

## Verifica dell'orologio con il video — 29/11/2026

Gara a tempo di 10' (pista da circa 63 s), registrata insieme dal relay
(`recordings/session_20261129_175924.gt7log`) e dalla funzione di registrazione
della PS (video a 59,94 fps). Dati della telemetria con
`tool/analyze_clock.dart`.

Il HUD di GT7 mostra il tempo di gara trascorso in basso a sinistra (al
millesimo) e il tempo residuo in alto al centro.

| Momento | Timer GT7 a schermo | Somma tempi giro del gioco | Tick dal giro 0 → 1 |
| --- | --- | --- | --- |
| Giro 1 → 2 | fra 1:04,150 e 1:04,250 | 1:04,20 | 1:06,23 |
| Scadenza del tempo | 10:00,0: compare "ULTIMO GIRO" | — | — |
| Giro 10 → 11 (bandiera) | ultimo valore 10:28,683, poi la scena d'arrivo | 10:28,74 | 10:30,78 |

Conclusioni:

- **Il timer di GT7 è la somma dei tempi giro ufficiali** (`lastLapTimeMs`).
  Parte con il cronometro del giro 1, non quando `currentLap` passa a 1: qui
  2,03 s dopo, a High Speed Ring 1,96 s, a Le Mans 0,15 s.
- **Scorre in tempo di gioco**, cioè a `packetId` / 60, non in tempo reale.
- **`Race.raceClockMs` è quindi già corretto** dal primo traguardo in poi:
  giri completati con i tempi del gioco, giro in corso con i tick. Durante il
  giro 1 è avanti dello scarto (fino a 2 s), che al traguardo si corregge.
  Contare tutto in tick dal cambio di giro, come ipotizzato prima della
  verifica, avrebbe lasciato l'orologio avanti di 2 s per tutta la gara: meno
  tempo residuo, rischio di prevedere un giro in meno e di caricare poco
  carburante.
- **Fine gara confermata:** la bandiera cade al primo traguardo dopo 10:00
  (giro 10 iniziato a 9:25,75, giro 11 a 10:28,74).

## Limiti noti

- La posizione del leader non è in telemetria: se il pilota è doppiato la gara
  finisce un giro prima della stima (il carburante avanza, nessun rischio).
- La portata del rifornimento GT7 è di circa 3 L/s (misurata sulla gara del 29/11), ma il tempo di sosta usa ancora solo `pitLaneTime` o la perdita misurata.
