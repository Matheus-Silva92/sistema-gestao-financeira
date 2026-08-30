# Unic Serviços — App Flutter (TrocaContas + Troca Cheque Fácil)

App Flutter que consome os **backends Node/Express já existentes em
produção**. Nenhum backend foi recriado.

## ⚠️ Correção importante em relação à entrega anterior

Uma análise mais cuidadosa do ZIP mostrou que a arquitetura real do
sistema é diferente do que eu tinha assumido inicialmente. Corrigido agora:

1. **Existe um único login para o sistema inteiro**, feito sempre pelo
   backend do Sistema Financeiro (`fluxo.unicservicos.online`). É essa a
   tela inicial do app agora (`lib/app/login_screen.dart`).
   O módulo Troca Cheque Fácil **não tem login próprio** — no site ele só
   recebe o token JWT já emitido, via `?token=` na URL
   (confirmado em `public/index.html` desse módulo). O app reproduz isso
   com um único `AppAuthProvider`/token compartilhado pelos dois módulos.
2. **Login e cadastro com Google** adicionados (`/auth/google`), com o
   mesmo Client ID usado no site (extraído de `frontend/auth.js`).
3. **Fluxo de navegação corrigido**: Login (ou Cadastro) → Seleção de
   módulo → Dashboard do módulo escolhido — exatamente como no site
   (`login.html` → `selecionar-modulo.html` → `index.html`/`dashboard.html`).
4. **Bug que causava erro ao cadastrar**: eu tinha colocado uma URL
   *placeholder* (`SEU-DOMINIO-FINANCEIRO`) em vez da URL real do backend.
   As URLs corretas, extraídas literalmente do código-fonte, agora estão
   em `lib/core/app_config.dart`:
   - Sistema Financeiro (dono do login): `https://fluxo.unicservicos.online/api`
   - Troca Cheque Fácil: `https://unicservicos.online/tcf-api/api`

## Como abrir e rodar

O ZIP já vem com o projeto Android completo (`android/`), pronto para
`flutter pub get` e `flutter build apk`.

```bash
flutter pub get
flutter build apk --release
```

O APK fica em `build/app/outputs/flutter-apk/app-release.apk`.

## Configuração obrigatória para o login com Google funcionar

O login/cadastro com Google usa o pacote `google_sign_in`, configurado com
o mesmo Client ID **web** que o backend já usa para validar o token
(`GOOGLE_CLIENT_ID` em `backend/.env` do Sistema Financeiro). Isso é
necessário porque o backend valida o `idToken` verificando esse mesmo
"audience" — sem isso o login com Google do app será sempre rejeitado
pelo backend.

No Google Cloud Console, no MESMO projeto OAuth que já tem esse Client ID
web, você precisa cadastrar também um **Client ID Android**:
- Nome do pacote: `online.unicservicos.unic_servicos_app`
- SHA-1 de assinatura do seu certificado de build (debug e/ou release)

Sem isso, o Google recusa o login no Android mesmo com o código correto.

## O que já está implementado (funcional, ponta a ponta)

**Login / cadastro (únicos do sistema, `lib/app/`)**
- Login por email/senha (`POST /auth/login`)
- Login/cadastro com Google (`POST /auth/google`, modos `login`/`cadastro`)
- Cadastro por email/senha (`POST /auth/registrar`)
- Esqueci minha senha (`POST /auth/esqueci-senha`)
- Seleção de módulo (`TrocaConta` / `TrocaCheque`) após o login

**Módulo TrocaConta — Sistema Financeiro** (`lib/modules/financeiro`)
- Dashboard com todos os KPIs de `dashboardController.resumo`
- Clientes: listar/criar/editar/remover
- Operações (empréstimo / venda parcelada): listar/criar
- Parcelas: listar/filtrar/pagar
- Perfil + planos disponíveis

**Módulo Troca Cheque Fácil** (`lib/modules/cheque`)
- Dashboard (resumo + alertas de vencimento)
- Clientes: listar/criar/editar/remover
- Cheques: listar/criar/simular valor líquido/mudar status
- Relatórios por cliente e por banco
- Backup: exportar/restaurar JSON

Autenticação: um único token JWT (emitido pelo Sistema Financeiro) é salvo
com `flutter_secure_storage` e enviado em `Authorization: Bearer <token>`
para os DOIS backends — reproduzindo exatamente o mecanismo de SSO do site.

## O que ainda falta para paridade 100% com o site

Seguindo o mesmo padrão de arquitetura já criado (o método já existe no
`*_api.dart` correspondente; falta só a tela Flutter que o chama):

- Redefinir senha (`redefinir-senha.html`) — a rota `redefinirSenha` já
  existe em `financeiro_api.dart`
- Sidebar "Agenda" do módulo financeiro
- Calendário visual de vencimentos dentro do formulário de operação (o
  app já mostra a prévia de valor total/por parcela, mas não desenha o
  mini-calendário do site — funcionalmente equivalente, visualmente mais
  simples)
- Anotações por cliente (`anotacaoRoutes.js`)
- Relatórios de lucro/inadimplência/exportação JSON do módulo financeiro
- Histórico de pagamentos de plano / tela de compra de plano
- Tela de detalhe do cheque com histórico, relatório por período
- Gráfico "Recebimentos e lucro (últimos 6 meses)" do dashboard do Troca
  Cheque Fácil (o gráfico de pizza por status já foi adicionado)

## Já corrigido nesta versão (era o que você reportou)

- ✅ "Nova Operação" travando no carregamento sem salvar — bug real
  encontrado e corrigido (ver seção abaixo)
- ✅ Modal de Nova Operação com todos os campos do site (Tipo com "Troca
  de Cheque", Tipo de Juros, Multa, prévia de valor total/parcela)
- ✅ Tela de detalhes da operação (visualizar/editar/reagendar/excluir)
- ✅ Dashboard do TrocaConta com os 9 KPIs + 5 tabelas do site
- ✅ Dashboard do Troca Cheque Fácil com os 4 cards + gráfico de status
- ✅ Diagnóstico real de erro no login com Google (ver seção abaixo)

## Segurança

`backend/.env` e `config/db.js` dos dois módulos contêm credenciais reais
(senha do banco, `JWT_SECRET`, `GOOGLE_CLIENT_ID`/secret). Apenas o
`GOOGLE_CLIENT_ID` foi reaproveitado no app (ele é público por natureza —
é enviado ao navegador em todo carregamento das páginas de login/cadastro
do site). Nenhuma senha de banco ou segredo de assinatura de token foi
copiado para o app.

## Bug corrigido: "Nova Operação" ficava carregando para sempre

Eu estava montando os dados do formulário (com `double.parse`, que lança
exceção se o texto digitado não for um número válido) **fora** do bloco
`try/catch`. Quando isso acontecia, o erro nunca era capturado e o
`finally` que desliga o spinner também nunca rodava — a tela ficava
"carregando" para sempre, sem salvar e sem mostrar erro nenhum.

Corrigido em todos os formulários do app (operações e cheques): agora a
montagem dos dados acontece **dentro** do `try`, então qualquer erro
sempre aparece na tela em vez de travar o carregamento.

## Login com Google: por que dava erro e como resolver

O site usa a biblioteca **Google Identity Services** — o widget JS que
aparece embutido em `login.html` — que só existe dentro de um navegador.
Não dá para reaproveitar esse widget num app nativo; o equivalente
correto em Flutter é o pacote `google_sign_in`, que é o que o app já usa.
O código está correto e envia exatamente o mesmo payload que o site
(`{ credential, modo }`) para a mesma rota (`POST /auth/google`), que o
backend já sabe validar — conferi isso linha a linha em
`authController.js`.

**O motivo quase certo do erro** é que falta uma configuração no Google
Cloud Console, e isso é infraestrutura, não código. O app agora mostra o
**código de erro real** do Google (antes mostrava uma mensagem genérica
"Não foi possível entrar com Google"). Se aparecer algo como
`sign_in_failed`, siga estes passos:

1. **Descubra o SHA-1 de assinatura do seu APK.** Se você compila com
   `flutter build apk` sem configurar uma chave de assinatura própria, o
   Flutter usa a chave de debug automaticamente. Rode, dentro da pasta
   `android/`:
   ```bash
   cd android
   ./gradlew signingReport
   ```
   Procure a seção `Variant: debug` (ou `release`, se você já tiver uma
   chave própria configurada) e copie o valor de `SHA1`.

2. Acesse o [Google Cloud Console → Credenciais](https://console.cloud.google.com/apis/credentials)
   e entre no MESMO projeto onde já existe o Client ID web usado pelo
   backend (o valor que começa com
   `978312502398-llllo7jqk2efpe65hl0uucf4m1cq3qgu`, que está em
   `backend/.env` do Sistema Financeiro como `GOOGLE_CLIENT_ID`).

3. Clique em **"Criar credenciais" → "ID do cliente OAuth"**, escolha o
   tipo **Android** e preencha:
   - Nome do pacote: `online.unicservicos.unic_servicos_app`
   - Impressão digital do certificado SHA-1: o valor copiado no passo 1

4. Salve. Não precisa mudar nada no código do app — o Google identifica
   o app automaticamente pela combinação pacote + SHA-1 assim que esse
   cadastro existir no console. Espere alguns minutos para propagar e
   teste de novo.

Se depois disso aparecer um erro diferente (ex: `network_error`, ou algo
vindo do backend tipo "Não foi possível validar o login com Google"), me
mande o texto exato — agora a mensagem é específica o bastante para eu
diagnosticar sem chutar.

