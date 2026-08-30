require('dotenv').config();
const express = require('express');
const cors = require('cors');
const authMiddleware = require('./middlewares/authMiddleware');

const app = express();
app.use(cors());
app.use(express.json({ limit: '5mb' }));

// Rotas públicas (cadastro, login, Google, recuperação de senha)
app.use('/api/auth', require('./routes/authRoutes'));

app.get('/api/health', (req, res) => res.json({ status: 'ok' }));

// A partir daqui, todas as rotas exigem autenticação (JWT)
app.use('/api/clientes', authMiddleware, require('./routes/clienteRoutes'));
app.use('/api/operacoes', authMiddleware, require('./routes/operacaoRoutes'));
app.use('/api/parcelas', authMiddleware, require('./routes/parcelaRoutes'));
app.use('/api/dashboard', authMiddleware, require('./routes/dashboardRoutes'));
app.use('/api/anotacoes', authMiddleware, require('./routes/anotacaoRoutes'));
app.use('/api/relatorios', authMiddleware, require('./routes/relatorioRoutes'));
app.use('/api/perfil', authMiddleware, require('./routes/perfilRoutes'));
app.use('/api/planos', authMiddleware, require('./routes/planoRoutes'));
app.use('/api/pagamentos', authMiddleware, require('./routes/pagamentoRoutes'));

app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).json({ erro: 'Erro interno do servidor' });
});

const PORT = process.env.PORT || 3001;
app.listen(PORT, () => console.log(`Servidor rodando na porta ${PORT}`));
