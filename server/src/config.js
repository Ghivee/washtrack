// Konfigurasi dibaca dari environment (12-factor). Nilai bawaan aman untuk pengembangan lokal.
import crypto from 'node:crypto';

const env = process.env;
const isProd = env.NODE_ENV === 'production';

if (isProd && !env.JWT_SECRET) {
  throw new Error('JWT_SECRET wajib diisi pada production');
}

export const config = {
  isProd,
  port: Number(env.PORT || 8080),
  dbFile: env.DB_FILE || 'data/washtrack.db',
  uploadDir: env.UPLOAD_DIR || 'data/uploads',
  jwtSecret: env.JWT_SECRET || crypto.randomBytes(32).toString('hex'),
  accessTtlSec: Number(env.ACCESS_TTL_SEC || 15 * 60),
  refreshTtlSec: Number(env.REFRESH_TTL_SEC || 30 * 24 * 3600),
  bcryptCost: Number(env.BCRYPT_COST || 10),
  corsOrigins: (env.CORS_ORIGINS || '*').split(',').map((s) => s.trim()).filter(Boolean),
  seed: (env.SEED ?? 'true') !== 'false',
  // Selisih zona waktu outlet dari UTC, menit (Asia/Jakarta = 420), untuk batas hari laporan dan kode pesanan.
  tzOffsetMin: Number(env.TZ_OFFSET_MIN || 420),
  rateLimit: {
    windowMs: 60_000,
    general: Number(env.RATE_GENERAL || 300),
    auth: Number(env.RATE_AUTH || 20),
  },
  maxUploadBytes: 2 * 1024 * 1024,
};
