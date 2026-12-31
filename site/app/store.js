// One record in IndexedDB holds the whole data set: backups with logos outgrow localStorage.
const open = () => new Promise((resolve, reject) => {
  const request = indexedDB.open('subscription-manager', 1);
  request.onupgradeneeded = () => request.result.createObjectStore('state');
  request.onsuccess = () => resolve(request.result);
  request.onerror = () => reject(request.error);
});

async function run(mode, work) {
  const db = await open();
  return new Promise((resolve, reject) => {
    const tx = db.transaction('state', mode);
    const request = work(tx.objectStore('state'));
    tx.oncomplete = () => { db.close(); resolve(request.result); };
    tx.onabort = tx.onerror = () => { db.close(); reject(tx.error); };
  });
}

export const load = key => run('readonly', store => store.get(key));
export const save = (key, value) => run('readwrite', store => store.put(value, key));
