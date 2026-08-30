(async function () {
  const user = iniciarLayout(); 
  if (!user) return; 

  await carregarResumo();
  await carregarGraficoMensal();
  await carregarGraficoStatus();
  await carregarAlertas();

  async function carregarResumo() {
    try {
      const r = await api.get('/dashboard/resumo');
      document.getElementById('statReceber').textContent = formatarMoeda(r.a_receber);
      document.getElementById('statQtdPendente').textContent = `${r.qtd_pendente} cheques pendentes`;
      document.getElementById('statRecebido').textContent = formatarMoeda(r.total_recebido);
      document.getElementById('statQtdPago').textContent = `${r.qtd_pago} cheques pagos`;
      document.getElementById('statLucro').textContent = formatarMoeda(r.lucro_realizado);
      document.getElementById('statAtrasado').textContent = formatarMoeda(r.total_atrasado);
      document.getElementById('statQtdAtrasado').textContent = `${r.qtd_atrasado} cheques atrasados`;
    } catch (err) {
      mostrarToast(err.message, 'error');
    }
  }

  async function carregarGraficoMensal() {
    try {
      const dados = await api.get('/dashboard/grafico-mensal');
      const ctx = document.getElementById('chartMensal');
      const c2d = ctx.getContext('2d');

      // Gradientes suaves abaixo da linha — visual mais próximo de um
      // app financeiro moderno (área preenchida com fade), sem alterar
      // nenhum dado vindo da API.
      const gradRecebido = c2d.createLinearGradient(0, 0, 0, 220);
      gradRecebido.addColorStop(0, 'rgba(15,110,79,0.28)');
      gradRecebido.addColorStop(1, 'rgba(15,110,79,0.01)');

      const gradLucro = c2d.createLinearGradient(0, 0, 0, 220);
      gradLucro.addColorStop(0, 'rgba(184,134,11,0.22)');
      gradLucro.addColorStop(1, 'rgba(184,134,11,0.01)');

      new Chart(ctx, {
        type: 'line',
        data: {
          labels: dados.map(d => d.mes),
          datasets: [
            {
              label: 'Recebido',
              data: dados.map(d => d.recebido),
              borderColor: '#0F6E4F',
              backgroundColor: gradRecebido,
              pointBackgroundColor: '#0F6E4F',
              pointBorderColor: '#fff',
              pointBorderWidth: 2,
              pointRadius: 3,
              pointHoverRadius: 5,
              borderWidth: 2.5,
              fill: true,
              tension: 0.42,
              cubicInterpolationMode: 'monotone',
            },
            {
              label: 'Lucro',
              data: dados.map(d => d.lucro),
              borderColor: '#B8860B',
              backgroundColor: gradLucro,
              pointBackgroundColor: '#B8860B',
              pointBorderColor: '#fff',
              pointBorderWidth: 2,
              pointRadius: 3,
              pointHoverRadius: 5,
              borderWidth: 2.5,
              fill: true,
              tension: 0.42,
              cubicInterpolationMode: 'monotone',
            }
          ]
        },
        options: {
          responsive: true,
          interaction: { mode: 'index', intersect: false },
          plugins: {
            legend: {
              position: 'bottom',
              labels: { usePointStyle: true, pointStyle: 'circle', boxWidth: 8, padding: 16, font: { family: "'Inter', sans-serif", size: 12, weight: '600' }, color: '#5C6B64' }
            },
            tooltip: {
              backgroundColor: '#131A17',
              titleColor: '#fff',
              bodyColor: '#fff',
              padding: 12,
              cornerRadius: 10,
              displayColors: true,
              boxPadding: 4,
              titleFont: { weight: '700' },
              callbacks: {
                label: (item) => `${item.dataset.label}: ${formatarMoeda(item.parsed.y)}`
              }
            }
          },
          scales: {
            x: { grid: { display: false }, ticks: { color: '#93A29B', font: { size: 11 } } },
            y: { grid: { color: 'rgba(19,26,23,0.06)' }, ticks: { color: '#93A29B', font: { size: 11 }, callback: (v) => formatarMoeda(v) } }
          }
        }
      });
    } catch (err) { console.error(err); }
  }

  async function carregarGraficoStatus() {
    try {
      const dados = await api.get('/dashboard/grafico-status');
      // Pendente em verde (mesma cor de "vencimento previsto" usada em
      // todo o resto do sistema), não azul — mantém a identidade verde.
      const cores = { pendente: '#0F6E4F', pago: '#17B978', atrasado: '#DC2626', cancelado: '#9AA4B2' };
      const labels = { pendente: 'Pendente', pago: 'Pago', atrasado: 'Atrasado', cancelado: 'Cancelado' };
      const ctx = document.getElementById('chartStatus');
      const total = dados.reduce((s, d) => s + Number(d.quantidade || 0), 0);
      new Chart(ctx, {
        type: 'doughnut',
        data: {
          labels: dados.map(d => labels[d.status] || d.status),
          datasets: [{
            data: dados.map(d => d.quantidade),
            backgroundColor: dados.map(d => cores[d.status] || '#ccc'),
            borderColor: '#fff',
            borderWidth: 3,
            hoverOffset: 6,
          }]
        },
        options: {
          responsive: true,
          cutout: '68%',
          plugins: {
            legend: {
              position: 'bottom',
              labels: { usePointStyle: true, pointStyle: 'circle', boxWidth: 8, padding: 14, font: { family: "'Inter', sans-serif", size: 12, weight: '600' }, color: '#5C6B64' }
            },
            tooltip: {
              backgroundColor: '#131A17',
              padding: 10,
              cornerRadius: 10,
              callbacks: {
                label: (item) => ` ${item.label}: ${item.parsed} (${total ? Math.round(item.parsed / total * 100) : 0}%)`
              }
            }
          }
        }
      });
    } catch (err) { console.error(err); }
  }

  async function carregarAlertas() {
    try {
      const alertas = await api.get('/cheques/alertas/vencimento?dias=7');
      const container = document.getElementById('alertasList');
      if (alertas.length === 0) {
        container.innerHTML = `<div class="empty-state"><div class="icon">✅</div>Nenhum cheque vencendo nos próximos dias.</div>`;
        return;
      }
      container.innerHTML = alertas.map(ch => {
        const dias = diasRestantes(ch.data_vencimento);
const urgente = dias < 0;
const texto = dias < 0
    ? `Venceu há ${Math.abs(dias)} dia(s)`
    : dias === 0
    ? 'Vence hoje'
    : `Vence em ${dias} dia(s)`;

const diasAtraso = Math.max(0, -dias);
const taxa = Number(ch.taxa_juros || 0);
const valorOriginal = Number(ch.valor || 0);

const juros = diasAtraso > 0
    ? valorOriginal * (taxa / 100) * (diasAtraso / 30)
    : 0;

const valorAtualizado = valorOriginal + juros;

return `
<div class="alert-item ${urgente ? 'urgent' : ''}">
    <div class="a-left">
        <div class="a-dot"></div>

        <div>
            <strong>${ch.cliente_nome}</strong> — ${ch.banco}

            <div class="alert-value">
                <span class="value-mask">${formatarMoeda(valorAtualizado)}</span>

                ${
                    juros > 0
                    ? `<span class="alert-juros">+${formatarMoeda(juros)}</span>`
                    : ''
                }
            </div>

            <div class="text-muted">
                ${texto} · vencimento ${formatarData(ch.data_vencimento)}
            </div>
        </div>
    </div>

    <a class="wa-link"
       target="_blank"
       href="${gerarLinkWhatsApp(ch.cliente_telefone, montarMensagemCobranca(ch))}">
       📱 Cobrar
    </a>
</div>`;
      }).join('');
    } catch (err) { console.error(err); }
  }
})();
