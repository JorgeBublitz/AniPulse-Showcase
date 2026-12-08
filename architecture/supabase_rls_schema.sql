-- Schema completo sanitizado + políticas reais de Row Level Security (RLS) e
-- trigger de agregação de notas utilizadas no AniPulse (reconciliado 1:1 com ADR-002).
-- Cobre todas as 5 tabelas de domínio + tabela agregada `media_community_scores`.

CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username TEXT UNIQUE NOT NULL,
  avatar_url TEXT,
  top_four_ids INTEGER[] DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.library_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  media_id INTEGER NOT NULL,
  media_type TEXT NOT NULL CHECK (media_type IN ('ANIME', 'MANGA')),
  status TEXT NOT NULL CHECK (status IN ('WATCHING', 'COMPLETED', 'PLANNING', 'DROPPED', 'PAUSED')),
  progress INTEGER NOT NULL DEFAULT 0 CHECK (progress >= 0),
  score NUMERIC(3,1) CHECK (score >= 0 AND score <= 5),
  is_rewatch BOOLEAN NOT NULL DEFAULT FALSE,
  watched_on DATE,
  tags TEXT[] DEFAULT '{}',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, media_id, media_type)
);

CREATE TABLE IF NOT EXISTS public.media_reviews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  media_id INTEGER NOT NULL,
  media_type TEXT NOT NULL CHECK (media_type IN ('ANIME', 'MANGA')),
  rating NUMERIC(3,1) NOT NULL CHECK (rating >= 0.5 AND rating <= 5.0),
  body TEXT NOT NULL CHECK (char_length(body) <= 4000),
  contains_spoilers BOOLEAN NOT NULL DEFAULT FALSE,
  likes_count INTEGER NOT NULL DEFAULT 0 CHECK (likes_count >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.custom_lists (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL CHECK (char_length(title) BETWEEN 1 AND 120),
  description TEXT DEFAULT '',
  is_ranked BOOLEAN NOT NULL DEFAULT TRUE,
  is_public BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.custom_list_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  list_id UUID NOT NULL REFERENCES public.custom_lists(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  media_id INTEGER NOT NULL,
  media_type TEXT NOT NULL CHECK (media_type IN ('ANIME', 'MANGA')),
  rank_position INTEGER NOT NULL DEFAULT 1 CHECK (rank_position >= 1),
  note TEXT DEFAULT '',
  UNIQUE (list_id, media_id, media_type)
);

-- Tabela de agregação mantida exclusivamente por trigger SECURITY DEFINER (sem escrita direta pelo cliente)
CREATE TABLE IF NOT EXISTS public.media_community_scores (
  media_id INTEGER NOT NULL,
  media_type TEXT NOT NULL CHECK (media_type IN ('ANIME', 'MANGA')),
  avg_rating NUMERIC(3,2) NOT NULL DEFAULT 0,
  reviews_count INTEGER NOT NULL DEFAULT 0 CHECK (reviews_count >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (media_id, media_type)
);

-- ============================================================================
-- ATIVAÇÃO OBRIGATÓRIA DE ROW LEVEL SECURITY (6/6 tabelas)
-- ============================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.library_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.media_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_lists ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_list_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.media_community_scores ENABLE ROW LEVEL SECURITY;

-- 1. Profiles (leitura pública, escrita restrita ao dono)
CREATE POLICY "profiles_public_read"
  ON public.profiles FOR SELECT USING (true);

CREATE POLICY "profiles_owner_write"
  ON public.profiles FOR ALL
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- 2. Library Entries (isolamento estrito por usuário — anti-IDOR)
CREATE POLICY "library_owner_select"
  ON public.library_entries FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY "library_owner_insert"
  ON public.library_entries FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "library_owner_update"
  ON public.library_entries FOR UPDATE
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "library_owner_delete"
  ON public.library_entries FOR DELETE
  USING (auth.uid() = user_id);

-- 3. Media Reviews (leitura pública, mutação apenas pelo autor)
CREATE POLICY "reviews_public_read"
  ON public.media_reviews FOR SELECT USING (true);

CREATE POLICY "reviews_owner_write"
  ON public.media_reviews FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- 4. Custom Lists (listas públicas visíveis a todos; privadas apenas ao dono; escrita apenas pelo dono)
CREATE POLICY "custom_lists_read"
  ON public.custom_lists FOR SELECT
  USING (is_public = TRUE OR auth.uid() = user_id);

CREATE POLICY "custom_lists_owner_write"
  ON public.custom_lists FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- 5. Custom List Items (herda visibilidade da lista pai; escrita apenas pelo dono da lista)
CREATE POLICY "custom_list_items_read"
  ON public.custom_list_items FOR SELECT
  USING (
    auth.uid() = user_id
    OR EXISTS (
      SELECT 1 FROM public.custom_lists l
      WHERE l.id = list_id AND l.is_public = TRUE
    )
  );

CREATE POLICY "custom_list_items_owner_write"
  ON public.custom_list_items FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (
      SELECT 1 FROM public.custom_lists l
      WHERE l.id = list_id AND l.user_id = auth.uid()
    )
  );

-- 6. Community Scores (somente leitura pública; escrita bloqueada para clientes)
CREATE POLICY "community_scores_public_read"
  ON public.media_community_scores FOR SELECT USING (true);

-- ============================================================================
-- TRIGGER DE AGREGAÇÃO DE NOTAS DA COMUNIDADE (SECURITY DEFINER)
-- Recalcula tanto NEW quanto OLD caso um UPDATE altere media_id ou media_type.
-- ============================================================================
CREATE OR REPLACE FUNCTION public.recompute_media_community_score_for(
  p_media_id INTEGER,
  p_media_type TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.media_community_scores (media_id, media_type, avg_rating, reviews_count, updated_at)
  SELECT
    p_media_id,
    p_media_type,
    COALESCE(ROUND(AVG(rating)::numeric, 2), 0),
    COUNT(*),
    NOW()
  FROM public.media_reviews
  WHERE media_id = p_media_id AND media_type = p_media_type
  ON CONFLICT (media_id, media_type) DO UPDATE
    SET avg_rating = EXCLUDED.avg_rating,
        reviews_count = EXCLUDED.reviews_count,
        updated_at = NOW();
END;
$$;

CREATE OR REPLACE FUNCTION public.recompute_media_community_score()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.recompute_media_community_score_for(OLD.media_id, OLD.media_type);
  ELSIF TG_OP = 'INSERT' THEN
    PERFORM public.recompute_media_community_score_for(NEW.media_id, NEW.media_type);
  ELSIF TG_OP = 'UPDATE' THEN
    PERFORM public.recompute_media_community_score_for(NEW.media_id, NEW.media_type);
    IF OLD.media_id IS DISTINCT FROM NEW.media_id OR OLD.media_type IS DISTINCT FROM NEW.media_type THEN
      PERFORM public.recompute_media_community_score_for(OLD.media_id, OLD.media_type);
    END IF;
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_recompute_media_community_score ON public.media_reviews;
CREATE TRIGGER trg_recompute_media_community_score
  AFTER INSERT OR UPDATE OR DELETE ON public.media_reviews
  FOR EACH ROW
  EXECUTE FUNCTION public.recompute_media_community_score();
