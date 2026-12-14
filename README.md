# APISIX API Gateway Demo

A self-contained setup of **Apache APISIX** as an API gateway in front of a small FastAPI backend, with **etcd** running natively on the host as a systemd service.

This is a clean, generic rebuild of a gateway setup I worked on during my DevOps internship. It uses no company code, data or infrastructure details.

## What it shows

- APISIX 3.x running in Docker, storing its configuration in **native etcd**
- etcd as a **systemd service** with its own non-root user and automatic start on boot
- Only the gateway is exposed. **etcd, the Admin API and the backend listen on localhost only**
- Two authentication methods:
  - **API key** (`key-auth`) for applications calling `/api/*`
  - **Username + password** (`basic-auth`) for people reading the Swagger docs
- Credentials are stripped by the gateway (`hide_credentials`) before reaching the backend
- Optional **HTTPS** with a certificate loaded into APISIX
- An end-to-end test script that proves each rule works

## Architecture

```text
                 Client (curl / browser / app)
                              │
                              ▼
              ┌───────────────────────────────┐
              │   APISIX gateway (Docker)     │
              │   :9080 HTTP   :9443 HTTPS    │
              │                               │
              │  /health   → public           │
              │  /api/*    → key-auth         │
              │  /docs     → basic-auth       │
              └──────────────┬────────────────┘
                             │ 127.0.0.1:8006
                             ▼
              ┌───────────────────────────────┐
              │  FastAPI backend (Docker)     │
              │  bound to localhost only      │
              └───────────────────────────────┘

  APISIX config ──► etcd (native, systemd)    127.0.0.1:2379
  Admin API     ──► APISIX                    127.0.0.1:9180
```

| Component | Runs as | Listens on |
|---|---|---|
| APISIX gateway | Docker, host network | `0.0.0.0:9080`, `0.0.0.0:9443` |
| APISIX Admin API | inside APISIX | `127.0.0.1:9180` |
| etcd | systemd, user `etcd` | `127.0.0.1:2379` |
| Backend | Docker | `127.0.0.1:8006` |

## Design decisions

**etcd runs natively, not in a container.** etcd is the source of truth for the gateway configuration. Running it as a systemd service on the host keeps it independent of Docker. It also makes it easier to grow into a cluster or let other hosts reach it later.

**APISIX uses host networking.** Inside a normal container, `127.0.0.1` means the container itself. With `network_mode: host`, APISIX shares the VM's network, so it can reach etcd on `127.0.0.1:2379` without exposing etcd to the network.

**Everything except the gateway stays on localhost.** The Admin API, etcd and the backend are not reachable from outside the VM, so the only way in is through the gateway and its authentication rules.

**Different authentication for different users.** Applications use an API key. People browsing the docs use a username and password. Both are managed as APISIX consumers, so the backend doesn't need any authentication code.

## Quick start

Requirements: a **Debian 12/13 VM** (VirtualBox, Multipass or a small cloud VM) with `sudo` access.

```bash
git clone https://github.com/<your-username>/apisix-gateway-demo.git
cd apisix-gateway-demo
./scripts/bootstrap.sh
```

`bootstrap.sh` runs these steps in order. You can also run them one by one:

| Step | Script |
|---|---|
| Install Docker Engine + Compose | `scripts/install-docker.sh` |
| Install etcd as a systemd service | `scripts/install-etcd.sh` |
| Generate keys and install the APISIX config | `scripts/prepare-apisix.sh` |
| Start APISIX and the backend | `sudo docker compose up -d --build` |
| Create upstream, consumers and routes | `scripts/setup-routes.sh` |
| Run the end-to-end test | `scripts/test-auth.sh` |

The generated keys are stored in `.env`, which is git-ignored.

## Testing

```bash
./scripts/test-auth.sh
```

Expected output:

```text
  PASS  Health check (public)                  200
  PASS  API without key                        401
  PASS  API with wrong key                     401
  PASS  API with valid key                     200
  PASS  Docs without login                     401
  PASS  Docs with wrong password               401
  PASS  Docs with valid login                  200
  PASS  Unknown path                           404
```

Manual request, without putting the key on the command line or in shell history:

```bash
IFS= read -r -s -p "API key: " API_KEY; echo
curl -i -H "apikey: $API_KEY" "http://127.0.0.1:9080/api/v1/parts?q=filter"
```

Open `http://<vm-ip>:9080/docs` in a browser to see the login prompt. Use the **Authorize** button in Swagger to send the API key with "Try it out" requests.

## Optional: HTTPS

```bash
./scripts/setup-tls.sh api.local
curl --cacert certs/api.local.crt --resolve api.local:9443:127.0.0.1 https://api.local:9443/health
```

This uses a self-signed certificate for local testing. On a public server with a real domain, use a certificate from a trusted CA such as Let's Encrypt.

## Troubleshooting and lessons learned

**APISIX keeps restarting (`Restarting (1)` in `docker ps`).**
Always start with `sudo docker logs apisix`.

- *`Permission denied` on `logs/error.log`*: a host log directory was mounted that the container user couldn't write to. Removing the unnecessary mount fixed it.
- *`failed to open file config.yaml for writing`*: APISIX may write to its config during startup, so it can't be mounted read-only (`:ro`). The file must also belong to the user the container runs as. Find it with:
  ```bash
  sudo docker run --rm --entrypoint sh apache/apisix:3.18.0-debian -c id
  # uid=636(apisix) gid=636(apisix)
  ```
  Then `chown 636:636` the config file (done by `prepare-apisix.sh`).

**`404 Route Not Found` from APISIX.** This is good news: the gateway is running and answering. There is just no route for that path yet.

**Wrong or self-signed certificate when calling the public IP from inside the network.** When a server inside a private network calls the gateway's public IP, the traffic can go out through the network gateway and land on a different TLS endpoint. Testing APISIX directly on its internal IP shows whether the gateway itself is fine. The clean fix is **split DNS**: internal clients resolve the domain to the internal IP, and external clients to the public IP. For a single host, an `/etc/hosts` entry works as a temporary fix.

**Useful checks**

```bash
sudo ss -lntp | grep -E '2379|9080|9180|9443|8006'
etcdctl --endpoints=http://127.0.0.1:2379 endpoint health
sudo systemctl status etcd
sudo docker compose ps
```

## Clean up

```bash
sudo docker compose down
sudo systemctl disable --now etcd
```

## Possible next steps

- Rate limiting (`limit-count`) per consumer
- JWT or OpenID Connect authentication
- Prometheus metrics plugin + Grafana dashboard
- A three-node etcd cluster with TLS between members
