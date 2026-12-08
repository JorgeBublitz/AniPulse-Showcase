-- Schema sanitizado + políticas reais de Row Level Security (RLS) utilizadas no AniPulse
-- Demonstra isolamento multi-tenant / anti-IDOR diretamente no PostgreSQL (Supabase).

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

-- Ativação obrigatória de RLS
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.library_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.media_reviews ENABLE ROW LEVEL SECURITY;

-- Policies: Profiles (leitura pública, escrita restrita ao dono)
CREATE POLICY "profiles_public_read"
  ON public.profiles FOR SELECT USING (true);

CREATE POLICY "profiles_owner_write"
  ON public.profiles FOR ALL
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- Policies: Library Entries (isolamento estrito por usuário — anti-IDOR)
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

-- Policies: Reviews (leitura pública, mutação apenas pelo autor)
CREATE POLICY "reviews_public_read"
  ON public.media_reviews FOR SELECT USING (true);

CREATE POLICY "reviews_owner_write"
  ON public.media_reviews FOR ALL
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);
