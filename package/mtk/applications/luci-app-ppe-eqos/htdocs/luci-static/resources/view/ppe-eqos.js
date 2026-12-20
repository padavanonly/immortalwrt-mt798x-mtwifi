'use strict';
'require form';
'require fs';
'require network';
'require poll';
'require uci';
'require view';

function format_rate(bps) {
	if (bps >= 1000000000)
		return '%.2f Gbit/s'.format(bps / 1000000000);
	if (bps >= 1000000)
		return '%.2f Mbit/s'.format(bps / 1000000);
	if (bps >= 1000)
		return '%.2f kbit/s'.format(bps / 1000);
	return '%d bit/s'.format(bps);
}

function format_bytes(bytes) {
	const units = [ 'B', 'KiB', 'MiB', 'GiB', 'TiB' ];
	let value = bytes;
	let unit = 0;

	while (value >= 1024 && unit < units.length - 1) {
		value /= 1024;
		unit++;
	}
	return unit ? '%.2f %s'.format(value, units[unit]) : '%d B'.format(bytes);
}

function validate_hhmm(section_id, value) {
	return /^([01]\d|2[0-3]):[0-5]\d$/.test(value) ? true : _('Invalid time, use HH:MM.');
}

return view.extend({
	sortHeader(key, title) {
		return E('th', {
			'class': 'th',
			'style': 'cursor:pointer',
			'title': _('Click to sort descending'),
			'click': L.bind(function() {
				this.statsSort = key;
				this.renderStatsRows();
			}, this)
		}, title);
	},

	renderStats() {
		return E('div', { 'class': 'cbi-section' }, [
			E('h3', _('Client Speed')),
			E('div', { 'class': 'cbi-section-descr' },
				_('Requires hardware offload to be enabled. Data is stored in RAM and is cleared after a reboot.')),
			E('table', { 'class': 'table', 'id': 'ppe-client-stats' },
				E('tr', { 'class': 'tr table-titles' }, [
					E('th', { 'class': 'th' }, _('Client IP / MAC')),
					this.sortHeader('upload_rate', _('Upload rate')),
					this.sortHeader('download_rate', _('Download rate')),
					this.sortHeader('upload', _('Total uploaded')),
					this.sortHeader('download', _('Total downloaded'))
				]))
		]);
	},

	renderStatsRows() {
		if (!this.statsTable)
			return;
		const clients = (this.statsClients || []).slice();
		const key = this.statsSort || 'total';
		const rows = [];

		clients.sort((a, b) => key === 'total'
			? (b.upload + b.download) - (a.upload + a.download)
			: b[key] - a[key]);
		clients.forEach(function(client) {
			const label = client.hostname ? '%s (%s)'.format(client.ip, client.hostname) : client.ip;
			rows.push([
				E('div', [ label, E('br'), E('small', client.mac) ]),
				format_rate(client.upload_rate),
				format_rate(client.download_rate),
				format_bytes(client.upload),
				format_bytes(client.download)
			]);
		});
		cbi_update_table(this.statsTable, rows, E('em', _('No PPE traffic')));
	},

	updateStats(table) {
		if (this.statsBusy)
			return;
		this.statsTable = table;
		this.statsBusy = true;
		return fs.exec('/usr/sbin/ppe-eqos-stats').then(L.bind(function(res) {
			const result = JSON.parse(res.stdout || '{"clients":[]}');
			this.statsClients = result.clients || [];
			this.renderStatsRows();
		}, this)).catch(function() {}).finally(L.bind(function() {
			this.statsBusy = false;
		}, this));
	},

	load() {
		return Promise.all([
			uci.load('ppe-eqos'),
			network.getHostHints()
		]);
	},

	render(data) {
		let m, s, o;

		m = new form.Map('ppe-eqos', _('Network Speed Management'),
			_('Per-client IPv4 and IPv6 bandwidth control using MediaTek QDMA hardware queues.'));

		s = m.section(form.NamedSection, 'config', 'ppe-eqos');

		o = s.option(form.Flag, 'enabled', _('Enable'));
		o.default = o.disabled;
		o.rmempty = false;

		o = s.option(form.Flag, 'schedule_enabled', _('Enable time schedule'),
			_('Run bandwidth limits only during the specified daily time period. Overnight periods are supported; identical start and stop times mean all day.'));
		o.default = o.disabled;
		o.rmempty = false;

		o = s.option(form.Value, 'start_time', _('Start time'));
		o.depends('schedule_enabled', '1');
		o.default = '00:00';
		o.rmempty = false;
		o.validate = validate_hhmm;

		o = s.option(form.Value, 'stop_time', _('Stop time'));
		o.depends('schedule_enabled', '1');
		o.default = '00:00';
		o.rmempty = false;
		o.validate = validate_hhmm;

		o = s.option(form.Flag, 'ipv6enabled', _('Enable IPv6'),
			_('Match IPv6 clients by MAC address so changing IPv6 addresses do not affect rate limiting.'));
		o.default = o.enabled;
		o.rmempty = false;

		o = s.option(form.Value, 'download', _('Download speed (kbit/s)'),
			_('Total download bandwidth. Set to 0 to disable the global download limit.'));
		o.datatype = 'and(uinteger,min(0))';
		o.rmempty = false;

		o = s.option(form.Value, 'upload', _('Upload speed (kbit/s)'),
			_('Total upload bandwidth. Set to 0 to disable the global upload limit.'));
		o.datatype = 'and(uinteger,min(0))';
		o.rmempty = false;

		s = m.section(form.TableSection, 'device', _('Client speed limits'),
			_('Queue IDs are assigned automatically. Up to 26 clients can use hardware rate limiting.'));
		s.addremove = true;
		s.anonymous = true;
		s.sortable = true;

		o = s.option(form.Flag, 'enabled', _('Enable'));
		o.default = o.enabled;

		o = s.option(form.Value, 'ip', _('IPv4 address'));
		o.datatype = 'ip4addr';
		for (let i of Object.entries(data[1]?.hosts))
			for (let v in i[1].ipaddrs)
				if (i[1].ipaddrs[v]) {
					const ip = i[1].ipaddrs[v], name = i[1].name;
					o.value(ip, name ? String.format('%s (%s)', ip, name) : ip);
				}
		o.rmempty = true;

		const hosts = data[1]?.hosts || {};
		o = s.option(form.Value, 'mac', _('MAC address (IPv6)'));
		o.datatype = 'macaddr';
		Object.keys(hosts).forEach(function(mac) {
			const name = hosts[mac].name || L.toArray(hosts[mac].ipaddrs || hosts[mac].ipv4)[0];
			o.value(mac, name ? '%s (%s)'.format(mac, name) : mac);
		});
		o.rmempty = true;

		o = s.option(form.Value, 'download', _('Download speed (kbit/s)'));
		o.datatype = 'and(uinteger,min(0))';
		o.rmempty = false;

		o = s.option(form.Value, 'upload', _('Upload speed (kbit/s)'));
		o.datatype = 'and(uinteger,min(0))';
		o.rmempty = false;

		o = s.option(form.Value, 'comment', _('Comment'));
		o.rmempty = true;

		return m.render().then(L.bind(function(nodes) {
			const stats = this.renderStats();
			const table = stats.querySelector('#ppe-client-stats');

			this.updateStats(table);
			poll.add(L.bind(this.updateStats, this, table), 1);
			poll.start();
			return E([ stats, nodes ]);
		}, this));
	}
});
