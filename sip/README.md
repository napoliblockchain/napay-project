# SIP - Proposte di aggiornamento Napay

I SIP documentano il piano di ammodernamento completo della piattaforma Napay verso:
- orchestrazione Docker full-stack
- eliminazione dipendenza runtime da Yii 1.x
- allineamento applicativo a Yii2 + PHP 8.3

Questo README e indice operativo. Ogni scheda e nel file dedicato `SIP-XXX-*.md` in questa cartella.

## Standard documentale

Dal 2026-11-12 la cartella canonica e `sip/` e tutti gli identificativi usano
il prefisso `SIP-`. Numerazione, contenuti e stati precedenti restano preservati;
la rinomina non implica nuove approvazioni. Anche gli allegati seguono `SIP-NNN/`.
Riferimenti storici TIP nei vecchi commit restano parte della cronologia Git.

## Indice (ordinato per dipendenze)

Piano condiviso Napay/POS, ownership file e obiettivo 23/11/2026:
[COORDINAMENTO.md](COORDINAMENTO.md).

| ID | Titolo | Area | Stato |
| -- | ------ | ---- | ----- |
| [SIP-001](SIP-001-inventario-perimetro-software.md) | Inventario software e perimetro tecnico Napay | Architettura | COMPLETED |
| [SIP-002](SIP-002-piattaforma-docker-unificata.md) | Piattaforma Docker unificata | DevOps / Runtime | COMPLETED |
| [SIP-003](SIP-003-napay-yii2-php83-hardening.md) | Napay Backoffice: hardening Yii2 su PHP 8.3 | Backoffice | COMPLETED |
| [SIP-004](SIP-004-pos-porting-yii1-yii2.md) | POS: porting da Yii1 a Yii2 | POS | COMPLETED |
| [SIP-005](SIP-005-store-wallet-porting-yii1-yii2.md) | Store Wallet: porting da Yii1 a Yii2 | Wallet Merchant | REJECTED |
| [SIP-006](SIP-006-bolt-porting-yii1-yii2.md) | Bolt: porting da Yii1 a Yii2 | Wallet Cittadino Legacy | REJECTED |
| [SIP-007](SIP-007-packages-ristrutturazione-libs.md) | Packages condivisi: da submodule legacy a dipendenze versionate | Shared Libraries | IN_PROGRESS |
| [SIP-008](SIP-008-sicurezza-segreti-configurazione.md) | Sicurezza: secret management e configurazioni sensibili | Security | IN_PROGRESS |
| [SIP-009](SIP-009-database-contratti-api.md) | Database e contratti API tra applicazioni | Data / Integration | IN_PROGRESS |
| [SIP-010](SIP-010-ci-cd-branching-release.md) | CI/CD, branching e processo release multi-repo | Delivery | OPEN |
| [SIP-011](SIP-011-documentazione-operativa.md) | Documentazione tecnica e operativa della nuova piattaforma | Docs | IN_PROGRESS |
| [SIP-012](SIP-012-dismissione-yii1-runtime.md) | Dismissione runtime Yii 1.1.22 | Decommission | COMPLETED |
| [SIP-013](SIP-013-selezione-base-wallet-eth-poa.md) | Scelta base wallet ETH/POA tra Bolt, Poawallet e Tokenpay | Wallet Architecture | COMPLETED |
| [SIP-014](SIP-014-piano-unificazione-poawallet-tokenpay.md) | Piano unificazione: base Poawallet + moduli Tokenpay | Wallet Delivery | COMPLETED |
| [SIP-015](SIP-015-policy-archiviazione-repository.md) | Policy archiviazione repository non core | Governance | COMPLETED |
| [SIP-016](SIP-016-porte-container-e-repo-orchestratore.md) | Piano porte container non standard e repo orchestratore unico | Platform Governance / DevOps | COMPLETED |
| [SIP-017](SIP-017-blockchain-poa-besu-ttstoken.md) | Blockchain POA: Hyperledger Besu IBFT 2.0 + TTS Token deploy | Blockchain Infrastructure | COMPLETED |
| [SIP-018](SIP-018-napay-migrazione-tabler.md) | Napay: migrazione AdminLTE a Tabler | Backoffice / UI | IN_PROGRESS |
| [SIP-019](SIP-019-napay-mysql-persistenza-migrazione.md) | Napay: MySQL dedicato, persistenza e ripristino dati v2 | Backoffice / Database | COMPLETED |
| [SIP-020](SIP-020-napay-ripristino-associazione-legacy.md) | Napay: ripristino gestione associazione e migrazione dati legacy | Backoffice / Associazione | COMPLETED |
| [SIP-021](SIP-021-pos-login-operatori-apertura-esclusiva.md) | POS: login operatori, negozi autorizzati e apertura esclusiva | POS / Napay / Integrazione | COMPLETED |
| [SIP-022](SIP-022-provisioning-merchant-store-pos-btcpay.md) | Provisioning automatico merchant, negozi e POS su BTCPay | Napay / BTCPay / Integrazione | COMPLETED |
| [SIP-023](SIP-023-profili-soci-merchant-operatori.md) | Separazione soci PF/PG, gestori merchant e operatori POS | Identita / Associazione / Autorizzazioni | COMPLETED |
| [SIP-024](SIP-024-websocket-nodejs-notifiche.md) | WebSocket Node.js al posto del motore socket PHP | Realtime / Docker / Sicurezza | OPEN |
| [SIP-025](SIP-025-napay-menu-macroaree-amministrazione.md) | Menu per macroaree e amministrazione per sezioni | Backoffice / Navigazione | COMPLETED |
| [SIP-026](SIP-026-napay-dashboard-grafici.md) | Dashboard con grafici per ruolo | Backoffice / Reportistica | OPEN |
| [SIP-027](SIP-027-tts-listener-daemon.md) | Listener continuo dei pagamenti TTS (evoluzione futura) | Pagamenti / Blockchain | OPEN |
| [SIP-028](SIP-028-nuovo-token-tts-sconto-temporaneo.md) | Nuovo token TTS: Token Temporaneo di Sconto a circuito chiuso | Blockchain / Fidelity | OPEN |
| [SIP-029](SIP-029-wallet-realtime-indicizzatore-push.md) | Wallet realtime: indicizzatore della chain e push (Go) | Wallet / Blockchain | IN_PROGRESS |
| [SIP-030](SIP-030-iscrizioni-promemoria-wallet-tts-negozi.md) | Approvazione iscrizioni, promemoria quote, wallet TTS per negozio | Associazione / Merchant / POS TTS | COMPLETED |
| [SIP-031](SIP-031-seed-perso-wallet-negozio.md) | Seed perso del wallet di un negozio (TTS e BTC) | Merchant / Negozi / POS / Incassi | IN_PROGRESS |
| [SIP-032](SIP-032-wallet-rete-token-da-env.md) | Wallet: una rete e un token dalle variabili d'ambiente | Wallet / Blockchain / Sicurezza | COMPLETED |
| [SIP-033](SIP-033-pagamenti-btc-pos.md) | Pagamenti BTC dal POS | POS / Napay / BTCPay / Pagamenti | COMPLETED |
| [SIP-035](SIP-035-gestione-password-napay-wallet.md) | Gestione password di Napay e del wallet | Account e sicurezza | COMPLETED |
| [SIP-036](SIP-036-rilascio-v2-vps.md) | Rilascio della v2 sulla VPS e passaggio dalla v1 | Rilascio / DevOps | COMPLETED |
| [SIP-037](SIP-037-rilascio-automatico-vps.md) | Rilascio automatico sulla VPS al merge in main/master | Rilascio / DevOps | OPEN |
| [SIP-038](SIP-038-backup-fuori-macchina-object-storage.md) | Backup fuori macchina su Object Storage Contabo | Rilascio / DevOps / Backup | IN_PROGRESS |
| [SIP-039](SIP-039-gdpr-conservazione-cancellazione-account.md) | GDPR: conservazione massima dei dati e cancellazione dell'account | Privacy / GDPR / Account | OPEN |
| [SIP-040](SIP-040-informativa-privacy-termini-cookie.md) | Informativa privacy, condizioni di utilizzo e cookie | Privacy / GDPR / Legale | IN_PROGRESS |
| [SIP-041](SIP-041-comunicazioni-soci-newsletter.md) | Comunicazioni ai soci e newsletter | Associazione / Comunicazioni | OPEN |
| [SIP-042](SIP-042-quote-soci-merchant-developer-pf.md) | Quote coerenti e merchant developer PF | Associazione / Merchant | OPEN |
| [SIP-043](SIP-043-wallet-footer-napoli-blockchain.md) | Footer wallet Napoli Blockchain, senza release | Wallet / UI | OPEN |
| [SIP-044](SIP-044-bitcoin-community-mappa-lightning-chiusura-cassa.md) | Comunita Bitcoin: mappa, Lightning, chiusura cassa e cartelli | Merchant / POS / Bitcoin | OPEN |
| [SIP-046](SIP-046-napay-cloudflare-workers.md) | Backoffice Napay su Cloudflare Workers | Architettura / Backoffice | IN_PROGRESS |
| [SIP-047](SIP-047-certificazione-blockcert-dal-wallet.md) | Certificare un documento con BlockCert da Napay Wallet | Wallet / Certificazione | IN_PROGRESS |
| [SIP-048](SIP-048-registrazioni-bot-soci-confermati.md) | Registrazioni dei bot, soci solo confermati, utenti più recenti | Account / Associazione | OPEN |

Legenda stati: OPEN | VERIFY | IN_PROGRESS | COMPLETED | REJECTED

## Verifica iniziale repository (storico)

Perimetro software rilevato in `/var/www/napay-project`:
- `napay` (Yii2, branch `feature/v2-yii2-php83-docker`, `composer` con `php >=7.4`, Dockerfile base `php:8.2-apache`)
- `pos` (Yii1, bootstrap `index.php` con `../yii-1.1.22/framework/yii.php`)
- `store-wallet` (Yii1, bootstrap `index.php` con `../yii-1.1.22/framework/yii.php`)
- `bolt` (Yii1, bootstrap `index.php` con `../yii-1.1.22/framework/yii.php`, candidato archive)
- `poawallet` (Yii2, wallet con flow send completo e supporto POA, base attiva)
- `tokenpay` (Yii2, prototipo; ARCHIVED 2026-10-23, moduli utili portati in `poawallet`)
- `packages` (monorepo di librerie e submodule)
- `docs` (manuali e note funzionali)
- `yii-1.1.22` (framework legacy usato dai repo Yii1)
- `ttstoken` ([napoliblockchain/ttstoken](https://github.com/napoliblockchain/ttstoken.git)) - token ERC20 TTS su blockchain POA Besu, VPS separata, vedi SIP-017

Criticita emerse:
- configurazioni sensibili hardcoded in file legacy
- dipendenza da librerie legacy non allineate a PHP 8.3
- worktree locali gia sporche in piu repository, da gestire senza reset distruttivi
- divergenza funzionale tra `poawallet` e `tokenpay` (routing send non completo su tokenpay)

## Strategia branch per nuova versione

Ogni repository ha branch dedicato sviluppo v2:

| Repository | Remote | Branch corrente | Branch target v2 |
| -- | -- | -- | -- |
| `napay` | `napoliblockchain/napay` | `feature/v2-yii2-php83-docker` | `feature/v2-yii2-php83-docker` |
| `pos` | `napoliblockchain/pos` | `feature/v2-yii2-php83-docker` | `feature/v2-yii2-php83-docker` |
| `store-wallet` | `napoliblockchain/store-wallet` | `feature/v2-yii2-php83-docker` | `feature/v2-yii2-php83-docker` |
| `bolt` | `napoliblockchain/bolt` | `feature/v2-yii2-php83-docker` | `feature/v2-yii2-php83-docker` |
| `poawallet` | `napoliblockchain/poawallet` | `feature/v2-yii2-php83-docker` | `feature/v2-yii2-php83-docker` |
| `tokenpay` | `napoliblockchain/tokenpay` | `feature/v2-yii2-php83-docker` | `feature/v2-yii2-php83-docker` |
| `packages` | `jambtc/packages` | `feature/v2-shared-libs` | `feature/v2-shared-libs` |
| `docs` | `napoliblockchain/napay-docs` | `feature/v2-docs-modernization` | `feature/v2-docs-modernization` |

## Stato dei repository (2026-11-26)

Attivi (v2 in produzione, rilascio da `main`/`master`): `napay-project` (orchestratore, SIP e
documentazione v2), `napay`, `pos`, `poawallet`. Archiviati su GitHub: `tokenpay`, `bolt`, `napay2`,
`ttsnodes`, `store-wallet` (SIP-005 superata: incassi dei negozi su indirizzo TTS e poawallet).
`napay-docs` reso privato (documentazione v1 con chiavi della chain dismessa): la documentazione
v2 vive in questo repository (`sip/`, README) e nei `docs/` dei singoli repository; le procedure
operative con dati sensibili restano private. `ttstoken` resta pubblico (decisione utente).
`packages` (librerie v1, submodule su `jambtc/*`): non usato dalla v2, da archiviare.

## Ordine esecuzione (macro)

1. Step 1 - Wallet Foundation: base `poawallet`, merge selettivo moduli `tokenpay`, policy archive attiva.
2. Step 2 - Platform governance: matrice porte non standard + `napay-project` repo orchestratore unico.
3. Step 3 - Docker platform unificata per servizi wallet + napay.
4. Step 4 - Hardening PHP 8.3 e sicurezza/segreti.
5. Step 5 - Integrazione `napay` su wallet consolidato.
6. Step 6 - Porting progressivo repo Yii1 residui e dismissione runtime legacy.

## Criteri guida

- Architettura target: stack Docker con rete privata e servizi separati (app, worker, scheduler, db, cache, reverse proxy, observability).
- Backend target: PHP 8.3 e Yii2 per tutte le webapp.
- Shared code: eliminare accoppiamento filesystem e introdurre dipendenze versionate.
- Config: zero segreti nel codice; solo env/secret manager.
- Compatibilita: mantenere parity funzionale tra legacy e v2 prima del cutover.
- Rollout: migrazione progressiva per repo, con gate di test e smoke end-to-end.

## Come gestire una SIP

### SIP Prima Dell'Implementazione

Regola confermata dall'utente il 2026-11-11: prima documentare il SIP, poi
implementare. Per ogni nuovo intervento funzionale o architetturale:

1. Creare o aggiornare il SIP con contesto, decisioni, criteri verificabili,
   impatti, dipendenze, sicurezza e punti ancora da concordare.
2. Ottenere approvazione del perimetro e delle scelte necessarie alla fase.
   Una bozza API o un documento tecnico non equivale a SIP approvato.
3. Implementare solo la fase documentata, con piccoli commit e test pertinenti.
4. Riportare evidenze, limiti e stato reale; nuove decisioni tornano prima nel SIP.

Per il POS il riferimento funzionale e SIP-021; SIP-004 resta il piano generale
di porting. Lo stato OPEN non autorizza da solo l'implementazione.

1. Assegna il prossimo ID progressivo.
2. Crea `SIP-0XX-descrizione-breve.md` partendo da [`TEMPLATE.md`](TEMPLATE.md).
3. Aggiorna indice in questo README.
4. Mantieni allineate note implementative con stato reale dei repository.

## Convenzioni

- Naming branch: `feature/v2-*` per sviluppo, `release/v2.*` per preparazione rilascio.
- Naming immagini Docker: `napay/<repo>:<versione>`.
- Naming container service: `<dominio>-<ruolo>` (es. `wallet-web`, `wallet-worker`).
- Naming docs tecniche: file markdown in questa cartella con formato `SIP-XXX-*`.

## Nuovo perimetro (2026-11-26)

- [SIP-041 - Comunicazioni ai soci e newsletter](SIP-041-comunicazioni-soci-newsletter.md):
  OPEN; perimetro newsletter approvato, proposta tecnica da finalizzare prima
  del codice. Consenso marketing distinto da comunicazioni associative e quote.

## Quote e developer PF (2026-11-26)

- [SIP-042 - Quote coerenti e merchant developer PF](SIP-042-quote-soci-merchant-developer-pf.md):
  OPEN; fonte unica delle tariffe e developer PF abilitato a merchant anche in
  produzione con pagamenti reali, senza cambio PF/PG o tariffa PG implicita.

## Piano operativo aggiornato (2026-11-26)

Vedi [residui e ordine di completamento](PIANO-COMPLETAMENTO-2026-11-26.md).
Primo lavoro SIP-038; SIP-040 Napay assegnato in parallelo tramite
[PROMPT-CLA.md](SIP-040/PROMPT-CLA.md). Non sostituisce i gate di accettazione.

## Stato corrente e significato degli stati (2026-11-26)

Riferimento verificato: [audit develop](AUDIT-DEVELOP-2026-11-26.md), con SHA
fissati e distinzione fra implementazione, integrazione e produzione.
Le sezioni inventario/branch iniziali sopra sono storiche, non istruzioni attuali.

- COMPLETED: perimetro specifico implementato con evidenze; non equivale a ogni
  funzione futura completata, assenza di bug o ultimo commit gia sulla VPS.
- IN_PROGRESS: parti implementate e residui concreti, anche su branch non integrati.
- OPEN: perimetro/proposta non implementato; approvazione funzionale da sola non lo chiude.
- VERIFY: codice presente ma evidenze di accettazione ancora insufficienti.
- REJECTED: proposta abbandonata/sostituita, non un lavoro da rimettere in coda.

Il numero034 non e assegnato nei documenti disponibili: nessuna rinumerazione.
Repo attivi: orchestratore napay-project, napay, pos/v2, poawallet, ttstoken;
manuali pubblici in napay-docs-v2 (DEP). Bolt, Tokenpay e store-wallet archiviati.
Nuovi interventi su branch/worktree dedicati da main/master aggiornato; develop
va confrontato per SHA, non assunto identico a release o al checkout di preview.

I documenti SIP-037..043 sono consolidati qui dalle relative linee documentali;
la loro presenza NON rende il codice corrispondente parte del develop applicativo.

## Integrazione post-demo - 2026-12-02

Stato dei candidati locali, contributi BCLK e blocco review privacy A2:
[INTEGRAZIONE-2026-12-02.md](INTEGRAZIONE-2026-12-02.md).
Questa riconciliazione preserva la base release orchestratore 4beabe4;
l'audit del 26/11 resta storico. SIP-043/044 aggiunti come proposte OPEN.
Nessun merge in main/master, push o deploy implicito.
