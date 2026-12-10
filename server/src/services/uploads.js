import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { badRequest, notFound } from '../domain/errors.js';

const SIGNATURES = [
  { ext: 'jpg', test: (b) => b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff },
  { ext: 'png', test: (b) => b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47 },
];

/** Penyimpanan foto bukti. Hanya JPEG/PNG sungguhan (diperiksa dari isi berkas, bukan ekstensi) dan maksimal 2 MB. */
export function createUploads({ dir, maxBytes }) {
  fs.mkdirSync(dir, { recursive: true });
  return {
    saveBase64(dataUrlOrB64) {
      const b64 = String(dataUrlOrB64 ?? '').replace(/^data:image\/\w+;base64,/, '');
      const buf = Buffer.from(b64, 'base64');
      if (buf.length < 16) throw badRequest('Foto tidak valid.');
      if (buf.length > maxBytes) throw badRequest('Foto terlalu besar (maksimal 2 MB).');
      const sig = SIGNATURES.find((s) => s.test(buf));
      if (!sig) throw badRequest('Format foto harus JPEG atau PNG.');
      const name = `${crypto.randomUUID()}.${sig.ext}`;
      fs.writeFileSync(path.join(dir, name), buf);
      return `/uploads/${name}`;
    },
    resolve(name) {
      if (!/^[0-9a-f-]{36}\.(jpg|png)$/.test(name)) throw notFound();
      const file = path.join(dir, name);
      if (!fs.existsSync(file)) throw notFound();
      return file;
    },
  };
}
