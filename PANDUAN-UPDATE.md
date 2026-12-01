# Panduan update 9Router + Headroom

Container `9router` dijalankan manual dengan `podman run`, tanpa Quadlet.
Satu image `ghcr.io/varkir/9router:latest` berisi 9Router dan Headroom.
Data di `data/` dan rahasia di `.env` tidak berubah saat update.

## Perintah run

```bash
podman run -d --name 9router --network varkir --ip 10.20.0.13 -p 20128:20128 \
  --userns=keep-id --env-file /mnt/varkir/Podman/9router/.env \
  -v /mnt/varkir/Podman/9router/data:/app/data:Z \
  --restart always ghcr.io/varkir/9router:latest
```

## Update cepat

```bash
/mnt/varkir/Podman/9router/update.sh
```

Skrip ini menjalankan langkah 2-5 dan 7 di bawah. Bila cek gagal, skrip mencetak log dan keluar
dengan kode 1. Rollback: `NINEROUTER_REF=v0.5.109 HEADROOM_VERSION=0.43.0 ./update.sh`.

## Update manual

1. Cek versi yang sedang jalan dan versi upstream.

   ```bash
   podman inspect 9router --format '{{index .Config.Labels "org.opencontainers.image.version"}} {{index .Config.Labels "io.github.varkir.headroom.version"}}'
   curl -fsSL https://raw.githubusercontent.com/decolua/9router/HEAD/package.json | grep -m1 '"version"'
   curl -fsSL https://pypi.org/pypi/headroom-ai/json | python3 -c 'import json,sys; print(json.load(sys.stdin)["info"]["version"])'
   ```

2. Backup data dan `.env`.

   ```bash
   cd /mnt/varkir/Podman/9router
   (umask 077; tar czf ~/9router-backup-$(date +%F-%H%M).tar.gz data .env)
   ```

3. Build image baru. `PUSH=0` = tanpa upload ke GHCR.

   ```bash
   PUSH=0 ./build.sh --pull
   ```

   Hasilnya hanya diberi tag `latest`.

4. Ganti container. Data tetap aman karena ada di `data/`.

   ```bash
   podman rm -f 9router
   ```

   Lalu jalankan **Perintah run** di atas.

5. Cek hasilnya.

   ```bash
   podman ps --filter name=9router
   podman healthcheck run 9router && echo sehat
   curl -s http://localhost:20128/api/health
   podman exec 9router wget -qO- http://127.0.0.1:8787/readyz && echo headroom-siap
   ```

6. Upload ke GHCR, hanya bila perlu. Butuh `podman login ghcr.io -u varkir`.

   ```bash
   ./build.sh
   ```

   Build memakai cache, jadi image yang di-upload sama dengan yang jalan.

7. Hapus image lama yang tidak bertag.

   ```bash
   podman image prune -f
   ```

## Rollback

Hanya ada tag `latest`, jadi rollback = build ulang versi lama.

```bash
NINEROUTER_REF=v0.5.109 HEADROOM_VERSION=0.43.0 PUSH=0 ./build.sh
podman rm -f 9router
```

Lalu jalankan **Perintah run** di atas. Bila data rusak, pulihkan dari backup langkah 2.

## Catatan

- Auto-start setelah reboot memakai `--restart always` dan `podman-restart.service`.
  Cek: `systemctl --user is-enabled podman-restart.service` harus `enabled`.
- Jangan buat `~/.config/containers/systemd/9router.container`.
  Quadlet akan membuat container dengan nama yang sama dan bentrok dengan `podman run`.
- Jangan hapus `data/`. Isinya database, akun provider dan API key.
