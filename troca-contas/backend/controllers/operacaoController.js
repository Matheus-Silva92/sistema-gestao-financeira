const db = require('../config/db');
const calc = require('../services/calculoService');

exports.listar = async (req, res) => {
  const [rows] = await db.query(
    `SELECT o.*, c.nome AS cliente_nome,
     (SELECT MAX(pg.data_pagamento)
      FROM pagamentos pg
      LEFT JOIN parcelas pa ON pa.id = pg.parcela_id
      WHERE COALESCE(pa.operacao_id, pg.operacao_id) = o.id) AS ultima_data_pagamento
     FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id
     WHERE c.usuario_id = ?
     ORDER BY o.data_inicial DESC`,
    [req.usuario.id]
  );

  res.json(rows);
};

exports.buscar = async (req, res) => {
  const [rows] = await db.query(
    `SELECT o.*, c.nome AS cliente_nome FROM operacoes o
     JOIN clientes c ON c.id = o.cliente_id WHERE o.id = ? AND c.usuario_id = ?`,
    [req.params.id, req.usuario.id]
  );
  if (!rows.length) return res.status(404).json({ erro: 'Operação não encontrada' });
  const [parcelas] = await db.query(
    'SELECT * FROM parcelas WHERE operacao_id = ? ORDER BY numero', [req.params.id]
  );
  const o = rows[0];

  // ------------------------------------------------------------------
  // RESUMO FINANCEIRO — separa de verdade PRINCIPAL, JUROS, PAGO e A
  // RECEBER (ver services/calculoService.js). Isso é ADITIVO: nenhum campo
  // antigo foi removido do JSON, só adicionamos o bloco `resumo`.
  // ------------------------------------------------------------------
  const valor = Number(o.valor);
  const principalPago = Number(o.principal_pago);
  const jurosRecebidos = Number(o.juros_recebidos);
  const principalAberto = Number((valor - principalPago).toFixed(2));

  let resumo;
  if (o.modalidade === 'somente_juros') {
    resumo = {
      principal: valor,
      principal_pago: principalPago,
      principal_em_aberto: principalAberto,
      juros_percentual: Number(o.juros),
      // juro do PRÓXIMO período, recalculado sempre sobre o principal ainda
      // em aberto — é isso que faz o valor cair depois de um abatimento.
      proximo_juros: calc.calcularJurosPeriodico(principalAberto, o.juros),
      juros_recebidos: jurosRecebidos,
      total_recebido: Number((principalPago + jurosRecebidos).toFixed(2)),
      // "a receber" aqui é só o principal em aberto — os juros são
      // recorrentes/abertos, não um total fixo predefinido.
      total_a_receber: principalAberto
    };
  } else {
    const valorTotal = Number(o.valor_total);
    const jurosTotal = Number((valorTotal - valor).toFixed(2));
    resumo = {
      principal: valor,
      principal_pago: principalPago,
      principal_em_aberto: principalAberto,
      juros_percentual: Number(o.juros),
      juros_total: jurosTotal,
      juros_recebidos: jurosRecebidos,
      juros_a_receber: Number((jurosTotal - jurosRecebidos).toFixed(2)),
      valor_total: valorTotal,
      total_recebido: Number((principalPago + jurosRecebidos).toFixed(2)),
      total_a_receber: Number((valorTotal - principalPago - jurosRecebidos).toFixed(2))
    };
  }

  res.json({ ...o, parcelas, resumo });
};

exports.criar = async (req, res) => {
  let {
    cliente_id,
    tipo,
    descricao,
    valor,
    juros,
    tipo_juros,
    modalidade,
    multa,
    numero_parcelas,
    intervalo_dias,
    data_inicial
  } = req.body;

  // valores padrão
  tipo = tipo || 'outro';
  valor = Number(valor) || 0;
  juros = Number(juros) || 0;
  tipo_juros = tipo_juros || 'simples'; // 👈 agora irrelevante
  // Modalidade de cobrança (ver services/calculoService.js):
  //  'parcelado'      -> principal + juros juntos, divididos nas parcelas
  //  'somente_juros'  -> só o juro do período é cobrado, principal fica em aberto
  modalidade = modalidade === 'somente_juros' ? 'somente_juros' : 'parcelado';
  multa = Number(multa) || 0;
  numero_parcelas = Number(numero_parcelas) > 0 ? Number(numero_parcelas) : 1;
  // Na modalidade "somente juros" não existe "quantidade de parcelas" (as
  // cobranças vão sendo geradas uma a uma, conforme o cliente paga) — o
  // campo fica sempre 1 só pra manter a coluna coerente.
  if (modalidade === 'somente_juros') numero_parcelas = 1;

  // ✅ INTERVALOS CORRETOS
  intervalo_dias = [7, 15, 30].includes(Number(intervalo_dias))
    ? Number(intervalo_dias)
    : 30;

  data_inicial = data_inicial || new Date().toISOString().slice(0, 10);

  // Garante que o cliente informado pertence ao usuário autenticado.
  const [clienteRows] = await db.query(
    'SELECT id FROM clientes WHERE id = ? AND usuario_id = ?',
    [cliente_id, req.usuario.id]
  );
  if (!clienteRows.length) {
    return res.status(404).json({ erro: 'Cliente não encontrado' });
  }

  const conn = await db.getConnection();

  try {
    await conn.beginTransaction();

    let valorTotal;
    let parcelas;

    if (modalidade === 'somente_juros') {
      // "Somente juros periódicos": não pré-gera várias parcelas — só a
      // PRÓXIMA cobrança de juro. As seguintes só existem depois que o
      // cliente paga a atual (o valor de cada uma depende de quanto do
      // principal ainda vai estar em aberto naquela hora). Por isso
      // `numero_parcelas` não é usado aqui.
      valorTotal = valor;
      parcelas = calc.gerarParcelasSomenteJuros(valor, juros, data_inicial, intervalo_dias);
    } else {
      // "Principal + juros parcelados" — juros aplicado uma única vez sobre
      // o principal (não "uma vez por parcela"), dividido junto com o
      // principal nas N parcelas.
      valorTotal = calc.calcularValorTotal(valor, juros, tipo_juros, numero_parcelas);
      parcelas = calc.gerarParcelas(
        valorTotal,
        numero_parcelas,
        data_inicial, // data exata escolhida no calendário para a 1ª parcela
        intervalo_dias, // forma de cobrança: 7x7, 15x15 ou 30x30 dias
        valor // principal — usado só para separar, em cada parcela, o
              // pedaço de principal do pedaço de juros
      );
    }

    const [result] = await conn.query(
      `INSERT INTO operacoes
       (cliente_id, tipo, descricao, valor, juros, tipo_juros, modalidade, multa, numero_parcelas, intervalo_dias, data_inicial, valor_total)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        cliente_id,
        tipo,
        descricao || null,
        valor,
        juros,
        tipo_juros,
        modalidade,
        multa,
        numero_parcelas,
        intervalo_dias,
        data_inicial,
        valorTotal
      ]
    );

    const operacaoId = result.insertId;

    for (const p of parcelas) {
      await conn.query(
        `INSERT INTO parcelas (operacao_id, numero, valor, valor_principal, valor_juros, data_vencimento, status)
         VALUES (?, ?, ?, ?, ?, ?, 'pendente')`,
        [operacaoId, p.numero, p.valor, p.valor_principal, p.valor_juros, p.data_vencimento]
      );
    }

    await conn.commit();

    res.status(201).json({
      id: operacaoId,
      valor_total: valorTotal,
      modalidade,
      parcelas
    });

  } catch (err) {
    await conn.rollback();
    res.status(500).json({ erro: err.message });
  } finally {
    conn.release();
  }
};

exports.atualizarStatus = async (req, res) => {
  const { status } = req.body;
  const [rows] = await db.query(
    `SELECT o.id FROM operacoes o JOIN clientes c ON c.id = o.cliente_id
     WHERE o.id = ? AND c.usuario_id = ?`,
    [req.params.id, req.usuario.id]
  );
  if (!rows.length) return res.status(404).json({ erro: 'Operação não encontrada' });
  await db.query('UPDATE operacoes SET status = ? WHERE id = ?', [status, req.params.id]);
  res.json({ ok: true });
};

exports.remover = async (req, res) => {
  const [rows] = await db.query(
    `SELECT o.id FROM operacoes o JOIN clientes c ON c.id = o.cliente_id
     WHERE o.id = ? AND c.usuario_id = ?`,
    [req.params.id, req.usuario.id]
  );
  if (!rows.length) return res.status(404).json({ erro: 'Operação não encontrada' });
  await db.query('DELETE FROM operacoes WHERE id = ?', [req.params.id]);
  res.json({ ok: true });
};

exports.atualizar = async (req, res) => {
  const { id } = req.params;

  const [rows] = await db.query(
    `SELECT o.* FROM operacoes o JOIN clientes c ON c.id = o.cliente_id
     WHERE o.id = ? AND c.usuario_id = ?`,
    [id, req.usuario.id]
  );
  if (!rows.length) return res.status(404).json({ erro: 'Operação não encontrada' });
  const operacaoAtual = rows[0];

  let {
    cliente_id,
    tipo,
    descricao,
    valor,
    juros,
    tipo_juros,
    modalidade,
    multa,
    numero_parcelas,
    status,
    intervalo_dias,
    data_proxima_parcela // nova data de vencimento a partir da qual as parcelas
                          // em aberto (não pagas) serão recalculadas
  } = req.body;

  valor = valor !== undefined ? Number(valor) || 0 : Number(operacaoAtual.valor);
  juros = juros !== undefined ? Number(juros) || 0 : Number(operacaoAtual.juros);
  // Modalidade não é trocada "no ar" por padrão: exige que o usuário informe
  // explicitamente `modalidade` no corpo da requisição, senão mantém a atual
  // — evita que uma edição de outro campo (ex.: só a descrição) acabe
  // mudando sem querer como os juros desse empréstimo são cobrados.
  modalidade = (modalidade === 'parcelado' || modalidade === 'somente_juros')
    ? modalidade
    : operacaoAtual.modalidade;
  multa = multa !== undefined ? Number(multa) || 0 : Number(operacaoAtual.multa);
  numero_parcelas = numero_parcelas !== undefined && Number(numero_parcelas) > 0
    ? Number(numero_parcelas)
    : operacaoAtual.numero_parcelas;
  cliente_id = cliente_id || operacaoAtual.cliente_id;
  tipo = tipo || operacaoAtual.tipo;
  tipo_juros = tipo_juros || operacaoAtual.tipo_juros;
  status = status || operacaoAtual.status;
  if (descricao === undefined) descricao = operacaoAtual.descricao;

  // ✅ forma de cobrança (7x7 / 15x15 / 30x30) — mantém a atual se não enviada
  intervalo_dias = intervalo_dias !== undefined
    ? ([7, 15, 30].includes(Number(intervalo_dias)) ? Number(intervalo_dias) : operacaoAtual.intervalo_dias)
    : operacaoAtual.intervalo_dias;

  // valor_total: para 'parcelado' continua sendo principal+juros (juros
  // aplicado uma vez); para 'somente_juros' não existe "total do contrato"
  // fechado (é recorrente), então valor_total = o próprio principal.
  const valor_total = modalidade === 'somente_juros'
    ? valor
    : calc.calcularValorTotal(valor, juros, tipo_juros, numero_parcelas);

  const conn = await db.getConnection();
  try {
    await conn.beginTransaction();

    await conn.query(
      `UPDATE operacoes
       SET cliente_id=?, tipo=?, descricao=?, valor=?, juros=?, tipo_juros=?, modalidade=?, multa=?,
           numero_parcelas=?, intervalo_dias=?, valor_total=?, status=?
       WHERE id=?`,
      [cliente_id, tipo, descricao, valor, juros, tipo_juros, modalidade, multa, numero_parcelas, intervalo_dias, valor_total, status, id]
    );

    // ✅ Reagendamento automático das próximas parcelas: se o usuário informou
    // uma nova data de vencimento e/ou trocou a forma de cobrança, recalculamos
    // a data de todas as parcelas AINDA NÃO PAGAS a partir dessa data, respeitando
    // o novo intervalo. Parcelas já pagas nunca são alteradas.
    if (data_proxima_parcela) {
      const [parcelasAtuais] = await conn.query(
        'SELECT * FROM parcelas WHERE operacao_id = ? ORDER BY numero', [id]
      );
      const pagas = parcelasAtuais.filter(p => p.status === 'pago');
      const naoPagas = parcelasAtuais.filter(p => p.status !== 'pago');

      const hoje = new Date().toISOString().slice(0, 10);
      const novasDatas = calc.gerarParcelas(
        naoPagas.reduce((soma, p) => soma + Number(p.valor), 0) || 0,
        naoPagas.length || 1,
        data_proxima_parcela,
        intervalo_dias
      );

      // Preserva histórico de prorrogação: a tabela `parcelas` não tem campo
      // próprio de observação/histórico, então quando uma parcela que já
      // estava ATRASADA recebe uma nova data diferente da original, isso é
      // registrado no campo `descricao` da operação (já existente), sem
      // apagar nada do que já estava lá.
      const notasProrrogacao = [];

      for (let i = 0; i < naoPagas.length; i++) {
        const parcela = naoPagas[i];
        const novaData = novasDatas[i].data_vencimento;
        const novoStatus = novaData < hoje ? 'atrasado' : 'pendente';

        const dataAntiga = parcela.data_vencimento instanceof Date
          ? parcela.data_vencimento.toISOString().slice(0, 10)
          : String(parcela.data_vencimento).slice(0, 10);

        if (parcela.status === 'atrasado' && dataAntiga !== novaData) {
          notasProrrogacao.push(
            `[Prorrogação em ${hoje}] Parcela nº ${parcela.numero} estava atrasada ` +
            `(vencia em ${dataAntiga}) e foi reagendada para ${novaData}.`
          );
        }

        await conn.query(
          'UPDATE parcelas SET data_vencimento = ?, status = ? WHERE id = ?',
          [novaData, novoStatus, parcela.id]
        );
      }

      if (notasProrrogacao.length) {
        const descAtual = (descricao || '').trim();
        const novaDescricao = descAtual
          ? `${descAtual}\n${notasProrrogacao.join('\n')}`
          : notasProrrogacao.join('\n');
        await conn.query('UPDATE operacoes SET descricao = ? WHERE id = ?', [novaDescricao, id]);
      }

      // Se ainda não há nenhuma parcela paga, a 1ª parcela em aberto É a
      // primeira da operação: atualizamos também a data_inicial de referência.
      if (!pagas.length && naoPagas.length) {
        await conn.query('UPDATE operacoes SET data_inicial = ? WHERE id = ?', [data_proxima_parcela, id]);
      }
    }

    await conn.commit();
    res.json({ ok: true });
  } catch (err) {
    await conn.rollback();
    res.status(500).json({ erro: err.message });
  } finally {
    conn.release();
  }
};

// ---------------------------------------------------------------------
// NOVO: registrar um pagamento direto na OPERAÇÃO (não numa parcela
// específica). Cobre os 3 casos pedidos:
//   - "só paguei o juro do mês" (valor_principal = 0)
//   - "só abati o principal"     (valor_juros = 0)
//   - "pagamento misto"          (os dois informados juntos)
// Atualiza sozinho `principal_pago`/`juros_recebidos` da operação — o
// usuário nunca precisa editar esses totais na mão.
// ---------------------------------------------------------------------
exports.registrarPagamento = async (req, res) => {
  const { id } = req.params;
  let { valor_juros, valor_principal, data_pagamento, forma_pagamento, observacao } = req.body;

  valor_juros = Number(valor_juros) || 0;
  valor_principal = Number(valor_principal) || 0;

  if (valor_juros < 0 || valor_principal < 0) {
    return res.status(400).json({ erro: 'Os valores de juros e principal não podem ser negativos.' });
  }
  if (valor_juros === 0 && valor_principal === 0) {
    return res.status(400).json({ erro: 'Informe ao menos um valor de juros ou de principal.' });
  }

  const [rows] = await db.query(
    `SELECT o.* FROM operacoes o JOIN clientes c ON c.id = o.cliente_id
     WHERE o.id = ? AND c.usuario_id = ?`,
    [id, req.usuario.id]
  );
  if (!rows.length) return res.status(404).json({ erro: 'Operação não encontrada' });
  const operacao = rows[0];

  const principalAbertoAtual = Number(operacao.valor) - Number(operacao.principal_pago);
  if (valor_principal > principalAbertoAtual + 0.01) {
    return res.status(400).json({
      erro: `O valor de principal informado (${valor_principal.toFixed(2)}) é maior que o principal ainda em aberto (${principalAbertoAtual.toFixed(2)}).`
    });
  }

  data_pagamento = data_pagamento || new Date().toISOString().slice(0, 10);

  const conn2 = await db.getConnection();
  try {
    await conn2.beginTransaction();

    // ---------------------------------------------------------------
    // Modalidade "somente juros": este endpoint (botão "Registrar
    // pagamento") precisa se comportar EXATAMENTE igual a dar baixa na
    // cobrança de juro em aberto — senão a cobrança pendente ficava
    // "esquecida" (com valor/data antigos) mesmo depois do cliente já
    // ter pago o juro por aqui. Por isso: se veio algum valor de juros,
    // achamos a cobrança em aberto e marcamos ELA como paga (e geramos a
    // próxima); se só veio abatimento de principal (sem juros), a
    // cobrança em aberto continua pendente, só o VALOR dela é
    // recalculado pro novo saldo devedor.
    // ---------------------------------------------------------------
    let parcelaId = null;
    if (operacao.modalidade === 'somente_juros' && valor_juros > 0) {
      const [pendentes] = await conn2.query(
        `SELECT * FROM parcelas WHERE operacao_id = ? AND status != 'pago' ORDER BY numero ASC LIMIT 1`,
        [id]
      );
      if (pendentes.length) {
        parcelaId = pendentes[0].id;
        await conn2.query(
          'UPDATE parcelas SET status = ?, data_pagamento = ?, valor_pago = ? WHERE id = ?',
          ['pago', data_pagamento, valor_juros, parcelaId]
        );
      }
    }

    const valorPago = Number((valor_juros + valor_principal).toFixed(2));
    const [result] = await conn2.query(
      `INSERT INTO pagamentos (parcela_id, operacao_id, valor_pago, valor_juros, valor_principal, data_pagamento, forma_pagamento, observacao)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [parcelaId, id, valorPago, valor_juros, valor_principal, data_pagamento, forma_pagamento || 'dinheiro', observacao || null]
    );

    const novoPrincipalPago = Number((Number(operacao.principal_pago) + valor_principal).toFixed(2));
    const novoJurosRecebidos = Number((Number(operacao.juros_recebidos) + valor_juros).toFixed(2));
    const novoPrincipalAberto = Number((Number(operacao.valor) - novoPrincipalPago).toFixed(2));

    await conn2.query(
      'UPDATE operacoes SET principal_pago = ?, juros_recebidos = ? WHERE id = ?',
      [novoPrincipalPago, novoJurosRecebidos, id]
    );

    if (operacao.modalidade === 'somente_juros') {
      if (novoPrincipalAberto <= 0.01) {
        // Quitou o principal — não sobra cobrança nenhuma pendente.
        await conn2.query("UPDATE operacoes SET status = 'quitado' WHERE id = ?", [id]);
        await conn2.query(`UPDATE parcelas SET status = 'pago' WHERE operacao_id = ? AND status != 'pago'`, [id]);
      } else {
        const novoJurosPeriodico = calc.calcularJurosPeriodico(novoPrincipalAberto, operacao.juros);
        if (parcelaId) {
          // A cobrança que estava em aberto foi paga agora — gera a
          // próxima já com o juro recalculado sobre o novo saldo.
          const [[parcelaPaga]] = await conn2.query('SELECT * FROM parcelas WHERE id = ?', [parcelaId]);
          const proximaData = calc.proximaDataCobranca(parcelaPaga.data_vencimento, operacao.intervalo_dias);
          await conn2.query(
            `INSERT INTO parcelas (operacao_id, numero, valor, valor_principal, valor_juros, data_vencimento, status)
             VALUES (?, ?, ?, 0, ?, ?, 'pendente')`,
            [id, Number(parcelaPaga.numero) + 1, novoJurosPeriodico, novoJurosPeriodico, proximaData]
          );
        } else {
          // Só abateu principal (sem pagar o juro agora): a cobrança em
          // aberto continua a mesma, mas com o valor atualizado pro novo
          // saldo — é o que faz o "próximo juro" cair na hora.
          await conn2.query(
            `UPDATE parcelas SET valor = ?, valor_juros = ?, valor_principal = 0
             WHERE operacao_id = ? AND status != 'pago'`,
            [novoJurosPeriodico, novoJurosPeriodico, id]
          );
        }
      }
    } else {
      const [[restantes]] = await conn2.query(
        `SELECT COUNT(*) AS pendentes FROM parcelas WHERE operacao_id = ? AND status != 'pago'`,
        [id]
      );
      if (restantes.pendentes === 0 && novoPrincipalAberto <= 0.01) {
        await conn2.query("UPDATE operacoes SET status = 'quitado' WHERE id = ?", [id]);
      }
    }

    await conn2.commit();
    res.status(201).json({
      ok: true,
      pagamento_id: result.insertId,
      principal_pago: novoPrincipalPago,
      principal_em_aberto: novoPrincipalAberto,
      juros_recebidos: novoJurosRecebidos
    });
  } catch (err) {
    await conn2.rollback();
    res.status(500).json({ erro: err.message });
  } finally {
    conn2.release();
  }
};

// Histórico de pagamentos (parcela + avulsos) de uma operação, mais recente
// primeiro — usado na tela de detalhes para listar "Data / Total / Juros /
// Principal / Observação" pedida pelo cliente.
exports.historicoPagamentos = async (req, res) => {
  const { id } = req.params;
  const [op] = await db.query(
    `SELECT o.id FROM operacoes o JOIN clientes c ON c.id = o.cliente_id
     WHERE o.id = ? AND c.usuario_id = ?`,
    [id, req.usuario.id]
  );
  if (!op.length) return res.status(404).json({ erro: 'Operação não encontrada' });

  const [rows] = await db.query(
    `SELECT pg.*, pa.numero AS parcela_numero
     FROM pagamentos pg
     LEFT JOIN parcelas pa ON pa.id = pg.parcela_id
     WHERE COALESCE(pa.operacao_id, pg.operacao_id) = ?
     ORDER BY pg.data_pagamento DESC, pg.id DESC`,
    [id]
  );
  res.json(rows);
};
