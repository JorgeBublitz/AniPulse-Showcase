# ADR-002: Isolamento Multi-Usuário com PostgreSQL Row Level Security (RLS)

- **Status:** Aceito (em produção no AniPulse)
- **Contexto:** O cliente Flutter comunica-se diretamente com o Supabase PostgREST/RPC utilizando o JWT do usuário autenticado (Email ou Google OAuth). Sem isolamento em nível de banco, qualquer cliente malicioso poderia tentar ler ou alterar registros de outro usuário (IDOR).
- **Decisão:**
  1. Habilitar `ALTER TABLE ... ENABLE ROW LEVEL SECURITY` em **todas as 5 tabelas de domínio** (`profiles`, `library_entries`, `media_reviews`, `custom_lists`, `custom_list_items`) e na **1 tabela agregada** (`media_community_scores`) — totalizando 6 tabelas protegidas.
  2. Políticas de escrita (`INSERT`, `UPDATE`, `DELETE`) exigem estritamente `auth.uid() = user_id`.
  3. Perfis e reviews públicos possuem leitura controlada (`SELECT USING (true)`), enquanto entradas privadas da biblioteca são restritas ao próprio dono (`auth.uid() = user_id`).
  4. Agregações de nota da comunidade (`media_community_scores`) são calculadas via triggers/RPCs no PostgreSQL, impedindo manipulação direta pelo cliente.
- **Evidência verificável:** Consulte [supabase_rls_schema.sql](./supabase_rls_schema.sql).
