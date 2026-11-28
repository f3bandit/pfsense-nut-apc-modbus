<?php
/*
 * apcupsd-help.php: plain-English help for pfSense's Services > UPS page
 * (the apcupsd package's /usr/local/pkg/apcupsd.xml).
 *
 *   php -f apcupsd-help.php apply     add the help (stock page kept as apcupsd.xml.orig)
 *   php -f apcupsd-help.php restore   put the stock page back
 *
 * A third argument works on another copy of apcupsd.xml (for testing).
 *
 * Only help text changes: no field, setting or default is added, removed or
 * renamed, so saved settings are untouched.
 *
 * Copyright (C) 2026 f3bandit. GPL-2.0 (see LICENSE).
 */

$xml = $argv[2] ?? '/usr/local/pkg/apcupsd.xml';
$orig = $xml . '.orig';
$marker = 'apcupsd-modbus help';

$action = $argv[1] ?? '';
if ($action === 'restore') {
	if (is_file($orig)) {
		rename($orig, $xml) or die("could not restore $xml\n");
		echo "stock Services > UPS page restored\n";
	} else {
		echo "no saved stock Services > UPS page; reinstall the apcupsd package to restore it\n";
	}
	exit(0);
}
if ($action !== 'apply') {
	die("usage: php -f apcupsd-help.php apply|restore\n");
}
if (!is_file($xml)) {
	die("$xml not found - install the apcupsd package in pfSense first\n");
}

$src = file_get_contents($xml);
// Already ours: start again from the stock page, so a newer help text replaces the old one
if (strpos($src, $marker) !== false) {
	if (!is_file($orig)) {
		die("$xml already has the help text but the stock copy is missing; reinstall the apcupsd package\n");
	}
	$src = file_get_contents($orig);
} else {
	// A stock page (also a newer one put back by a package update) replaces the old backup
	file_put_contents($orig, $src) !== false or die("could not save $orig\n");
}

$dom = new DOMDocument();
$dom->preserveWhiteSpace = true;
if (!$dom->loadXML($src)) {
	die("could not read $xml\n");
}
$xp = new DOMXPath($dom);
$fields = $xp->query('/packagegui/fields')->item(0);
if (!$fields) {
	die("unexpected layout in $xml\n");
}

$serial = '<code>/dev/cuau0</code> (built-in serial port) or <code>/dev/cuaU0</code> (USB-to-serial adapter)';

$help = array(
	'upsname' => 'Any name you like. It\'s shown on the Dashboard card, in logs and in e-mails.',

	'upscable' => 'How pfSense is connected to the UPS. Almost everyone wants one of these:<br />
		<code>usb</code>: the UPS\'s USB port (including ModBus over USB).<br />
		<code>smart</code>: the UPS\'s serial (RJ45/DB9) port with APC\'s serial cable (including ModBus over serial).<br />
		<code>ether</code>: over the network (UPS Type <code>snmp</code>, <code>net</code> or <code>pcnet</code>).<br />
		Old APC cable part numbers (940-0020B etc.) are only needed for very old "simple signaling" units.',

	'upstype' => 'How pfSense talks to the UPS. <code>modbus</code> gives the most data (battery date, temperature, power in watts)
		on APC Smart-UPS models that support it. Fill in Device as shown here:<br /><br />
		<table>
		<tr><th style="text-align: left; padding: 2px 16px 2px 0">UPS Type</th><th style="text-align: left; padding: 2px 16px 2px 0">Device</th><th style="text-align: left; padding: 2px 0">Use it for</th></tr>
		<tr><td style="padding: 2px 16px 2px 0"><code>modbus</code></td><td style="padding: 2px 16px 2px 0">blank (USB) or a serial port</td><td>APC Smart-UPS SMC, SMT and SRT with ModBus turned on (see Quick setup).</td></tr>
		<tr><td style="padding: 2px 16px 2px 0"><code>usb</code></td><td style="padding: 2px 16px 2px 0">blank</td><td>Back-UPS and other USB units without ModBus.</td></tr>
		<tr><td style="padding: 2px 16px 2px 0"><code>apcsmart</code></td><td style="padding: 2px 16px 2px 0">a serial port</td><td>Older Smart-UPS on the serial cable.</td></tr>
		<tr><td style="padding: 2px 16px 2px 0"><code>snmp</code></td><td style="padding: 2px 16px 2px 0"><code>ip:161:APC:private</code></td><td>A UPS with a network management card. Use <code>APC_NOTRAP</code> instead of <code>APC</code> to ignore SNMP traps.</td></tr>
		<tr><td style="padding: 2px 16px 2px 0"><code>net</code></td><td style="padding: 2px 16px 2px 0"><code>ip:3551</code></td><td>A UPS connected to another machine running apcupsd.</td></tr>
		<tr><td style="padding: 2px 16px 2px 0"><code>pcnet</code></td><td style="padding: 2px 16px 2px 0"><code>ip:user:passphrase:3052</code></td><td>AP9617-family management cards (PowerChute Network Shutdown).</td></tr>
		<tr><td style="padding: 2px 16px 2px 0"><code>dumb</code></td><td style="padding: 2px 16px 2px 0">a serial port</td><td>Very old simple-signaling units.</td></tr>
		</table>
		Serial ports: ' . $serial . '.',

	'device' => 'Where the UPS is. <strong>USB: leave blank</strong> and the UPS is found automatically. With several UPSes on USB
		and UPS Type <code>modbus</code>, enter the serial number of the one to use (the <code>SERIALNO</code> line from
		<code>apcaccess</code>, or the label on the UPS).<br />
		Serial: ' . $serial . '. Network types: the address format shown under UPS Type.',

	'polltime' => 'Interval (in seconds) at which apcupsd polls the UPS for status. (Default: 60)<br />60 is fine for most setups.',

	// a checkbox's description is shown as plain text: no HTML here
	'killonpowerfail' => 'Hibernate UPS on powerfail: after pfSense shuts down on a power failure, the UPS switches its outlets off,
		then back on when mains power returns, so pfSense (and anything else on the UPS) boots up again by itself instead
		of staying off. Set the machine\'s BIOS to power on when AC power returns.',

	'lockfile' => 'Path for device lock file. (Default: /var/tmp)<br />Leave blank.',

	'onbatterydelay' => 'Time in seconds from when a power failure is detected until we react to it with an onbattery event. (Default: 6)<br />
		Stops a short flicker from sending "on battery" alerts.',

	'batterylevel' => 'Shut down when the battery charge drops to this percentage. (Default: 5)<br />
		Raise it (e.g. 20-30) if your battery is old, so there\'s charge left for a clean shutdown.',

	'minutes' => 'Shut down when the UPS\'s estimated runtime drops to this many minutes. (Default: 3)<br />
		Leave enough time for pfSense to shut down cleanly.',

	'timeout' => 'Shut down after this many seconds on battery, whatever the charge. 0 = off. (Default: 0)<br />
		Useful to save the battery for other equipment: e.g. 300 shuts pfSense down after 5 minutes of outage.',

	'annoy' => 'Time in seconds between warnings to anyone logged in to the pfSense shell before shutdown. 0 disables. (Default: 300)<br />
		Safe to leave at the default.',

	'annoydelay' => 'Initial delay after power failure before warning users logged in to the pfSense shell. (Default: 60)<br />
		Safe to leave at the default.',

	'killdelay' => 'Seconds after a shutdown starts before apcupsd turns the UPS power off itself. 0 = off. (Default: 0)<br />
		Leave at 0 on pfSense; use Kill on Power Fail instead.',

	'shutdownbehavior' => 'Halt: stop the system (default). Power Off: stop and switch the machine off (hardware support required).<br />
		With Kill on Power Fail, Halt is fine: the UPS cuts the power anyway.',

	'netserver' => '<strong>Keep On.</strong> The Dashboard\'s UPS card reads its values from this server. It also lets other devices
		read the UPS, e.g. Home Assistant\'s APC UPS Daemon integration, or apcupsd on another server (UPS Type <code>net</code>).',

	'nisip' => '<code>0.0.0.0</code>: other devices can read the UPS status (the firewall rules still decide who can reach it).
		<code>127.0.0.1</code>: only pfSense itself. Or enter one of pfSense\'s own addresses, e.g. its LAN address, to listen on
		that network only. (Default: 0.0.0.0)',

	'nisport' => 'Leave at 3551, the standard apcupsd port that other devices expect. (Default: 3551)',

	'upsclass' => 'Only for APC\'s old ShareUPS hardware card. Leave at Standalone. (To share one UPS with other machines, use Net Server instead.)',

	'upsmode' => 'Only for APC\'s old ShareUPS hardware card. Leave at Disable.',

	'emailnotification' => '<strong>php</strong>: uses pfSense\'s own e-mail settings (System &gt; Advanced &gt; Notifications), including
		mail servers that need a login. The best choice.<br />
		<strong>SMTP built-in</strong>: a simple mail client without login support.',

	'smtphost' => 'Only used with SMTP built-in. The server must accept mail without a login (e.g. a local relay), usually on port 25.',
);

$info = array(
	// after the first section heading
	'General Configuration Parameters' => array('Quick setup', '
		<table>
		<tr><th style="text-align: left">Your UPS</th><th style="text-align: left">UPS Cable</th><th style="text-align: left">UPS Type</th><th style="text-align: left">Device</th></tr>
		<tr><td>Smart-UPS with ModBus (SMC, SMT, SRT) on USB, recommended</td><td><code>usb</code></td><td><code>modbus</code></td><td>leave blank</td></tr>
		<tr><td>Smart-UPS with ModBus on the serial port</td><td><code>smart</code></td><td><code>modbus</code></td><td>' . $serial . '</td></tr>
		<tr><td>Back-UPS, or any APC on USB without ModBus</td><td><code>usb</code></td><td><code>usb</code></td><td>leave blank</td></tr>
		<tr><td>Older Smart-UPS on the serial cable</td><td><code>smart</code></td><td><code>apcsmart</code></td><td>' . $serial . '</td></tr>
		<tr><td>UPS with a network management card</td><td><code>ether</code></td><td><code>snmp</code></td><td><code>192.168.1.20:161:APC:private</code></td></tr>
		<tr><td>UPS plugged into another machine running apcupsd</td><td><code>ether</code></td><td><code>net</code></td><td><code>192.168.1.10:3551</code></td></tr>
		</table>
		<strong>Turn ModBus on at the UPS first.</strong>
		SMC (e.g. SMC1000-2UC): in the display\'s configuration mode, check Communication Protocol is <code>cP.1</code> (on by default; see the UPS manual for how to enter it).
		SMT / SRT: Configuration &gt; Menu Type &gt; Advanced, then enable ModBus; SMT needs UPS firmware 9.0 or later (SMT1000RM1U and SMT1500RM1U have no ModBus).
		SMX has no ModBus on USB or serial: use UPS Type <code>usb</code>.<br /><br />
		<strong>Check it\'s working:</strong> save, wait a minute, and the UPS card on the Dashboard should show real values
		(line voltage, load, battery charge and date). Or run <code>apcaccess</code> in Diagnostics &gt; Command Prompt:
		<code>STATUS : ONLINE</code> means it\'s talking to the UPS; <code>COMMLOST</code> means check the cable, UPS Type and Device.'),
	'Configuration parameters used during power failures' => array('When pfSense shuts down',
		'pfSense shuts down when <strong>any one</strong> of Battery Level, Minutes or Timeout is reached, whichever comes first.
		The defaults (5 %, 3 minutes, no timeout) suit most people.'),
);

// pfSense's theme draws <code> as a white box; this blends into the dark theme and the light one alike
function code_style($html) {
	return str_replace('<code>', '<code style="background: rgba(128, 128, 128, 0.2); color: inherit; padding: 1px 4px; border-radius: 3px">', $html);
}

function set_description($dom, $field, $html) {
	$html = code_style($html);
	foreach ($field->getElementsByTagName('description') as $d) {
		$field->removeChild($d);
	}
	$d = $dom->createElement('description');
	$d->appendChild($dom->createCDATASection("\n\t\t\t\t" . $html . "\n\t\t\t\t"));
	// keep it where the stock page has it: after fieldname
	$after = null;
	foreach ($field->childNodes as $c) {
		if ($c->nodeName === 'fieldname') {
			$after = $c;
		}
	}
	if ($after && $after->nextSibling) {
		$field->insertBefore($d, $after->nextSibling);
	} else {
		$field->appendChild($d);
	}
}

$done = 0;
foreach ($xp->query('field', $fields) as $field) {
	$fn = $xp->query('fieldname', $field)->item(0);
	if ($fn && isset($help[trim($fn->textContent)])) {
		set_description($dom, $field, $help[trim($fn->textContent)]);
		$done++;
	}
	$nm = $xp->query('name', $field)->item(0);
	$type = $xp->query('type', $field)->item(0);
	if ($nm && $type && trim($type->textContent) === 'listtopic' && isset($info[trim($nm->textContent)])) {
		list($title, $html) = $info[trim($nm->textContent)];
		$html = code_style($html);
		$f = $dom->createElement('field');
		$f->appendChild($dom->createElement('name', $title));
		$f->appendChild($dom->createElement('fielddescr', $title));
		$f->appendChild($dom->createElement('type', 'info'));
		$d = $dom->createElement('description');
		$d->appendChild($dom->createCDATASection("\n\t\t\t\t" . $html . "\n\t\t\t\t"));
		$f->appendChild($d);
		$fields->insertBefore($f, $field->nextSibling);
		$done++;
	}
}

$fields->insertBefore($dom->createComment(' ' . $marker . ' (pfsense-nut-apc-modbus) '), $fields->firstChild);

$out = $dom->saveXML();
if ($out === false || file_put_contents($xml . '.new', $out) === false || !rename($xml . '.new', $xml)) {
	die("could not write $xml\n");
}
echo "Services > UPS help added ($done items); stock page saved as $orig\n";
