import { SERVICES } from './enums.js';
import { billTotal } from './bill.js';

export const total = (o) => billTotal(o.bill);
export const isActive = (o) => !o.cancelled && o.stage !== 'selesai';
export const needsPickup = (o) => isActive(o) && o.stage === 'dibuat' && o.courierPickup && !o.pickedUp;
export const needsWeighing = (o) => isActive(o) && o.stage === 'dibuat' && !needsPickup(o);
export const needsDelivery = (o) => isActive(o) && o.stage === 'siap' && o.courierDelivery;
export const canCancel = (o) => isActive(o) && o.stage === 'dibuat' && !o.pickedUp;
export const dueAt = (o) => new Date(new Date(o.createdAt).getTime() + SERVICES[o.service].durationMs).toISOString();

export function quantityLabel(o) {
  const labels = { bedcover: 'Bedcover', selimut: 'Selimut', jaket: 'Jaket', sepatu: 'Sepatu' };
  if (o.service === 'satuan') {
    return Object.entries(o.items).filter(([, v]) => v > 0).map(([k, v]) => `${v} ${labels[k]}`).join(', ');
  }
  return o.weightKg == null ? 'Belum ditimbang' : `${o.weightKg.toFixed(1).replace('.', ',')} kg`;
}

export function rupiah(value) {
  const s = String(Math.abs(Math.round(value)));
  let out = '';
  for (let i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 === 0) out += '.';
    out += s[i];
  }
  return `${value < 0 ? '-' : ''}Rp${out}`;
}
