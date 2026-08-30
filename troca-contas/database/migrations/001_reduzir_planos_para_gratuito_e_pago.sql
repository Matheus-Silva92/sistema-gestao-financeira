-- ---------------------------------------------------------------------
-- Migração: reduzir para 2 planos (Gratuito e Pago R$19,90) e adicionar
-- limite de clientes. Execute este script no banco já em produção
-- (não precisa recriar as tabelas do zero).
-- ---------------------------------------------------------------------

-- 1) Nova coluna de limite de clientes no catálogo de planos
ALTER TABLE `planos`
  ADD COLUMN `limite_clientes` int(11) DEFAULT NULL COMMENT 'NULL = ilimitado' AFTER `limite_operacoes`;

-- 2) Transforma o plano "mensal" (id 2) no único plano pago
UPDATE `planos`
SET `codigo` = 'pago',
    `nome` = 'Pago',
    `descricao` = 'Operações e clientes ilimitados, cobrança mensal',
    `preco` = 19.90,
    `duracao_dias` = 30,
    `limite_operacoes` = NULL,
    `limite_clientes` = NULL
WHERE `id` = 2;

-- 3) Ajusta o plano gratuito (id 1)
UPDATE `planos`
SET `descricao` = 'Até 5 operações e 5 clientes cadastrados, ideal para testar o sistema',
    `limite_clientes` = 5
WHERE `id` = 1;

-- 4) Reaponta assinaturas e pagamentos de planos antigos (trimestral/semestral/anual)
--    para o novo plano pago único, antes de removê-los.
UPDATE `assinaturas` SET `plano_id` = 2 WHERE `plano_id` IN (3, 4, 5);
UPDATE `pagamentos_planos` SET `plano_id` = 2 WHERE `plano_id` IN (3, 4, 5);

-- 5) Remove os planos antigos que não existem mais
DELETE FROM `planos` WHERE `id` IN (3, 4, 5);
