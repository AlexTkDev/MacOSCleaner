/* Subtle, self-contained New Year decoration (Santa hat on nav logo + mini garland).
 * To remove after the holidays: delete this file and its <script> tag from HTML pages.
 */
(function () {
  'use strict';

  var STYLE_ID = 'ny-festive-styles';
  var SVG_NS = 'http://www.w3.org/2000/svg';

  function injectStyles() {
    if (document.getElementById(STYLE_ID)) return;

    var style = document.createElement('style');
    style.id = STYLE_ID;
    style.textContent = [
      '.nav-brand.ny-festive { position: relative; }',
      '.ny-hat {',
      '  position: absolute;',
      '  top: -8px;',
      '  left: 2px;',
      '  width: 25px;',
      '  height: 19px;',
      '  pointer-events: none;',
      '  user-select: none;',
      '  z-index: 2;',
      '  transform: rotate(-8deg);',
      '  transform-origin: 50% 85%;',
      '  filter: drop-shadow(0 1px 2px rgba(0, 0, 0, 0.24));',
      '  transition: transform 0.25s cubic-bezier(0.22, 1, 0.36, 1);',
      '}',
      '.nav-brand.ny-festive:hover .ny-hat {',
      '  transform: rotate(-3deg) translateY(-1px);',
      '}',
      '.ny-garland {',
      '  display: block;',
      '  max-width: 1024px;',
      '  width: calc(100% - 56px);',
      '  height: 26px;',
      '  margin: -1px auto 0;',
      '  pointer-events: none;',
      '  user-select: none;',
      '  opacity: 0.92;',
      '  transition: opacity 0.2s ease;',
      '  -webkit-mask-image: linear-gradient(90deg, transparent 0, #000 22px, #000 calc(100% - 22px), transparent 100%);',
      '  mask-image: linear-gradient(90deg, transparent 0, #000 22px, #000 calc(100% - 22px), transparent 100%);',
      '}',
      '#main-nav.open .ny-garland { opacity: 0; }',
      '.ny-wire {',
      '  fill: none;',
      '  stroke: rgba(15, 17, 21, 0.26);',
      '  stroke-width: 1.25;',
      '  stroke-linecap: round;',
      '}',
      '[data-theme="dark"] .ny-wire { stroke: rgba(255, 255, 255, 0.22); }',
      '.ny-cap { fill: #525866; }',
      '[data-theme="dark"] .ny-cap { fill: #8f96a2; }',
      '.ny-bulb {',
      '  transform-box: fill-box;',
      '  transform-origin: center top;',
      '  animation: ny-twinkle var(--ny-dur, 4s) ease-in-out var(--ny-delay, 0s) infinite;',
      '}',
      '.ny-bulb--gold { color: #f5b82e; filter: drop-shadow(0 1px 3px rgba(245, 184, 46, 0.55)); }',
      '.ny-bulb--red { color: #ff4f5e; filter: drop-shadow(0 1px 3px rgba(255, 79, 94, 0.50)); }',
      '.ny-bulb--mint { color: #30c482; filter: drop-shadow(0 1px 3px rgba(48, 196, 130, 0.50)); }',
      '.ny-bulb--ice { color: #3ea6ff; filter: drop-shadow(0 1px 3px rgba(62, 166, 255, 0.50)); }',
      '[data-theme="dark"] .ny-bulb--gold { filter: drop-shadow(0 0 5px rgba(245, 184, 46, 0.85)); }',
      '[data-theme="dark"] .ny-bulb--red { filter: drop-shadow(0 0 5px rgba(255, 79, 94, 0.80)); }',
      '[data-theme="dark"] .ny-bulb--mint { filter: drop-shadow(0 0 5px rgba(48, 196, 130, 0.80)); }',
      '[data-theme="dark"] .ny-bulb--ice { filter: drop-shadow(0 0 5px rgba(62, 166, 255, 0.85)); }',
      '@keyframes ny-twinkle {',
      '  0%, 100% { opacity: 0.96; }',
      '  50% { opacity: 0.55; }',
      '}',
      '.ny-window-snow {',
      '  position: absolute;',
      '  top: 4.61%;',
      '  left: 4.89%;',
      '  width: 90.23%;',
      '  height: 86.47%;',
      '  pointer-events: none;',
      '  user-select: none;',
      '  z-index: 2;',
      '}',
      '.ny-snow-cap {',
      '  position: absolute;',
      '  top: 0;',
      '  left: 0;',
      '  width: 100%;',
      '  height: auto;',
      '  display: block;',
      '  transform: translateY(-55.6%);',
      '  overflow: visible;',
      '  filter: drop-shadow(0 2px 3px rgba(15, 23, 42, 0.22));',
      '}',
      '.ny-snow-drift {',
      '  fill: url(#ny-snow-grad);',
      '  stroke: rgba(120, 155, 195, 0.35);',
      '  stroke-width: 0.9;',
      '  stroke-linejoin: round;',
      '}',
      '[data-theme="dark"] .ny-snow-drift {',
      '  stroke: rgba(255, 255, 255, 0.14);',
      '  stroke-width: 0.6;',
      '}',
      '.ny-snowfall {',
      '  position: absolute;',
      '  inset: 0;',
      '  border-radius: 2.3% / 3.2%;',
      '  overflow: hidden;',
      '  pointer-events: none;',
      '  -webkit-mask-image: linear-gradient(180deg, transparent 0%, #000 10%, #000 78%, transparent 100%);',
      '  mask-image: linear-gradient(180deg, transparent 0%, #000 10%, #000 78%, transparent 100%);',
      '}',
      '.ny-flake {',
      '  position: absolute;',
      '  top: -6px;',
      '  border-radius: 50%;',
      '  background: rgba(255, 255, 255, 0.92);',
      '  box-shadow: 0 0 4px rgba(210, 232, 255, 0.6);',
      '  opacity: 0;',
      '  animation: ny-snow-fall var(--ny-fall-dur, 10s) linear var(--ny-fall-delay, 0s) infinite;',
      '  will-change: transform, opacity;',
      '}',
      '@keyframes ny-snow-fall {',
      '  0% { transform: translate3d(0, 0, 0); opacity: 0; }',
      '  12% { opacity: var(--ny-op, 0.45); }',
      '  35% { transform: translate3d(var(--ny-sway, 12px), 180px, 0); }',
      '  68% { transform: translate3d(calc(var(--ny-sway, 12px) * -0.6), 360px, 0); }',
      '  82% { opacity: var(--ny-op, 0.45); }',
      '  100% { transform: translate3d(var(--ny-sway, 12px), 560px, 0); opacity: 0; }',
      '}',
      '@media (max-width: 480px) {',
      '  .ny-garland { width: calc(100% - 44px); height: 22px; }',
      '}',
      '@media (prefers-reduced-motion: reduce) {',
      '  .ny-hat, .ny-garland { transition: none; }',
      '  .ny-bulb { animation: none; opacity: 0.92; }',
      '  .ny-snowfall { display: none; }',
      '}'
    ].join('\n');

    document.head.appendChild(style);
  }

  function svgEl(tag, attrs) {
    var el = document.createElementNS(SVG_NS, tag);
    if (attrs) {
      Object.keys(attrs).forEach(function (k) {
        el.setAttribute(k, attrs[k]);
      });
    }
    return el;
  }

  function buildSantaHat() {
    var svg = svgEl('svg', {
      'class': 'ny-hat',
      viewBox: '0 0 36 28',
      'aria-hidden': 'true',
      focusable: 'false'
    });

    var defs = svgEl('defs');
    var redGrad = svgEl('linearGradient', {
      id: 'ny-hat-red',
      x1: '0%',
      y1: '0%',
      x2: '100%',
      y2: '100%'
    });
    redGrad.appendChild(svgEl('stop', { offset: '0%', 'stop-color': '#ff453a' }));
    redGrad.appendChild(svgEl('stop', { offset: '100%', 'stop-color': '#d70015' }));

    var furGrad = svgEl('linearGradient', {
      id: 'ny-hat-fur',
      x1: '0%',
      y1: '0%',
      x2: '0%',
      y2: '100%'
    });
    furGrad.appendChild(svgEl('stop', { offset: '0%', 'stop-color': '#ffffff' }));
    furGrad.appendChild(svgEl('stop', { offset: '100%', 'stop-color': '#eceff4' }));

    defs.appendChild(redGrad);
    defs.appendChild(furGrad);
    svg.appendChild(defs);

    /* Crown curving gently left with soft highlight for depth */
    svg.appendChild(svgEl('path', {
      d: 'M7 20 C8.5 9.5 16.5 3.5 25.5 6.5 C21.5 8.5 18.5 11.5 17 14.5 C22.5 13.5 27.5 15.5 30 20 Z',
      fill: 'url(#ny-hat-red)'
    }));
    svg.appendChild(svgEl('path', {
      d: 'M11 16 C12.5 10.5 17.5 6.8 22.5 7.4',
      fill: 'none',
      stroke: 'rgba(255, 255, 255, 0.28)',
      'stroke-width': '1.2',
      'stroke-linecap': 'round'
    }));

    /* White fur brim with subtle outline so it stays legible on light glass */
    svg.appendChild(svgEl('rect', {
      x: '4.5',
      y: '18.2',
      width: '27',
      height: '6.2',
      rx: '3.1',
      fill: 'url(#ny-hat-fur)',
      stroke: 'rgba(15, 17, 21, 0.12)',
      'stroke-width': '0.7'
    }));

    /* Pom-pom at the tip */
    svg.appendChild(svgEl('circle', {
      cx: '26.5',
      cy: '6.5',
      r: '3.4',
      fill: 'url(#ny-hat-fur)',
      stroke: 'rgba(15, 17, 21, 0.12)',
      'stroke-width': '0.7'
    }));

    return svg;
  }

  function buildGarland() {
    var svg = svgEl('svg', {
      'class': 'ny-garland',
      viewBox: '0 0 1040 26',
      preserveAspectRatio: 'xMidYMin slice',
      'aria-hidden': 'true',
      focusable: 'false'
    });

    var arcs = 5;
    var arcWidth = 208;
    var wireSegments = [];
    for (var i = 0; i < arcs; i++) {
      var x0 = i * arcWidth;
      var cx = x0 + arcWidth / 2;
      var x1 = x0 + arcWidth;
      wireSegments.push(i === 0 ? 'M0,2 Q' + cx + ',13 ' + x1 + ',2' : 'Q' + cx + ',13 ' + x1 + ',2');
    }

    svg.appendChild(svgEl('path', {
      'class': 'ny-wire',
      d: wireSegments.join(' ')
    }));

    /* Three bulbs per quadratic arc at t = 0.22, 0.50, 0.78 */
    var offsets = [
      { dx: 45.8, y: 5.8 },
      { dx: 104.0, y: 7.5 },
      { dx: 162.2, y: 5.8 }
    ];
    var colors = ['gold', 'red', 'mint', 'ice'];
    var durations = ['3.4s', '4.1s', '3.8s', '4.7s', '5.2s'];
    var idx = 0;

    for (var a = 0; a < arcs; a++) {
      var baseX = a * arcWidth;
      for (var p = 0; p < offsets.length; p++) {
        var x = +(baseX + offsets[p].dx).toFixed(1);
        var y = offsets[p].y;
        var color = colors[idx % colors.length];
        var dur = durations[idx % durations.length];
        var delay = (-((idx * 0.65) % 4.2)).toFixed(2) + 's';

        var g = svgEl('g', {
          'class': 'ny-bulb ny-bulb--' + color,
          style: '--ny-dur:' + dur + ';--ny-delay:' + delay + ';'
        });

        /* Socket cap */
        g.appendChild(svgEl('rect', {
          'class': 'ny-cap',
          x: (x - 1.6).toFixed(1),
          y: y.toFixed(1),
          width: '3.2',
          height: '2.5',
          rx: '0.8'
        }));

        /* Teardrop bulb */
        var topY = y + 2.3;
        g.appendChild(svgEl('path', {
          d: 'M' + x + ',' + topY.toFixed(1) +
            ' C' + (x + 2.7).toFixed(1) + ',' + (topY + 1.4).toFixed(1) +
            ' ' + (x + 2.7).toFixed(1) + ',' + (topY + 5.8).toFixed(1) +
            ' ' + x + ',' + (topY + 7.2).toFixed(1) +
            ' C' + (x - 2.7).toFixed(1) + ',' + (topY + 5.8).toFixed(1) +
            ' ' + (x - 2.7).toFixed(1) + ',' + (topY + 1.4).toFixed(1) +
            ' ' + x + ',' + topY.toFixed(1) + ' Z',
          fill: 'currentColor'
        }));

        /* Specular glint */
        g.appendChild(svgEl('ellipse', {
          cx: (x - 0.7).toFixed(1),
          cy: (topY + 3.0).toFixed(1),
          rx: '0.6',
          ry: '1.3',
          fill: 'rgba(255, 255, 255, 0.55)'
        }));

        svg.appendChild(g);
        idx++;
      }
    }

    return svg;
  }

  function buildWindowSnow() {
    var wrap = document.createElement('div');
    wrap.className = 'ny-window-snow';
    wrap.setAttribute('aria-hidden', 'true');

    var svg = svgEl('svg', {
      'class': 'ny-snow-cap',
      viewBox: '0 0 1000 36',
      'aria-hidden': 'true',
      focusable: 'false'
    });

    var defs = svgEl('defs');
    var grad = svgEl('linearGradient', {
      id: 'ny-snow-grad',
      x1: '0%',
      y1: '0%',
      x2: '0%',
      y2: '100%'
    });
    grad.appendChild(svgEl('stop', { offset: '0%', 'stop-color': '#ffffff' }));
    grad.appendChild(svgEl('stop', { offset: '100%', 'stop-color': '#e6f0fa' }));
    defs.appendChild(grad);
    svg.appendChild(defs);

    /* Four light snow patches along top bezel (baseline y = 20), avoiding traffic lights and title */
    var drifts = [
      'M12,21 C15,15.5 22,12 38,11.5 C58,11 76,14 96,13.5 C122,13 144,15.5 168,20 C142,22.5 112,21.5 82,22.5 C54,23.5 30,22 12,21 Z',
      'M266,20 C286,15 314,13 340,14.5 C366,16 388,16.5 410,20 C384,22 356,21.5 330,22.5 C304,23 284,21.5 266,20 Z',
      'M576,20 C596,15.5 620,13.5 646,15 C670,16.5 688,17 706,20 C684,22 660,21.5 636,22 C612,22.5 592,21.5 576,20 Z',
      'M806,20 C834,15.5 864,13.5 896,14.5 C928,15.5 964,12.5 988,20.5 C972,22.5 942,23 912,22 C878,21 840,22.5 806,20 Z'
    ];
    drifts.forEach(function (d) {
      svg.appendChild(svgEl('path', {
        'class': 'ny-snow-drift',
        d: d
      }));
    });
    wrap.appendChild(svg);

    var snowfall = document.createElement('div');
    snowfall.className = 'ny-snowfall';
    var flakes = [
      { left: 5, size: 2.4, op: 0.42, dur: 9.2, delay: -2.1, sway: 10 },
      { left: 11, size: 3.1, op: 0.34, dur: 11.4, delay: -6.8, sway: -12 },
      { left: 17, size: 2.1, op: 0.48, dur: 8.6, delay: -4.3, sway: 8 },
      { left: 23, size: 2.8, op: 0.30, dur: 12.6, delay: -9.5, sway: 14 },
      { left: 30, size: 3.4, op: 0.40, dur: 10.2, delay: -1.4, sway: -9 },
      { left: 37, size: 2.2, op: 0.52, dur: 8.9, delay: -5.7, sway: 11 },
      { left: 43, size: 2.9, op: 0.28, dur: 13.1, delay: -7.9, sway: -13 },
      { left: 50, size: 2.5, op: 0.44, dur: 9.8, delay: -3.2, sway: 9 },
      { left: 56, size: 3.5, op: 0.36, dur: 11.8, delay: -8.4, sway: -10 },
      { left: 63, size: 2.0, op: 0.50, dur: 8.4, delay: -0.9, sway: 12 },
      { left: 69, size: 2.7, op: 0.32, dur: 12.2, delay: -6.1, sway: -11 },
      { left: 75, size: 3.2, op: 0.46, dur: 10.5, delay: -4.6, sway: 13 },
      { left: 82, size: 2.3, op: 0.38, dur: 9.5, delay: -10.2, sway: -8 },
      { left: 88, size: 3.0, op: 0.54, dur: 11.0, delay: -2.8, sway: 10 },
      { left: 93, size: 2.4, op: 0.29, dur: 13.6, delay: -7.2, sway: -12 },
      { left: 96, size: 2.8, op: 0.41, dur: 9.9, delay: -5.1, sway: 8 }
    ];

    flakes.forEach(function (f) {
      var el = document.createElement('span');
      el.className = 'ny-flake';
      el.style.left = f.left + '%';
      el.style.width = f.size + 'px';
      el.style.height = f.size + 'px';
      el.style.setProperty('--ny-op', String(f.op));
      el.style.setProperty('--ny-fall-dur', f.dur + 's');
      el.style.setProperty('--ny-fall-delay', f.delay + 's');
      el.style.setProperty('--ny-sway', f.sway + 'px');
      snowfall.appendChild(el);
    });
    wrap.appendChild(snowfall);

    return wrap;
  }

  function init() {
    var nav = document.getElementById('main-nav');
    if (!nav) return;

    injectStyles();

    var brand = nav.querySelector('.nav-brand');
    if (brand && !brand.querySelector('.ny-hat')) {
      brand.classList.add('ny-festive');
      brand.appendChild(buildSantaHat());
    }

    var container = nav.querySelector('.container');
    if (container && !nav.querySelector('.ny-garland')) {
      container.insertAdjacentElement('afterend', buildGarland());
    }

    var heroWindow = document.querySelector('.hero-window');
    if (heroWindow && !heroWindow.querySelector('.ny-window-snow')) {
      heroWindow.appendChild(buildWindowSnow());
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init, { once: true });
  } else {
    init();
  }
})();
