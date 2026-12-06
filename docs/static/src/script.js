// ===== Floating Nav Scroll State, Mobile Menu & Scroll-Spy =====
const nav = document.getElementById('main-nav');
const navToggle = document.getElementById('nav-toggle');

if (nav) {
  const syncNavScroll = () => {
    nav.classList.toggle('scrolled', window.scrollY > 16);
  };
  syncNavScroll();
  window.addEventListener('scroll', syncNavScroll, { passive: true });
}

if (nav && navToggle) {
  const closeNav = () => {
    nav.classList.remove('open');
    navToggle.setAttribute('aria-expanded', 'false');
  };

  navToggle.addEventListener('click', (e) => {
    e.stopPropagation();
    const isOpen = nav.classList.toggle('open');
    navToggle.setAttribute('aria-expanded', isOpen ? 'true' : 'false');
  });

  document.addEventListener('click', (e) => {
    if (nav.classList.contains('open') && !nav.contains(e.target)) {
      closeNav();
    }
  });

  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && nav.classList.contains('open')) {
      closeNav();
    }
  });

  nav.querySelectorAll('a').forEach((link) => {
    link.addEventListener('click', closeNav);
  });
}

// Highlight active section link on landing page
const sectionLinks = new Map();
document.querySelectorAll('.nav-links a[href^="#"]').forEach((link) => {
  const id = link.getAttribute('href').slice(1);
  if (id && document.getElementById(id)) {
    sectionLinks.set(id, link);
  }
});

if (sectionLinks.size > 0 && 'IntersectionObserver' in window) {
  const setActiveNav = (activeId) => {
    sectionLinks.forEach((link, id) => {
      link.classList.toggle('active', id === activeId);
    });
  };

  const spyObserver = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          setActiveNav(entry.target.id);
        }
      });
    },
    { rootMargin: '-25% 0px -60% 0px', threshold: 0 }
  );

  sectionLinks.forEach((_, id) => {
    const el = document.getElementById(id);
    if (el) spyObserver.observe(el);
  });
}

// ===== Screenshots Carousel (fixed aspect-ratio stage, zero CLS) =====
let slideIndex = 0;
const slides = document.querySelectorAll('.carousel-slide');
const tabsContainer = document.getElementById('shot-tabs');
const tabs = document.querySelectorAll('.shot-tabs .shot-tab');
const track = document.querySelector('.carousel-track');
const demoVideo = document.getElementById('demo-video');
const shotCounter = document.getElementById('shot-counter');
const shotCaptionText = document.getElementById('shot-caption-text');
const shotZoomHint = document.getElementById('shot-zoom-hint');

function centerActiveTab(tab) {
  if (!tabsContainer || !tab) return;
  const targetLeft = tab.offsetLeft - tabsContainer.clientWidth / 2 + tab.offsetWidth / 2;
  tabsContainer.scrollTo({
    left: Math.max(0, targetLeft),
    behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth',
  });
}

function updateCarousel({ scrollTab = true } = {}) {
  if (!track || slides.length === 0) return;
  track.style.transform = `translateX(-${slideIndex * 100}%)`;

  let activeTab = null;
  tabs.forEach((tab, i) => {
    const on = i === slideIndex;
    tab.classList.toggle('active', on);
    if (on) {
      tab.setAttribute('aria-current', 'true');
      activeTab = tab;
    } else {
      tab.removeAttribute('aria-current');
    }
  });

  if (scrollTab && activeTab) {
    centerActiveTab(activeTab);
  }

  const currentSlide = slides[slideIndex];
  if (shotCounter) {
    const cur = String(slideIndex + 1).padStart(2, '0');
    const total = String(slides.length).padStart(2, '0');
    shotCounter.textContent = `${cur} / ${total}`;
  }

  if (shotCaptionText && currentSlide) {
    shotCaptionText.textContent =
      currentSlide.dataset.caption || (activeTab ? activeTab.textContent.trim() : '');
  }

  if (shotZoomHint && currentSlide) {
    shotZoomHint.hidden = currentSlide.classList.contains('carousel-slide--video');
  }

  if (demoVideo) {
    if (slideIndex === 0) {
      demoVideo.play().catch(() => {});
    } else {
      demoVideo.pause();
    }
  }
}

function goToSlide(n) {
  if (slides.length === 0) return;
  slideIndex = (n + slides.length) % slides.length;
  updateCarousel({ scrollTab: true });
}

if (demoVideo) {
  demoVideo.addEventListener('click', () => {
    if (demoVideo.paused) demoVideo.play().catch(() => {});
    else demoVideo.pause();
  });
}

tabs.forEach((tab) => {
  tab.addEventListener('click', () => goToSlide(Number(tab.dataset.index)));
});

const shotPrev = document.getElementById('shot-prev');
const shotNext = document.getElementById('shot-next');
if (shotPrev) shotPrev.addEventListener('click', () => goToSlide(slideIndex - 1));
if (shotNext) shotNext.addEventListener('click', () => goToSlide(slideIndex + 1));

updateCarousel({ scrollTab: false });

// ===== Partners Hash Scroll Alignment =====
function partnersHashId() {
  const hash = location.hash;
  if (!hash || hash === '#') return '';
  try {
    return decodeURIComponent(hash.slice(1));
  } catch (err) {
    return '';
  }
}

function isPartnersHash(id) {
  return id === 'footer-partners' || id === 'footer-partners-heading';
}

function scrollPartnersHashIntoView() {
  if (!isPartnersHash(partnersHashId())) return;
  const scroller = document.scrollingElement || document.documentElement;
  window.scrollTo({ top: scroller.scrollHeight, left: 0, behavior: 'instant' });
}

let partnersHashUserMoved = false;
function notePartnersHashUserMoved(event) {
  if (event && event.type === 'keydown') {
    const key = event.key;
    if (
      key !== 'ArrowUp' &&
      key !== 'ArrowDown' &&
      key !== 'PageUp' &&
      key !== 'PageDown' &&
      key !== 'Home' &&
      key !== 'End' &&
      key !== ' '
    ) {
      return;
    }
  }
  partnersHashUserMoved = true;
}

function alignPartnersHash() {
  if (!partnersHashUserMoved) scrollPartnersHashIntoView();
}

if (isPartnersHash(partnersHashId())) {
  window.addEventListener('wheel', notePartnersHashUserMoved, { passive: true });
  window.addEventListener('touchmove', notePartnersHashUserMoved, { passive: true });
  window.addEventListener('keydown', notePartnersHashUserMoved);
  alignPartnersHash();
  window.addEventListener('load', alignPartnersHash);
  if (demoVideo) {
    demoVideo.addEventListener('loadedmetadata', () => requestAnimationFrame(alignPartnersHash));
  }
}

window.addEventListener('hashchange', () => {
  if (!isPartnersHash(partnersHashId())) return;
  partnersHashUserMoved = false;
  scrollPartnersHashIntoView();
});

// Carousel keyboard navigation when visible
document.addEventListener('keydown', (e) => {
  const screenshots = document.getElementById('screenshots');
  const imageModal = document.getElementById('image-modal');
  const modalOpen = imageModal && (imageModal.open || imageModal.classList.contains('show'));
  if (!screenshots || modalOpen) return;
  const rect = screenshots.getBoundingClientRect();
  if (rect.top >= window.innerHeight || rect.bottom <= 0) return;
  if (e.key === 'ArrowRight') goToSlide(slideIndex + 1);
  if (e.key === 'ArrowLeft') goToSlide(slideIndex - 1);
});

// Carousel swipe
let touchStartX = 0;
let touchEndX = 0;

if (track) {
  track.addEventListener(
    'touchstart',
    (e) => {
      touchStartX = e.changedTouches[0].screenX;
    },
    { passive: true }
  );

  track.addEventListener(
    'touchend',
    (e) => {
      touchEndX = e.changedTouches[0].screenX;
      const threshold = 50;
      if (touchEndX < touchStartX - threshold) goToSlide(slideIndex + 1);
      if (touchEndX > touchStartX + threshold) goToSlide(slideIndex - 1);
    },
    { passive: true }
  );
}

// ===== Theme Toggle =====
const themeToggle = document.getElementById('theme-toggle');
const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
let themeTransitionTimer = 0;

function syncThemeToggleLabel(theme) {
  if (!themeToggle) return;
  themeToggle.setAttribute(
    'aria-label',
    theme === 'dark' ? 'Switch to light theme' : 'Switch to dark theme'
  );
}

function applyTheme(theme) {
  document.documentElement.setAttribute('data-theme', theme);
  localStorage.setItem('theme', theme);
  syncThemeToggleLabel(theme);
}

function setTheme(theme, { animate = true } = {}) {
  if (!animate || reduceMotion.matches) {
    applyTheme(theme);
    return;
  }

  const root = document.documentElement;

  if (typeof document.startViewTransition === 'function') {
    document.startViewTransition(() => applyTheme(theme));
    return;
  }

  root.classList.add('theme-transition');
  applyTheme(theme);
  clearTimeout(themeTransitionTimer);
  themeTransitionTimer = window.setTimeout(() => {
    root.classList.remove('theme-transition');
  }, 450);
}

syncThemeToggleLabel(document.documentElement.getAttribute('data-theme') || 'light');

if (themeToggle) {
  themeToggle.addEventListener('click', () => {
    const next = document.documentElement.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
    setTheme(next);
  });
}

window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', (e) => {
  if (localStorage.getItem('theme')) return;
  setTheme(e.matches ? 'dark' : 'light');
});

// ===== Reveal on Scroll =====
const revealEls = document.querySelectorAll('.reveal');

if ('IntersectionObserver' in window && revealEls.length > 0) {
  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add('in');
          observer.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.1 }
  );

  revealEls.forEach((el) => observer.observe(el));
} else {
  revealEls.forEach((el) => el.classList.add('in'));
}

// ===== Native <dialog> Screenshot Lightbox =====
const modal = document.getElementById('image-modal');
const modalImg = document.getElementById('modal-img');
const modalCaption = document.getElementById('modal-caption');
const modalClose = document.getElementById('modal-close');

if (modal && modalImg && modalClose) {
  const updateModalImage = () => {
    const currentSlide = slides[slideIndex];
    if (!currentSlide) return;
    const img = currentSlide.querySelector('img');
    if (img && img.src) {
      modalImg.src = img.src;
    } else {
      modalImg.removeAttribute('src');
    }
    modalImg.alt = img && img.alt ? `Zoomed: ${img.alt}` : 'Zoomed screenshot';
    if (modalCaption) {
      modalCaption.textContent = currentSlide.dataset.caption || (img ? img.alt : '');
    }
    updateCarousel({ scrollTab: true });
  };

  const closeModal = () => {
    if (typeof modal.close === 'function' && modal.open) {
      modal.close();
    } else {
      modal.removeAttribute('open');
    }
    modalImg.removeAttribute('src');
    modalImg.alt = 'Zoomed screenshot';
  };

  const openModal = (index) => {
    slideIndex = index;
    updateModalImage();
    if (typeof modal.showModal === 'function') {
      if (!modal.open) modal.showModal();
    } else {
      modal.setAttribute('open', '');
    }
  };

  slides.forEach((slide, index) => {
    slide.addEventListener('click', () => {
      if (!slide.classList.contains('carousel-slide--video')) {
        openModal(index);
      }
    });
  });

  modalClose.addEventListener('click', closeModal);

  modal.addEventListener('click', (e) => {
    if (e.target === modal || e.target.classList.contains('lightbox-inner')) {
      closeModal();
    }
  });

  modal.addEventListener('close', () => {
    modalImg.removeAttribute('src');
  });

  const navigateModal = (direction) => {
    let nextIndex = (slideIndex + direction + slides.length) % slides.length;
    let guard = 0;
    while (
      slides[nextIndex] &&
      slides[nextIndex].classList.contains('carousel-slide--video') &&
      guard < slides.length
    ) {
      nextIndex = (nextIndex + direction + slides.length) % slides.length;
      guard++;
    }
    slideIndex = nextIndex;
    updateModalImage();
  };

  let modalTouchStartX = 0;
  modal.addEventListener(
    'touchstart',
    (e) => {
      modalTouchStartX = e.changedTouches[0].screenX;
    },
    { passive: true }
  );

  modal.addEventListener(
    'touchend',
    (e) => {
      const delta = e.changedTouches[0].screenX - modalTouchStartX;
      if (delta < -50) navigateModal(1);
      if (delta > 50) navigateModal(-1);
    },
    { passive: true }
  );

  document.addEventListener('keydown', (e) => {
    if (!modal.open) return;
    if (e.key === 'ArrowRight') {
      e.preventDefault();
      navigateModal(1);
    } else if (e.key === 'ArrowLeft') {
      e.preventDefault();
      navigateModal(-1);
    }
  });

  const modalPrev = document.getElementById('modal-prev');
  const modalNext = document.getElementById('modal-next');
  if (modalPrev && modalNext) {
    modalPrev.addEventListener('click', (e) => {
      e.stopPropagation();
      navigateModal(-1);
    });
    modalNext.addEventListener('click', (e) => {
      e.stopPropagation();
      navigateModal(1);
    });
  }
}

// ===== Hero Background Cursor Tracking (stops rAF when idle) =====
const heroSection = document.querySelector('.hero');
if (heroSection && !reduceMotion.matches) {
  let mouseX = 0;
  let mouseY = 0;
  let currentX = 0;
  let currentY = 0;
  let isHovering = false;
  let rafId = 0;

  const animateHeroDots = () => {
    currentX += (mouseX - currentX) * 0.1;
    currentY += (mouseY - currentY) * 0.1;
    heroSection.style.setProperty('--mouse-x', `${currentX.toFixed(1)}px`);
    heroSection.style.setProperty('--mouse-y', `${currentY.toFixed(1)}px`);

    if (!isHovering && Math.hypot(mouseX - currentX, mouseY - currentY) < 0.5) {
      rafId = 0;
      return;
    }
    rafId = requestAnimationFrame(animateHeroDots);
  };

  const ensureDotsLoop = () => {
    if (!rafId) {
      rafId = requestAnimationFrame(animateHeroDots);
    }
  };

  heroSection.addEventListener(
    'mousemove',
    (e) => {
      const rect = heroSection.getBoundingClientRect();
      mouseX = e.clientX - rect.left;
      mouseY = e.clientY - rect.top;
      if (!isHovering) {
        currentX = mouseX;
        currentY = mouseY;
        isHovering = true;
      }
      ensureDotsLoop();
    },
    { passive: true }
  );

  heroSection.addEventListener('mouseenter', (e) => {
    const rect = heroSection.getBoundingClientRect();
    mouseX = e.clientX - rect.left;
    mouseY = e.clientY - rect.top;
    currentX = mouseX;
    currentY = mouseY;
    isHovering = true;
    ensureDotsLoop();
  });

  heroSection.addEventListener('mouseleave', () => {
    isHovering = false;
  });
}

// ===== Terminal & Command Copy Buttons =====
function flashCopyButton(btn, idleLabel = 'Copy', copiedLabel = '✓ Copied') {
  if (btn.dataset.copying) return;
  btn.dataset.copying = 'true';
  btn.classList.add('copied');
  btn.textContent = copiedLabel;
  setTimeout(() => {
    btn.classList.remove('copied');
    btn.textContent = idleLabel;
    delete btn.dataset.copying;
  }, 1500);
}

function initTerminalCopyButtons() {
  document.querySelectorAll('.terminal-body').forEach((body) => {
    if (body.querySelector('.terminal-copy-btn')) return;

    const lines = Array.from(body.querySelectorAll('.t-line'))
      .filter((line) => !line.querySelector('.cmt') || line.querySelector('.prompt'))
      .map((line) => {
        const clone = line.cloneNode(true);
        clone.querySelectorAll('.prompt').forEach((p) => p.remove());
        return clone.textContent.trim();
      })
      .filter(Boolean);

    if (lines.length === 0) return;

    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'terminal-copy-btn';
    btn.textContent = 'Copy';
    btn.setAttribute('aria-label', 'Copy commands to clipboard');

    btn.addEventListener('click', () => {
      navigator.clipboard.writeText(lines.join('\n')).then(() => {
        flashCopyButton(btn);
      }).catch(() => {});
    });

    body.appendChild(btn);
  });

  document.querySelectorAll('[data-copy-cmd]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const cmd = btn.getAttribute('data-copy-cmd');
      if (!cmd) return;
      navigator.clipboard.writeText(cmd).then(() => {
        flashCopyButton(btn);
      }).catch(() => {});
    });
  });
}

// ===== Crypto Modal (dynamically injected single component) =====
const CRYPTO_MODAL_HTML = `
<div id="crypto-modal" class="modal" role="dialog" aria-modal="true" aria-hidden="true">
  <div class="crypto-dialog">
    <span class="modal-close" id="crypto-modal-close" role="button" tabindex="0" aria-label="Close">&times;</span>

    <h3>Donate Crypto</h3>

    <div class="crypto-tabs-wrap" id="crypto-tabs">
      <button class="shot-tab active" data-crypto="usdt-trc20" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#26A17B"/><path d="M13.5 10.5V8.5H18V6H6V8.5H10.5V10.5C7.5 10.7 5.5 11.5 5.5 12.5C5.5 13.5 7.5 14.3 10.5 14.5V18H13.5V14.5C16.5 14.3 18.5 13.5 18.5 12.5C18.5 11.5 16.5 10.7 13.5 10.5ZM12 13.3C9.3 13.3 7.8 12.7 7.8 12.5C7.8 12.3 9.3 11.7 12 11.7C14.7 11.7 16.2 12.3 16.2 12.5C16.2 12.7 14.7 13.3 12 13.3Z" fill="white"/></svg>
        USDT (TRC20)
      </button>
      <button class="shot-tab" data-crypto="usdt-bep20" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#26A17B"/><path d="M13.5 10.5V8.5H18V6H6V8.5H10.5V10.5C7.5 10.7 5.5 11.5 5.5 12.5C5.5 13.5 7.5 14.3 10.5 14.5V18H13.5V14.5C16.5 14.3 18.5 13.5 18.5 12.5C18.5 11.5 16.5 10.7 13.5 10.5ZM12 13.3C9.3 13.3 7.8 12.7 7.8 12.5C7.8 12.3 9.3 11.7 12 11.7C14.7 11.7 16.2 12.3 16.2 12.5C16.2 12.7 14.7 13.3 12 13.3Z" fill="white"/></svg>
        USDT (BEP20)
      </button>
      <button class="shot-tab" data-crypto="usdt-ton" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#26A17B"/><path d="M13.5 10.5V8.5H18V6H6V8.5H10.5V10.5C7.5 10.7 5.5 11.5 5.5 12.5C5.5 13.5 7.5 14.3 10.5 14.5V18H13.5V14.5C16.5 14.3 18.5 13.5 18.5 12.5C18.5 11.5 16.5 10.7 13.5 10.5ZM12 13.3C9.3 13.3 7.8 12.7 7.8 12.5C7.8 12.3 9.3 11.7 12 11.7C14.7 11.7 16.2 12.3 16.2 12.5C16.2 12.7 14.7 13.3 12 13.3Z" fill="white"/></svg>
        USDT (TON)
      </button>
      <button class="shot-tab" data-crypto="btc" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#F7931A"/><path d="M14.7 10.5C15.1 10.1 15.3 9.5 15.2 8.8C15 7.6 13.9 6.8 12.5 6.8H9V17H13.2C14.7 17 15.8 16.1 16 14.7C16.1 13.7 15.6 12.8 14.7 12.4C15.2 12 15.4 11.2 14.7 10.5ZM11 8.5H12.5C13 8.5 13.5 8.9 13.5 9.4C13.5 9.9 13.1 10.3 12.5 10.3H11V8.5ZM13 15.2H11V12.1H13C13.6 12.1 14.1 12.6 14.1 13.2C14.1 13.8 13.6 15.2 13 15.2Z" fill="white"/></svg>
        BTC
      </button>
      <button class="shot-tab" data-crypto="sol" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#9945FF"/><path d="M7 15.5L8.5 14H17L15.5 15.5H7ZM7 11.5L8.5 10H17L15.5 11.5H7ZM7 7.5L8.5 9H17L15.5 7.5H7Z" stroke="white" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>
        SOL
      </button>
      <button class="shot-tab" data-crypto="eth" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#627EEA"/><path d="M12 4L6.5 13L12 16.5L17.5 13L12 4Z" fill="white" fill-opacity="0.9"/><path d="M12 17.5L6.5 14L12 20L17.5 14L12 17.5Z" fill="white"/></svg>
        ETH
      </button>
      <button class="shot-tab" data-crypto="bnb" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#F3BA2F"/><path d="M12 6L14.2 8.2L12 10.4L9.8 8.2L12 6ZM7.8 10.2L10 12.4L7.8 14.6L5.6 12.4L7.8 10.2ZM16.2 10.2L18.4 12.4L16.2 14.6L14 12.4L16.2 10.2ZM12 14.4L14.2 16.6L12 18.8L9.8 16.6L12 14.4ZM12 11.2L13.2 12.4L12 13.6L10.8 12.4L12 11.2Z" fill="white"/></svg>
        BNB
      </button>
      <button class="shot-tab" data-crypto="trx" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#EF0027"/><path d="M6.5 7.5L17.5 6L14.5 18L6.5 7.5ZM8.5 9L13.5 15.5L15.5 8L8.5 9Z" fill="white"/></svg>
        TRX
      </button>
      <button class="shot-tab" data-crypto="binance-pay" style="display: inline-flex; align-items: center; gap: 5px;">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#F3BA2F"/><path d="M12 6L14.2 8.2L12 10.4L9.8 8.2L12 6ZM7.8 10.2L10 12.4L7.8 14.6L5.6 12.4L7.8 10.2ZM16.2 10.2L18.4 12.4L16.2 14.6L14 12.4L16.2 10.2ZM12 14.4L14.2 16.6L12 18.8L9.8 16.6L12 14.4ZM12 11.2L13.2 12.4L12 13.6L10.8 12.4L12 11.2Z" fill="white"/></svg>
        Binance Pay
      </button>
    </div>

    <!-- USDT TRC20 -->
    <div id="crypto-usdt-trc20" class="crypto-panel">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #26A17B;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#26A17B"/><path d="M13.5 10.5V8.5H18V6H6V8.5H10.5V10.5C7.5 10.7 5.5 11.5 5.5 12.5C5.5 13.5 7.5 14.3 10.5 14.5V18H13.5V14.5C16.5 14.3 18.5 13.5 18.5 12.5C18.5 11.5 16.5 10.7 13.5 10.5ZM12 13.3C9.3 13.3 7.8 12.7 7.8 12.5C7.8 12.3 9.3 11.7 12 11.7C14.7 11.7 16.2 12.3 16.2 12.5C16.2 12.7 14.7 13.3 12 13.3Z" fill="white"/></svg>
          USDT (TRC20)
        </div>
        <p class="crypto-qr-card-subtitle">TRON Network (Low Fee)</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/USDT%20(TRC20).webp" alt="USDT TRC20 QR">
        </div>
      </div>
      <p class="crypto-address" title="Click to copy address" onclick="copyCryptoText(this, 'TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp')">TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp</p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, 'TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Address
        </button>
        <div class="crypto-wallet-links">
          <a href="https://link.trustwallet.com/send?asset=c195_tTR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t&address=TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Trust Wallet</a>
          <a href="tronlinkoutside://pull.activity?param=%7B%22action%22%3A%22transfer%22%2C%22protocol%22%3A%22TronLink%22%2C%22version%22%3A%221.0%22%2C%22toAddress%22%3A%22TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp%22%2C%22contract%22%3A%22TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t%22%7D" class="btn btn-secondary crypto-btn">TronLink</a>
        </div>
      </div>
      <p class="crypto-hint">For wallets without direct link support (Binance, ZenGo, etc.): copy the address or scan the QR code in your app.</p>
    </div>

    <!-- USDT BEP20 -->
    <div id="crypto-usdt-bep20" class="crypto-panel" style="display: none;">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #26A17B;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#26A17B"/><path d="M13.5 10.5V8.5H18V6H6V8.5H10.5V10.5C7.5 10.7 5.5 11.5 5.5 12.5C5.5 13.5 7.5 14.3 10.5 14.5V18H13.5V14.5C16.5 14.3 18.5 13.5 18.5 12.5C18.5 11.5 16.5 10.7 13.5 10.5ZM12 13.3C9.3 13.3 7.8 12.7 7.8 12.5C7.8 12.3 9.3 11.7 12 11.7C14.7 11.7 16.2 12.3 16.2 12.5C16.2 12.7 14.7 13.3 12 13.3Z" fill="white"/></svg>
          USDT (BEP20)
        </div>
        <p class="crypto-qr-card-subtitle">BNB Smart Chain (Low Fee)</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/USDT%20(BEP20%20%3A%20BNB%20Smart%20Chain).webp" alt="USDT BEP20 QR">
        </div>
      </div>
      <p class="crypto-address" title="Click to copy address" onclick="copyCryptoText(this, '0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4')">0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4</p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, '0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Address
        </button>
        <div class="crypto-wallet-links">
          <a href="https://link.trustwallet.com/send?asset=c20000714_t0x55d398326f99059fF775485246999027B3197955&address=0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Trust Wallet</a>
          <a href="https://metamask.app.link/send/0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">MetaMask</a>
        </div>
      </div>
      <p class="crypto-hint">For wallets without direct link support (Binance, ZenGo, etc.): copy the address or scan the QR code in your app.</p>
    </div>

    <!-- USDT TON -->
    <div id="crypto-usdt-ton" class="crypto-panel" style="display: none;">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #26A17B;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#26A17B"/><path d="M13.5 10.5V8.5H18V6H6V8.5H10.5V10.5C7.5 10.7 5.5 11.5 5.5 12.5C5.5 13.5 7.5 14.3 10.5 14.5V18H13.5V14.5C16.5 14.3 18.5 13.5 18.5 12.5C18.5 11.5 16.5 10.7 13.5 10.5ZM12 13.3C9.3 13.3 7.8 12.7 7.8 12.5C7.8 12.3 9.3 11.7 12 11.7C14.7 11.7 16.2 12.3 16.2 12.5C16.2 12.7 14.7 13.3 12 13.3Z" fill="white"/></svg>
          USDT (TON)
        </div>
        <p class="crypto-qr-card-subtitle">TON Network (Low Fee)</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/USDT%20(TON).webp" alt="USDT TON QR">
        </div>
      </div>
      <p class="crypto-address" title="Click to copy address" onclick="copyCryptoText(this, 'UQDalQWmfsFTIEAT_t-urAoCCw_KzxBsRwcnfTZZfPCak2Ge')">UQDalQWmfsFTIEAT_t-urAoCCw_KzxBsRwcnfTZZfPCak2Ge</p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, 'UQDalQWmfsFTIEAT_t-urAoCCw_KzxBsRwcnfTZZfPCak2Ge')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Address
        </button>
        <div class="crypto-wallet-links">
          <a href="https://app.tonkeeper.com/transfer/UQDalQWmfsFTIEAT_t-urAoCCw_KzxBsRwcnfTZZfPCak2Ge" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Tonkeeper</a>
        </div>
      </div>
      <p class="crypto-hint">For wallets without direct link support (Binance, ZenGo, etc.): copy the address or scan the QR code in your app.</p>
    </div>

    <!-- BTC -->
    <div id="crypto-btc" class="crypto-panel" style="display: none;">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #F7931A;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#F7931A"/><path d="M14.7 10.5C15.1 10.1 15.3 9.5 15.2 8.8C15 7.6 13.9 6.8 12.5 6.8H9V17H13.2C14.7 17 15.8 16.1 16 14.7C16.1 13.7 15.6 12.8 14.7 12.4C15.2 12 15.4 11.2 14.7 10.5ZM11 8.5H12.5C13 8.5 13.5 8.9 13.5 9.4C13.5 9.9 13.1 10.3 12.5 10.3H11V8.5ZM13 15.2H11V12.1H13C13.6 12.1 14.1 12.6 14.1 13.2C14.1 13.8 13.6 15.2 13 15.2Z" fill="white"/></svg>
          BITCOIN (BTC)
        </div>
        <p class="crypto-qr-card-subtitle">Bitcoin Network (Native SegWit)</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/Bitcoin%20(BTC).webp" alt="BTC QR">
        </div>
      </div>
      <p class="crypto-address" title="Click to copy address" onclick="copyCryptoText(this, 'bc1q4myt8cj8a67twf6038mmaaes6xxst502lxe7kk')">bc1q4myt8cj8a67twf6038mmaaes6xxst502lxe7kk</p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, 'bc1q4myt8cj8a67twf6038mmaaes6xxst502lxe7kk')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Address
        </button>
        <div class="crypto-wallet-links">
          <a href="https://link.trustwallet.com/send?asset=c0&address=bc1q4myt8cj8a67twf6038mmaaes6xxst502lxe7kk" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Trust Wallet</a>
        </div>
      </div>
      <p class="crypto-hint">For wallets without direct link support (Binance, ZenGo, etc.): copy the address or scan the QR code in your app.</p>
    </div>

    <!-- SOL -->
    <div id="crypto-sol" class="crypto-panel" style="display: none;">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #9945FF;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#9945FF"/><path d="M7 15.5L8.5 14H17L15.5 15.5H7ZM7 11.5L8.5 10H17L15.5 11.5H7ZM7 7.5L8.5 9H17L15.5 7.5H7Z" stroke="white" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>
          SOLANA (SOL)
        </div>
        <p class="crypto-qr-card-subtitle">Solana Native Network</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/Solana%20(SOL).webp" alt="SOL QR">
        </div>
      </div>
      <p class="crypto-address" title="Click to copy address" onclick="copyCryptoText(this, '4cg4Exxajew3xr5oyDFuz6EseD8Eq7oN8Fibvrka7A5')">4cg4Exxajew3xr5oyDFuz6EseD8Eq7oN8Fibvrka7A5</p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, '4cg4Exxajew3xr5oyDFuz6EseD8Eq7oN8Fibvrka7A5')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Address
        </button>
        <div class="crypto-wallet-links">
          <a href="https://link.trustwallet.com/send?asset=c501&address=4cg4Exxajew3xr5oyDFuz6EseD8Eq7oN8Fibvrka7A5" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Trust Wallet</a>
          <a href="https://phantom.app/ul/v1/transfer?recipient=4cg4Exxajew3xr5oyDFuz6EseD8Eq7oN8Fibvrka7A5" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Phantom</a>
        </div>
      </div>
      <p class="crypto-hint">For wallets without direct link support (Binance, ZenGo, etc.): copy the address or scan the QR code in your app.</p>
    </div>

    <!-- ETH -->
    <div id="crypto-eth" class="crypto-panel" style="display: none;">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #627EEA;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#627EEA"/><path d="M12 4L6.5 13L12 16.5L17.5 13L12 4Z" fill="white" fill-opacity="0.9"/><path d="M12 17.5L6.5 14L12 20L17.5 14L12 17.5Z" fill="white"/></svg>
          ETHEREUM (ETH)
        </div>
        <p class="crypto-qr-card-subtitle">Ethereum Network (ERC20)</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/Ethereum%20(ETH%20%3A%20ERC20).webp" alt="ETH QR">
        </div>
      </div>
      <p class="crypto-address" title="Click to copy address" onclick="copyCryptoText(this, '0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4')">0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4</p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, '0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Address
        </button>
        <div class="crypto-wallet-links">
          <a href="https://link.trustwallet.com/send?asset=c60&address=0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Trust Wallet</a>
          <a href="https://metamask.app.link/send/0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">MetaMask</a>
        </div>
      </div>
      <p class="crypto-hint">For wallets without direct link support (Binance, ZenGo, etc.): copy the address or scan the QR code in your app.</p>
    </div>

    <!-- BNB -->
    <div id="crypto-bnb" class="crypto-panel" style="display: none;">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #F3BA2F;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#F3BA2F"/><path d="M12 6L14.2 8.2L12 10.4L9.8 8.2L12 6ZM7.8 10.2L10 12.4L7.8 14.6L5.6 12.4L7.8 10.2ZM16.2 10.2L18.4 12.4L16.2 14.6L14 12.4L16.2 10.2ZM12 14.4L14.2 16.6L12 18.8L9.8 16.6L12 14.4ZM12 11.2L13.2 12.4L12 13.6L10.8 12.4L12 11.2Z" fill="white"/></svg>
          BNB CHAIN
        </div>
        <p class="crypto-qr-card-subtitle">BNB Smart Chain (BEP20)</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/BNB%20(BEP20).webp" alt="BNB QR">
        </div>
      </div>
      <p class="crypto-address" title="Click to copy address" onclick="copyCryptoText(this, '0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4')">0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4</p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, '0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Address
        </button>
        <div class="crypto-wallet-links">
          <a href="https://link.trustwallet.com/send?asset=c20000714&address=0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Trust Wallet</a>
          <a href="https://metamask.app.link/send/0x04b972bD6deF9d97bEe305CC22FED8f04D9BcAC4" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">MetaMask</a>
        </div>
      </div>
      <p class="crypto-hint">For wallets without direct link support (Binance, ZenGo, etc.): copy the address or scan the QR code in your app.</p>
    </div>

    <!-- TRX -->
    <div id="crypto-trx" class="crypto-panel" style="display: none;">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #EF0027;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="10" fill="#EF0027"/><path d="M6.5 7.5L17.5 6L14.5 18L6.5 7.5ZM8.5 9L13.5 15.5L15.5 8L8.5 9Z" fill="white"/></svg>
          TRON (TRX)
        </div>
        <p class="crypto-qr-card-subtitle">TRON Network</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/TRON%20(TRX).webp" alt="TRX QR">
        </div>
      </div>
      <p class="crypto-address" title="Click to copy address" onclick="copyCryptoText(this, 'TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp')">TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp</p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, 'TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Address
        </button>
        <div class="crypto-wallet-links">
          <a href="https://link.trustwallet.com/send?asset=c195&address=TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Trust Wallet</a>
          <a href="tronlinkoutside://pull.activity?param=%7B%22action%22%3A%22transfer%22%2C%22protocol%22%3A%22TronLink%22%2C%22version%22%3A%221.0%22%2C%22toAddress%22%3A%22TAQBrzZuAvJ5Zga7touVzNGXXJykEVp7sp%22%2C%22amount%22%3A0%7D" class="btn btn-secondary crypto-btn">TronLink</a>
        </div>
      </div>
      <p class="crypto-hint">For wallets without direct link support (Binance, ZenGo, etc.): copy the address or scan the QR code in your app.</p>
    </div>

    <!-- Binance Pay -->
    <div id="crypto-binance-pay" class="crypto-panel" style="display: none;">
      <div class="crypto-qr-card">
        <div class="crypto-qr-card-label" style="color: #F0B90B;">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="#F0B90B"><path d="M12 6L14.2 8.2L12 10.4L9.8 8.2L12 6ZM7.8 10.2L10 12.4L7.8 14.6L5.6 12.4L7.8 10.2ZM16.2 10.2L18.4 12.4L16.2 14.6L14 12.4L16.2 10.2ZM12 14.4L14.2 16.6L12 18.8L9.8 16.6L12 14.4ZM12 11.2L13.2 12.4L12 13.6L10.8 12.4L12 11.2Z"/></svg>
          BINANCE PAY
        </div>
        <p class="crypto-qr-card-subtitle">Scan with Binance App (0% Fee)</p>
        <div class="crypto-qr-img-wrap">
          <img src="static/assets/crypto/binance_pay.webp" alt="Binance Pay QR">
        </div>
        <div class="crypto-pay-id">Alex8695</div>
      </div>
      <p class="crypto-address" title="Click to copy Binance ID" onclick="copyCryptoText(this, 'Alex8695')">Binance Pay Nickname/ID: <strong>Alex8695</strong></p>
      <div class="crypto-actions">
        <button type="button" class="btn btn-primary crypto-btn" onclick="copyCryptoText(this, 'Alex8695')">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2" ry="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
          Copy Binance Pay ID
        </button>
        <div class="crypto-wallet-links">
          <a href="https://app.binance.com/uni-qr/UbtLZX3K" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">Open in Binance App</a>
          <a href="https://www.binance.com/en/support/faq/3771bb743ee54151a2d255641d902b67" target="_blank" rel="noopener" class="btn btn-secondary crypto-btn">FAQ Guide</a>
        </div>
      </div>
      <p class="crypto-hint">Tap "Open in Binance App" or scan QR code in Binance App (Pay to: <strong>Alex8695</strong>)</p>
    </div>
    <p class="crypto-hint" style="margin-top: 14px; padding-top: 10px; border-top: 1px solid var(--line); font-size: 0.72rem;">Voluntary, non-refundable gift · Not tax-deductible · Does not grant a Commercial License, support SLA, or warranty · Blockchain transfers are irreversible — verify token &amp; network first (<a href="https://alextkdev.github.io/MacOSCleaner/privacy.html#donations">terms</a>).</p>
  </div>
</div>
`;

window.copyCryptoText = function (el, explicitVal) {
  if (el.dataset.copying) return;
  el.dataset.copying = 'true';
  let text = explicitVal || el.innerText.trim();
  if (text.includes(':') && !explicitVal) text = text.split(':').pop().trim();

  navigator.clipboard
    .writeText(text)
    .then(() => {
      const origHtml = el.innerHTML;
      const isButton = el.tagName === 'BUTTON';
      const isId = explicitVal === 'Alex8695';
      if (isButton) {
        el.classList.add('copied');
        el.innerHTML = `<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"></polyline></svg> ${isId ? 'ID Copied!' : 'Address Copied!'}`;
      } else {
        const origColor = el.style.color;
        el.style.color = '#26A17B';
        el.innerHTML = '<strong>Copied to clipboard!</strong>';
        setTimeout(() => {
          el.style.color = origColor;
        }, 1200);
      }
      setTimeout(() => {
        el.innerHTML = origHtml;
        if (isButton) el.classList.remove('copied');
        delete el.dataset.copying;
      }, 1500);
    })
    .catch((err) => {
      console.error('Copy failed', err);
      delete el.dataset.copying;
    });
};

function siteStaticPrefix() {
  const link = document.querySelector('link[rel="stylesheet"][href*="style.css"]');
  const href = link && link.getAttribute('href');
  if (!href) return 'static/';
  const i = href.indexOf('static/');
  return i >= 0 ? href.slice(0, i + 7) : 'static/';
}

function getOrInjectCryptoModal() {
  let cryptoModal = document.getElementById('crypto-modal');
  if (!cryptoModal) {
    const html = CRYPTO_MODAL_HTML.replaceAll('src="static/', 'src="' + siteStaticPrefix());
    document.body.insertAdjacentHTML('beforeend', html);
    cryptoModal = document.getElementById('crypto-modal');
    setupCryptoModalEvents(cryptoModal);
  }
  return cryptoModal;
}

function setupCryptoModalEvents(cryptoModal) {
  const closeBtn = cryptoModal.querySelector('#crypto-modal-close');
  const cryptoTabs = cryptoModal.querySelectorAll('#crypto-tabs .shot-tab');
  const panels = cryptoModal.querySelectorAll('.crypto-panel');

  const closeModal = () => {
    cryptoModal.classList.remove('show');
    if (cryptoModal.contains(document.activeElement)) {
      document.activeElement.blur();
    }
    cryptoModal.inert = true;
    cryptoModal.setAttribute('aria-hidden', 'true');
    setTimeout(() => {
      cryptoModal.style.display = 'none';
    }, 250);
    document.body.style.overflow = '';
  };

  if (closeBtn) closeBtn.addEventListener('click', closeModal);
  cryptoModal.addEventListener('click', (e) => {
    if (e.target === cryptoModal) closeModal();
  });

  cryptoTabs.forEach((tab) => {
    tab.addEventListener('click', () => {
      cryptoTabs.forEach((t) => t.classList.remove('active'));
      tab.classList.add('active');
      const cryptoId = tab.getAttribute('data-crypto');
      panels.forEach((p) => {
        p.style.display = p.id === 'crypto-' + cryptoId ? 'block' : 'none';
      });
    });
  });
}

document
  .querySelectorAll('#open-crypto-modal, #open-crypto-modal-support, [data-open-crypto]')
  .forEach((btn) => {
    btn.addEventListener('click', (e) => {
      e.preventDefault();
      const cryptoModal = getOrInjectCryptoModal();
      if (cryptoModal) {
        cryptoModal.inert = false;
        cryptoModal.style.display = 'flex';
        cryptoModal.setAttribute('aria-hidden', 'false');
        requestAnimationFrame(() => cryptoModal.classList.add('show'));
        document.body.style.overflow = 'hidden';
      }
    });
  });

// ===== Animated Stats Counters =====
function initStatCounters() {
  const statElements = document.querySelectorAll('.stat-num[data-count]');
  if (!statElements.length) return;

  const formatNum = (val) => val.toLocaleString('en-US');

  const animateCount = (el) => {
    const target = parseInt(el.getAttribute('data-count'), 10);
    const suffix = el.getAttribute('data-suffix') || '';
    if (isNaN(target)) return;
    if (target === 0 || reduceMotion.matches) {
      el.textContent = formatNum(target) + suffix;
      return;
    }

    const duration = 1000;
    const startTime = performance.now();
    const easeOutCubic = (t) => 1 - Math.pow(1 - t, 3);

    const update = (now) => {
      const elapsed = now - startTime;
      const progress = Math.min(elapsed / duration, 1);
      const current = Math.floor(easeOutCubic(progress) * target);
      el.textContent = formatNum(current) + suffix;

      if (progress < 1) {
        requestAnimationFrame(update);
      } else {
        el.textContent = formatNum(target) + suffix;
      }
    };

    requestAnimationFrame(update);
  };

  if (!('IntersectionObserver' in window)) {
    statElements.forEach((el) => {
      const target = parseInt(el.getAttribute('data-count'), 10);
      const suffix = el.getAttribute('data-suffix') || '';
      if (!isNaN(target)) el.textContent = formatNum(target) + suffix;
    });
    return;
  }

  const observer = new IntersectionObserver(
    (entries, obs) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          animateCount(entry.target);
          obs.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.2 }
  );

  statElements.forEach((el) => observer.observe(el));
}

function initPageEnhancements() {
  initStatCounters();
  initTerminalCopyButtons();
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', initPageEnhancements);
} else {
  initPageEnhancements();
}
