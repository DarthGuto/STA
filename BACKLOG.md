# Backlog — STA

Atualizado em 03/12/2026. Consolida o corte vertical e o back-end (.NET: STA.Application, STA.Infrastructure, STA.Api) e o diagnóstico do front-end Flutter.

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
- [x] Conferido nos extratores/orquestrador: 429 com indicação `PerDay` falha imediatamente com categoria `COTA_DIARIA`; retry/backoff fica restrito a rate-limit transitório e 503.
- **Pronto quando:** 429 de cota diária não gera espera improdutiva e marca a tentativa com clareza para o fallback e o Runner.

### 2.2 Moeda de referência do usuário (padrão USD)
- [x] A preferência de moeda fica no estado sincronizado por usuário; USD passa a ser o padrão quando ainda não há escolha salva.
- **Pronto quando:** o usuário lê e atualiza a moeda, e o sistema assume USD quando não configurada.

### 2.3 Visão consolidada e orçamento na moeda de referência
- [x] Serviço consulta cotações de referência diárias, mantém cache local e converte preços exibidos e totais na moeda preferida sem alterar `(ValorEstimado, Moeda)` dos itens.
- **Pronto quando:** a visão consolidada mostra totais convertidos sem poluir os cards diários.
- **Depende de:** 2.2. Também resolve as taxas fixas do front (3.2, item 6).

### 2.4 BYOK (chave de API própria) com segurança
- [x] Configurar provedor/modelo e chave pessoal no app nativo; guardar a chave em armazenamento seguro local, separado por conta autenticada, sem incluí-la no snapshot da STA.
- [x] Quando há chave pessoal, enviar imagem e chave diretamente ao endpoint HTTPS fixo do provedor escolhido, sem passar pela STA.Api/STA.AiService; impedir redirecionamentos e não exibir corpos brutos de erro. Sem chave pessoal, manter a rota atual usando a configuração do servidor.
- [ ] Validar chamada real com chaves de cada provedor suportado e compilar/testar a variante Android.
- **Pronto quando:** a chave própria funciona sem vazar em nenhum canal e o fallback é seguro quando ausente.
- **Atenção:** o histórico já teve versão que montava `?key={_apiKey}` na URL. Garantir que logs de URL nunca registrem a chave.

### 2.5 Provedor e modelo configuráveis por usuário/contexto
- [x] Resolver provedor e modelo da configuração segura local da conta; a escolha vale para as capturas feitas nesse aparelho e não depende das variáveis globais quando a chave pessoal está ativa.
- **Pronto quando:** a extração respeita a escolha e mantém compatibilidade com os padrões atuais.

### 2.6 Extrator local (`ExtratorLocal`)
- [x] Avaliação inicial: não há OCR ou modelo local no app; o fallback atual usa apenas o nome do arquivo. OCR isolado não identifica com confiança lugares, preço e ambiguidades, e não atende ao contrato de extração semântica.
- [ ] Reavaliar implementação local quando houver um modelo multimodal pequeno com licença, tamanho, memória e qualidade validados em iOS e Android; manter o fallback atual explicitamente parcial até lá.
- **Pronto quando:** plugável sem alterar os casos de uso e sem comprometer a estabilidade do dispositivo.

### 2.7 Fluxo de captura e processamento de imagens
- [x] Contrato da `STA.Api` para envio individual e em lote, com status por imagem, ordem original do envio, consulta de resultados e atualização posterior do item salvo.
- [x] Cada resultado da IA é salvo primeiro na biblioteca global de sugestões. A revisão atualiza o mesmo item pelo ID, sem duplicata, e permite associação a um roteiro.
- [x] Arquivos originais do usuário são preservados; o serviço remove somente cópias temporárias derivadas conforme a política de retenção.
- **Pronto quando:** envios individuais e em lote mantêm status e ordenação, resultados completos e parciais ficam consultáveis, e a edição do usuário atualiza o item persistido.

### 2.8 Autenticação e recuperação de acesso
- [ ] **Login por provedores sociais:** oferecer login via Google, Apple e Instagram, vinculando as identidades à conta STA existente quando aplicável e preservando o acesso por e-mail.
- [x] **Recuperação por e-mail:** solicitar e validar código de uso único, com validade curta, hash no banco, limite de tentativas e resposta que não revela se a conta existe.
- [ ] **Recuperação por telefone:** permitir redefinição via SMS e/ou WhatsApp após escolha e configuração do provedor.
- [ ] **Configuração de SMTP e validação no aparelho:** configurar o remetente/servidor por segredo de ambiente, aplicar a migração e confirmar entrega do código.
- **Pronto quando:** a pessoa consegue entrar ou recuperar acesso com segurança, com confirmação de identidade e tratamento claro para contas já existentes.
- **Observação:** confirmar disponibilidade e requisitos dos provedores, especialmente Instagram, e escolher os canais de recuperação antes da implementação.

### 2.9 Leitura e tradução de cardápio por imagem
- [x] **Capturar cardápio com câmera ou galeria:** abrir o fluxo especializado a partir da tela de captura e analisar uma imagem com o provedor pessoal configurado no aparelho.
- [x] **Extrair itens estruturados:** organizar pratos e bebidas por seção, com nome original, tradução, descrição, preço/moeda originais, ingredientes e alertas explicitamente identificáveis; marcar trechos ambíguos para conferência sem inventar conteúdo.
- [x] **Oferecer resultados complementares:** mostrar lista interativa, copiar/compartilhar texto e gerar uma ficha visual traduzida exportável.
- [x] **Integrar com roteiros e biblioteca:** permitir escolher um prato e salvá-lo como gastronomia no roteiro selecionado ou na biblioteca global, preservando preço/moeda e contexto do restaurante.
- [x] **Apoiar conferência no local:** alternar nome original e mostrar ingredientes, alertas e motivo específico de conferência retornados pela IA.
- [x] **Gerar imagem legível:** renderizar uma ficha visual traduzida pelo app, sem reconstruir ou alterar a foto original.
- [ ] **Validar em aparelho e provedores:** conferir câmera/galeria, análise real em cada provedor suportado, cópia, compartilhamento, imagem exportada e salvamento em roteiro/biblioteca.
- **Pronto quando:** a pessoa consegue fotografar ou escolher uma imagem, consultar itens e preços traduzidos com moeda preservada, copiar/compartilhar o texto, exportar uma imagem legível e adicionar escolhas ao roteiro. Trechos incertos devem ser identificados como incertos, sem inventar conteúdo.
- **Notas de implementação:** criar contrato e endpoint específicos de cardápio, com extração estruturada distinta da análise genérica de itens. Reaproveitar a infraestrutura de provedores/fallbacks e respeitar as preferências existentes de rede e resolução de imagem. A conversão monetária é auxiliar e não altera o preço/moeda originais.

### 2.10 Auto Arrange a partir da biblioteca global
- [x] O roteiro aceita destino livre persistido e o Auto Arrange consulta a biblioteca global usando correspondência textual com região/local/endereço/nome.
- [x] Incluir os itens compatíveis marcados como Imprescindíveis, mesmo que ainda não estejam associados ao roteiro.
- [x] Preencher o tempo disponível com itens compatíveis, respeitando dia fixo, horário fixo, janela de validade, duração e tempo disponível; itens imprescindíveis incompatíveis continuam incluídos e são contados como fora da capacidade.
- [x] Manter o carrossel/lista de sugestões visível no roteiro, com filtro por categoria, inclusive após a organização automática.
- [x] Distribuir itens complementares preferindo categorias menos representadas em cada dia, preservando horários fixos, janelas, duração, disponibilidade e evitando sobreposições.
- **Pronto quando:** organizar um roteiro combina itens prioritários globais e sugestões relevantes da biblioteca sem perder seus dados ou regras; o usuário pode revisar a proposta antes de aplicá-la. A heurística local ainda precisa ser validada com roteiros e combinações reais.

### 2.11 Revisão acionável e mensagens de rede
- [x] Orientar a IA a sinalizar revisão apenas quando houver dúvida concreta e ação possível; armazenar e exibir o motivo específico. Ausência de dado opcional, como preço/endereço, não exige revisão.
- [x] Separar resultado pendente de organização do lote de item sinalizado pela IA; a interface não deve dizer simultaneamente que nenhum item requer revisão e que há imagem para revisar.
- [x] Não exibir aviso de política “Apenas Wi-Fi” quando o aparelho já está em Wi-Fi. A fila aguarda a conexão permitida sem gerar aviso de erro pela preferência em si.
- [x] Em conexão móvel sem Wi-Fi, oferecer ação explícita para liberar dados móveis somente para cada lote bloqueado, sem alterar a preferência geral.
- **Pronto quando:** revisão aponta motivo concreto e ação possível; preferência de rede é aplicada sem alertas falsos, e falhas informadas oferecem uma ação que a pessoa pode executar.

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

8. [x] **Editar qualquer item já salvo**
   - Problema: itens existentes, inclusive itens analisados pela IA, não exibem sempre uma ação de edição acessível.
   - Correção: disponibilizar o lápis em todos os itens salvos, abrindo a edição do mesmo item e preservando seu ID.

9. [x] **Estados independentes de pagamento e ingresso**: pagamento percorre Gratuito → Aguardando pagamento → Pago; ingresso percorre Entrada livre → Ingresso necessário → Ingresso adquirido. Marcar explicitamente como Imprescindível preenche Aguardando pagamento quando há valor e Ingresso necessário quando há data marcada/validade. Estados ficam separados da certeza e são persistidos no estado local e na API.

### 3.2 P1 — Pontos de atenção

1. [x] **Criação de roteiro fora do `StaAppState`**: centralizada em um método do estado, junto com a ordenação.
2. [x] **Paleta de acessibilidade parcial** (`RoteiroDetalheScreen`): cores da tela agora usam `AppColors.activePrimary`, `activeAction` e `activeHighlight`.
3. [x] **Igualdade estrutural de `ItemRoteiro`**: igualdade e hash consideram todos os campos, com comparação estrutural de tags.
4. [x] **Dados mockados isolados por roteiro**: `rot-02` e `rot-03` recebem cópias com IDs e `roteiroId` próprios.
5. [x] **Erros de persistência visíveis**: erros locais e de sincronização são registrados e apresentados nas configurações, sem `catch` vazio no salvamento do estado.
6. [x] **URL da API configurável**: os serviços usam `STA_API_BASE_URL` por `--dart-define`, evitando depender de `localhost` em dispositivo físico. Cotações fixas removidas (ver 2.3).
7. [x] **Animações de botão compartilhadas**: as três implementações usam `AnimatedActionButton`.
8. [x] **Dependência `material_ui` utilizada**: os imports de componentes visuais usam o pacote declarado no `pubspec.yaml`.
9. [x] **Identificação da conta nas configurações**: exibir o e-mail da sessão; manter login por e-mail como forma inicial de acesso.
10. [x] **Ação de localização consistente**: endereço e localização abrem seletor para Google Maps, Apple Maps, Waze ou Uber, com fallback web para mapas.
11. [x] **Menu adaptado por plataforma**: no navegador, informa a limitação de identificar Wi-Fi/celular; no app nativo, mantém a escolha de rede.

### 3.3 Fluxo de captura e importação por IA
- [x] **Captura contínua pela câmera:** aplicar o perfil de resolução à cópia de envio e liberar novas capturas enquanto a fila analisa as anteriores.
- [x] **Política de rede na fila:** quando a preferência for “Apenas Wi-Fi”, manter os envios aguardando até haver Wi-Fi; informar o estado da fila e retomar os envios quando a conexão permitida voltar.
- [x] **Galeria com uma imagem:** manter a imagem e o estado de análise visíveis; o resultado abre para revisão e atualiza o item global pelo mesmo ID.
- [x] **Galeria com várias imagens:** aceitar seleção múltipla, mostrar progresso, preservar ordem e separar resultados completos dos que precisam de revisão.
- [x] **Revisão e destino:** selecionar resultados para associar ao roteiro; os demais continuam como sugestões globais e os campos atualizam o item correspondente.
- [x] **Falha, resultado parcial e nova tentativa:** exibir resultados parciais, manter originais em memória até a revisão e permitir reenviar somente as imagens com falha.
- [x] **Banner após mover para Stand-by:** a confirmação desaparece automaticamente após cinco segundos.
- [x] **Reanálise após “Desfazer”:** desfazer restaura o item e mantém a referência à imagem original para novo envio.
- [x] **Banner não cobre ações fixas:** a confirmação mantém margem inferior em telas estreitas para não cobrir os controles.
- **Pronto quando:** a câmera permanece pronta para capturas sucessivas; envios individuais e em lote têm feedback claro; resultados completos/parciais aparecem na ordem combinada; e a revisão salva alterações no item global correto.

### 3.4 Fluxo de navegação e descoberta de itens
- [x] **Importação de imagem única:** ao importar uma imagem da galeria ou fechar a câmera após uma captura, retornar à tela que iniciou a ação e mostrar o estado do processamento. Quando terminar, mostrar um banner de conclusão com ação “Abrir item”, sem interromper a navegação.
- [x] **Importação em lote:** retornar à tela de origem, informar que as imagens seguem em processamento em segundo plano e não abrir os resultados automaticamente.
- [x] **Câmera e fila de capturas:** manter as fotos em uma fila temporária enquanto a tela da câmera estiver aberta; permitir remover capturas acidentais; ao fechar, enviar uma imagem no fluxo individual ou várias como lote e retornar à tela de origem.
- [x] **Destaque visual de item novo da IA:** destacar na lista o item recém-retornado pela IA até sua primeira abertura. Esse estado é exclusivo para resultados da IA, não se aplica a inclusões manuais e não deve adicionar tag, selo ou indicador persistente à interface.
- [x] **Alternar sugestões do roteiro:** adicionar ao carrossel um controle com seta para baixo que alterna entre o carrossel compacto atual e uma lista completa de sugestões, mantendo os filtros por categoria.
- [x] **Busca e filtros na biblioteca:** oferecer campo de busca textual e filtro por categoria na lista de itens salvos, para localizar itens em bibliotecas grandes.
- [ ] **Interação durante a animação do carrossel de roteiros:** a alteração recente não ficou a contento segundo o usuário. Retomar depois para avaliar alternativas de movimento e interação, sem considerar resolvido.
- **Pronto quando:** o retorno da captura respeita a tela de origem e o tamanho do lote; resultados individuais podem ser abertos pelo banner ou automaticamente quando apropriado; itens recém-chegados da IA são reconhecíveis sem poluir os cards; sugestões e biblioteca continuam fáceis de percorrer e buscar.

### 3.5 Identidade visual e nome do aplicativo
- [ ] **Renomear o app para Simple Trip:** atualizar o nome exibido no launcher e nos metadados das plataformas iOS e Android, sem alterar identificadores técnicos do app ou da API.
- [ ] **Substituir o ícone do app:** criar/aplicar o ícone aprovado em todos os tamanhos e variantes exigidos pelo iOS e Android, incluindo ícones adaptativos no Android.
- **Pronto quando:** o app instalado aparece como “Simple Trip” com o novo ícone em ambos os sistemas.

---

## 4. Ordem sugerida

1. **Integridade de dados no front** (3.1: itens 1, 3, 4 e P1 item 1).
2. **Fluxo de captura e importação por IA** (2.7 e 3.3: câmera contínua, lote da galeria, estado do processamento, revisão e atualização dos itens globais).
3. **Regras de negócio** (3.1: itens 2 e 5; back-end 2.1).
4. **Moeda de referência de ponta a ponta** (2.2 → 2.3, que também elimina o câmbio fixo).
5. **Alinhamento de UI e limpeza** (3.2: itens 2 a 8).
6. **BYOK e configuração dinâmica** (2.4 → 2.5).
7. **Extrator local** (2.6), por último, por ser o item de maior incerteza.

## 5. Migração para stage remoto

- [x] Diagnosticar a provável falha de login no iPhone: build nativa sem `STA_API_BASE_URL` tentava usar `localhost`, que aponta para o próprio iPhone.
- [x] Preparar imagens Docker multi-stage para `STA.Api` e `STA.AiService`, mantendo segredos fora do repositório.
- [x] Preparar Blueprint de stage com serviços de container separados; nenhuma infraestrutura ou banco de produção é criado.
- [x] Tornar explícita a falta de URL em builds móveis e aumentar o timeout de login para a retomada de serviço gratuito suspenso.
- [ ] Criar o projeto/branch Neon exclusivo de stage, inserir a connection string no serviço API e aplicar as migrations.
- [ ] Criar os serviços a partir do Blueprint e configurar os segredos de análise do stage.
- [ ] Recompilar e instalar no iPhone usando a URL HTTPS real da API stage; confirmar login, persistência e estado.
- [ ] Migrar arquivos temporários de análise para armazenamento durável antes de considerar captura em lote confiável em containers com disco efêmero.
- **Fora de escopo por enquanto:** produção, banco de produção e importação de dados locais.
