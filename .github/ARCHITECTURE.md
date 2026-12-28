# Runes Architecture Map

This document is a fast technical map for agents before any code change.

## Scope / Escopo

PT-BR:
- Mostra os limites entre sistemas.
- Define fluxo principal de execucao e eventos.
- Destaca regras para evitar regressao arquitetural.

EN:
- Shows subsystem boundaries.
- Defines core execution and event flow.
- Highlights rules that prevent architectural regressions.

## Core Runtime Topology / Topologia Principal

| Subsystem | Main File | Responsibility |
|---|---|---|
| EventBus (autoload) | [scripts/autoloads/event_bus.gd](../scripts/autoloads/event_bus.gd) | Central hub for typed gameplay events |
| StatisticsManager (autoload) | [scripts/autoloads/statistics_manager.gd](../scripts/autoloads/statistics_manager.gd) | Battle/run/history tracking + persistence |
| JuiceManager (autoload) | [scripts/autoloads/juice_manager.gd](../scripts/autoloads/juice_manager.gd) | Feedback and feel orchestration |
| Reader | [scripts/logic/reader.gd](../scripts/logic/reader.gd) | Traverses slots and drives activation loop |
| BattleContext | [scripts/logic/battle_context.gd](../scripts/logic/battle_context.gd) | Runtime state API for effects |
| GridManager | [scripts/logic/grid_manager.gd](../scripts/logic/grid_manager.gd) | Grid state, placement, spatial queries |
| GameManager | [scripts/logic/game_manager.gd](../scripts/logic/game_manager.gd) | High-level phase and progression control |
| PanelManager | [scripts/logic/panel_manager.gd](../scripts/logic/panel_manager.gd) | Round execution on the runic board and publication of its final score |
| ShopManager | [scripts/logic/shop_manager.gd](../scripts/logic/shop_manager.gd) | Economy/shop lifecycle |
| SharedInventory | [scripts/logic/shared_inventory.gd](../scripts/logic/shared_inventory.gd) | Shared capacity, transfers, equipment and sale ownership |
| SlotModifierInstance | [scripts/logic/slot_modifier_instance.gd](../scripts/logic/slot_modifier_instance.gd) | Per-installation modifier state |
| RuneStatContribution | [scripts/logic/rune_stat_contribution.gd](../scripts/logic/rune_stat_contribution.gd) | Reversible score and charge contributions |

## Propriedade e tempo de vida

| Dado | Dono | Quando termina |
|---|---|---|
| Bônus permanente de runa | `RuneInstance` | Segue a mesma cópia ao mudar de lugar. Renascimento tem sua própria regra de herança. |
| Resíduo, duração e estado da casa | `SlotInstance` | Consumo, expiração ou limpeza do painel. Trocar equipamento preserva as marcas já criadas. |
| Memória do Acumulador e capacidade de produzir anomalia | `SlotModifierInstance` | Substituição, mesmo pelo mesmo tipo, ou remoção do equipamento. |
| Parcela de pontos e cargas recebida de uma casa | `GridSlot` via `RuneStatContribution` | Saída da runa ou mudança dos estados. A parcela anterior é retirada antes do recálculo. |
| Dados intermediários entre efeitos de uma leitura | `SlotProcessor` | Fim ou cancelamento da leitura. |
| Contexto da batalha | `Reader` | O painel e o EventBus compartilham a referência durante a leitura. O resultado fechado continua disponível no registro da rodada. |
| Histórico de uma relíquia | `RelicInstance` | Segue a cópia entre bolsa e painel. `PanelInstance` mantém o vínculo nos dois sentidos. |

### Como estender

- Defina em qual linha da tabela o novo dado se encaixa e teste o evento que encerra sua validade. Recursos `.tres` descrevem regras compartilhadas. Guarde o progresso de cada cópia na instância correspondente.
- Registre um efeito de equipamento na fábrica de efeitos e use `slot.equipment` para memória por instalação. Teste duas casas com a mesma definição, a troca por outro tipo e a reinstalação do mesmo tipo.
- Encaminhe itens físicos por `SharedInventory`. A loja consulta a entrega antes da cobrança. O sinal de compra informa a apresentação após a confirmação da compra. Uma venda exige a retirada da cópia. A interface da fonte apenas indica o preço e encaminha o gesto.
- Para mover runas, use `move_to_board` e `move_to_bag`. `InventoryManager.transfer` reserva a posição até o destino confirmar a transferência. A reorganização preserva a contagem de aquisições.
- Para equipar relíquias, consulte `can_equip` e confirme por `equip`. `PanelInstance.can_attach_relic` consulta os limites e as incompatibilidades em `RelicData` também nas chamadas sem interface.
- Para testar a integração na cena principal, execute `python -B tools/run_tests.py --godot <executável> --suite architecture`. As suítes `ritual` e `crystal_entity` cobrem a retomada pela mesma entrada da partida.

## Battle Flow / Fluxo de Batalha

1. `GameManager.start_level` opens a fresh planning window and stocks the shop once.
2. `PanelManager.start_battle` opens the ledger. `Reader.start_sequence` creates one `BattleContext` and prepares the grid without consuming duration.
3. Each valid step publishes visual signals, processes residues, activates the rune when eligible and records the read.
4. On completion, the Reader resolves round-end hooks before `GridManager.process_round_end` ticks states once. The panel publishes the final score.
5. On interruption, `Reader.stop_sequence` retires its generation and releases the matching context. `PanelManager` signals cancellation so `GameManager` returns to planning. Cancellation skips victory, rewards and expiry. Effects already committed during the reading are not rolled back.

Key file references:
- [scripts/logic/reader.gd](../scripts/logic/reader.gd)
- [scripts/logic/battle_context.gd](../scripts/logic/battle_context.gd)
- [scripts/core/events/slot_read_event.gd](../scripts/core/events/slot_read_event.gd)

## Effect Pipeline / Pipeline de Efeitos

Pipeline order:
- Trigger -> Condition -> Selector -> Action

Implementation anchors:
- GameEffect container: [scripts/effects/game_effect.gd](../scripts/effects/game_effect.gd)
- Conditions: [scripts/effects/conditions](../scripts/effects/conditions)
- Selectors: [scripts/effects/selectors](../scripts/effects/selectors)
- Actions: [scripts/effects/actions](../scripts/effects/actions)
- Runtime context object: [scripts/effects/effect_context.gd](../scripts/effects/effect_context.gd)

Resource layout:
- Active effects: [resources/effects/rune_effects](resources/effects/rune_effects)
- Shared selectors/conditions/filters: [resources/effects/shared](resources/effects/shared)

## Data-Driven Contract / Contrato Data-Driven

PT-BR:
- Dados em `.tres` definem comportamento.
- Codigo interpreta e executa comportamento.
- Novos conteudos devem priorizar criacao de novos resources e componentes standalone.

EN:
- `.tres` data defines behavior.
- Code interprets and executes behavior.
- New content should prefer new resources and standalone components.

Primary pattern:
- Data -> Instance -> Manager

Examples:
- RuneData -> RuneInstance -> GridManager
- PanelData -> PanelInstance -> PanelManager
- RelicData -> RelicInstance -> RelicProcessor

## Event Contracts / Contratos de Evento

Current typed event files:
- [scripts/core/events/game_event.gd](../scripts/core/events/game_event.gd)
- [scripts/core/events/slot_read_event.gd](../scripts/core/events/slot_read_event.gd)
- [scripts/core/events/panel_complete_event.gd](../scripts/core/events/panel_complete_event.gd)
- [scripts/core/events/planning_event.gd](../scripts/core/events/planning_event.gd)
- [scripts/core/events/economy_event.gd](../scripts/core/events/economy_event.gd)
- [scripts/core/events/relic_activated_event.gd](../scripts/core/events/relic_activated_event.gd)
- [scripts/core/events/infinite_loop_event.gd](../scripts/core/events/infinite_loop_event.gd)

Rule:
- Prefer EventBus and signals for cross-system communication.
- Avoid direct manager-to-manager hard references when an event boundary exists.

## Architecture Guardrails / Guardrails Arquiteturais

Do:
- Keep effect components modular and standalone.
- Keep behavior in resources where possible.
- Preserve EventBus boundaries when integrating systems.

Do not:
- Introduce direct coupling between managers if EventBus/signal can solve it.
- Add new gameplay logic only in UI scripts.
- Reuse legacy migration scripts for normal development workflows.

## Extension Playbook / Playbook de Extensao

For a new effect:
1. Add or reuse condition/selector/action component in [scripts/effects](../scripts/effects).
2. Create resource in [resources/effects/rune_effects](resources/effects/rune_effects).
3. Reuse shared resources in [resources/effects/shared](resources/effects/shared) when possible.
4. Validate keyword exposure and tooltip behavior.

For debugging effect execution:
- Start with [docs/rune_effects_debug.md](docs/rune_effects_debug.md).
