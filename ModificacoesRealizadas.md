Aqui está o resumo do que foi conferido e ajustado no back-end .NET até agora:

⚬ src/STA.Api/Endpoints/RoteirosEndpoints.cs
  ⚬ Passou a utilizar DetectorDuplicataRoteiro.BuscarPossivelDuplicataAsync na criação manual de itens (POST /api/roteiros/{roteiroId}/itens) para manter a mesma regra de normalização e detecção de duplicatas do restante do sistema.
  ⚬ Na clonagem de roteiros (POST /api/roteiros/{id}/duplicar), adicionou a cópia de Confirmado, TipoAgendamento, DataFixa, ValidoDe e ValidoAte para manter a fidelidade dos itens duplicados.
⚬ src/STA.Api/Program.cs
  ⚬ Atualizou o registro de OrquestradorExtratorDeItem para carregar a lista completa de modelos configurados (EXTRATOR_MODELS / EXTRATOR_MODEL ou fallback do provedor) e instanciar o extrator correspondente a cada modelo solicitado, em vez de tratar toda a string como um único modelo.
⚬ src/STA.Infrastructure/Extracao/WorkerExtracaoPrints.cs
  ⚬ Adicionou a verificação de job.ImagemRemovidaPeloUsuario antes de ler o arquivo no disco e ao definir CaminhoImagemOriginal e PossuiImagemOriginal nos itens gerados.
⚬ src/STA.Api/Endpoints/ExtracaoEndpoints.cs
  ⚬ Bloqueou o reprocessamento (POST /api/extracao/jobs/{jobId}/reprocessar) quando job.ImagemRemovidaPeloUsuario estiver marcado como true.
⚬ src/STA.Api/Endpoints/SelfArrangeEndpoints.cs
  ⚬ Ao calcular totalDias automaticamente (quando TotalDias não é informado), passou a considerar também o maior dia relativo calculado a partir de DataFixa e ValidoAte em relação a dataBase.

