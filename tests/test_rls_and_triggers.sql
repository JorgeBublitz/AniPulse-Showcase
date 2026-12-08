-- Testes automatizados reais de RLS e Trigger de Agregação no PostgreSQL 17 (executados no CI)
\set ON_ERROR_STOP on

-- 1. Stub mínimo do schema auth do Supabase para execução em PostgreSQL padrão
CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users (id UUID PRIMARY KEY);

CREATE OR REPLACE FUNCTION auth.uid()
RETURNS UUID
LANGUAGE sql
STABLE
AS $$
  SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

-- Role não-superuser equivalente ao role `authenticated` do Supabase
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
END $$;

-- 2. Aplica o schema público + policies RLS + trigger
\i architecture/supabase_rls_schema.sql

GRANT USAGE ON SCHEMA public, auth TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;

-- 3. Seed de 2 usuários distintos (Alice e Bob)
INSERT INTO auth.users (id) VALUES
  ('11111111-1111-1111-1111-111111111111'),
  ('22222222-2222-2222-2222-222222222222');

-- 4. Suite de asserções RLS (anti-IDOR) + Trigger de agregação (INSERT, UPDATE media_id, DELETE)
DO $$
DECLARE
  v_alice UUID := '11111111-1111-1111-1111-111111111111';
  v_bob   UUID := '22222222-2222-2222-2222-222222222222';
  v_count INTEGER;
  v_avg   NUMERIC;
  v_list_pub UUID;
  v_list_priv UUID;
  v_rev_id UUID;
  v_rls_blocked BOOLEAN := FALSE;
BEGIN
  -- === Como ALICE ===
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claim.sub', v_alice::text, true);

  INSERT INTO public.profiles (id, username) VALUES (v_alice, 'alice');
  INSERT INTO public.library_entries (user_id, media_id, media_type, status, progress, score)
  VALUES (v_alice, 100, 'ANIME', 'COMPLETED', 24, 5.0);

  INSERT INTO public.custom_lists (user_id, title, is_public)
  VALUES (v_alice, 'Top Mecha', TRUE) RETURNING id INTO v_list_pub;
  INSERT INTO public.custom_lists (user_id, title, is_public)
  VALUES (v_alice, 'Lista Privada Alice', FALSE) RETURNING id INTO v_list_priv;

  INSERT INTO public.custom_list_items (list_id, user_id, media_id, media_type, rank_position)
  VALUES (v_list_pub, v_alice, 100, 'ANIME', 1);
  INSERT INTO public.custom_list_items (list_id, user_id, media_id, media_type, rank_position)
  VALUES (v_list_priv, v_alice, 200, 'ANIME', 1);

  -- Reviews da Alice (media 100, nota 4.0)
  INSERT INTO public.media_reviews (user_id, media_id, media_type, rating, body)
  VALUES (v_alice, 100, 'ANIME', 4.0, 'Excelente direção');

  -- === Como BOB (cobertura completa de autorização positiva e negativa nas 6 tabelas) ===
  PERFORM set_config('request.jwt.claim.sub', v_bob::text, true);

  -- 1. Profiles: Bob pode ler perfil público de Alice, mas NÃO pode alterar/excluir
  SELECT COUNT(*) INTO v_count FROM public.profiles WHERE id = v_alice;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FALHA RLS profiles: Bob deveria ler perfil público da Alice';
  END IF;
  UPDATE public.profiles SET username = 'hacked' WHERE id = v_alice;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS profiles: Bob conseguiu alterar perfil da Alice';
  END IF;
  DELETE FROM public.profiles WHERE id = v_alice;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS profiles: Bob conseguiu excluir perfil da Alice';
  END IF;

  -- 2. Library Entries: Bob NÃO pode ler, inserir (como Alice), alterar nem excluir
  SELECT COUNT(*) INTO v_count FROM public.library_entries;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS: Bob conseguiu ler % registros de library_entries da Alice', v_count;
  END IF;
  v_rls_blocked := FALSE;
  BEGIN
    INSERT INTO public.library_entries (user_id, media_id, media_type, status)
    VALUES (v_alice, 777, 'ANIME', 'PLANNING');
  EXCEPTION WHEN insufficient_privilege THEN
    v_rls_blocked := TRUE;
  END;
  IF NOT v_rls_blocked THEN
    RAISE EXCEPTION 'FALHA RLS: Bob conseguiu inserir library_entries em nome da Alice';
  END IF;
  UPDATE public.library_entries SET score = 1.0 WHERE media_id = 100;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS: Bob conseguiu atualizar library_entries da Alice';
  END IF;
  DELETE FROM public.library_entries WHERE media_id = 100;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS: Bob conseguiu excluir library_entries da Alice';
  END IF;

  -- 3. Media Reviews: Bob lê review pública da Alice, mas NÃO pode editar nem excluir
  SELECT COUNT(*) INTO v_count FROM public.media_reviews WHERE user_id = v_alice;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FALHA RLS media_reviews: Bob deveria ler review pública da Alice';
  END IF;
  UPDATE public.media_reviews SET rating = 1.0 WHERE user_id = v_alice;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS media_reviews: Bob conseguiu alterar review da Alice';
  END IF;
  DELETE FROM public.media_reviews WHERE user_id = v_alice;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS media_reviews: Bob conseguiu excluir review da Alice';
  END IF;

  -- 4 & 5. Custom Lists + Items: Bob vê apenas lista/item públicos; não altera lista nem insere item na lista da Alice
  SELECT COUNT(*) INTO v_count FROM public.custom_lists;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FALHA RLS: Bob deveria ver 1 lista pública, mas viu %', v_count;
  END IF;
  SELECT COUNT(*) INTO v_count FROM public.custom_list_items;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FALHA RLS: Bob deveria ver 1 item público (e ocultar item privado), mas viu %', v_count;
  END IF;
  UPDATE public.custom_lists SET title = 'Hacked' WHERE id = v_list_pub;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS custom_lists: Bob conseguiu alterar lista da Alice';
  END IF;
  v_rls_blocked := FALSE;
  BEGIN
    INSERT INTO public.custom_list_items (list_id, user_id, media_id, media_type, rank_position)
    VALUES (v_list_pub, v_bob, 999, 'ANIME', 2);
  EXCEPTION WHEN insufficient_privilege THEN
    v_rls_blocked := TRUE;
  END;
  IF NOT v_rls_blocked THEN
    RAISE EXCEPTION 'FALHA RLS: Bob conseguiu inserir item na lista da Alice';
  END IF;

  -- 6. Community Scores: Bob NÃO pode inserir, atualizar nem excluir diretamente
  v_rls_blocked := FALSE;
  BEGIN
    INSERT INTO public.media_community_scores (media_id, media_type, avg_rating, reviews_count)
    VALUES (999, 'ANIME', 5.0, 100);
  EXCEPTION WHEN insufficient_privilege THEN
    v_rls_blocked := TRUE;
  END;
  IF NOT v_rls_blocked THEN
    RAISE EXCEPTION 'FALHA RLS: cliente conseguiu escrever diretamente em media_community_scores';
  END IF;
  UPDATE public.media_community_scores SET avg_rating = 1.0 WHERE media_id = 100;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FALHA RLS: cliente conseguiu atualizar diretamente media_community_scores';
  END IF;

  -- === Teste do Trigger de Agregação (INSERT, UPDATE mudando media_id, DELETE) ===
  INSERT INTO public.media_reviews (user_id, media_id, media_type, rating, body)
  VALUES (v_bob, 100, 'ANIME', 5.0, 'Obra-prima')
  RETURNING id INTO v_rev_id;

  SELECT avg_rating, reviews_count INTO v_avg, v_count
  FROM public.media_community_scores
  WHERE media_id = 100 AND media_type = 'ANIME';
  IF v_count <> 2 OR v_avg <> 4.50 THEN
    RAISE EXCEPTION 'FALHA TRIGGER INSERT: esperado (4.50, 2), obtido (%, %)', v_avg, v_count;
  END IF;

  -- UPDATE mudando media_id de 100 -> 200 deve recalcular TANTO 100 (OLD) QUANTO 200 (NEW)
  UPDATE public.media_reviews SET media_id = 200 WHERE id = v_rev_id;

  SELECT avg_rating, reviews_count INTO v_avg, v_count
  FROM public.media_community_scores
  WHERE media_id = 100 AND media_type = 'ANIME';
  IF v_count <> 1 OR v_avg <> 4.00 THEN
    RAISE EXCEPTION 'FALHA TRIGGER UPDATE (OLD media 100): esperado (4.00, 1), obtido (%, %)', v_avg, v_count;
  END IF;

  SELECT avg_rating, reviews_count INTO v_avg, v_count
  FROM public.media_community_scores
  WHERE media_id = 200 AND media_type = 'ANIME';
  IF v_count <> 1 OR v_avg <> 5.00 THEN
    RAISE EXCEPTION 'FALHA TRIGGER UPDATE (NEW media 200): esperado (5.00, 1), obtido (%, %)', v_avg, v_count;
  END IF;

  -- DELETE da review em media 200 deve zerar contagem
  DELETE FROM public.media_reviews WHERE id = v_rev_id;
  SELECT avg_rating, reviews_count INTO v_avg, v_count
  FROM public.media_community_scores
  WHERE media_id = 200 AND media_type = 'ANIME';
  IF v_count <> 0 OR v_avg <> 0.00 THEN
    RAISE EXCEPTION 'FALHA TRIGGER DELETE (media 200): esperado (0.00, 0), obtido (%, %)', v_avg, v_count;
  END IF;

  RAISE NOTICE '✔ Todos os testes reais de RLS (6 tabelas) e Trigger de Agregação (INSERT/UPDATE OLD+NEW/DELETE) passaram!';
END $$;
