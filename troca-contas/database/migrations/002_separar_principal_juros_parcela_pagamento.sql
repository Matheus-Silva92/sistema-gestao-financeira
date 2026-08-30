-- ---------------------------------------------------------------------
-- Migração: separa PRINCIPAL, JUROS, PARCELA e PAGAMENTO como conceitos
-- diferentes (hoje o sistema misturava juros com parcela). Execute este
-- script no banco já em produção — ele só ADICIONA colunas com valor
-- padrão, não apaga nem altera nenhuma operação/parcela/pagamento já
-- existente. Todo empréstimo já cadastrado continua com o comportamento
-- de hoje (modalidade = 'parcelado', principal_pago = 0, juros_recebidos = 0).
-- ---------------------------------------------------------------------

-- 1) `operacoes`: modalidade de cobrança + saldo já pago (principal/juros)
ALTER TABLE `operacoes`
  ADD COLUMN `modalidade` ENUM('parcelado','somente_juros') NOT NULL DEFAULT 'parcelado'
    COMMENT 'parcelado = principal+juros divididos em parcelas fixas; somente_juros = só o juro do período é cobrado, o principal fica em aberto até ser pago à parte'
    AFTER `tipo_juros`,
  ADD COLUMN `principal_pago` DECIMAL(14,2) NOT NULL DEFAULT 0.00
    COMMENT 'soma de tudo que já foi pago abatendo o PRINCIPAL (não conta juros)'
    AFTER `valor_total`,
  ADD COLUMN `juros_recebidos` DECIMAL(14,2) NOT NULL DEFAULT 0.00
    COMMENT 'soma de tudo que já foi recebido de JUROS (não conta abatimento de principal)'
    AFTER `principal_pago`;

-- 2) `parcelas`: cada parcela agora sabe quanto dela é principal e quanto é
--    juros (antes só existia o valor total misturado). Em parcelas já
--    existentes isso fica 0/0 (não dá pra saber retroativamente qual era a
--    proporção) — não afeta o valor cobrado, só o detalhamento.
ALTER TABLE `parcelas`
  ADD COLUMN `valor_principal` DECIMAL(14,2) NOT NULL DEFAULT 0.00 AFTER `valor`,
  ADD COLUMN `valor_juros` DECIMAL(14,2) NOT NULL DEFAULT 0.00 AFTER `valor_principal`;

-- 3) `pagamentos`: agora um pagamento pode ser lançado direto numa OPERAÇÃO
--    (ex.: "recebi R$500 de juros" ou "recebi R$2.000 de abatimento de
--    principal"), sem precisar estar amarrado a uma parcela específica.
--    Por isso `parcela_id` deixa de ser obrigatório, e cada pagamento passa
--    a guardar quanto foi juros e quanto foi principal.
ALTER TABLE `pagamentos`
  MODIFY COLUMN `parcela_id` INT(11) NULL,
  ADD COLUMN `operacao_id` INT(11) NULL AFTER `parcela_id`,
  ADD COLUMN `valor_juros` DECIMAL(14,2) NOT NULL DEFAULT 0.00 AFTER `valor_pago`,
  ADD COLUMN `valor_principal` DECIMAL(14,2) NOT NULL DEFAULT 0.00 AFTER `valor_juros`,
  ADD KEY `idx_pagamentos_operacao` (`operacao_id`),
  ADD CONSTRAINT `pagamentos_ibfk_2` FOREIGN KEY (`operacao_id`) REFERENCES `operacoes` (`id`) ON DELETE CASCADE;

-- 4) Backfill de segurança: se já existir algum pagamento antigo (ligado só
--    por parcela_id), preenche o operacao_id dele automaticamente a partir
--    da parcela — assim os relatórios que agora também olham `operacao_id`
--    continuam enxergando pagamentos antigos sem precisar tocar em nada.
UPDATE `pagamentos` pg
JOIN `parcelas` pa ON pa.id = pg.parcela_id
SET pg.operacao_id = pa.operacao_id
WHERE pg.parcela_id IS NOT NULL AND pg.operacao_id IS NULL;
