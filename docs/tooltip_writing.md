# Guia de escrita das tooltips de Runes

Na primeira leitura, o jogador precisa prever o que vai acontecer e decidir onde colocar o item. Escreva primeiro o efeito que distingue o item. Se uma condição muda essa decisão, mantenha a condição junto ao efeito. Alt fixa a folha. Passe o ponteiro em uma palavra ou símbolo para consultar apenas a definição desse componente na página ao lado. Alt ou Esc encerra a investigação. Não inclua sinergias, exemplos de outras runas ou um segundo verbete.

## Referências em português

Contagem de 12/12/2026. Cada item tem peso igual. Mediana é o comprimento da ficha central. P90 é o menor comprimento que cobre pelo menos 90% dos itens.

| Regra base | Itens | Palavras | Formas distintas | Mediana | P90 | Até 10 palavras | Acima de 20 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Cartas de Slay the Spire | 340 | 3.105 | 300 | 9 | 14 | 211 (62%) | 0 |
| Coringas de Balatro | 149 | 1.561 | 260 | 10 | 16 | 88 (59%) | 3 |
| Runas de Runes | 70 | 1.007 | 191 | 13 | 22 | 17 (24%) | 8 |
| Relíquias de Slay the Spire | 181 | 2.019 | 377 | 11 | 17 | 89 (49%) | 8 |
| Relíquias de Runes | 18 | 278 | 63 | 15 | 18 | 0 | 0 |
| Modificadores de Runes | 14 | 214 | 109 | 16 | 19 | 1 | 0 |
| Peças de Runes | 4 | 16 | 5 | 4 | 4 | 4 | 0 |

Balatro é uma referência especialmente próxima para efeitos passivos que dependem de uma condição. Dos 150 Coringas da versão Steam **1.0.1o-FULL**, 149 têm uma regra fixa na localização brasileira. *Erro de Impressão* gera a descrição durante o jogo. Foram mantidos os custos, as condições como “deve ter espaço” e os exemplos impressos. Nomes de mãos e naipes foram resolvidos em português. Para variáveis de rodada foram usados um cenário com Ás de Espadas e a mão Carta Alta quando aplicável. A contagem principal exclui o valor atual. Incluindo as linhas de estado registradas nos modelos de 37 Coringas, a mediana continua em 10, o P90 sobe a 17 e o total chega a 1.665. Essas medidas usam o texto da localização e não incluem rótulos extras que a interface possa montar durante a partida.

Uma família de Coringas ensina primeiro o ganho de Multi ou Fichas e depois a mão de pôquer exigida. Ao trocar de carta, o jogador procura o valor e a condição nos mesmos lugares. Em Runes, vale testar esse formato nas relíquias que multiplicam pontos por ocorrência. Para o estado da partida, uma linha como **“Mana · +1 de mana na leitura”** permite conferir a consequência antes de consultar a definição.

Slay the Spire usa as descrições base em português de Ataques, Habilidades e Poderes. Inclui incolores. Exclui Status, Maldições, melhorias e um registro vazio. Os textos extraídos do jogo estão nas bases de [cartas](https://spire-archive.com/api/sts1/cards?lang=pt&limit=400) e [relíquias](https://spire-archive.com/api/sts1/relics?lang=pt&limit=400).

## Metas para a primeira revisão

| Medida | Referência atual | Meta editorial |
|---|---:|---:|
| Runas com até 10 palavras | 17/70 | Pelo menos 60% (42 de 70) |
| Mediana e P90 das runas | 13 e 22 | Até 10 e até 16 |
| Mediana e P90 das relíquias | 15 e 18 | Até 12 e até 17 |
| Ficha da primeira lição | Depende dos itens escolhidos | Uma ação principal, de preferência em até 6 palavras |
| Descrições base acima de 20 palavras | 8 runas | Revisar uma por uma e registrar o motivo de cada exceção |

Essas metas orientam o catálogo. Uma regra longa pode ser a melhor escolha para um item com duas interações importantes. Para modificadores e peças, acompanhar primeiro os números e os testes de compreensão. O catálogo de peças já tem mediana de quatro palavras.

## Vocabulário e construção das frases

| Intenção mecânica | Forma preferida | O que preservar |
|---|---|---|
| Pontuar agora | **Pontue** + valor | “+N pontos permanentes” altera ativações futuras. |
| Transferir um bônus | **Dê** + valor + destinatário | **Ganhe** indica que a própria runa recebe. |
| Gastar um recurso | **Consuma** + quantidade + recurso | “Todo o Calor” e “1 de Calor” têm custos diferentes. |
| Executar uma runa | **Ative** + alvo | **Carga** é o recurso. **Ativação** é o evento. Uma leitura pode disparar várias ativações. |
| Indicar alcance | **nos 4 lados** ou **nos 8 slots ao redor** | Só encurte para “vizinhas” se a geometria estiver definida e visível. |
| Indicar duração | **nesta rodada** ou **permanente** | Mantenha o momento do ganho e a duração quando ambos importarem. |

Antes de criar uma palavra-chave, procure a mesma operação em vários itens. Escreva uma definição que funcione em todos, com o mesmo custo, momento e alcance. Ensine a palavra na primeira ocorrência e disponibilize a definição com Alt. Compare a previsão de iniciantes antes e depois da mudança.

Uma construção que vale testar nas relíquias é dar a “Ao fim da leitura” um lugar fixo no cabeçalho e dedicar a linha seguinte ao fator e à condição. Em O Criador, a parte variável pode caber em **“×1,2 por runa criada nesta rodada”**. O texto completo precisa continuar comunicando que o fator é aplicado uma vez por runa. No painel, coloque a marca perto da consequência e mostre duração e valor uma única vez.

Nas fichas, **Mana** e **Anomalia** nomeiam as marcas do slot. Escreva o saldo do jogador em minúscula, como em “+1 de mana ao ler”.

## Como acompanhar

A suíte `tooltip_writing` roda no conjunto normal de testes. Para uma revisão só de texto, execute `python tools/run_tests.py --suite tooltip_writing --godot <executável>`. O runner informa a pasta de resultados. Cada execução conserva seu relatório nessa pasta.

- Abra `tooltip_review.md` para ver a situação das metas, a fila de revisão, as mudanças de vocabulário e quanto texto o painel acrescenta.
- `tooltip_catalog.json` contém o texto que o caderno apresenta antes de investigar. Há uma leitura base por item e cenários separados para painel, painel com marcas e Overclock.
- `tooltip_metrics.json` contém as distribuições, palavras e frequências por família, metas atingidas, ganhos e perdas desde a referência, fila acima de 20 palavras e custo adicional de cada cenário. As faixas, na ordem, são 0–5, 6–10, 11–15, 16–20 e 21+. O campo `short_share` é uma fração entre 0 e 1.
- `docs/tooltip_baseline.json` conserva a medição inicial. Compare a mesma família e o mesmo cenário. Recalibre essa referência apenas em uma revisão editorial deliberada e preserve a versão anterior no histórico.

Conte a regra compacta em minúsculas, com acentos e flexões. Hífen ou apóstrofo interno preserva uma palavra. Exclua números, ordinais numéricos, ícones e pontuação. Na medida de ficha inteira some título, metadados, estado de vida, regra e resultado. Preço, histórico de uma partida e rodapé ficam fora dos cenários base. No painel com marcas, o caso de referência é Óleo com Mana, Anomalia e Em chamas. Esse cenário é um exemplo reproduzível, não uma média das partidas.

A suíte sinaliza falhas de coleta. Metas editoriais geram indicadores para revisão. Acompanhe palavras novas e as frases em que aparecem. Para comparar vocabulário entre jogos, com 500 ocorrências sorteadas sem reposição, esperamos 138 formas em Slay the Spire, 143 em Runes e 154 em Balatro. Contagem bruta de palavras distintas cresce com o tamanho do catálogo.

## Ordem do trabalho

1. **Primeira leitura.** A configuração inicial entrega Vento (5 palavras na regra), Rocha (10), Derretimento (13) e Gota (15). Começar o teste por Vento e pedir que o jogador aponte onde o leitor vai parar. Com Gota, verificar se ele prevê quem ganha a ativação, onde fica a Mana e qual runa é destruída. Usar esses erros para decidir o que ensinar no tutorial.
2. **Famílias repetidas.** Começar pelas 17 relíquias com a mesma abertura e pelas runas de Calor. Testar um modelo por família antes de aplicá-lo às demais.
3. **Descrições longas e estados.** Revisar a fila acima de 20. Conferir cada ficha no inventário, no painel limpo e com marcas. Preservar a consequência que muda a jogada.
4. **Verificação com jogadores.** Mostrar a ficha pela primeira vez durante uma escolha real. Registrar primeira resposta correta, tempo até a resposta, uso de Alt e termos que exigiram explicação. Perguntar “o que acontece, em qual alvo e quando?”. Como primeiro critério de playtest, buscar 4 acertos independentes entre 5 iniciantes por ficha do tutorial. Registrar tempo e erros antes de definir uma meta de velocidade. Repetir com pessoas novas após a revisão.
