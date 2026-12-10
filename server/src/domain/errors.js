// Kesalahan aplikasi: pesan aman ditampilkan ke pengguna, status HTTP menjelaskan jenisnya.
export class AppError extends Error {
  constructor(status, message, code = 'error') {
    super(message);
    this.status = status;
    this.code = code;
  }
}
export const badRequest = (m) => new AppError(400, m, 'validation');
export const unauthorized = (m = 'Sesi tidak valid, silakan masuk lagi.') => new AppError(401, m, 'unauthorized');
export const forbidden = (m = 'Peran kamu tidak boleh melakukan ini.') => new AppError(403, m, 'forbidden');
export const notFound = (m = 'Data tidak ditemukan.') => new AppError(404, m, 'not_found');
/** Aturan bisnis ditolak (setara ActionError di aplikasi Flutter). */
export const rule = (m) => new AppError(422, m, 'rule');
export const conflict = (m) => new AppError(409, m, 'conflict');

export function require_(ok, message) {
  if (!ok) throw rule(message);
}
