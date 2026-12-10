import { EventEmitter } from 'node:events';

/** Bus internal: service mengumumkan perubahan data, lapisan realtime menyiarkannya ke klien. */
export const bus = new EventEmitter();
export const announce = (studentId = null) => bus.emit('change', { studentId });
