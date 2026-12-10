import http from 'node:http';
import { config } from './config.js';
import { openDb } from './db.js';
import { createRepos } from './repo/index.js';
import { createAuthService } from './services/auth.js';
import { createOrderService } from './services/orders.js';
import { createOutletService } from './services/outlet.js';
import { createReportService } from './services/reports.js';
import { createSyncService } from './services/sync.js';
import { createNotifier } from './services/notifier.js';
import { createUploads } from './services/uploads.js';
import { createApp } from './http/app.js';
import { attachRealtime } from './realtime.js';
import { seedIfEmpty } from './seed.js';

/** Merakit seluruh lapisan (composition root). Dipakai oleh server nyata dan oleh tes. */
export async function build(overrides = {}) {
  const cfg = { ...config, ...overrides };
  const clock = overrides.clock ?? (() => new Date());
  const db = openDb(cfg.dbFile);
  const repos = createRepos(db);
  const uploads = createUploads({ dir: cfg.uploadDir, maxBytes: cfg.maxUploadBytes });
  const notifier = createNotifier({ repos, clock });
  const auth = createAuthService({ repos, config: cfg, clock });
  const services = {
    orders: createOrderService({ repos, notifier, uploads, clock, config: cfg }),
    outlet: createOutletService({ repos, notifier, clock }),
    reports: createReportService({ repos, clock, config: cfg }),
    sync: createSyncService({ repos, clock }),
  };
  if (cfg.seed) await seedIfEmpty({ repos, config: cfg, clock });
  const app = createApp({ db, repos, services, auth, uploads, config: cfg, clock, log: overrides.log });
  const server = http.createServer(app);
  const realtime = attachRealtime({ server, auth });
  return {
    app, server, db, repos, services, auth, realtime, config: cfg,
    close: () => new Promise((resolve) => { realtime.close(); server.close(() => { db.close(); resolve(); }); server.closeAllConnections?.(); }),
  };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const sys = await build();
  sys.server.listen(config.port, '0.0.0.0', () => {
    console.log(`WashTrack server siap di http://0.0.0.0:${config.port} (db: ${config.dbFile})`);
  });
  const stop = () => sys.close().then(() => process.exit(0));
  process.on('SIGTERM', stop);
  process.on('SIGINT', stop);
}
