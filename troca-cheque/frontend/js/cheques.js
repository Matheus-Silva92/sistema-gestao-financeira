(async function () {
  const user = iniciarLayout(); 
  if (!user) return; 

  let clientesCache = [];
  let chequesCache = [];
  let viewAtual = 'tabela';

  await carregarClientesSelect();
  await carregarCheques();

  // ---------- Carregar clientes no select ----------
  async function carregarClientesSelect() {
    try {
      clientesCache = await api.get('/clientes');
      const select = document.getElementById('cliente_id');
      if (clientesCache.length === 0) {
        select.innerHTML = `<option value="">Cadastre um cliente primeiro</option>`;
      } else {
        select.innerHTML = clientesCache.map(c => `<option value="${c.id}">${c.nome}</option>`).join('');
      }
    } catch (err) { mostrarToast(err.message, 'error'); }
  }

  // ---------- Carregar / filtrar cheques ----------
  async function carregarCheques() {
    try {
      const params = new URLSearchParams();
      const busca = document.getElementById('fBusca').value.trim();
      const status = document.getElementById('fStatus').value;
      const inicio = document.getElementById('fInicio').value;
      const fim = document.getElementById('fFim').value;
      if (busca) params.set('busca', busca);
      if (status) params.set('status', status);
      if (inicio) params.set('data_inicio', inicio);
      if (fim) params.set('data_fim', fim);

      const cheques = await api.get(`/cheques?${params.toString()}`);
      chequesCache = cheques;
      renderizarTabela(cheques);
      renderizarCards(cheques);
      if (cheques.length === 0) {
        document.getElementById('emptyState').innerHTML = `<div class="empty-state"><div class="icon">🧾</div>Nenhum cheque encontrado.</div>`;
      } else {
        document.getElementById('emptyState').innerHTML = '';
      }
    } catch (err) { mostrarToast(err.message, 'error'); }
  }

  function renderizarTabela(cheques) {
    const tbody = document.getElementById('tabelaCheques');
    if (cheques.length === 0) { tbody.innerHTML = ''; return; }

    tbody.innerHTML = cheques.map(ch => `
      <tr class="status-${ch.status}" data-id="${ch.id}">
        <td><strong>${ch.cliente_nome}</strong></td>
        <td class="value-mask">${formatarMoeda(ch.valor)}</td>
        <td class="value-mask">${formatarMoeda(ch.valor_liquido)}</td>
        <td>${formatarData(ch.data_vencimento)}</td>
        <td>${badgeStatus(ch.status)}</td>
        <td>
          <div class="row-actions">
            ${ch.status !== 'pago' ? `<button class="btn btn-icon" title="Marcar como pago" data-acao="pagar" data-id="${ch.id}">✅</button>` : ''}
            <a class="btn btn-icon" title="Cobrar via WhatsApp" target="_blank" href="${gerarLinkWhatsApp(ch.cliente_telefone, montarMensagemCobranca(ch))}">📱</a>
            <button class="btn btn-icon" title="Editar" data-acao="editar" data-id="${ch.id}">✏️</button>
            <button class="btn btn-icon" title="Excluir" data-acao="excluir" data-id="${ch.id}">🗑️</button>
          </div>
        </td>
      </tr>
    `).join('');

    tbody.querySelectorAll('button[data-acao]').forEach(btn => {
      btn.addEventListener('click', (e) => { e.stopPropagation(); handleAcaoTabela(btn.dataset.acao, btn.dataset.id); });
    });
    tbody.querySelectorAll('a[data-acao], a.btn-icon').forEach(a => {
      a.addEventListener('click', (e) => e.stopPropagation());
    });
    tbody.querySelectorAll('tr[data-id]').forEach(tr => {
      tr.addEventListener('click', () => abrirModalDetalhes(tr.dataset.id));
    });
  }

  function renderizarCards(cheques) {
    const wrap = document.getElementById('chequesCards');
    if (cheques.length === 0) { wrap.innerHTML = ''; return; }

    wrap.innerHTML = cheques.map(ch => `
      <div class="cheque-card status-${ch.status}" data-id="${ch.id}">
        <div class="cheque-card-top">
          <strong>${ch.cliente_nome}</strong>
          ${badgeStatus(ch.status)}
        </div>
        <div class="cheque-card-valor value-mask">${formatarMoeda(ch.valor_liquido)}</div>
        <div class="cheque-card-sub">Face: <span class="value-mask">${formatarMoeda(ch.valor)}</span></div>
<div class="cheque-card-venc">
    📅 Vence em ${formatarData(ch.data_vencimento)}

    ${
        ch.status === 'atrasado'
        ? `<div class="juros-atualizado">
                + ${formatarMoeda(ch.valor_com_juros || ch.valor)}
           </div>`
        : ''
    }

</div>
        <div class="cheque-card-actions">
          ${ch.status !== 'pago' ? `<button class="btn btn-icon" title="Marcar como pago" data-acao="pagar" data-id="${ch.id}">✅</button>` : ''}
          <a class="btn btn-icon" title="Cobrar via WhatsApp" target="_blank" href="${gerarLinkWhatsApp(ch.cliente_telefone, montarMensagemCobranca(ch))}">📱</a>
          <button class="btn btn-icon" title="Editar" data-acao="editar" data-id="${ch.id}">✏️</button>
          <button class="btn btn-icon" title="Excluir" data-acao="excluir" data-id="${ch.id}">🗑️</button>
        </div>
      </div>
    `).join('');

    wrap.querySelectorAll('button[data-acao]').forEach(btn => {
      btn.addEventListener('click', (e) => { e.stopPropagation(); handleAcaoTabela(btn.dataset.acao, btn.dataset.id); });
    });
    wrap.querySelectorAll('.cheque-card a').forEach(a => {
      a.addEventListener('click', (e) => e.stopPropagation());
    });
    wrap.querySelectorAll('.cheque-card[data-id]').forEach(card => {
      card.addEventListener('click', () => abrirModalDetalhes(card.dataset.id));
    });
  }

  // ---------- Alternância Tabela / Cards ----------
  document.querySelectorAll('.view-toggle-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      viewAtual = btn.dataset.view;
      document.querySelectorAll('.view-toggle-btn').forEach(b => b.classList.remove('active'));
      btn.classList.add('active');
      document.getElementById('tabelaWrap').style.display = viewAtual === 'tabela' ? 'block' : 'none';
      document.getElementById('chequesCards').style.display = viewAtual === 'cards' ? 'grid' : 'none';
    });
  });

  // ---------- Modal de detalhes ----------
  const modalDetalhes = document.getElementById('modalDetalhes');
  let chequeDetalhesAtual = null;

  function abrirModalDetalhes(id) {
    const ch = chequesCache.find(c => String(c.id) === String(id));
    if (!ch) return;
    chequeDetalhesAtual = ch;
    document.getElementById('detalhesConteudo').innerHTML = `
      <div class="field full"><label>Cliente</label><div>${ch.cliente_nome}</div></div>
      <div class="field"><label>Status</label><div>${badgeStatus(ch.status)}</div></div>
      <div class="field"><label>Número do cheque</label><div>${ch.numero_cheque || '-'}</div></div>
      <div class="field"><label>Valor de face</label><div>${formatarMoeda(ch.valor)}</div></div>
      <div class="field"><label>Valor líquido</label><div>${formatarMoeda(ch.valor_liquido)}</div></div>
      <div class="field"><label>Taxa de juros</label><div>${ch.taxa_juros}% a.m.</div></div>
      <div class="field"><label>Data de emissão</label><div>${formatarData(ch.data_emissao)}</div></div>
      <div class="field"><label>Data de vencimento</label><div>${formatarData(ch.data_vencimento)}</div></div>
      <div class="field full"><label>Observações</label><div>${ch.observacoes || '-'}</div></div>
    `;
    modalDetalhes.classList.add('show');
  }

  document.getElementById('fecharModalDetalhes').addEventListener('click', () => modalDetalhes.classList.remove('show'));
  document.getElementById('fecharDetalhesBtn').addEventListener('click', () => modalDetalhes.classList.remove('show'));
  document.getElementById('editarDaDetalhesBtn').addEventListener('click', () => {
    modalDetalhes.classList.remove('show');
    if (chequeDetalhesAtual) abrirModalEdicao(chequeDetalhesAtual);
  });
  modalDetalhes.addEventListener('click', (e) => { if (e.target === modalDetalhes) modalDetalhes.classList.remove('show'); });

  async function handleAcaoTabela(acao, id) {
    if (acao === 'pagar') {
      if (!confirm('Confirmar recebimento deste cheque?')) return;
      try {
        await api.patch(`/cheques/${id}/status`, { status: 'pago' });
        mostrarToast('Cheque marcado como pago!');
        carregarCheques();
      } catch (err) { mostrarToast(err.message, 'error'); }
    }
    if (acao === 'excluir') {
      if (!confirm('Tem certeza que deseja excluir este cheque?')) return;
      try {
        await api.delete(`/cheques/${id}`);
        mostrarToast('Cheque removido.');
        carregarCheques();
      } catch (err) { mostrarToast(err.message, 'error'); }
    }
    if (acao === 'editar') {
      const ch = chequesCache.find(c => String(c.id) === String(id));
      abrirModalEdicao(ch);
    }
  }

  document.getElementById('btnFiltrar').addEventListener('click', carregarCheques);
  document.getElementById('btnLimpar').addEventListener('click', () => {
    document.getElementById('fBusca').value = '';
    document.getElementById('fStatus').value = '';
    document.getElementById('fInicio').value = '';
    document.getElementById('fFim').value = '';
    carregarCheques();
  });
  document.getElementById('fBusca').addEventListener('keyup', (e) => { if (e.key === 'Enter') carregarCheques(); });

  // ---------- Modal cadastro/edição ----------
  const modal = document.getElementById('modalCheque');
  const form = document.getElementById('formCheque');

  function abrirModalNovo() {
    form.reset();
    document.getElementById('chequeId').value = '';
    document.getElementById('modalTitulo').textContent = 'Novo Cheque';
    document.getElementById('calcPreview').style.display = 'none';
    modal.classList.add('show');
  }

  function abrirModalEdicao(ch) {
    form.reset();
    document.getElementById('chequeId').value = ch.id;
    document.getElementById('modalTitulo').textContent = 'Editar Cheque';
    document.getElementById('cliente_id').value = ch.cliente_id;
    document.getElementById('numero_cheque').value = ch.numero_cheque || '';
    document.getElementById('valor').value = ch.valor;
    document.getElementById('taxa_juros').value = ch.taxa_juros;
    document.getElementById('data_emissao').value = ch.data_emissao.slice(0,10);
    document.getElementById('data_vencimento').value = ch.data_vencimento.slice(0,10);
    document.getElementById('observacoes').value = ch.observacoes || '';
    document.getElementById('calcPreview').style.display = 'none';
    modal.classList.add('show');
  }

  document.getElementById('btnNovo').addEventListener('click', abrirModalNovo);
  document.getElementById('fecharModal').addEventListener('click', () => modal.classList.remove('show'));
  document.getElementById('cancelarModal').addEventListener('click', () => modal.classList.remove('show'));

  // Recalcula preview ao alterar campos relevantes
  ['valor', 'taxa_juros', 'data_emissao', 'data_vencimento'].forEach(id => {
    document.getElementById(id).addEventListener('input', atualizarPreviewCalculo);
  });

  async function atualizarPreviewCalculo() {
    const valor = document.getElementById('valor').value;
    const taxa = document.getElementById('taxa_juros').value;
    const emissao = document.getElementById('data_emissao').value;
    const vencimento = document.getElementById('data_vencimento').value;
    if (!valor || !taxa || !emissao || !vencimento) return;

    try {
      const r = await api.post('/cheques/simular', { valor, taxa_juros: taxa, data_emissao: emissao, data_vencimento: vencimento });
      document.getElementById('calcDesconto').textContent = formatarMoeda(r.desconto);
      document.getElementById('calcLiquido').textContent = formatarMoeda(r.valorLiquido);
      document.getElementById('calcPrazo').textContent = `${r.dias} dias`;
      document.getElementById('calcPreview').style.display = 'grid';
    } catch (err) { /* silencioso durante digitação */ }
  }

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('chequeId').value;
    const payload = {
      cliente_id: document.getElementById('cliente_id').value,
      numero_cheque: document.getElementById('numero_cheque').value,
      valor: document.getElementById('valor').value,
      taxa_juros: document.getElementById('taxa_juros').value,
      data_emissao: document.getElementById('data_emissao').value,
      data_vencimento: document.getElementById('data_vencimento').value,
      observacoes: document.getElementById('observacoes').value,
    };

    try {
      if (id) {
        await api.put(`/cheques/${id}`, payload);
        mostrarToast('Cheque atualizado com sucesso!');
      } else {
        await api.post('/cheques', payload);
        mostrarToast('Cheque cadastrado com sucesso!');
      }
      modal.classList.remove('show');
      carregarCheques();
    } catch (err) { mostrarToast(err.message, 'error'); }
  });

  // ---------- Modal de simulação rápida ----------
  const modalSim = document.getElementById('modalSimular');
  document.getElementById('btnSimular').addEventListener('click', () => {
    document.getElementById('formSimular').reset();
    document.getElementById('simResultado').style.display = 'none';
    modalSim.classList.add('show');
  });
  document.getElementById('fecharModalSim').addEventListener('click', () => modalSim.classList.remove('show'));

  document.getElementById('formSimular').addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      const r = await api.post('/cheques/simular', {
        valor: document.getElementById('sValor').value,
        taxa_juros: document.getElementById('sTaxa').value,
        data_emissao: document.getElementById('sEmissao').value,
        data_vencimento: document.getElementById('sVencimento').value,
      });
      document.getElementById('simDesconto').textContent = formatarMoeda(r.desconto);
      document.getElementById('simLiquido').textContent = formatarMoeda(r.valorLiquido);
      document.getElementById('simPrazo').textContent = `${r.dias} dias`;
      document.getElementById('simResultado').style.display = 'grid';
    } catch (err) { mostrarToast(err.message, 'error'); }
  });

  [modal, modalSim].forEach(m => {
    m.addEventListener('click', (e) => { if (e.target === m) m.classList.remove('show'); });
  });
})();