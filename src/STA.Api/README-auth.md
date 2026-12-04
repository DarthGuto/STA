# Autenticação: recuperação de senha

A recuperação por e-mail usa a API HTTP do Resend (compatível com Render Free), por meio das seguintes variáveis de ambiente:

- `Email__From`: remetente. Para teste inicial, use `onboarding@resend.dev`; para enviar a outros destinatários, verifique um domínio no Resend e use um endereço dele.
- `Email__Resend__ApiKey`: chave secreta da API do Resend. Cadastre-a apenas como secret no Render, nunca no repositório.
- `Email__ResetCodePepper`: segredo aleatório com pelo menos 32 caracteres usado para proteger o hash do código.

Sem chave Resend configurada, a API responde de forma genérica e não envia o código. O plano gratuito do Resend inclui até 3.000 e-mails por mês (100 por dia) e não requer dados de cobrança; o endereço de teste só permite entrega de teste até que um domínio seja verificado. Não registre o código em logs nem use credenciais de e-mail no repositório. Antes de testar, aplique as migrations pendentes no banco de stage.

O código tem seis dígitos, expira em 20 minutos, é armazenado como HMAC e é invalidado após cinco tentativas incorretas ou após uso bem-sucedido. Sem `Email__Resend__ApiKey` ou `Email__ResetCodePepper`, a API não gera nem envia um código.

## Login Google e Facebook

- `Google__ClientId`: ID do cliente OAuth do tipo Web usado como `serverClientId` no app nativo; o endpoint rejeita tokens cuja audiência não corresponda a esse valor.
- `Facebook__AppId` e `Facebook__AppSecret`: credenciais da Meta App. O App Secret fica somente no Render; o app envia o token de acesso recebido no SDK do Facebook.
- No build Flutter, passe `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`, `--dart-define=GOOGLE_IOS_CLIENT_ID=...` (iOS) e `--dart-define=FACEBOOK_APP_ID=...`. No iOS, copie `frontend/ios/Flutter/OAuthProviders.xcconfig.example` para `OAuthProviders.xcconfig` e preencha o App ID, Client Token e `REVERSED_CLIENT_ID` do cliente Google. No Android, acrescente `facebook.appId` e `facebook.clientToken` ao `frontend/android/local.properties` (já ignorado pelo Git). No Google Cloud, registre o bundle ID do iOS e, para Android, o package name e SHA-1 de assinatura.
- Os IDs OAuth e o App ID não são segredos; o Facebook App Secret fica só no Render. Os arquivos locais de configuração não entram no Git. O login exige uma Meta App configurada.
