# Runas — Dashboard de Balanceamento

Dashboard local para consolidar as estatísticas enviadas pelos beta testers
(veja `docs/telemetry/schema.sql` e `scripts/autoloads/telemetry_manager.gd`).

## Como usar

1. Na raiz do repositório, rode `python tools/dashboard/serve.py` e abra
   `http://localhost:8000`. O painel carrega automaticamente a URL e a chave
   pública de `telemetry.cfg`, a mesma configuração usada pelo jogo.
   - O servidor escuta apenas em `127.0.0.1`; use `--port 8001` se necessário.
   - Só URL e chave pública são disponibilizadas; secret/service_role são
     rejeitadas. A configuração não é incluída nos arquivos versionados.
   - Abrir `index.html` diretamente ou usar `python -m http.server` continua
     funcionando com configuração manual em **⚙**.
2. Só quer ver como fica? Clique em **▶ Exemplo** — carrega ~64 runs fictícias
   (com sprites reais) sem precisar de conexão nenhuma.
3. Para dados de verdade: clique em **⚙** e cole a URL do projeto Supabase e a
   **anon / publishable key** (Dashboard do Supabase → Settings → API).
   - Use a anon key, **não** a service_role/secret — o navegador bloqueia keys
     secretas (`401 Forbidden use of secret API key in browser`). A leitura depende
     das policies `anon_select_*` do `schema.sql` estarem aplicadas.
   - A key informada manualmente fica no `localStorage` deste navegador.
     Com `serve.py`, a configuração do jogo é recarregada ao abrir o painel.
   - A publishable key é enviada só no header `apikey`; a anon JWT legada também
     usa `Authorization: Bearer`. Nunca envie uma publishable key como JWT.
4. Clique em **Atualizar** para baixar os dados.

Se a conexão falhar, confira a Project URL e se o projeto está ativo no Supabase.
Um erro de rede/DNS ocorre antes da validação da chave. As policies de leitura
continuam necessárias; o servidor local não altera permissões no banco.

## Testes de conexão

Na pasta `tools/dashboard`, rode `node --test test_connection.cjs` e
`python -m unittest test_serve.py`. Os testes usam chaves fictícias e não fazem
requisições ao Supabase.

## Abas

- **Itens** — cards com sprite e raridade de cada runa/relíquia/peça/modificador:
  taxa de escolha, pontos por run, conversão oferta→compra e "taxa de run
  profunda" (% das runs com o item que chegam ao nível N — o limiar é
  configurável no filtro, já que o jogo ainda não tem condição de vitória).
  Pódio no topo: mais escolhida 🏆, melhor desempenho 🔥, mais ignorada 🥷.
  Clique num item para o detalhe, incluindo **"Valor por nível de aquisição"** —
  quanto o item rende conforme o nível em que foi comprado/adquirido.
- **Pontuações** — recordes, histograma (faixas que dobram, pois a pontuação
  cresce exponencialmente), curva média vs pontuação alvo, Hall da Fama com o
  **snapshot 5x5 do painel final** de cada run: uma grade de runas e, ao lado,
  uma grade de modificadores (ambas por posição real); relíquias e peças ficam
  numa tira à parte por não terem posição no grid.
- **Funil** — % de runs que alcançam cada nível, separado por versão do jogo,
  com o "nível mais mortal" 💀.
- **Economia** — mana ganha/gasta e para onde vai (por categoria de compra).

O filtro **"Nível atingido"** (mín–máx) recorta as runs pelo nível alcançado em
todas as abas — útil na Economia, já que as compras mudam entre runs curtas
(início do jogo) e longas (fim do jogo).

Todos os gráficos têm um botão **tabela** com os mesmos números.

## Snapshots

**⇩ Snapshot** baixa os dados atuais como JSON; **⇧ Carregar** abre um snapshot
salvo — útil para trabalhar offline ou arquivar o estado de cada versão.

## Sprites e nomes dos itens

Vêm de `assets/manifest.js` + `assets/*/*.png`, gerados a partir dos resources
do jogo. Para regenerar depois de adicionar itens ou trocar arte:

```
godot --headless --path . -s tools/export_dashboard_assets.gd
```

Itens sem arte aparecem com um glifo de placeholder (◈ ♦ ▦ ✦) — também serve
de lembrete de qual item ainda não tem sprite.
