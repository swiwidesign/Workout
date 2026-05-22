# Deploy SparkyFitness for free (Oracle Cloud + your domain)

This runs the full SparkyFitness stack (PostgreSQL + backend + frontend) on a
free Oracle Cloud VM, with automatic HTTPS via Caddy + Let's Encrypt, on your
own domain. No paid services required — only your domain name.

## What you'll end up with

```
Internet ──▶ Caddy (:80/:443, auto HTTPS) ──▶ frontend (nginx)
                                                 ├─ serves the React app
                                                 └─ proxies /api ──▶ server ──▶ PostgreSQL
```

---

## 1. Create the free Oracle Cloud VM

1. Sign up at <https://www.oracle.com/cloud/free/> (a card is required for identity
   verification; the **Always Free** resources are not charged).
2. Create a **Compute instance**:
   - **Shape:** `VM.Standard.A1.Flex` (Ampere/ARM, Always Free — give it ~2 OCPU / 6–12 GB RAM).
     The SparkyFitness images are multi-arch, so ARM works natively.
     (If A1 capacity is unavailable in your region, the Always Free
     `VM.Standard.E2.1.Micro` x86 shape also works but is smaller.)
   - **Image:** Ubuntu 22.04 or 24.04.
   - **Networking:** assign a **public IPv4 address**.
   - Add your SSH public key.
3. Note the instance's **public IP**.

## 2. Open ports 80 and 443

Oracle blocks inbound traffic in **two** places — do both:

**a) VCN Security List / NSG** (in the Oracle console):
Networking ▶ your VCN ▶ Security Lists ▶ add **Ingress Rules**:
- Source `0.0.0.0/0`, TCP, dest port `80`
- Source `0.0.0.0/0`, TCP, dest port `443`

**b) The instance firewall** (over SSH):
```bash
sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 80  -j ACCEPT
sudo iptables -I INPUT 6 -m state --state NEW -p tcp --dport 443 -j ACCEPT
sudo netfilter-persistent save   # persist across reboots
```
(On Ubuntu images Oracle uses iptables by default. If you use `ufw` instead:
`sudo ufw allow 80,443/tcp`.)

## 3. Install Docker

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER && newgrp docker
```

## 4. Point your domain at the VM

In your DNS provider (where you manage DNS — does **not** need to be Cloudflare),
create an **A record**:

| Type | Name                  | Value                  | TTL  |
|------|-----------------------|------------------------|------|
| A    | `fitness` (or `@`)    | `<your VM public IP>`  | auto |

So `fitness.example.com` → your VM. Wait a few minutes for it to propagate
(check with `dig +short fitness.example.com`). HTTPS won't issue until this
resolves to the VM.

## 5. Deploy

```bash
git clone https://github.com/swiwidesign/Workout.git
cd Workout
./setup.sh
```

`setup.sh` will ask for your domain (and optional emails), generate a `.env`
with strong random secrets, create data folders, pull the images, and start
everything. Watch it come up:

```bash
docker compose logs -f
```

Caddy will obtain a certificate automatically once your domain resolves to the
VM. Then open **https://your-domain** and create your account. The first
account you register with the email you set as `SPARKY_FITNESS_ADMIN_EMAIL`
becomes the admin.

> Tip: after creating your account, set `SPARKY_FITNESS_DISABLE_SIGNUP=true`
> in `.env` and run `docker compose up -d` to close public registration.

---

## Operating it

| Task            | Command                                  |
|-----------------|------------------------------------------|
| View logs       | `docker compose logs -f`                 |
| Restart         | `docker compose restart`                 |
| Stop            | `docker compose down`                    |
| Update images   | `docker compose pull && docker compose up -d` |
| Back up DB      | `docker exec sparkyfitness-db pg_dump -U sparky sparkyfitness_db > backup.sql` |

All persistent data lives under `./data/` (Postgres, uploads, backups, certs).
Your secrets live in `.env` (git-ignored — keep a copy somewhere safe).

## Troubleshooting

- **Cert not issuing / 526 / connection refused:** confirm the A record points
  at the VM (`dig +short your-domain`) and that ports 80+443 are open in *both*
  the Oracle Security List and the instance firewall. Caddy needs port 80
  reachable for the ACME challenge.
- **Login works but you get logged out / CORS errors:** make sure
  `SPARKY_FITNESS_FRONTEND_URL` in `.env` is exactly `https://your-domain`
  (no trailing slash), then `docker compose up -d`.
- **Out of memory on the micro x86 shape:** prefer the A1 (ARM) shape, which
  gives far more free RAM.
