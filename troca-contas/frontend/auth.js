/* ============================================================
   AUTH.JS — camada de autenticação compartilhada por todas as páginas
   (login, cadastro, recuperação de senha, app principal, perfil, planos)
   ============================================================ */
const AUTH_API = 'https://fluxo.unicservicos.online/api';
const GOOGLE_CLIENT_ID = '978312502398-llllo7jqk2efpe65hl0uucf4m1cq3qgu.apps.googleusercontent.com';

const Auth = {
  getToken() {
    return localStorage.getItem('tc_token');
  },
  getUsuario() {
    try {
      return JSON.parse(localStorage.getItem('tc_usuario') || 'null');
    } catch {
      return null;
    }
  },
  salvarSessao(token, usuario) {
    localStorage.setItem('tc_token', token);
    localStorage.setItem('tc_usuario', JSON.stringify(usuario));
  },
  limparSessao() {
    localStorage.removeItem('tc_token');
    localStorage.removeItem('tc_usuario');
  },
  logout() {
    this.limparSessao();
    window.location.href = 'login.html';
  },
  // Garante que existe uma sessão válida; caso contrário, redireciona ao login.
  exigirLogin() {
    if (!this.getToken()) {
      window.location.href = 'login.html';
    }
  },
  // Usado nas páginas de login/cadastro: se já estiver logado, pula direto para a seleção de módulo.
  redirecionarSeLogado() {
    if (this.getToken()) {
      window.location.href = 'selecionar-modulo.html';
    }
  },

  // ---------------------------------------------------------------
  // Botão "Continuar com o Google" — renderização responsiva.
  // Recalcula a largura do botão a partir do próprio container,
  // então nunca estoura o card em telas pequenas.
  // ---------------------------------------------------------------
  _googleConfigurado() {
    return !!(GOOGLE_CLIENT_ID && !GOOGLE_CLIENT_ID.startsWith('coloque_aqui'));
  },

  renderGoogleButton(containerId, { modo = 'login', textoLogin = 'continue_with', textoCadastro = 'signup_with', onCredencial } = {}) {
    const container = document.getElementById(containerId);
    if (!container) return;

    if (!this._googleConfigurado() || !window.google) {
      container.innerHTML =
        '<button type="button" class="btn-google" disabled>Configure GOOGLE_CLIENT_ID para habilitar o login Google</button>';
      return;
    }

    const desenhar = () => {
      container.innerHTML = '<div class="google-btn-wrap"></div>';
      const wrap = container.querySelector('.google-btn-wrap');
      const largura = Math.max(220, Math.min(wrap.offsetWidth || 320, 400));

      google.accounts.id.initialize({
        client_id: GOOGLE_CLIENT_ID,
        callback: (response) => onCredencial(response, modo)
      });
      google.accounts.id.renderButton(wrap, {
        theme: 'filled_black',
        size: 'large',
        shape: 'rectangular',
        width: largura,
        text: modo === 'cadastro' ? textoCadastro : textoLogin
      });
    };

    desenhar();

    // Redesenha ao redimensionar a janela (rotação de tela, resize, etc.)
    let resizeTimer;
    window.addEventListener('resize', () => {
      clearTimeout(resizeTimer);
      resizeTimer = setTimeout(desenhar, 200);
    });
  }
};

async function authApi(path, options = {}) {
  const headers = { 'Content-Type': 'application/json', ...(options.headers || {}) };
  const token = Auth.getToken();
  if (token) headers.Authorization = `Bearer ${token}`;

  const res = await fetch(`${AUTH_API}${path}`, { ...options, headers });

  if (res.status === 401 && token) {
    Auth.limparSessao();
    window.location.href = 'login.html';
    return new Promise(() => {});
  }

  const dados = await res.json().catch(() => ({}));
  if (!res.ok) {
    const erro = new Error(dados.erro || 'Erro na requisição');
    erro.dados = dados;
    throw erro;
  }
  return dados;
}

function mostrarErro(elId, msg) {
  const el = document.getElementById(elId);
  if (!el) return;
  el.textContent = msg;
  el.classList.add('show');
}

function limparErro(elId) {
  const el = document.getElementById(elId);
  if (!el) return;
  el.textContent = '';
  el.classList.remove('show');
}
