/**
 * Brian Dashboard — main application logic
 * Lightweight, config-driven, elderly-friendly
 */

(function () {
  'use strict';

  const ACTION_API = 'http://127.0.0.1:8765';
  const MEDIA_API = 'http://127.0.0.1:8767';
  const WEATHER_CACHE_KEY = 'brian-dashboard-weather';
  const ICON_BASE = 'assets/icons/';
  const GENERIC_ICON = ICON_BASE + 'generic.svg';

  const WMO_MAP = {
    0:  { label: 'Sunny', icon: 'sunny' },
    1:  { label: 'Mainly clear', icon: 'mainly-clear' },
    2:  { label: 'Mainly clear', icon: 'mainly-clear' },
    3:  { label: 'Cloudy', icon: 'cloudy' },
    45: { label: 'Foggy', icon: 'foggy' },
    48: { label: 'Foggy', icon: 'foggy' },
    51: { label: 'Drizzle', icon: 'drizzle' },
    53: { label: 'Drizzle', icon: 'drizzle' },
    55: { label: 'Drizzle', icon: 'drizzle' },
    61: { label: 'Rain', icon: 'rain' },
    63: { label: 'Rain', icon: 'rain' },
    65: { label: 'Heavy rain', icon: 'heavy-rain' },
    66: { label: 'Rain', icon: 'rain' },
    67: { label: 'Rain', icon: 'rain' },
    71: { label: 'Snow', icon: 'snow' },
    73: { label: 'Snow', icon: 'snow' },
    75: { label: 'Snow', icon: 'snow' },
    77: { label: 'Snow', icon: 'snow' },
    80: { label: 'Rain', icon: 'rain' },
    81: { label: 'Rain', icon: 'rain' },
    82: { label: 'Heavy rain', icon: 'heavy-rain' },
    85: { label: 'Snow', icon: 'snow' },
    86: { label: 'Snow', icon: 'snow' },
    95: { label: 'Storm', icon: 'storm' },
    96: { label: 'Storm', icon: 'storm' },
    99: { label: 'Storm', icon: 'storm' }
  };

  let config = null;
  let adminMode = false;
  let currentGallery = null;
  let modalResolve = null;
  let weatherTimer = null;

  const $ = (sel) => document.querySelector(sel);
  const $$ = (sel) => document.querySelectorAll(sel);

  // --- Init ---
  async function loadConfig() {
    try {
      const resp = await fetch(ACTION_API + '/config', { signal: AbortSignal.timeout(5000) });
      if (resp.ok) {
        return await resp.json();
      }
    } catch (e) {
      console.warn('Action server config unavailable, using defaults.', e);
    }
    try {
      const resp = await fetch('apps.json');
      return await resp.json();
    } catch (e) {
      console.error('Failed to load apps.json', e);
      return { title: 'Welcome back Brian', sections: [], systemActions: [] };
    }
  }

  async function init() {
    config = await loadConfig();

    applyConfig();
    startClock();
    initWeather();
    bindEvents();
    checkAdminShortcut();
  }

  function applyConfig() {
    $('#dashboard-title').textContent = config.title || 'Welcome back Brian';

    if (config.help) {
      $('#help-message').textContent = config.help.message || '';
      $('#help-name').textContent = config.help.name || 'Mike';
      $('#help-phone-link').textContent = config.help.phone || '';
      $('#help-detail-message').textContent = config.help.message || '';
      $('#help-detail-name').textContent = config.help.name || 'Mike';
      $('#help-detail-phone').textContent = config.help.phone || '';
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

  // --- Weather (Open-Meteo) ---
  function initWeather() {
    const cached = loadWeatherCache();
    if (cached) displayWeather(cached);
    fetchWeather();
    const mins = (config.weather && config.weather.refreshMinutes) || 30;
    if (weatherTimer) clearInterval(weatherTimer);
    weatherTimer = setInterval(fetchWeather, mins * 60 * 1000);
  }

  function loadWeatherCache() {
    try {
      const raw = localStorage.getItem(WEATHER_CACHE_KEY);
      return raw ? JSON.parse(raw) : null;
    } catch {
      return null;
    }
  }

  function saveWeatherCache(data) {
    try {
      localStorage.setItem(WEATHER_CACHE_KEY, JSON.stringify(data));
    } catch { /* ignore */ }
  }

  function wmoToCondition(code) {
    return WMO_MAP[code] || { label: 'Cloudy', icon: 'cloudy' };
  }

  function displayWeather(data) {
    const loc = $('#weather-location');
    const temp = $('#weather-temp');
    const cond = $('#weather-condition');
    const hilo = $('#weather-hilo');
    const icon = $('#weather-icon');

    if (data.error) {
      if (!loadWeatherCache()) {
        cond.textContent = data.error;
        temp.textContent = '';
        hilo.textContent = '';
      }
      return;
    }

    loc.textContent = data.locationName || '';
    temp.textContent = data.temp != null ? Math.round(data.temp) + '°C' : '—';
    cond.textContent = data.label || '';
    hilo.textContent = data.hi != null && data.lo != null
      ? 'High ' + Math.round(data.hi) + '° · Low ' + Math.round(data.lo) + '°'
      : '';
    icon.src = ICON_BASE + 'weather/' + (data.icon || 'cloudy') + '.svg';
    icon.alt = data.label || 'Weather';
  }

  async function fetchWeather() {
    const w = config.weather;

    if (!w || !w.enabled) {
      displayWeather({ error: 'Weather unavailable' });
      return;
    }

    if (w.latitude == null || w.longitude == null || w.latitude === '' || w.longitude === '') {
      displayWeather({ error: 'Set weather location in local config' });
      return;
    }

    const url =
      'https://api.open-meteo.com/v1/forecast?' +
      'latitude=' + encodeURIComponent(w.latitude) +
      '&longitude=' + encodeURIComponent(w.longitude) +
      '&current=temperature_2m,weather_code' +
      '&daily=temperature_2m_max,temperature_2m_min' +
      '&timezone=auto&forecast_days=1';

    try {
      const resp = await fetch(url, { signal: AbortSignal.timeout(10000) });
      if (!resp.ok) throw new Error('fetch failed');
      const json = await resp.json();
      const code = json.current.weather_code;
      const mapped = wmoToCondition(code);
      const result = {
        locationName: w.locationName || '',
        temp: json.current.temperature_2m,
        label: mapped.label,
        icon: mapped.icon,
        hi: json.daily.temperature_2m_max[0],
        lo: json.daily.temperature_2m_min[0]
      };
      saveWeatherCache(result);
      displayWeather(result);
    } catch {
      const cached = loadWeatherCache();
      if (cached) {
        displayWeather(cached);
      } else {
        displayWeather({ error: 'Weather unavailable' });
      }
    }
  }

  // --- Render sections ---
  function renderSections() {
    const container = $('#sections-container');
    container.innerHTML = '';

    (config.sections || []).forEach(function (section) {
      const sec = document.createElement('section');
      sec.className = 'section' + (section.id === 'main' ? ' section-main' : '');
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

    const unconfigured = item.type === 'url' && !item.url;
    if (unconfigured) {
      btn.classList.add('dash-btn-unconfigured');
      btn.title = item.placeholderNote || 'Not set up yet — edit local config';
    }

    const iconWrap = document.createElement('div');
    iconWrap.className = 'dash-btn-icon-wrap';

    const img = document.createElement('img');
    img.className = 'dash-btn-icon';
    img.src = item.icon ? ICON_BASE + item.icon : GENERIC_ICON;
    img.alt = '';
    img.onerror = function () {
      img.src = GENERIC_ICON;
    };
    iconWrap.appendChild(img);
    btn.appendChild(iconWrap);

    const label = document.createElement('span');
    label.className = 'dash-btn-label';
    label.textContent = item.label;
    btn.appendChild(label);

    btn.addEventListener('click', function () {
      flashButton(btn);
      handleItemClick(item, btn);
    });

    return btn;
  }

  function flashButton(btn) {
    btn.classList.add('dash-btn--pressed');
    setTimeout(function () {
      btn.classList.remove('dash-btn--pressed');
    }, 200);
  }

  // --- Item actions ---
  async function handleItemClick(item) {
    switch (item.type) {
      case 'url':
        if (!item.url || !item.url.trim()) {
          await showInfo({
            title: 'Not set up yet',
            message: 'This button has not been set up yet.'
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
        await openUrl(item.url.trim());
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

  async function openUrl(url) {
    try {
      const resp = await fetch(ACTION_API + '/open-url', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ url: url })
      });
      const data = await resp.json();
      if (!resp.ok || !data.ok) {
        await showInfo({
          title: 'Could not open website',
          message: 'The website could not be opened. Please try again or phone Mike for help.'
        });
      }
    } catch {
      await showInfo({
        title: 'Could not open website',
        message: 'The computer could not start the web browser. Please phone Mike for help.'
      });
    }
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
        $('#gallery-status').textContent = 'No ' + (isVideo ? 'videos' : 'photos') + ' found yet.';
        return;
      }

      $('#gallery-status').hidden = true;
      renderGalleryItems(data.items, isVideo);
    } catch {
      $('#gallery-status').textContent = 'Could not load gallery. Opening folder instead…';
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
        folderIcon.innerHTML = '<img src="' + ICON_BASE + 'photos.svg" alt="" width="48" height="48" />';
        cell.appendChild(folderIcon);
      } else if (isVideo) {
        const thumb = document.createElement('div');
        thumb.className = 'gallery-folder';
        thumb.innerHTML = '<img src="' + ICON_BASE + 'videos.svg" alt="" width="48" height="48" />';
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
        if (entry.type === 'folder') return;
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

  // --- Modals ---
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

  function showInfo(opts) {
    return new Promise(function (resolve) {
      $('#info-title').textContent = opts.title || '';
      $('#info-message').textContent = opts.message || '';
      $('#info-overlay').hidden = false;
      $('#info-ok').focus();

      $('#info-ok').onclick = function () {
        $('#info-overlay').hidden = true;
        resolve(true);
      };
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
        status.textContent = 'Checking for updates…';
        try {
          const resp = await fetch(ACTION_API + '/update', { method: 'POST' });
          const data = await resp.json();
          if (data.ok) {
            status.textContent = data.message || 'Dashboard updated successfully.';
            if (data.updated) {
              status.textContent += ' Reloading…';
              setTimeout(function () { location.reload(); }, 2000);
            }
          } else {
            status.textContent = data.message ||
              'Update failed. The previous version is still running.';
          }
        } catch {
          status.textContent = 'Update failed. The previous version is still running.';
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

  async function showRemoteSupportModal() {
    const phone = (config.help && config.help.phone) || '07836 737007';
    const name = (config.help && config.help.name) || 'Mike';
    await showInfo({
      title: 'Remote Support',
      message: 'Please phone ' + name + ' on ' + phone + ' and leave the computer turned on.'
    });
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

    $('#btn-remote-support').addEventListener('click', showRemoteSupportModal);

    $$('[data-admin]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        handleAdminAction(btn.dataset.admin);
      });
    });

    document.addEventListener('keydown', function (e) {
      if (adminMode) return;
      if (e.key === 'F11' || (e.altKey && e.key === 'F4')) {
        e.preventDefault();
      }
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
