const API = 'https://fluxo.unicservicos.online/api';
let clientesCache = [];
let chartTipo;

// Exige sessão ativa antes de carregar qualquer dado do sistema.
Auth.exigirLogin();

function moeda(v) {
  return Number(v || 0).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' });
}

// Envolve um valor monetário já formatado em um span "sensível", que pode ser
// escondido pelo modo discreto (ver alternarModoDiscreto()).
function moedaDiscreta(v) {
  return `<span class="valor-sensivel">${moeda(v)}</span>`;
}

// ---------- MODO DISCRETO ----------
function alternarModoDiscreto(forcar) {
  const ativo = typeof forcar === 'boolean' ? forcar : !document.body.classList.contains('discreet-mode');
  document.body.classList.toggle('discreet-mode', ativo);
  localStorage.setItem('modoDiscreto', ativo ? '1' : '0');
  const icone = document.getElementById('icModoDiscreto');
  const btn = document.getElementById('btnModoDiscreto');
  if (icone) icone.innerHTML = `<use href="#${ativo ? 'ic-eye-off' : 'ic-eye'}"/>`;
  if (btn) btn.classList.toggle('active', ativo);
}
(function initModoDiscreto() {
  if (localStorage.getItem('modoDiscreto') === '1') {
    document.addEventListener('DOMContentLoaded', () => alternarModoDiscreto(true));
  }
})();

// ---------- CALENDÁRIO DE VENCIMENTOS ----------
// Estado (mês/ano exibido e configuração) de cada instância de calendário na tela.
const calendarioState = {};

// Soma "meses" meses preservando o dia do mês original, com clamp para o
// último dia do mês quando ele não existir (ex: 31/01 + 1 mês -> 28 ou
// 29/02, nunca 03/03) — mesma regra usada no backend (calculoService.js).
function _somarMeses(ano, mes, dia, meses) {
  const totalMeses = (mes - 1) + meses;
  const anoDestino = ano + Math.floor(totalMeses / 12);
  const mesDestino = (((totalMeses % 12) + 12) % 12) + 1;
  const ultimoDiaDoMes = new Date(Date.UTC(anoDestino, mesDestino, 0)).getUTCDate();
  const diaFinal = dia > ultimoDiaDoMes ? ultimoDiaDoMes : dia;
  return new Date(Date.UTC(anoDestino, mesDestino - 1, diaFinal));
}

// Calcula as datas de vencimento (MESMA regra usada no backend, ver
// calculoService.js -> gerarParcelas) apenas para pré-visualização no front,
// antes de a operação ser salva. Código de intervalo:
//   7  -> semanal:   soma real de 7 em 7 dias.
//   15 -> quinzenal: soma real de 14 em 14 dias (NÃO 15).
//   30 -> mensal:    mesmo dia do mês (NÃO "+30 dias corridos").
function calcularDatasVencimento(dataInicialStr, intervaloDias, numeroParcelas) {
  if (!dataInicialStr || !numeroParcelas) return [];
  const [ano, mes, dia] = dataInicialStr.slice(0, 10).split('-').map(Number);
  if (!ano || !mes || !dia) return [];
  const intervalo = Number(intervaloDias);
  const passoDiasReal = intervalo === 15 ? 14 : intervalo;
  const base = new Date(Date.UTC(ano, mes - 1, dia));
  const datas = [];
  for (let i = 0; i < numeroParcelas; i++) {
    let d;
    if (intervalo === 30) {
      d = _somarMeses(ano, mes, dia, i);
    } else {
      d = new Date(base.getTime());
      d.setUTCDate(d.getUTCDate() + passoDiasReal * i);
    }
    datas.push(d.toISOString().slice(0, 10));
  }
  return datas;
}

// getDatas() deve retornar [{ data: 'YYYY-MM-DD', status: 'pendente'|'pago'|'atrasado' }]
function renderCalendario(containerId, getDatas, mesInicialStr) {
  if (!calendarioState[containerId]) {
    const base = mesInicialStr ? new Date(`${mesInicialStr}-01T00:00:00`) : new Date();
    calendarioState[containerId] = { ano: base.getFullYear(), mes: base.getMonth() };
  }
  calendarioState[containerId].getDatas = getDatas;
  desenharCalendario(containerId);
}

// Reposiciona o calendário no mês da 1ª data disponível (usado ao trocar dados no form).
function irParaMesDaPrimeiraData(containerId, dataStr) {
  if (!dataStr || !calendarioState[containerId]) return;
  const base = new Date(`${dataStr.slice(0, 10)}T00:00:00`);
  calendarioState[containerId].ano = base.getFullYear();
  calendarioState[containerId].mes = base.getMonth();
}

function mudarMesCalendario(containerId, delta) {
  const st = calendarioState[containerId];
  if (!st) return;
  st.mes += delta;
  if (st.mes < 0) { st.mes = 11; st.ano--; }
  if (st.mes > 11) { st.mes = 0; st.ano++; }
  desenharCalendario(containerId);
}

function desenharCalendario(containerId) {
  const container = document.getElementById(containerId);
  const st = calendarioState[containerId];
  if (!container || !st) return;

  const datas = (st.getDatas ? st.getDatas() : []) || [];
  const mapa = {};
  datas.forEach(d => { mapa[d.data] = d.status || 'pendente'; });

  const nomesMes = ['Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro'];
  const { ano, mes } = st;
  const primeiroDiaSemana = new Date(ano, mes, 1).getDay();
  const diasNoMes = new Date(ano, mes + 1, 0).getDate();
  const hojeStr = new Date().toISOString().slice(0, 10);

  let celulas = '';
  for (let i = 0; i < primeiroDiaSemana; i++) celulas += `<span class="cal-day cal-vazio"></span>`;
  for (let dia = 1; dia <= diasNoMes; dia++) {
    const dataStr = `${ano}-${String(mes + 1).padStart(2, '0')}-${String(dia).padStart(2, '0')}`;
    const status = mapa[dataStr];
    const classes = ['cal-day'];
    if (status) classes.push('cal-marcado', `cal-${status}`);
    if (dataStr === hojeStr) classes.push('cal-hoje');
    celulas += `<span class="${classes.join(' ')}">${dia}</span>`;
  }

  container.innerHTML = `
    <div class="cal-header">
      <button type="button" class="cal-nav" onclick="mudarMesCalendario('${containerId}', -1)"><svg class="icon icon-sm"><use href="#ic-chevron-left"/></svg></button>
      <span class="cal-titulo">${nomesMes[mes]} de ${ano}</span>
      <button type="button" class="cal-nav" onclick="mudarMesCalendario('${containerId}', 1)"><svg class="icon icon-sm"><use href="#ic-chevron-right"/></svg></button>
    </div>
    <div class="cal-grid cal-weekdays"><span>D</span><span>S</span><span>T</span><span>Q</span><span>Q</span><span>S</span><span>S</span></div>
    <div class="cal-grid">${celulas}</div>
    <div class="cal-legend">
      <span><i class="cal-dot cal-dot-pendente"></i>Vencimento previsto</span>
      <span><i class="cal-dot cal-dot-pago"></i>Pago</span>
      <span><i class="cal-dot cal-dot-atrasado"></i>Atrasado</span>
    </div>`;
}

function linkWhatsapp(telefone, nome, valor, dataVencimento) {
  const digitos = String(telefone || '').replace(/\D/g, '');
  const numero = digitos.length >= 10 ? (digitos.startsWith('55') ? digitos : `55${digitos}`) : '';
  const dataFmt = dataVencimento ? new Date(dataVencimento).toLocaleDateString('pt-BR') : '';
  const mensagem = `Olá ${nome || ''}, tudo bem? Passando para lembrar sobre a parcela de ${moeda(valor)} com vencimento em ${dataFmt}. Podemos combinar o pagamento?`;
  return `https://wa.me/${numero}?text=${encodeURIComponent(mensagem)}`;
}

function toast(msg) {
  const t = document.getElementById('toast');
  t.textContent = msg;
  t.classList.add('show');
  setTimeout(() => t.classList.remove('show'), 2500);
}

async function api(path, options = {}) {
  const token = Auth.getToken();
  const res = await fetch(`${API}${path}`, {
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {})
    },
    ...options
  });
  if (res.status === 401) {
    Auth.limparSessao();
    window.location.href = 'login.html';
    return new Promise(() => {});
  }
  if (!res.ok) {
    const erro = await res.json().catch(() => ({ erro: 'Erro na requisição' }));
    throw new Error(erro.erro || 'Erro na requisição');
  }
  return res.json();
}

document.querySelectorAll('.nav-item').forEach(btn => {
  btn.addEventListener('click', () => {
    document.querySelectorAll('.nav-item').forEach(b => b.classList.remove('active'));
    document.querySelectorAll('.page').forEach(p => p.classList.remove('active'));
    btn.classList.add('active');
    const page = btn.dataset.page;
    document.getElementById(`page-${page}`).classList.add('active');
    document.getElementById('pageTitle').textContent = btn.querySelector('.nav-label').textContent;
    document.getElementById('sidebar').classList.remove('open');
    document.getElementById('sidebarBackdrop').classList.remove('open');
    carregarPagina(page);
  });
});

document.getElementById('menuToggle').addEventListener('click', () => {
  document.getElementById('sidebar').classList.toggle('open');
  document.getElementById('sidebarBackdrop').classList.toggle('open');
});

document.getElementById('sidebarBackdrop').addEventListener('click', () => {
  document.getElementById('sidebar').classList.remove('open');
  document.getElementById('sidebarBackdrop').classList.remove('open');
});

function carregarPagina(page) {
  if (page === 'dashboard') carregarDashboard();
  if (page === 'clientes') carregarClientes();
  if (page === 'operacoes') carregarOperacoes();
  if (page === 'parcelas') carregarParcelas();
  if (page === 'agenda') carregarAgenda();
}

// ---------- DASHBOARD ----------
async function carregarDashboard() {
  try {
    const r = await api('/dashboard/resumo');
    document.getElementById('kpi-receber').textContent = moeda(r.total_a_receber);
    document.getElementById('kpi-recebido').textContent = moeda(r.recebido_mes);
    document.getElementById('kpi-atraso').textContent = moeda(r.em_atraso);
    document.getElementById('kpi-hoje').textContent = moeda(r.vencendo_hoje.total);
    document.getElementById('kpi-7dias').textContent = moeda(r.proximos_7_dias.total);
    document.getElementById('kpi-lucro').textContent = moeda(r.lucro_mensal);
    document.getElementById('kpi-inad').textContent = r.inadimplencia_percentual + '%';
    document.getElementById('kpi-emprestado').textContent = moeda(r.total_emprestado);

    const tipo = await api('/dashboard/grafico-tipo');
    desenharGraficos(tipo);

    const totalClientes = await api('/dashboard/total-clientes');
    document.getElementById('kpi-clientes').textContent = totalClientes.total;

    const topDevedores = await api('/dashboard/top-devedores');
    document.querySelector('#tabelaTopDevedores tbody').innerHTML = topDevedores.length
      ? topDevedores.map(c => `
        <tr>
          <td>${c.nome}</td>
          <td>${c.total_operacoes}</td>
          <td>${c.parcelas_pendentes}</td>
          <td class="mono neg">${moeda(c.valor_devido)}</td>
        </tr>`).join('')
      : '<tr><td colspan="4">Nenhum cliente com dívida em aberto</td></tr>';

    const topAtrasados = await api('/dashboard/top-atrasados');
    document.querySelector('#tabelaTopAtrasados tbody').innerHTML = topAtrasados.length
      ? topAtrasados.map(c => `
        <tr>
          <td>${c.nome}</td>
          <td>${formatarTipo(c.tipo)}</td>
          <td>${c.parcelas_atrasadas}</td>
          <td class="mono neg">${moeda(c.valor_atrasado)}</td>
          <td class="mono pos">${c.juros_atraso > 0 ? '+' + moeda(c.juros_atraso) : '-'}</td>
        </tr>`).join('')
      : '<tr><td colspan="5">Nenhum cliente com parcelas atrasadas</td></tr>';

    const contasVencidas = await api('/dashboard/contas-vencidas');
    document.querySelector('#tabelaContasVencidas tbody').innerHTML = contasVencidas.length
      ? contasVencidas.map(p => `
        <tr>
          <td>${p.cliente_nome}</td>
          <td class="mono neg">${moeda(p.valor)}</td>
          <td class="mono pos">${p.juros_atraso > 0 ? '+' + moeda(p.juros_atraso) : '-'}</td>
          <td>${new Date(p.data_vencimento).toLocaleDateString('pt-BR')} <span class="dias-atraso">(${p.dias_atraso}d)</span></td>
          <td><a class="btn btn-whatsapp btn-sm" target="_blank" rel="noopener" href="${linkWhatsapp(p.telefone, p.cliente_nome, p.valor_atualizado, p.data_vencimento)}"><svg class="icon icon-sm"><use href="#ic-chat"/></svg> Cobrar</a></td>
        </tr>`).join('')
      : '<tr><td colspan="5">Nenhuma conta vencida</td></tr>';

    const contasAVencer = await api('/dashboard/contas-a-vencer');
    document.querySelector('#tabelaContasAVencer tbody').innerHTML = contasAVencer.length
      ? contasAVencer.map(p => `
        <tr>
          <td>${p.cliente_nome}</td>
          <td class="mono">${moeda(p.valor)}</td>
          <td>${new Date(p.data_vencimento).toLocaleDateString('pt-BR')}</td>
          <td><a class="btn btn-whatsapp btn-sm" target="_blank" rel="noopener" href="${linkWhatsapp(p.telefone, p.cliente_nome, p.valor, p.data_vencimento)}"><svg class="icon icon-sm"><use href="#ic-chat"/></svg> Cobrar</a></td>
        </tr>`).join('')
      : '<tr><td colspan="4">Nenhuma conta a vencer nos próximos 7 dias</td></tr>';

    const contasHoje = await api('/dashboard/contas-hoje');
    document.querySelector('#tabelaContasHoje tbody').innerHTML = contasHoje.length
      ? contasHoje.map(p => `
        <tr>
          <td>${p.cliente_nome}</td>
          <td class="mono">${moeda(p.valor)}</td>
          <td><a class="btn btn-whatsapp btn-sm" target="_blank" rel="noopener" href="${linkWhatsapp(p.telefone, p.cliente_nome, p.valor, p.data_vencimento)}"><svg class="icon icon-sm"><use href="#ic-chat"/></svg> Cobrar</a></td>
        </tr>`).join('')
      : '<tr><td colspan="3">Nenhuma conta vence hoje — tudo em dia</td></tr>';
  } catch (e) { toast(e.message); }
}

function desenharGraficos(tipo) {
  const ctx2 = document.getElementById('chartTipo');
  if (chartTipo) chartTipo.destroy();

  const cores = { emprestimo: '#0ea472', venda_parcelada: '#2b57e8', troca_cheque: '#dc2f52', outro: '#94a1b8' };
  const total = tipo.reduce((s, t) => s + Number(t.total || 0), 0);
  chartTipo = new Chart(ctx2, {
    type: 'doughnut',
    data: {
      labels: tipo.map(t => formatarTipo(t.tipo)),
      datasets: [{
        data: tipo.map(t => t.total),
        backgroundColor: tipo.map(t => cores[t.tipo] || '#94a1b8'),
        borderColor: '#ffffff',
        borderWidth: 3,
        hoverOffset: 6
      }]
    },
    options: {
      cutout: '68%',
      plugins: {
        legend: { position: 'bottom', labels: { usePointStyle: true, pointStyle: 'circle', color: '#5b6478', boxWidth: 8, padding: 16, font: { family: 'Inter', size: 12, weight: '600' } } },
        tooltip: {
          backgroundColor: '#101828',
          padding: 10,
          cornerRadius: 10,
          callbacks: {
            label: (item) => ` ${item.label}: ${moeda(item.parsed)} (${total ? Math.round(item.parsed / total * 100) : 0}%)`
          }
        }
      }
    }
  });
}

// ---------- CLIENTES ----------
async function carregarClientes() {
  try {
    clientesCache = await api('/clientes');
    renderClientes(clientesCache);
    preencherSelectClientes();
  } catch (e) { toast(e.message); }
}

function renderClientes(lista) {
  const tbody = document.querySelector('#tabelaClientes tbody');
  const statusInfo = {
    em_dia: { classe: 'status-verde', label: 'Em dia' },
    atrasado: { classe: 'status-vermelho', label: 'Parcela atrasada' },
    neutro: { classe: 'status-neutro', label: 'Sem operação ativa' }
  };
  tbody.innerHTML = lista.map(c => {
    const info = statusInfo[c.status_financeiro] || statusInfo.neutro;
    return `
    <tr>
      <td><span class="status-dot-cliente ${info.classe}" title="${info.label}"></span><span class="status-texto-cliente">${info.label}</span></td>
      <td>${c.nome}</td>
      <td>${c.cpf || '-'}</td>
      <td>${c.telefone || '-'}</td>
      <td class="mono">${c.total_operacoes || 0}</td>
      <td>
        <button class="btn btn-secondary btn-sm" onclick="editarCliente(${c.id})">Editar</button>
        <button class="btn btn-danger btn-sm" onclick="excluirCliente(${c.id})">Excluir</button>
      </td>
    </tr>`;
  }).join('');
}

document.getElementById('buscaCliente').addEventListener('input', e => {
  const termo = e.target.value.toLowerCase();
  renderClientes(clientesCache.filter(c => c.nome.toLowerCase().includes(termo)));
});

function preencherSelectClientes() {
  const sel = document.getElementById('opCliente');
  sel.innerHTML = clientesCache.map(c => `<option value="${c.id}">${c.nome}</option>`).join('');
}

function abrirModalCliente() {
  document.getElementById('formCliente').reset();
  document.getElementById('clienteId').value = '';
  abrirModal('modalCliente');
}

async function editarCliente(id) {
  const c = clientesCache.find(x => x.id === id);
  document.getElementById('clienteId').value = c.id;
  document.getElementById('clienteNome').value = c.nome;
  document.getElementById('clienteCpf').value = c.cpf || '';
  document.getElementById('clienteTelefone').value = c.telefone || '';
  document.getElementById('clienteEmail').value = c.email || '';
  document.getElementById('clienteEndereco').value = c.endereco || '';
  document.getElementById('clienteObs').value = c.observacoes || '';
  abrirModal('modalCliente');
}

async function excluirCliente(id) {
  if (!confirm('Excluir este cliente e todas as operações vinculadas?')) return;
  try {
    await api(`/clientes/${id}`, { method: 'DELETE' });
    toast('Cliente excluído');
    carregarClientes();
  } catch (e) { toast(e.message); }
}

document.getElementById('formCliente').addEventListener('submit', async e => {
  e.preventDefault();
  const id = document.getElementById('clienteId').value;
  const dados = {
    nome: document.getElementById('clienteNome').value,
    cpf: document.getElementById('clienteCpf').value,
    telefone: document.getElementById('clienteTelefone').value,
    email: document.getElementById('clienteEmail').value,
    endereco: document.getElementById('clienteEndereco').value,
    observacoes: document.getElementById('clienteObs').value
  };
  try {
    if (id) await api(`/clientes/${id}`, { method: 'PUT', body: JSON.stringify(dados) });
    else await api('/clientes', { method: 'POST', body: JSON.stringify(dados) });
    toast('Cliente salvo com sucesso');
    fecharModal();
    carregarClientes();
  } catch (e) { toast(e.message); }
});

// ---------- OPERAÇÕES ----------
let operacoesCache = [];
let viewModeOperacoes = 'cards';
let operacaoDetalheAtual = null;
let editandoOperacao = false;

async function carregarOperacoes() {
  try {
    operacoesCache = await api('/operacoes');
    renderOperacoes();
  } catch (e) { toast(e.message); }
}

function mudarVisualizacao(modo) {
  viewModeOperacoes = modo;
  document.getElementById('btnViewCards').classList.toggle('active', modo === 'cards');
  document.getElementById('btnViewTable').classList.toggle('active', modo === 'table');
  document.getElementById('operacoesCards').style.display = modo === 'cards' ? 'grid' : 'none';
  document.getElementById('operacoesTableWrap').style.display = modo === 'table' ? 'block' : 'none';
  renderOperacoes();
}

function ordenarOperacoes(lista) {
  const criterio = document.getElementById('ordenacaoOperacoes').value;
  const copia = [...lista];
  switch (criterio) {
    case 'cadastro_asc':
      return copia.sort((a, b) => new Date(a.created_at) - new Date(b.created_at));
    case 'pagamento_desc':
      return copia.sort((a, b) => new Date(b.ultima_data_pagamento || 0) - new Date(a.ultima_data_pagamento || 0));
    case 'pagamento_asc':
      return copia.sort((a, b) => {
        if (!a.ultima_data_pagamento) return 1;
        if (!b.ultima_data_pagamento) return -1;
        return new Date(a.ultima_data_pagamento) - new Date(b.ultima_data_pagamento);
      });
    case 'alfabetica':
      return copia.sort((a, b) => a.cliente_nome.localeCompare(b.cliente_nome, 'pt-BR'));
    case 'cadastro_desc':
    default:
      return copia.sort((a, b) => new Date(b.created_at) - new Date(a.created_at));
  }
}

document.getElementById('ordenacaoOperacoes').addEventListener('change', renderOperacoes);

function renderOperacoes() {
  const lista = ordenarOperacoes(operacoesCache);
  if (viewModeOperacoes === 'cards') renderOperacoesCards(lista);
  else renderOperacoesTable(lista);
}

function renderOperacoesCards(lista) {
  document.getElementById('operacoesCards').innerHTML = lista.map(o => `
    <div class="op-card" onclick="abrirDetalhesOperacao(${o.id})">
      <div class="op-card-top">
        <span class="op-card-cliente">${o.cliente_nome}</span>
        <span class="badge badge-${o.status === 'quitado' ? 'pago' : 'pendente'}">${o.status}</span>
      </div>
      <div class="op-card-tipo">${formatarTipo(o.tipo)}</div>
      <div class="op-card-valores"><span>${moeda(o.valor)}</span><span>${moeda(o.valor_total)}</span></div>
      <div class="op-card-parcelas">${o.numero_parcelas}x parcela(s)</div>
    </div>`).join('');
}

function renderOperacoesTable(lista) {
  document.querySelector('#tabelaOperacoes tbody').innerHTML = lista.map(o => `
    <tr style="cursor:pointer" onclick="abrirDetalhesOperacao(${o.id})">
      <td>${o.cliente_nome}</td>
      <td>${formatarTipo(o.tipo)}</td>
      <td class="mono">${moeda(o.valor)}</td>
      <td class="mono">${moeda(o.valor_total)}</td>
      <td>${o.numero_parcelas}x</td>
      <td><span class="badge badge-${o.status === 'quitado' ? 'pago' : 'pendente'}">${o.status}</span></td>
      <td><button class="btn btn-danger btn-sm" onclick="event.stopPropagation(); excluirOperacao(${o.id})">Excluir</button></td>
    </tr>`).join('');
}

// ---------- DETALHES DA OPERAÇÃO ----------
let parcelasOperacaoAtualCache = [];

async function abrirDetalhesOperacao(id) {
  const op = operacoesCache.find(o => o.id === id);
  if (!op) return;
  operacaoDetalheAtual = op;
  editandoOperacao = false;
  document.getElementById('formEditarOperacao').style.display = 'none';
  document.getElementById('opDetView').style.display = 'grid';
  document.getElementById('opDetViewCalendarioWrap').style.display = 'block';
  document.getElementById('btnEditarOp').innerHTML = '<svg class="icon icon-sm"><use href="#ic-edit"/></svg>Editar';

  document.getElementById('opDetView').innerHTML = `
    <div class="op-detail-item"><strong>Cliente</strong>${op.cliente_nome}</div>
    <div class="op-detail-item"><strong>Status</strong>${op.status}</div>
    <div class="op-detail-item"><strong>Tipo</strong>${formatarTipo(op.tipo)}</div>
    <div class="op-detail-item"><strong>Data Inicial</strong>${op.data_inicial ? new Date(op.data_inicial).toLocaleDateString('pt-BR') : '-'}</div>
    <div class="op-detail-item"><strong>Forma de cobrança</strong>${op.intervalo_dias || 30} em ${op.intervalo_dias || 30} dias</div>
    <div class="op-detail-item"><strong>Valor Original</strong>${moedaDiscreta(op.valor)}</div>
    <div class="op-detail-item"><strong>Valor Total</strong>${moedaDiscreta(op.valor_total)}</div>
    <div class="op-detail-item"><strong>Juros</strong>${op.juros}% (${op.tipo_juros || 'simples'})</div>
    <div class="op-detail-item"><strong>Multa</strong>${op.multa || 0}%</div>
    <div class="op-detail-item"><strong>Parcelas</strong>${op.numero_parcelas}x</div>
    <div class="op-detail-item"><strong>Descrição</strong>${op.descricao || '-'}</div>
  `;

  if (!clientesCache.length) await carregarClientes();
  document.getElementById('editOpCliente').innerHTML = clientesCache.map(c => `<option value="${c.id}">${c.nome}</option>`).join('');
  document.getElementById('editOpId').value = op.id;
  document.getElementById('editOpCliente').value = op.cliente_id;
  document.getElementById('editOpTipo').value = op.tipo;
  document.getElementById('editOpDescricao').value = op.descricao || '';
  document.getElementById('editOpValor').value = op.valor;
  document.getElementById('editOpJuros').value = op.juros;
  document.getElementById('editOpTipoJuros').value = op.tipo_juros || 'simples';
  document.getElementById('editOpMulta').value = op.multa || 0;
  document.getElementById('editOpStatus').value = op.status;
  document.getElementById('editOpData').value = op.data_inicial ? op.data_inicial.slice(0, 10) : '';
  document.getElementById('editOpIntervalo').value = String(op.intervalo_dias || 30);

  delete calendarioState['opDetCalendario'];
  delete calendarioState['editOpCalendario'];

  await carregarParcelasDaOperacao(op.id);

  // Vencimento padrão da "próxima parcela" no formulário de edição: a
  // primeira parcela ainda não paga (ou a data inicial, se todas pagas).
  const proximaPendente = parcelasOperacaoAtualCache.find(p => p.status !== 'pago');
  document.getElementById('editOpProximaData').value = proximaPendente
    ? proximaPendente.data_vencimento.slice(0, 10)
    : (op.data_inicial ? op.data_inicial.slice(0, 10) : '');

  atualizarCalendarioEdicao();
  abrirModal('modalDetalhesOperacao');
}

async function carregarParcelasDaOperacao(operacaoId) {
  try {
    const todas = await api('/parcelas');
    const parcelas = todas.filter(p => p.operacao_id === operacaoId);
    parcelasOperacaoAtualCache = parcelas;
    document.getElementById('opDetParcelas').innerHTML = parcelas.length
      ? parcelas.map(p => `
        <div class="op-parcela-row">
          <div class="op-parcela-info">
            <span>Parcela ${p.numero} — vence ${new Date(p.data_vencimento).toLocaleDateString('pt-BR')}</span>
            <span class="mono valor-sensivel">${moeda(p.valorAtualizado)}</span>
          </div>
          <div class="op-parcela-actions">
            <span class="badge badge-${p.status}">${p.status}</span>
            ${p.status !== 'pago' ? `<button class="btn btn-primary btn-sm" onclick="abrirPagamento(${p.id}, ${p.valorAtualizado})">Dar Baixa</button>` : ''}
          </div>
        </div>`).join('')
      : '<div class="agenda-item">Nenhuma parcela encontrada</div>';

    irParaMesDaPrimeiraData('opDetCalendario', parcelas[0] && parcelas[0].data_vencimento);
    renderCalendario('opDetCalendario', () =>
      parcelas.map(p => ({ data: p.data_vencimento.slice(0, 10), status: p.status })),
      parcelas[0] ? parcelas[0].data_vencimento.slice(0, 7) : undefined
    );
  } catch (e) { toast(e.message); }
}

function alternarEdicaoOperacao() {
  editandoOperacao = !editandoOperacao;
  document.getElementById('opDetView').style.display = editandoOperacao ? 'none' : 'grid';
  document.getElementById('opDetViewCalendarioWrap').style.display = editandoOperacao ? 'none' : 'block';
  document.getElementById('formEditarOperacao').style.display = editandoOperacao ? 'block' : 'none';
  document.getElementById('btnEditarOp').innerHTML = editandoOperacao
    ? '<svg class="icon icon-sm"><use href="#ic-eye"/></svg>Ver'
    : '<svg class="icon icon-sm"><use href="#ic-edit"/></svg>Editar';
  if (editandoOperacao) atualizarCalendarioEdicao();
}

// Recalcula, no front, quais datas as parcelas em aberto teriam com a nova
// data/intervalo informados pelo usuário — apenas para pré-visualização.
// As parcelas já pagas permanecem mostradas com sua data original.
function atualizarCalendarioEdicao() {
  const proximaData = document.getElementById('editOpProximaData').value;
  const intervalo = Number(document.getElementById('editOpIntervalo').value || 30);
  const pagas = parcelasOperacaoAtualCache.filter(p => p.status === 'pago');
  const naoPagas = parcelasOperacaoAtualCache.filter(p => p.status !== 'pago');
  const hojeStr = new Date().toISOString().slice(0, 10);

  irParaMesDaPrimeiraData('editOpCalendario', proximaData || (pagas[0] && pagas[0].data_vencimento));
  renderCalendario('editOpCalendario', () => {
    const datasPagas = pagas.map(p => ({ data: p.data_vencimento.slice(0, 10), status: 'pago' }));
    const novasDatas = calcularDatasVencimento(proximaData, intervalo, naoPagas.length || 0)
      .map(data => ({ data, status: data < hojeStr ? 'atrasado' : 'pendente' }));
    return [...datasPagas, ...novasDatas];
  }, proximaData ? proximaData.slice(0, 7) : undefined);
}

['editOpProximaData', 'editOpIntervalo'].forEach(id => {
  document.getElementById(id).addEventListener('input', atualizarCalendarioEdicao);
});

document.getElementById('formEditarOperacao').addEventListener('submit', async e => {
  e.preventDefault();
  const id = document.getElementById('editOpId').value;
  const dados = {
    cliente_id: document.getElementById('editOpCliente').value,
    tipo: document.getElementById('editOpTipo').value,
    descricao: document.getElementById('editOpDescricao').value,
    valor: document.getElementById('editOpValor').value,
    juros: document.getElementById('editOpJuros').value,
    tipo_juros: document.getElementById('editOpTipoJuros').value,
    multa: document.getElementById('editOpMulta').value,
    status: document.getElementById('editOpStatus').value,
    intervalo_dias: document.getElementById('editOpIntervalo').value,
    data_proxima_parcela: document.getElementById('editOpProximaData').value
  };
  try {
    await api(`/operacoes/${id}`, { method: 'PUT', body: JSON.stringify(dados) });
    toast('Operação atualizada');
    await carregarOperacoes();
    await abrirDetalhesOperacao(Number(id));
  } catch (e) { toast(e.message); }
});

async function excluirOperacaoDetalhe() {
  if (!operacaoDetalheAtual) return;
  if (!confirm('Excluir esta operação e suas parcelas?')) return;
  try {
    await api(`/operacoes/${operacaoDetalheAtual.id}`, { method: 'DELETE' });
    toast('Operação excluída');
    fecharModal();
    carregarOperacoes();
  } catch (e) { toast(e.message); }
}

function formatarTipo(t) {
  return { emprestimo: 'Empréstimo', venda_parcelada: 'Venda Parcelada', troca_cheque: 'Troca de Cheque', outro: 'Outro' }[t] || t;
}

async function excluirOperacao(id) {
  if (!confirm('Excluir esta operação e suas parcelas?')) return;
  try {
    await api(`/operacoes/${id}`, { method: 'DELETE' });
    toast('Operação excluída');
    carregarOperacoes();
  } catch (e) { toast(e.message); }
}

function abrirModalOperacao() {
  if (!clientesCache.length) carregarClientes();
  document.getElementById('formOperacao').reset();
  document.getElementById('opData').value = new Date().toISOString().slice(0, 10);
  document.getElementById('opIntervalo').value = '30';
  delete calendarioState['opCalendario'];
  abrirModal('modalOperacao');
  atualizarPreview();
}

['opValor', 'opJuros', 'opTipoJuros', 'opParcelas', 'opData', 'opIntervalo'].forEach(id => {
  document.getElementById(id).addEventListener('input', atualizarPreview);
});

function atualizarPreview() {
  const valor = Number(document.getElementById('opValor').value || 0);
  const juros = Number(document.getElementById('opJuros').value || 0);
  const tipoJuros = document.getElementById('opTipoJuros').value;
  const parcelas = Number(document.getElementById('opParcelas').value || 1);
  const dataInicial = document.getElementById('opData').value;
  const intervalo = Number(document.getElementById('opIntervalo').value || 30);
  let total;
  total = valor * (1 + juros / 100);
  const valorParcela = total / parcelas;
  document.getElementById('opPreview').textContent =
    `Valor total: ${moeda(total)}\nValor por parcela: ${moeda(valorParcela)}`;

  irParaMesDaPrimeiraData('opCalendario', dataInicial);
  renderCalendario('opCalendario', () =>
    calcularDatasVencimento(dataInicial, intervalo, parcelas).map(data => ({ data, status: 'pendente' })),
    dataInicial ? dataInicial.slice(0, 7) : undefined
  );
}

document.getElementById('formOperacao').addEventListener('submit', async e => {
  e.preventDefault();
  const dados = {
    cliente_id: document.getElementById('opCliente').value,
    tipo: document.getElementById('opTipo').value,
    descricao: document.getElementById('opDescricao').value,
    valor: document.getElementById('opValor').value,
    juros: document.getElementById('opJuros').value,
    tipo_juros: document.getElementById('opTipoJuros').value,
    multa: document.getElementById('opMulta').value,
    numero_parcelas: document.getElementById('opParcelas').value,
    intervalo_dias: document.getElementById('opIntervalo').value,
    data_inicial: document.getElementById('opData').value
  };
  try {
    await api('/operacoes', { method: 'POST', body: JSON.stringify(dados) });
    toast('Operação criada com sucesso');
    fecharModal();
    carregarOperacoes();
  } catch (e) { toast(e.message); }
});

// ---------- PARCELAS ----------
// Nesta aba não exibimos mais a lista direta de parcelas: mostramos um card
// por operação e, ao clicar, abrimos o modal profissional de detalhes
// (o mesmo modal usado na aba Operações) com todas as parcelas dentro.
let parcelasPorOperacaoCache = {};

async function carregarParcelas() {
  try {
    const [operacoes, parcelas] = await Promise.all([api('/operacoes'), api('/parcelas')]);
    operacoesCache = operacoes;
    parcelasPorOperacaoCache = {};
    parcelas.forEach(p => {
      if (!parcelasPorOperacaoCache[p.operacao_id]) parcelasPorOperacaoCache[p.operacao_id] = [];
      parcelasPorOperacaoCache[p.operacao_id].push(p);
    });
    renderParcelasCards();
  } catch (e) { toast(e.message); }
}

document.getElementById('filtroStatusParcela').addEventListener('change', renderParcelasCards);

function renderParcelasCards() {
  const filtro = document.getElementById('filtroStatusParcela').value;
  const grid = document.getElementById('parcelasCardsGrid');

  const operacoesFiltradas = operacoesCache.filter(o => {
    const parcelasDaOp = parcelasPorOperacaoCache[o.id] || [];
    if (!filtro) return parcelasDaOp.length > 0;
    return parcelasDaOp.some(p => p.status === filtro);
  });

  grid.innerHTML = operacoesFiltradas.length ? operacoesFiltradas.map(o => {
    const parcelasDaOp = parcelasPorOperacaoCache[o.id] || [];
    const atrasadas = parcelasDaOp.filter(p => p.status === 'atrasado').length;
    const pendentes = parcelasDaOp.filter(p => p.status === 'pendente').length;
    const pagas = parcelasDaOp.filter(p => p.status === 'pago').length;
    return `
    <div class="op-card" onclick="abrirDetalhesOperacao(${o.id})">
      <div class="op-card-top">
        <span class="op-card-cliente">${o.cliente_nome}</span>
        <span class="badge badge-${o.status === 'quitado' ? 'pago' : 'pendente'}">${o.status}</span>
      </div>
      <div class="op-card-tipo">${formatarTipo(o.tipo)}</div>
      <div class="op-card-valores"><span>${moeda(o.valor)}</span><span>${moeda(o.valor_total)}</span></div>
      <div class="op-parcelas-resumo">
        ${atrasadas ? `<span class="badge badge-atrasado">${atrasadas} atrasada(s)</span>` : ''}
        ${pendentes ? `<span class="badge badge-pendente">${pendentes} pendente(s)</span>` : ''}
        ${pagas ? `<span class="badge badge-pago">${pagas} paga(s)</span>` : ''}
      </div>
      <div class="op-card-parcelas">Clique para ver as parcelas</div>
    </div>`;
  }).join('') : '<div class="panel-empty">Nenhuma operação encontrada</div>';
}

function abrirPagamento(parcelaId, valor) {
  document.getElementById('pagParcelaId').value = parcelaId;
  document.getElementById('pagValor').value = valor;
  abrirModal('modalPagamento');
}

document.getElementById('formPagamento').addEventListener('submit', async e => {
  e.preventDefault();
  const id = document.getElementById('pagParcelaId').value;
  const dados = {
    valor_pago: document.getElementById('pagValor').value,
    forma_pagamento: document.getElementById('pagForma').value,
    observacao: document.getElementById('pagObs').value
  };
  try {
    await api(`/parcelas/${id}/pagar`, { method: 'PUT', body: JSON.stringify(dados) });
    toast('Pagamento registrado');
    if (operacaoDetalheAtual) {
      await carregarOperacoes();
      await abrirDetalhesOperacao(operacaoDetalheAtual.id);
    } else {
      fecharModal();
    }
    carregarParcelas();
  } catch (e) { toast(e.message); }
});

// ---------- AGENDA ----------
async function carregarAgenda() {
  try {
    const [atrasadas, hoje, proximos] = await Promise.all([
      api('/parcelas/atrasadas'), api('/parcelas/hoje'), api('/parcelas/proximos7')
    ]);
    const grid = document.getElementById('agendaGrid');
    grid.innerHTML = '';
    grid.appendChild(secaoAgenda('Atrasadas', atrasadas, true));
    grid.appendChild(secaoAgenda('Vencendo Hoje', hoje, false));
    grid.appendChild(secaoAgenda('Próximos 7 Dias', proximos, false));
  } catch (e) { toast(e.message); }
}

function secaoAgenda(titulo, lista, atrasado) {
  const div = document.createElement('div');
  div.className = `agenda-day ${atrasado ? 'atrasado' : ''}`;
  div.innerHTML = `<h4>${titulo} (${lista.length})</h4>` +
    (lista.length
      ? lista.map(p => `<div class="agenda-item">${p.cliente_nome} — ${moeda(p.valor)} — vence ${new Date(p.data_vencimento).toLocaleDateString('pt-BR')}</div>`).join('')
      : '<div class="agenda-item">Nenhum item</div>');
  return div;
}

// ---------- RELATÓRIOS ----------
async function verRelatorio(tipo) {
  try {
    const r = await api(`/relatorios/${tipo}`);
    document.getElementById('relatorioResultado').textContent = JSON.stringify(r, null, 2);
  } catch (e) { toast(e.message); }
}

async function exportarJson() {
  window.open(`${API}/relatorios/exportar/json`, '_blank');
}

// ---------- MODAIS ----------
function abrirModal(id) {
  document.getElementById('modalOverlay').classList.add('open');
  document.querySelectorAll('.modal').forEach(m => m.classList.remove('open'));
  document.getElementById(id).classList.add('open');
}
function fecharModal() {
  document.getElementById('modalOverlay').classList.remove('open');
}
document.getElementById('modalOverlay').addEventListener('click', e => {
  if (e.target.id === 'modalOverlay') fecharModal();
});

carregarDashboard();
carregarClientes();