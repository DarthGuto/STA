# Stage remoto do Simple Trip

O stage é um ambiente de teste isolado. A produção não é criada por este Blueprint.

## Componentes

- `sta-api-stage`: API principal em container.
- `sta-ai-stage`: serviço privado por token para análise de imagem, também em container.
- PostgreSQL no Neon: usar um projeto/branch exclusivo `stage`; nunca apontar para o banco de produção.
- `render.yaml`: define apenas os dois serviços de stage. O banco e os segredos não são versionados.

## Limitação atual para capturas

A API grava imagens de análises pendentes no sistema de arquivos local do container (`uploads-analise`). A instância gratuita pode suspender ou reiniciar e seu disco não é persistente; por isso, um job que ainda dependa do arquivo temporário pode falhar após uma reinicialização. Login, estado e itens persistidos no Neon podem ser avaliados no stage, mas o processamento em lote não deve ser considerado confiável até migrarmos esses arquivos para armazenamento de objetos persistente ou adotarmos containers com disco persistente.

## Preparação no painel

1. No Neon, crie um projeto ou branch dedicado ao stage e copie a connection string PostgreSQL com SSL.
2. No Render, crie o Blueprint a partir deste repositório usando `render.yaml`.
3. Informe os segredos solicitados: `ConnectionStrings__Default` no serviço API, `EXTRATOR_API_KEY` no serviço de IA e `EXTRATOR_MODELS` com os modelos habilitados para a sua chave.
4. Aguarde os dois serviços ficarem saudáveis. A API publica `/health`; o serviço de IA também publica `/health`.
5. Aplique as migrations no banco Neon stage, a partir do Mac:

   ```sh
   export ConnectionStrings__Default='CONNECTION_STRING_DO_NEON_STAGE'
   dotnet ef database update \
     --project src/STA.Infrastructure/STA.Infrastructure.csproj \
     --startup-project src/STA.Api/STA.Api.csproj
   unset ConnectionStrings__Default
   ```

   Um banco novo não contém automaticamente os usuários nem os dados do PostgreSQL local. Para continuar usando a conta atual, o banco local de desenvolvimento também precisará ser exportado e importado para este branch stage; até essa cópia, será necessário criar uma conta de teste no stage.

6. Mantenha, localmente e fora do Git, `frontend/google-oauth-stage.json` com `STA_API_BASE_URL`, `FACEBOOK_APP_ID`, `GOOGLE_SERVER_CLIENT_ID` e `GOOGLE_IOS_CLIENT_ID`. Para iOS, mantenha também `frontend/ios/Flutter/OAuthProviders.xcconfig` preenchido a partir do arquivo `.example`, incluindo o Client Token do Facebook e o reversed client ID do Google. Compile com o arquivo de defines para não gerar um app em que os logins sociais apareçam desconfigurados:

   ```sh
   cd frontend
   flutter build ios --release --dart-define-from-file=google-oauth-stage.json
   ```

   Para Android, use o mesmo `--dart-define-from-file` no build Android e configure os dados nativos do Facebook em `android/local.properties`.

O iOS/Android agora falha com uma mensagem clara quando a URL não foi incluída na build, em vez de tentar conectar ao `localhost` do próprio aparelho.

## Segredos e isolamento

- Nunca coloque connection strings ou chaves em `render.yaml`, no Git ou no binário Flutter.
- O Blueprint gera `Jwt__ChaveSecreta`, `Email__ResetCodePepper` e `STA_AI_SERVICE_TOKEN`; o mesmo token é compartilhado entre API e serviço de IA por um grupo de ambiente.
- Use chave de IA de desenvolvimento no `sta-ai-stage`; a imagem/segredo não é incluído no app.
- A criação de produção, a importação de dados e qualquer troca de DNS ficam fora deste primeiro deploy.

## Antes de produção

- Rotacionar a senha do usuário PostgreSQL Neon usado pelo stage e atualizar a connection string local e do Render. A URL de stage apareceu nos logs durante a configuração; não reutilizar essa credencial em produção.
- Criar credenciais e banco separados para produção. Nunca copiar os segredos de stage para o ambiente de produção.

## Observação sobre o plano gratuito

O Render suspende serviços web gratuitos após 15 minutos sem tráfego e informa que o retorno pode levar cerca de um minuto. O timeout do login foi ampliado para 90 segundos para tolerar a primeira chamada após suspensão. Esse plano serve para stage e tem latência de retomada; não deve ser usado para produção. O Neon permanece como banco gerenciado separado.
