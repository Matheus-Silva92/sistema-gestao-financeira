(async function () {
  const user = iniciarLayout();
  if (!user) return;

  document.getElementById('btnExportar').addEventListener('click', async () => {
    try {
      const token = localStorage.getItem('tcf_token');
      const resp = await fetch(`${API_BASE}/backup/exportar`, {
        headers: { Authorization: `Bearer ${token}` }
      });
      if (!resp.ok) throw new Error('Erro ao gerar backup.');
      const blob = await resp.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `backup-troca-cheque-facil-${new Date().toISOString().slice(0,10)}.json`;
      a.click();
      URL.revokeObjectURL(url);
      mostrarToast('Backup baixado com sucesso!');
    } catch (err) { mostrarToast(err.message, 'error'); }
  });

  document.getElementById('btnRestaurar').addEventListener('click', async () => {
    const input = document.getElementById('arquivoBackup');
    if (!input.files.length) { mostrarToast('Selecione um arquivo de backup.', 'error'); return; }

    try {
      const texto = await input.files[0].text();
      const dados = JSON.parse(texto);
      if (!confirm('Isso vai importar os clientes e cheques do arquivo selecionado. Deseja continuar?')) return;

      const resultado = await api.post('/backup/restaurar', dados);
      mostrarToast(`Restaurado: ${resultado.clientes_importados} clientes e ${resultado.cheques_importados} cheques.`);
    } catch (err) { mostrarToast('Arquivo inválido ou erro ao restaurar: ' + err.message, 'error'); }
  });
})();
