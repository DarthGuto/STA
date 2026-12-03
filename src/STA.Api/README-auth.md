# Autenticação: recuperação de senha

A recuperação por e-mail usa os seguintes valores de configuração (`Email__...` em variáveis de ambiente):

- `Email__From`: endereço remetente verificado.
- `Email__Smtp__Host`: host SMTP.
- `Email__Smtp__Port`: porta (587 por padrão).
- `Email__Smtp__EnableSsl`: TLS (true por padrão).
- `Email__Smtp__User` e `Email__Smtp__Password`: credenciais, quando exigidas pelo provedor.
- `Email__ResetCodePepper`: segredo aleatório com pelo menos 32 caracteres usado para proteger o hash do código.

Sem SMTP configurado, a API responde de forma genérica e não envia o código. Não registre o código em logs nem use credenciais de e-mail no repositório. Antes de testar, aplique a migração `20261203170000_AdicionarCodigoRedefinicaoSenha` no banco de desenvolvimento.

O código tem seis dígitos, expira em 20 minutos, é armazenado como HMAC e é invalidado após cinco tentativas incorretas ou após uso bem-sucedido. Sem SMTP ou `Email__ResetCodePepper`, a API não gera nem envia um código.
