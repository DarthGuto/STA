# Backlog — STA

Atualizado em 29/11/2026. Consolida o corte vertical e o back-end (.NET: STA.Application, STA.Infrastructure, STA.Api) e o diagnóstico do front-end Flutter.

Legenda: `[x]` concluído · `[ ]` pendente · **P0** quebra dados ou fluxo · **P1** inconsistência ou dívida técnica

> Os itens do front-end (seção 3) vêm de uma análise de código feita antes deste arquivo. Confirme cada bug no código atual antes de corrigir.

---

## 1. Concluído

### 1.1 Moeda original no item e resumo agrupado por moeda
- [x] Par `(ValorEstimado, Moeda)` preservado no item. `ItemRoteiro`, `WorkerExtracaoPrints` e `RoteirosEndpoints` mantêm valor e moeda originais (maiúsculo: JPY, USD, BRL), sem conversão na extração.
- [x] `CalcularResumoFinanceiro` consolida totais e subtotais por categoria, agrupados por moeda original.

### 1.2 Abstração de extração e fallback multi-modelo / multi-fonte
- [x] Contrato estável: `IExtratorDeItem` e `IExtratorComMetricas` isolam os casos de uso e o worker dos provedores.
- [x] `OrquestradorExtratorDeItem` e o registro no `Program.cs` suportam vários modelos (`EXTRATOR_MODELS`, `EXTRATOR_MODEL`, fallbacks) e provedores (`GeminiExtratorDeItem`, `OpenAiCompatibleExtratorDeItem`).

### 1.3 Resiliência operacional, deduplicação e filtros do Runner
- [x] `RoteirosEndpoints` e `WorkerExtracaoPrints` usam `DetectorDuplicataRoteiro` para sinalizar duplicatas sem descartar o item.
- [x] `WorkerExtracaoPrints` e `ExtracaoEndpoints` checam `ImagemRemovidaPeloUsuario` antes de ler/vincular arquivos ou reenfileirar jobs.
- [x] `corte-vertical/Runner/Program.cs` suporta `--skip`, `--only` e `--refazer`, e interrompe a rodada quando todos os modelos esgotam a cota diária (`COTA_DIARIA`).

### 1.4 Higiene do repositório
- [x] `.gitignore` ignora arquivos `*cópia*` e pastas `*[Bb]roken*/`; cópias removidas do rastreamento.
- [x] Varredura do histórico sem chave de API real; chaves ficam em variáveis de ambiente.

---

## 2. Pendente — Back-end

### 2.1 Falha rápida em 429 de cota diária (PerDay)
- [ ] Conferir nos extratores/orquestrador se 429 com indicação `PerDay` falha na hora, sem retries longos. Backoff só para erros transitórios (503, rate-limit momentâneo).
- **Pronto quando:** 429 de cota diária não gera espera improdutiva e marca a tentativa com clareza para o fallback e o Runner.

### 2.2 Moeda de referência do usuário (padrão USD)
- [ ] Adicionar a moeda de referência nas preferências/perfil, com USD como padrão.
- **Pronto quando:** o usuário lê e atualiza a moeda, e o sistema assume USD quando não configurada.

### 2.3 Visão consolidada e orçamento na moeda de referência
- [ ] Criar serviço de conversão que consolida totais e orçamentos do roteiro na moeda de referência, sem alterar `(ValorEstimado, Moeda)` dos itens.
- **Pronto quando:** a visão consolidada mostra totais convertidos sem poluir os cards diários.
- **Depende de:** 2.2. Também resolve as taxas fixas do front (3.2, item 6).

### 2.4 BYOK (chave de API própria) com segurança
- [ ] Aceitar chave do usuário (cota e faturamento próprios), com fallback para a chave do ambiente e redaction rigoroso em logs, exceções e respostas.
- **Pronto quando:** a chave própria funciona sem vazar em nenhum canal e o fallback é seguro quando ausente.
- **Atenção:** o histórico já teve versão que montava `?key={_apiKey}` na URL. Garantir que logs de URL nunca registrem a chave.

### 2.5 Provedor e modelo configuráveis por usuário/contexto
- [ ] Resolver provedor e modelo por usuário, roteiro ou requisição, sem depender só de variáveis de ambiente globais.
- **Pronto quando:** a extração respeita a escolha e mantém compatibilidade com os padrões atuais.

### 2.6 Extrator local (`ExtratorLocal`)
- [ ] Avaliar memória, latência e aderência a JSON estruturado na plataforma alvo e, se viável, implementar sobre `IExtratorDeItem`.
- **Pronto quando:** plugável sem alterar os casos de uso e sem comprometer a estabilidade do dispositivo.

---

## 3. Pendente — Front-end (Flutter)

### 3.1 P0 — Bugs críticos

1. [ ] **Pago/exclusão no detalhe não persistem** (`RoteiroDetalheScreen`)
   - Problema: marcar como pago ou remover item altera `widget.roteiro.itens` em memória, sem notificar nem persistir no `StaAppState`.
   - Problema 2: `indexOf(item)` pode retornar -1 (RangeError) se o status de pago for alternado mais de uma vez com o modal aberto, porque `item` aponta para a instância antiga.
   - Correção: mover as operações para métodos do `StaAppState` e localizar o item por `id`, não por instância.

2. [ ] **Conversão de moeda errada na captura por imagem** (`IncluirItemScreen._capturarComImagePicker`)
   - Problema: `moedaPreferida.converterParaReais(analise.precoEstimado)` aplica a taxa da moeda preferida do usuário, em vez de converter a partir de `analise.moeda`. Valor em JPY é tratado como BRL.
   - Correção: guardar `(valor, analise.moeda)` no item, como no back-end (1.1). Se precisar converter, converter a partir da moeda real.

3. [ ] **Mesmo `id` ao copiar sugestão para um roteiro** (`RoteiroDetalheScreen`)
   - Problema: a cópia mantém `id: sug.id`, gerando duplicatas entre roteiros ou no mesmo roteiro e afetando `removerItens` e a deduplicação.
   - Correção: gerar novo `id` ao copiar.

4. [ ] **Ordenação inicial do `StaAppState`**
   - Problema: `_ordenarFavoritoNoTopo()` roda depois de `_carregarEstadoPersistido()` mas não salva a reordenação, e o getter `roteiros` não garante o favorito no topo após mutações.
   - Correção: ordenar e persistir em um único ponto, depois de qualquer mutação.

5. [ ] **Política de rede e perfil de resolução não aplicados**
   - Problema: `PoliticaRedeEnvio.apenasWifi` e `PerfilResolucaoCamera` aparecem na tela e vão como metadado, mas não bloqueiam nem enfileiram o envio, e o perfil não é tratado no fluxo.
   - Correção: aplicar a política antes do envio (enfileirar em stand-by quando restrita) e aplicar o perfil na captura.

### 3.2 P1 — Pontos de atenção

1. [ ] **Criação de roteiro fora do `StaAppState`**: hoje insere direto em `StaAppState.instance.roteiros` e chama `persistirAgora()`. Centralizar em um método do estado, junto com a ordenação.
2. [ ] **Paleta de acessibilidade parcial** (`RoteiroDetalheScreen`): trocar `tealPrimary`, `coralAction` e `sunYellow` fixos por `AppColors.activePrimary`, `activeAction` e `activeHighlight`, como nas outras telas.
3. [ ] **`ItemRoteiro` com `Expando` e sem `==`/`hashCode`**: o estado de `pagoAntecipadamente` fica fora do campo e não há igualdade estrutural. Avaliar mover para campo do modelo e implementar `==`/`hashCode`.
4. [ ] **Dados mockados com referências compartilhadas**: `MockRoteirosData` reaproveita `itensToquioKyoto.take(...)` em `rot-02` e `rot-03` com os mesmos IDs e `roteiroId: 'rot-01'`. Apagar um item em um roteiro pode removê-lo dos outros. Dar IDs e `roteiroId` próprios por roteiro.
5. [ ] **Erros engolidos na persistência**: `catch` em `web_storage_*.dart` e `catch (_) {}` no `StaAppState` escondem quota excedida, storage bloqueado e JSON inválido. Registrar e mostrar feedback.
6. [ ] **Câmbio fixo e `localhost:5000`**: cotações fixas no enum `MoedaPreferida` (ver 2.3) e URL padrão do serviço de IA apontando para `localhost`, que não funciona em celular físico nem em emulador. Tornar a URL configurável.
7. [ ] **Botões animados duplicados**: `_ActionPulse`, `_TapBounceButton` e `_ConfigPulseButton` repetem a mesma estrutura. Extrair um widget compartilhado.
8. [ ] **Dependência possivelmente sem uso**: `material_ui: ^1.1.0` no `pubspec.yaml`. Confirmar e remover se não for usada.

---

## 4. Ordem sugerida

1. **Integridade de dados no front** (3.1: itens 1, 3, 4 e P1 item 1).
2. **Regras de negócio** (3.1: itens 2 e 5; back-end 2.1).
3. **Moeda de referência de ponta a ponta** (2.2 → 2.3, que também elimina o câmbio fixo).
4. **Alinhamento de UI e limpeza** (3.2: itens 2 a 8).
5. **BYOK e configuração dinâmica** (2.4 → 2.5).
6. **Extrator local** (2.6), por último, por ser o item de maior incerteza.
