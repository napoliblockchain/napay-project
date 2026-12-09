# SIP-046 - Backoffice Napay su Cloudflare Workers

- Stato: IN_PROGRESS
- Area: Architettura / Backoffice / Migrazione
- Repo: `napay-project`, `napay`; futuro workspace Workers da definire
- Branch target: `feature/napay-workers-foundation`; sviluppo su worktree dedicati
- Segnalato: 2026-12-03

## Contesto e decisione utente

Conclusa la demo, l'utente autorizza documentazione e sviluppo della migrazione
Napay a Workers. Il backoffice corrente e Yii2/PHP con MySQL; non si tratta di
trasferire immutato il container. Target: riscrittura TypeScript progressiva,
conservando comportamento, dati, contratti e interfaccia Tabler. La versione PHP
rimane utilizzabile fino a collaudo e cutover autorizzato. Nessuna scadenza demo
usata come motivo per saltare verifiche. Fidelity e progetto distinto.

## Perimetro

Backoffice e API Napay, inclusi autenticazione, soci/associazione, quote e pagamenti,
merchant/negozi/operatori/POS, amministrazione, audit, documenti legali e notifiche.
Ogni area richiede inventario dei casi reali, non un porting automatico dei nomi.
La matrice dettagliata delle funzioni e affidata a CLA; questa SIP non attesta
inventario completato o equivalenza gia raggiunta.

Esclusi dal trasferimento automatico: Besu, BTCPay, database, wallet con chiavi,
indexer/daemon, backup e servizi persistenti. Il POS e un consumer da mantenere
compatibile, non una seconda riscrittura implicita. Certificazione BlockCert
ha contratto separato. I miglioramenti wallet autorizzati sono prerequisiti
indipendenti, non prova che il wallet sia gia pronto per Workers.

## Architettura obiettivo

- UI Tabler e asset servibili dal nuovo progetto; preservare lingua, navigazione,
  accessibilita, mobile/PWA e funzioni reali. Framework frontend da scegliere
  dopo inventario, non requisito di riscrittura completa della UI.
- API/backend TypeScript su Workers con separazione autenticazione, dominio,
  storage e adapter esterni; non copiare il runtime Yii2 in WebAssembly come
  scorciatoia di produzione.
- Database inizialmente MySQL di riferimento: valutare Hyperdrive oppure adapter
  HTTPS verso backend legacy protetto. Decisione trasporto dopo prova locale e
  revisione rete; niente aperture pubbliche3306 o riuso credenziali root.
- D1 NON scelto come database produzione: SQLite non e sostituzione trasparente
  di MySQL. Un cambio motore richiede SIP/migrazione e riconciliazione separati.
- Sessioni, revoca, rate limiting, aperture POS e lock non possono dipendere
  dall'istanza Worker o da FileMutex/FileCache. Storage autorevole e consistente,
  vincoli/transazioni o Durable Objects da valutare con gare riproducibili.
  KV non usato come unica autorita per revoca immediata o saldi.
- Lavori asincroni: code/cron con idempotenza e retry espliciti da progettare.
  Nessun processo infinito, dump DB o backup GPG trasferito automaticamente.
- Allegati/documenti: storage e autorizzazione da progettare prima di migrare;
  nessun bucket pubblico di default. PDF/export pesanti con limiti e prove,
  anche mantenendo temporaneamente un servizio legacy dedicato.

## Invarianti da preservare

1. Utenti, associazioni PF/PG, ruoli e ownership attuali; nessuna auto-elevazione
   inventata. Il solo possesso di un ID o di un menu non autorizza il record.
2. Password/sessioni/reset/email, consenso legale e disattivazione con revoca:
   definire compatibilita dei formati, migrazione e test prima del nuovo login.
   Non resettare password o imporre un nuovo identity provider per comodita.
3. Contratti POS e webhook: URL, payload, token, codici errore, tempi/scadenze,
   aperture esclusive, idempotenza, firme e protezione dai retry concorrenti.
4. Importi senza floating point, saldi/stati e contabilita riconciliati. Una
   sola autorita di scrittura per flusso durante il passaggio, mai dual write
   non coordinato fra PHP e Worker.
5. Origini/domains da preservare; in particolare wallet e IndexedDB non devono
   perdere accesso alle chiavi per un cambio dominio. Non cambiare chain/token.
6. Nessun seed/password/chiave/token in log, browser console, URL o telemetria.
   Hash della transazione e metadati operativi non sono firme di provenienza.

## Sequenza e confini

### W0 - Baseline sicurezza wallet

Applicare le salvaguardie di logging gia documentate privatamente, con test
sintetici e senza leggere/distribuire log reali. Nessun cambiamento a firme,
seed, API o PIN in questo micro-step. Rilascio e verifica ambiente reale
richiedono autorizzazione distinta. Non ritardare W0 per completare Workers.

### W1 - Inventario e contratti

CLA censisce entrypoint, ruoli, dati, consumatori e dipendenze. Prima slice
candidata: lettura dei negozi autorizzati, subordinata ad auth reale corretta.
Selezionare formato sessioni, compatibilita password e trasporto dati con prove;
nessuna credenziale fixture presentata come login completo.

### W2 - Fondazione locale

Nuovo workspace/branch dedicato, TypeScript, runtime Wrangler locale, binding
locali isolati, test HTTP e controllo tipi. Health pubblico minimale e percorsi
protetti fail-closed. Configurazioni/fixture separate, nessun accesso DB o API
produzione. Piano porte/domains dopo verifica collisioni. Sorgente PHP intatto.

### W3 - Prima slice utilizzabile

Login/sessione, logout/revoca e lista negozi realmente autorizzati in ambiente
locale con dati sintetici o copia autorizzata. Confronto semantico con PHP,
attacchi cross-tenant e accesso diretto. Una risposta503 o un login finto non
soddisfano il criterio. Gate di review prima di ulteriori aree scrivibili.

### W4 - Funzioni per dominio

Portare per sezioni dati e UI, test equivalenti e migrazioni additive. Prima
read-only, poi scritture con vincoli, concorrenza, audit e rollback verificati.
POS/webhook/pagamenti richiedono suite contrattuale completa, non solo browser.
Non eliminare controller legacy finche servono o non e approvato il cutover.

### W5 - Staging e cutover

Budget e limiti risorse misurati; rete/egress, secrets, TLS, backup/restore,
provider policy e monitoraggio verificati. Deploy staging e dati autorizzati,
nessuna transazione reale automatica. Cutover per route/flusso con autorita di
scrittura unica, riconciliazione, rollback e osservazione. DNS/VPS/remoto e
provisioning Cloudflare soltanto dopo consenso esplicito, non con questa SIP.

## Criteri di accettazione

- Matrice funzionale e contratti verificabili prima del porting.
- Funzioni migrate equivalenti per ruolo, dati e consumer, con test positivi,
  negativi e concorrenti; disponibilita PHP durante la transizione.
- Nessun accesso anonimo/cross-tenant, leak credenziali o firma fuori perimetro.
- Nessun bootstrap/import involontario della sandbox o del DB attivo.
- Localhost riproducibile, segreti fuori Git, niente endpoint fixture produzione.
- Migrazione/cutover/rollback documentati e provati senza duplicare movimenti.
- Dati reali preservati, costi e limiti runtime misurati, nessuna promessa di
  risparmio o eliminazione VPS senza una verifica dei carichi persistenti.

## Rischi e decisioni aperte

Compatibilita hash password, storage sessioni/revoche, rete MySQL, lock concorrenti,
mail/provider, file/PDF/export, quote/cron, privacy e custodia dati. Durata sessioni,
regole ruoli e scadenze non vanno cambiate tacitamente. Budget e account Cloudflare
non ancora scelti/provisionati. La distribuzione della UI non protegge da sola
un server o supply chain compromessi; test CSP e dipendenze restano necessari.

## Fonti e verifica

Fonti ufficiali consultate il2026-12-03:
- https://developers.cloudflare.com/workers/languages/
- https://developers.cloudflare.com/hyperdrive/examples/connect-to-mysql/
- https://developers.cloudflare.com/durable-objects/concepts/what-are-durable-objects/
- https://developers.cloudflare.com/workers/platform/limits/

Stato iniziale: documentazione autorizzata, W0 in implementazione su worktree
separato. Worker/backoffice nuovo NON ancora implementato o distribuito.
Evidenze/test W0 nella documentazione privata di sicurezza; questa SIP pubblica
non riproduce dettagli di problemi non ancora rimediati negli ambienti reali.

## Avanzamento 2026-12-03

W0 implementato e testato localmente nel ramo wallet dedicato, review richiesta:
267 controlli sicurezza/PWA e38 passwordHTTP, lint/diff corretti. Non e rilascio
in produzione o completamento della firma nel browser; gate operativo distinto.

W1 consegnato da CLA: matrice del backoffice su main42b22ee3, sola lettura, nessun
test eseguito dal reviewer durante inventario. Verifiche mirate COD sui riferimenti
sessione/ID e login/export. Prima slice confermata come candidata: stores/index,
non stores/view (puo chiamare integrazioni esterne).

Aggiungere al gate W2/W3: link record dipendenti dalla sessione PHP e compatibilita
navigazione/rollback; comportamento di lock MySQL legati alla connessione con il
pooling scelto; costo/compatibilita hash password, limiti login e revoca prima di
esporre nuove credenziali/sessioni. Non trasferire al client segreti della sessione
PHP per rendere compatibili gli ID. Nessun nuovo schema autenticazione scelto o
Worker distribuito da questo avanzamento.

## Contratto W2a - runtime locale prima di auth/dati (2026-12-03)

User autorizza COD a proseguire da solo, anche con riesame del lavoro assegnato
alla review. Il riesame W0 e COD sul proprio codice, NON review indipendente CLA.

Workspace iniziale `workers/backoffice` nel repo orchestratore, ramo
feature/napay-workers-foundation (worktree napay-workers-plan). Nessun nuovo
repo remoto o spostamento dei checkout PHP. TypeScript e toolchain Wrangler
pinned, confrontata con quella locale Fidelity ma senza importarne codice/dati.
Nessun framework UI, database o identity provider scelto da questo micro-step.

HTTP locale: GET/HEAD /healthz attesta soltanto runtime, non DB/integrations.
Namespace provvisorio /api/backoffice/v2: GET stores e POST/DELETE sessions
rispondono503 BACKOFFICE_NOT_READY, senza leggere/registrare credenziali,
creare sessioni, liste negozi o chiamare servizi. Metodi non previsti405,
rotte sconosciute404, nessun CORS permissivo/cookie/redirect. Nessun fallback
verso le rotte POS/webhook legacy. Query/header non possono inventare ruoli.

Config senza binding remoti, account ID, routes, migrations o cron; workers_dev
false e preview_urls false. Nessuno script npm deploy; build solo dry-run.
Test su Wrangler/workerd reale in container networknone, porta effimera interna,
HOME/state temporanei senza credenziali Cloudflare. Dev manuale su loopback
31571/inspector31572 solo dopo verifica disponibilita, niente proxy condiviso.
Non e dashboard usabile, non soddisfa W3 e non sostituisce PHP. Contratto login,
compatibilita hash/sessioni/ID e scelta trasporto dati restano gate successivi.

### Esito W2a e riesame W0, 2026-12-03

W2a implementata in workers/backoffice: toolchain pinned, lockfile, immagine
Node con CA, runner isolato e README riproducibile. Typecheck e build dry-run
verdi;13 scenari verificati su Wrangler/workerd reale (Node conta14 includendo
il parent). Audit npm0 vulnerabilita note, non equivalente ad audit OS/immagine.
Runner ripetuto offline senza credenziali Cloudflare, DB, porte host o gateway.
Prima esecuzione non riuscita per toolchain nativa mancante; successiva per
CA assenti nella base slim. Corretto packaging/installazione, mai bypass TLS.

Il riepilogo W0 precedente e storico: il riesame COD porta la suite finale a
293 controlli, piu38 password HTTP. Dettagli di sicurezza nella SIP privata045;
nessuna approvazione indipendente attribuita a CLA assente fino a sabato.

Delta W0/W2a ancora non committati o distribuiti. Main invariati. Nessun login,
accesso dati o dashboard utilizzabile: auth/sessioni/revoca/throttling e trasporto
MySQL/ID sono il prossimo gate. Nessun provisioning o cutover Cloudflare.

## Contratto W2b - compatibilita password prima del login (2026-12-04)

Prova isolata, non endpoint autenticazione: generare fixture sintetiche con
Security Yii/PHP esistente e confrontare bcrypt su Wrangler/workerd reale.
Nessun hash o account reale letto. bcryptjs3.0.3 pinned come sola dipendenza dev,
nessun algoritmo crittografico proprietario o costo ridotto per velocizzare.
Codice prova solo in test/, escluso dall'entrypoint pubblico src/index.ts.

Matrice: password ASCII/UTF8, costo13 Yii, prefissi generati e varianti validate
indipendentemente da PHP, errore password, stringhe oltre72byte, NUL/input non
stringa/hash malformati e costo fuori perimetro. Prefisso non compatibile deve
restare esplicitamente non supportato: niente riscrittura cieca del prefisso
per far passare il confronto. Zero nuovi cookie/sessioni/log credenziali.

Risultati includono tempo HTTP locale e limiti della misura, non una promessa
di CPU/costi sul piano Cloudflare. Nessuna decisione automatica su migrazione
password, durata sessioni, provider identita o storage. API applicative503.
Rete test isolata e risorse effimere; niente binding remoto o fixture produzione.

Fonti primarie consultate il2026-12-04:
- https://github.com/dcodeIO/bcrypt.js (limite72byte, UTF8, implementazione JS)
- https://github.com/dcodeIO/bcrypt.js/releases (release3.0.3)
- https://developers.cloudflare.com/workers/platform/limits/ (CPU distinta da wall time)

### Esito W2b (2026-12-04)

37 scenari su runtime workerd reale verdi,38 contando parent;15 confronti
supportati concordano con Yii2.0.55/PHP8.3.36 su fixture sintetiche. Formati2y/2a
costo13 verificati, incluse password UTF8 e troncamento bcrypt72byte. 2x verificato
positivamente da PHP ma NON supportato dallo spike; Yii rifiuta2b. Non dichiarare
compatibilita totale o migrare password finche questo gate non e risolto.

Misure HTTP locali422..503ms, mediana440ms: wall time, non CPU Workers remota.
Costo invariato13. Non scelta automatica di piano, budget o provider identita.
Runner/vendor readonly, container offline senza DB/config/credenziali reali;
fixture private effimere. Nessuna lettura di hash/account reali. Confronto solo
in entrypoint test temporaneo; entrypoint pubblico ancora503 sui percorsi privati
e404 su /compare. bcryptjs dev-only non incluso nel bundle pubblico.

Audit npm0 vulnerabilita note; typecheck/build dry-run e13 scenari fondazione
verdi. Primo tentativo spike fermato da tipo TextDecoder incompleto, corretto
senza disabilitare decoding rigoroso. Nessuna prova fallita presentata come verde.
Restano gate sessioni/revoca/throttling, password legacy non supportate, dati/ID,
CPU/costi deployment e review. Nessun commit/deploy o modifica al PHP attivo.

### Review indipendente (2026-12-09)

Review di un secondo agente su W0, W2a e W2b, con le prove rieseguite:
- W0: 293 controlli offline e 38 password HTTP verdi; il controllo positivo
  conferma che il target di default espone i dati sintetici e il nuovo no.
  Approvato e committato sul branch del wallet, non pushato ne' rilasciato.
- W2a: 14/14 su workerd locale. W2b: 38/38, mediana locale 431 ms (wall time).
- Nessun rilievo bloccante. Gate invariati: sessioni, revoca, throttling,
  varianti 2x, trasporto dati/ID e misure CPU reali.
