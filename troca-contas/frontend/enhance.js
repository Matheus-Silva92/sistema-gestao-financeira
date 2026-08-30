/* ============================================================
   ENHANCE.JS — camada de efeitos visuais (não altera regras de negócio)
   - reaproveita apenas leitura do DOM já renderizado pelo app.js
   ============================================================ */
(function () {
  'use strict';

  /* -------------------------------------------------
     1) Stagger reveal em linhas de tabela e grids de cards
        sempre que o conteúdo é re-renderizado (tbody.innerHTML = ...)
  ------------------------------------------------- */
  function staggerContainer(container) {
    if (!container) return;
    let i = 0;
    Array.from(container.children).forEach((el) => {
      if (el.tagName === 'TR' || el.classList.contains('op-card') || el.classList.contains('agenda-day')) {
        el.style.setProperty('--ri', i);
        el.classList.remove('row-reveal');
        // força reflow para reiniciar a animação a cada render
        void el.offsetWidth;
        el.classList.add('row-reveal');
        i++;
      }
    });
  }

  function observeContainer(container) {
    if (!container || container.__enhanceObserved) return;
    container.__enhanceObserved = true;
    staggerContainer(container);
    const obs = new MutationObserver(() => staggerContainer(container));
    obs.observe(container, { childList: true });
  }

  function scanContainers() {
    document.querySelectorAll('tbody').forEach(observeContainer);
    ['operacoesCards', 'parcelasCardsGrid', 'agendaGrid'].forEach((id) => {
      const el = document.getElementById(id);
      if (el) observeContainer(el);
    });
  }

  /* -------------------------------------------------
     2) Ripple ao clicar em botões e cards
  ------------------------------------------------- */
  const RIPPLE_SELECTOR = '.btn, .op-card, .report-card, .card, .view-btn';

  document.addEventListener('click', function (e) {
    const target = e.target.closest(RIPPLE_SELECTOR);
    if (!target) return;

    const rect = target.getBoundingClientRect();
    const size = Math.max(rect.width, rect.height);
    const ripple = document.createElement('span');
    ripple.className = 'ripple-el';
    ripple.style.width = ripple.style.height = size + 'px';
    ripple.style.left = (e.clientX - rect.left - size / 2) + 'px';
    ripple.style.top = (e.clientY - rect.top - size / 2) + 'px';

    target.classList.add('ripple-wrap');
    target.appendChild(ripple);
    ripple.addEventListener('animationend', () => ripple.remove());
  }, { passive: true });

  /* -------------------------------------------------
     3) Scroll reveal para painéis/seções
  ------------------------------------------------- */
  let revealObserver = null;
  function initScrollReveal() {
    if (!('IntersectionObserver' in window)) return;
    revealObserver = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add('in-view');
          revealObserver.unobserve(entry.target);
        }
      });
    }, { threshold: 0.1, rootMargin: '0px 0px -40px 0px' });
    scanReveal();
  }

  function scanReveal() {
    if (!revealObserver) return;
    document.querySelectorAll('.chart-box, .report-card, .agenda-day, .panel-empty').forEach((el) => {
      if (el.__revealed) return;
      el.__revealed = true;
      el.classList.add('scroll-reveal');
      revealObserver.observe(el);
    });
  }

  /* -------------------------------------------------
     4) Reobservar sempre que uma página muda (nav-item / troca de tela)
  ------------------------------------------------- */
  document.querySelectorAll('.nav-item').forEach((btn) => {
    btn.addEventListener('click', () => {
      // roda depois do app.js montar o conteúdo da página
      setTimeout(() => {
        scanContainers();
        scanReveal();
      }, 60);
    });
  });

  /* -------------------------------------------------
     5) Fechar menu mobile com a tecla ESC
  ------------------------------------------------- */
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    const sidebar = document.getElementById('sidebar');
    const backdrop = document.getElementById('sidebarBackdrop');
    if (sidebar && sidebar.classList.contains('open')) {
      sidebar.classList.remove('open');
      backdrop && backdrop.classList.remove('open');
    }
  });

  /* -------------------------------------------------
     Boot
  ------------------------------------------------- */
  document.addEventListener('DOMContentLoaded', () => {
    scanContainers();
    initScrollReveal();

    // Observa também containers que são recriados dinamicamente (troca de views)
    const rootObserver = new MutationObserver(() => {
      scanContainers();
      scanReveal();
    });
    const appRoot = document.querySelector('.content');
    if (appRoot) rootObserver.observe(appRoot, { childList: true, subtree: true });
  });
})();
