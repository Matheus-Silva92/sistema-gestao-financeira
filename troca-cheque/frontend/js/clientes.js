(async function () {
  const user = iniciarLayout();
  if (!user) return;

  let clientes = [];
  await carregarClientes();

  async function carregarClientes() {
    try {
      const busca = document.getElementById('fBusca').value.trim();
      const params = busca ? `?busca=${encodeURIComponent(busca)}` : '';
      clientes = await api.get(`/clientes${params}`);
      renderizarTabela();
    } catch (err) { mostrarToast(err.message, 'error'); }
  }

  function renderizarTabela() {
    const tbody = document.getElementById('tabelaClientes');
    const empty = document.getElementById('emptyState');

    if (clientes.length === 0) {
      tbody.innerHTML = '';
      empty.innerHTML = `<div class="empty-state"><div class="icon">👥</div>Nenhum cliente cadastrado ainda.</div>`;
      return;
    }
    empty.innerHTML = '';

    tbody.innerHTML = clientes.map(cl => `
      <tr>
        <td><strong>${cl.nome}</strong></td>
        <td>${cl.cpf_cnpj || '-'}</td>
        <td>${cl.telefone || '-'}</td>
        <td>${cl.email || '-'}</td>
        <td>
          <div class="row-actions">
            ${cl.telefone ? `<a class="btn btn-icon" title="WhatsApp" target="_blank" href="${gerarLinkWhatsApp(cl.telefone, 'Olá, ' + cl.nome + '! Tudo bem?')}">📱</a>` : ''}
            <button class="btn btn-icon" title="Editar" data-acao="editar" data-id="${cl.id}">✏️</button>
            <button class="btn btn-icon" title="Excluir" data-acao="excluir" data-id="${cl.id}">🗑️</button>
          </div>
        </td>
      </tr>
    `).join('');

    tbody.querySelectorAll('button[data-acao]').forEach(btn => {
      btn.addEventListener('click', () => handleAcao(btn.dataset.acao, btn.dataset.id));
    });
  }

  async function handleAcao(acao, id) {
    if (acao === 'excluir') {
      if (!confirm('Excluir este cliente? Cheques vinculados impedem a exclusão.')) return;
      try {
        await api.delete(`/clientes/${id}`);
        mostrarToast('Cliente removido.');
        carregarClientes();
      } catch (err) { mostrarToast(err.message, 'error'); }
    }
    if (acao === 'editar') {
      const cl = clientes.find(c => String(c.id) === String(id));
      abrirModalEdicao(cl);
    }
  }

  document.getElementById('btnFiltrar').addEventListener('click', carregarClientes);
  document.getElementById('fBusca').addEventListener('keyup', (e) => { if (e.key === 'Enter') carregarClientes(); });

  const modal = document.getElementById('modalCliente');
  const form = document.getElementById('formCliente');

  document.getElementById('btnNovo').addEventListener('click', () => {
    form.reset();
    document.getElementById('clienteId').value = '';
    document.getElementById('modalTitulo').textContent = 'Novo Cliente';
    modal.classList.add('show');
  });

  function abrirModalEdicao(cl) {
    form.reset();
    document.getElementById('clienteId').value = cl.id;
    document.getElementById('modalTitulo').textContent = 'Editar Cliente';
    document.getElementById('nome').value = cl.nome;
    document.getElementById('cpf_cnpj').value = cl.cpf_cnpj || '';
    document.getElementById('telefone').value = cl.telefone || '';
    document.getElementById('email').value = cl.email || '';
    document.getElementById('observacoes').value = cl.observacoes || '';
    modal.classList.add('show');
  }

  document.getElementById('fecharModal').addEventListener('click', () => modal.classList.remove('show'));
  document.getElementById('cancelarModal').addEventListener('click', () => modal.classList.remove('show'));
  modal.addEventListener('click', (e) => { if (e.target === modal) modal.classList.remove('show'); });

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('clienteId').value;
    const payload = {
      nome: document.getElementById('nome').value,
      cpf_cnpj: document.getElementById('cpf_cnpj').value,
      telefone: document.getElementById('telefone').value,
      email: document.getElementById('email').value,
      observacoes: document.getElementById('observacoes').value,
    };
    try {
      if (id) {
        await api.put(`/clientes/${id}`, payload);
        mostrarToast('Cliente atualizado!');
      } else {
        await api.post('/clientes', payload);
        mostrarToast('Cliente cadastrado!');
      }
      modal.classList.remove('show');
      carregarClientes();
    } catch (err) { mostrarToast(err.message, 'error'); }
  });
})();
