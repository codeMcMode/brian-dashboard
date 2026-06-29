/**
 * Brian Dashboard — main application logic
 * Lightweight, config-driven, elderly-friendly
 */

(function () {
  'use strict';

  const ACTION_API = 'http://127.0.0.1:8766';
  const MEDIA_API = 'http://127.0.0.1:8765';
  const IMAGE_EXTS = ['.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'];
  const VIDEO_EXTS = ['.mp4', '.webm', '.ogg', '.mov', '.avi', '.mkv'];

  let config = null;
  let adminMode = false;
  let watchdogStopped = false;
  let currentGallery = null;
  let modalResolve = null;

  // DOM refs
  const $ = (sel) => document.querySelector(sel);
  const $$ = (sel) => document.querySelectorAll(sel);

  // --- Init ---
  async function init() {
    try {
      const resp = await fetch('apps.json');
      config = await resp.json();
    } catch (e) {
      console.error('Failed to load apps.json', e);
      config = { title: 'Welcome back Brian', sections: [], systemActions: [] };
    }

    applyConfig();
    startClock();
    loadWeather();
    bindEvents();
    checkAdminShortcut();
  }

  function applyConfig() {
    $('#dashboard-title').textContent = config.title || 'Welcome back Brian';

    if (config.help) {
      $('#help-message').textContent = config.help.message || '';
      $('#help-name').textContent = config.help.name || 'Mike';
      $('#help-phone-link').textContent = config.help.phone || '';
      $('#help-phone-link').href = 'tel:' + (config.help.phone || '').replace(/\s/g, '');
      $('#help-detail-message').textContent = config.help.message || '';
      $('#help-detail-name').textContent = config.help.name || 'Mike';
      $('#help-detail-phone').textContent = config.help.phone || '';
      $('#help-detail-phone').href = 'tel:' + (config.help.phone || '').replace(/\s/g, '');
    }

    renderSections();
    renderSystemActions();
  }

  // --- Clock ---
  function startClock() {
    updateClock();
    setInterval(updateClock, 1000);
  }

  function updateClock() {
    const now = new Date();
    const days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    const months = ['January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'];

    $('#current-day').textContent = days[now.getDay()];
    $('#current-date').textContent =
      now.getDate() + ' ' + months[now.getMonth()] + ' ' + now.getFullYear();

    const h = String(now.getHours()).padStart(2, '0');
    const m = String(now.getMinutes()).padStart(2, '0');
    $('#current-time').textContent = h + ':' + m;
  }

  // --- Weather ---
  async function loadWeather() {
    const el = $('#weather-text');
    const w = config.weather;

    if (!w || !w.enabled) {
      el.textContent = 'Weather unavailable';
      return;
    }

    if (!w.location) {
      el.textContent = 'Weather unavailable — set location in apps.json';
      return;
    }

    // API key comes from local server env, not exposed in config
    try {
      const resp = await fetch(ACTION_API + '/weather', { signal: AbortSignal.timeout(5000) });
      if (!resp.ok) throw new Error('Weather API unavailable');
      const data = await resp.json();
      if (data.error) {
        el.textContent = 'Weather unavailable';
        return;
      }
      el.textContent = data.description + (data.temp != null ? ', ' + Math.round(data.temp) + '°C' : '');
    } catch {
      el.textContent = 'Weather unavailable';
    }
  }

  // --- Render sections ---
  function renderSections() {
    const container = $('#sections-container');
    container.innerHTML = '';

    (config.sections || []).forEach(function (section) {
      const sec = document.createElement('section');
      sec.className = 'section';
      sec.id = 'section-' + section.id;

      const title = document.createElement('h2');
      title.className = 'section-title';
      title.textContent = section.title;
      sec.appendChild(title);

      const grid = document.createElement('div');
      grid.className = 'button-grid' + (section.id === 'main' ? ' button-grid-main' : '');

      (section.items || []).forEach(function (item) {
        grid.appendChild(createButton(item));
      });

      sec.appendChild(grid);
      container.appendChild(sec);
    });
  }

  function renderSystemActions() {
    const container = $('#system-actions');
    container.innerHTML = '';

    (config.systemActions || []).forEach(function (item) {
      const btn = createButton(item);
      btn.classList.add('dash-btn-system');
      container.appendChild(btn);
    });
  }

  function createButton(item) {
    const btn = document.createElement('button');
    btn.className = 'dash-btn';
    btn.type = 'button';
    btn.dataset.id = item.id;
    btn.dataset.type = item.type;

    if (!item.url && item.type === 'url') {
      btn.classList.add('dash-btn-placeholder');
      btn.title = item.placeholderNote || 'URL not configured — edit apps.json';
    }

    const iconPath = item.icon ? '../assets/icons/' + item.icon : null;
    if (iconPath) {
      const img = document.createElement('img');
      img.className = 'dash-btn-icon';
      img.src = iconPath;
      img.alt = '';
      img.onerror = function () {
        img.replaceWith(createIconFallback(item.label));
      };
      btn.appendChild(img);
    } else {
      btn.appendChild(createIconFallback(item.label));
    }

    const label = document.createElement('span');
    label.className = 'dash-btn-label';
    label.textContent = item.label;
    btn.appendChild(label);

    btn.addEventListener('click', function () {
      handleItemClick(item);
    });

    return btn;
  }

  function createIconFallback(label) {
    const div = document.createElement('div');
    div.className = 'dash-btn-icon-fallback';
    div.textContent = (label || '?').charAt(0).toUpperCase();
    div.setAttribute('aria-hidden', 'true');
    return div;
  }

  // --- Item actions ---
  async function handleItemClick(item) {
    switch (item.type) {
      case 'url':
        if (!item.url) {
          await showConfirm({
            title: 'Not set up yet',
            message: item.placeholderNote || 'This link has not been configured yet. Ask Mike to set it up.',
            yesLabel: 'OK',
            noLabel: 'Close',
            defaultNo: true,
            hideYes: false
          });
          return;
        }
        if (item.confirmMessage) {
          const ok = await showConfirm({
            title: 'Before you continue',
            message: item.confirmMessage,
            yesLabel: 'Open website',
            noLabel: 'Go back'
          });
          if (!ok) return;
        }
        openUrl(item.url);
        break;

      case 'gallery':
        openGallery(item);
        break;

      case 'local-folder':
        apiAction('open-folder', { path: item.folder || item.path });
        break;

      case 'system-action':
        const confirmed = await showConfirm({
          title: item.label,
          message: item.confirmMessage || 'Are you sure?',
          yesLabel: 'Yes',
          noLabel: 'No, go back',
          systemAction: true
        });
        if (confirmed) {
          apiAction(item.action);
        }
        break;

      case 'help':
        showView('view-help');
        break;

      default:
        console.warn('Unknown item type:', item.type);
    }
  }

  function openUrl(url) {
    fetch(ACTION_API + '/action', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ action: 'open-url', params: { url: url } })
    }).catch(function () {
      window.open(url, '_blank', 'noopener');
    });
  }

  // --- Gallery ---
  async function openGallery(item) {
    currentGallery = item;
    const isVideo = item.mediaType === 'video';
    $('#gallery-title').textContent = item.label;
    $('#gallery-grid').innerHTML = '';
    $('#gallery-status').textContent = 'Loading…';
    $('#gallery-status').hidden = false;
    showView('view-gallery');

    const folder = item.folder || (isVideo ? '~/Videos' : '~/Pictures');
    const mediaType = isVideo ? 'videos' : 'pictures';

    try {
      const resp = await fetch(
        MEDIA_API + '/list?type=' + mediaType,
        { signal: AbortSignal.timeout(8000) }
      );
      if (!resp.ok) throw new Error('Media server unavailable');
      const data = await resp.json();

      if (!data.items || data.items.length === 0) {
        $('#gallery-status').textContent = 'No ' + (isVideo ? 'videos' : 'photos') + ' found in ' + folder + '.';
        return;
      }

      $('#gallery-status').hidden = true;
      renderGalleryItems(data.items, isVideo);
    } catch {
      $('#gallery-status').textContent =
        'Could not load gallery. Opening folder instead…';
      setTimeout(function () {
        apiAction('open-folder', { path: folder });
        showView('view-home');
      }, 2000);
    }
  }

  function renderGalleryItems(items, isVideo) {
    const grid = $('#gallery-grid');
    grid.innerHTML = '';

    items.forEach(function (entry) {
      const cell = document.createElement('button');
      cell.className = 'gallery-item';
      cell.type = 'button';

      if (entry.type === 'folder') {
        const folderIcon = document.createElement('div');
        folderIcon.className = 'gallery-folder';
        folderIcon.textContent = '📁';
        cell.appendChild(folderIcon);
      } else if (isVideo) {
        const thumb = document.createElement('div');
        thumb.className = 'gallery-folder';
        thumb.textContent = '▶';
        cell.appendChild(thumb);
      } else {
        const img = document.createElement('img');
        img.className = 'gallery-thumb';
        img.src = MEDIA_API + '/file?path=' + encodeURIComponent(entry.path);
        img.alt = entry.name;
        img.loading = 'lazy';
        cell.appendChild(img);
      }

      const lbl = document.createElement('div');
      lbl.className = 'gallery-item-label';
      lbl.textContent = entry.name;
      cell.appendChild(lbl);

      cell.addEventListener('click', function () {
        if (entry.type === 'folder') {
          // For v1, folders are flat-listed; future: navigate into subfolder
          return;
        }
        if (isVideo) {
          showFullscreenVideo(MEDIA_API + '/file?path=' + encodeURIComponent(entry.path));
        } else {
          showFullscreenImage(MEDIA_API + '/file?path=' + encodeURIComponent(entry.path), entry.name);
        }
      });

      grid.appendChild(cell);
    });
  }

  function showFullscreenImage(src, alt) {
    const view = $('#view-fullscreen');
    const img = $('#fullscreen-image');
    const vid = $('#fullscreen-video');
    vid.hidden = true;
    vid.pause();
    img.hidden = false;
    img.src = src;
    img.alt = alt || 'Photo';
    view.hidden = false;
  }

  function showFullscreenVideo(src) {
    const view = $('#view-fullscreen');
    const img = $('#fullscreen-image');
    const vid = $('#fullscreen-video');
    img.hidden = true;
    vid.hidden = false;
    vid.src = src;
    view.hidden = false;
    vid.play().catch(function () {});
  }

  function hideFullscreen() {
    const view = $('#view-fullscreen');
    const vid = $('#fullscreen-video');
    vid.pause();
    vid.src = '';
    view.hidden = true;
  }

  // --- Views ---
  function showView(viewId) {
    $$('.view').forEach(function (v) {
      v.classList.remove('view-active');
      v.hidden = true;
    });
    const view = $('#' + viewId);
    if (view) {
      view.classList.add('view-active');
      view.hidden = false;
    }
  }

  // --- Modal ---
  function showConfirm(opts) {
    return new Promise(function (resolve) {
      modalResolve = resolve;
      const overlay = $('#modal-overlay');
      const modal = overlay.querySelector('.modal');

      $('#modal-title').textContent = opts.title || 'Confirm';
      $('#modal-message').textContent = opts.message || '';

      const yesBtn = $('#modal-yes');
      const noBtn = $('#modal-no');

      yesBtn.textContent = opts.yesLabel || 'Yes';
      noBtn.textContent = opts.noLabel || 'No, go back';

      if (opts.systemAction) {
        modal.classList.add('modal-system');
      } else {
        modal.classList.remove('modal-system');
      }

      overlay.hidden = false;
      noBtn.focus();
    });
  }

  function closeModal(result) {
    $('#modal-overlay').hidden = true;
    if (modalResolve) {
      modalResolve(result);
      modalResolve = null;
    }
  }

  // --- PIN / Admin ---
  function showPinPrompt() {
    return new Promise(function (resolve) {
      const overlay = $('#pin-overlay');
      const input = $('#pin-input');
      const error = $('#pin-error');

      input.value = '';
      error.hidden = true;
      overlay.hidden = false;
      input.focus();

      function submit() {
        verifyPin(input.value).then(function (ok) {
          if (ok) {
            overlay.hidden = true;
            resolve(true);
          } else {
            error.hidden = false;
            input.value = '';
            input.focus();
          }
        });
      }

      $('#pin-submit').onclick = submit;
      $('#pin-cancel').onclick = function () {
        overlay.hidden = true;
        resolve(false);
      };
      input.onkeydown = function (e) {
        if (e.key === 'Enter') submit();
        if (e.key === 'Escape') {
          overlay.hidden = true;
          resolve(false);
        }
      };
    });
  }

  async function verifyPin(pin) {
    try {
      const resp = await fetch(ACTION_API + '/verify-pin', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ pin: pin })
      });
      const data = await resp.json();
      return data.ok === true;
    } catch {
      // Offline fallback — default PIN 1234 (insecure, documented)
      return pin === '1234';
    }
  }

  async function enterAdminMode() {
    const ok = await showPinPrompt();
    if (ok) {
      adminMode = true;
      showView('view-admin');
      notifyWatchdog('admin-active');
    }
  }

  function checkAdminShortcut() {
    document.addEventListener('keydown', function (e) {
      if (e.ctrlKey && e.altKey && e.key.toLowerCase() === 'm') {
        e.preventDefault();
        enterAdminMode();
      }
    });
  }

  async function handleAdminAction(action) {
    const status = $('#admin-status');

    switch (action) {
      case 'exit-dashboard':
        const exitOk = await showConfirm({
          title: 'Exit Dashboard',
          message: 'This will close the dashboard. Brian will see the normal desktop unless kiosk mode is active.',
          yesLabel: 'Exit',
          noLabel: 'Cancel',
          systemAction: true
        });
        if (exitOk) {
          notifyWatchdog('stop');
          apiAction('exit-dashboard');
        }
        break;

      case 'open-desktop':
        notifyWatchdog('stop');
        apiAction('open-desktop');
        status.textContent = 'Opening desktop…';
        break;

      case 'run-update':
        status.textContent = 'Running update…';
        try {
          const resp = await fetch(ACTION_API + '/update', { method: 'POST' });
          const data = await resp.json();
          status.textContent = data.message || 'Update complete.';
        } catch {
          status.textContent = 'Update failed. Run update-dashboard.sh manually.';
        }
        break;

      case 'reload':
        location.reload();
        break;

      case 'open-config':
        apiAction('open-config');
        status.textContent = 'Opening config folder…';
        break;

      case 'remote-status':
        showView('view-help');
        break;

      case 'stop-watchdog':
        const stopOk = await showConfirm({
          title: 'Stop Watchdog',
          message: 'The watchdog will stop relaunching the dashboard. Use this for maintenance only.',
          yesLabel: 'Stop watchdog',
          noLabel: 'Cancel',
          systemAction: true
        });
        if (stopOk) {
          watchdogStopped = true;
          notifyWatchdog('stop');
          status.textContent = 'Watchdog stopped.';
        }
        break;
    }
  }

  // --- API helpers ---
  async function apiAction(action, params) {
    try {
      await fetch(ACTION_API + '/action', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ action: action, params: params || {} })
      });
    } catch (e) {
      console.warn('Action API unavailable:', action, e);
    }
  }

  function notifyWatchdog(signal) {
    apiAction('watchdog-signal', { signal: signal });
  }

  // --- Events ---
  function bindEvents() {
    $('#admin-cog').addEventListener('click', enterAdminMode);

    $('#modal-no').addEventListener('click', function () {
      closeModal(false);
    });
    $('#modal-yes').addEventListener('click', function () {
      closeModal(true);
    });

    $('#gallery-back').addEventListener('click', function () {
      showView('view-home');
    });

    $('#fullscreen-back').addEventListener('click', hideFullscreen);

    $('#help-back').addEventListener('click', function () {
      showView('view-home');
    });

    $('#admin-back').addEventListener('click', function () {
      adminMode = false;
      showView('view-home');
    });

    $('#btn-remote-support').addEventListener('click', function () {
      showView('view-help');
    });

    $$('[data-admin]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        handleAdminAction(btn.dataset.admin);
      });
    });

    // Prevent accidental F11 / common exit shortcuts for Brian (admin can still use cog)
    document.addEventListener('keydown', function (e) {
      if (adminMode) return;
      if (e.key === 'F11' || (e.altKey && e.key === 'F4')) {
        e.preventDefault();
      }
    });
  }

  // --- Start ---
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
