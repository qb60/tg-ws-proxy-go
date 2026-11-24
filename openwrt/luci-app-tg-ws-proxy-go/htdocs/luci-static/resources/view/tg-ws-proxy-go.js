'use strict';
'require view';
'require form';
'require poll';
'require rpc';
'require ui';

const config = 'tg-ws-proxy-go';
const object = 'luci.tg-ws-proxy-go';
const status = rpc.declare({ object, method: 'status' });
const logs = rpc.declare({ object, method: 'logs', expect: { logs: '' } });
const action = rpc.declare({ object, method: 'action', params: [ 'action' ], expect: { ok: false } });

function validSecret(value) {
	return /^(?:[0-9a-f]{32}|(?:dd|ee)(?:[0-9a-f]{2}){16,})$/i.test(value);
}

return view.extend({
	render() {
		const map = new form.Map(config);
		const parse = map.parse.bind(map);
		map.parse = async () => {
			try {
				await parse();
			} catch (error) {
				// LuCI can stage valid fields before another field fails validation.
				map.data.unload(config);
				await map.data.load(config);
				throw error;
			}
		};
		const section = map.section(form.NamedSection, 'main', 'proxy');
		section.tab('general', _('General'));
		section.tab('routing', _('Routing'));
		section.tab('log', _('System log'));

		const version = E('span', {}, _('Checking…'));
		const running = E('span', {}, _('Checking…'));
		const autostart = E('span', {}, _('Checking…'));
		const output = E('pre', { style: 'max-height: 25em; overflow: auto; white-space: pre-wrap' });
		const writable = L.hasViewPermission() === true;
		const buttons = [];
		let state;
		let busy = false;
		const updateButtons = () => buttons.forEach(({ element, available }) => {
			element.disabled = !writable || !state || busy || !available(state);
		});
		const refresh = async () => {
			try {
				state = await status();
				if (typeof state.running !== 'boolean' || typeof state.autostart !== 'boolean')
					throw new Error(_('Invalid service status.'));
				version.textContent = state.version || _('Unavailable');
				running.textContent = state.running ? _('Running') : _('Stopped');
				autostart.textContent = state.autostart ? _('Enabled') : _('Disabled');
			} catch (error) {
				state = null;
				version.textContent = running.textContent = autostart.textContent = _('Unavailable');
			}
			updateButtons();
		};
		const control = (command, label, style, available) => {
			const element = E('button', {
				type: 'button',
				class: 'cbi-button cbi-button-' + style,
				disabled: true,
				click: async () => {
					busy = true;
					updateButtons();
					try {
						if (!await action(command))
							throw new Error(_('The service action failed. Check the system log.'));
					} catch (error) {
						ui.addNotification(null, E('p', {}, [ error.message ]), 'danger');
					} finally {
						busy = false;
						await refresh();
					}
				}
			}, label);
			buttons.push({ element, available });
			return element;
		};
		const information = E('table', {
			class: 'table',
			style: 'width:100%;max-width:32rem;table-layout:fixed;margin-bottom:1em'
		}, E('tbody', {}, [
			[ _('Version'), version ],
			[ _('Status'), running ],
			[ _('Autostart'), autostart ]
		].map(([ label, value ]) => E('tr', { class: 'tr' }, [
			E('th', { class: 'td', scope: 'row', style: 'width:40%;text-align:left;font-weight:normal' }, label),
			E('td', { class: 'td', style: 'overflow-wrap:anywhere' }, value)
		]))));
		const actionRow = (label, actions) => E('div', {
			role: 'group',
			'aria-label': label,
			style: 'display:flex;flex-wrap:wrap;align-items:center;gap:.5em 1em;margin:.75em 0'
		}, [
			E('span', { style: 'min-width:5em' }, label),
			E('div', { style: 'display:flex;flex-wrap:wrap;gap:.5em' }, actions)
		]);
		const controls = E('div', { class: 'cbi-section' }, [
			information,
			actionRow(_('Autostart'), [
				control('enable', _('Enable'), 'positive', s => !s.autostart),
				control('disable', _('Disable'), 'negative', s => s.autostart) ]),
			actionRow(_('Service'), [
				control('start', _('Start'), 'action', s => !s.running),
				control('restart', _('Restart'), 'action', s => s.running),
				control('stop', _('Stop'), 'negative', s => s.running) ])
		]);
		let o = section.taboption('general', form.ListValue, 'mode', _('Proxy mode'));
		o.value('socks5', 'SOCKS5');
		o.value('mtproto', 'MTProto');
		o.default = 'socks5';
		o.rmempty = false;

		o = section.taboption('general', form.Value, 'host', _('Listen address'));
		o.datatype = 'ipaddr';
		o.default = '127.0.0.1';
		o.rmempty = false;

		o = section.taboption('general', form.Value, 'port', _('Listen port'));
		o.datatype = 'range(1,65535)';
		o.default = '1080';
		o.rmempty = false;

		const username = section.taboption('general', form.Value, 'username', _('SOCKS5 username'));
		const password = section.taboption('general', form.Value, 'password', _('SOCKS5 password'));
		password.password = true;
		for (const field of [ username, password ]) {
			field.depends('mode', 'socks5');
			field.retain = true;
			field.validate = (id, value) => {
				const other = field === username ? password : username;
				return Boolean(value) === Boolean(other.formvalue(id)) || _('Set both the username and password.');
			};
		}

		o = section.taboption('general', form.Value, 'secret', _('MTProto secret'));
		o.password = true;
		o.rmempty = false;
		o.retain = true;
		o.depends('mode', 'mtproto');
		o.validate = (id, value) => validSecret(value) || _('Enter a valid hexadecimal MTProto secret.');
		o.renderWidget = function(id, index, value) {
			const field = form.Value.prototype.renderWidget.call(this, id, index, value);
			field.querySelector('.control-group').appendChild(E('button', {
				type: 'button',
				class: 'cbi-button cbi-button-action',
				disabled: writable ? null : '',
				click: () => {
					const bytes = crypto.getRandomValues(new Uint8Array(16));
					const secret = 'dd' + Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
					const widget = this.getUIElement(id);
					widget.setValue(secret);
					widget.triggerValidation();
				}
			}, _('Generate')));
			return field;
		};

		o = section.taboption('general', form.Value, 'link_ip', _('MTProto public IP'));
		o.datatype = 'ipaddr';
		o.retain = true;
		o.depends('mode', 'mtproto');

		o = section.taboption('general', form.DummyValue, '_link', _('MTProto link'));
		o.depends('mode', 'mtproto');
		o.renderWidget = id => {
			const host = map.data.get(config, id, 'link_ip');
			const secret = map.data.get(config, id, 'secret') || '';
			if (!host || !validSecret(secret))
				return E('span', {}, _('Save a public IP and secret to generate a link.'));
			const port = map.data.get(config, id, 'port') || '1080';
			const params = new URLSearchParams({ server: host, port, secret: secret.length === 32 ? 'dd' + secret : secret });
			return E('a', { href: 'tg://proxy?' + params.toString() }, _('Open in Telegram'));
		};

		o = section.taboption('general', form.Flag, 'verbose', _('Verbose logging'));

		for (const [ key, label, value ] of [
			[ 'cf_proxy', _('Cloudflare'), '1' ],
			[ 'cf_proxy_first', _('Try Cloudflare first'), '1' ],
			[ 'cf_balance', _('Balance Cloudflare domains'), '0' ]
		]) {
			o = section.taboption('routing', form.Flag, key, label);
			o.default = value;
			o.rmempty = false;
			if (key !== 'cf_proxy') {
				o.retain = true;
				o.depends('cf_proxy', '1');
			}
		}

		o = section.taboption('routing', form.DynamicList, 'cf_domain', _('Custom Cloudflare domains'), _('Leave empty to use the built-in domains.'));
		o.retain = true;
		o.depends('cf_proxy', '1');
		o.validate = (id, value) => !value || /^(?:[\p{L}\p{N}](?:[\p{L}\p{N}-]{0,61}[\p{L}\p{N}])?\.)+[\p{L}]{2,63}$/u.test(value) || _('Enter a domain name.');

		o = section.taboption('routing', form.DynamicList, 'dc_ip', _('DC mappings'));
		o.placeholder = '2:149.154.167.220';
		o.validate = (id, value) => {
			const match = /^-?\d+:(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(value);
			return !value || (match && match.slice(1).every(part => Number(part) <= 255 && String(Number(part)) === part)) || _('Enter a DC number and IPv4 address.');
		};

		o = section.taboption('routing', form.DynamicList, 'upstream_proxy', _('MTProto upstream proxies'));
		o.placeholder = 'HOST:PORT:SECRET';
		o.retain = true;
		o.depends('mode', 'mtproto');
		o.validate = (id, value) => {
			const match = /^([^:\s]+):(\d+):([0-9a-f]+)$/i.exec(value);
			return !value || (match && Number(match[2]) >= 1 && Number(match[2]) <= 65535 && validSecret(match[3])) || _('Enter a host, port and hexadecimal MTProto secret.');
		};

		o = section.taboption('routing', form.Value, 'pool_size', _('WebSocket pool size'));
		o.datatype = 'uinteger';
		o.default = '4';
		o.rmempty = false;

		o = section.taboption('routing', form.Value, 'fwmark', _('Firewall mark'), _('Use 0 to disable.'));
		o.default = '0';
		o.rmempty = false;
		o.validate = (id, value) => /^(?:\d+|0x[0-9a-f]+)$/i.test(value) && Number(value) <= 0xffffffff || _('Enter a decimal or hexadecimal 32-bit mark.');

		o = section.taboption('log', form.DummyValue, '_log', _('Recent log entries'));
		o.renderWidget = () => output;

		const refreshLog = async () => {
			if (!output.getClientRects().length)
				return;
			try {
				output.textContent = await logs() || _('No log entries.');
			} catch (error) {
				output.textContent = _('The system log is unavailable.');
			}
		};
		return map.render().then(nodes => {
			const page = E('div', {}, [ E('h2', {}, _('Telegram WS Proxy (Go)')), controls, nodes ]);
			nodes.addEventListener('click', () => requestAnimationFrame(refreshLog));
			refresh();
			poll.add(() => busy ? null : Promise.all([ refresh(), refreshLog() ]), 5);
			return page;
		});
	}
});
