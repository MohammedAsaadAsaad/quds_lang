/// Lightweight, zero-dependency, opt-out client reactivity runtime (`/_quds/live.js`)
/// for Quds Web Engine.
///
/// Enabled by default (`reactivity: true` in `quds_web.yaml` / `QUDS_REACTIVITY=true`),
/// and trivially disabled globally (`reactivity: false`), per-page (`res.reactivity(false)`),
/// or per-element (`data-q-reload` / `q-boost="false"`).
///
/// Never polls the server automatically unless the developer explicitly adds
/// `q-trigger="every Ns"` on a specific element.
///
/// 100% pure Dart (zero `dart:io` imports).
library;

/// Built-in client runtime served at `/_quds/live.js`.
const String qudsLiveRuntimeJs = r'''
/* Quds Web Live Runtime (zero-dependency, opt-out partial swaps, boost & SSE) */
(function () {
  if (window.__qudsLiveInitialized) return;
  window.__qudsLiveInitialized = true;

  var sseSources = {};
  var pollTimers = [];

  function qHeaderMap(el) {
    var h = { 'X-Quds-Partial': '1' };
    var target = el.getAttribute('q-target');
    if (target) h['X-Quds-Target'] = target;
    if (el.hasAttribute('q-fragment')) h['X-Quds-Fragment'] = '1';
    return h;
  }

  function resolveTarget(el) {
    var sel = el.getAttribute('q-target');
    if (!sel || sel === 'this') return el;
    return document.querySelector(sel) || el;
  }

  function applySwap(target, html, mode) {
    var evBefore = new CustomEvent('quds:beforeSwap', {
      bubbles: true,
      cancelable: true,
      detail: { target: target, html: html, swap: mode }
    });
    if (!target.dispatchEvent(evBefore)) return;

    var content = html;
    // If full page HTML returned while targeting an element with an id, extract it cleanly.
    if (target.id && /<html[\s>]/i.test(html)) {
      var doc = new DOMParser().parseFromString(html, 'text/html');
      var matched = doc.getElementById(target.id);
      if (matched) content = mode === 'outerHTML' ? matched.outerHTML : matched.innerHTML;
    }

    if (mode === 'outerHTML') {
      target.outerHTML = content;
    } else if (mode === 'beforeend') {
      target.insertAdjacentHTML('beforeend', content);
    } else if (mode === 'afterbegin') {
      target.insertAdjacentHTML('afterbegin', content);
    } else if (mode !== 'none') {
      target.innerHTML = content;
    }

    initTree(document);
    document.dispatchEvent(new CustomEvent('quds:afterSwap', {
      bubbles: true,
      detail: { target: target, swap: mode }
    }));
  }

  function sendPartial(el, method, url) {
    var confirmMsg = el.getAttribute('q-confirm');
    if (confirmMsg && !window.confirm(confirmMsg)) return;

    var target = resolveTarget(el);
    var swap = el.getAttribute('q-swap') || 'innerHTML';
    var headers = qHeaderMap(el);
    var opts = { method: method, headers: headers, credentials: 'same-origin' };

    if (method !== 'GET' && method !== 'HEAD') {
      if (el.tagName === 'FORM') {
        var fd = new FormData(el);
        var params = new URLSearchParams();
        fd.forEach(function (v, k) { params.append(k, String(v)); });
        headers['Content-Type'] = 'application/x-www-form-urlencoded;charset=UTF-8';
        opts.body = params.toString();
      } else if (el.name) {
        var p = new URLSearchParams();
        p.append(el.name, el.value || '');
        headers['Content-Type'] = 'application/x-www-form-urlencoded;charset=UTF-8';
        opts.body = p.toString();
      }
    } else if (el.tagName === 'FORM') {
      var qfd = new FormData(el);
      var qp = new URLSearchParams();
      qfd.forEach(function (v, k) { qp.append(k, String(v)); });
      var qs = qp.toString();
      if (qs) url += (url.indexOf('?') >= 0 ? '&' : '?') + qs;
    }

    el.classList.add('q-loading');
    target.classList.add('q-loading');
    fetch(url, opts)
      .then(function (resp) {
        var redirect = resp.headers.get('x-quds-redirect');
        if (redirect) {
          window.location.href = redirect;
          return null;
        }
        return resp.text();
      })
      .then(function (html) {
        if (html !== null) applySwap(target, html, swap);
      })
      .catch(function (err) {
        console.error('[Quds Live]', err);
      })
      .finally(function () {
        el.classList.remove('q-loading');
        target.classList.remove('q-loading');
      });
  }

  function softNavigate(href, push) {
    document.documentElement.classList.add('q-loading');
    fetch(href, {
      method: 'GET',
      headers: { 'X-Quds-Partial': '1', 'X-Quds-Boost': '1' },
      credentials: 'same-origin'
    })
      .then(function (resp) {
        if (!resp.ok && resp.status !== 404) {
          window.location.href = href;
          return null;
        }
        var ct = resp.headers.get('content-type') || '';
        if (ct.indexOf('text/html') < 0) {
          window.location.href = href;
          return null;
        }
        return resp.text();
      })
      .then(function (html) {
        if (!html) return;
        var doc = new DOMParser().parseFromString(html, 'text/html');
        if (doc.title) document.title = doc.title;
        var newMain = doc.querySelector('main');
        var curMain = document.querySelector('main');
        if (newMain && curMain) {
          curMain.innerHTML = newMain.innerHTML;
        } else if (doc.body) {
          document.body.innerHTML = doc.body.innerHTML;
        }
        if (push) history.pushState({ qudsBoost: true }, '', href);
        window.scrollTo(0, 0);
        initTree(document);
        document.dispatchEvent(new CustomEvent('quds:navigated', { detail: { url: href } }));
      })
      .catch(function () {
        window.location.href = href;
      })
      .finally(function () {
        document.documentElement.classList.remove('q-loading');
      });
  }

  function findAction(el) {
    if (el.hasAttribute('q-get')) return { method: 'GET', url: el.getAttribute('q-get') };
    if (el.hasAttribute('q-post')) return { method: 'POST', url: el.getAttribute('q-post') };
    if (el.hasAttribute('q-put')) return { method: 'PUT', url: el.getAttribute('q-put') };
    if (el.hasAttribute('q-delete')) return { method: 'DELETE', url: el.getAttribute('q-delete') };
    return null;
  }

  function initTree(root) {
    // 1. Explicit SSE bindings: q-sse="/events" + q-sse-swap="eventName"
    var sseEls = root.querySelectorAll('[q-sse]');
    sseEls.forEach(function (el) {
      if (el.__qudsSseBound) return;
      el.__qudsSseBound = true;
      var url = el.getAttribute('q-sse');
      var eventName = el.getAttribute('q-sse-swap') || 'message';
      var swap = el.getAttribute('q-swap') || 'innerHTML';
      if (!url || typeof EventSource === 'undefined') return;
      var src = sseSources[url];
      if (!src) {
        src = new EventSource(url);
        sseSources[url] = src;
      }
      var handler = function (ev) {
        applySwap(resolveTarget(el), ev.data, swap);
      };
      if (eventName === 'message') {
        src.addEventListener('message', handler);
      } else {
        src.addEventListener(eventName, handler);
      }
    });

    // 2. Explicit opt-in triggers (load / every Ns / input delay:Xms)
    var triggerEls = root.querySelectorAll('[q-trigger]');
    triggerEls.forEach(function (el) {
      if (el.__qudsTriggerBound) return;
      el.__qudsTriggerBound = true;
      var act = findAction(el);
      if (!act) return;
      var spec = (el.getAttribute('q-trigger') || '').trim();
      var everyMatch = /^every\s+(\d+)(ms|s)$/i.exec(spec);
      if (everyMatch) {
        var ms = parseInt(everyMatch[1], 10) * (everyMatch[2].toLowerCase() === 's' ? 1000 : 1);
        if (ms >= 500) {
          pollTimers.push(setInterval(function () {
            if (document.body.contains(el)) sendPartial(el, act.method, act.url);
          }, ms));
        }
        return;
      }
      if (spec === 'load') {
        sendPartial(el, act.method, act.url);
        return;
      }
      var delayMatch = /^(input|change|keyup)(?:\s+delay:(\d+)ms)?$/i.exec(spec);
      if (delayMatch) {
        var evName = delayMatch[1].toLowerCase();
        var delay = delayMatch[2] ? parseInt(delayMatch[2], 10) : 0;
        var timer = null;
        el.addEventListener(evName, function () {
          if (timer) clearTimeout(timer);
          if (delay > 0) {
            timer = setTimeout(function () { sendPartial(el, act.method, act.url); }, delay);
          } else {
            sendPartial(el, act.method, act.url);
          }
        });
      }
    });
  }

  document.addEventListener('click', function (ev) {
    if (ev.defaultPrevented || ev.metaKey || ev.ctrlKey || ev.shiftKey || ev.altKey) return;
    var el = ev.target && ev.target.closest
      ? ev.target.closest('[q-get],[q-post],[q-put],[q-delete],a[href]')
      : null;
    if (!el) return;

    var act = findAction(el);
    if (act && el.tagName !== 'FORM') {
      ev.preventDefault();
      sendPartial(el, act.method, act.url);
      return;
    }

    if (el.tagName === 'A' && el.hasAttribute('href')) {
      if (el.hasAttribute('data-q-reload') || el.getAttribute('q-boost') === 'false') return;
      if (el.target && el.target !== '_self') return;
      var boostHost = el.closest('[q-boost]');
      if (!boostHost || boostHost.getAttribute('q-boost') === 'false') return;
      var href = el.getAttribute('href');
      if (!href || href.startsWith('#') || /^https?:\/\//i.test(href) || href.startsWith('mailto:')) return;
      ev.preventDefault();
      softNavigate(href, true);
    }
  });

  document.addEventListener('submit', function (ev) {
    var form = ev.target;
    if (!form || form.tagName !== 'FORM') return;
    var act = findAction(form);
    if (!act) return;
    ev.preventDefault();
    sendPartial(form, act.method, act.url);
  });

  window.addEventListener('popstate', function () {
    softNavigate(window.location.href, false);
  });

  window.QudsLive = {
    request: sendPartial,
    navigate: function (url) { softNavigate(url, true); },
    swap: applySwap,
    stopAll: function () {
      pollTimers.forEach(clearInterval);
      pollTimers = [];
      Object.keys(sseSources).forEach(function (k) { sseSources[k].close(); });
      sseSources = {};
    }
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', function () { initTree(document); });
  } else {
    initTree(document);
  }
})();
''';

/// Injects the `/_quds/live.js` defer script cleanly before `</body>` when
/// reactivity is enabled on an HTML response.
String injectQudsLiveScript(String html, {required String cacheVersion}) {
  if (html.contains('/_quds/live.js')) return html;
  final tag = '<script defer src="/_quds/live.js?v=$cacheVersion"></script>';
  final bodyClose = RegExp(r'</body>', caseSensitive: false).firstMatch(html);
  if (bodyClose != null) {
    return '${html.substring(0, bodyClose.start)}$tag\n${html.substring(bodyClose.start)}';
  }
  final htmlClose = RegExp(r'</html>', caseSensitive: false).firstMatch(html);
  if (htmlClose != null) {
    return '${html.substring(0, htmlClose.start)}$tag\n${html.substring(htmlClose.start)}';
  }
  return html;
}
