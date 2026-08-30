-- =====================================================================
-- TrocaContas — Banco de dados SaaS multiusuário
-- Estrutura completa do banco (sem dados reais de usuários/clientes).
-- Inclui apenas o seed do catálogo de planos.
-- =====================================================================

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";
SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS troca_contas CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE troca_contas;

-- ---------------------------------------------------------------------
-- usuarios (login local + Google, base do sistema multiusuário)
-- ---------------------------------------------------------------------
CREATE TABLE `usuarios` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `nome` varchar(120) NOT NULL,
  `email` varchar(150) NOT NULL,
  `senha_hash` varchar(255) DEFAULT NULL,
  `telefone` varchar(20) DEFAULT NULL,
  `foto` mediumtext DEFAULT NULL,
  `google_id` varchar(255) DEFAULT NULL,
  `provedor` enum('local','google') NOT NULL DEFAULT 'local',
  `tipo` enum('cliente','admin') NOT NULL DEFAULT 'cliente',
  `ativo` tinyint(1) NOT NULL DEFAULT 1,
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
  PRIMARY KEY (`id`),
  UNIQUE KEY `email` (`email`),
  UNIQUE KEY `google_id` (`google_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- password_resets (recuperação de senha)
-- ---------------------------------------------------------------------
CREATE TABLE `password_resets` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `usuario_id` int(11) NOT NULL,
  `token` varchar(255) NOT NULL,
  `expira_em` datetime NOT NULL,
  `usado` tinyint(1) NOT NULL DEFAULT 0,
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  UNIQUE KEY `token` (`token`),
  KEY `idx_password_resets_usuario` (`usuario_id`),
  CONSTRAINT `password_resets_ibfk_1` FOREIGN KEY (`usuario_id`) REFERENCES `usuarios` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- planos (catálogo de planos do SaaS)
-- ---------------------------------------------------------------------
CREATE TABLE `planos` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `codigo` varchar(30) NOT NULL,
  `nome` varchar(100) NOT NULL,
  `descricao` varchar(255) DEFAULT NULL,
  `preco` decimal(10,2) NOT NULL DEFAULT 0.00,
  `duracao_dias` int(11) NOT NULL DEFAULT 0,
  `limite_operacoes` int(11) DEFAULT NULL COMMENT 'NULL = ilimitado',
  `limite_clientes` int(11) DEFAULT NULL COMMENT 'NULL = ilimitado',
  `ativo` tinyint(1) NOT NULL DEFAULT 1,
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  UNIQUE KEY `codigo` (`codigo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO `planos` (`id`, `codigo`, `nome`, `descricao`, `preco`, `duracao_dias`, `limite_operacoes`, `limite_clientes`, `ativo`) VALUES
(1, 'gratuito', 'Gratuito', 'Até 5 operações e 5 clientes cadastrados, ideal para testar o sistema', 0.00, 0, 5, 5, 1),
(2, 'pago',     'Pago',     'Operações e clientes ilimitados, cobrança mensal',                    19.90, 30, NULL, NULL, 1);

-- ---------------------------------------------------------------------
-- assinaturas (controle de assinatura/plano ativo de cada usuário)
-- ---------------------------------------------------------------------
CREATE TABLE `assinaturas` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `usuario_id` int(11) NOT NULL,
  `plano_id` int(11) NOT NULL,
  `data_inicio` date NOT NULL,
  `data_expiracao` date DEFAULT NULL COMMENT 'NULL = sem expiração (plano gratuito)',
  `status` enum('ativo','expirado','cancelado') NOT NULL DEFAULT 'ativo',
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  KEY `idx_assinaturas_usuario` (`usuario_id`),
  KEY `idx_assinaturas_plano` (`plano_id`),
  KEY `idx_assinaturas_status` (`status`),
  CONSTRAINT `assinaturas_ibfk_1` FOREIGN KEY (`usuario_id`) REFERENCES `usuarios` (`id`) ON DELETE CASCADE,
  CONSTRAINT `assinaturas_ibfk_2` FOREIGN KEY (`plano_id`) REFERENCES `planos` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- pagamentos_planos (simulação de pagamento das assinaturas)
-- ---------------------------------------------------------------------
CREATE TABLE `pagamentos_planos` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `usuario_id` int(11) NOT NULL,
  `plano_id` int(11) NOT NULL,
  `assinatura_id` int(11) NOT NULL,
  `valor` decimal(10,2) NOT NULL,
  `status` enum('pendente','aprovado','recusado') NOT NULL DEFAULT 'aprovado',
  `data_pagamento` timestamp NULL DEFAULT current_timestamp(),
  `data_expiracao` date DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_pag_planos_usuario` (`usuario_id`),
  KEY `idx_pag_planos_assinatura` (`assinatura_id`),
  CONSTRAINT `pagamentos_planos_ibfk_1` FOREIGN KEY (`usuario_id`) REFERENCES `usuarios` (`id`) ON DELETE CASCADE,
  CONSTRAINT `pagamentos_planos_ibfk_2` FOREIGN KEY (`plano_id`) REFERENCES `planos` (`id`),
  CONSTRAINT `pagamentos_planos_ibfk_3` FOREIGN KEY (`assinatura_id`) REFERENCES `assinaturas` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- clientes (agora multiusuário: cada registro pertence a um usuario_id)
-- ---------------------------------------------------------------------
CREATE TABLE `clientes` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `usuario_id` int(11) NOT NULL,
  `nome` varchar(150) NOT NULL,
  `cpf` varchar(14) DEFAULT NULL,
  `telefone` varchar(20) DEFAULT NULL,
  `email` varchar(150) DEFAULT NULL,
  `endereco` varchar(255) DEFAULT NULL,
  `observacoes` text DEFAULT NULL,
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_cliente_usuario_cpf` (`usuario_id`,`cpf`),
  KEY `idx_clientes_usuario` (`usuario_id`),
  CONSTRAINT `clientes_ibfk_1` FOREIGN KEY (`usuario_id`) REFERENCES `usuarios` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- operacoes (inalterada — pertence ao usuário via clientes.usuario_id)
-- ---------------------------------------------------------------------
CREATE TABLE `operacoes` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `cliente_id` int(11) NOT NULL,
  `tipo` enum('emprestimo','venda_parcelada','troca_cheque','outro') NOT NULL,
  `descricao` varchar(255) DEFAULT NULL,
  `valor` decimal(14,2) NOT NULL,
  `juros` decimal(6,2) NOT NULL DEFAULT 0.00,
  `tipo_juros` enum('simples','composto') NOT NULL DEFAULT 'simples',
  `modalidade` enum('parcelado','somente_juros') NOT NULL DEFAULT 'parcelado' COMMENT 'parcelado = principal+juros divididos em parcelas fixas; somente_juros = só o juro do período é cobrado, principal fica em aberto',
  `multa` decimal(6,2) NOT NULL DEFAULT 0.00,
  `numero_parcelas` int(11) NOT NULL DEFAULT 1,
  `intervalo_dias` int(11) NOT NULL DEFAULT 30,
  `data_inicial` date NOT NULL,
  `valor_total` decimal(14,2) NOT NULL,
  `principal_pago` decimal(14,2) NOT NULL DEFAULT 0.00 COMMENT 'soma paga abatendo o principal',
  `juros_recebidos` decimal(14,2) NOT NULL DEFAULT 0.00 COMMENT 'soma recebida de juros',
  `status` enum('ativo','quitado','cancelado') NOT NULL DEFAULT 'ativo',
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  KEY `idx_operacoes_cliente` (`cliente_id`),
  KEY `idx_operacoes_tipo` (`tipo`),
  CONSTRAINT `operacoes_ibfk_1` FOREIGN KEY (`cliente_id`) REFERENCES `clientes` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- parcelas (inalterada)
-- ---------------------------------------------------------------------
CREATE TABLE `parcelas` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `operacao_id` int(11) NOT NULL,
  `numero` int(11) NOT NULL,
  `valor` decimal(14,2) NOT NULL,
  `valor_principal` decimal(14,2) NOT NULL DEFAULT 0.00 COMMENT 'pedaço desta parcela que é abatimento de principal',
  `valor_juros` decimal(14,2) NOT NULL DEFAULT 0.00 COMMENT 'pedaço desta parcela que é juro',
  `data_vencimento` date NOT NULL,
  `status` enum('pendente','pago','atrasado') NOT NULL DEFAULT 'pendente',
  `data_pagamento` date DEFAULT NULL,
  `valor_pago` decimal(14,2) DEFAULT 0.00,
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  KEY `operacao_id` (`operacao_id`),
  KEY `idx_parcelas_status` (`status`),
  KEY `idx_parcelas_venc` (`data_vencimento`),
  CONSTRAINT `parcelas_ibfk_1` FOREIGN KEY (`operacao_id`) REFERENCES `operacoes` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- pagamentos (inalterada — pagamentos de parcelas, distinto de pagamentos_planos)
-- ---------------------------------------------------------------------
CREATE TABLE `pagamentos` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `parcela_id` int(11) DEFAULT NULL,
  `operacao_id` int(11) DEFAULT NULL COMMENT 'usado quando o pagamento não está ligado a uma parcela específica (ex: juro avulso, abatimento de principal)',
  `valor_pago` decimal(14,2) NOT NULL,
  `valor_juros` decimal(14,2) NOT NULL DEFAULT 0.00,
  `valor_principal` decimal(14,2) NOT NULL DEFAULT 0.00,
  `data_pagamento` date NOT NULL,
  `forma_pagamento` varchar(50) DEFAULT 'dinheiro',
  `observacao` varchar(255) DEFAULT NULL,
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  KEY `parcela_id` (`parcela_id`),
  KEY `idx_pagamentos_operacao` (`operacao_id`),
  CONSTRAINT `pagamentos_ibfk_1` FOREIGN KEY (`parcela_id`) REFERENCES `parcelas` (`id`) ON DELETE CASCADE,
  CONSTRAINT `pagamentos_ibfk_2` FOREIGN KEY (`operacao_id`) REFERENCES `operacoes` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- anotacoes (inalterada)
-- ---------------------------------------------------------------------
CREATE TABLE `anotacoes` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `cliente_id` int(11) NOT NULL,
  `tipo` enum('contato','geral') NOT NULL DEFAULT 'geral',
  `texto` text NOT NULL,
  `created_at` timestamp NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`),
  KEY `cliente_id` (`cliente_id`),
  CONSTRAINT `anotacoes_ibfk_1` FOREIGN KEY (`cliente_id`) REFERENCES `clientes` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- AUTO_INCREMENT (continuidade a partir dos dados de catálogo (planos))
-- ---------------------------------------------------------------------
ALTER TABLE `planos` AUTO_INCREMENT = 3;

COMMIT;
