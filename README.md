# Sistema de Gestão Financeira — Unic Serviços

Sistema composto por dois módulos web independentes (com backends e bancos
de dados próprios) e um aplicativo mobile Flutter que consome os dois.

```
Sistema de Gestão Financeira
│
├── Troca Contas       — controle de empréstimos, vendas parceladas e clientes
│   ├── Web (frontend)
│   ├── API (backend)
│   └── MySQL próprio
│
├── Troca Cheque       — compra/desconto de cheques pré-datados
│   ├── Web (frontend)
│   ├── API (backend)
│   └── MySQL próprio
│
└── Mobile (Flutter)
    ├── Troca Contas
    └── Troca Cheque
```

Os dois módulos web são sistemas **independentes**, cada um com seu próprio
backend Node/Express e seu próprio banco MySQL. O aplicativo mobile é o
único componente que fala com as duas APIs ao mesmo tempo.

## Arquitetura e autenticação

- O login do sistema é feito **sempre pelo backend do Troca Contas**
  (cadastro, login local, login com Google e recuperação de senha).
- O backend do Troca Contas emite um token **JWT**, usado para autenticar
  todas as chamadas às suas próprias rotas.
- O módulo Troca Cheque tem seu próprio backend e seu próprio banco, com
  autenticação JWT independente (login/cadastro próprios).
- O aplicativo Flutter reproduz esse fluxo: login único → seleção de
  módulo → dashboard do módulo escolhido.

Nenhuma lógica de autenticação foi alterada nesta reorganização — apenas o
código foi limpo e reorganizado.

## Tecnologias

| Camada              | Tecnologia                                  |
|----------------------|----------------------------------------------|
| Backend (ambos)      | Node.js + Express                            |
| Banco de dados        | MySQL                                        |
| Autenticação          | JWT + bcrypt + Google OAuth                  |
| Frontend web (ambos)  | HTML + CSS + JavaScript puro (sem build step)|
| Mobile                | Flutter + Dart                               |

## Estrutura de diretórios

```
sistema-gestao-financeira/
│
├── README.md
├── .gitignore
│
├── troca-contas/
│   ├── frontend/            # HTML/CSS/JS puro
│   ├── backend/              # API Node/Express
│   │   ├── config/
│   │   ├── controllers/
│   │   ├── middlewares/
│   │   ├── routes/
│   │   ├── services/
│   │   ├── server.js
│   │   ├── package.json
│   │   └── .env.example
│   └── database/
│       ├── schema.sql        # estrutura completa (sem dados reais)
│       └── migrations/       # alterações históricas, em ordem
│
├── troca-cheque/
│   ├── frontend/
│   ├── backend/
│   │   ├── config/
│   │   ├── middleware/
│   │   ├── routes/
│   │   ├── server.js
│   │   ├── package.json
│   │   └── .env.example
│   └── database/
│       └── schema.sql
│
└── mobile/
    └── unic-servicos-app/    # projeto Flutter completo
        ├── lib/
        ├── assets/
        ├── android/
        ├── pubspec.yaml
        └── pubspec.lock
```

## Como instalar e rodar

### 1. Pré-requisitos

- Node.js 18+
- MySQL 5.7+/8+
- Flutter SDK 3.3+ (apenas para o app mobile)

### 2. Troca Contas

**Banco de dados:**
```bash
mysql -u root -p < troca-contas/database/schema.sql
```
Esse script cria o banco `troca_contas` com toda a estrutura. Depois,
aplique as migrations em ordem, se necessário (elas já estão refletidas na
estrutura de `schema.sql`, mas ficam registradas para histórico):
```bash
mysql -u root -p troca_contas < troca-contas/database/migrations/001_reduzir_planos_para_gratuito_e_pago.sql
mysql -u root -p troca_contas < troca-contas/database/migrations/002_separar_principal_juros_parcela_pagamento.sql
```

**Backend:**
```bash
cd troca-contas/backend
npm install
cp .env.example .env
# edite o .env com os dados do seu banco/JWT/Google
npm start        # produção
npm run dev       # desenvolvimento (nodemon)
```
API sobe na porta definida em `PORT` (padrão do projeto: `3010`).

**Frontend:**
O frontend é 100% estático. Basta servir a pasta `troca-contas/frontend/`
com qualquer servidor estático, ou abrir `index.html` diretamente.

### 3. Troca Cheque

**Banco de dados:**
```bash
mysql -u root -p < troca-cheque/database/schema.sql
```

**Backend:**
```bash
cd troca-cheque/backend
npm install
cp .env.example .env
# edite o .env com os dados do seu banco/JWT/Google
npm start
npm run dev
```
API sobe na porta definida em `PORT` (padrão do projeto: `3001`).

**Frontend:**
Também é 100% estático — sirva a pasta `troca-cheque/frontend/` com
qualquer servidor estático, ou abra `index.html` diretamente. Se o backend
estiver em outra URL, ajuste a constante `API_BASE` em
`troca-cheque/frontend/js/api.js`.

### 4. Aplicativo Flutter

```bash
cd mobile/unic-servicos-app
flutter pub get
flutter run              # rodar em um dispositivo/emulador
flutter build apk --release   # gerar APK de release
```
As URLs das duas APIs de produção usadas pelo app estão centralizadas em
`mobile/unic-servicos-app/lib/core/app_config.dart`.

## Variáveis de ambiente

Cada backend tem seu próprio `.env.example` com as variáveis realmente
utilizadas pelo código (sem nenhum valor real). Nunca faça commit de um
arquivo `.env` com credenciais reais — o `.gitignore` da raiz já protege
contra isso.

## Observações importantes

- Os dois módulos web (Troca Contas e Troca Cheque) possuem backends e
  bancos de dados **independentes** — não compartilham banco.
- O `schema.sql` de cada módulo contém apenas a **estrutura** das tabelas
  (mais o catálogo de planos do Troca Contas, que não é dado pessoal).
  Nenhum dado real de cliente, operação, cheque ou usuário foi incluído
  neste repositório.
- Nenhuma funcionalidade, regra de cálculo, endpoint ou tela foi alterada
  nesta reorganização — o trabalho aqui foi apenas de organização,
  limpeza e remoção de segredos.
