export default {
  async getItem(k:string) {return localStorage.getItem(k)},
  async setItem(k:string,v:string) {localStorage.setItem(k,v)},
  async removeItem(k:string) {localStorage.removeItem(k)}
}
