# SIP-020 - Napay: ripristino gestione associazione e migrazione dati legacy

- Stato: COMPLETED
- Area: Backoffice / Associazione / Database
- Repo: `napay`, `napay-project` (documentazione, avvio locale)
- Branch target: `feature/v2-yii2-php83-docker`
- Segnalato: 2026-11-11

> Riconciliazione 2026-11-26: note iniziali e log precedenti sono storici.
> Stato, evidenze e residui correnti nella sezione finale e nel [riscontro develop](AUDIT-DEVELOP-2026-11-26.md).

## Contesto

Precisazione funzionale confermata il 2026-11-12:
[SIP-023](SIP-023-profili-soci-merchant-operatori.md) distingue socio PF, socio PG,
gestore merchant e operatore non socio. Solo PG socia puo diventare merchant;
iscrizione e pagamento quote non conferiscono operativita commerciale. Stessa
persona socio/operatore: account ed email distinti. Adeguamenti da progettare,
nessuna conversione automatica dei dati legacy autorizzata da questa nota.
La PG si iscrive prima come socio PG; puo poi autoattivare il proprio profilo
merchant senza approvazione admin, conservando la posizione associativa.
La scelta merchant non appartiene al flusso PF o all'invito operatore.

La vecchia app Napay (Yii 1.1, branch `master`, release b2c2152 del 28/03/2023,
ancora online su `napay.napoliblockchain.it`) gestiva l'associazione:
soci, quote associative, pagamento quote in Bitcoin, PayPal o contanti,
transazioni dei commercianti, verbali e cariche. La v2 Yii2 (`new-version` e
successivi) ha riscritto solo utenti, commercianti, negozi e impostazioni.

SIP-019 limitava il perimetro dati al solo schema `napay_v2` (decisione utente
del 2026-10-23). **Decisione utente del 2026-11-11: il perimetro si estende.**
Le vecchie tabelle vanno migrate e le funzioni dell'associazione ripristinate
in v2, compreso il pagamento quote dentro l'app e fuori dall'app, come nel
vecchio sistema.

## Inventario vecchia app (da branch `master`)

Funzioni dell'associazione (prefisso tabelle `st_`):

| Funzione | Controller legacy | Tabelle |
| --- | --- | --- |
| Soci: lista, filtri attivi/in scadenza (45 gg)/scaduti, sollecito | Users, Userstype | `np_users`, `np_users_type`, `np_consensus` |
| Quote associative: versamenti, ricevuta, stampa, export Excel, grafico | Pagamenti | `st_pagamenti` |
| Importi quota (persona fisica / giuridica) | Quote, Settings | `st_quote`, `np_settings_webapp` |
| Tipi di pagamento (Bitcoin, PayPal, contanti) | TipoPagamenti | `st_tipo_pagamenti` |
| Paga quota da app (Bitcoin via BTCPay, PayPal) | Payfee | `st_pagamenti` |
| Paga quota da fuori app: login con email e password dedicato | Site `loginquota` | `np_users` |
| Notifiche pagamento (pubbliche): PayPal IPN, BTCPay, Bitpay, Coingate | Ipn | `st_pagamenti`, `np_transactions*` |
| Verbali di assemblea | Verbali | `st_verbali` |
| Cariche sociali | Cariche | `st_cariche` |
| Istituti, mailing ai soci | Institutes, Mailing | `np_institutes` |

Funzioni di pagamento dei commercianti (prefisso `np_`):

| Funzione | Controller legacy | Tabelle |
| --- | --- | --- |
| Transazioni (fatture BTCPay dei negozi) | Transactions | `np_transactions`, `np_transactions_data`, `np_transactions_info`, `np_invoices` |
| POS, prodotti, shop | Pos, Products, Shops | `np_pos`, `np_pos_invoices*`, `np_products`, `np_shops`, `np_settings_*` |
| Commercianti, negozi, abbinamenti BTCPay | Merchants, Stores | `np_merchants`, `np_stores`, `np_pairings`, `np_bps_users` |
| Token TTS, wallet | Tokens, Assets | `bolt_tokens*`, `np_wallets`, `np_assets`, `np_mpk` |
| Notifiche, log | Notifications, Log | `np_notifications*`, `np_log` |

In totale lo schema legacy ha 52 tabelle e 13.839 righe (SIP-019, backup del 2026-10-22).

## Proposta (fasi, ognuna con l'ok dell'utente)

1. **Copia legacy in sola lettura in locale.** Ripristino del backup del
   2026-10-22 in un DB separato `napay_legacy`, nel MySQL del sandbox napay.
   Utenti applicativi in sola lettura e nessun writer. Inventario di righe
   per tabella, colonne, chiavi e qualità dei dati. Mappa legacy → v2
   (documento `SIP-020/mapping.md`).
2. **Utenti e soci.** Riconciliazione `np_users` legacy ↔ `users` v2 per
   email: utenti già presenti in v2 conservati, quelli mancanti importati.
   Tipo socio, consensi e stato attivazione. Verifica che gli hash password
   legacy siano accettati dal login v2, così i soci non devono cambiare password.
3. **Migration schema v2** per quote, pagamenti, tipi di pagamento, verbali e
   cariche, più un comando di import dal legacy che si può rieseguire,
   idempotente, con conteggi e totali riconciliati per anno e tipo.
4. **Backoffice associazione**: lista soci con filtri, pagamenti con ricevuta
   PDF, stampa ed export, grafico, gestione quote, tipi, verbali e cariche.
   Ruoli: Amministratore e Segretario (il Segretario non modifica pagamenti
   né impostazioni).
5. **Pagamento quota** dentro l'app e da pagina pubblica, per chi entra da
   fuori. Integrazioni da rifare con API attuali:
   - PayPal: il vecchio SDK REST v1 e l'IPN vanno sostituiti da Checkout
     Orders v2 e webhook verificati;
   - Bitcoin: BTCPay Greenfield con webhook firmati, al posto della
     libreria v1 Bitpay;
   - contanti: registrazione manuale del pagamento dal backoffice.
6. **Transazioni dei commercianti** e il resto dei moduli `np_`, valutati dopo
   le fasi 1–5 in un SIP dedicato se il perimetro cresce.
7. **Cutover automatico** (decisione utente del 2026-11-11): nessun dump
   manuale. v2 legge il DB legacy all'avvio e migra in automatico, ripetendo
   l'import a ogni avvio finché la sorgente legacy è configurata. Lo
   spegnimento del vecchio sistema lo fa l'utente. Design e decisioni:
   [SIP-020/mapping.md](SIP-020/mapping.md).

## Criteri di accettazione

- Conteggi e totali importi per anno e tipo di pagamento identici tra legacy e v2.
- Ogni socio legacy è un utente v2 (email univoca) o compare in un report di scarti motivato.
- Un socio esistente accede con la password di sempre e vede lo storico delle sue quote.
- Pagamento quota PayPal e Bitcoin provato end-to-end in sandbox. Le notifiche
  senza firma valida vengono rifiutate e un webhook ripetuto non crea un
  pagamento doppio.
- La pagina di pagamento pubblica funziona senza passare dal menu dell'app.
- Il legacy resta in sola lettura e non viene mai modificato dall'import.

## Impatto

- `napay`: migration, model, controller e viste dell'associazione,
  componenti PayPal e BTCPay, comando di import.
- Sandbox locale: DB `napay_legacy` in sola lettura nel MySQL del sandbox.
- Segreti nuovi solo da env: credenziali PayPal, segreti webhook PayPal e BTCPay.

## Note implementative

- Produzione legacy servita in HTTP (browser: "Non sicuro"): password e
  pagamenti viaggiano in chiaro. Va messa in HTTPS o spenta il prima possibile,
  indipendentemente da questo SIP.
- Il backup contiene dati personali reali (soci, consensi, pagamenti): restano
  solo in locale, nessun dump nel repository o nei log.
- Le chiavi di cifratura legacy non sono state recuperate (SIP-019): eventuali
  campi cifrati si migrano così come sono, senza decifrarli.
- UI coerente con SIP-018 (Tabler).

## Log esecuzione

### Fase 1 - Copia legacy in sola lettura e inventario (COMPLETED, 2026-11-11)
- Backup datadir del 2026-10-22 recuperato con MySQL 8.0.46 in un volume
  temporaneo senza rete. Solo lo schema `napay` è importato come `napay_legacy`
  nel MySQL del sandbox. Volume e container temporanei sono stati rimossi.
- 52 tabelle e 13.839 righe: conteggi e `CHECKSUM TABLE EXTENDED` identici.
  Schema in `READ ONLY`, nessun grant all'utente dell'app.
- Inventario: [SIP-020/inventario-legacy.md](SIP-020/inventario-legacy.md).
  Bozza mappa: [SIP-020/mapping.md](SIP-020/mapping.md).
- **Il backup non è la produzione attuale**: pagamenti fino al 2022, mentre
  l'app online ha quote 2023–2026. Per riconciliazione e cutover serve un
  dump della produzione online.
- Segreti in chiaro in `np_settings_webapp` (PayPal, BTCPay, SSH, chiave sealer
  POA, ...): non si migrano nel DB, vanno ruotati.

### Passo 1 - Upgrade automatico del bootstrap (COMPLETED, 2026-11-11)
- Prerequisito: il bootstrap v2 bloccava l'app a ogni nuova migration.
- Ora, su un DB già ripristinato, le migration nuove vengono applicate all'avvio
  (`migrating`). Non c'è mai un reimport. Uno schema modificato a mano è
  rifiutato. Un upgrade fallito o interrotto viene ritentato e finché non
  riesce il web non parte.
- Commit napay `f9e21c72`. Test `tests/docker/bootstrap.sh`: 44 controlli verdi.
  Col codice precedente il test si ferma al primo upgrade.

### Passo 2 - Accesso solo con email (COMPLETED, 2026-11-11)
- Il login usa l'email per tutti gli utenti. La registrazione non chiede più lo
  username, che coincide con l'email. Se un'email appartiene a più utenti,
  l'accesso è rifiutato: non si sceglie mai un account a caso.
- Niente indice univoco sull'email: un DB v2 con duplicati bloccherebbe
  l'upgrade. L'import legacy garantisce email univoche.
- Commit napay `a4f4ffe3`. Suite runtime verde (HTTP 134, reset 68,
  registrazione/attivazione 92, con 5 nuovi controlli sul login).

### Passo 3 - Tabelle associazione e import automatico (COMPLETED, 2026-11-11)
- Migration `m261111_100000_create_association_tables`: `association_roles`,
  `membership_fees`, `payment_methods`, `member_profiles`, `membership_payments`
  (importi `DECIMAL`), `assembly_minutes` (PDF nel DB). Ogni tabella ha
  `legacy_id` univoco. La tabella `users` non cambia: il collegamento passa
  da `member_profiles`.
- `components/legacy/LegacyImporter`, eseguito dal job di bootstrap a ogni
  avvio se `LEGACY_DB_DSN` è impostata:
  - il legacy è letto in una transazione `READ ONLY` (utente con solo SELECT);
  - il lato v2 è scritto in una transazione unica, che si chiude solo se
    conteggi e totali per anno, metodo e stato coincidono;
  - se qualcosa fallisce: rollback e web bloccato, con messaggi di errore
    senza dati.
- Regole applicate:
  - upsert per ID legacy, che propaga modifiche e cancellazioni;
  - email ripulite dagli spazi invisibili;
  - Istituti esclusi, POS disattivati;
  - cariche di vertice e Segretario diventano admin;
  - un utente v2 con la stessa email viene solo collegato (password e ruolo
    v2 restano);
  - impostazioni importate solo dalla whitelist non segreta;
  - stati: `new` diventa `pending`, gli stati sconosciuti restano come sono.
- PDF dei verbali da `NAPAY_LEGACY_FILES_DIR`, montata in sola lettura in
  `/legacy-files`. Un file già importato resta anche se la cartella non è più montata.
- Test `tests/db/legacy-import.php` (in `tests/docker/bootstrap.sh`): fixture
  legacy sintetica con la struttura reale, 31 controlli. Suite runtime verde.
- Prova sulla copia locale `napay_legacy`:
  - utenti: 55 creati e 1 collegato (41 soci, 11 commercianti, 4 admin);
  - 91 pagamenti, con totali per anno identici al legacy
    (2019 1.160,10 €, 2020 920 €, 2021 350 €, 2022 80 €);
  - 8 cariche, 3 quote, 6 metodi, 3 verbali (PDF non presenti in locale),
    16 impostazioni;
  - un secondo avvio lascia i dati identici.
- Commit napay `3c141a22`.
- Da fare prima della produzione:
  - rete dal container bootstrap al MySQL legacy del VPS;
  - utente MySQL legacy con solo SELECT;
  - percorso reale di `protected/verbali`.

### Passo 4 - Backoffice associazione in sola consultazione (COMPLETED, 2026-11-11)
- `AssociationController`, solo per gli amministratori (Segretario incluso).
  Voci di menu: Soci, Quote associative, Verbali, Tabelle associazione.
- Soci:
  - stati come nel vecchio Napay: in regola, in scadenza (entro 45 giorni),
    scaduto (da meno di un anno), decaduto (da più di un anno), mai pagato;
    gli amministratori sono esenti;
  - filtri per carica e ricerca;
  - scheda socio con profilo e storico delle quote.
- Quote associative:
  - filtri per anno, metodo e stato, con totali esatti su tutte le pagine;
  - export Excel, in cui il testo non diventa mai una formula;
  - ricevuta stampabile ("progressivo/anno" e dati dell'associazione dalle
    impostazioni `gdpr_*`); il PDF si ottiene con Stampa del browser.
- Verbali con download del PDF salvato nel DB. Tabelle in sola lettura:
  cariche, quote, metodi.
- ID cifrati negli URL: un ID manomesso dà 404, mai 500 (`Crypt::decrypt`
  restituisce false su input non valido, bug preesistente gestito nel
  controller). Banner di sola lettura finché `LEGACY_DB_DSN` è impostata.
- Import: nel legacy le città sono ID di `np_comuni_italiani`, tabella vuota
  in v2. Ora si salvano come nome del comune ("Napoli (NA)"): 56 città su 56.
- Test `tests/application/association.php` (36 controlli HTTP: accessi,
  filtri, totali, escape, export, PDF, ID manomessi). Suite runtime e
  bootstrap verdi.
- Commit napay `8f1da057`.
- Prossimo, passo 5: registrazione e modifica dei pagamenti (contanti,
  bonifico) e gestione delle tabelle, attive solo dopo la disattivazione
  dell'import; pagamento quota in app e da pagina pubblica (PayPal e BTCPay).

### Pager unico dell'applicazione (COMPLETED, 2026-11-11)
- Su richiesta dell'utente: `components/web/LinkPager`
  (Bootstrap 5/Tabler) registrato nel container DI al posto di
  `yii\widgets\LinkPager`. Tutte le griglie lo usano senza configurazione.
  Il backoffice non carica più `yiipager.css` (Yii1).
- Commit napay `85a8a7c0`. Test nella suite runtime: 40 controlli.

### Registro attività (COMPLETED, 2026-11-11)
- Su richiesta dell'utente: `components/Log` con tipo evento (attività, dati,
  sicurezza, esportazione), `components/audit` (creazioni, modifiche con i soli
  nomi dei campi, cancellazioni, export, accessi negati, CSRF).
- Difetti corretti rispetto al vecchio `Log`:
  - IP falsificabile, ora preso da `TRUSTED_PROXIES`;
  - IPv6 scartato, ora colonna da 45 caratteri;
  - anonimi registrati come utente 1, ora senza utente.
- Il registro salva solo il percorso, mai la query (token di reset).
- Commit napay `a27bfe5a`. Test `audit.php`: 20 controlli.

### Passo 5a - Gestione dal backoffice (COMPLETED, 2026-11-11)
- Pagamenti quote:
  - registrazione, modifica e cancellazione;
  - numero di ricevuta progressivo per anno assegnato dal server, sotto lock e
    in transazione, solo ai pagamenti pagati;
  - due salvataggi concorrenti ottengono numeri distinti.
- Profilo socio: carica, persona giuridica, indirizzo.
- Tabelle cariche, quote e metodi: una voce in uso non si cancella.
- Verbali con upload di un PDF vero (firma `%PDF-` e tipo rilevato), nome generato dal server.
- Solo amministratori, POST + CSRF, nessuna cancellazione via GET. Tutto
  bloccato finché `LEGACY_DB_DSN` è impostata. Audit automatico.
- Commit napay `a3218537`. Test `association-write.php`: 56 controlli.
- Da verificare: nell'immagine dev di napay il limite di upload effettivo è
  2 MB (`docker-php.ini` con 64 MB non applicato). I verbali più grandi danno
  "File troppo grande".
- Prossimo: 5b, pagamento quota in app e da link esterno con PayPal (Orders v2).
  Poi 5c, BTCPay Greenfield.

### Passo 5b - Pagamento quota online con PayPal (COMPLETED, 2026-11-12)
- Pagina "Paga quota" per ogni socio, anche dal link esterno `/quota` (come il
  vecchio `loginquota`). Dopo il login si torna alla pagina richiesta, solo come
  percorso locale e mai verso un altro host.
- Importo, quota e periodo decisi dal server: anno solare, rinnovo per l'anno
  successivo, mai più di un anno di anticipo. L'importo viene dalle impostazioni
  per persona fisica o giuridica. Il vecchio sistema prendeva l'importo dal form.
- PayPal Checkout Orders v2:
  - ordine CAPTURE creato dal server, redirect solo verso `paypal.com`;
  - al ritorno, riepilogo e conferma con POST + CSRF, senza addebito in GET;
  - capture verificata (stato, EUR, importo, riferimento) prima di segnare il
    pagamento come pagato; numero di ricevuta assegnato una sola volta;
  - idempotenza con `PayPal-Request-Id`.
- Client minimo su Guzzle (scelta dell'utente dopo il confronto con
  `paypal/paypal-server-sdk`): nessuna dipendenza nuova, host fissi, TLS
  verificato, niente redirect, risposte limitate.
- Configurazione: `PAYPAL_MODE=sandbox|live`, `PAYPAL_CLIENT_ID`,
  `PAYPAL_CLIENT_SECRET` nell'env privato. Le vecchie credenziali erano in chiaro
  nel DB legacy: vanno considerate esposte e create da capo.
- Commit napay `9271869a`. Test `pay-fee.php`: 40 controlli contro un server
  PayPal finto, attivo solo nella suite isolata.
- Prossimo: 5c, pagamento in Bitcoin con BTCPay Greenfield. Da valutare anche
  la ricevuta scaricabile dal socio.

### Passo 5b-bis - Webhook PayPal, equivalente del vecchio IPN (COMPLETED, 2026-11-12)
- `POST /api/paypal/v1/webhook`, scelte dell'utente:
  - firma verificata con l'API PayPal `verify-webhook-signature`;
  - capture automatica su `CHECKOUT.ORDER.APPROVED`;
  - nuovi stati "Rimborsata" e "Stornata".
- Funzionamento:
  - senza sessione né cookie; formato e header controllati prima di chiamare PayPal;
  - ogni evento elaborato una sola volta (`paypal_webhook_events`);
  - stato sempre riletto da PayPal; 500 per far riprovare PayPal;
  - rate limit per IP.
- Il vecchio IPN segnava "pagato" senza controllare l'importo: ora conferma del
  socio e webhook usano lo stesso controllo (`PayPalPayments`).
- Configurazione: `PAYPAL_WEBHOOK_ID`. Senza, il webhook è disattivato (503).
  In produzione l'URL deve essere pubblico e registrato nell'app PayPal.
- Commit napay `cded958a`. Test `paypal-webhook.php`: 34 controlli.

### Passo 5c - Quota in Bitcoin con BTCPay Greenfield (COMPLETED, 2026-11-12)
- Server `https://btcpayserver.napoliblockchain.it` (mainnet), store
  `2NcDqfRwWGozGqFo5U5cWmrANBBzdGnTEAdWcjTSbqPs`. Le API Greenfield sostituiscono
  il vecchio abbinamento SIN e `protected/privatekeys/`.
- Libreria ufficiale `btcpayserver-greenfield-php` già in napay (nessuna
  dipendenza nuova), con timeout, solo HTTPS e niente redirect.
- Fattura in EUR creata dal server; redirect solo al checkout del server configurato.
- Webhook `POST /api/btcpay/v1/webhook`:
  - firma HMAC `BTCPay-Sig` verificata;
  - ogni consegna elaborata una sola volta, riconsegne comprese;
  - stato riletto dalla fattura;
  - `Settled` = pagata, `Expired`/`Invalid` = non valida.
- Il pulsante "Aggiorna stato" (POST) permette di usarlo anche senza webhook raggiungibile.
- Chiave API limitata allo store (crea e vedi fatture). Segreti solo nell'env.
- Commit napay `7d82ba3d`. Test `pay-btc.php`: 31 controlli contro un BTCPay finto.
- Guida chiavi e webhook (BTCPay e PayPal):
  `documents/progetti/napoliblockchain/napay/guida-chiavi-pagamenti.md`.
- Nota: napay salva nel DB la chiave admin BTCPay e il secret dei webhook dei
  negozi commercianti (`settings.btcpayApiKey`, `webhookSecret`). Va spostata
  nell'env, in un passo dedicato dell'area commercianti.
- Prossimo: provare con il server reale (importo minimo) quando napay sarà
  pubblico; ricevuta scaricabile dal socio, da decidere.

### Proxy di uscita della sandbox (COMPLETED, 2026-11-12)
- La sandbox napay non ha internet (reti interne): PayPal e BTCPay erano
  irraggiungibili. Scelta dell'utente: proxy con allowlist.
- Servizio `egress`:
  - Squid 6.12 su Alpine 3.22.8, non root, read-only, senza capability;
  - unico container con internet: solo CONNECT 443 verso `api-m.paypal.com`,
    `api-m.sandbox.paypal.com` e `btcpayserver.napoliblockchain.it`.
- Il web usa il proxy solo per i gateway (`PAYMENT_PROXY`); un valore non
  valido blocca ogni connessione.
- Commit napay `c79c4f5c`.
- Verificato sulla sandbox con le credenziali dell'utente (mai stampate):
  - PayPal risulta in modalità `live` (credenziali vecchie, esposte: da
    sostituire con un'app sandbox);
  - la chiave BTCPay risponde 403 (permessi dello store da correggere).

### Service worker con Workbox 7 (COMPLETED, 2026-11-12)
- `sw.js` mancava da sempre nella v2 (404 su ogni pagina). Il vecchio
  `sw-base.js` (Workbox v2.1.3) metteva in cache anche le pagine con dati personali.
- Scelta dell'utente: generare `sw.js` con Workbox.
  - Sorgente `web/sw-src.js`, build `docker/sw/build.sh` (Node 22 LTS, lockfile,
    `tmp` forzato a 0.2.7).
  - Precache minimo (offline, manifest, icone: 116 kB); pagine sempre dal
    server, offline.html senza rete.
  - Push e aggiornamento invariati; clic sulla notifica solo verso napay.
- Commit napay `b7cd58df`. Test `service-worker.php`: 37 controlli, tra cui la
  revisione MD5 del precache aggiornata.

## Riconciliazione con develop - 2026-11-26

Perimetro restore associazione, import, quote, verbali, ricevute e gateway pagamenti implementato. Mailing e incoerenza tariffe hanno ora SIP-041/042 separati; non dichiararli gia disponibili.

Evidenze, SHA dei repository, limiti e integrazioni ancora mancanti:
[AUDIT-DEVELOP-2026-11-26.md](AUDIT-DEVELOP-2026-11-26.md).
Le note di esecuzione precedenti restano storiche; questo stato non attesta
un nuovo collaudo funzionale o un rilascio sulle VPS.
