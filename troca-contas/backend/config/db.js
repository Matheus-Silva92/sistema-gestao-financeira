require('dotenv').config();
const mysql = require('mysql2/promise');

const pool = mysql.createPool({
  host: process.env.DB_HOST,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,
  port: process.env.DB_PORT,
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
  // CAUSA RAIZ do "erro de conexão com o servidor" ao registrar pagamento de
  // juros em operações "somente juros": por padrão o driver mysql2 devolve
  // colunas DATE como objeto JavaScript `Date`, não como texto "YYYY-MM-DD".
  // O cálculo da PRÓXIMA cobrança de juro (calculoService.proximaDataCobranca)
  // faz `String(data).slice(0,10).split('-')` esperando texto — em cima de um
  // `Date` isso vira lixo tipo "0NaN-NaN-undefined", o MySQL rejeita esse
  // valor ao tentar salvar a próxima parcela, a transação estoura um erro 500
  // no backend, e o app mostra isso como "erro de conexão". Com
  // `dateStrings: true`, toda coluna de data volta sempre como texto — a
  // mesma coisa que o resto do código já espera em todo lugar.
  dateStrings: true
});

module.exports = pool;
