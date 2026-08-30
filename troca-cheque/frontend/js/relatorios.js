(async function () {
  const user = iniciarLayout();
  if (!user) return;

  await carregarGraficoClientes();
  await carregarGraficoBancos();

  document.getElementById('btnGerarPeriodo').addEventListener('click', gerarRelatorioPeriodo);

  async function gerarRelatorioPeriodo() {
    const inicio = document.getElementById('rInicio').value;
    const fim = document.getElementById('rFim').value;
    if (!inicio || !fim) { mostrarToast('Selecione o período inicial e final.', 'error'); return; }

    try {
      const dados = await api.get(`/relatorios/periodo?inicio=${inicio}&fim=${fim}`);
      document.getElementById('resumoPeriodo').style.display = 'grid';
      document.getElementById('rValorTotal').textContent = formatarMoeda(dados.resumo.valor_total);
      document.getElementById('rValorLiquido').textContent = formatarMoeda(dados.resumo.valor_liquido_total);
      document.getElementById('rLucroTotal').textContent = formatarMoeda(dados.resumo.lucro_total);

      const tbody = document.getElementById('tabelaPeriodo');
      if (dados.cheques.length === 0) {
        tbody.innerHTML = `<tr><td colspan="5" class="text-muted">Nenhum cheque no período selecionado.</td></tr>`;
      } else {
        tbody.innerHTML = dados.cheques.map(ch => `
          <tr>
            <td>${ch.cliente_nome}</td>
            <td>${ch.banco}</td>
            <td class="value-mask">${formatarMoeda(ch.valor)}</td>
            <td>${formatarData(ch.data_vencimento)}</td>
            <td>${badgeStatus(ch.status)}</td>
          </tr>
        `).join('');
      }
    } catch (err) { mostrarToast(err.message, 'error'); }
  }

  async function carregarGraficoClientes() {
    try {
      const dados = (await api.get('/relatorios/por-cliente')).slice(0, 8);
      new Chart(document.getElementById('chartClientes'), {
        type: 'bar',
        data: {
          labels: dados.map(d => d.cliente),
          datasets: [{ label: 'Valor total', data: dados.map(d => d.valor_total), backgroundColor: '#0F6E4F', borderRadius: 6 }]
        },
        options: { responsive: true, plugins: { legend: { display: false } }, indexAxis: 'y' }
      });
    } catch (err) { console.error(err); }
  }

  async function carregarGraficoBancos() {
    try {
      const dados = await api.get('/relatorios/por-banco');
      new Chart(document.getElementById('chartBancos'), {
        type: 'pie',
        data: {
          labels: dados.map(d => d.banco),
          datasets: [{ data: dados.map(d => d.valor_total), backgroundColor: ['#0F6E4F','#17B978','#2563EB','#D97706','#DC2626','#9AA4B2','#8B5CF6','#EC4899'] }]
        },
        options: { responsive: true, plugins: { legend: { position: 'bottom' } } }
      });
    } catch (err) { console.error(err); }
  }
})();
