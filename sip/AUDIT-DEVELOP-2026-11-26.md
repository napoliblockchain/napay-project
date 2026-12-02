# Riconciliazione SIP e develop - 2026-11-26

## Metodo e limiti

Audit richiesto dall'utente: confrontare i SIP dall'1 con lavoro effettivamente
svolto, non chiudere tutto per somiglianza del titolo. Fetch dei quattro origin
eseguito. Ispezionati alberi Git, bootstrap, compose/Dockerfile, servizi, test,
contratti, ancestry dei commit e registri di consegna/collaudo. API GitHub ha
confermato archiviazione di Bolt, Tokenpay e store-wallet e branch predefiniti.

Nessuna modifica ad applicazioni, DB, ambiente locale o VPS. Nessun nuovo test
funzionale eseguito per questo audit: le prove precedenti sono richiamate come
evidenze datate, non dichiarate come nuovi PASS. Verifiche documentali automatiche
separate. Codice presente, integrato in develop e rilasciato sono tre fatti diversi.

Le chiusure riguardano il perimetro concordato dei SIP, non certificano assenza
di bug o tutte le estensioni successive. Code CI, nuovo token, listener Napay,
web push mancante e politiche privacy non diventano completati per avere un SIP.

## Snapshot dei repository

| Repository | Develop verificato | Release verificata | Nota |
| --- | --- | --- | --- |
| napay-project | 1ab9bd5 | main f0f2e7e | Alberi main/develop identici; quattro commit documentali successivi non presenti |
| napay | db26354b | master 7feb4160 | Hotfix pending su master ma NON in develop |
| pos | e710897 | master c3be257 | Runtime v2, pagamenti e deploy presenti; Yii1 resta sorgente legacy, non entrypoint v2 |
| poawallet | b5ae4e7 | main f770db4 | Wallet Yii2, indicizzatore Go e SSE presenti |

SHA abbreviati identificano i commit locali verificati dopo fetch; non sono
nomi mobili da interpretare come ultimo deploy. PHP dei runtime attivi e8.3.36
nei Dockerfile verificati: nessun aggiornamento PHP eseguito da questo audit.

## Incongruenze principali corrette

1. Indice e schede discordavano: SIP-021 OPEN contro IN_PROGRESS; SIP-025
   IMPLEMENTED fuori legenda; SIP-032 FATTO; SIP-030/033 approvazione confusa
   con avanzamento. Stati normalizzati, indice e intestazioni allineati.
2. SIP-002/003/004 descrivevano Docker o vendor/lock/POS come ancora iniziali,
   ma compose, lockfile, test e deploy dei tre runtime sono in develop.
3. SIP-005 proponeva un porting di store-wallet gia archiviato. Ora REJECTED,
   come proposta superata: non diventa un nuovo cantiere.
4. SIP-016/017/019 conservavano stati di fondazioni non ancora operative:
   orchestrazione, chain QBFT/TTS e persistenza/import sono implementati.
   Vecchi parametri IBFT e vecchi path rimangono solo in note storiche.
5. SIP-020/021/022/023/030/033 avevano vecchie descrizioni "da progettare"
   o "senza pagamenti" nonostante backoffice, POS, profili e provisioning
   gia funzionanti. Distinte estensioni successive, non nuova riscrittura.
6. SIP-024 Node non equivale al Go/SSE wallet di SIP-029. Manca decisione sul
   residuo Node; non autorizzato un secondo motore per chiudere una casella.
7. SIP-031 aspetta BTC perche "non ancora implementato": BTC e invece gia in
   SIP-033. Resta il comportamento seed perso BTC, non l'intero incasso BTC.
8. SIP-036 rilascio base A-E documentato, ma mischiato a miglioramenti post-demo.
   Chiuso il perimetro base; backup esterno/automazione/operazioni restano espliciti.
9. SIP-038/040 hanno lavoro su branch dedicati, non in develop. Una preview
   locale o una review positiva non prova integrazione o deploy.
10. Inventario e tabella branch del README erano fotografie del primo avvio,
    mostrate come attuali; ora etichettate storiche con riepilogo corrente.

## Integrazioni mancanti da non confondere con codice da scrivere

| Intervento | Evidenza | In develop | Esito |
| --- | --- | --- | --- |
| Rifiuto iscrizioni + eliminazione controllata | napay dfa02eb4 | Si | Hotfix gia integrato: non duplicarlo |
| Negare documenti ai soci pending | napay 7feb4160 | NO, si su master | Riportare hotfix in develop con integrazione autorizzata; nessuna nuova implementazione necessaria |
| Footer offline nuovo logo Napay | napay 8ee0b7ce, fix/offline-brand | NO | Anche master conserva ancora vecchio asset; preview locale non e release |
| Footer offline nuovo logo wallet | wallet 9271789, fix/offline-brand | NO | Anche main conserva ancora vecchio asset; preview locale non e release |
| Select socio con ricerca | fix/payment-member-search, worktree napay-payment-search | NO | Vista/test locali non ancora committati al momento del controllo |
| Documenti privacy A + RV1..RV3 | napay f61d7cda/c614369c/8daac974 | NO | 49+2 e runtime completi verificati nella review, ma non integrazione |
| Storico consensi A2 | napay 821d0878, feature/v2-privacy-documents | NO | Codice presente sul branch; CLA sospeso, nuova review distinta |
| Backup cifrati/upload/set locali | orchestratore e040808, feature/backup-offsite | NO | 62 controlli precedenti; job/timer/provider reale/restore ancora incompleti |
| Newsletter / developer PF | SIP-041 f6c8568 / SIP-042 9159007 | NO | Documenti, non codice disponibile |
| Footer Napoli Blockchain senza release | SIP-043, docs/wallet-footer-branding | NO | Nuova proposta, wallet ancora da modificare |

I branch non integrati non vanno riscritti solo perche develop non contiene il
loro SHA. Verificare anche il contenuto in caso di squash; qui controllati anche
i due offline.html delle release, che conservano effettivamente il logo vecchio.
Non eseguiti merge, cherry-pick o deploy da questo audit.

## Matrice completa

Lo stato e coerente con le intestazioni e l'indice. I residui fanno parte del
backlog reale, non della sola amministrazione del registro.

| SIP | Stato | Riscontro e residuo |
| --- | --- | --- |
| SIP-001 | COMPLETED | Inventario iniziale concluso; topologia e branch correnti aggiornati nell'indice. |
| SIP-002 | COMPLETED | Runtime core Napay/POS v2/wallet dockerizzato; compose per area, healthcheck e launcher presenti in develop. I repository archiviati non sono nuovi porting da eseguire. |
| SIP-003 | COMPLETED | Baseline Yii2/PHP8.3.36, composer.lock, configurazione runtime e test/deploy presenti in develop. Le note vendor incompleto/nessun lock appartengono alla fase iniziale; security CI e manutenzione dipendenze restano SIP-008/010. |
| SIP-004 | COMPLETED | POS v2 Yii2/PHP8.3 con login, apertura, TTS/BTC, storico/ricevuta e deploy. Il testo tastierino senza pagamenti e una fotografia del primo avvio, non lo stato attuale. Perimetro concordato SIP-021/033, non ripristino indiscriminato delle funzioni Yii1 archiviate. |
| SIP-005 | REJECTED | Porting non piu richiesto: store-wallet archiviato dall'utente, confermato su GitHub il26/11. Wallet attivo poawallet, incassi per negozio gestiti da Napay/POS. Nessun nuovo progetto Yii2 store-wallet. |
| SIP-006 | REJECTED | Bolt archiviato; scelta wallet gia chiusa in SIP-013/014/015. |
| SIP-007 | IN_PROGRESS | Nessun include esterno packages trovato nei bootstrap/manifest e sorgenti attive ispezionate. Restano catalogo/archiviazione e gate CI; non creare nuovi pacchetti per dipendenze dismesse. |
| SIP-008 | IN_PROGRESS | Env/secret mount, ruoli DB e controlli sono presenti; non verificata assenza globale di segreti storici e manca CI blocco leak/advisory. Gli alert GitHub legacy non sono prova automatica di vulnerabilita v2 ne motivo per ignorarli. |
| SIP-009 | IN_PROGRESS | Migration versionate e contratto/OpenAPI POS presenti; test cross-app esistono. Criterio esecuzione in CI non soddisfatto: nessun workflow nei quattro develop verificati. |
| SIP-010 | OPEN | Branch e script di rilascio esistono, ma pipeline obbligatorie/build-publish/promozione CI non risultano implementate. SIP-037 descrive automazione deploy, non CI gia attiva. |
| SIP-011 | IN_PROGRESS | DEP scrive manuali pubblici nel nuovo napay-docs-v2, fuori dal vecchio repo docs. Runbook tecnici restano nei repo/SIP e registri privati. Manuali ancora in lavorazione, non tutti integrati/rilasciati. |
| SIP-012 | COMPLETED | Bootstrap attivi Napay/web, POS/v2/web e wallet/web usano Yii2/vendor; deploy v2 presente. Restano sorgenti/profili legacy opzionali e relativa pulizia: non confondere permanenza nel Git con runtime in servizio. |
| SIP-013 | COMPLETED | Scelta poawallet motivata e gia applicata, non riaprire confronto con Bolt/Tokenpay archiviati. |
| SIP-014 | COMPLETED | Unificazione wallet gia conclusa; SSE/push e sicurezza successive hanno SIP separati. |
| SIP-015 | COMPLETED | Policy e archiviazione Bolt/Tokenpay/store-wallet confermate. Packages indicato da archiviare dopo verifica consumatori; non assegnare porting a repo archiviati. |
| SIP-016 | COMPLETED | Compose include per area, porte parametrizzate, Caddy auto-TLS locale/prod e governance orchestratore presenti. Un unico repository non significa fondere automaticamente i repository applicativi. |
| SIP-017 | COMPLETED | Fondazione chain2118 Besu/QBFT e contratto TTS presenti, deploy documentato. IBFT/sealers e parametri vecchi sono storici; backup periodico/explorer e nuovo token non riaprono il deploy base (SIP-038/036/028). |
| SIP-018 | IN_PROGRESS | Tabler, macroaree e primo lotto elenchi/profilo implementati. Restano copertura form/dettagli e verifica UI complessiva. Fix offline e select socio appartengono a branch separati, non ancora a develop. |
| SIP-019 | COMPLETED | MySQL dedicato, volumi, bootstrap/restore controllato, ruoli e prova generale presenti. Prima installazione da schema base e import v1 aggiunti in SIP-020/036; non e fallback implicito del restore v2. |
| SIP-020 | COMPLETED | Perimetro restore associazione, import, quote, verbali, ricevute e gateway pagamenti implementato. Mailing e incoerenza tariffe hanno ora SIP-041/042 separati; non dichiararli gia disponibili. |
| SIP-021 | COMPLETED | Sessioni, grant, catalogo, inviti/backoffice C4, lock/aperture e TTS presenti. Header e OpenAPI indicati come sola proposta/parziali nelle note iniziali sono obsoleti rispetto ai file attuali. |
| SIP-022 | COMPLETED | Provisioning account/store/POS, chiavi P3, worker/retry/fencing, impostazioni, xpub e webhook implementati, con prove regtest documentate. Non implica che ogni store legacy abbia xpub/mapping pronto in produzione. |
| SIP-023 | COMPLETED | Separazione soci PF/PG, gestore unico e operatori con account/email distinti applicata. Eccezione developer PF proposta in SIP-042 NON ancora implementata in develop. |
| SIP-024 | OPEN | Node unificato non implementato come proposto. Wallet usa invece Go/SSE (SIP-029), integrazione Napay futura SIP-027: chiarire eventuale esigenza Node residua, non avviare un secondo motore per inerzia. |
| SIP-025 | COMPLETED | Menu macroaree implementato e verificato; normalizzato IMPLEMENTED a COMPLETED. |
| SIP-026 | OPEN | Dashboard contiene riepiloghi/contatori; grafici per ruolo e relativa libreria non implementati nel perimetro ispezionato. |
| SIP-027 | OPEN | Napay usa polling/sweep. Collegamento listener Go al backend Napay non implementato; riusare SIP-029 invece di duplicare indicizzatore. |
| SIP-028 | OPEN | Token temporaneo/circuito chiuso e relative decisioni non implementati; ERC20 TTS corrente non e quel nuovo contratto. |
| SIP-029 | IN_PROGRESS | Go indexer e SSE wallet presenti in develop; web push2b e pulizia completa sorgenti/processi legacy restano da attestare/completare. |
| SIP-030 | COMPLETED | Wallet negozio, richieste approvazione/rifiuto, cron promemoria/purge e import merchant/store/casse presenti. Hotfix rifiuto dfa02eb4 e antenato di develop; nuove comunicazioni massive restano SIP-041. |
| SIP-031 | IN_PROGRESS | Seed perso TTS implementato; equivalente BTC non attestato. La motivazione BTC non ancora esistente e superata da SIP-033: definire parte BTC, non aspettare un modulo gia sviluppato. |
| SIP-032 | COMPLETED | Rete/token da env gia implementati; normalizzato FATTO a COMPLETED. |
| SIP-033 | COMPLETED | Passi1-6, backend/API, tasto/QR, storico, totali/ricevuta e collaudo regtest documentati. Pagamento reale BTC in produzione non provato in questo audit. |
| SIP-035 | COMPLETED | Cambio/reset password Napay/wallet gia integrati; 2FA e rehash esclusi dal perimetro chiuso. |
| SIP-036 | COMPLETED | Rilascio base v2 A-E e prova generale/passaggio documentati. Non e certificazione completa operativa: backup esterno, automazione e explorer hardening restano follow-up separati; pagamenti BTC/PayPal live completati non attestati. |
| SIP-037 | OPEN | Automazione VPS al merge solo proposta: nessun workflow di rilascio attestato in develop. Documentazione stessa ancora fuori dal develop orchestratore alla data di audit. |
| SIP-038 | IN_PROGRESS | Cifratura, upload TLS e set/manifest locale sviluppati e testati nel branch feature/backup-offsite, NON in develop. Restano set-upload/manifest remoto, timer, bucket vero e restore MySQL/Besu. |
| SIP-039 | OPEN | Retenzione/cancellazione account ancora proposta. Storico consensi A2 non equivale a cancellazione GDPR implementata o durate approvate. |
| SIP-040 | IN_PROGRESS | A e fix RV1-RV3 verificati, A2 commit821d0878 presente nel branch privacy locale: non antenati di develop. Restano review A2, wallet/POS, testi approvati e integrazione; CLA ora sospeso. |
| SIP-041 | OPEN | Perimetro comunicazioni/newsletter documentato in branch dedicato, nessuna campagna/coda implementata. Consenso marketing non prova esistenza della newsletter. |
| SIP-042 | OPEN | Tariffe PF/PG e developer PF merchant prod documentati in branch dedicato, codice non implementato. Nessuna identita, P.IVA o quota modificata da questo audit. |
| SIP-043 | OPEN | Footer wallet Napoli Blockchain e rimozione release richiesti e documentati; Logo::footer in develop mostra ancora attribuzione legacy e release. Nessun codice modificato. |

## Evidenze tecniche riproducibili

Le seguenti risorse risultano presenti negli alberi develop fissati sopra:

| Area | Repository e percorsi |
| --- | --- |
| Docker/gateway/porte | napay-project: docker-compose.yml, docker/compose/, docker-compose.prod.yml, deploy-gateway.sh, docker/gateway/prod/Caddyfile |
| PHP/Yii2 | napay: docker/Dockerfile, composer.lock, web/index.php; pos: v2/docker/Dockerfile, v2/composer.lock, v2/web/index.php; wallet: Dockerfile, composer.lock, web/index.php |
| DB/bootstrap/restore | napay: docker/deploy.sh, docker/mysql-tools.sh, docker/base-dataset/, tests/docker/bootstrap.sh, tests/docker/deploy-e2e.sh |
| Associazione | napay: components/legacy/LegacyImporter.php, controllers/AssociationController.php, components/association/MembershipRequests.php, MembershipReminders.php |
| POS e identita | napay: components/identity/AccountEligibility.php, MerchantActivation.php, components/pos/TerminalOpenings.php, tests/docker/pos-management.sh, pos-openings.sh |
| Provisioning | napay: components/btcpay/provisioning/ProvisioningWorker.php, tests/docker/btcpay-provisioning-e2e.sh |
| Contratti | pos: v2/docs/NAPAY-CONTRACT.md, v2/docs/pos-api.openapi.json, v2/tests/integration/ |
| BTC | napay: components/pos/btc/BtcPayments.php, tests/docker/pos-btc-payments.sh; pos: v2/controllers/SiteController.php, v2/docker/deploy.sh |
| Wallet realtime | poawallet: realtime/internal/indexer/indexer.go, realtime/internal/push/server.go, tests/chain/realtime-push.php |
| Seed perso TTS | napay: components/pos/tts/LostWallets.php; non attestata parte BTC equivalente |
| Chain | napay-project: docker/chain/prod/compose.yml e strumenti della chain |
| Backup locale | napay-project: backup-daily.sh, docker/systemd/napay-backup.service e .timer |
| CI | .github/workflows: zero file nei quattro develop ispezionati |

Comandi di riscontro (da adattare al repository indicato, non lanciano app):

```sh
git show origin/develop:docker-compose.prod.yml
git cat-file -e origin/develop:components/pos/TerminalOpenings.php
git merge-base --is-ancestor 7feb4160 origin/develop
git ls-tree -r --name-only origin/develop -- .github/workflows
bash tests/sip-consistency.sh
```

Sorgenti attive ispezionate non usano include verso packages esterno o Yii1;
un riferimento descrittivo nel README POS non e dipendenza runtime. I profili
legacy opzionali nell'orchestratore e i vecchi file nel repository restano:
la pulizia fisica non e stata eseguita o autorizzata dall'audit.

## Prossimo ordine operativo

1. Portare il solo hotfix pending da master a develop/linea privacy, tramite
   PR o integrazione autorizzata e test; non duplicare la correzione di CLA.
2. Concludere review A2 di CLA sul commit fissato, senza riprendere il suo
   agente sospeso o modificare il suo checkout.
3. Chiudere fix UI e relative PR gia preparate; separare preview da rilascio.
4. Riprendere SIP-038 C1: invio set + manifest cifrato remoto e ricevuta solo
   dopo tutti gli upload; poi job/timer opt-in e restore MySQL/Besu.
5. DEP prosegue manuali pubblici con funzionalita disponibili, segnala bug
   con riproduttore; newsletter/developer PF/footer nuovo rimangono proposte.

Priorita non autorizza merge, invii reali, modifica tariffe o attivazione sulla
VPS. Nessuna durata privacy, attribuzione fiscale o nuova funzione e approvata
implicitamente dalla normalizzazione degli stati.

## Controlli eseguiti sull'audit

- 42 schede (001..043, escluso034): stato/intestazione/indice/link concordi.
- Cinque casi negativi su copia temporanea: stato diverso dall'indice, ID
  duplicato, stato non previsto, link errato e riga indice senza scheda rifiutati.
- Verificata presenza degli specifici percorsi develop citati nelle evidenze.
- Sintassi shell e diff/whitespace controllati; nessuna suite applicativa o
  modifica dati necessaria per questa revisione documentale.

Riepilogo: 21 COMPLETED, 9 IN_PROGRESS, 10 OPEN, 2 REJECTED. Questi conteggi
non sono una percentuale di prontezza produzione e non sostituiscono i gate.

### Ulteriore disallineamento contratto POS verificato

In `pos@e710897:v2/docs/pos-api.openapi.json`, `info.description` dichiara
"No payment or opening endpoints implemented" e `x-contract-status` vale
`partial-backend-catalog-implemented`. Sono metadata di fase iniziale rimasti
nel contratto develop, non prova che manchi il backend. SIP-009 resta aperto
come lavoro in corso anche per riallineare operazioni/schemi OpenAPI ai
servizi presenti; non correggere soltanto il titolo lasciando API incomplete.
