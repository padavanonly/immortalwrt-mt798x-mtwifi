// Copyright (C) 2026 ImmortalWrt.org
// Shared ucode fancontrol hardware, config, sensor, and curve engine

'use strict';

import * as fs from 'fs';

let libubus = null;
try {
	libubus = require('ubus');
}
catch (e) {
	libubus = null;
}

const ROOT = getenv('FANCTRL_ROOT') || '';
const CONFIG_PATH = '/etc/config/fancontrol';
const PID_PATH = '/var/run/fancontrol.pid';
const OWNER_PATH = '/var/run/fancontrol.owner.json';
const READY_PATH = '/var/run/fancontrol.ready';
const STATE_PATH = '/var/run/fancontrol.state.json';
const MODEM_CACHE_PATH = '/var/run/fancontrol.modem_temp.json';
const TRIPS_PATH = '/var/run/fancontrol.trips';
const ERROR_PATH = '/var/run/fancontrol.error';
const WPS_ACTIVE_PATH = '/tmp/fancontrol.wps_active';
const LUCIMSG_PATH = '/tmp/fancontrol.lucimsg';

const MODE_TABLE = {
	stop:     { pwm: 64,   label: 'Silent Mode' },
	low:      { pwm: 128,  label: 'Low Speed Mode' },
	normal:   { pwm: 192,  label: 'Normal Mode' },
	turbo:    { pwm: 255,  label: 'Turbo Mode' },
	smart:    { pwm: null, label: 'Smart Thermal Mode' },
	kernel:   { pwm: null, label: 'Kernel Thermal Mode' },
	stepless: { pwm: null, label: 'Stepless Mode' }
};

const VALID_SOURCES = {
	cpu: true,
	modem: true,
	max: true
};

const VALID_DRIVERS = {
	auto: true,
	hwmon_pwm: true,
	hwmon_gpio: true,
	gpio_duty: true,
	sysfs_pwm: true
};

const VALID_INVERTED = {
	auto: true,
	'0': true,
	'1': true
};

const DEFAULT_CONFIG = {
	mode: 'smart',
	stepless_pwm: 192,
	temp_source: 'cpu',
	driver: 'auto',
	inverted: 'auto',
	hwmon_path: '',
	pwm_chip: '0',
	pwm_channel: '0',
	pwm_period: 40000,
	start_temp: 40,
	full_temp: 75,
	min_pwm: 64,
	max_pwm: 255,
	hysteresis: 2,
	slew_rate: 12,
	wps_turbo: 0,
	board_init: 0,
	migrated: 0
};

function rpath(path) {
	if (!ROOT || ROOT == '')
		return path;
	if (index(path, ROOT) === 0)
		return path;
	return ROOT + path;
};

function ensure_parent_dir(full_path) {
	let slash = rindex(full_path, '/');
	if (slash <= 0)
		return;
	let dir = substr(full_path, 0, slash);
	let parts = split(dir, '/');
	let cur = '';
	for (let p in parts) {
		if (p == '')
			continue;
		cur += '/' + p;
		if (!fs.stat(cur))
			fs.mkdir(cur, 0755);
	}
};

function readfile_trim(path) {
	let fp = rpath(path);
	if (!fs.access(fp, 'r'))
		return null;
	let s = fs.readfile(fp);
	return (s != null) ? trim(s) : null;
};

function write_verified(path, body) {
	let fp = rpath(path);
	ensure_parent_dir(fp);
	let n;
	try {
		n = fs.writefile(fp, body);
	}
	catch (e) {
		return false;
	}
	if (n == null || n != length(body))
		return false;

	if (!fs.access(fp, 'r'))
		return true;

	let got = fs.readfile(fp);
	return got != null && trim(got) == trim(body);
};

function write_writeonly(path, body) {
	let fp = rpath(path);
	ensure_parent_dir(fp);
	let n;
	try {
		n = fs.writefile(fp, body);
	}
	catch (e) {
		return false;
	}
	return n != null && n == length(body);
};

function read_self_pid() {
	let link = fs.readlink('/proc/self');
	if (link && match(link, /^[0-9]+$/))
		return link;
	let stat = fs.readfile('/proc/self/stat');
	if (stat) {
		let sp = index(stat, ' ');
		if (sp > 0) {
			let pid = trim(substr(stat, 0, sp));
			if (match(pid, /^[0-9]+$/))
				return pid;
		}
	}
	return null;
};

function write_atomic_verified(path, body) {
	let fp = rpath(path);
	ensure_parent_dir(fp);

	if (fs.access(fp) && !fs.access(fp, 'w'))
		return false;

	let self_pid = read_self_pid();
	let tmp_fp = self_pid ? `${fp}.${self_pid}.tmp` : `${fp}.tmp`;
	let n;
	try {
		n = fs.writefile(tmp_fp, body);
	}
	catch (e) {
		return false;
	}

	if (n == null || n != length(body)) {
		if (fs.access(tmp_fp))
			fs.unlink(tmp_fp);
		return false;
	}

	let got_tmp = fs.readfile(tmp_fp);
	if (got_tmp == null || trim(got_tmp) != trim(body)) {
		if (fs.access(tmp_fp))
			fs.unlink(tmp_fp);
		return false;
	}

	if (!fs.rename(tmp_fp, fp)) {
		if (fs.access(tmp_fp))
			fs.unlink(tmp_fp);
		return false;
	}

	let got = fs.readfile(fp);
	return got != null && trim(got) == trim(body);
};

function path_absent_verified(fp) {
	return fs.lstat(fp) == null && fs.error() == 'No such file or directory';
};

function unlink_safe(path) {
	let fp = rpath(path);
	if (fs.access(fp))
		fs.unlink(fp);
};

function unlink_verified(path) {
	let fp = rpath(path);
	if (path_absent_verified(fp))
		return true;
	fs.unlink(fp);
	return path_absent_verified(fp);
};

function restore_file_or_unlink(path, old_body) {
	let fp = rpath(path);
	if (old_body != null) {
		let st = fs.lstat(fp);
		if (st && st.type == 'file' && fs.readfile(fp) == old_body)
			return true;
		return write_atomic_verified(path, old_body);
	}
	return unlink_verified(path);
};

function clamp_int(val, lo, hi, fallback) {
	if (val == null || !match(`${val}`, /^-?\d+$/))
		return fallback;
	let n = int(val);
	if (n < lo)
		return lo;
	if (n > hi)
		return hi;
	return n;
};

function pwm_to_percent(pwm) {
	return int((pwm / 255.0) * 100.0 + 0.5);
};

function normalize_config(raw_cfg) {
	let cfg = {};
	for (let k, v in DEFAULT_CONFIG)
		cfg[k] = v;

	if (type(raw_cfg) == 'object') {
		if (raw_cfg.mode in MODE_TABLE)
			cfg.mode = raw_cfg.mode;
		if (raw_cfg.temp_source in VALID_SOURCES)
			cfg.temp_source = raw_cfg.temp_source;
		if (raw_cfg.driver in VALID_DRIVERS)
			cfg.driver = raw_cfg.driver;
		if (`${raw_cfg.inverted}` in VALID_INVERTED)
			cfg.inverted = `${raw_cfg.inverted}`;
		if (type(raw_cfg.hwmon_path) == 'string') {
			let hp = trim(raw_cfg.hwmon_path);
			if (hp == '' || (index(hp, chr(0)) < 0 && match(hp, /^\/[A-Za-z0-9_\/\.\-]+$/)))
				cfg.hwmon_path = hp;
		}
		if (raw_cfg.pwm_chip != null && match(`${raw_cfg.pwm_chip}`, /^\d+$/))
			cfg.pwm_chip = `${raw_cfg.pwm_chip}`;
		if (raw_cfg.pwm_channel != null && match(`${raw_cfg.pwm_channel}`, /^\d+$/))
			cfg.pwm_channel = `${raw_cfg.pwm_channel}`;
		cfg.pwm_period = clamp_int(raw_cfg.pwm_period, 1000, 10000000, cfg.pwm_period);
		cfg.stepless_pwm = clamp_int(raw_cfg.stepless_pwm, 0, 255, cfg.stepless_pwm);
		cfg.start_temp = clamp_int(raw_cfg.start_temp, 20, 95, cfg.start_temp);
		cfg.full_temp = clamp_int(raw_cfg.full_temp, 30, 115, cfg.full_temp);
		if (cfg.full_temp <= cfg.start_temp)
			cfg.full_temp = (cfg.start_temp + 10 <= 115) ? (cfg.start_temp + 10) : 115;
		cfg.min_pwm = clamp_int(raw_cfg.min_pwm, 0, 255, cfg.min_pwm);
		cfg.max_pwm = clamp_int(raw_cfg.max_pwm, 1, 255, cfg.max_pwm);
		if (cfg.max_pwm < cfg.min_pwm)
			cfg.max_pwm = cfg.min_pwm;
		cfg.hysteresis = clamp_int(raw_cfg.hysteresis, 0, 15, cfg.hysteresis);
		cfg.slew_rate = clamp_int(raw_cfg.slew_rate, 1, 255, cfg.slew_rate);
		cfg.wps_turbo = (`${raw_cfg.wps_turbo}` == '1') ? 1 : 0;
		cfg.board_init = (`${raw_cfg.board_init}` == '1') ? 1 : 0;
		cfg.migrated = (`${raw_cfg.migrated}` == '1') ? 1 : 0;
	}
	return cfg;
};

const UCI_CFG_RE = /^config[ \t]+('[^']*'|"([^"\\]|\\.)*"|[^'"# \t]+)([ \t]+('[^']*'|"([^"\\]|\\.)*"|[^'"# \t]+))?[ \t]*(#.*)?$/;
const UCI_OPT_RE = /^option[ \t]+([A-Za-z0-9_]+)[ \t]+('[^']*'|"([^"\\]|\\.)*"|[^'"# \t][^# \t]*)[ \t]*(#.*)?$/;

function unquote_uci_val(s) {
	if (s == null)
		return null;
	if (length(s) >= 2 && substr(s, 0, 1) == "'" && substr(s, -1) == "'")
		return substr(s, 1, length(s) - 2);
	if (length(s) >= 2 && substr(s, 0, 1) == '"' && substr(s, -1) == '"')
		return replace(substr(s, 1, length(s) - 2), /\\(.)/g, '$1');
	return s;
};

function load_config() {
	let fp = rpath(CONFIG_PATH);
	let exists = fs.access(fp, 'r');
	let raw_text = exists ? fs.readfile(fp) : null;
	let parsed = {};
	let in_main = false;

	if (raw_text != null) {
		for (let line in split(raw_text, /\r?\n/)) {
			let t = trim(line);
			if (t == '' || substr(t, 0, 1) == '#')
				continue;
			let cm = match(t, UCI_CFG_RE);
			if (cm) {
				let sec_name = (cm[4] != null) ? unquote_uci_val(cm[4]) : null;
				in_main = (!sec_name || sec_name == 'main' || sec_name == 'fancontrol' || sec_name == 'cooling_control');
				continue;
			}
			if (!in_main)
				continue;
			let om = match(t, UCI_OPT_RE);
			if (om)
				parsed[om[1]] = unquote_uci_val(om[2]);
		}
	}

	return {
		exists: exists,
		raw: raw_text,
		cfg: normalize_config(parsed)
	};
};

function format_config(cfg_in) {
	let cfg = normalize_config(cfg_in);
	let order = [
		'mode', 'stepless_pwm', 'temp_source',
		'driver', 'inverted', 'hwmon_path',
		'pwm_chip', 'pwm_channel', 'pwm_period',
		'start_temp', 'full_temp', 'min_pwm', 'max_pwm',
		'hysteresis', 'slew_rate', 'wps_turbo',
		'board_init', 'migrated'
	];
	let out = "config fancontrol 'main'\n";
	for (let k in order) {
		let v = replace(`${cfg[k]}`, /'/g, '');
		out += `\toption ${k} '${v}'\n`;
	}
	return out;
};

function proc_start_ticks(pid) {
	let pid_str = (pid != null) ? trim(`${pid}`) : '';
	if (!match(pid_str, /^[0-9]+$/))
		return null;

	let stat = null;
	let p_stat = rpath('/proc/' + pid_str + '/stat');
	if (fs.access(p_stat, 'r'))
		stat = fs.readfile(p_stat);
	else if (fs.access('/proc/' + pid_str + '/stat', 'r'))
		stat = fs.readfile('/proc/' + pid_str + '/stat');

	if (stat == null)
		return null;

	let rp = rindex(stat, ')');
	if (rp < 0)
		return null;

	let rest = trim(substr(stat, rp + 1));
	if (rest == '')
		return null;

	let parts = split(rest, /\s+/);
	if (length(parts) <= 19)
		return null;

	let ticks = parts[19];
	if (!ticks || !match(`${ticks}`, /^[0-9]+$/))
		return null;
	return `${ticks}`;
};

function is_confirmed_worker_pid(pid_str) {
	if (!pid_str || !match(`${pid_str}`, /^\d+$/))
		return false;

	if (system(['kill', '-0', `${pid_str}`]) != 0)
		return false;

	let stat = null;
	let p_stat = rpath('/proc/' + pid_str + '/stat');
	if (fs.access(p_stat, 'r'))
		stat = fs.readfile(p_stat);
	else if (fs.access('/proc/' + pid_str + '/stat', 'r'))
		stat = fs.readfile('/proc/' + pid_str + '/stat');

	if (stat != null && index(stat, ') Z') >= 0)
		return false;

	let cmdline = null;
	let p_cmd = rpath('/proc/' + pid_str + '/cmdline');
	if (fs.access(p_cmd, 'r'))
		cmdline = fs.readfile(p_cmd);
	else if (fs.access('/proc/' + pid_str + '/cmdline', 'r'))
		cmdline = fs.readfile('/proc/' + pid_str + '/cmdline');

	if (cmdline != null && index(cmdline, 'worker.uc') >= 0)
		return true;

	let comm = null;
	let p_comm = rpath('/proc/' + pid_str + '/comm');
	if (fs.access(p_comm, 'r'))
		comm = fs.readfile(p_comm);
	else if (fs.access('/proc/' + pid_str + '/comm', 'r'))
		comm = fs.readfile('/proc/' + pid_str + '/comm');

	if (comm != null && index(comm, 'worker.uc') >= 0)
		return true;

	return false;
};

function detect_dt_inverted(hw_dir) {
	let candidates = [];
	if (hw_dir)
		push(candidates, hw_dir + '/device/of_node/cooling-levels');
	push(candidates, rpath('/proc/device-tree/pwm-fan/cooling-levels'));
	push(candidates, rpath('/proc/device-tree/fan/cooling-levels'));

	for (let p in candidates) {
		if (!fs.access(p, 'r'))
			continue;
		let raw = fs.readfile(p);
		if (raw == null)
			continue;
		let n = length(raw);
		if (n < 8 || (n % 4) != 0)
			continue;
		let first_val = (ord(raw, 0) * 16777216) + (ord(raw, 1) * 65536) + (ord(raw, 2) * 256) + ord(raw, 3);
		let o = n - 4;
		let last_val = (ord(raw, o) * 16777216) + (ord(raw, o + 1) * 65536) + (ord(raw, o + 2) * 256) + ord(raw, o + 3);
		return first_val > last_val;
	}
	return false;
};

function resolve_inverted(cfg, hw_dir) {
	if (`${cfg.inverted}` == '1')
		return true;
	if (`${cfg.inverted}` == '0')
		return false;
	return detect_dt_inverted(hw_dir);
};

function discover_fan(cfg_in) {
	let cfg = normalize_config(cfg_in);

	if (cfg.hwmon_path && cfg.hwmon_path != '') {
		let p = rpath(cfg.hwmon_path);
		if (!fs.access(p, 'r') || !fs.access(p, 'w'))
			return { ok: false, error: 'Configured hwmon_path is unavailable or not writable' };
		let sl = rindex(p, '/');
		let dir = (sl > 0) ? substr(p, 0, sl) : null;
		let rpm_p = (dir && fs.access(dir + '/fan1_input', 'r')) ? (dir + '/fan1_input') : null;
		return {
			ok: true,
			kind: 'hwmon_pwm',
			driver_label: 'hwmon-pwmfan (custom)',
			path: p,
			enable_path: null,
			rpm_path: rpm_p,
			max_val: 255,
			inverted: resolve_inverted(cfg, dir),
			writable_only: false
		};
	}

	if (cfg.driver == 'auto' || cfg.driver == 'hwmon_pwm') {
		let names = fs.glob(rpath('/sys/class/hwmon/hwmon*/name')) || [];
		let found_dirs = [];
		for (let np in names) {
			if (!fs.access(np, 'r'))
				continue;
			let nm = trim(fs.readfile(np) || '');
			if (nm != 'pwmfan')
				continue;
			let sl = rindex(np, '/');
			if (sl > 0)
				push(found_dirs, substr(np, 0, sl));
		}

		if (length(found_dirs) > 1)
			return { ok: false, error: 'Ambiguous multiple pwmfan hwmon devices' };

		if (length(found_dirs) == 1) {
			let dir = found_dirs[0];
			let node = dir + '/pwm1';
			if (!fs.access(node, 'r') || !fs.access(node, 'w'))
				return { ok: false, error: 'pwmfan pwm1 sysfs node is not read-writable' };
			let rpm_p = fs.access(dir + '/fan1_input', 'r') ? (dir + '/fan1_input') : null;
			return {
				ok: true,
				kind: 'hwmon_pwm',
				driver_label: 'hwmon-pwmfan',
				path: node,
				enable_path: null,
				rpm_path: rpm_p,
				max_val: 255,
				inverted: resolve_inverted(cfg, dir),
				writable_only: false
			};
		}

		if (cfg.driver == 'hwmon_pwm')
			return { ok: false, error: 'No pwmfan hwmon device found' };
	}

	if (cfg.driver == 'auto' || cfg.driver == 'hwmon_gpio') {
		let cdevs = fs.glob(rpath('/sys/class/thermal/cooling_device*/type')) || [];
		let found_cdev = null;
		for (let tp in cdevs) {
			if (!fs.access(tp, 'r'))
				continue;
			let tname = trim(fs.readfile(tp) || '');
			if (tname != 'gpio-fan')
				continue;
			let sl = rindex(tp, '/');
			let cdir = (sl > 0) ? substr(tp, 0, sl) : null;
			if (!cdir)
				continue;
			let cur_p = cdir + '/cur_state';
			let max_p = cdir + '/max_state';
			if (!fs.access(cur_p, 'r') || !fs.access(cur_p, 'w') || !fs.access(max_p, 'r'))
				continue;
			let ms = clamp_int(trim(fs.readfile(max_p) || ''), 1, 255, 0);
			if (ms <= 0)
				continue;
			found_cdev = { dir: cdir, cur_p: cur_p, max_state: ms };
			break;
		}
		if (found_cdev) {
			return {
				ok: true,
				kind: 'hwmon_gpio',
				driver_label: 'gpio-fan (cooling_device)',
				path: found_cdev.cur_p,
				enable_path: null,
				rpm_path: null,
				max_val: found_cdev.max_state,
				inverted: (`${cfg.inverted}` == '1'),
				writable_only: false
			};
		}
		if (cfg.driver == 'hwmon_gpio')
			return { ok: false, error: 'No gpio-fan cooling_device found' };
	}

	if (cfg.driver == 'auto' || cfg.driver == 'gpio_duty') {
		let dp = rpath('/sys/kernel/duty_cycle');
		if (fs.access(dp, 'w')) {
			return {
				ok: true,
				kind: 'gpio_duty',
				driver_label: 'Airpi-gpio-fan',
				path: dp,
				enable_path: null,
				rpm_path: null,
				max_val: 255,
				inverted: (`${cfg.inverted}` == '1'),
				writable_only: !fs.access(dp, 'r')
			};
		}
		if (cfg.driver == 'gpio_duty')
			return { ok: false, error: '/sys/kernel/duty_cycle not available' };
	}

	if (cfg.driver == 'sysfs_pwm') {
		let base = rpath(`/sys/class/pwm/pwmchip${cfg.pwm_chip}/pwm${cfg.pwm_channel}`);
		let dc = base + '/duty_cycle';
		if (fs.access(dc, 'w')) {
			let per_p = base + '/period';
			let per = cfg.pwm_period;
			if (fs.access(per_p, 'r')) {
				let cur_p = trim(fs.readfile(per_p) || '');
				if (match(cur_p, /^\d+$/) && int(cur_p) >= 1000)
					per = int(cur_p);
			}
			return {
				ok: true,
				kind: 'sysfs_pwm',
				driver_label: `sysfs-pwm (pwm${cfg.pwm_channel})`,
				path: dc,
				enable_path: fs.access(base + '/enable', 'w') ? (base + '/enable') : null,
				rpm_path: null,
				max_val: per,
				inverted: (`${cfg.inverted}` == '1'),
				writable_only: !fs.access(dc, 'r')
			};
		}
		return { ok: false, error: `Sysfs PWM path unavailable: ${dc}` };
	}

	return { ok: false, error: 'No supported fan hardware found' };
};

function logical_to_raw(logical_pwm, fan) {
	let l = clamp_int(logical_pwm, 0, 255, 0);
	let eff = fan.inverted ? (255 - l) : l;
	if (fan.kind == 'hwmon_gpio')
		return int((eff * fan.max_val) / 255.0 + 0.5);
	if (fan.kind == 'sysfs_pwm')
		return int((eff * fan.max_val) / 255.0 + 0.5);
	return eff;
};

function raw_to_logical(raw_val, fan) {
	let r = clamp_int(raw_val, 0, fan.max_val || 255, 0);
	let eff;
	if (fan.kind == 'hwmon_gpio' || fan.kind == 'sysfs_pwm')
		eff = int((r * 255.0) / (fan.max_val || 1) + 0.5);
	else
		eff = r;
	eff = clamp_int(eff, 0, 255, 0);
	return fan.inverted ? (255 - eff) : eff;
};

function write_fan_logical(fan, logical_pwm) {
	let raw = logical_to_raw(logical_pwm, fan);
	let body = `${raw}\n`;
	if (fan.writable_only)
		return write_writeonly(fan.path, body);
	return write_verified(fan.path, body);
};

function read_fan_logical(fan, fallback) {
	if (!fan || !fan.path || !fs.access(fan.path, 'r'))
		return fallback;
	let raw = trim(fs.readfile(fan.path) || '');
	if (!match(raw, /^-?\d+$/))
		return fallback;
	return raw_to_logical(int(raw), fan);
};

function read_fan_raw(fan) {
	if (!fan || !fan.path || !fs.access(fan.path, 'r'))
		return null;
	let raw = trim(fs.readfile(fan.path) || '');
	if (!match(raw, /^-?\d+$/))
		return null;
	return int(raw);
};

function write_fan_raw_exact(fan, raw_int) {
	if (!fan || !fan.path)
		return false;
	let body = `${int(raw_int)}\n`;
	if (fan.writable_only)
		return write_writeonly(fan.path, body);
	return write_verified(fan.path, body);
};

function read_fan_rpm(fan) {
	if (!fan || !fan.rpm_path || !fs.access(fan.rpm_path, 'r'))
		return null;
	let raw = trim(fs.readfile(fan.rpm_path) || '');
	if (!match(raw, /^\d+$/))
		return null;
	return int(raw);
};

function find_fan_thermal_trips(fan) {
	if (!fan || (fan.kind != 'hwmon_pwm' && fan.kind != 'hwmon_gpio'))
		return [];

	let cdevs = sort(fs.glob(rpath('/sys/class/thermal/thermal_zone*/cdev*/type')) || []);
	let trips = [];
	let seen = {};

	for (let tp in cdevs) {
		if (!fs.access(tp, 'r'))
			continue;
		let tname = trim(fs.readfile(tp) || '');
		if (tname != 'pwm-fan' && tname != 'gpio-fan')
			continue;
		let m = match(tp, /\/(thermal_zone[^\/]+)\/(cdev[^\/]+)\/type$/);
		if (!m)
			continue;
		let zone_name = m[1];
		let cdev_name = m[2];
		let trip_id = readfile_trim(`/sys/class/thermal/${zone_name}/${cdev_name}_trip_point`);
		if (trip_id == null || !match(trip_id, /^\d+$/))
			continue;
		let trip_path = `/sys/class/thermal/${zone_name}/trip_point_${trip_id}_temp`;
		if (fs.access(rpath(trip_path)) && !seen[trip_path]) {
			seen[trip_path] = true;
			push(trips, trip_path);
		}
	}

	return trips;
};

function read_saved_trips() {
	let fp = rpath(TRIPS_PATH);
	if (!fs.access(fp, 'r'))
		return {};
	let raw = fs.readfile(fp);
	if (!raw || trim(raw) == '')
		return {};
	try {
		let obj = json(raw);
		return (type(obj) == 'object') ? obj : {};
	}
	catch (e) {
		return {};
	}
};

function check_thermal_rw(fan) {
	let temp_p = rpath('/sys/class/thermal/thermal_zone0/temp');
	if (!fs.access(temp_p, 'r'))
		return false;
	for (let tp in find_fan_thermal_trips(fan)) {
		let rp = rpath(tp);
		if (!fs.access(rp, 'r') || !fs.access(rp, 'w'))
			return false;
	}
	return true;
};

function disable_fan_thermal_trips(fan) {
	let mode_p = '/sys/class/thermal/thermal_zone0/mode';
	if (fs.access(rpath(mode_p), 'w') && readfile_trim(mode_p) != 'enabled') {
		if (!write_verified(mode_p, 'enabled\n'))
			return false;
	}

	let trips = find_fan_thermal_trips(fan);
	if (length(trips) == 0)
		return true;

	let saved = read_saved_trips();
	let dirty = false;
	for (let tp in trips) {
		let cur = readfile_trim(tp);
		if (cur != null && cur != '-274000' && saved[tp] != cur) {
			saved[tp] = cur;
			dirty = true;
		}
	}
	if (dirty || !fs.access(rpath(TRIPS_PATH), 'r')) {
		if (!write_atomic_verified(TRIPS_PATH, sprintf('%J\n', saved)))
			return false;
	}

	for (let tp in trips) {
		if (readfile_trim(tp) != '-274000') {
			if (!write_verified(tp, '-274000\n'))
				return false;
		}
	}
	return true;
};

function restore_fan_thermal_trips(fan) {
	let ok = true;
	let mode_p = '/sys/class/thermal/thermal_zone0/mode';
	if (fs.access(rpath(mode_p), 'w') && readfile_trim(mode_p) != 'enabled') {
		if (!write_verified(mode_p, 'enabled\n'))
			ok = false;
	}

	let saved = read_saved_trips();
	for (let tp, orig in saved) {
		let orig_s = (orig != null) ? trim(`${orig}`) : '';
		if (!match(orig_s, /^-?\d+$/) || int(orig_s) <= -274000)
			continue;
		if (!fs.access(rpath(tp)))
			continue;
		if (!fs.access(rpath(tp), 'w') || !write_verified(tp, `${orig_s}\n`))
			ok = false;
	}

	if (ok)
		unlink_safe(TRIPS_PATH);
	return ok;
};

function fan_thermal_trips_disabled(fan) {
	if (readfile_trim('/sys/class/thermal/thermal_zone0/mode') == 'disabled')
		return false;
	for (let tp in find_fan_thermal_trips(fan)) {
		if (readfile_trim(tp) != '-274000')
			return false;
	}
	return true;
};

function read_cpu_temp_mC() {
	let raw = readfile_trim('/sys/class/thermal/thermal_zone0/temp');
	if (raw == null || !match(raw, /^-?\d+(\.\d+)?$/))
		return null;
	let n = int(+raw);
	if (n <= 0)
		return null;
	let mC = (n < 200) ? (n * 1000) : n;
	if (mC <= 0 || mC > 150000)
		return null;
	return mC;
};

function parse_qtemp_max(output) {
	let best = null;
	for (let line in split(output || '', /\r?\n/)) {
		let colon = index(line, '+QTEMP:');
		if (colon < 0)
			continue;
		let body = substr(line, colon + 7);
		for (let tok in split(body, ',')) {
			let s = trim(tok);
			s = replace(s, /^["']+|["']+$/g, '');
			s = trim(s);
			if (s == '' || !match(s, /^[+-]?[0-9]+(\.[0-9]+)?$/))
				continue;
			let v = +s;
			if (v > 0 && v <= 130 && (best == null || v > best))
				best = v;
		}
	}
	return (best != null) ? int(best * 1000.0 + 0.5) : null;
};

function mono_sec() {
	let mono = clock(true);
	if (mono && length(mono) >= 1)
		return int(mono[0]);
	return time();
};

function read_json_file(path) {
	let fp = rpath(path);
	if (!fs.access(fp, 'r'))
		return null;
	let raw = fs.readfile(fp);
	if (!raw || trim(raw) == '')
		return null;
	try {
		let obj = json(raw);
		return (type(obj) == 'object') ? obj : null;
	}
	catch (e) {
		return null;
	}
};

function write_state_cache(obj) {
	if (type(obj) != 'object')
		return false;
	return write_atomic_verified(STATE_PATH, sprintf('%J\n', obj));
};

function read_state_cache(max_age_s) {
	let obj = read_json_file(STATE_PATH);
	if (!obj || obj.ts == null || !match(`${obj.ts}`, /^\d+$/))
		return null;
	let now = mono_sec();
	let ts = int(obj.ts);
	if (now < ts || (now - ts) > max_age_s)
		return null;
	return obj;
};

function write_modem_temp_cache(modem_mC) {
	if (modem_mC == null) {
		return write_atomic_verified(MODEM_CACHE_PATH, sprintf('%J\n', {
			modem_mC: null,
			ts: mono_sec()
		}));
	}
	if (modem_mC <= 0 || modem_mC > 130000)
		return false;
	return write_atomic_verified(MODEM_CACHE_PATH, sprintf('%J\n', {
		modem_mC: int(modem_mC),
		ts: mono_sec()
	}));
};

function read_modem_temp_cache(max_age_s) {
	let obj = read_json_file(MODEM_CACHE_PATH);
	if (!obj || obj.ts == null)
		return null;
	if (!match(`${obj.ts}`, /^\d+$/))
		return null;
	let now = mono_sec();
	let ts = int(obj.ts);
	if (now < ts || (now - ts) > max_age_s)
		return null;
	if (obj.modem_mC == null)
		return { modem_mC: null, ts: ts };
	if (!match(`${obj.modem_mC}`, /^\d+$/))
		return null;
	let mC = int(obj.modem_mC);
	if (mC <= 0 || mC > 130000)
		return null;
	return { modem_mC: mC, ts: ts };
};

function parse_chiptemp_val(output) {
	let best_mC = null;
	for (let line in split(output || '', /\r?\n/)) {
		if (index(line, 'CHIPTEMP') < 0)
			continue;
		let pm = match(line, /CHIPTEMP[^:]*:\s*(.+)$/);
		if (!pm)
			continue;
		let raw_tokens = split(pm[1], ',');
		let numeric_tokens = 0;
		let vals = [];
		for (let tok in raw_tokens) {
			let s = trim(tok);
			if (s == '' || !match(s, /^[+-]?\d+(\.\d+)?$/))
				continue;
			numeric_tokens++;
			let v = +s;
			if (v <= -400 || v == 32767 || v == 65534 || v == 65535 || v > 130000 || (v >= 1500 && v < 10000))
				continue;
			if (v >= 10000 && v <= 130000) {
				let mc = int(v + 0.5);
				if (best_mC == null || mc > best_mC)
					best_mC = mc;
			}
			else if (v > 0 && v < 1500) {
				push(vals, v);
			}
		}
		if (length(vals) == 0)
			continue;

		let deci_count = 0;
		let has_over_130 = false;
		for (let v in vals) {
			if (v > 130 && v <= 1300)
				has_over_130 = true;
			if (v >= 150 && v <= 1300)
				deci_count++;
		}
		let is_deci = has_over_130 || (deci_count >= 6) || (numeric_tokens >= 8);

		for (let v in vals) {
			let mC = null;
			if (is_deci) {
				if (v > 0 && v <= 1300)
					mC = int(v * 100.0 + 0.5);
			}
			else if (v >= 1 && v <= 130) {
				mC = int(v * 1000.0 + 0.5);
			}
			if (mC != null && mC > 0 && mC <= 130000 && (best_mC == null || mC > best_mC))
				best_mC = mC;
		}
	}
	return best_mC;
};

function parse_qmodem_sections() {
	let sections = [];
	let qcfg = rpath('/etc/config/qmodem');
	if (!fs.access(qcfg, 'r'))
		return sections;
	let txt = fs.readfile(qcfg) || '';
	let cur = null;
	let flush = function() {
		if (!cur)
			return;
		if (cur.disabled != true) {
			let port = (cur.override_at_port && cur.override_at_port != '') ? cur.override_at_port : cur.at_port;
			if (port && port != '' && match(port, /^\/[A-Za-z0-9_\/\.\-]+$/)) {
				push(sections, {
					port: port,
					manufacturer: lc(cur.manufacturer || '')
				});
			}
		}
		cur = null;
	};
	for (let line in split(txt, /\r?\n/)) {
		let t = trim(line);
		if (t == '' || substr(t, 0, 1) == '#')
			continue;
		let cm = match(t, UCI_CFG_RE);
		if (cm) {
			flush();
			if (unquote_uci_val(cm[1]) == 'modem-device')
				cur = { at_port: '', override_at_port: '', manufacturer: '', disabled: false };
			continue;
		}
		if (!cur)
			continue;
		let om = match(t, UCI_OPT_RE);
		if (!om)
			continue;
		let k = om[1];
		let v = unquote_uci_val(om[2]);
		if (k == 'at_port')
			cur.at_port = v;
		else if (k == 'override_at_port')
			cur.override_at_port = v;
		else if (k == 'manufacturer')
			cur.manufacturer = v;
		else if ((k == 'enabled' && v == '0') || (k == 'disable' && v == '1') || (k == 'state' && lc(v) == 'disabled'))
			cur.disabled = true;
	}
	flush();
	return sections;
};

function query_at_daemon_list() {
	if (ROOT != '' || !libubus)
		return { reachable: false, ports: [] };
	let b = libubus.connect(null, 2);
	if (!b)
		return { reachable: false, ports: [] };
	let reply = null;
	let err = null;
	try {
		reply = b.call('at-daemon', 'list', {});
		err = libubus.error();
	}
	catch (e) {
		err = `${e}`;
	}
	try { b.disconnect(); } catch (e) {}
	if (err != null || type(reply) != 'object')
		return { reachable: false, ports: [] };
	return {
		reachable: true,
		ports: (type(reply.ports) == 'array') ? reply.ports : []
	};
};

function collect_at_candidates(daemon_state) {
	let candidates = [];
	let seen = {};
	let add = function(p, prefer_huawei) {
		if (!p || p == '' || !match(p, /^\/[A-Za-z0-9_\/\.\-]+$/))
			return;
		let fp = rpath(p);
		if (!fs.access(fp))
			return;
		if (seen[fp] != null) {
			if (prefer_huawei)
				candidates[seen[fp]].prefer_huawei = true;
			return;
		}
		seen[fp] = length(candidates);
		push(candidates, { port: fp, prefer_huawei: !!prefer_huawei });
	};

	for (let s in parse_qmodem_sections())
		add(s.port, s.manufacturer == 'huawei');

	if (daemon_state && daemon_state.reachable) {
		for (let entry in daemon_state.ports) {
			if (type(entry) != 'object')
				continue;
			let p = entry.port;
			let is_open = (entry.is_open == 1 || entry.is_open === true);
			let lseq = (entry.line_sequence != null) ? +entry.line_sequence : 0;
			if (is_open && lseq > 0)
				add(p, false);
		}
		return candidates;
	}

	return candidates;
};

function detect_at_ports() {
	let out = [];
	for (let c in collect_at_candidates(query_at_daemon_list()))
		push(out, c.port);
	return out;
};

function query_at_daemon_ex(port, cmd) {
	if (ROOT != '' || !libubus)
		return { ok: false, busy: false, timeout: false, response: null };
	let b = libubus.connect(null, 3);
	if (!b)
		return { ok: false, busy: false, timeout: false, response: null };
	let reply = null;
	let err = null;
	try {
		reply = b.call('at-daemon', 'sendat', { at_port: port, at_cmd: cmd, timeout: 2 });
		err = libubus.error();
	}
	catch (e) {
		err = `${e}`;
	}
	try { b.disconnect(); } catch (e) {}
	if (err != null || type(reply) != 'object')
		return { ok: false, busy: false, timeout: false, response: null };
	let status = (reply.status != null) ? lc(`${reply.status}`) : '';
	if (status == 'settings_pending' || status == 'busy')
		return { ok: false, busy: true, timeout: false, response: null };
	if (status == 'timeout')
		return { ok: false, busy: false, timeout: true, response: null };
	if (status != '' && status != 'success')
		return { ok: false, busy: false, timeout: false, response: null };
	if (reply.error != null) {
		let es = lc(`${reply.error}`);
		if (index(es, 'settings_pending') >= 0 || index(es, 'busy') >= 0 || index(es, 'lease') >= 0)
			return { ok: false, busy: true, timeout: false, response: null };
		if (index(es, 'timeout') >= 0)
			return { ok: false, busy: false, timeout: true, response: null };
	}
	return { ok: true, busy: false, timeout: false, response: reply.response || reply.result || null };
};

function query_at_daemon(port, cmd) {
	return query_at_daemon_ex(port, cmd).response;
};

function run_cmd_capture_argv(argv) {
	if (type(argv) != 'array' || length(argv) == 0)
		return '';
	let quoted = [];
	for (let a in argv)
		push(quoted, "'" + replace(`${a}`, "'", "'\\''") + "'");
	let pipe = fs.popen(join(' ', quoted) + ' 2>/dev/null', 'r');
	if (!pipe)
		return '';
	let out = pipe.read('all') || '';
	pipe.close();
	return out;
};

function read_modem_temp_mC() {
	let mock_file = getenv('FANCTRL_MODEM_TEMP_FILE');
	if (mock_file && mock_file != '' && fs.access(mock_file, 'r')) {
		let raw = trim(fs.readfile(mock_file) || '');
		if (match(raw, /^-?\d+(\.\d+)?$/)) {
			let n = int(+raw);
			if (n > 0) {
				let mC = (n < 200) ? (n * 1000) : n;
				if (mC > 0 && mC <= 150000)
					return mC;
			}
		}
		return null;
	}

	let daemon_state = query_at_daemon_list();
	let candidates = collect_at_candidates(daemon_state);
	if (daemon_state.reachable) {
		for (let c in candidates) {
			if (c.prefer_huawei) {
				let r1 = query_at_daemon_ex(c.port, 'AT^CHIPTEMP?');
				if (!r1.ok)
					continue;
				let dc = parse_chiptemp_val(r1.response);
				if (dc != null)
					return dc;
				let r2 = query_at_daemon_ex(c.port, 'AT+QTEMP');
				if (!r2.ok)
					continue;
				let dq = parse_qtemp_max(r2.response);
				if (dq != null)
					return dq;
			}
			else {
				let r1 = query_at_daemon_ex(c.port, 'AT+QTEMP');
				if (!r1.ok)
					continue;
				let dq = parse_qtemp_max(r1.response);
				if (dq != null)
					return dq;
				let r2 = query_at_daemon_ex(c.port, 'AT^CHIPTEMP?');
				if (!r2.ok)
					continue;
				let dc = parse_chiptemp_val(r2.response);
				if (dc != null)
					return dc;
			}
		}
		return null;
	}

	let sms_bin = fs.access(rpath('/usr/bin/sms_tool'), 'x')
		? rpath('/usr/bin/sms_tool')
		: ((ROOT == '' && fs.access('/usr/bin/sms_tool', 'x')) ? '/usr/bin/sms_tool' : null);
	if (sms_bin) {
		for (let c in candidates) {
			if (c.prefer_huawei) {
				let c_val = parse_chiptemp_val(run_cmd_capture_argv([sms_bin, '-d', c.port, 'at', 'AT^CHIPTEMP?']));
				if (c_val != null)
					return c_val;
				let q_val = parse_qtemp_max(run_cmd_capture_argv([sms_bin, '-d', c.port, 'at', 'AT+QTEMP']));
				if (q_val != null)
					return q_val;
			}
			else {
				let q_val = parse_qtemp_max(run_cmd_capture_argv([sms_bin, '-d', c.port, 'at', 'AT+QTEMP']));
				if (q_val != null)
					return q_val;
				let c_val = parse_chiptemp_val(run_cmd_capture_argv([sms_bin, '-d', c.port, 'at', 'AT^CHIPTEMP?']));
				if (c_val != null)
					return c_val;
			}
		}
	}

	let sendat_bin = (length(candidates) > 0)
		? (fs.access(rpath('/usr/bin/sendat'), 'x')
			? rpath('/usr/bin/sendat')
			: ((ROOT == '' && fs.access('/usr/bin/sendat', 'x')) ? '/usr/bin/sendat' : null))
		: null;
	if (sendat_bin) {
		for (let idx in ['1', '2']) {
			let q_val = parse_qtemp_max(run_cmd_capture_argv([sendat_bin, idx, 'AT+QTEMP']));
			if (q_val != null)
				return q_val;
		}
		let c_val = parse_chiptemp_val(run_cmd_capture_argv([sendat_bin, '1', 'AT^CHIPTEMP?']));
		if (c_val != null)
			return c_val;
	}

	return null;
};

function mC_to_C(mC) {
	if (mC == null)
		return null;
	return int((mC / 100.0) + 0.5) / 10.0;
};

function read_temps(cfg_in) {
	let cfg = normalize_config(cfg_in);
	let cpu_mC = read_cpu_temp_mC();
	let modem_mC = (cfg.temp_source == 'modem' || cfg.temp_source == 'max') ? read_modem_temp_mC() : null;

	let active_mC = null;
	let source_used = cfg.temp_source;

	if (cfg.temp_source == 'cpu') {
		active_mC = cpu_mC;
		source_used = 'cpu';
	}
	else if (cfg.temp_source == 'modem') {
		if (modem_mC != null) {
			active_mC = modem_mC;
			source_used = 'modem';
		}
		else {
			active_mC = cpu_mC;
			source_used = 'cpu';
		}
	}
	else {
		if (cpu_mC != null && modem_mC != null) {
			if (modem_mC >= cpu_mC) {
				active_mC = modem_mC;
				source_used = 'modem';
			}
			else {
				active_mC = cpu_mC;
				source_used = 'cpu';
			}
		}
		else if (cpu_mC != null) {
			active_mC = cpu_mC;
			source_used = 'cpu';
		}
		else {
			active_mC = modem_mC;
			source_used = 'modem';
		}
	}

	return {
		ok: active_mC != null && active_mC > 0 && active_mC <= 150000,
		active_mC: active_mC,
		active_temp: mC_to_C(active_mC),
		cpu_temp: mC_to_C(cpu_mC),
		modem_temp: mC_to_C(modem_mC),
		source_used: source_used
	};
};

function compute_smart_pwm(temp_mC, prev_pwm, cfg_in) {
	let cfg = normalize_config(cfg_in);
	let t = int(temp_mC);
	let prev = (prev_pwm != null) ? int(prev_pwm) : 0;
	let start_mC = cfg.start_temp * 1000;
	let full_mC = cfg.full_temp * 1000;
	let min_pwm = cfg.min_pwm;
	let max_pwm = cfg.max_pwm;

	if (t >= full_mC)
		return max_pwm;

	let raw;
	if (cfg.start_temp == 40 && cfg.full_temp == 75 && min_pwm == 64 && max_pwm == 255) {
		if (t >= 68000)
			raw = 200 + int(((t - 68000) * 55) / 7000);
		else if (t >= 55000)
			raw = 112 + int(((t - 55000) * 88) / 13000);
		else if (t >= 40000)
			raw = 64 + int(((t - 40000) * 48) / 15000);
		else
			raw = 64;
	}
	else if (t <= start_mC) {
		raw = min_pwm;
	}
	else {
		raw = min_pwm + int(((t - start_mC) * (max_pwm - min_pwm)) / (full_mC - start_mC));
	}

	if (raw < min_pwm)
		raw = min_pwm;
	if (raw > max_pwm)
		raw = max_pwm;

	if (prev > 0) {
		let db = (cfg.hysteresis <= 0) ? 0 : ((cfg.hysteresis == 2 && cfg.slew_rate == 12) ? 3 : max(1, int(cfg.hysteresis * 1.5)));
		let slew_up = cfg.slew_rate;
		let slew_dn = max(1, int(slew_up / 2));
		let diff = raw - prev;

		if (diff > 0) {
			if (db > 0 && diff <= db && raw < max_pwm)
				raw = prev;
			else if (diff > slew_up)
				raw = prev + slew_up;
		}
		else if (diff < 0) {
			if (db > 0 && diff >= -db && raw > min_pwm)
				raw = prev;
			else if (diff < -slew_dn)
				raw = prev - slew_dn;
		}
	}

	return clamp_int(raw, min_pwm, max_pwm, min_pwm);
};

return {
	ROOT: ROOT,
	CONFIG_PATH: CONFIG_PATH,
	PID_PATH: PID_PATH,
	OWNER_PATH: OWNER_PATH,
	READY_PATH: READY_PATH,
	STATE_PATH: STATE_PATH,
	MODEM_CACHE_PATH: MODEM_CACHE_PATH,
	TRIPS_PATH: TRIPS_PATH,
	ERROR_PATH: ERROR_PATH,
	WPS_ACTIVE_PATH: WPS_ACTIVE_PATH,
	LUCIMSG_PATH: LUCIMSG_PATH,
	MODE_TABLE: MODE_TABLE,
	VALID_SOURCES: VALID_SOURCES,
	VALID_DRIVERS: VALID_DRIVERS,
	VALID_INVERTED: VALID_INVERTED,
	DEFAULT_CONFIG: DEFAULT_CONFIG,
	rpath: rpath,
	ensure_parent_dir: ensure_parent_dir,
	readfile_trim: readfile_trim,
	write_verified: write_verified,
	write_writeonly: write_writeonly,
	write_atomic_verified: write_atomic_verified,
	path_absent_verified: path_absent_verified,
	unlink_safe: unlink_safe,
	unlink_verified: unlink_verified,
	restore_file_or_unlink: restore_file_or_unlink,
	clamp_int: clamp_int,
	pwm_to_percent: pwm_to_percent,
	normalize_config: normalize_config,
	load_config: load_config,
	format_config: format_config,
	proc_start_ticks: proc_start_ticks,
	read_self_pid: read_self_pid,
	is_confirmed_worker_pid: is_confirmed_worker_pid,
	discover_fan: discover_fan,
	logical_to_raw: logical_to_raw,
	raw_to_logical: raw_to_logical,
	write_fan_logical: write_fan_logical,
	read_fan_logical: read_fan_logical,
	read_fan_raw: read_fan_raw,
	write_fan_raw_exact: write_fan_raw_exact,
	read_fan_rpm: read_fan_rpm,
	find_fan_thermal_trips: find_fan_thermal_trips,
	check_thermal_rw: check_thermal_rw,
	disable_fan_thermal_trips: disable_fan_thermal_trips,
	restore_fan_thermal_trips: restore_fan_thermal_trips,
	fan_thermal_trips_disabled: fan_thermal_trips_disabled,
	read_cpu_temp_mC: read_cpu_temp_mC,
	read_modem_temp_mC: read_modem_temp_mC,
	mC_to_C: mC_to_C,
	mono_sec: mono_sec,
	read_json_file: read_json_file,
	write_state_cache: write_state_cache,
	read_state_cache: read_state_cache,
	write_modem_temp_cache: write_modem_temp_cache,
	read_modem_temp_cache: read_modem_temp_cache,
	read_temps: read_temps,
	compute_smart_pwm: compute_smart_pwm
};
