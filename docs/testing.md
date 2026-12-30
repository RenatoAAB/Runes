# Testes e regressões do Runes

## Filtros da leitura

Em `scenes/main.tscn`, selecione `Main/ReadingFilters`. Cada intensidade vai de 0 a 1 e começa zerada. Durante a leitura, `pulse` responde às notas, `fracture` ao impacto e ao calor, `lighting` ao elemento e à posição do leitor, e `stop_motion` retém poses. `ritual` combina os quatro por máximo com os ganhos individuais, sem substituir os valores configurados. Para a runa isolada, `rune_pulse` define a base e `score_pulse` soma uma parcela proporcional à raiz quadrada dos pontos líquidos positivos da própria ativação, até `full_pulse_points` (200 por padrão). O total fica limitado a 1.

Altere a propriedade do nó para uma intensidade persistente na instância. Durante uma leitura, `$ReadingFilters.accent(&"lighting", 0.6, 0.4)` aplica luz temporária com queda linear em 0,4 s. A intensidade permanente é o piso. `clear_accents()` encerra os envelopes. `reset()` também zera os controles. A pausa, o fim da leitura, a troca de painel e o cancelamento preservam a lógica e os controles.

A suíte `reading_filters` exercita isolamento de pontos, acordes, cancelamento, pausa, ativação em tempo de execução e ausência de processamento visual com os ganhos zerados. Para revisar o resultado visual, compare uma leitura com os filtros zerados e cada controle isolado, incluindo o recuo silencioso e a chegada ao cristal. Desative tudo antes de salvar a cena.

## Iluminação da proveta e sons de interação

A barra de Calor usa os mesmos planos de luz e sombra do painel, sem luz aditiva sobre a bancada. A primeira unidade ainda ocupa 30% da parte visível. A suíte `runes_v5` verifica ignição, consumo, multiplicação efetiva e a limpeza do bônus de Óleo. O painel em repouso não tem a régua de lâmpadas.

Os testes de prática e de resultados verificam o som do risco de objetivo, a entrada na prática livre e a abertura do livro. O teste de fichas atravessa uma faixa de juros, recebe o pagamento e confirma que o teto não gera um novo aviso. A integração de peças usa o mouse para comparar compra aceita, falta de saldo, retorno ao painel e expansão rejeitada. O teste de foco verifica Recuo, transformação de resíduos, Anomalia, Alma e cancelamento. As animações são auxiliares. Não movem a área de clique e não prolongam o tempo de leitura.

## Interação, áudio e fim de leitura

A suíte de fichas verifica o saldo da bolsa em oito faixas, inclusive vazio e acima do limite de juros, e a atualização sob o cursor. Exercita a mesma peça na vitrine, no inventário, na ficha e no arrasto. A suíte de integração das peças confere o cancelamento depois de girar. A suíte de foco mede a duração do último contato e a ordem de saída em direção ao cristal. As capturas são para revisão visual.

A sala de prática testa os sons disponíveis, o silêncio com efeitos desligados e os sinais gerados por ações reais na fonte, na fornalha e no altar. A qualidade da mixagem exige escuta.

## Sala de prática

A prática começa com seis montagens. O guia mostra a ação atual sem título, lista de objetivos ou meta numérica. A ficha de Chuva, o arraste até a casa indicada e a leitura real ensinam o depósito e a coleta de Mana. O painel de elementos usa as fichas de Queimadura, Chuva, Rocha, Brisa e Tempo. A próxima montagem só fica disponível depois de consultar as cinco.

A vizinhança de Fogo é demonstrada com Labareda e Queimadura. No painel seguinte, Aquecimento gera 2 de Calor e Labareda converte 100 × 2 em 200 pontos. Borbulhar cria uma Anomalia e o saldo cai de 3 para 1. Por fim, Fluxo dá cargas a Queimadura e Brisa provoca o recuo que leva o total a 400 pontos. A leitura depende da posição atual das runas e aceita a correção de uma montagem errada. A ação, o destaque e a pausa são verificados na cena de prática com entrada real.

Na loja, a suíte vende Chuva e compra de um pedestal, inclusive na ordem inversa. A descrição do pedestal deixa as três ofertas visíveis. Na fornalha, o teste cobre uma expansão rejeitada, o reposicionamento de Queimadura sobre o Igniter, os pontos modificados e a posição dos destaques nas duas ofertas do overclock. Um clique de continuação sobre a oferta preserva saldo e estoque. No altar, a reserva é opcional e a leitura compara o subtotal real e o resultado com O Inferno.

A prática livre começa sem The Machine no inventário e repete leituras sem pausas guiadas. Em 960 × 540 e 1280 × 720, a suíte consulta a ficha durante a pausa, interrompe um arrasto, reinicia e troca de lição durante a pausa automática. Ao sair, verifica o histórico, a liberação da pausa e a entrada em uma partida normal. Execute `python tools/run_tests.py --godot <executável> --suite practice --render` para inspecionar a ficha de Chuva, a Mana, a Anomalia, o Calor, o pedestal, a fornalha, o overclock, a relíquia e o índice na cena renderizada.

## Regras do manuscrito e Anotações da rodada

A suíte `notebook_rules` usa o leitor da partida para conferir os efeitos de Empatia, Gelo e Corrente. As fichas do painel mostram as regras sem antecipar o resultado. Os resultados da rodada ficam restritos à revisão. O painel preserva os bônus permanentes da runa. O saldo do Acumulador dura enquanto a mesma cópia estiver instalada. Cobre ativações gratuitas, a última carga e Empatias em sequência, que repetem a runa do slot anterior. Verifica também o Golem vivo dentro e fora de uma formação, o Djinn sem destino, o saldo da Anomalia Mânica, as posições bloqueadas de O Nada e as variantes contadas por O Engenheiro.

O mesmo teste percorre as fichas do catálogo, confere custos, unidades e exemplos de relíquia e diferencia os slots ao alcance das runas que de fato podem receber cada efeito. A suíte `notebook_ui` aponta para cinco runas na cena principal, confere que Shift e os atalhos de página são ignorados e vira folhas inteiras com a roda do mouse nos dois sentidos. Ao passar o mouse sobre um slot ocupado ou vazio, verifica as marcas presentes, o efeito na leitura, a duração dos bônus e as Almas disponíveis. Verifica se as marcas consumidas somem da ficha, se um bônus aparece uma só vez e como Mudança e Purifier alteram a leitura da Anomalia. Abre o pedestal de Pedra e o Overclock com o mouse. Com `--suite notebook_ui --render`, as capturas de cada exemplo ficam na cópia de testes para revisão visual. As suítes `panel_inscription` e `round_ui` conferem a ordem de execução, os textos personalizados e os valores registrados nas Anotações.

## Runas v5

Transformação exige uma Alma solta, modelo acima e destino vazio abaixo. Humano sacrifica a Alma vinculada e cria The Machine no próprio slot. A suíte exercita o leitor de produção com o portal sozinho no início do painel e verifica a resolução normal do infinito.

Gravidade dobra o Calor após destruir a runa logo acima. A suíte cobre saldo zero, renascimento da Fênix com a Alma vinculada, casa vazia, vizinha lateral e lacuna entre slots. A Fênix sem Alma pode absorver uma na próxima ativação. A destruição das demais runas vivas devolve a Alma ao slot.

A suíte `phoenix_heat` parte da Alma de Nascimento e acompanha a mesma Alma por quatro renascimentos da Fênix, incluindo os sacrifícios de Ácido e Gravidade. Confere o estado sinalizado na criação, o marcador no tabuleiro, a transição de rodada e o Calor mostrado na página final e na ficha da cópia que o gerou. A suíte `round_data` confere saldos zerados, gastos com saldo zero e a leitura de registros antigos por cópia. O cabeçalho conserva os totais durante a rolagem. Cada fonte de Calor mostra sua contribuição e abre a ficha da cópia que a gerou. Os totais separam a geração do consumo e contam somente o acréscimo de uma duplicação do Calor.

Explosão pontua 200, gera 2 de Calor e petrifica o próprio slot. Plasma petrifica mesmo sem Anomalias. A suíte verifica o saldo para zero, uma e duas Anomalias ortogonais, a preservação do Resíduo e da Anomalia na diagonal, e uma segunda leitura sem depósitos novos.

O teste do Djinn usa um único destino de teleporte, com uma vizinha carregada e outra que gastou a última carga numa leitura anterior. Um Resíduo adjacente paga o disparo das duas. A esgotada produz seu efeito e continua com zero cargas. Outra leitura sem Resíduo deixa as duas como estavam.

A suíte `runes_v5` usa os recursos de produção e testa a ordem de gasto do Calor, o saldo entre leituras, o reset da rodada, crescimento permanente, absorção e devolução da Alma, venda bloqueada, Anomalias sob Mudança e custos pagos por marcas distintas. Exercita também as cópias sem Alma e o disparo simultâneo gratuito de Ordem. A cobertura verifica ordem de leitura, alvos esgotados, um disparo por alvo, saldo zero, Calor excedente e substituição de um alvo durante o grupo. Na cena principal, o jogo abre um único painel. A suíte confere a ausência de controles de navegação e de compra de painel e verifica que clicar na câmara conserva o mesmo leitor. Um clique no ativador inicia a leitura que gera Calor, esvazia a câmara com Óleo, aplica o multiplicador na próxima pontuação e limpa o saldo ao fim da rodada. A câmara começa vazia, marca 30% com 1 de Calor e cresce linearmente até 100% com 100. Acima disso o número continua a acompanhar o saldo. As suítes de UI verificam os textos da carta e a navegação dos efeitos na cena principal.

Padrão estabelecido em 2026-10-23: mudanças de comportamento precisam de testes automatizados; bugs precisam de um caso que falhe antes da correção. A regra está no `AGENTS.md` e vale também para ajustes visuais que alterem interação.

## Política de cobertura — 2026-11-08

Testes automatizados validam comportamento, não aparência. Não comparar screenshots,
pixels, paletas, fontes, dimensões de sprites ou parâmetros estéticos com uma arte
de referência. Em UI, preservar testes de input real, conteúdo e identidade dos
dados, feedback de estado, contagem/ordem de ativações, cancelamento, limpeza e
conservação de estado. Capturas opcionais servem para revisão humana e não
determinam aprovação/reprovação da suíte.

Esta direção substitui as antigas exigências de igualdade visual descritas no histórico abaixo.

## Executar

Requisitos: Python 3 e Godot 4.5.1 (versão usada pelo projeto). Sem bibliotecas Python externas ou plugin de testes.

```powershell
python tools/run_tests.py --godot 'C:/caminho/para/godot.exe'
python tools/run_tests.py --godot 'C:/caminho/para/godot.exe' --suite ui --suite highlights
python tools/run_tests.py --godot 'C:/caminho/para/godot.exe' --suite ui --render
```

`GODOT_BIN` pode substituir `--godot`. Os resultados ficam em uma pasta temporária cujo caminho é impresso no fim. Para guardar evidências em um local específico, use `--output <pasta-vazia-fora-do-checkout>`. Os logs e `results.json` registram cada suíte; a suíte de UI também grava casos individuais em `project/tests/ui-results.json`. `--render` gera capturas da cena real em `project/tests/` e requer acesso gráfico.

O runner copia somente os diretórios de runtime e os testes necessários, desativa MCP/editor plugins e telemetria na cópia, importa o projeto e executa cada suíte em um processo separado. Cada processo usa um perfil temporário próprio. Configuração, saves, arquivos `.godot` e fontes oficiais permanecem intactos; hashes verificam a origem ao final. O teste de vitória continua exigindo um perfil `runes-victory-tests`.

Erros de script, timeout, retorno diferente de zero, assertion falha ou falta do marcador de conclusão reprovam a execução. Logs não devem ser ignorados porque um processo terminou com código zero.

## Cobertura inicial

### Pontuação gravada no painel

A suíte `diegetic_numerals` abre a cena principal, dispara o ativador e acompanha
os pontos das runas durante a leitura. O total da rodada continua
gravado durante o planejamento e na volta da loja. Ao iniciar a leitura seguinte,
o painel mostra zero imediatamente, inclusive ao atravessar os slots vazios.
Os casos cobrem rodadas sucessivas de 200 e 10 pontos no mesmo painel,
uma rodada inteira sem pontos e o reinício da partida após uma derrota.

### Compras, encaixes e histórico de relíquias

- A suíte `panel_inscription` compra a oferta do meio, tenta comprar de novo no espaço vazio e compra a da direita. Confere posição, identidade das ofertas restantes, escolha grátis, preço e entrega.
- `notebook_ui` testa o histórico da relíquia equipada em duas páginas, a recusa de destinos ocupados, a devolução ao espaço escolhido na bolsa e o encaixe da próxima relíquia. Também verifica que limpar as marcas do slot preserva a anotação de cargas permanentes. `slot_presentation` cobre o consumo do modificador, a substituição da borda e a preservação da runa.
- `relic_activation` compara as ocorrências e o fator por cópia com a leitura real. Inclui fator neutro, cancelamento e preservação de resultados anteriores. `round_ui` abre o histórico da relíquia pela roda do mouse no resultado.
- `notebook_rules` confere que O Nada ignora slots bloqueados e ocupados. Dois slots abertos sem runas, um deles com Mana, dão duas ocorrências e fator ×1,21.

### Inspeção no manuscrito

A suíte `notebook_ui` percorre a descrição e três páginas de histórico de Areia pela roda do mouse. Verifica a última folha parcial, os limites de navegação, a volta ao efeito, os ganhos permanentes em laranja, a leitura do saldo e a inspeção de uma palavra com Alt. Testa também a venda e o cancelamento na fonte com o livro aberto. A suíte `round_data` verifica pontos e cargas por cópia e nível, inclusive em leituras gratuitas e rodadas interrompidas. Para inspecionar as gravuras, rode `tools/run_tests.py` com `--suite notebook_ui --render` e confira as imagens em `project/tests` na pasta de saída.

A suíte *notebook_ui* verifica a formatação de todas as palavras do glossário e dos termos do painel. Cada termo recebe um efeito, mantém a grafia e aceita uma segunda passagem do formatador sem duplicar marcações. A conta, a expressão “pontos percentuais”, os ícones e as cores já definidas pelo conteúdo conservam a apresentação original.

A suíte `notebook_ui` inspeciona ofertas e valida preço e conteúdo. Confere as regras de Óleo, Incêndio e Ninfa. Ao fechar a revisão de Incêndio e voltar à mesma cópia, a ficha comum omite o resultado e o histórico permanece intacto.

### Caderno de fim de rodada

As suítes `round_data` e `round_ui` cobrem o resumo por cópia de runa e a tela
de fim de rodada. O livro mostra o resultado e a meta alinhada à direita.
A seta do raio vai do total de cargas ao gasto efetivo. A ficha da cópia usa
o mesmo gasto. Testar uma leitura gratuita e um lote que consome 20 cargas.
O histórico interno conserva a contagem de execuções para auditoria.
O saldo de mana incorpora o bônus de vitória e os juros quando já calculados.

Cada cópia de runa começa em uma página própria. A suíte confere seis Rochas em três duplas, a última runa sem par e o Calor na página de quem o gerou. A roda vira duplas inteiras no relatório e folhas individuais sobre uma ficha
longa. No topo central, o livro abaixa e as cópias da dupla ficam suspensas.
Selecionar uma runa abre o registro daquela instância. A suíte verifica o
retorno à mesma cópia, o bloqueio de cliques externos, a consulta de
modificadores e relíquias, a legenda e o encerramento da rodada.

Buffs externos mostram símbolo com badge, quantidade/multiplicidade, seta para
a esquerda e fonte menor. Ganhos permanentes próprios e buffs temporários da
mesma instância mostram seta curva. Nomes/tipos iguais nunca determinam origem;
IDs ausentes ou inválidos não são tratados como próprios. O teste executa quatro
buffs de +20 entre duas Rochas idênticas, ganho permanente próprio e buff de
ativações temporário próprio com ações reais, Reader, ledger, Stats e controles
renderizados. Fixtures cobrem duração, fonte ausente, nomes longos e fontes iguais.
O padrão permanente é explicado na legenda; apenas temporários usam 'nesta rodada'.
Divisórias e tipografia são revisadas visualmente, sem assertions estéticas. O fim termina nas relíquias
ou últimas runas, com até 12px de respiro: todo bloco final redundante foi removido,
mantendo total/meta no cabeçalho. Input real mantém legenda, virada de página e Continuar.

Durante ajustes: `python tools/run_tests.py --godot <executável> --suite round_data --suite round_ui --render --timeout 240`.
Executar todas as suítes antes de concluir. Capturas e casos concretos executados
ficam no relatório da integração; assertions não comprovam todo o catálogo.


| Suíte | O que verifica | Limites |
|---|---|---|
| `mana_stack` | Depósitos independentes por casa, 1.025 unidades, crédito único, releitura, conversão, Anomalia, aura, purificador, condensador, expiração e limpeza do painel | Grade e economia isoladas. A aparência do pó é conferida na captura do Godot. |
| `ui` | Hover de efeitos na cena real; efeito chega ao overlay; arraste da própria runa; bordas de destino aceito/rejeitado; slot bloqueado/ocupado; limpeza ao sair/cancelar/soltar; hover após soltura; tooltip sobreposto; petrificação e fases bloqueadas | Casos determinísticos de runas. Não equivale a validar todas as peças, relíquias ou combinações de tela |
| `highlights` | Alvos ortogonais/diagonais, condições verdadeiras/falsas, múltiplos efeitos, condição e fonte de valor independentes, limpeza, preview sem mutação do jogo | Contratos do highlighter com componentes reais; não todas as runas do catálogo |
| `conditions` | Condições de execução, composição AND/OR, refrator, resíduos, efeitos aninhados e contagem sem efeitos colaterais do preview | Reutiliza `tools/test_gameplay_conditions.gd`; não todas as condições existentes |
| `pace` | Curva instalada (0.50s inicial, 0.20s ap�s 25 ativa��es), acelera��o monot�nica e limite de 0.05s; modos alternativos e fallback; Reader real com timers, reset por sequ�ncia/painel e contagem de slots vazios/desabilitados/esgotados, preserva��o de cargas e repeti��es | Execu��o headless com toler�ncia ao scheduler; n�o mede percep��o visual nem sincroniza��o musical |
| `victory` | Resolução real, vitória/derrota, economia/histórico, reinício e leitura do painel rúnico. A paisagem inicial permanece até a vitória ou derrota, inclusive ao continuar (`diegetic_numerals`) e abrir um loop (`loop_screen`). A potência de Lensa avança a cada duas rodadas na vitória e na derrota. O 08 original toca nas rodadas 15–16 e o 09A a partir da 17. A derrota aguarda o término da animação antes de mostrar o resultado. Só a vitória da run ativa 10B.1, inclusive se for antecipada | Reutiliza `tools/test_run_victory.gd`; não a campanha inteira |

A validação da oficina em `Runes[ART]/tools/godot-active-validation` continua sendo complementar. Sua quantidade de checks não comprova cobertura do tabuleiro ou de todas as mecânicas. Não é dependência do runner deste repositório.

## Regra para novas mudanças

1. Consulte a spec e enumere os comportamentos afetados, inclusive sistemas vizinhos.
2. Escreva o caso que expõe o problema; execute-o no código anterior e guarde a falha.
3. Faça a correção e verifique o mesmo caso sem relaxar a expectativa.
4. Cubra caminho válido, inválido/cancelamento e preservação dos dados. Em UI, use eventos reais e confira os controles desenhados; para visuais, revise uma captura.
5. Execute a suíte focal durante a iteração e todas as suítes antes de entregar. Atualize esta matriz e a documentação do Obsidian se o contrato mudar.
6. Informe resultados e lacunas. Um teste que só repete a implementação ou chama diretamente o handler não substitui o fluxo integrado.

## Fila de expansão de cobertura

Estas são pendências, não testes já concluídos:

- Pontuação: casos A/B/C de buffs e multiplicadores do checklist no Obsidian, ordem das operações e arredondamento.
- Slots, modifiers e resíduos: um caminho válido e um caso de borda para cada tipo; prioridades e interação entre efeitos.
- Relíquias e peças: equipar/remover/vender, validade geométrica, sobreposição, rotação, inventário cheio e custo cobrado uma única vez.
- Reader: ordem, ativações simultâneas/aninhadas, limites de loops, destruição/criação e fim de rodada.
- Loja: compras, reroll, mana insuficiente, upgrade e venda usando a cena atual.
- Persistência e conteúdo: salvar/carregar, compatibilidade de dados e validação dos resources do catálogo.
- UI: múltiplas escalas de janela, teclado, tooltip longo, sequências rápidas, troca de tela durante interação e renderização dos indicadores.

Fonte de intenção: `Runes/spec/systems/ui_ux.md` e `Runes/impl/testing_checklists.md` no Obsidian. Checklists manuais permanecem úteis, mas não contam como testes automatizados implementados.

## Arte animada das relíquias aprovadas

A suíte UI aplica os mesmos casos aos ícones aprovados Alquimista L1, Escudeiro S1, Destruidor N3 Abissal, Criador C3, Engenheiro E1, Anômalo A1, Rochedo AtlasEyes, Baluarte ShieldLines, Criança Child, Inferno, Oceano, Céu, Éter Cross, Nada Chalices, Retorno Ouroboros, Colecionador, Condutor e Palhaço compra real com/sem mana, custo único, arraste real do inventário ao painel, preservação da instância, limpeza após compra/remover/substituir e fallback de relíquias sem arte usando uma cópia local de dados com icon=null. Com `--render`, captura loja/inventário/equipado e amostra um ciclo completo de frames. A remoção usa a ação existente para validar limpeza visual; não demonstra o gesto de clique no slot equipado (o ItemUI preexistente captura esse clique).

## Arquitetura, posse e ciclo da rodada

Execute `python -B tools/run_tests.py --godot <executável> --suite architecture` com Godot 4.5.1. O teste usa um perfil isolado.

| Cenário | Resultado esperado |
|---|---|
| Arrastar uma oferta sem mana até a fonte | Oferta e saldo intactos. Vender uma cópia adquirida paga uma vez. |
| Comprar com a bolsa mista ou cheia | A última posição aceita uma relíquia visível. Uma compra excedente mantém saldo e oferta. |
| Transferir, equipar e fundir | Origem e destino concordam nos sinais. Fusão exige duas instâncias da bolsa. Relíquias respeitam limite e incompatibilidade. |
| Trocar modificador, mover e devolver a runa | A memória da instalação anterior termina. Resíduos e bônus permanentes continuam com seus donos. A contribuição da casa é aplicada uma vez. |
| Concluir, cancelar e reiniciar | Duração 5 passa a 4 ao concluir e continua 5 ao cancelar. Cada leitura ganha um novo registro. Cada nível abre uma janela de planejamento e renova uma vez a vitrine. |

## Apresentação e vínculos de relíquias na loja

`test_rune_interactions.gd` exercita o inventário com arrastes reais, incluindo cancelamento, retirada imediata e retorno ao painel. Confere a identidade da runa, os sons padrão de arraste e a disponibilidade dos alvos após o cancelamento.

`test_rune_interactions.gd` também verifica o controlador visual composto na cena de produção. Todas as 18 ofertas mantêm uma única cópia nativa, sem placa sólida; compra, tooltip e hitbox continuam no SlotUI original. O ponteiro real confirma outline e nome/preço no tooltip. A base visual fica 4 pixels acima do centro original, com glow branco; hover e compra são exercitados também no centro elevado, mantendo a hitbox fixa. Amostras de posições demonstram flutuação livre, imobilidade selada e retomada após liberar, sem pausar o AnimatedTexture compartilhado. O render também amostra os dois níveis das correntes e compara a intensidade desenhada com a luminância/alpha atual do círculo, sem relógio independente; a geometria selada continua fixa. A geometria dos vínculos é inspecionada manualmente; a leitura das linhas e do glow exige também revisão das capturas 1×/nearest, incluindo efeitos isolados.

Entradas reais cobrem selar/liberar por 1 mana, rejeição sem mana, compra selada por 10 mana e reroll pelo pedestal neutro mantendo a oferta selada. A compra selada com saldo exato de 10 mana libera o selo automaticamente, sem custo adicional e sem repor a oferta imediatamente. O refresh seguinte repõe uma oferta de um pool determinístico, preservando a relíquia comprada e o saldo. Índices inválidos e compra sem mana preservam selo, oferta e inventário; cliques repetidos não duplicam a compra. A UI verifica limpeza dos vínculos, ausência do círculo vermelho, retorno dos cristais ao estado livre e tooltip do altar vazio. Sem compra, o refresh preserva a oferta selada; a liberação manual continua custando 1 mana. Trocas repetidas no mesmo frame, Atlas/cálices/ouroboros/Palhaço, esconder/reabrir livre e selado, desabilitar o controlador, fallback sem ícone e ausência de oferta cobrem limpeza e restauração. As ações de refresh preparam/exercitam o modelo de rodada; não simulam uma partida completa até a próxima rodada.

Para a coleção e esses cenários renderizados, use `python tools/run_tests.py --godot <executável> --render --timeout 240`. Esse limite acomoda a amostragem dos 18 loops; não altera os tempos de jogo.

### Comportamento dos modificadores

`slot_presentation` mantém os 14 tipos na cena de produção: hover/tooltip,
arraste real, cancelamento, destino bloqueado, aplicação/substituição, consumo
do inventário, conservação da runa, compra/venda, reroll e limpeza de estados.
Resíduos e anomalias continuam cobertos por aplicação/remoção e preservação
da runa. Foram removidos os testes de composição exata, pixels de equipamento,
selos elementais, geometria de sprites e comparação de frames dos shaders.
Capturas de painel, inventário e loja são opcionais para revisão humana.

## Ritmo de leitura � ajuste 2026-10-29

Curva inversa instalada: coeficiente `0.06`, intervalo inicial `0.50s`, m�nimo `0.05s`. Ap�s 9 ativa��es contadas: aproximadamente `0.325s`; ap�s 25: `0.20s`. A contagem reinicia por sequ�ncia de cada painel. Slots vazios/desabilitados/esgotados e slots que preservam cargas n�o avan�am a contagem; repeti��es no mesmo slot contam uma vez. A su�te `pace` verifica esses contratos no Reader de produ��o e compara tempos reais de passos iniciais/tardios. N�o altera contagem de ativa��es encadeadas.

## Round result mana and residue ownership (r06)

`round_data` exercises real Reader/effect/EventBus/Stats paths: environmental
reader collection and condenser restoration never belong to the occupied rune
or an enclosing rune effect. Only successful ActionConsumeResidue attributes
consumption to its actual source, including another occupied target. Missing
residue, rejected conditions, clear and transform actions never invent card
consumption. Aggregate removals remain observational (including environmental
collection); explicit attribution never adds an aggregate count or mana credit.

`round_ui --render` runs the real Reader, Stats, GameManager resolution and
production controls. It checks combat delta plus eligible victory mana and
pre-bonus interest (including the cap), frozen re-opening before/after Continue,
actual pointer Continue payment exactly once, defeat/final-win restart without
a round payout, reset and the occupied rune card without passive consumption.
Combat mana_net/gained/spent remain historical applied transactions;
mana_round_net includes the frozen pending passive reward. Opening a result
never credits money. The run-ending branch grants no normal victory reward.


## Modificadores no caderno — round-notes-modifiers-r07

O ledger registra operações observadas, com origem explícita de slot separada da
origem da runa. Fatores usam razão antes/depois, adições usam delta e restaurações
internas conhecidas de Igniter, Resonator, Purifier, Stabilizer e Accumulator
sincronizam apenas o atributo restaurado. Não há filtro global de valores negativos.
Buffs multiplicativos de runas conservam fatores por aplicação; a UI mostra o produto
quando agrupa aplicações. Vitrificado conserva o comportamento anterior.

A suíte round_data inclui caminhos válidos/rejeitados de Igniter, Resonator,
Stabilizer, Pressurizer, Purifier, Transmuter, Conector e Refractor; Charger com cargas
guardadas no início da rodada; Catalyzer com cinco execuções e três cargas consumidas (ceil do runtime);
Accumulator com cópias aplicadas e armazenamento máximo; Dispenser vazio/ocupado;
Condenser ocupado/vazio e consumo explícito; Enhancer em buff, ganho próprio misto,
criação com bônus e composite de bônus zero seguido por ação não amplificada.
Também verifica fator preexistente, upgrade separado, buffs negativos legítimos,
fatores reais, reativação da mesma runa no Pressurizer e efeitos reais dentro do
escopo Igniter. A presença no slot não cria evidência nominal de modificador.

A suíte round_ui executa Derretimento oficial no Reader: 600 pontos, laser ×3 ←
Igniter e petrificação separados, sem badges + no fator nem +2/-2 de restauração.
A segunda captura usa buffs reais: +20 com Enhancer ×2 e +50 sem amplificação,
mais restauração de Condenser vazio sem destinatário fictício. Capturas em 1×/2×,
controles renderizados, símbolos nearest, fonte 28/escala 0.5, separadores, scroll,
modalidade e Continuar permanecem cobertos. Regressão Igniter falhou antes da
correção em três assertions (buff aditivo indevido, fator ausente, condição falsa).

Limites: os testes exercitam cenários determinísticos, não todas as combinações do
catálogo, eventos simultâneos ou receitas de runas. Catalyzer e Conector mantêm a
semântica efetiva do runtime mesmo onde a especificação antiga diverge. A correção
não muda payloads, balanceamento, sprites, fonte, configuração ou saves.

## Totais por runa no sumário — 2026-10-31

O resumo omite sequências de pontos por ativação. Bônus aditivos dos modificadores
são somados por fonte e detalhe (incluindo a multiplicidade de cada registro).
O Acumulador mostra o total de bônus aplicado e o valor final armazenado; os
saldos intermediários de armazenamento não são somados. A consolidação ocorre
apenas na apresentação, sem modificar o snapshot, a pontuação ou as mecânicas.
Multiplicadores aplicados a execuções independentes não viram um produto fictício.

A regressão `accumulator_summary_regression` executa Gelo com 6 e 20 cargas no
Acumulador, seguido de Pressão, com Reader, efeitos reais, ledger, Stats e popup
de produção. Verifica totais, atribuição à cópia correta, cópia inativa separada,
duas anotações do Acumulador, histórico interno intacto e snapshot imutável.
As capturas `round-result-accumulator-6` e `round-result-accumulator-20` cobrem a
composição; os casos existentes mantêm modal, legenda, virada de página e Continuar com
input real. A falha é reproduzida no código anterior, nos dois tamanhos.


## Continuous mana and piece-owned low dividers

The `mana_visual` suite tests production SlotUI lifecycle and piece ownership.
It does not assert the approved palette or aesthetic shader parameters.
Cases cover the starter3x3 as one piece, real valid/cancelled/rejected pointer
drops, four existing rotations of installed shapes, ordered membership and
shared field/mask, inventory/shop context, rebuild, reset and panel A-B-A.
Hidden panels pause their shared clock and cost; returning resumes the field.
Rendered integration evidence compares pixels with the approved review;
parameter assertions alone do not establish visual equivalence.

Run: `python tools/run_tests.py --godot <executable> --suite mana_visual --render`.
Review prewarm is never used during actual placement. First waves start from
a zero field; no periodic reset or static interval is introduced.

### Mature mana loop initialization (R11)

The mana_visual suite now checks immediate mature height/velocity, all installed panel and piece rotations at two epochs, 96-tick periodicity, late placement, reset and parameter invalidation. Run the rendered suite explicitly with Godot --path ISOLATED_PROJECT --script res://tests/test_mana_piece_integration.gd --rendering-method gl_compatibility --resolution 640x360 -- --capture. Use isolated user data (runes-victory-tests).

The compressed resources/visual/mana_loop_states.res is preloaded for export. Regenerate offline using tools/mana_loop_bank_tool.gd enumerate, tools/generate_mana_loop_states.py (NumPy), then mana_loop_bank_tool.gd pack; exact commands are in the Python generator docstring. It enumerates installed PanelData plus all four rotations of each piece, retaining source order. Regenerate after domain/source, Gaussian profile, gain or solver changes. Runtime validates six numerical parameters and field sizes; missing custom content warns explicitly. The bank seeds both fields at the current panel epoch, with no synchronous simulation warmup. UI rebuilds never reseed existing groups.

### Half-speed mana playback (R12)

PLAYBACK_SPEED=0.5 scales only the shared panel wall-clock accumulator once per process frame. The fixed integrator,1.6s simulation period, mature loop bank, palette and topology are unchanged; one visible cycle now takes3.2s. The mana_visual suite has216checks including deterministic60Hz shared-slot calls, exact unchanged simulated trajectory,3.2s loop closure and mature late placement. Do not slow playback by changing solver parameters or regenerating the bank.


### R14 — Rotacao de slot pieces durante arraste (2026-11-08)

Segurar a peca com o botao esquerdo e pressionar o direito gira 90 graus no
sentido horario da tela. Soltar o direito nao gira novamente nem encerra o
arraste. A miniatura e o highlight acompanham a orientacao imediatamente,
inclusive sem mover o ponteiro. Cancelar/rejeitar mantem a orientacao escolhida
na mesma instancia do inventario; nao consome a peca nem cria grupo de mana.

`mana_visual` usa Input.parse_input_event, SubViewportContainer e a cena main
de producao. Cobre quatro giros/identidade, press/release com esquerdo segurado,
celulas do preview, highlight parado, cursor fora do painel, cancelamento,
overlap, fora dos limites, drop sem novo motion, indices de modificadores e
nao interferencia em modifiers. O caso L em (2,2) muda de invalido/vermelho para
valido/verde apos tres cliques e e colocado imediatamente. A validacao completa
tambem preserva os cenarios existentes de runas, reliquias, loja e fases.

Comando focal: `python tools/run_tests.py --godot <executavel> --suite mana_visual`.
Evidencia renderizada usa o mesmo teste com `--capture` em copia isolada.


## Mana de ativacao (r04 integrada)

`python tools/run_tests.py --godot <executavel> --suite mana_activation` exercises production presentation: own signed score, null/external source, nested/simultaneous scopes, effective elements, charges/disabled, self-destruction, context replacement, reset with reused identity, rebuild, battle restart/end and teardown. The suite starts a native battle with Input.parse_input_event on the activator's opaque pixel, follows Reader and checks native Labareda100/Acido without invented points. `--render` also saves tests/mana-native-reader.png inside the test clone.

The mana_visual suite preserves real piece drag/drop; ui covers rune interaction. Historical integration-r01 visual equivalence (before the universal base curve) compared72pairs at640x360: five elements,0/25/100/400,two elements,three overlapping sources,shifted origin and irregular piece. GPU evaluates four2px texels and interpolates after per-texel normalization; idle is unchanged. The visual queue retains at most32pulses without limiting gameplay activations or score. Frame+readback benchmark includes engine/synchronization and is not an isolated GPU timestamp.


Universal activation base: every valid activation, including zero/negative own score and native non-scoring Acido, receives strength 0.6. Positive own score adds 0.4 * clamp(log(1 + score/25)/log(17), 0, 1); no artificial score is emitted. Duration retains 0.75 + 0.65 * strength seconds (1.14 seconds at base). Regression cases cover zero, negative, 1/25/100/400/800, monotonic additions, native Reader Acido at score zero, normalized multielement energy, and rejected/disabled/exhausted/no-start events. The base changes presentation only; score, effects and charges remain real. Render evidence compares idle, zero, 100, 400 and native Acido at 640x360 and nearest zoom.

Obscurecido is covered via real GridSlot.add_state/remove_state: effective empty elements produce a neutral mana ripple (mask 0), including score zero and positive own score. No element is restored or invented. Clearing the state restores the elemental response. Elemental shader branches are unchanged; a focused paired render verifies their pixels remain identical after adding the neutral branch.

### Rune reading focus (approved B integration)

`read_focus` runs the production scene and Reader signals at 0.5s and 0.05s. It checks native zero-score Acido, spent state, exact single focus at each step, unchanged rune/slot hitboxes and scale for A/B, external activation isolation, same-identity UI refresh, replacement/destruction, grid rebuild, cancel without completed signal, restart and finish. Existing `mana_activation` and `ui` suites retain real activator/drag/hover input coverage. Render evidence separately compares legacy mana-only, outline-only, lift-only, and both combined at native 640x360 plus nearest crops. Frozen pairs compare opaque body pixels to the unchanged disabled shader. Identification has no score dependency; external/simultaneous activations retain existing mana feedback and do not move the Reader primary focus.

`MainController.rune_read_focus_mode`: 0 legacy/off, 1 outline, 2 same outline plus 2px vertex lift (approved default B). The 32x32 texture UV/body and Control rectangles remain fixed. Outline uses authored transparent margin (all current rune textures audited >=1px); new sprites reaching their texture edges need padded art or a separate expanded-quad implementation. In the editor or a debug build, F3 toggles a separate red overlay for the socket being read, including empty sockets. It starts off and can also be set through Debug Reader Highlight on PanelInscription. The read_focus suite exercises toggling mid-visit, key repeat, cancellation and cleanup between visits. Hover/target semantics remain unchanged. Audio is disabled only for test subprocesses via `--audio-driver Dummy`.

Visual variant B was approved by the user ("pode integrar gostei"). Integration changes the default from 1 to 2; shader, geometry, timing, mana and other presentation bytes remain exactly those in the approved candidate.


## Aura de ativação das relíquias integrada

`relic_activation` valida as contagens dos 18 recursos atuais, multiplicadores
inalterados, zero/1/4/16/40 unidades, ordem e um evento agregado por relíquia.
Cancelamento síncrono no início, cálculo, evento e pulso impede continuação;
relíquias desativadas são ignoradas. Nada usa o override do recurso atual (1.1).

`relic_activation_ui` usa a cena real e Reader -> MainController -> aura.
Verifica que cada unidade inicia a aura no controlador de produção: quatro a
60/30 FPS e quarenta a 15 FPS, inclusive sem `--render`. Verifica limpeza, textura/material/hitbox,
troca de relíquia no mesmo ItemUI e cancelamento. Tempos nominais de 220-55ms
respeitam pelo menos três frames observados; máquinas lentas prolongam a fila.
A cobertura não garante todas as combinações de hardware nem hitches
arbitrários. A aura já foi aprovada e integrada. `--render` apenas acrescenta capturas para inspeção humana.


## Modifier activation presentation

`python tools/run_tests.py --suite modifier_activation --godot <executable>` exercises actual modifier success/no-op hooks for all fourteen installed modifiers. It covers both Pressurizer and Condenser pipelines, conditional bypass, zero/composite/creation Enhancer buffs, real Transmuter picked elements, Dispenser ROUND_END uniqueness, and production SlotUI/Juice reveal timing. Presentation regressions cover replacement, rebuild, rune destruction, concurrent slots, bounded burst coalescing, and actual Reader completion/restart without relics. Gameplay rules remain unchanged, including the existing Catalyzer ceil charge calculation.

Presentation queues contain at most one current and one latest pending result per slot; repeated successes never queue gameplay. Reader drains only captured visible presentation epochs at the panel boundary, with generation guards and a two-second defensive limit. There is no wait when no presenter exists. Visual approval uses native and nearest Godot captures separately from behavioral assertions; no automated pixel comparison grants approval.

### Anomalia de loop e retomada da leitura

A suíte `pace` percorre ciclos de três e cinco casas. A décima volta completa
marca o primeiro polígono e a vigésima confirma o loop. A suíte verifica a
contagem no detector e a retomada em um painel com Fluxo, Rio e Vento.
O primeiro passo após a pausa usa o intervalo inicial configurado no painel.
O ledger e o total de ativações continuam na mesma rodada e novas ativações
voltam a acelerar a leitura. A captura de batalha da revisão de arte registra
o tremor junto ao polígono, a sucção e a pausa após o fechamento da anomalia.

A suíte `loop_screen` executa uma batalha com o trio e verifica a identidade da
captura de tela, do retângulo e do material entre o primeiro polígono e a abertura.
O renderizador acompanha o fechamento do buraco e libera a tela antes da primeira
casa da retomada. A prova em vídeo permite avaliar o instante comum do tremor, da
inversão e da aparição do núcleo, e a volta às cores normais quando ele desaparece.

A suíte `loop_veil` abre um loop natural e acompanha o fundo do salto: a tela puxada
em funil e a página cilíndrica de frases. Verifica que há um único véu atrás da
anomalia, que ele some no quadro em que o núcleo fecha, que a leitura recomeça sem ele,
que o salto seguinte começa em outro lado da página e que cancelar a batalha o remove.
Também confere as frases de `scripts/ui/juice/loop_phrases.gd`: sem repetição, sem linha
vazia e com a contagem de runas por extenso. A aparência depende de captura e revisão humana.

### Inscrição de planejamento no painel

A suíte `panel_inscription` abre `scenes/main.tscn`, lê o catálogo carregado por
`GameManager` e passa o ponteiro sobre cada runa na loja, no inventário e no
painel. A consulta identifica a cópia pelo nome, elementos e preço. A roda vira folhas sem trocar o alvo da consulta. Na loja, clica em uma oferta após
consultar o efeito e verifica o débito e a entrega de uma única instância.
Uma runa com ID novo, uma composição com duas ações repetidas e uma descrição
personalizada exercitam o mesmo caminho das runas do catálogo.

Os casos de interação cobrem afinidade de Terra, condição completada na diagonal
pelo Refrator, arraste, troca sob o cursor parado e dois Readers. Uma runa de ensaio
concede carga em duas direções. A consulta preserva as cargas e o próximo sorteio
dos seletores aleatórios, inclusive em seleções encadeadas e destinos de movimento.
Na leitura real, a Gota se desfaz, deixa resíduo na origem e dá carga permanente
à runa de baixo, inclusive com Fortalecedor. Para ver a cena, acrescente
`--render` ao comando da suíte e abra `project/tests/panel-inscription-*.png`
na pasta de resultados. As capturas incluem a ficha de Derretimento,
os dois destinatários da runa de ensaio e a Gota nas três superfícies. A captura opcional inclui a casa de Derretimento com e sem a marca de petrificação para inspeção visual.

### Como acrescentar uma runa à apresentação

Defina seus elementos e a sequência de recursos `GameEffect` no `RuneData` da
runa. Cada efeito descreve seu gatilho, condição, seletor e ação. O
`TooltipBuilder.build_rune_effect_pages` preserva o índice de cada ocorrência
para o diagrama e o destaque no tabuleiro. Duas referências ao mesmo efeito
ocupam duas páginas. Se acrescentar um seletor, implemente a prévia de casas
possíveis em `get_preview`, inclusive quando a execução escolhe uma delas por
sorteio. A loja e o inventário mostram o alcance previsto. O painel consulta as
casas e os destinatários reais. `TooltipBuilder.build_rune_tooltip` monta a
ficha completa. Uma `description_override` no efeito substitui a descrição
daquela ação. Uma `description_override` na runa substitui o conjunto de ações.
O preço vem da oferta e os valores de planejamento vêm da casa sob o ponteiro.

Para uma ação nova, implemente suas descrições e palavras-chave na classe de
`EffectAction`. Os símbolos compartilhados com o caderno vêm das palavras-chave
em `TooltipFormatter.ACTION_SYMBOLS` e dos resíduos reconhecidos em
`action_symbols`. Uma palavra-chave existente já traz o símbolo correspondente.
A ordem de leitura visual mantém os efeitos da própria casa juntos e cada selo conserva o índice da ação na regra do jogo. A suíte
passa a incluir a nova runa assim que ela entrar no catálogo do jogo.

O leitor luminoso é exercitado em `read_focus` (contato no slot visitado, ativações simultâneas, saída para o cristal após a última nota com casas esgotadas ou vazias no fim, cancelamento) e em `mana_activation` (acionador real, golpe grave, absorção e descarga antes do resultado). `panel_inscription` acompanha duas sinfonias na mesma batalha. A revisão artística do voo e da descarga usa captura separada da cena normal.

O cenário de `panel_inscription` cobre filtro local por elemento efetivo, persistência durante o voo e expiração, híbridas, ativações simultâneas e limpeza ao cancelar. Na partida verifica os elementos de cada ativação e a desativação da exposição após a descarga. O ritmo e a legibilidade das cores são revisados em captura do jogo.

O teste de inscrição compara a duração do filtro em passos com 0, 25 e 150 ativações e verifica que cor e brilho terminam em um passo e que uma nova nota retoma o intervalo inicial após a recuperação.

A suíte `reader_split` exercita Redemoinho em uma partida, contato simultâneo nos centros, cores efetivas, recomposição, cancelamento, destinos repetidos, velocidade máxima e grupos aninhados.

No build de desenvolvimento, Tab abre o console de runas da partida. Digite o nome ou ID e pressione Enter, ou clique no resultado. Exemplos: `inv quartzo`, `painel plasma @2,3` (coluna, linha, começando em 1). A suíte `rune_console` carrega primeiro o script do console, verifica o vínculo da cena e depois testa Tab, entrada, destino, capacidade e atualização do painel e do inventário.

### Som e animação da bancada

Use o executor isolado com as suítes ritual, reading_events e audio_materials.
A primeira usa o mouse na cena de produção para testar o círculo, a pausa no
meio do pulso, a petrificação, a tentativa de arrasto, a ruptura e o caminho
do Calor até o placar. A segunda observa os eventos reais de leitura,
condições e transformações. A terceira cobre o banco por material,
as compras, as notas elementais e o silêncio. A suíte mana_visual também
inclui a renovação da Fonte, encaixes e recusas.

Para a revisão humana, observe a bancada inteira em 640 × 360. Acione o
círculo, acompanhe a petrificação da Obsidiana e o depósito de Chuva, então
recolha Mana na casa de baixo. Na loja observe uma renovação completa,
uma renovação interrompida e uma recusa sem saldo. Confira o som das compras
de cada tipo de item e a última nota antes do grave do cristal. A saída Dummy
permite gravar o barramento Master, mas os testes não avaliam preferência
de timbre ou volume percebido.

## Entidade do cristal

A suíte `crystal_entity` usa a cena principal e movimentos de mouse reais. Cobre
a espera no cristal, a troca entre duas cópias da mesma runa, a permanência
na ficha e a alternância do olhar entre a ficha e o jogador, mesmo se a ficha
estiver abaixo do olho. Também cobre a saída pelo selo,
o cancelamento durante o tremor, a primeira casa vazia e a volta após a absorção. Com `--suite crystal_entity --render`,
as capturas ficam em `project/tests/crystal-*.png` para inspeção visual.
As suítes `ritual` e `read_focus` verificam pausa, clique repetido,
reinício, ordem das notas e liberação do leitor ao ocultar o tabuleiro.
O sorriso e o crescimento espontâneos usam um gerador privado. A frequência
e a aparência desses gestos são verificadas na revisão visual.

A suíte `notebook_ui` também consulta um modificador e uma relíquia na loja por movimento real do ponteiro. Confere a desobstrução do alvo, a troca de conteúdo sem baixar o grimório, o retorno à primeira entrada, a espera ao sair e o cancelamento no arraste. A suíte também consulta a máquina de raridade na loja e confere as chances exibidas. Na revisão visual, compare a leitura compacta com a fonte das dicas simples a 640×360, 1280×720 e 1920×1080. Confira as folhas das fichas longas e a virada nos dois sentidos.

O grimório compacto usa o Caderno de campo para as runas. A suíte notebook_rules percorre o catálogo e verifica a redação das cargas, o consumo de Calor, a condição de Ninfa, o bônus permanente de Gelo e as cinco afinidades de Humano. Confira na loja se “Consuma todo o Calor” fica em uma linha, se Passiva acompanha o verde do símbolo e se o preço de Humano aparece por inteiro. Na bancada, use a roda nas fichas de várias folhas. A pontuação, o custo e o cálculo do multiplicador continuam sob responsabilidade das regras do jogo.

### Labareda, Raio e consultas da loja

Em `runes_v5`, quatro Explosões rendem 800 pontos e multiplicador de O Inferno igual a 1,05⁴, com ou sem Conector. A suíte compara o histórico e o contador de Fogo com zero a três destinatários elegíveis. Runas esgotadas e desativadas ficam de fora. Dois ou mais destinatários compartilham um grupo simultâneo sem incluir a origem. Um destinatário sozinho não abre grupo e pode herdar o grupo de Raio.

Em runes_v5, cada vizinha ortogonal de Fogo rende 100 pontos e 1 de Calor a Labareda. Cada Raio conta as instâncias ativadas no próprio ramo. Disparos aninhados compartilham o grupo de simultaneidade, incluindo a recuperação de carga de Eletricidade e a contagem única por rodada das relíquias. A aula de prática demonstra o consumo de Calor com Incêndio.

Em notebook_ui, a máquina apresenta só as raridades e a fonte só os elementos. A suíte confere as chances depois de um pedestal, o cancelamento e a venda por arraste com retorno à consulta.

O grimório apresenta os seis pedestais, o Overclock e o selo da relíquia. Os testes exercitam a troca de página, a compra sem mover o ponteiro, a falta de Mana, o altar vazio e a prioridade da instrução de prática. Em runes_v5, dois Raios com Conector ou Ressonador verificam, por origem, os pontos dos dois disparos, a carga de Eletricidade e a contagem de instâncias para relíquias.

### Vínculos e previsão no painel

Em `panel_inscription`, o mouse percorre Vida e Luz antes e depois de uma possível absorção. O teste verifica o destino da silhueta, a exigência de carga e a conservação da Alma, dos espaços e dos pontos. Para Transformação, verifica o sacrifício de uma vizinha e o bloqueio pela ocupação do destino. O teste também separa uma Formação Rochosa ao retirar sua ligação, verifica a leitura reversível da Anomalia ao posicionar Mudança e preserva o segredo de Humano. A roda isola os destinatários e a saída do painel libera as poses temporárias. Revise opacidade e movimento na cena renderizada.

### Estante dos grimórios

Na estante, o clique esquerdo seleciona a partida e o direito consulta uma capa. A suíte `practice` abre as sete capas, consulta as runas e verifica que ler outro grimório não altera a escolha nem permite iniciar a partida errada. A roda folheia os verbetes e volta à abertura. A suíte confere os limites do livro, a folha vazia após a última runa ímpar, a saída durante a virada e a conservação da escolha, da paisagem e do estado da partida. O canto inferior esquerdo confirma a seleção.

## Progressão da loja e dos grimórios

- shop_reconstruction testa acesso às ações, liberação por rodada e ocupação, concessão conjunta de pedestais e máquina, adiamento do selamento e da fornalha, persistência e interrupção de uma revelação.
- grimoire_feats testa destruição, lotes de ativação e a combinação de depósito de Mana, Anomalia e cristalização na mesma partida.
- Conferir manualmente tinta e decoração, luzes até as órbitas e ignição, inclusive ao mudar a ordem da expansão e dos modificadores.

## Páginas contextuais de desbloqueio

- A suíte unlock_lessons cobre a entrada na loja, navegação com a roda, ações pagas e rejeitadas, volta ao painel, estante e persistência. A loja restrita do Cientista mantém suas próprias páginas.
- Conferir no Godot a passagem de tinta pela superfície da água, incluindo o meio sob as ofertas, após comprar um giro elemental. Rever suportes, selo e equipamentos mantendo os alvos livres do livro.

## Runas v6

`python tools/run_tests.py --suite runes_v6 --godot <executável>` confere as regras fechadas em `design/runes_set_6` no vault.

- Refractor amplia os quatro lados em pontos, condição, alvo, custo e passiva. Formação Rochosa continua ligada só pelos lados. O slot só pulsa quando uma diagonal participa.
- Um recuo passa pelos slots entre a saída e a chegada, incluindo a chegada. Areia, Nuvem, Sopro e Vendaval usam esse caminho.
- Rubi, Estalactite, Diamante, Golem, Incêndio, Erupção, Ordem, Furacão, Geada, Mar, Estagnação, Caos, Djinn e Vida têm casos válidos e casos em que nada deve acontecer.
- Accumulator paga na mesma leitura e guarda presentes de outras runas. Charger devolve sobras uma vez e espera a próxima runa quando está vazio. Transmuter olha o slot anterior.
- O Alquimista desvia a Mana do saldo. O Baluarte, A Criança e O Palhaço contam apenas o que o texto diz.
- Os pesos da loja são conferidos nos níveis 1, 7 e 40.
- Uma leitura sem ciclo reconhecível vira loop no milésimo acionamento. É a saída de segurança para painéis com Caos.

A suíte usa painéis fixos. Ela não mede equilíbrio nem se um iniciante entende os textos.
