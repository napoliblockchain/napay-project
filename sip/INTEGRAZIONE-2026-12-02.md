# Preparazione integrazione main/master - 2026-12-02

## Perimetro e ownership

Demo conclusa. CLA mantiene i tre branch locali release/2026-12-02; COD
consegna fix ricerca soci, review privacy e questo riallineamento documentale.
Nessun push, merge in main/master o deploy eseguito da COD in questa tranche.
I branch di rilascio sono candidati locali, non prova del contenuto della VPS.

## Base documentale

Questo branch nasce da orchestratore release/2026-12-02 a 4beabe4, non dal
vecchio main f0f2e7e. Mantiene documenti SIP-037..042, codice backup e patch
chain-rpc-token gia assemblati da CLA. Riporta normalizzazione stati e prove
dell'audit 2026-11-26 senza sostituire le aggiunte recenti di SIP-015/036/038/040.
Aggiunge SIP-043 e SIP-044 (proposte, non funzionalita implementate).

L'audit AUDIT-DEVELOP-2026-11-26.md resta una fotografia datata: il gap pending
member master/develop riguarda gli SHA allora verificati, non una nuova
segnalazione da correggere duplicando il codice. Stato COMPLETED riguarda il
perimetro specifico, non garantisce assenza di bug o integrazione dell'ultimo
branch. Verifica automatica: 43 SIP, 034 non assegnato.

## Candidati preparati da CLA

| Repository | Candidato locale osservato | Contenuto |
| --- | --- | --- |
| napay-project | 4beabe4 | SIP privacy/newsletter/quote, backup offsite inerte, patch RPC BCLK |
| napay | 4b95307e | master + branding offline; privacy e ricerca soci ancora da integrare |
| poawallet | 9271789 | main + branding offline |

POS senza nuova modifica assegnata in questa tranche. Non incorporare il
repository separato blockcert-worker come sorgente Napay.

## BCLK

feature/chain-rpc-token 7d0cb1f modifica soltanto
`docker/chain/prod/{Caddyfile,compose.yml,.env.example}`. Gia contenuto nel
candidato orchestratore di CLA. Header Bearer consente RPC POST ai client
senza IP fisso; Authorization rimosso prima di Besu, IP allowlist mantenuta.
Il coordinamento documenta applicazione alla VPS chain da parte dell'utente
il 01/12: non ripetuta o riverificata live da COD.

Il ponte RPC locale BlockCert e i cambi DNS sono documentati nel coordinamento,
non autorizzano riavvii o nuove modifiche a gateway/DNS. Explorer WIP escluso:
modifica gli stessi file chain e necessita integrazione separata.

## Consegna COD: ricerca soci

Napay fix/payment-member-search, commit 7f05b5d9, quattro file.
Select2 esistente sul campo socio in registra pagamento; nessuna modifica a
controller, autorizzazioni, POST, ID o CSRF. Runner configurabile con
NAPAY_UI_PHP_IMAGE, default immagine Napay locale esistente.

Eseguiti il 02/12: 8 check rendering, interazione Chrome su ricerca nome/email,
tastiera, ID inviato, XSS e viewport; larghezze effettive 1280 e 500px
(390 richiesta ma limitata da Chrome). PHP lint e git diff --check verdi.
Nessun pagamento creato. Nessun aggiornamento PHP o dipendenze.

## Review privacy A2: blocco RV-A2-1

Commit esaminato 821d0878, snapshot isolato. Suite originale eseguita:
49 documenti legali, 23 storico consensi, 2 gara prime bozze: verdi.
Non equivalgono a nuova runtime completa o test browser privacy.

Difetto riprodotto su HTTP reale e MySQL usa-e-getta: due sessioni indipendenti
dello stesso account inviano marketing=1 partendo da 0. actionMarketing legge
senza lock, confronta e poi aggiorna: entrambe 302, due eventi given anziche
uno. Il contratto richiede un evento per transizione, non per ogni POST.

Probe trattiene lock della riga mentre avvia i due POST, poi lo rilascia;
entrambi hanno letto il vecchio stato. Log locale non versionato:
/tmp/napay-a2-race-20261202.log. Snapshot/probe individuabile da
/tmp/napay-a2-review-20261202.path (fixture, nessun DB condiviso).

CLA deve serializzare lettura autorevole, confronto, aggiornamento ed evento
con lock secondo pattern esistente; aggiungere test regressivo concorrente.
COD non ha modificato SiteController o il checkout privacy di CLA.
A2 NON approvata fino al fix e alla nuova verifica. Il resto del candidato
puo essere tenuto separato, senza spacciare A2 per gia integrata.

## Prossimi passi

1. CLA prende 7f05b5d9 nel release Napay e verifica il diff integrato.
2. CLA corregge RV-A2-1; COD riesamina il commit e riesegue test pertinenti.
3. CLA integra questa riconciliazione nel release orchestratore con review.
4. Check finale di tutti i candidati, PR e passaggio main/master coordinati;
   nessun explorer WIP o attivazione automatica di offsite/newsletter/Lightning.
5. Deploy separato con backup e rollback approvati: merge non significa deploy.
