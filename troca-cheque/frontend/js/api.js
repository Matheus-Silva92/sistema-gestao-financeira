// Ajuste a URL base caso o backend esteja em outro host/porta
const API_BASE = 'https://unicservicos.online/tcf-api/api';

async function apiRequest(endpoint, options = {}) {
  const token = localStorage.getItem('tcf_token');
  const headers = { 'Content-Type': 'application/json', ...(options.headers || {}) };
  if (token) headers['Authorization'] = `Bearer ${token}`;

  const resp = await fetch(`${API_BASE}${endpoint}`, { ...options, headers });

  if (resp.status === 401 || resp.status === 403) {
    localStorage.removeItem('tcf_token');
    localStorage.removeItem('tcf_user');
    if (!location.pathname.endsWith('index.html') && !location.pathname.endsWith('/')) {
      window.location.href = 'index.html';
    }
  }

  const data = await resp.json().catch(() => ({}));
  if (!resp.ok) throw new Error(data.erro || 'Erro na requisição.');
  return data;
}

const api = {
  get: (ep) => apiRequest(ep, { method: 'GET' }),
  post: (ep, body) => apiRequest(ep, { method: 'POST', body: JSON.stringify(body) }),
  put: (ep, body) => apiRequest(ep, { method: 'PUT', body: JSON.stringify(body) }),
  patch: (ep, body) => apiRequest(ep, { method: 'PATCH', body: JSON.stringify(body) }),
  delete: (ep) => apiRequest(ep, { method: 'DELETE' }),
};