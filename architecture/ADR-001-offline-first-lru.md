# ADR-001: Arquitetura Offline-First com Cache LRU e Auto-Sync

- **Status:** Aceito (em produção no AniPulse)
- **Contexto:** Aplicativos móveis de catálogo (consumindo AniList GraphQL API) sofrem com rate-limiting, latência em redes móveis e uso offline.
- **Decisão:**
  1. Manter cache LRU local (capacidade limitada a 80 páginas) para resultados de catálogo/detalhes, evitando crescimento ilimitado de RAM/disco.
  2. Persistir biblioteca pessoal (`library_entries`), diário (`diary_entries`), Top 4 Favoritos e listas customizadas localmente com `SharedPreferences` / storage estruturado e sincronizar em segundo plano com Supabase Postgres assim que o usuário autentica ou reconecta.
  3. Resolução de conflitos determinística por `updated_at` (Last-Write-Wins com timestamp UTC do servidor na gravação remota).
- **Consequências:**
  - Tempo de abertura < 150ms com dados locais.
  - Experiência funcional offline sem bloquear o usuário em telas de login obrigatórias.
  - Complexidade adicional gerenciada por fila de reconciliação idempotente no `CloudSyncService`.
