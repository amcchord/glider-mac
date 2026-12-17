// Commit the index and the file in one transaction. Never send drafts to the host.
let database
export async function connect() {
  database = await new Promise((resolve,reject) => {
    const request = indexedDB.open("glider-web",1)
    request.onupgradeneeded = () => {
      for (const key of ["index","files","progress"]) request.result.createObjectStore(key)
    }
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error)
  })
  return load("index")
}
function transaction(stores,mode,start) {
  return new Promise((resolve,reject) => {
    if (!database) throw Error("Storage unavailable. Download your changes before leaving.")
    const tx = database.transaction(stores,mode)
    const request = start(key => tx.objectStore(key))
    tx.oncomplete = () => resolve(request?.result)
    tx.onabort = () => reject(Error("Storage full. Download your changes before leaving."))
  })
}
export function load(store,id) {
  return transaction([store],"readonly", table => {
    if (id) return table(store).get(id)
    return table(store).getAll()
  })
}
export function persist(info,house) {
  return transaction(["index","files","progress"],"readwrite",table => {
    table("index").put(info,info.id)
    table("files").put(house,info.id)
    table("progress").delete(info.id)
  })
}
export function progress(id,value) {
  return transaction(["progress"],"readwrite", table => table("progress").put(value,id))
}
