'use strict';

// M-10: Serialize all IndexedDB operations per database id so deleteDatabase
// always waits for in-flight transactions to commit and close without onblocked.
const _chatStorageQueues = new Map();

function chatStorage(id, operation, params) {
  const prev = _chatStorageQueues.get(id) || Promise.resolve();
  const run = prev.catch(() => {}).then(() => _chatStorageImpl(id, operation, params));
  const tail = run.catch(() => {}).finally(() => {
    if (_chatStorageQueues.get(id) === tail) {
      _chatStorageQueues.delete(id);
    }
  });
  _chatStorageQueues.set(id, tail);
  return run;
}

// A transaction is acknowledged only after IndexedDB has committed it.
async function _chatStorageImpl(id, operation, params) {
  const name = 'e2ee-chat-' + id;
  const request = req => new Promise((resolve, reject) => {
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
    req.onblocked = () => reject(new Error('请关闭其他聊天标签页'));
  });
  if (operation === 'delete') {
    await request(indexedDB.deleteDatabase(name));
    return 'true';
  }
  const open = indexedDB.open(name, 1);
  open.onupgradeneeded = () => {
    const messages = open.result.createObjectStore('messages', {
      keyPath: 'id', autoIncrement: true
    });
    messages.createIndex('conversation', ['tag', 'id']);
    open.result.createObjectStore('peers', {keyPath: 'tag'});
  };
  const db = await request(open);
  try {
    if (operation === 'open') return 'true';
    const args = JSON.parse(params);
    const writing = ['insert', 'remove', 'clear'].includes(operation);
    const tx = db.transaction(['messages', 'peers'], writing ? 'readwrite' : 'readonly');
    const messages = tx.objectStore('messages');
    const peers = tx.objectStore('peers');
    const index = messages.index('conversation');
    const range = () => IDBKeyRange.bound(
      [args.tag, 0], [args.tag, args.before ?? Infinity], false, true
    );
    return await new Promise((resolve, reject) => {
      let result = null;
      tx.oncomplete = () => resolve(JSON.stringify(result));
      tx.onerror = event => reject(tx.error || event.target.error || new Error('IndexedDB transaction failed'));
      tx.onabort = () => reject(tx.error || new Error('IndexedDB transaction aborted'));
      switch (operation) {
        case 'insert': {
          const {tag, peer, dir, ts} = args;
          peers.put({tag, peer, dir, ts});
          messages.add(args).onsuccess = event => { result = event.target.result; };
          break;
        }
        case 'peers':
          peers.getAll().onsuccess = event => { result = event.target.result; };
          break;
        case 'page':
          result = [];
          if (args.before != null && args.before <= 0) break;
          index.openCursor(range(), 'prev').onsuccess = event => {
            const cursor = event.target.result;
            if (!cursor || result.length >= args.limit) return;
            result.push(cursor.value);
            cursor.continue();
          };
          break;
        case 'remove':
          peers.delete(args.tag);
          index.openKeyCursor(range()).onsuccess = event => {
            const cursor = event.target.result;
            if (!cursor) return;
            messages.delete(cursor.primaryKey);
            cursor.continue();
          };
          break;
        case 'clear':
          messages.clear();
          peers.clear();
          break;
        default: tx.abort();
      }
    });
  } finally {
    db.close();
  }
}
