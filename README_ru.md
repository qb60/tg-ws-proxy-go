# Telegram WS Proxy (Go)

[English](README.md)

Прокси для Telegram на OpenWrt с режимами SOCKS5 и MTProto. Пакеты LuCI поддерживают OpenWrt 25.12 на `aarch64_cortex-a53`.

Для чистой установки выполните одну из команд на роутере от root.

```sh
wget -O - https://raw.githubusercontent.com/qb60/tg-ws-proxy-go/main/install.sh | sh
```

```sh
curl -fsSL https://raw.githubusercontent.com/qb60/tg-ws-proxy-go/main/install.sh | sh
```

## LuCI

Откройте **Services → Telegram WS Proxy (Go)**. Сервис запускается автоматически в режиме SOCKS5 на `127.0.0.1:1080` и сначала пробует Cloudflare.

- **General** — режим прокси, адрес и порт прослушивания, учётные данные и подробные логи. Чтобы подключиться к SOCKS5 с другого устройства, укажите здесь LAN-адрес роутера. В Telegram введите этот адрес, порт, логин и пароль. Для MTProto задайте секрет и IP-адрес, доступный клиенту, примените настройки и нажмите **Open in Telegram**.
- **Routing** — порядок подключения через Cloudflare и список доменов, адреса дата-центров Telegram, резервные MTProto-прокси, размер пула WebSocket и метка пакетов.
- **System log** — последние сообщения сервиса. Кнопки над вкладками управляют запуском сервиса и автозапуском независимо друг от друга.

После изменений нажмите **Save & Apply**.

## Конфигурация и командная строка

В OpenWrt настройки хранятся в файле `/etc/config/tg-ws-proxy-go` в секции `config proxy 'main'`. Одиночные значения задаются через `option`, для каждого элемента списка нужна отдельная строка `list`. При прямом запуске бинарника настройки передаются флагами.

| UCI | Флаг | По умолчанию | Назначение |
| --- | --- | --- | --- |
| `mode` | `--mode` | `socks5` | Режим `socks5` или `mtproto`. |
| `host`, `port` | `--host`, `--port` | `127.0.0.1`, `1080` | Адрес и порт прослушивания. |
| `username`, `password` | `--username`, `--password` | Пусто | Задайте оба значения, чтобы включить авторизацию SOCKS5. |
| `secret` | `--secret` | Пусто | Обязательный секрет MTProto. Используйте 32 шестнадцатеричных символа или секрет с префиксом `dd`/`ee`. |
| `link_ip` | `--link-ip` | Пусто | Адрес для ссылки MTProto. |
| `verbose` | `--verbose` | Выкл. | Подробные логи. |
| `cf_proxy` | `--cf-proxy` | Вкл. в OpenWrt, выкл. при прямом запуске | Подключение через Cloudflare WebSocket. |
| `cf_proxy_first` | `--cf-proxy-first` | Вкл. в OpenWrt, выкл. при прямом запуске | Сначала пробовать Cloudflare. Если выключено, при включённом Cloudflare первым пробуется прямой WebSocket. |
| `cf_domain` (список) | `--cf-domain` | Встроенный список при включённом Cloudflare | Свои домены. В UCI — по одному на строку списка, во флаге — через запятую. |
| `cf_balance` | `--cf-balance` | Выкл. | Чередовать настроенные домены Cloudflare. |
| `dc_ip` (список) | `--dc-ip` (повторяемый) | Встроенные адреса для DC 2 и 4 | Заменить набор адресов записями вида `DC:IPv4`. |
| `upstream_proxy` (список) | `--mtproto-proxy` (повторяемый) | Пусто | Резервные MTProto-прокси в формате `HOST:PORT:SECRET`. |
| `pool_size` | `--pool-size` | `4` | Число готовых WebSocket-соединений в каждом пуле. `0` отключает пулы. |
| `fwmark` | `--fwmark` | `0` | Метка исходящих TCP-соединений прокси в Linux. Допустимы десятичный и шестнадцатеричный форматы. `0` отключает метку. |
| — | `--buf-kb` | `256` КБ | Размер буфера сокета. |
| — | `--pool-max-age` | `55s` | Максимальное время жизни свободного WebSocket-соединения в пуле. |
| — | `--pool-refill-delay` | `250ms` | Пауза между добавлениями соединений в пул. |
| — | `--dial-timeout` | `10s` | Таймаут исходящего TCP-подключения. |
| — | `--init-timeout` | `15s` | Время ожидания данных инициализации MTProto от клиента. |

## Ссылки

- [Оригинальный TG WS Proxy от Flowseal](https://github.com/Flowseal/tg-ws-proxy)
- [Порт на Go от d0mhate](https://github.com/d0mhate/-tg-ws-proxy-Manager-go)
