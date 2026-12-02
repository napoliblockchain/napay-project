# SIP-011 - Documentazione tecnica e operativa della nuova piattaforma

- Stato: IN_PROGRESS
- Area: Docs
- Repo: `docs`
- Branch target: `feature/v2-docs-modernization`
- Segnalato: 2026-04-21

> Riconciliazione 2026-11-26: note iniziali e log precedenti sono storici.
> Stato, evidenze e residui correnti nella sezione finale e nel [riscontro develop](AUDIT-DEVELOP-2026-11-26.md).

## Contesto
La documentazione attuale copre soprattutto manuali utente e note storiche. La migrazione v2 richiede documentazione tecnica operativa orientata a sviluppo, deploy, incident e manutenzione.

## Proposta
- Riorganizzare docs in sezioni:
  - architettura v2
  - setup locale docker
  - configurazione ambienti
  - runbook operativi
  - troubleshooting
  - changelog migrazione
- Mantenere collegamento con manuali utente esistenti.

## Criteri di accettazione
- Esiste guida unica per bootstrap ambiente da zero.
- Esistono runbook minimi per deploy, rollback, incident response.
- Ogni repo ha link a sezione docs tecnica corrispondente.

## Impatto
- Repo `docs`, onboarding team, operations quotidiane.

## Note implementative
- Usare convenzioni naming e versioning coerenti con branch/release v2.
- Preferire diagrammi semplici e checklist operative.

## Verifica repository
- Evidenze baseline:
- `/var/www/napay-project/docs/README.md`
- `/var/www/napay-project/docs/docs/updates-napay.md`
- `/var/www/napay-project/docs/docs/updates-pos.md`
- `/var/www/napay-project/docs/docs/updates-wallet.md`
- `/var/www/napay-project/docs/docs/updates-bolt.md`

## Riconciliazione con develop - 2026-11-26

DEP scrive manuali pubblici nel nuovo napay-docs-v2, fuori dal vecchio repo docs. Runbook tecnici restano nei repo/SIP e registri privati. Manuali ancora in lavorazione, non tutti integrati/rilasciati.

Evidenze, SHA dei repository, limiti e integrazioni ancora mancanti:
[AUDIT-DEVELOP-2026-11-26.md](AUDIT-DEVELOP-2026-11-26.md).
Le note di esecuzione precedenti restano storiche; questo stato non attesta
un nuovo collaudo funzionale o un rilascio sulle VPS.
