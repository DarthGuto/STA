# Backlog — STA

Atualizado em 08/12/2026. Consolida o corte vertical e o back-end (.NET: STA.Application, STA.Infrastructure, STA.Api), o front-end Flutter e as validações feitas no iPhone/Stage.

Legenda: `[x]` concluído · `[ ]` pendente · **P0** quebra dados ou fluxo · **P1** inconsistência ou dívida técnica

### Estado atual resumido
- O build Release mais recente foi instalado no iPhone; a API Stage está Live no Render e conectada ao Neon.
- Login por Google e Facebook já foi testado com sucesso. A correção para atualizar a foto ao alternar de provedor está no build recente, mas ainda precisa de validação no uso. No iOS, o Facebook usa Limited Login e mostra a tela informativa da Meta; a decisão atual é mantê-lo assim e revisitar a experiência depois.
- A câmera permanece em stand-by para discutir se deve abrir automaticamente ao entrar em “Novo item”; não alterar esse comportamento até decisão.
- Itens marcados como pendentes abaixo são trabalho ainda não feito; validações pendentes estão identificadas separadamente.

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
- [ ] **Reduzir atrito para configurar a chave:** avaliar e escolher o fluxo mais simples para a pessoa obter a chave no provedor de IA e cadastrá-la no app, mantendo instruções claras, validação e armazenamento seguro somente no aparelho.
- [x] **Guiar a obtenção da chave:** apresentar links oficiais e instruções por provedor antes do cadastro. A validação real ainda depende da chave do usuário.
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
- [ ] **Separar metadados técnicos do conteúdo do item:** registrar provedor/modelo de IA em metadados internos para estatísticas, sem escrevê-los em Observações ou Comentários exibidos ao usuário; esses campos devem conter apenas informação útil sobre o local ou a experiência.
- **Pronto quando:** envios individuais e em lote mantêm status e ordenação, resultados completos e parciais ficam consultáveis, e a edição do usuário atualiza o item persistido.

### 2.8 Autenticação e recuperação de acesso
- [x] **Google no backend:** validar o ID token, exigir e-mail verificado e vincular a identidade Google à conta STA correspondente.
- [x] **Login Google no app:** botão nativo, obtenção do ID token e integração com o endpoint existente; o backend exige audiência OAuth configurada.
- [x] **Login Facebook no lugar de Instagram:** botão nativo, validação server-side do token Meta, vinculação por e-mail e persistência do identificador Facebook.
- [x] **Ativar login social:** clientes OAuth Google e Meta App configurados fora do repositório; migration Facebook aplicada no Stage; login Google e Facebook testados no iPhone.
- [ ] **Revisitar a experiência do Facebook Limited Login no iOS:** avaliar como contextualizar a tela da Meta sem pedir ATT apenas para ocultar o aviso; manter o fluxo atual até essa revisão.
- [ ] **Login com Apple:** adiado para uma etapa futura, conforme decisão do usuário.
- [x] **Recuperação por e-mail:** solicitar e validar código de uso único, com validade curta, hash no banco, limite de tentativas e resposta que não revela se a conta existe.
- [ ] **Recuperação por telefone:** permitir redefinição via SMS e/ou WhatsApp após escolha e configuração do provedor.
- [x] **Envio de recuperação por e-mail com Resend:** usar a API HTTP, compatível com o Render Free; remetente de teste padrão e credencial por ambiente.
- [x] **Configurar envio de recuperação por e-mail no stage:** chave Resend e segredo `Email__ResetCodePepper` cadastrados como segredos no Render; serviço reiniciado e confirmado como Live.
- [ ] **Validar recuperação por e-mail no stage:** aplicar a migration da recuperação e confirmar a entrega após recompilar/instalar, usando uma conta com e-mail real acessível. A conta de teste atual usa um endereço fictício. O plano gratuito não exige cartão; para entregar a terceiros é necessário verificar um domínio.
- **Pronto quando:** a pessoa consegue entrar ou recuperar acesso com segurança, com confirmação de identidade e tratamento claro para contas já existentes.
- **Configuração pendente:** Google OAuth, Meta App e o canal de recuperação telefônica dependem dos dados das contas dos respectivos provedores.

### 2.9 Leitura e tradução de cardápio por imagem
- [x] **Capturar cardápio com câmera ou galeria:** abrir o fluxo especializado a partir da tela de captura e analisar uma imagem com o provedor pessoal configurado no aparelho.
- [x] **Disponibilizar cardápio somente com BYOK:** ocultar a ação no menu da câmera enquanto não houver chave pessoal guardada no aparelho.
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

10. [x] **Troca de cards no baralho (`_DeckRoteiros` em `main.dart`) — Prioridade:** corrigido o disparo duplo em `whenCompleteOrCancel` via `_assentamentoId` ao interromper uma animação em andamento (pendente apenas validação no aparelho).

11. [x] **Padronizar banners de rodapé em todas as telas (`main.dart` e demais telas):** padronizado via `snackBarTheme` e `mostrarBannerRodapeApp` (`scaffoldMessengerKey`), com texto branco sobre fundo escuro, cantos arredondados (`16px`), duração de **4s** com timer de segurança para ações (`Desfazer`, `Abrir item`, `Organizar com IA`), margem acima dos botões inferiores e limpeza automática ao sair da sessão.

12. [x] **Sem ação para voltar ao abrir detalhe do item (`item_detalhe_sheet.dart`):** adicionado cabeçalho fixo com botão fechar (`X`) e rolagem com `ClampingScrollPhysics` para permitir fechar arrastando para baixo.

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
10. [x] **Avaliação sem origem confiável**: a estrela do detalhe foi removida; novos itens manuais e valores locais ausentes não recebem mais pontuação fictícia. A IA não fornece nota. Uma avaliação comunitária com média de visitantes permanece como feature futura, dependente de persistência e agregação no servidor.
11. [x] **Ação de localização minimalista**: ao tocar no local, mostrar somente o app de mapas escolhido e o app de transporte escolhido nas configurações.
12. [x] **Local ausente nos cards do roteiro**: exibir a melhor informação disponível (bairro/região, nome do local ou endereço); se nenhum campo confiável existir, informar “Local não informado”.
11. [x] **Menu adaptado por plataforma**: no navegador, informa a limitação de identificar Wi-Fi/celular; no app nativo, mantém a escolha de rede.

### 3.3 Fluxo de captura e importação por IA
- [x] **Captura contínua pela câmera:** aplicar o perfil de resolução à cópia de envio e liberar novas capturas enquanto a fila analisa as anteriores.
- [x] **Política de rede na fila:** quando a preferência for “Apenas Wi-Fi”, manter os envios aguardando até haver Wi-Fi; informar o estado da fila e retomar os envios quando a conexão permitida voltar.
- [x] **Galeria com uma imagem:** manter a imagem e o estado de análise visíveis; o resultado abre para revisão e atualiza o item global pelo mesmo ID.
- [x] **Galeria com várias imagens:** aceitar seleção múltipla, mostrar progresso, preservar ordem e separar resultados completos dos que precisam de revisão.
- [x] **Revisão e destino:** selecionar resultados para associar ao roteiro; os demais continuam como sugestões globais e os campos atualizam o item correspondente.
- [x] **Contagem coerente do processamento:** tratar cada imagem como uma unidade e reconciliar total, concluídas, pendentes e em processamento por lote, inclusive após nova tentativa; a soma nunca pode ultrapassar o total enviado.
- [x] **Seleção visual limpa na revisão:** manter preenchimento e borda coloridos nos cards selecionados e o ícone de brilho; remover a bolinha vazia dos não selecionados, preservando o alinhamento. Substituir “A confirmar” por categoria ou outra informação útil quando não houver localização.
- [ ] **Pendências de revisão persistentes:** manter sinalizadas as imagens/resultados que ainda precisam ser verificados, inclusive se a pessoa sair da tela e voltar depois. O box de processamento em Configurações deve ser clicável e abrir diretamente a lista filtrada apenas com esses resultados.
- [ ] **Concluir revisão e seguir para a lista completa:** após verificar todas as pendências, encaminhar a pessoa para a lista geral de itens de roteiro.
- [x] **Criar roteiro a partir da revisão do lote:** se não existir roteiro, trocar “Incluir destacados” por “Criar novo roteiro”; criar o roteiro e incluir nele os itens destacados.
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
- [x] **Marca do Google no login:** exibir um símbolo do Google ao lado da ação de login.
- [x] **Banner de baralho vazio clicável:** tocar no estado “Nenhum roteiro ativo no baralho” abre a criação de roteiro.
- [x] **Fotos de perfil sociais:** devolver foto do Google/Facebook no login e usá-la no botão de perfil e no cabeçalho de Configurações. Exige sessão autenticada de um desses provedores.
- [x] **Remover controles de captura simulada:** retirar os atalhos de teste da tela de inclusão de item.
- [x] **Ajustes visuais recentes:** corrigir o logo Google cortado, a ação “Adicionar selecionados” em telas estreitas, o contraste do diálogo BYOK e o link para a página de chaves do provedor escolhido.
- [ ] **Revisar a abertura da câmera em “Novo item” (stand-by):** decidir se a área de pré-visualização deve abrir a câmera automaticamente ou continuar aguardando o toque no disparador. Não alterar antes de alinhar com o usuário.
- [ ] **Padronizar espaçamentos em Configurações:** revisar e unificar a escala vertical entre títulos, textos e cartões.
- [ ] **Idioma automático do sistema:** localizar toda a interface para espanhol e inglês; incluir francês e alemão se a cobertura for simples.
- [ ] **Aceite de termos de uso:** obter o texto aprovado, registrar versão/data e aceite vinculado à conta no banco.
- [ ] **Interação durante a animação do carrossel de roteiros:** a alteração recente não ficou a contento segundo o usuário. Retomar depois para avaliar alternativas de movimento e interação, sem considerar resolvido.
- **Pronto quando:** o retorno da captura respeita a tela de origem e o tamanho do lote; resultados individuais podem ser abertos pelo banner ou automaticamente quando apropriado; itens recém-chegados da IA são reconhecíveis sem poluir os cards; sugestões e biblioteca continuam fáceis de percorrer e buscar.

### 3.5 Identidade visual e nome do aplicativo
- [x] **Renomear o app para Simple Trip:** atualizar o nome exibido no launcher e nos metadados das plataformas, sem alterar identificadores técnicos do app ou da API.
- [x] **Substituir o ícone do app:** aplicar o ícone da paleta atual nos tamanhos do iOS, nos ícones legado/adaptativo do Android e nas variantes web/macOS.
- **Pronto quando:** o app instalado aparece como “Simple Trip” com o novo ícone em ambos os sistemas.

### 3.6 Aparência e acessibilidade
- [x] **Tema escuro e preferência de aparência:** permitir seguir o sistema ou escolher claro/escuro em Configurações; persistir a escolha no estado da conta.
- [x] **Quatro esquemas de cores:** preservar as paletas claras padrão e para daltonismo, acrescentar as duas variantes escuras e aplicar as cores de seleção, chips, menus e sugestões com contraste consistente.
- **Pronto quando:** a aparência acompanha o sistema por padrão ou respeita a escolha manual, e a opção para daltonismo funciona nos temas claro e escuro.

### 3.7 Documentos de viagem no aparelho
- [ ] **Guardar documentos localmente:** permitir importar e guardar PDFs e imagens, como entradas, tickets, passagens, reservas, apólices e cópias de documentos; consultar e remover os arquivos no aparelho, associados opcionalmente a um roteiro ou item.
- [x] **Visualização de PDF dentro e fora do app:** implementado leitor embutido nativo no iOS (`PDFKit` via `sta/document_picker` -> `previewPdf`) com botão de compartilhar/abrir externamente (`UIActivityViewController`) e fallback para o seletor externo.
- [ ] **Isolamento e privacidade:** manter os arquivos fora do snapshot sincronizado e da API; definir se entram ou não nos backups do sistema operacional e proteger os documentos no armazenamento local.
- [ ] **Nuvem em uma etapa futura:** projetar a evolução para cópia em nuvem como opção explícita, sem ativá-la na primeira versão.
- **Pronto quando:** os arquivos podem ser consultados offline no aparelho e não são enviados à STA.Api; eventual cópia em nuvem depende de escolha clara do usuário.

### 3.8 Roteiros com múltiplos destinos
- [x] **Cadastrar percurso com várias paradas:** aceitar destinos em sequência separados por vírgula nos campos de criação e edição; o percurso permanece armazenado no campo de destino existente.
- [x] **Encontrar itens compatíveis com todo o percurso:** a correspondência já compara a biblioteca global contra as partes separadas por vírgula, ponto e vírgula, barra ou pipe; Auto Arrange inclui prioridades globais e complementos compatíveis.
- **Pronto quando:** um roteiro como Milão → Liubliana → Zagreb → Bratislava → Viena → Milão permite encontrar e organizar itens salvos para cada localidade, sem limitar a busca ao destino único atual.

### 3.9 Imagem de reconhecimento nos itens
- [ ] **Imagem de reconhecimento (prioridade pré-lançamento):** exibir uma miniatura pequena nos cards e uma imagem maior ao abrir os detalhes, quando houver imagem associada ao item.
- [ ] **Origem e armazenamento:** decidir como criar a miniatura a partir da imagem enviada, manter a imagem maior para os detalhes e definir armazenamento local/sincronização, privacidade, limites de tamanho e comportamento sem imagem.
- **Pronto quando:** a imagem ajuda a reconhecer o lugar ou prato, aparece nos dois tamanhos, não é inventada para itens sem fonte e não prejudica o desempenho da lista.

### 3.10 Ações e seleção na lista de itens de roteiro
- [x] **Definir ações da tela:** na biblioteca, distinguir “Novo item salvo” de “Adicionar selecionados”; em seleção múltipla, a ação inclui itens no roteiro favorito.
- [x] **Seleção múltipla por toque longo:** toque simples abre; toque longo ativa seleção e toques seguintes alternam destaque nos cards.
- **Pronto quando:** a pessoa consegue abrir um item com um toque ou selecionar vários e adicioná-los ao roteiro favorito sem confundir essas ações.

### 3.11 Integração com Tabelog
- [ ] **Receber pelo menu Compartilhar do sistema:** permitir que a pessoa escolha o Simple Trip como destino ao compartilhar no Tabelog; receber e tratar o conteúdo enviado pelo sistema (link, texto e/ou imagem/captura), sem exigir que ela volte ao STA para copiar e colar manualmente.
- [ ] **Extrair e revisar dados:** usar a análise de imagem/texto já existente para preencher, quando identificáveis, nome, nota, preços de almoço/jantar, endereço e outros dados úteis; pedir revisão quando houver ambiguidade.
- [ ] **Preservar referência original:** guardar o link do restaurante no item e oferecer uma ação para abri-lo no Tabelog durante a viagem; permitir associar o resultado a um roteiro ou à biblioteca global.
- [ ] **Avaliar acesso automatizado antes de adotar:** não depender inicialmente de scraping; qualquer leitura automática de páginas deve ser avaliada quanto à viabilidade, estabilidade e regras do serviço, com fallback para link e print fornecidos pelo usuário.
- **Pronto quando:** a pessoa consegue enviar uma referência do Tabelog, revisar os dados extraídos e abrir a página original a partir do item salvo.

### 3.12 App de transporte preferido
- [x] **Escolher em Configurações:** salvar localmente preferência entre Uber, 99, Lyft, Cabify e Waze.
- [x] **Usar a preferência ao abrir um local:** oferecer somente o serviço selecionado e manter fallback para o mapa preferido.
- [ ] **99 — preencher destino automaticamente:** no iPhone, o deeplink não funciona e não recebe os dados de localização. *(Testado em 08/12/2026; revisar esquema/parâmetros suportados pela 99.)*
- [ ] **Lyft — preencher destino automaticamente:** recebe os dados, mas não aceita posições por latitude/longitude no formato atual; testar envio por endereço textual.
- [ ] **Cabify — preencher destino automaticamente:** no Brasil exibe "outside operating area" antes de mostrar a busca; validar comportamento em área atendida.
- [x] **Waze — preencher destino automaticamente:** validado no iPhone em 08/12/2026 (funcionou corretamente).
- **Pronto quando:** a preferência fica salva e só o serviço escolhido é apresentado como opção de transporte.

### 3.14 App de mapas preferido
- [x] **Escolher em Configurações:** permitir selecionar Apple Maps ou Google Maps e salvar a escolha localmente por perfil, como já ocorre com o app de transporte.
- [x] **Usar na ação de localização:** ao tocar no local, apresentar uma opção de mapa (o preferido) e uma opção de transporte (o preferido); gerar a busca/rota com o endereço ou coordenadas do item.
- **Pronto quando:** a pessoa escolhe separadamente mapa e transporte, e o seletor mostra apenas essas duas ações configuradas.

### 3.15 Auto Arrange após apagar roteiros
- [x] **Itens preservados precisam continuar disponíveis para organização automática:** `removerRoteiros` agora restaura/atualiza todos os itens dos roteiros removidos na biblioteca global com `roteiroId: ''`, e `_itemCompativelComDestino` inclui equivalências de destino (ex.: `japão <-> tokyo/kyoto/osaka`, `tóquio <-> tokyo`) e busca ampliada.
- **Relato:** os itens do roteiro continuam preservados no app após a exclusão, mas o botão Auto Arrange informa que não encontra itens para distribuir.
- **Pronto quando:** apagar roteiros não impede que itens preservados na biblioteca sejam localizados e organizados em outro roteiro compatível.

### 3.24 Exportação do relatório OCR/IA
- [x] **Alinhar extensão e formato do arquivo exportado:** alterado `DebugIaTelemetryService.exportarArquivo()` para gerar um array JSON válido (`JsonEncoder.withIndent('  ')`), com extensão `.json` (`sta_ocr_ia_<timestamp>.json`) e `mimeType: 'application/json'`. *(Concluído em 09/12/2026.)*
- **Pronto quando:** o relatório exportado abre/importa com clareza no Mac e sua extensão corresponde ao formato real do conteúdo.

### 3.13 Importar hospedagem por compartilhamento
- [ ] **Receber link ou arquivo de serviços de hospedagem:** permitir compartilhar com o Simple Trip links, comprovantes ou arquivos de Booking.com, Decolar, trivago, Hoteis.com e serviços pertinentes; tratar o conteúdo recebido e permitir revisar os dados reconhecidos.
- [ ] **Salvar como hospedagem no roteiro:** extrair quando disponíveis nome, endereço, datas, valores e demais dados úteis; nesta primeira versão, guardar os horários de check-in e check-out no campo Observações e preservar o link original quando fornecido.
- **Pronto quando:** a pessoa consegue compartilhar uma reserva, conferir os dados e salvar a hospedagem como item do roteiro, com check-in/check-out visíveis nas observações.

### 3.16 Assistência consular e contatos de emergência no exterior
- [x] **Base de contatos consulares brasileiros:** ampliada para ~44 representações globais com código ISO e listagem completa pesquisável (`AssistenciaConsularService`).
- [x] **Detecção automática pelo país do roteiro:** combina o destino do roteiro com geolocalização atual no iOS (`sta/location_country` + `NSLocationWhenInUseUsageDescription`), com botão para abrir a lista completa.
- [x] **Ação rápida e disponibilidade offline:** discagem direta, WhatsApp e base embutida offline no app.
- **Pronto quando:** ao abrir um roteiro internacional (ex.: Espanha), o usuário vê imediatamente o telefone e/ou WhatsApp do consulado ou canal de auxílio brasileiro correspondente ao país do roteiro, com acesso offline e discagem/WhatsApp em um toque.

### 3.17 Confiabilidade, erros e nomes técnicos
- [ ] **Cor própria para erros:** criar token dedicado (vermelho/terracota escuro) separado do coral (`activeAction`), para não misturar ação principal com falha.
- [ ] **Erro de sincronização acionável (Configurações):** exibir ícone, causa clara (rede vs. sessão expirada) e botão direto `Tentar novamente` (ou `Entrar novamente` em HTTP 401).
- [ ] **Limpar nomes técnicos de captura:** impedir que identificadores temporários (ex.: `Captura: image picker 3DF3E7A9...`) virem título de item/sugestão; usar fallback amigável (`Sem nome · DD/MM` ou `Analisando...`).

### 3.18 Limpeza visual e fluxo do roteiro (Tela 3)
- [ ] **Cabeçalho enxuto e sem truncamento:** título completo em linha própria com a estrela ao lado, metadados abaixo e ações secundárias sem espremer o título.
- [ ] **Remover total duplicado:** tirar `Total R$ 0,00` do cabeçalho e manter apenas o `Total exibido` no rodapé.
- [ ] **Remover redundância nos cards:** eliminar a duplicação `Grátis` + `Gratuito` no mesmo card, mantendo apenas um chip/indicador variando conforme o estado.
- [ ] **Filtro único de categoria via chip expansível:** manter só os dias como chips fixos e usar um chip `Categorias` que expande uma linha temporária de categorias e recolhe após escolher (sem menu suspenso).
- [ ] **Separar roteiro fechado de sugestões soltas:** ao abrir um roteiro, exibir apenas os itens do roteiro/dia (sem a faixa amarela de sugestões no topo). Manter `+ Adicionar ao roteiro` só para captura/criação e oferecer botão discreto `Dos salvos` para abrir a lista completa de itens salvos em modo seleção (incluindo direto no dia ativo, ou no roteiro com atalho `Organizar com IA` quando na aba `Todos`).

### 3.19 Lista de itens salvos e Configurações (Telas 2 e 4)
- [ ] **Cards guiados pelo tamanho de fonte do sistema:** substituir altura fixa rígida por altura flexível baseada na escala de texto do aparelho (`textScaler`), mantendo miniatura à esquerda, título em até 2 linhas e categoria discreta.
- [ ] **Pílula `Novo` animada:** ao abrir a lista, exibir o chip `Novo` por ~3–5 segundos e encolher suavemente para uma bolinha discreta até o item ser aberto.
- [ ] **Atalho `Selecionar` e vocabulário leve:** adicionar botão discreto `Selecionar` no topo (complementando toque longo + highlight + `✨`, sem checkboxes) e unificar verbos com tom leve (**Salvar** para o acervo, **Adicionar ao roteiro** para o roteiro).
- [x] **Ajustes de seleção, filtro e exportação na Tela 2 (`_ListaItensSalvos`):** botão reversível **Selecionar todos** ↔ **Desselecionar todos** (restaura seleção anterior em caso de toque acidental), botão **Filtro** com menu arredondado (`20px`), botão **Exportar** sem `JSON` e botões da barra no padrão visual do app.
- [ ] **Reordenar e simplificar Configurações:** colocar o comportamento diário no topo e mover a chave pessoal de IA para uma seção `Avançado` recolhida; trocar os cards grandes da escolha binária (câmera/manual) por controle segmentado; usar rótulos simples (`Análise com IA`, `Qualidade da foto`).

### 3.20 Home e ordenação do baralho
- [ ] **Título dinâmico na Home:** exibir `Olá, <Primeiro Nome>` logo após o login ou retorno após longo intervalo, transitando para `Seus roteiros` (e `Itens salvos` na visão alternada).
- [ ] **Botão "virar a carta" com badge e coachmark:** substituir o ícone atual pelo ícone de carta inclinada com setas diagonais, mover o badge numérico para ele (removendo do perfil) e exibir o destaque `Vire a carta` apenas na primeira abertura; manter os 2 botões inferiores no formato atual (`borderRadius: 20`).
- [ ] **Ordenação alfabética no baralho:** ordenar os roteiros alfabeticamente mantendo o favorito no topo, alterando apenas a lógica de ordenação sem mexer na animação/movimento dos cards em `_DeckRoteiros`.

### 3.22 Telemetria temporária de OCR e IA (remover antes da produção)
- [ ] **Remover `DebugIaTelemetryService` antes da publicação em produção:** excluir `frontend/lib/services/debug_ia_telemetry_service.dart` e suas chamadas em `captura_ia_service.dart`, `cardapio_ia_service.dart` e `configuracoes_screen.dart` (`Avançado`) antes do build final de loja.

### 3.21 Pipeline híbrido de IA e rotas no mapa
- [x] **Enriquecimento de endereço pós-IA com Apple MapKit no iOS:** quando a análise da IA (BYOK ou Stage) retornar endereço vazio ou genérico (sem rua/número), consultar localmente o `MKLocalSearch` via canal `sta/geocoder` (`searchPlace`) no iPhone para preencher endereço completo e bairro/região sem custo de API. *(Implementado em 09/12/2026; pendente validação em novo build no aparelho.)*
- [ ] **Ponto de atenção — Alternativa ao MapKit para Android:** definir e implementar antes da versão Android uma rota equivalente em free tier ou nativa para enriquecimento de endereços/POIs (ex.: Google Places API Text Search Pro até 5.000/mês grátis, Geoapify até 3.000 créditos/dia sem cartão, ou alternativa nativa equivalente).
- [ ] **OCR local + resize + 1 auto-retry silencioso:** rodar OCR no aparelho (Vision no iOS / ML Kit no Android) na imagem original, reduzir para `~768px` no lado maior (`1024–1280px` para cardápios densos), enviar imagem + texto OCR, validar campos críticos e executar no máximo 1 retry automático (modelo fallback no servidor ou resolução/modelo superior no BYOK) antes de sinalizar ao usuário, com progresso visível (`X de Y`).
- [ ] **Usar OCR como evidência complementar da análise visual (Stage e BYOK):** a IA deve conferir cada informação reconhecida pelo OCR com a imagem; usar o OCR para complementar nomes, preços, endereços e detalhes legíveis sem inventar dados; ignorar interface do aplicativo, comentários de terceiros e texto sem relação com o local/experiência. O campo Observações pode receber contexto relevante da publicação sobre o próprio local/experiência, mas nunca ruído de interface ou comentários. Pedir revisão quando imagem e OCR divergirem ou não houver confiança suficiente. A API Stage também precisa encaminhar o OCR ao analisador, como já ocorre no fluxo direto BYOK.
- **Pronto quando:** dados extraídos são sustentados pela imagem e/ou texto legível relevante; divergências geram revisão; conteúdo irrelevante não contamina nome, endereço, descrição ou Observações.
- [ ] **Otimização geográfica no Auto Arrange:** ordenar as paradas de cada dia por proximidade usando as coordenadas já salvas nos itens.
- [ ] **Exportar dia para o Google Maps:** gerar link único de rota com todas as paradas do dia em sequência (`waypoints`).

### 3.23 Nova rodada de bugs e ajustes UX/UI (08/12/2026)
- [x] **1. Banner duplicado na fila de análise e padronização de posição:** removido `_BannerFilaAnalise` do topo em `main.dart`, unificando para **um único banner** sempre na mesma posição padronizada do rodapé (`mostrarBannerRodapeApp`).
- [x] **2. Nomes de itens extraídos sem espaço entre palavras:** prompts de extração (`captura_ia_service.dart`, `OpenAiCompatibleExtratorDeItem.cs` e `GeminiExtratorDeItem.cs`) atualizados para nunca usar `@handle` bruto como nome e sempre segmentar palavras com espaços.
- [x] **3. Ícone de alternar entre roteiros e itens salvos (`_AlternarVisaoInicial` em `main.dart`):** substituído o pintor antigo por ícones nativos (`Icons.style_outlined` / `Icons.view_list_rounded`) com `AnimatedSwitcher`.
- [x] **4. Seleção na Tela 2 (`_ListaItensSalvos` em `main.dart`):** corrigida a lógica ao trocar de categoria para não restaurar seleção antiga em vez de zerar; alterna entre **`Selecionar: todos`** / **`Selecionar: nenhum`** com memória reversível caso toque em `Selecionar: nenhum` por engano.
- [x] **5. Highlight vazando nos cantos do menu suspenso (`PopupMenuButton` em `main.dart`):** `clipBehavior: Clip.antiAlias` aplicado para respeitar o `borderRadius: 20`.
- [x] **6. Backup da tela de Configurações (`configuracoes_screen.dart`):** salva cópia reversível em `frontend/lib/screens/configuracoes_screen.dart.bak` antes das alterações de prova de conceito.
- [x] **7. Prova de conceito — Configurações em chips:** todas as escolhas de configuração (incluindo Qualidade da foto e Envio de dados & rede) convertidas para `_ConfiguracaoChip` com texto introdutório sucinto e apenas o nome da alternativa dentro de cada chip.
- [x] **7.1 Logotipos nos chips de Transporte e Mapas:** adicionados badges visuais (`_logoAppTransporte` e `_logoAppMapa`) para Uber, 99, Lyft, Cabify, Waze, Apple Maps e Google Maps.
- [x] **7.2 Remover gap abaixo do rodapé em `RoteiroDetalheScreen`:** incorporado `MediaQuery.paddingOf(context).bottom` dentro dos containers do `bottomNavigationBar`, eliminando a faixa abaixo do rodapé.
- [x] **8. Coerência de cards vazios e botões inferiores na Home (`HomeRoteirosScreen` em `main.dart`):**
  - **Cards de estado vazio (`_CardEstadoVazioHome`):** card inteiro clicável sem botão interno, com foco em salvar lugares em *Itens salvos* e criar roteiro em *Seus roteiros*.
  - **Botões inferiores em *Seus roteiros*:** esquerda **`+ roteiro`**; direita **`Incluir item`**.
  - **Botões inferiores em *Itens salvos*:** direita com destaque laranja **`Incluir item`**; esquerda **`Adicionar ao roteiro`**, realmente inativo (`_PulseScale` sem hover/tap) quando desabilitado.
- [x] **9. Ampliar imagem ao tocar na tela de edição (`EditorRegrasItemSheet` / `ItemDetalheSheet`):** `mostrarImagemAmpliada` atualizada com animação de expansão (`ScaleTransition` + `FadeTransition`) e zoom por gesto.
- [ ] **10. Remover checkmarks dos chips (`ChoiceChip` em `configuracoes_screen.dart` e demais telas):** definir `showCheckmark: false` (e checar outros `ChoiceChip`/`FilterChip`) para destacar escolhas apenas com **highlight** (cor de fundo/borda), sem desenhar `✓` cobrindo o ícone ou logotipo do app.
- [ ] **11. Reposicionar notificações sobre o rodapé fixo:** exibir banners/toasts na camada do rodapé, cobrindo a barra de ações inferior em vez de flutuarem acima dela e ocuparem essa faixa de conteúdo; manter posição e transição consistentes entre telas.

---

## 4. Ordem sugerida

0. **Prioridade imediata — Bug na troca de cards do baralho (`3.1`, item 10):** investigar e corrigir a troca instantânea de card durante o gesto em `_DeckRoteiros` sem alterar a física/movimento aprovado dos cards.
1. **Fase 1 — Confiabilidade, erros e dados (`3.17`):** cor própria para erro, banner de sincronização acionável (`Tentar novamente` / `Entrar novamente`) e limpeza de nomes técnicos de captura.
2. **Fase 2 — Limpeza e consistência das telas atuais (`3.18` e `3.19`):** cabeçalho e filtros da Tela 3, remoção de `Total` e `Grátis`/`Gratuito` duplicados, separação Roteiro vs. `Dos salvos`, cards flexíveis + pílula `Novo` animada + `Selecionar` na Tela 2, vocabulário unificado e reordenação/simplificação das Configurações.
3. **Fase 3 — Home e identidade do baralho (`3.20`):** título dinâmico, botão "virar a carta" com badge e coachmark, e ordenação alfabética com favorito no topo (sem alterar o movimento de `_DeckRoteiros`).
4. **Fase 4 — Inteligência, rotas e pendências do backlog (`3.21`, `3.16`, `3.12`, `3.4`, `3.7`):** OCR local + resize `768px` + 1 auto-retry, otimização geográfica no Auto Arrange, exportação do dia para Google Maps, assistência consular (`3.16`), deep-links de transporte (`3.12`) e localização de idiomas (`3.4`).

## 5. Migração para stage remoto

- [x] Diagnosticar a provável falha de login no iPhone: build nativa sem `STA_API_BASE_URL` tentava usar `localhost`, que aponta para o próprio iPhone.
- [x] Preparar imagens Docker multi-stage para `STA.Api` e `STA.AiService`, mantendo segredos fora do repositório.
- [x] Preparar Blueprint de stage com serviços de container separados; nenhuma infraestrutura ou banco de produção é criado.
- [x] Tornar explícita a falta de URL em builds móveis e aumentar o timeout de login para a retomada de serviço gratuito suspenso.
- [x] Criar o projeto Neon exclusivo de stage, inserir a connection string no serviço API e aplicar as migrations.
- [x] Criar os serviços a partir do Blueprint e configurar os segredos de análise do stage.
- [x] Recompilar e instalar no iPhone usando a URL HTTPS real da API stage; o endpoint `/health` confirmou o serviço.
- [x] Confirmar login social Google/Facebook no iPhone.
- [ ] Validar no build recente se alternar Google ↔ Facebook atualiza a foto de perfil para a conta ativa.
- [ ] Criar uma conta com e-mail real e confirmar cadastro/login por senha e persistência no banco Stage.
- [ ] Migrar arquivos temporários de análise para armazenamento durável antes de considerar captura em lote confiável em containers com disco efêmero.
- **Fora de escopo por enquanto:** produção, banco de produção e importação de dados locais.
