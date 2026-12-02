# SIP-009 - Database e contratti API tra applicazioni

- Stato: IN_PROGRESS
- Area: Data / Integration
- Repo: `napay, pos, store-wallet, bolt`
- Branch target: `feature/v2-yii2-php83-docker`
- Segnalato: 2026-04-21

> Riconciliazione 2026-11-26: note iniziali e log precedenti sono storici.
> Stato, evidenze e residui correnti nella sezione finale e nel [riscontro develop](AUDIT-DEVELOP-2026-11-26.md).

## Contesto
Le applicazioni condividono dominio dati e flussi operativi (merchant, POS, wallet, transazioni). La migrazione rischia regressioni se non vengono formalizzati schema, ownership dati e contratti API.

## Proposta
- Definire ownership tabelle e boundary per servizio.
- Introdurre specifica API versionata per integrazioni tra app.
- Pianificare migration DB con rollback e test dati reali anonimizzati.
- Definire idempotenza e tracciabilita per eventi critici (pagamento, sync, invio token).

## Criteri di accettazione
- Schema dati target documentato e versionato.
- Contratti API interni documentati (request/response/error codes).
- Test integrazione cross-app verdi in CI.

## Impatto
- Database MySQL, layer model/repository, controller API, job asincroni.

## Note implementative
- Evitare migration big bang non reversibili.
- Definire piani di reconciliation dati tra legacy e v2 nel periodo di coesistenza.

## Verifica repository
- Da completare durante analisi schema e API correnti.

## Riconciliazione con develop - 2026-11-26

Migration versionate e contratto/OpenAPI POS presenti; test cross-app esistono. Criterio esecuzione in CI non soddisfatto: nessun workflow nei quattro develop verificati.

Evidenze, SHA dei repository, limiti e integrazioni ancora mancanti:
[AUDIT-DEVELOP-2026-11-26.md](AUDIT-DEVELOP-2026-11-26.md).
Le note di esecuzione precedenti restano storiche; questo stato non attesta
un nuovo collaudo funzionale o un rilascio sulle VPS.

Disallineamento verificato nel contratto POS in develop:
`v2/docs/pos-api.openapi.json` dichiara ancora
`partial-backend-catalog-implemented` e "No payment or opening endpoints
implemented", mentre backend/aperture/pagamenti sono presenti. Quindi resta
anche riallineamento OpenAPI, non solo il gate CI. Non basta cambiare una
etichetta: schemi e operazioni devono corrispondere alle API effettive.
