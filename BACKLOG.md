# Backlog — STA (Corte Vertical & Evolução Futura)

Este documento registra as decisões de arquitetura e os itens de backlog levantados durante a validação do corte vertical de extração de itens de viagem a partir de prints de tela (.NET 10, `STA.Application` e `STA.Infrastructure`).

---

## 1. Moeda Original no Item + Visão Consolidada em Moeda de Referência (Default: `USD`)

### Contexto e Problema
- Valores extraídos de prints (ex.: `800 JPY`, `US$ 25`, `R$ 120`) perdem sentido se aparecerem como números "órfãos" sem referência de moeda.
- Por outro lado, converter tudo na extração inicial ou poluir a interface com botões/caixas extras de conversão gera ruído visual e acopla a leitura rápida do print a cotações/regras de orçamento prematuras.

### Decisão & Diretriz
- **No item individual:** manter sempre o par `(Valor, Moeda)` na moeda original listada no print. Quando não houver moeda explícita junto ao valor, ambos devem permanecer nulos (`null`), evitando números soltos ambíguos.
- **Na interface do dia a dia:** exibir a moeda original de forma limpa e direta, sem distrações ou controles de conversão poluindo o card/item.
- **No futuro (camada de orçamento/totais):** introduzir conversão consolidada para uma **moeda de referência configurável pelo usuário**, com padrão em **`USD`**, aplicável em visões agregadas/orçamento de roteiro sem alterar a fidelidade do item original.

### Critérios de Aceitação Futuros
- Item extraído preserva `ValorEstimado` e `Moeda` originais (ou ambos `null`).
- Usuário pode configurar sua moeda de referência (padrão `USD`) nas preferências.
- Cálculo de totais/orçamento consolida valores na moeda de referência mantendo o registro original intacto.

---

## 2. Flexibilidade de Extração via `IExtratorDeItem` (BYOK, Provedor/Modelo Configurável e Extrator Local)

### Contexto e Problema
- Durante os testes do corte vertical com Free Tier, o limite diário (`PerDay` de 20 requisições/dia no modelo testado) e limites por minuto (`429`) / picos (`503`) evidenciaram o risco de centralizar todo o tráfego futuro em uma única chave ou em um único provedor/modelo.
- Ao mesmo tempo, implementar vários provedores e inferência local em hardware do usuário antes de consolidar o fluxo principal adicionaria complexidade precoce.

### Decisão & Diretriz
- **Contrato único na aplicação:** manter `IExtratorDeItem` (`STA.Application`) como fronteira estável entre o caso de uso/orquestração e os mecanismos de extração.
- **Configuração desacoplada de credenciais e provedor:** preparar a resolução de configuração de extração para suportar no futuro:
  1. **BYOK (*Bring Your Own Key*) ou chave padrão do ambiente:** permitir que o usuário informe sua própria chave de API (usando a própria cota/faturamento) ou utilize chave padrão configurada no ambiente, tratando chaves sensíveis com segurança (nunca expor em logs ou erros).
  2. **Provedor e modelo configuráveis:** selecionar qual provedor/modelo executará a extração (ex.: provedores na nuvem compatíveis ou modelos específicos) sem alterar os contratos da aplicação.
  3. **Extrator local (`ExtratorLocal`) como opção futura:** manter a porta aberta para uma implementação local rodando no hardware do usuário implementando a mesma `IExtratorDeItem`, avaliando viabilidade real de memória, latência e aderência a JSON estruturado em cada plataforma antes de priorizar.

### Critérios de Aceitação Futuros
- Camada de aplicação continua dependendo apenas de `IExtratorDeItem` e abstrações de configuração/resolução.
- É possível configurar chave própria do usuário (BYOK) vs. chave padrão sem vazar segredos em logs.
- Novos provedores ou um extrator local podem ser plugados implementando `IExtratorDeItem` sem quebrar casos de uso existentes.

---

## 3. Notas Operacionais do Corte Vertical (Referência Rápida)
- **Resiliência HTTP:** tratar `429` e `503` com backoff, mas **falhar rápido** quando o erro `429` indicar cota diária (`PerDay`), evitando esperas longas improdutivas.
- **Produtividade no Runner:** manter suporte a filtros (`--skip`, `--only`) para retomar execuções parciais ou isolar prints específicos sem desperdiçar cota.
