<div align="center">

<img src="assets/anipulse-banner.svg" alt="AniPulse — Tracker Social de Animes, Mangás e Dubladores PT-BR" width="100%" />

<h1>AniPulse</h1>

<p>
  <strong>Catálogo, Diário Cronológico, Listas Personalizadas, Dubladores PT-BR e Comunidade para fãs de Animes &amp; Mangás</strong>
</p>

<p>
  <a href="#visão-geral">Visão Geral</a> ·
  <a href="#demonstração-visual">Telas</a> ·
  <a href="#experiência-estilo-letterboxd">Letterboxd Edition</a> ·
  <a href="#arquitetura-e-offline-first">Arquitetura</a> ·
  <a href="#desafios-de-engenharia-resolvidos">Engenharia</a> ·
  <a href="#stack-técnica">Stack</a> ·
  <a href="LICENSE">Licença MIT</a>
</p>

</div>

---

> [!NOTE]
> Este repositório público reúne a documentação de produto, visão arquitetural, capturas de tela reais e evolução do **AniPulse** — aplicativo mobile (Android) e Web desenvolvido em **Flutter + Supabase**, otimizado com APK Release de **11,9 MB** (R8 Minify + Shrink Resources + Split ABI `arm64-v8a`).
>
> **Status atual:** o código-fonte permanece em repositório privado e o projeto Supabase de demonstração está pausado no momento (sem demo pública clicável por ora); walkthrough ao vivo disponível em entrevistas.

---

## Case em 5 frases

1. **Problema:** Trackers tradicionais de anime têm visual de planilha, falham offline e ignoram o protagonismo da dublagem brasileira (`PT-BR`).
2. **Solução:** Construí o **AniPulse** em Flutter 3.29 + Supabase (Android/Web) com experiência inspirada no Letterboxd, perfil dedicado de dubladores PT-BR, Diário cronológico e *AniPulse Wrapped*.
3. **Decisão-chave:** Implementei cache LRU offline-first (até 80 páginas) com sincronização automática ao voltar a rede e isolamento multi-usuário no banco via PostgreSQL RLS — documentados em [ADR-001](./architecture/ADR-001-offline-first-lru.md) e [ADR-002](./architecture/ADR-002-supabase-rls.md).
4. **Prova real de qualidade:** Build release enxuto de **11,9 MB** (R8 + Split ABI), 11 testes automatizados (`flutter test`), testes SQL de RLS/triggers e CI ativo no GitHub Actions.
5. **Próximo passo natural:** Publicação contínua na Play Store com recomendações colaborativas baseadas no histórico do diário.

---

## Visão Geral

A maioria dos trackers populares de anime (como *MyAnimeList* e clientes de *AniList*) enfrenta as mesmas reclamações na Google Play Store Brasil: interface estilo planilha, textos inteiros em inglês, zero destaque para a **dublagem brasileira (PT-BR)**, confusão na ordem de temporadas/filmes e falha ao abrir páginas sem internet.

O **AniPulse** nasceu para unir a experiência cinematográfica e viciante do **Letterboxd** com um motor **Offline-First** em Flutter, **Supabase Auth + Postgres RLS** e foco total no público brasileiro:

- **Identidade Midnight Obsidian + Electric Indigo & Cyan**: design poster-first com Split-Hero cinematográfico, galerias com zoom fullscreen e navegação fluida.
- **Dublagem PT-BR em primeiro plano**: ao abrir qualquer personagem, o dublador brasileiro aparece em destaque (com bandeira e badge `PT-BR`), seguido pela voz original japonesa e demais idiomas — e tocar no dublador lista todas as obras e personagens que ele dublou.
- **Navegação em grafo completo**: `Anime → Personagem → Obras onde aparece → Mangá/Sequência → Dublador → Outros Personagens`, com botão 🏠 **Início** em 1 toque.
- **100% pronto para uso diário no celular**: APK enxuto de **11,9 MB**, cache LRU automático de até 80 páginas visitadas e sincronização automática com o Supabase quando a rede volta.

---

## Demonstração Visual

<p align="center">
  <img src="assets/demo.gif" alt="Walkthrough do AniPulse — Home, Dubladores PT-BR, Wrapped e Offline-First" width="85%" />
</p>

<div align="center">
<table>
  <tr>
    <td align="center" width="33%">
      <img src="assets/screenshots/01-home.png" alt="Home Split-Hero e Calendário" width="240" /><br/>
      <sub><strong>Home Editorial &amp; Calendário</strong><br/>Split-Hero, Continuar da Lista e Contagem Regressiva</sub>
    </td>
    <td align="center" width="33%">
      <img src="assets/screenshots/02-anime-detail.png" alt="Detalhes do Anime com Tradução PT-BR e Streaming" width="240" /><br/>
      <sub><strong>Detalhes Cinematográficos</strong><br/>Tradutor PT-BR, Trailer, Streaming e Relações</sub>
    </td>
    <td align="center" width="33%">
      <img src="assets/screenshots/03-voice-actor.png" alt="Perfil do Dublador e Papéis" width="240" /><br/>
      <sub><strong>Dubladores PT-BR &amp; Original</strong><br/>Perfil completo e lista de personagens dublados</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="assets/screenshots/04-wrapped.png" alt="Perfil e AniPulse Wrapped" width="240" /><br/>
      <sub><strong>Perfil &amp; AniPulse Wrapped</strong><br/>Top 4 Favoritos, horas assistidas e histograma 1–10</sub>
    </td>
    <td align="center" width="33%">
      <img src="assets/screenshots/05-auth-supabase.png" alt="Login Supabase e Google OAuth" width="240" /><br/>
      <sub><strong>Supabase Auth &amp; Google OAuth</strong><br/>Login na nuvem, força de senha e RLS</sub>
    </td>
    <td align="center" width="33%">
      <img src="assets/screenshots/06-offline-cache.png" alt="Central Offline-First" width="240" /><br/>
      <sub><strong>Offline-First Automático</strong><br/>Cache LRU de páginas visitadas + Auto-Sync</sub>
    </td>
  </tr>
</table>
</div>

---

## Experiência Estilo Letterboxd

O **AniPulse** traz as funcionalidades mais queridas do Letterboxd adaptadas ao universo de animes e mangás:

| Recurso | Como funciona no AniPulse |
| :--- | :--- |
| **Top 4 Favoritos** | 4 slots fixos lado a lado no topo do perfil exibindo seus 4 títulos favoritos de todos os tempos. |
| **Diário Cronológico (`Diary`)** | Registre qualquer anime/mangá com data, nota em meias-estrelas (`0.5★` a `5.0★`), flag **Rewatch 🔁**, curtida ❤️, anotação e `#tags` — agrupado por mês e dia. |
| **Listas Personalizadas** | Crie coleções temáticas (ex.: *"Top Dublagens PT-BR"*, *"Para Chorar"*) em modo livre ou **Ranqueado (`#1`, `#2`, `#3`...)** com colagem de pôsteres. |
| **AniPulse Wrapped & Share** | Tempo total assistido em horas/dias, capítulos lidos, histograma das notas `1–10` e **Card Compartilhável** estilo Stories. |
| **Comunidade & Spoiler Shield** | Nota média própria dos usuários do AniPulse + mini-reviews com curtidas ❤️ e ocultação automática de spoilers (*"Toque para revelar"*). |
| **Afinidade com Amigos** | Compare sua lista na nuvem pelo `@usuário` (via RPC segura no Supabase) ou por código offline para calcular a `% de afinidade` e títulos em comum. |
| **Importador AniList (1 Clique)** | Importe toda a sua biblioteca pública do AniList (animes, mangás, notas e progresso) em segundos. |

---

## Desafios de Engenharia Resolvidos

1. **Resiliência de APIs com Circuit Breaker + Fallback Automático**
   - A API pública `Jikan v4` sofre timeouts e rate-limits frequentes. O `ApiService` implementa timeout de 4s, circuit-breaker de 5 minutos e fallback transparente para a **AniList GraphQL API** mapeando os mesmos modelos de domínio.
2. **Offline-First Real com Cache LRU + Auto-Sync**
   - Em vez de bloquear a tela quando sem internet, cada resposta GraphQL, tradução PT-BR e catálogo é gravada em cache local LRU (até 80 páginas visitadas). Alterações feitas offline na biblioteca sincronizam automaticamente com o **Supabase** assim que o `connectivity_plus` detecta reconexão.
3. **Segurança no Banco (Postgres + Row Level Security)**
   - Tabelas `public.profiles`, `public.library_entries` e `public.media_reviews` protegidas por RLS, view agregada `public.media_community_scores` com `security_invoker = true`, trigger `private.handle_new_user()` em schema privado e validação com **0 alertas** no Supabase Security Advisor.
4. **Otimização Extrema de Bundle Android**
   - Build Release com `isMinifyEnabled = true` (R8), `isShrinkResources = true`, `--split-per-abi` e tree-shaking de ícones (99,1% de redução em `MaterialIcons`), resultando em um APK de **11,9 MB** para `arm64-v8a`.

---

## Arquitetura e Offline-First

```mermaid
flowchart LR
  UI["Flutter App (Android / Web)"] --> Cache["OfflineCacheService (LRU 80 pgs + Catálogo)"]
  UI --> Lib["UserLibraryService + DiaryAndListsService"]
  UI --> Auth["AuthService (Supabase Auth + Google OAuth)"]
  Cache <--> API["ApiService (AniList GraphQL + Jikan Fallback + AnimeThemes + RSS PT-BR)"]
  Lib <--> SB["Supabase Postgres (profiles · library_entries · media_reviews + RLS)"]
  Auth <--> SB
```

---

## Stack Técnica

| Camada | Tecnologias |
| :--- | :--- |
| **Mobile & Web** | Flutter 3.29, Dart 3.7, Material 3, `cached_network_image`, `url_launcher`, `connectivity_plus` |
| **Backend & Auth** | Supabase Auth (E-mail + Google OAuth PKCE), PostgreSQL 17, Row Level Security (RLS), RPCs SQL |
| **APIs de Conteúdo** | AniList GraphQL (primária/fallback), Jikan v4, AnimeThemes API (OP/ED), Feeds RSS PT-BR (JBox, IntoxiAnime, ANN), MyMemory Translation API |
| **Qualidade & Build** | 11 testes automatizados (`flutter test`), R8 Minify, Shrink Resources, Split ABI (`11,9 MB`) |

---

<div align="center">
  Desenvolvido por <a href="https://github.com/JorgeBublitz"><strong>Jorge Bublitz</strong></a>
</div>

---

## Evidências Técnicas Auditáveis (ADRs & SQL RLS)

Como o código-fonte completo do aplicativo móvel permanece privado para distribuição na Play Store, os principais artefatos arquiteturais e de segurança estão publicados neste repositório para revisão técnica:

- [ADR-001: Arquitetura Offline-First com Cache LRU e Auto-Sync](./architecture/ADR-001-offline-first-lru.md)
- [ADR-002: Isolamento Multi-Usuário com PostgreSQL Row Level Security (RLS)](./architecture/ADR-002-supabase-rls.md)
- [Schema SQL + Policies RLS Sanitizadas](./architecture/supabase_rls_schema.sql)

> *Walkthrough ao vivo do código-fonte privado, testes Flutter e painel Supabase disponível mediante solicitação em entrevistas técnicas.*
