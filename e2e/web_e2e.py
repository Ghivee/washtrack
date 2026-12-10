"""Uji end-to-end klien web di browser sungguhan (Chrome headless) terhadap server yang berjalan.
Memverifikasi sinkronisasi real-time antarperan: pesanan mahasiswa muncul di layar kasir dan kurir tanpa muat ulang.
Pakai: BASE=http://localhost:8080 python3 e2e/web_e2e.py [folder_screenshot]"""
import asyncio, os, sys, re
from playwright.async_api import async_playwright, expect

BASE = os.environ.get('BASE', 'http://localhost:8080')
CHROME = os.environ.get('CHROME_PATH')
OUT = sys.argv[1] if len(sys.argv) > 1 else '/tmp/e2e'
os.makedirs(OUT, exist_ok=True)
results = []

def check(name, ok, detail=''):
    results.append((name, ok, detail))
    print(('PASS' if ok else 'FAIL'), name, detail)

def nav(page, name, exact=False):
    return page.locator('.nav').get_by_role('button', name=name, exact=exact)

async def login_as(browser, label, viewport):
    ctx = await browser.new_context(viewport=viewport)
    page = await ctx.new_page()
    errs = []
    page.on('pageerror', lambda e: errs.append(str(e)))
    # 401/422 dari uji negatif yang disengaja bukan galat aplikasi; hanya galat skrip yang dihitung.
    page.on('console', lambda m: errs.append(m.text) if m.type == 'error' and 'Failed to load resource' not in m.text else None)
    await page.goto(BASE)
    await page.wait_for_selector('.auth')
    await page.get_by_role('button', name=label, exact=True).click()
    await page.wait_for_selector('.nav')
    await expect(page.locator('#live-label')).to_have_text('Live', timeout=5000)
    return ctx, page, errs

async def main():
    async with async_playwright() as p:
        opts = {'args': ['--no-sandbox']}
        if CHROME:
            opts['executable_path'] = CHROME
        b = await p.chromium.launch(**opts)
        desk = {'width': 1280, 'height': 800}
        mob = {'width': 390, 'height': 844}
        sctx, student, e1 = await login_as(b, 'Mahasiswa', mob)
        cctx, cashier, e2 = await login_as(b, 'Kasir', desk)
        kctx, courier, e3 = await login_as(b, 'Kurir', mob)
        octx, owner, e4 = await login_as(b, 'Pemilik', desk)
        check('empat peran masuk dan terhubung WebSocket (Live)', True)

        # 1. Mahasiswa membuat pesanan lewat formulir
        await nav(student, 'Pesan', True).click()
        await student.fill('#note', 'Uji e2e: tolong lipat rapi')
        await student.get_by_role('button', name='Buat pesanan').click()
        await expect(student.locator('.toast')).to_contain_text('Pesanan dibuat')
        await student.screenshot(path=f'{OUT}/student-orders.png')
        check('mahasiswa membuat pesanan dari formulir web', True)

        # 2. Kurir melihat tugas jemput baru TANPA reload (real-time)
        await nav(courier, re.compile('Jemput')).click()
        await expect(courier.get_by_text('Uji e2e').or_(courier.locator('.order', has_text='Aulia Rahma')).first).to_be_visible(timeout=4000)
        check('kurir menerima pesanan baru secara real-time (tanpa muat ulang)', True)
        await courier.locator('.order', has_text='Aulia Rahma').first.click()
        await courier.get_by_role('button', name='Konfirmasi dijemput').click()
        await expect(courier.locator('.toast')).to_contain_text('dijemput')
        await courier.screenshot(path=f'{OUT}/courier-pickup.png')

        # 3. Kasir melihat 'Perlu timbang' bertambah, menimbang dari layar desktop
        await cashier.get_by_role('button', name=re.compile('Perlu timbang')).click()
        card = cashier.locator('.order', has_text='Aulia Rahma').first
        await expect(card).to_be_visible(timeout=4000)
        await card.click()
        await cashier.get_by_role('button', name=re.compile('Timbang')).click()
        await cashier.fill('#pf', '3,5')
        await cashier.get_by_role('button', name='Simpan').click()
        await expect(cashier.locator('.toast').last).to_contain_text('Tagihan terbit')
        check('kasir menimbang; tagihan terbit', True)
        await cashier.screenshot(path=f'{OUT}/cashier-queue.png')

        # 4. Mahasiswa melihat tagihan real-time di layar pesanan
        await nav(student, 'Pesanan', True).click()
        await expect(student.get_by_text('Rp').first).to_be_visible()
        notif = nav(student, re.compile('Notifikasi'))
        await expect(notif.locator('.badge')).to_be_visible(timeout=4000)
        check('mahasiswa menerima notifikasi tagihan real-time (badge muncul)', True)

        # 5. Validasi aturan bisnis tampil sebagai pesan di UI: berat 0,4 ditolak
        await nav(cashier, re.compile('Antrean')).click()
        await cashier.get_by_role('button', name=re.compile('Perlu timbang')).click()
        first = cashier.locator('.order').first
        if await first.count():
            await first.click()
            btn = cashier.get_by_role('button', name=re.compile('Timbang'))
            if await btn.count():
                await btn.click(); await cashier.fill('#pf', '0,4'); await cashier.get_by_role('button', name='Simpan').click()
                await expect(cashier.locator('.toast').last).to_contain_text('Berat harus 0,5 sampai 50 kg.')
                check('aturan bisnis server tampil di UI (berat 0,4 kg ditolak)', True)
                await cashier.keyboard.press('Escape')

        # 6. Pemilik: dasbor tampil, ganti periode
        await owner.wait_for_selector('.stat')
        await owner.screenshot(path=f'{OUT}/owner-dashboard.png', full_page=True)
        await owner.get_by_role('button', name='30 hari').click()
        await owner.wait_for_selector('.bars')
        check('dasbor pemilik memuat laporan dari API', True)

        # 7. Responsif: tidak ada overflow horizontal pada ponsel
        for name, page in [('mahasiswa', student), ('kurir', courier)]:
            over = await page.evaluate('document.documentElement.scrollWidth > document.documentElement.clientWidth')
            check(f'tanpa overflow horizontal di ponsel ({name})', not over)

        # 8. Keamanan: tanpa token, API menolak; token disimpan, logout membersihkan
        r = await student.evaluate("fetch('/api/sync').then(r => r.status)")
        check('API menolak permintaan tanpa token (401)', r == 401, str(r))
        await nav(student, 'Profil', True).click()
        await student.get_by_role('button', name='Keluar', exact=True).click()
        await student.wait_for_selector('.auth')
        stored = await student.evaluate("localStorage.getItem('washtrack.web.session')")
        check('logout menghapus sesi', stored is None)

        for n, e in [('mahasiswa', e1), ('kasir', e2), ('kurir', e3), ('pemilik', e4)]:
            check(f'tanpa error konsol ({n})', not e, '; '.join(e)[:200])
        await b.close()
    bad = [r for r in results if not r[1]]
    print(f'\n{len(results) - len(bad)}/{len(results)} lulus')
    sys.exit(1 if bad else 0)

asyncio.run(main())
