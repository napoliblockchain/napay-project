# SIP-007 - Packages condivisi: da submodule legacy a dipendenze versionate

- Stato: IN_PROGRESS
- Area: Shared Libraries
- Repo: `packages`
- Branch target: `feature/v2-shared-libs`
- Segnalato: 2026-04-21

> Riconciliazione 2026-11-26: note iniziali e log precedenti sono storici.
> Stato, evidenze e residui correnti nella sezione finale e nel [riscontro develop](AUDIT-DEVELOP-2026-11-26.md).

## Contesto
`packages` e monorepo con submodule multipli (`.gitmodules`) usati trasversalmente da POS/Wallet/Bolt. L'accoppiamento via path filesystem rende fragile il deploy containerizzato e la gestione versioni.

## Proposta
- Definire librerie core da mantenere e librerie da dismettere.
- Convertire componenti necessari in pacchetti versionati (private registry o git tag).
- Ridurre dipendenze duplicate e path include hardcoded.
- Introdurre policy versioning semantico e changelog unificato.

## Criteri di accettazione
- Ogni app consuma librerie shared via dipendenze dichiarate, non include relativi a path host.
- Catalogo librerie core approvato (keep / refactor / retire).
- Lockfile e versioni riproducibili in CI.

## Impatto
- Repo `packages` e tutti i consumer (`pos`, `store-wallet`, `bolt`, `napay` se necessario).

## Note implementative
- Pianificare migrazione graduale: prima adapter compatibilita, poi rimozione include legacy.
- Valutare split in piu repo se i domini evolvono con cadenze diverse.

## Verifica repository
- Evidenze baseline:
- `/var/www/napay-project/packages/.gitmodules`
- `/var/www/napay-project/packages/README.md`

## Riconciliazione con develop - 2026-11-26

Nessun include esterno packages trovato nei bootstrap/manifest e sorgenti attive ispezionate. Restano catalogo/archiviazione e gate CI; non creare nuovi pacchetti per dipendenze dismesse.

Evidenze, SHA dei repository, limiti e integrazioni ancora mancanti:
[AUDIT-DEVELOP-2026-11-26.md](AUDIT-DEVELOP-2026-11-26.md).
Le note di esecuzione precedenti restano storiche; questo stato non attesta
un nuovo collaudo funzionale o un rilascio sulle VPS.
