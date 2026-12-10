import { UNIT_ITEMS, VOUCHER_VALUE } from './enums.js';

export const DEFAULT_PRICES = {
  regulerPerKg: 7000,
  expressPerKg: 12000,
  studentDiscountPct: 15,
  premiumPerfume: 2000,
  units: { bedcover: 25000, selimut: 20000, jaket: 15000, sepatu: 25000 },
  bankName: 'BCA',
  bankAccount: '1234-5678-90',
  bankHolder: 'WashTrack Laundry',
};

const perKg = (prices, service) => (service === 'express' ? prices.expressPerKg : prices.regulerPerKg);
const perfumeFee = (prices, perfume) => (perfume === 'sakura' ? 0 : prices.premiumPerfume);

/** Menghitung rincian biaya. Disimpan pada pesanan saat ditimbang sehingga perubahan tarif tidak mengubah tagihan lama. */
export function calculateBill({ prices, service, weightKg, items, perfume, studentDiscount, useVoucher }) {
  const subtotal = service === 'satuan'
    ? Object.entries(items).reduce((sum, [k, qty]) => sum + (prices.units[k] ?? 0) * qty, 0)
    : Math.round(weightKg * perKg(prices, service));
  const discount = studentDiscount ? Math.round((subtotal * prices.studentDiscountPct) / 100) : 0;
  return { subtotal, discount, perfumeFee: perfumeFee(prices, perfume), voucher: useVoucher ? VOUCHER_VALUE : 0 };
}

export const billTotal = (b) => (b ? Math.max(0, b.subtotal - b.discount + b.perfumeFee - b.voucher) : 0);

export function validItems(items) {
  const out = {};
  for (const [k, v] of Object.entries(items ?? {})) {
    if (k in UNIT_ITEMS && Number.isInteger(v) && v > 0) out[k] = v;
  }
  return out;
}
