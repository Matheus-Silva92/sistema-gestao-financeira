-- =========================================================
-- Troca Cheque Fácil - Schema do Banco de Dados (MySQL)
-- =========================================================

CREATE DATABASE IF NOT EXISTS troca_cheque_facil
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE troca_cheque_facil;

-- ---------------------------------------------------------
-- Usuários do sistema (login)
-- ---------------------------------------------------------
CREATE TABLE IF NOT EXISTS usuarios (
  id INT AUTO_INCREMENT PRIMARY KEY,
  nome VARCHAR(150) NOT NULL,
  email VARCHAR(150) NOT NULL UNIQUE,
  senha_hash VARCHAR(255) NOT NULL,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- ---------------------------------------------------------
-- Clientes (pessoas que trocam cheques)
-- ---------------------------------------------------------
CREATE TABLE IF NOT EXISTS clientes (
  id INT AUTO_INCREMENT PRIMARY KEY,
  usuario_id INT NOT NULL,
  nome VARCHAR(150) NOT NULL,
  cpf VARCHAR(14),
  telefone VARCHAR(20),
  email VARCHAR(150),
  endereco VARCHAR(255),
  observacoes TEXT,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uk_cliente_usuario_cpf (usuario_id, cpf),
  FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------
-- Cheques
-- ---------------------------------------------------------
CREATE TABLE IF NOT EXISTS cheques (
  id INT AUTO_INCREMENT PRIMARY KEY,
  usuario_id INT NOT NULL,
  cliente_id INT NOT NULL,
  banco VARCHAR(100) NOT NULL,
  numero_cheque VARCHAR(50),
  agencia VARCHAR(20),
  conta VARCHAR(20),
  valor DECIMAL(12,2) NOT NULL,
  taxa_juros DECIMAL(5,2) NOT NULL DEFAULT 0,      -- taxa % ao mês
  data_emissao DATE NOT NULL,
  data_vencimento DATE NOT NULL,
  data_pagamento DATE NULL,
  valor_liquido DECIMAL(12,2) NOT NULL,            -- valor após desconto da taxa
  status ENUM('pendente','pago','atrasado','cancelado') NOT NULL DEFAULT 'pendente',
  observacoes TEXT,
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE,
  FOREIGN KEY (cliente_id) REFERENCES clientes(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------
-- Histórico de operações (log de ações sobre os cheques)
-- ---------------------------------------------------------
CREATE TABLE IF NOT EXISTS historico (
  id INT AUTO_INCREMENT PRIMARY KEY,
  usuario_id INT NOT NULL,
  cheque_id INT NOT NULL,
  acao VARCHAR(50) NOT NULL,          -- criado, editado, pago, atrasado, cancelado
  descricao VARCHAR(255),
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE,
  FOREIGN KEY (cheque_id) REFERENCES cheques(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Índices úteis para busca e filtros
CREATE INDEX idx_cheques_status ON cheques(status);
CREATE INDEX idx_cheques_vencimento ON cheques(data_vencimento);
CREATE INDEX idx_cheques_cliente ON cheques(cliente_id);
