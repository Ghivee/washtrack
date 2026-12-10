import crypto from 'node:crypto';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';
import { badRequest, rule, unauthorized, conflict } from '../domain/errors.js';
import { normPhone } from '../repo/index.js';
import { announce } from '../events.js';

const sha = (s) => crypto.createHash('sha256').update(s).digest('hex');

/** Autentikasi: bcrypt untuk sandi, JWT akses berumur pendek, refresh token acak yang dirotasi dan dapat dicabut. */
export function createAuthService({ repos, config, clock }) {
  const nowSec = () => Math.floor(clock().getTime() / 1000);

  function issue(user) {
    const accessToken = jwt.sign({ sub: user.id, role: user.role }, config.jwtSecret, {
      algorithm: 'HS256', expiresIn: config.accessTtlSec, issuer: 'washtrack',
    });
    const refreshToken = crypto.randomBytes(48).toString('base64url');
    repos.tokens.insert(sha(refreshToken), user.id, nowSec() + config.refreshTtlSec);
    return { accessToken, refreshToken, expiresIn: config.accessTtlSec, user: repos.users.toPublic(user) };
  }

  return {
    verifyAccess(token) {
      try {
        const p = jwt.verify(token, config.jwtSecret, { algorithms: ['HS256'], issuer: 'washtrack' });
        const user = repos.users.byId(p.sub);
        if (!user) throw unauthorized();
        return user;
      } catch (e) {
        if (e.status) throw e;
        throw unauthorized(e.name === 'TokenExpiredError' ? 'Sesi berakhir, memperbarui…' : undefined);
      }
    },

    async login(login, password) {
      const user = repos.users.byLogin(login);
      // Perbandingan tetap dijalankan walau akun tidak ada agar waktu respons tidak membocorkan keberadaan akun.
      const hash = user?.password_hash ?? '$2a$10$invalidinvalidinvalidinvalidinvalidinvalidinvalidinvalidi';
      const ok = await bcrypt.compare(password, hash);
      if (!user || !ok) throw unauthorized('Nomor/email atau kata sandi salah.');
      repos.tokens.purge(nowSec());
      return issue(user);
    },

    async register(f) {
      if (repos.users.byLogin(f.email) || repos.users.byLogin(f.phone)) throw rule('Nomor atau email ini sudah terdaftar.');
      if (normPhone(f.phone).length < 9) throw badRequest('Nomor HP tidak valid.');
      const user = {
        id: `u${clock().getTime()}${crypto.randomInt(100, 999)}`,
        role: 'student', name: f.name.trim(), phone: f.phone.trim(), email: f.email.trim(),
        passwordHash: await bcrypt.hash(f.password, config.bcryptCost),
        address: f.address.trim(), landmark: f.landmark.trim(), createdAt: clock().toISOString(),
      };
      repos.users.insert(user);
      announce(null);
      return issue(repos.users.byId(user.id));
    },

    refresh(refreshToken) {
      const row = repos.tokens.find(sha(refreshToken));
      if (!row || row.revoked || row.expires_at < nowSec()) {
        // Pemakaian ulang token yang sudah dirotasi dianggap pencurian: seluruh sesi akun itu dicabut.
        if (row?.revoked) repos.tokens.revokeAllFor(row.user_id);
        throw unauthorized('Sesi berakhir, silakan masuk lagi.');
      }
      repos.tokens.revoke(row.token_hash);
      return issue(repos.users.byId(row.user_id));
    },

    logout(refreshToken) {
      if (refreshToken) repos.tokens.revoke(sha(refreshToken));
    },

    async resetPassword({ phone, email, newPassword }) {
      const u = repos.users.byLogin(email);
      if (!u || normPhone(u.phone) !== normPhone(phone)) throw rule('Nomor dan email tidak cocok dengan akun mana pun.');
      repos.users.setPassword(u.id, await bcrypt.hash(newPassword, config.bcryptCost));
      repos.tokens.revokeAllFor(u.id);
    },

    updateProfile(user, f) {
      if (repos.users.clash(user.id, f.email, f.phone)) throw conflict('Nomor atau email dipakai akun lain.');
      repos.users.updateProfile(user.id, {
        name: f.name.trim(), phone: f.phone.trim(), email: f.email.trim(),
        address: f.address?.trim() ?? user.address, landmark: f.landmark?.trim() ?? user.landmark,
      });
      announce(user.role === 'student' ? user.id : null);
      return repos.users.toPublic(repos.users.byId(user.id));
    },

    setOnline(user, online) {
      repos.users.setOnline(user.id, online);
      announce(null);
    },
  };
}
