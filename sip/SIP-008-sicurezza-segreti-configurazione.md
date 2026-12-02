# SIP-008 - Sicurezza: secret management e configurazioni sensibili

- Stato: IN_PROGRESS
- Area: Security
- Repo: `napay, pos, store-wallet, bolt`
- Branch target: `feature/v2-yii2-php83-docker`
- Segnalato: 2026-04-21

> Riconciliazione 2026-11-26: note iniziali e log precedenti sono storici.
> Stato, evidenze e residui correnti nella sezione finale e nel [riscontro develop](AUDIT-DEVELOP-2026-11-26.md).

## Contesto
Sono presenti configurazioni sensibili nel codice legacy (SMTP credentials e altri parametri). La nuova piattaforma richiede segregazione completa dei segreti e controlli standard di sicurezza runtime.

## Proposta
- Spostare tutti i segreti fuori repository (env file cifrati, vault, secret provider).
- Introdurre rotazione credenziali e policy minima privilegi.
- Uniformare logging security, rate limiting, CSRF/CORS/cookie policy.
- Introdurre scanning SAST e dependency audit in pipeline.

## Criteri di accettazione
- Nessun secret hardcoded in repository applicativi.
- Checklist security baseline superata per ogni repo.
- Pipeline blocca merge in presenza di secret leak o vulnerability critica.

## Impatto
- Config applicative, Docker secrets, pipeline CI, procedure operative.

## Note implementative
- Prima fase: censimento segreti e revoca credenziali esposte.
- Seconda fase: onboarding secret manager e policy rotate.

## Verifica repository
- Evidenze baseline:
- `/var/www/napay-project/store-wallet/protected/config/main.php`
- `/var/www/napay-project/bolt/protected/config/main.php`
- `/var/www/napay-project/napay/config/db.php`

## Riconciliazione con develop - 2026-11-26

Env/secret mount, ruoli DB e controlli sono presenti; non verificata assenza globale di segreti storici e manca CI blocco leak/advisory. Gli alert GitHub legacy non sono prova automatica di vulnerabilita v2 ne motivo per ignorarli.

Evidenze, SHA dei repository, limiti e integrazioni ancora mancanti:
[AUDIT-DEVELOP-2026-11-26.md](AUDIT-DEVELOP-2026-11-26.md).
Le note di esecuzione precedenti restano storiche; questo stato non attesta
un nuovo collaudo funzionale o un rilascio sulle VPS.
