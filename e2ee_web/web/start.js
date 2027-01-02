'use strict';

const startup = document.getElementById('startup');
async function start() {
  if (!window.isSecureContext || !navigator.locks) {
    startup.textContent = '请通过 HTTPS 或本地预览地址，在支持 Web Locks 的新版浏览器中打开。';
    return;
  }
  // A single writer per origin protects the vault and Signal session stores.
  await navigator.locks.request('e2ee-web-session', {ifAvailable: true}, async lock => {
    if (!lock) {
      startup.textContent = 'Qivern Web 已在其他标签页打开，请关闭原标签页后刷新。';
      return;
    }
    window.addEventListener('flutter-first-frame', () => startup.remove(), {once: true});
    const script = document.createElement('script');
    script.src = 'flutter_bootstrap.js';
    script.onerror = () => { startup.textContent = '加载失败，请刷新页面。'; };
    document.body.appendChild(script);
    await new Promise(() => {}); // Released by the browser on page teardown.
  });
}
start().catch(() => { startup.textContent = '无法初始化，请允许此网站使用本地存储并刷新页面。'; });
