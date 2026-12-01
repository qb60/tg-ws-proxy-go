# Telegram WS Proxy (Go)

[Русский](README_ru.md)

Telegram proxy for OpenWrt with SOCKS5 and MTProto modes. The LuCI packages support OpenWrt 25.12 on `aarch64_cortex-a53`.

For a clean installation, run either command as root on the router.

```sh
wget -O - https://raw.githubusercontent.com/qb60/tg-ws-proxy-go/main/install.sh | sh
```

```sh
curl -fsSL https://raw.githubusercontent.com/qb60/tg-ws-proxy-go/main/install.sh | sh
```

## LuCI

Open **Services → Telegram WS Proxy (Go)**. The service starts automatically in SOCKS5 mode on `127.0.0.1:1080` and tries Cloudflare first.

- **General** sets the proxy mode, listen address, port, credentials, and logging. For SOCKS5 from another device, enter the router’s LAN IP here, then use that IP, port, username, and password in Telegram. For MTProto, enter the secret and the IP reachable by the client, apply the settings, then click **Open in Telegram**.
- **Routing** sets the Cloudflare domains and order, DC mappings, upstream MTProto proxies, WebSocket pool size, and firewall mark.
- **System log** shows recent service messages. The buttons above the tabs control the running service and its autostart separately.

Click **Save & Apply** after editing settings.

## Configuration and command line

On OpenWrt, the settings are stored in `/etc/config/tg-ws-proxy-go`, in the `config proxy 'main'` section. Use `option` for single values and a separate `list` line for each list entry. When running the binary directly, pass settings as flags.

| UCI | CLI | Default | Description |
| --- | --- | --- | --- |
| `mode` | `--mode` | `socks5` | Select `socks5` or `mtproto`. |
| `host`, `port` | `--host`, `--port` | `127.0.0.1`, `1080` | Listen address and port. |
| `username`, `password` | `--username`, `--password` | Empty | Set both to require SOCKS5 authentication. |
| `secret` | `--secret` | Empty | Required for MTProto. Use a 32-digit hex secret or a valid `dd`/`ee` prefixed secret. |
| `link_ip` | `--link-ip` | Empty | Address to include in the MTProto link. |
| `verbose` | `--verbose` | Off | Enable detailed logging. |
| `cf_proxy` | `--cf-proxy` | On in OpenWrt, off in CLI | Enable Cloudflare WebSocket routing. |
| `cf_proxy_first` | `--cf-proxy-first` | On in OpenWrt, off in CLI | Try Cloudflare before direct WebSocket. If off and Cloudflare routing is enabled, try the direct route first. |
| `cf_domain` (list) | `--cf-domain` | Built-in list when Cloudflare is enabled | Specify custom domains, one per UCI list entry or comma-separated in the flag. |
| `cf_balance` | `--cf-balance` | Off | Rotate among configured Cloudflare domains. |
| `dc_ip` (list) | `--dc-ip` (repeatable) | Built-in mappings for DC 2 and 4 | Replace the mappings with entries in `DC:IPv4` format. |
| `upstream_proxy` (list) | `--mtproto-proxy` (repeatable) | Empty | MTProto fallback proxies in `HOST:PORT:SECRET` format. |
| `pool_size` | `--pool-size` | `4` | Number of idle WebSocket connections to keep per pool. Use `0` to disable pooling. |
| `fwmark` | `--fwmark` | `0` | Linux firewall mark for outgoing proxy TCP connections. Use decimal or hexadecimal notation. Use `0` to disable marking. |
| — | `--buf-kb` | `256` KB | Socket buffer size. |
| — | `--pool-max-age` | `55s` | Maximum age of an idle WebSocket connection in the pool. |
| — | `--pool-refill-delay` | `250ms` | Delay between adding connections to the pool. |
| — | `--dial-timeout` | `10s` | Outgoing TCP connection timeout. |
| — | `--init-timeout` | `15s` | Time to receive the client's MTProto initialization data. |

## Links

- [Original TG WS Proxy by Flowseal](https://github.com/Flowseal/tg-ws-proxy)
- [Go port by d0mhate](https://github.com/d0mhate/-tg-ws-proxy-Manager-go)
