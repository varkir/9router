# AGENTS.md — 9Router (Podman)

Panduan untuk agent AI / maintainer yang bekerja di folder ini.
Dokumentasi pengguna ada di `README.md`.

## Tujuan

Folder ini membungkus [decolua/9router](https://github.com/decolua/9router) (Next.js 16,
Node 22) plus [Headroom](https://github.com/chopratejas/headroom) (`headroom-ai` dari PyPI,
proxy kompresi konteks) menjadi **satu** image Podman dan menjalankannya secara **manual** dengan `podman run`
(bukan compose, bukan Quadlet) di server Debian 13, Podman rootless.

## Fakta deployment (jangan diubah tanpa diminta)

- Image: `ghcr.io/varkir/9router:latest` (dipakai langsung oleh container; tidak ada tag `localhost/9router`), container: `9router`
- Registry: `ghcr.io/varkir/9router` (GitHub Packages, tertaut ke repo `varkir/9router` lewat
  label `org.opencontainers.image.source`). Hanya satu tag: `latest`. Versi tercatat di label
  `org.opencontainers.image.version` (9Router) dan `io.github.varkir.headroom.version`.
- Headroom: `127.0.0.1:8787` di dalam container, tidak dipublish. 9Router memanggil
  `/v1/compress` lewat `HEADROOM_URL` (default `http://localhost:8787`). State: `data/headroom/`.
- Network: `varkir` (bridge 10.20.0.0/24, gw 10.20.0.1, DNS aktif), IP: `10.20.0.13`
- Port: `20128` (container) dipublish ke host `20128`
- Data: `/mnt/varkir/Podman/9router/data` → `/app/data` (`DATA_DIR`)
- Rahasia: `/mnt/varkir/Podman/9router/.env` (mode 600) — **jangan dibaca ke output, di-commit, atau dikirim ke mana pun**
- Mode user: `--userns=keep-id` (uid host 1000 = user `node` uid 1000 di image)
- Restart: `--restart always` + `podman-restart.service` (user) + linger aktif. Service ini hanya
  menyalakan `restart-policy=always`, jadi jangan pakai `unless-stopped`.
- IP lain di `varkir` yang sudah terpakai: 10.20.0.3 (searxng), 10.20.0.11 (voxcpm), 10.20.0.12 (voicestudio),
  10.20.0.70 (syncthing). Cek dengan `podman network inspect varkir` sebelum menambah container.

Perintah run kanonik (harus selalu sama dengan README.md bagian 1):

```bash
podman run -d --name 9router --network varkir --ip 10.20.0.13 -p 20128:20128 \
  --userns=keep-id --env-file /mnt/varkir/Podman/9router/.env \
  -v /mnt/varkir/Podman/9router/data:/app/data:Z \
  --restart always ghcr.io/varkir/9router:latest
```

## File

| File | Isi |
|------|-----|
| `Containerfile` | Multi-stage, base `node:22-trixie-slim` (Debian/glibc; wheel `headroom-ai` hanya manylinux, jadi jangan kembali ke Alpine): `source` (git clone `NINEROUTER_REF`, dikunci ke `NINEROUTER_COMMIT`) → `builder` (`npm install` + `next build`) → `runner` (standalone + tini + ffmpeg + venv `/opt/headroom` dengan `headroom-ai[proxy,code]==HEADROOM_VERSION`) |
| `build.sh` | Resolusi commit upstream (`git ls-remote`) + versi (`package.json`) + versi Headroom (PyPI) → `podman build --format docker` → tag `latest` → `podman push` (`PUSH=0` untuk lewati) |
| `update.sh` | Backup `data/` + `.env` → `PUSH=0 ./build.sh --pull` → `podman rm -f` + perintah run kanonik (harus sama dengan blok kanonik) → tunggu `/api/health` + Headroom `/readyz` → `podman image prune -f` |
| `entrypoint.sh` | Root → `chown` data lalu jalankan ulang dirinya sebagai `node` (`setpriv`); non-root → start `headroom proxy` di background (loop restart, `HEADROOM_ENABLED=0` mematikan) lalu `exec` 9Router |
| `patches/*.patch` | Perubahan kecil pada source upstream, dipasang di stage `source`. `usage-nonstream.patch`: jawaban non-stream melaporkan token cache dan tidak menambah 2000 token, karena Reanimotion menagih kredit dari angka itu. Patch yang tidak cocok lagi menggagalkan build: perbarui, atau hapus bila upstream sudah memperbaikinya |
| `.env.example` | Template env; `.env` asli tidak boleh di-commit |
| `PANDUAN-UPDATE.md` | Panduan singkat update manual + perintah run (perintah run harus sama dengan blok kanonik) |
| `.containerignore` | Mengecualikan `.env` dan `data/` dari build context |
| `.gitignore` | Mengecualikan `.env`, `data/`, backup `*.tar.gz` dari git (repo `git@github.com:varkir/9router.git`) |

## Aturan kerja

1. Source upstream **tidak** disalin ke folder ini; selalu di-clone saat build
   (`--build-arg NINEROUTER_REF=<branch|tag>`; kosong = branch default `master`). Jangan menambahkan source ke sini.
2. Build selalu lewat `./build.sh` (atau manual dengan `--format docker`; tanpa itu
   `HEALTHCHECK` dibuang Podman). Jangan pakai `podman build` biasa tanpa
   `NINEROUTER_COMMIT` lalu berharap dapat source terbaru: layer `git clone` akan
   diambil dari cache. `build.sh` mengisi `NINEROUTER_COMMIT` sehingga cache otomatis
   batal saat upstream berubah.
   Push ke GHCR hanya bila pengguna meminta upload/update; image yang di-push harus
   image yang sama dengan yang dijalankan container `9router`.
   Hanya tag `latest`; jangan menambah tag versi. Rollback = build ulang dengan
   `NINEROUTER_REF` + `HEADROOM_VERSION` lama.
3. Jika upstream mengubah `Dockerfile`-nya (daftar `COPY` di stage runner, mis. modul
   `node_modules/*` tambahan yang tidak ter-trace), samakan stage `runner` di `Containerfile`.
   Cek: `https://github.com/decolua/9router/blob/master/Dockerfile`.
4. Jangan pernah menghapus atau menimpa `data/` (berisi `db/data.sqlite`, akun provider,
   API key). Backup dulu sebelum operasi berisiko.
5. Jangan mengubah IP/network/port tanpa permintaan eksplisit pengguna.
6. Dokumentasi untuk pengguna ditulis dalam Bahasa Indonesia, mengikuti gaya folder
   lain di `/mnt/varkir/Podman/` (mis. `voxcpm/run.sh`).
7. Setelah mengubah `Containerfile`/`entrypoint.sh`, verifikasi:
   ```bash
   PUSH=0 ./build.sh               # uji dulu tanpa upload
   podman rm -f 9router && <perintah run kanonik>
   podman healthcheck run 9router
   curl -sf http://localhost:20128/api/health
   podman exec 9router wget -qO- http://127.0.0.1:8787/readyz
   ls -ln data/   # pemilik harus uid 1000
   ```
   Baru setelah lolos: `./build.sh` (build dari cache + push).
8. Image GHCR hanya `linux/amd64` (dibangun di server ini). Jangan klaim dukungan arm64.

## Catatan teknis upstream

- Health check: `GET /api/health`.
- Versi rilis npm ada di `cli/package.json`; `package.json` root sering tertinggal. `build.sh`
  membaca `cli/package.json`, dan stage `source` menyamakan versi root agar `/api/version`
  (banner "New version available") benar.
- Tanpa `INITIAL_PASSWORD`, password default `123456` dan login non-localhost ditolak
  (`src/app/api/auth/login/route.js`).
- Tanpa `JWT_SECRET`, sesi tidak bertahan setelah restart.
- `DATA_DIR` yang tidak bisa ditulis → app diam-diam fallback ke `~/.9router`
  (`src/lib/dataDir.js`), jadi data hilang saat container dihapus. Karena itu
  entrypoint memberi peringatan bila `/app/data` tidak writable; `HOME` diarahkan ke
  `/app/data-home`.
- Driver DB: `better-sqlite3` (optional) dengan fallback `sql.js` (wasm).
- Fitur browser/playwright mengunduh runtime ke `<DATA_DIR>/runtime` saat pertama dipakai.
- Headroom: 9Router punya tombol Start/Stop sendiri (`src/lib/headroom/process.js`, spawn
  `headroom` dari PATH, pid di `<DATA_DIR>/headroom/proxy.pid`). Di image ini proxy dijalankan
  entrypoint, jadi Start dari dashboard bentrok port. `headroomEnabled` default `false`:
  harus dinyalakan di dashboard (Endpoint → Token Saver → Headroom). Fail open bila Headroom mati.
