'use strict';

function _detectWebLang() {
  try {
    const raw = localStorage.getItem('flutter.app_language');
    if (raw) {
      const cleaned = raw.replace(/^["']|["']$/g, '').trim().toLowerCase();
      if (cleaned === 'zh' || cleaned.startsWith('zh-')) return 'zh';
      if (cleaned === 'en' || cleaned.startsWith('en-')) return 'en';
    }
  } catch (_) {}
  const nav = (navigator.language || '').toLowerCase();
  return nav.startsWith('zh') ? 'zh' : 'en';
}

const _webMessages = {
  zh: {
    loading: 'Qivern Web · 正在加载加密模块…',
    insecure: '请通过 HTTPS 或本地预览地址，在支持 Web Locks 的新版浏览器中打开。',
    alreadyOpen: 'Qivern Web 已在其他标签页打开，请关闭原标签页后刷新。',
    loadFailed: '加载失败，请刷新页面。',
    initFailed: '无法初始化，请允许此网站使用本地存储并刷新页面。',
  },
  en: {
    loading: 'Qivern Web · Loading encryption module…',
    insecure: 'Please open via HTTPS or a local preview URL in a modern browser that supports Web Locks.',
    alreadyOpen: 'Qivern Web is already open in another tab. Please close the other tab and refresh.',
    loadFailed: 'Failed to load. Please refresh the page.',
    initFailed: 'Initialization failed. Please allow local storage for this site and refresh the page.',
  },
};

const _lang = _detectWebLang();
const _msg = _webMessages[_lang] || _webMessages.en;
document.documentElement.lang = _lang === 'zh' ? 'zh-CN' : 'en';

const startup = document.getElementById('startup');
if (startup) {
  startup.textContent = _msg.loading;
}

async function start() {
  if (!window.isSecureContext || !navigator.locks) {
    startup.textContent = _msg.insecure;
    return;
  }
  // A single writer per origin protects the vault and Signal session stores.
  await navigator.locks.request('e2ee-web-session', {ifAvailable: true}, async lock => {
    if (!lock) {
      startup.textContent = _msg.alreadyOpen;
      return;
    }
    window.addEventListener('flutter-first-frame', () => startup.remove(), {once: true});
    const script = document.createElement('script');
    script.src = 'flutter_bootstrap.js';
    script.onerror = () => { startup.textContent = _msg.loadFailed; };
    document.body.appendChild(script);
    await new Promise(() => {}); // Released by the browser on page teardown.
  });
}
start().catch(() => { startup.textContent = _msg.initFailed; });
