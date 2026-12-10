export const ROLES = ['student', 'cashier', 'courier', 'owner'];
export const SERVICES = {
  reguler: { label: 'Kiloan Reguler', durationMs: 2 * 24 * 3600e3 },
  express: { label: 'Kiloan Express', durationMs: 6 * 3600e3 },
  satuan: { label: 'Satuan', durationMs: 3 * 24 * 3600e3 },
};
export const STAGES = ['dibuat', 'diterima', 'pencucian', 'pengeringan', 'setrika', 'siap', 'selesai'];
export const STAGE_LABEL = {
  dibuat: 'Pesanan Dibuat', diterima: 'Diterima & Ditimbang', pencucian: 'Pencucian', pengeringan: 'Pengeringan',
  setrika: 'Setrika & Lipat', siap: 'Siap Diantar / Diambil', selesai: 'Selesai',
};
export const PAY_STATUS = ['belum', 'menunggu', 'lunas', 'ditolak'];
export const PAY_METHODS = {
  qris: 'QRIS', transfer: 'Transfer Bank', tunai: 'Tunai di Kasir', cod: 'Tunai saat Diantar',
};
export const PERFUMES = { sakura: 'Sakura Breeze', lavender: 'Lavender Calm', ocean: 'Ocean Fresh' };
export const UNIT_ITEMS = { bedcover: 'Bedcover', selimut: 'Selimut', jaket: 'Jaket', sepatu: 'Sepatu' };
export const MACHINE_FOR_STAGE = { pencucian: 'washer', pengeringan: 'dryer', setrika: 'iron' };
export const MACHINE_LABEL = { washer: 'Mesin Cuci', dryer: 'Pengering', iron: 'Meja Setrika' };
export const DETERGENT_PER_KG = 0.03;
export const VOUCHER_POINTS = 1000;
export const VOUCHER_VALUE = 5000;
