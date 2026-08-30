// ============ Formatação ============
function formatarMoeda(valor) {
  return Number(valor || 0).toLocaleString('pt-BR', { style: 'currency', currency: 'BRL' });
}

function formatarData(dataStr) {
  if (!dataStr) return '-';
  const [ano, mes, dia] = dataStr.slice(0, 10).split('-');
  return `${dia}/${mes}/${ano}`;
}

function diasRestantes(dataVencimento) {
  const hoje = new Date(); hoje.setHours(0,0,0,0);
  const venc = new Date(dataVencimento + 'T00:00:00');
  return Math.round((venc - hoje) / 86400000);
}

// ============ Toasts ============
function mostrarToast(mensagem, tipo = 'success') {
  let container = document.querySelector('.toast-container');
  if (!container) {
    container = document.createElement('div');
    container.className = 'toast-container';
    document.body.appendChild(container);
  }
  const toast = document.createElement('div');
  toast.className = `toast ${tipo}`;
  toast.textContent = mensagem;
  container.appendChild(toast);
  setTimeout(() => toast.remove(), 3800);
}

// ============ Modo discreto ============
function initModoDiscreto() {
  const ativo = localStorage.getItem('tcf_discreto') === '1';
  if (ativo) document.body.classList.add('discreet');
  const btn = document.getElementById('discreetToggle');
  if (btn) {
    btn.classList.toggle('active', ativo);
    btn.addEventListener('click', () => {
      const novo = !document.body.classList.contains('discreet');
      document.body.classList.toggle('discreet', novo);
      btn.classList.toggle('active', novo);
      localStorage.setItem('tcf_discreto', novo ? '1' : '0');
    });
  }
}

// ============ WhatsApp ============
function gerarLinkWhatsApp(telefone, mensagem) {
  const numero = (telefone || '').replace(/\D/g, '');
  const numeroCompleto = numero.length <= 11 ? `55${numero}` : numero;
  return `https://wa.me/${numeroCompleto}?text=${encodeURIComponent(mensagem)}`;
}

function montarMensagemCobranca(cheque) {
  return `Olá, ${cheque.cliente_nome}! Passando para lembrar sobre o cheque do banco ${cheque.banco} no valor de ${formatarMoeda(cheque.valor)}, com vencimento em ${formatarData(cheque.data_vencimento)}. Qualquer dúvida estou à disposição 🙂`;
}

// ============ Sidebar / menu mobile ============
function initSidebar() {
  const toggle = document.getElementById('menuToggle');
  const sidebar = document.getElementById('sidebar');
  if (toggle && sidebar) {
    toggle.addEventListener('click', () => sidebar.classList.toggle('open'));
    document.addEventListener('click', (e) => {
      if (window.innerWidth <= 900 && sidebar.classList.contains('open') &&
          !sidebar.contains(e.target) && e.target !== toggle) {
        sidebar.classList.remove('open');
      }
    });
  }
}

// ============ Autenticação (guarda de página) ============
function exigirAutenticacao() {
  const token = localStorage.getItem('tcf_token');
  if (!token) {
    window.location.href = 'index.html';
    return null;
  }
  return JSON.parse(localStorage.getItem('tcf_user') || '{}');
}

function fazerLogout() {
  localStorage.removeItem('tcf_token');
  localStorage.removeItem('tcf_user');
  window.location.href = 'index.html';
}

function iniciarLayout() {
  const user = exigirAutenticacao();
  if (!user) return null;
  const nomeEl = document.getElementById('userName');
  if (nomeEl) nomeEl.textContent = user.nome || 'Usuário';
  const logoutBtn = document.getElementById('logoutBtn');
  if (logoutBtn) logoutBtn.addEventListener('click', fazerLogout);
  initSidebar();
  initModoDiscreto();
  return user;
}

function badgeStatus(status) {
  const labels = { pendente: 'Pendente', pago: 'Pago', atrasado: 'Atrasado', cancelado: 'Cancelado' };
  return `<span class="badge ${status}">${labels[status] || status}</span>`;
}
