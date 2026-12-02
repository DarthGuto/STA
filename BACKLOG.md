# Backlog — STA

Atualizado em 01/12/2026. Consolida o corte vertical e o back-end (.NET: STA.Application, STA.Infrastructure, STA.Api) e o diagnóstico do front-end Flutter.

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
- [x] A preferência de moeda fica no estado sincronizado por usuário; USD passa a ser o padrão quando ainda não há escolha salva.
- **Pronto quando:** o usuário lê e atualiza a moeda, e o sistema assume USD quando não configurada.

### 2.3 Visão consolidada e orçamento na moeda de referência
- [x] Serviço consulta cotações de referência diárias, mantém cache local e converte preços exibidos e totais na moeda preferida sem alterar `(ValorEstimado, Moeda)` dos itens.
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

### 2.7 Fluxo de captura e processamento de imagens
- [ ] Consolidar o contrato da `STA.Api` para envio individual e em lote, com status por imagem, ordem original do envio, consulta de resultados e atualização posterior do item salvo.
- [ ] Garantir que cada resultado da IA seja salvo primeiro na biblioteca global de sugestões. A revisão posterior deve atualizar o mesmo item, sem criar duplicata, e permitir associação a um roteiro.
- [ ] Preservar sempre os arquivos originais do usuário. Apagar somente cópias temporárias derivadas criadas pelo serviço, conforme a política de retenção.
- **Pronto quando:** envios individuais e em lote mantêm status e ordenação, resultados completos e parciais ficam consultáveis, e a edição do usuário atualiza o item persistido.

---

## 3. Pendente — Front-end (Flutter)

### 3.1 P0 — Bugs críticos

1. [x] **Pago/exclusão no detalhe persistem** (`RoteiroDetalheScreen`): o detalhe atualiza o item por ID no `StaAppState`, mantém a ação de pago reversível sem fechar e remove do roteiro preservando o item na biblioteca.

2. [x] **Conversão de moeda na captura por imagem** (`IncluirItemScreen` e fila de análises): o valor auxiliar em reais usa a taxa da moeda identificada na análise; `(valor, moeda)` originais permanecem no item.

3. [x] **Mesmo `id` ao copiar sugestão para um roteiro** (`RoteiroDetalheScreen`): cada cópia recebe novo ID; a sugestão original é removida da coleção local ao concluir a inclusão.

4. [x] **Ordenação inicial do `StaAppState`**: reordenação após carregar estado agora é persistida; ao escolher favorito, ele volta para o topo.

5. [x] **Política de rede e perfil de resolução aplicados**: câmera e galeria usam `PerfilResolucaoCamera`; a fila espera quando a rede atual não satisfaz `PoliticaRedeEnvio`, informa o estado e retoma automaticamente quando a conexão permitida volta.

6. [x] **Biblioteca pessoal some após reiniciar o app/API**
   - Problema observado em 01/12/2026: após reiniciar Flutter e APIs, a conta continuou existindo, mas itens pessoais anteriores deixaram de aparecer; permaneceram sugestões genéricas, novas adições e roteiros.
   - Causa: o commit `affd049` trocou a chave local `sta_local_state_v1` pela chave por usuário `sta_local_state_v2_<id>` sem migrar o estado antigo; além disso, o helper nativo não persistia dados e só o navegador tinha armazenamento local.
   - Correção: migrar o snapshot legado uma única vez para o primeiro usuário autenticado, sem reaproveitá-lo em outras contas; persistir snapshots também no armazenamento nativo; carregar o backup local antes da API e reenviá-lo quando o servidor estiver vazio, sem apagar a cópia local em falhas de rede.
   - **Pronto quando:** itens da conta continuam visíveis depois de reiniciar Flutter e APIs, com a mesma conta, sem misturar conteúdo entre usuários.

7. [x] **Adicionar ao roteiro não pode marcar o item como certeza**
   - Problema: o card exibe `status` (“Desejado”/“Confirmado”) e a inclusão manual no roteiro define “Confirmado”, confundindo planejamento no roteiro com a certeza pessoal do usuário.
   - Correção: a certeza só muda quando o usuário a escolhe explicitamente na edição do item; adicionar ao roteiro não deve alterar essa decisão.

8. [ ] **Editar qualquer item já salvo**
   - Problema: itens existentes, inclusive itens analisados pela IA, não exibem sempre uma ação de edição acessível.
   - Correção: disponibilizar o lápis em todos os itens salvos, abrindo a edição do mesmo item e preservando seu ID.

9. [x] **Estados independentes de pagamento e ingresso**: pagamento percorre Gratuito → Aguardando pagamento → Pago; ingresso percorre Entrada livre → Ingresso necessário → Ingresso adquirido. Marcar explicitamente como Imprescindível preenche Aguardando pagamento quando há valor e Ingresso necessário quando há data marcada/validade. Estados ficam separados da certeza e são persistidos no estado local e na API.

### 3.2 P1 — Pontos de atenção

1. [x] **Criação de roteiro fora do `StaAppState`**: centralizada em um método do estado, junto com a ordenação.
2. [ ] **Paleta de acessibilidade parcial** (`RoteiroDetalheScreen`): trocar `tealPrimary`, `coralAction` e `sunYellow` fixos por `AppColors.activePrimary`, `activeAction` e `activeHighlight`, como nas outras telas.
3. [ ] **`ItemRoteiro` sem `==`/`hashCode`**: `pagoAntecipadamente` agora é campo final do modelo; avaliar igualdade estrutural separadamente.
4. [ ] **Dados mockados com referências compartilhadas**: `MockRoteirosData` reaproveita `itensToquioKyoto.take(...)` em `rot-02` e `rot-03` com os mesmos IDs e `roteiroId: 'rot-01'`. Apagar um item em um roteiro pode removê-lo dos outros. Dar IDs e `roteiroId` próprios por roteiro.
5. [ ] **Erros engolidos na persistência**: `catch` em `web_storage_*.dart` e `catch (_) {}` no `StaAppState` escondem quota excedida, storage bloqueado e JSON inválido. Registrar e mostrar feedback.
6. [ ] **URL padrão `localhost`**: a URL padrão do serviço de IA não funciona em celular físico nem em emulador. Tornar a URL configurável. Cotações fixas removidas (ver 2.3).
7. [ ] **Botões animados duplicados**: `_ActionPulse`, `_TapBounceButton` e `_ConfigPulseButton` repetem a mesma estrutura. Extrair um widget compartilhado.
8. [ ] **Dependência possivelmente sem uso**: `material_ui: ^1.1.0` no `pubspec.yaml`. Confirmar e remover se não for usada.
9. [ ] **Identificação da conta nas configurações**: exibir o e-mail da conta autenticada. Manter login por e-mail como forma inicial de acesso; avaliar login por nome de usuário posteriormente.
10. [ ] **Ação de localização consistente em todo o app**: sempre que um item de roteiro mostrar endereço ou localização, tornar o texto e/ou ícone acionável e sugerir abrir no app de preferência da pessoa (Google Maps, Apple Maps, Waze ou Uber), com fallback se o app não estiver instalado. Avaliar, separadamente, a viabilidade de um mapa embutido com solução gratuita. Considerar Lyft, Cabify e 99 futuramente, se fizer sentido.
11. [ ] **Menu adaptado por plataforma**: diferenciar as opções de configurações entre navegador e app nativo no celular. Na versão web, explicar ou ocultar opções que o navegador não consegue detectar/aplicar com confiabilidade (como distinguir Wi-Fi de rede celular); no app nativo, manter as opções compatíveis com os recursos do dispositivo.

### 3.3 Fluxo de captura e importação por IA
- [ ] **Captura contínua pela câmera:** verificar o tamanho da imagem, reduzir a cópia de envio quando necessário segundo o perfil de qualidade e enfileirar a análise sem bloquear a câmera. Permitir novas fotos enquanto as anteriores são enviadas ou analisadas.
- [x] **Política de rede na fila:** quando a preferência for “Apenas Wi-Fi”, manter os envios aguardando até haver Wi-Fi; informar o estado da fila e retomar os envios quando a conexão permitida voltar.
- [ ] **Galeria com uma imagem:** manter a imagem visível durante o processamento, com indicação/animação de análise; ao receber o resultado, exibir o item real para revisão. Como ele já foi salvo na biblioteca global, editar confirmação, requisito de ingresso e data/horário deve atualizar esse mesmo item.
- [ ] **Galeria com várias imagens:** aceitar seleção múltipla, mostrar processamento por imagem ou no banner, preservar a ordem de envio e exibir os resultados em dois grupos: primeiro itens completos, depois itens parciais/requerendo revisão; dentro de cada grupo, respeitar a ordem de envio.
- [ ] **Revisão e destino:** permitir selecionar itens retornados para associar ao roteiro escolhido; itens não selecionados continuam como sugestões globais. Campos confirmados, requisito de ingresso e data/horário devem persistir na entrada correspondente.
- [ ] **Falha, resultado parcial e nova tentativa:** mostrar o estado real de cada imagem e permitir revisão ou reenvio sem apresentar a prévia local como se fosse resultado da IA; não apagar a mídia original.
- [ ] **Banner após mover para Stand-by:** a confirmação no rodapé deve desaparecer automaticamente após alguns segundos, sem exigir que o usuário toque em “Desfazer”.
- [ ] **Reanálise após “Desfazer”:** desfazer deve restaurar o item a um estado em que possa ser analisado novamente, preservando a referência à imagem original e permitindo reenviar sem recriar manualmente a captura.
- [ ] **Banner não pode cobrir ações fixas:** mensagens de confirmação (por exemplo, “Incluído em ...”) devem respeitar a área ocupada pelos botões inferiores e continuar legíveis sem bloquear nenhuma ação.
- **Pronto quando:** a câmera permanece pronta para capturas sucessivas; envios individuais e em lote têm feedback claro; resultados completos/parciais aparecem na ordem combinada; e a revisão salva alterações no item global correto.

---

## 4. Ordem sugerida

1. **Integridade de dados no front** (3.1: itens 1, 3, 4 e P1 item 1).
2. **Fluxo de captura e importação por IA** (2.7 e 3.3: câmera contínua, lote da galeria, estado do processamento, revisão e atualização dos itens globais).
3. **Regras de negócio** (3.1: itens 2 e 5; back-end 2.1).
4. **Moeda de referência de ponta a ponta** (2.2 → 2.3, que também elimina o câmbio fixo).
5. **Alinhamento de UI e limpeza** (3.2: itens 2 a 8).
6. **BYOK e configuração dinâmica** (2.4 → 2.5).
7. **Extrator local** (2.6), por último, por ser o item de maior incerteza.
