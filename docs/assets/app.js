// The chain's website: a small explorer over the node's CometBFT RPC and REST
// API, configured by chain.json (generated from chain.yaml by `make site`).
// Override the endpoints with ?rpc=...&rest=... in the address.

const main = document.getElementById('main');
let cfg;

const esc = (s) =>
	String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

async function getJSON(url) {
	const res = await fetch(url);
	if (!res.ok) throw new Error(`${res.status} ${res.statusText} for ${url}`);
	return res.json();
}
const rpc = (path) => getJSON(cfg.rpc.replace(/\/$/, '') + path).then((r) => {
	if (r.error) throw new Error(r.error.data || r.error.message);
	return r.result;
});
const rest = (path) => getJSON(cfg.rest.replace(/\/$/, '') + path);

// Exact base to display conversion with BigInt: never floats.
function toDisplay(amount, exponent) {
	const s = String(amount);
	if (!/^\d+$/.test(s) || !exponent) return s;
	const p = s.padStart(exponent + 1, '0');
	const whole = BigInt(p.slice(0, p.length - exponent)).toLocaleString('en-US');
	const frac = p.slice(p.length - exponent).replace(/0+$/, '');
	return frac ? `${whole}.${frac}` : whole;
}
const units = new Map();
async function unitOf(denom) {
	if (denom === cfg.coin.base) return { display: cfg.coin.display, exponent: cfg.coin.exponent };
	if (!units.has(denom)) {
		units.set(
			denom,
			rest(`/cosmos/bank/v1beta1/denoms_metadata/${encodeURIComponent(denom)}`)
				.then((m) => {
					const d = m.metadata.denom_units.find((u) => u.denom === m.metadata.display);
					if (!d) return null;
					// Token metadata often keeps the full denom as display unit: show the symbol then.
					const label = m.metadata.display === denom && m.metadata.symbol ? m.metadata.symbol : m.metadata.display;
					return { display: label, exponent: d.exponent };
				})
				.catch(() => null),
		);
	}
	return units.get(denom);
}
async function formatCoin(c) {
	const u = await unitOf(c.denom);
	return u ? `${toDisplay(c.amount, u.exponent)} ${esc(u.display)}` : `${esc(c.amount)} <span class="mono">${esc(c.denom)}</span>`;
}
const short = (s, n = 10) => (s && s.length > 2 * n + 3 ? `${s.slice(0, n)}...${s.slice(-n)}` : s);
const time = (t) => (t ? new Date(t).toLocaleString() : '');
const link = (href, text, mono = true) => `<a ${mono ? 'class="mono"' : ''} href="${href}">${esc(text)}</a>`;

async function sha256Hex(base64) {
	const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
	const digest = await crypto.subtle.digest('SHA-256', bytes);
	return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('').toUpperCase();
}

function setPage(title, html) {
	document.title = `${title} | ${cfg.name}`;
	main.innerHTML = html;
	main.focus({ preventScroll: true });
	const path = location.hash.split('/')[1] || '';
	document.querySelectorAll('nav a').forEach((a) => {
		a.toggleAttribute('aria-current', a.getAttribute('href') === `#/${path}`);
		if (a.hasAttribute('aria-current')) a.setAttribute('aria-current', 'page');
	});
}
const error = (e) =>
	`<p class="notice">Could not reach the node: ${esc(e.message)}. Check the RPC and REST addresses in chain.json and that the node allows this site (CORS).</p>`;

// ---------- pages ----------

async function overview() {
	const [status, validators, supply] = await Promise.all([
		rpc('/status'),
		rest('/cosmos/staking/v1beta1/validators?status=BOND_STATUS_BONDED&pagination.limit=1&pagination.count_total=true'),
		rest(`/cosmos/bank/v1beta1/supply/by_denom?denom=${encodeURIComponent(cfg.coin.base)}`),
	]);
	const blocks = await latestBlocks(Number(status.sync_info.latest_block_height), 10);
	setPage('Overview', `
		<h1>${esc(cfg.name)}</h1>
		<p class="muted">${esc(cfg.description || '')}</p>
		<div class="grid">
			<div class="card"><div class="label">Chain ID</div><div class="value mono">${esc(cfg.chainId)}</div></div>
			<div class="card"><div class="label">Latest block</div><div class="value">${link(`#/block/${status.sync_info.latest_block_height}`, Number(status.sync_info.latest_block_height).toLocaleString('en-US'), false)}</div></div>
			<div class="card"><div class="label">Block time</div><div class="value">${esc(time(status.sync_info.latest_block_time))}</div></div>
			<div class="card"><div class="label">Validators</div><div class="value">${esc(validators.pagination?.total ?? '')}</div></div>
			<div class="card"><div class="label">Supply of ${esc(cfg.coin.symbol)}</div><div class="value">${await formatCoin(supply.amount)}</div></div>
		</div>
		<h2>Latest blocks</h2>
		${blocks}`);
}

async function latestBlocks(height, count) {
	const min = Math.max(1, height - count + 1);
	const r = await rpc(`/blockchain?minHeight=${min}&maxHeight=${height}`);
	const rows = r.block_metas
		.map((m) => `<tr><td>${link(`#/block/${m.header.height}`, m.header.height)}</td><td>${esc(time(m.header.time))}</td><td>${esc(m.num_txs)}</td><td class="mono">${esc(short(m.header.proposer_address, 6))}</td></tr>`)
		.join('');
	return `<div class="table-wrap"><table><thead><tr><th>Height</th><th>Time</th><th>Transactions</th><th>Proposer</th></tr></thead><tbody>${rows}</tbody></table></div>`;
}

async function blocksPage() {
	const status = await rpc('/status');
	setPage('Blocks', `<h1>Blocks</h1>${await latestBlocks(Number(status.sync_info.latest_block_height), 20)}`);
}

async function blockPage(height) {
	const b = await rpc(`/block?height=${encodeURIComponent(height)}`);
	const txs = b.block.data.txs || [];
	const hashes = await Promise.all(txs.map(sha256Hex));
	const rows = hashes.map((h) => `<tr><td>${link(`#/tx/${h}`, short(h, 12))}</td></tr>`).join('') || '<tr><td class="muted">No transactions</td></tr>';
	setPage(`Block ${height}`, `
		<h1>Block ${esc(height)}</h1>
		<dl class="kv">
			<dt>Time</dt><dd>${esc(time(b.block.header.time))}</dd>
			<dt>Hash</dt><dd class="mono">${esc(b.block_id.hash)}</dd>
			<dt>Proposer</dt><dd class="mono">${esc(b.block.header.proposer_address)}</dd>
			<dt>Transactions</dt><dd>${txs.length}</dd>
		</dl>
		<p>${link(`#/block/${Number(height) - 1}`, 'Previous', false)} · ${link(`#/block/${Number(height) + 1}`, 'Next', false)}</p>
		<h2>Transactions</h2>
		<div class="table-wrap"><table><thead><tr><th>Hash</th></tr></thead><tbody>${rows}</tbody></table></div>`);
}

async function txPage(hash) {
	const t = await rest(`/cosmos/tx/v1beta1/txs/${encodeURIComponent(hash)}`);
	const r = t.tx_response;
	const msgs = (t.tx.body.messages || []).map((m) => `<li class="mono">${esc(m['@type'])}</li>`).join('');
	setPage('Transaction', `
		<h1>Transaction</h1>
		<dl class="kv">
			<dt>Hash</dt><dd class="mono">${esc(r.txhash)}</dd>
			<dt>Result</dt><dd class="${r.code === 0 ? 'ok' : 'bad'}">${r.code === 0 ? 'Success' : `Failed (code ${esc(r.code)}): ${esc(r.raw_log)}`}</dd>
			<dt>Block</dt><dd>${link(`#/block/${r.height}`, r.height)}</dd>
			<dt>Time</dt><dd>${esc(time(r.timestamp))}</dd>
			<dt>Gas</dt><dd>${esc(r.gas_used)} used of ${esc(r.gas_wanted)}</dd>
			<dt>Fee</dt><dd>${(await Promise.all((t.tx.auth_info.fee.amount || []).map(formatCoin))).join(', ') || 'none'}</dd>
			<dt>Memo</dt><dd>${esc(t.tx.body.memo) || '<span class="muted">none</span>'}</dd>
		</dl>
		<h2>Messages</h2><ul>${msgs}</ul>
		<h2>Raw</h2><pre>${esc(JSON.stringify(t.tx.body.messages, null, 2))}</pre>`);
}

async function accountPage(address) {
	const b = await rest(`/cosmos/bank/v1beta1/balances/${encodeURIComponent(address)}?pagination.limit=200`);
	const rows = (await Promise.all(b.balances.map(async (c) => `<tr><td>${await formatCoin(c)}</td><td class="mono">${esc(c.denom)}</td></tr>`))).join('') || '<tr><td class="muted" colspan="2">No balances</td></tr>';
	setPage('Account', `
		<h1>Account</h1>
		<p class="mono">${esc(address)}</p>
		<h2>Balances</h2>
		<div class="table-wrap"><table><thead><tr><th>Amount</th><th>Denom</th></tr></thead><tbody>${rows}</tbody></table></div>`);
}

async function validatorsPage() {
	const r = await rest('/cosmos/staking/v1beta1/validators?status=BOND_STATUS_BONDED&pagination.limit=200');
	const vals = r.validators.sort((a, b) => (BigInt(b.tokens) > BigInt(a.tokens) ? 1 : -1));
	const rows = vals
		.map((v, i) => `<tr><td>${i + 1}</td><td>${esc(v.description.moniker)}</td><td>${toDisplay(v.tokens, cfg.coin.exponent)} ${esc(cfg.coin.display)}</td><td>${(Number(v.commission.commission_rates.rate) * 100).toFixed(1)}%</td><td class="${v.jailed ? 'bad' : 'ok'}">${v.jailed ? 'Jailed' : 'Active'}</td></tr>`)
		.join('');
	setPage('Validators', `<h1>Validators</h1><div class="table-wrap"><table><thead><tr><th>#</th><th>Moniker</th><th>Stake</th><th>Commission</th><th>Status</th></tr></thead><tbody>${rows}</tbody></table></div>`);
}

async function tokensPage() {
	let rows;
	try {
		const r = await rest('/itkamianets/token/v1/denoms?pagination.limit=200');
		rows = (await Promise.all(r.denoms.map(async (d) => {
			const supply = await rest(`/cosmos/bank/v1beta1/supply/by_denom?denom=${encodeURIComponent(d.denom)}`).catch(() => null);
			return `<tr><td class="mono">${esc(short(d.denom, 18))}</td><td>${supply ? await formatCoin(supply.amount) : ''}</td><td>${d.max_supply === '0' ? 'none' : esc(d.max_supply)}</td><td>${d.admin ? link(`#/account/${d.admin}`, short(d.admin, 8)) : '<span class="muted">renounced</span>'}</td></tr>`;
		}))).join('');
	} catch (e) {
		rows = `<tr><td colspan="4" class="muted">This chain has no token module.</td></tr>`;
	}
	setPage('Tokens', `
		<h1>Tokens</h1>
		<p class="muted">Tokens created with the token module of the framework. They are ordinary bank coins.</p>
		<div class="table-wrap"><table><thead><tr><th>Denom</th><th>Supply</th><th>Cap</th><th>Admin</th></tr></thead><tbody>${rows || '<tr><td colspan="4" class="muted">No tokens yet</td></tr>'}</tbody></table></div>`);
}

function walletInfo() {
	const p = cfg.prefix;
	const currency = { coinDenom: cfg.coin.symbol, coinMinimalDenom: cfg.coin.base, coinDecimals: cfg.coin.exponent };
	const gas = Number(cfg.gasPrice || '0');
	return {
		chainId: cfg.chainId, chainName: cfg.name, rpc: cfg.rpc, rest: cfg.rest, bip44: { coinType: 118 },
		bech32Config: { bech32PrefixAccAddr: p, bech32PrefixAccPub: `${p}pub`, bech32PrefixValAddr: `${p}valoper`, bech32PrefixValPub: `${p}valoperpub`, bech32PrefixConsAddr: `${p}valcons`, bech32PrefixConsPub: `${p}valconspub` },
		currencies: [currency],
		feeCurrencies: [{ ...currency, gasPriceStep: { low: gas, average: gas * 1.25, high: gas * 1.5 } }],
		stakeCurrency: currency,
	};
}

function connectPage() {
	setPage('Connect', `
		<h1>Connect</h1>
		<dl class="kv">
			<dt>Chain ID</dt><dd class="mono">${esc(cfg.chainId)}</dd>
			<dt>Address prefix</dt><dd class="mono">${esc(cfg.prefix)}1...</dd>
			<dt>Native coin</dt><dd>${esc(cfg.coin.name)} (${esc(cfg.coin.symbol)}): 1 ${esc(cfg.coin.display)} = 10<sup>${esc(cfg.coin.exponent)}</sup> ${esc(cfg.coin.base)}</dd>
			<dt>CometBFT RPC</dt><dd class="mono">${esc(cfg.rpc)}</dd>
			<dt>REST API</dt><dd class="mono">${esc(cfg.rest)}</dd>
			<dt>Genesis</dt><dd>${link(`${cfg.rpc.replace(/\/$/, '')}/genesis`, 'genesis.json from the node', false)}</dd>
		</dl>
		<h2>Wallet</h2>
		<p><button id="keplr">Add to Keplr</button> <span id="keplr-msg" class="muted" role="status"></span></p>
		<h2>Run a node</h2>
		<pre>scripts/install.sh                      # the binary, checksum verified
deploy/scripts/init-node.sh &lt;moniker&gt; ${esc(cfg.chainId)} &lt;genesis-url&gt; &lt;sha256&gt;</pre>
		<p>The validator guide is in <a href="${esc(cfg.repository)}/tree/master/deploy">deploy/</a> of the repository.</p>
		<h2>Developers</h2>
		<p>Apps connect with <a href="https://github.com/IT-Kamianets/blockchain-client">@itkamianets/blockchain-client</a> or CosmJS. The node also serves its OpenAPI description at <span class="mono">/swagger/</span> of the REST address.</p>`);
	document.getElementById('keplr').addEventListener('click', async () => {
		const msg = document.getElementById('keplr-msg');
		if (!window.keplr) { msg.textContent = 'Keplr is not installed in this browser.'; return; }
		try {
			await window.keplr.experimentalSuggestChain(walletInfo());
			await window.keplr.enable(cfg.chainId);
			msg.textContent = 'Added.';
		} catch (e) { msg.textContent = e.message; }
	});
}

// ---------- routing ----------

async function route() {
	const [, page, arg] = location.hash.split('/');
	try {
		if (!page) await overview();
		else if (page === 'blocks') await blocksPage();
		else if (page === 'block') await blockPage(arg);
		else if (page === 'tx') await txPage(arg);
		else if (page === 'account') await accountPage(arg);
		else if (page === 'validators') await validatorsPage();
		else if (page === 'tokens') await tokensPage();
		else if (page === 'connect') connectPage();
		else setPage('Not found', '<h1>Not found</h1>');
	} catch (e) {
		setPage('Error', error(e));
	}
}

document.getElementById('search').addEventListener('submit', (e) => {
	e.preventDefault();
	const q = e.target.q.value.trim();
	if (/^\d+$/.test(q)) location.hash = `#/block/${q}`;
	else if (/^[0-9a-fA-F]{64}$/.test(q)) location.hash = `#/tx/${q.toUpperCase()}`;
	else if (q.startsWith(cfg.prefix + '1')) location.hash = `#/account/${q}`;
});

async function start() {
	try {
		cfg = await getJSON('chain.json');
	} catch (e) {
		main.innerHTML = `<p class="notice">chain.json is missing: run <span class="mono">make site</span>. ${esc(e.message)}</p>`;
		return;
	}
	const params = new URLSearchParams(location.search);
	if (params.get('rpc')) cfg.rpc = params.get('rpc');
	if (params.get('rest')) cfg.rest = params.get('rest');
	document.getElementById('brand').textContent = cfg.name;
	document.getElementById('repo-link').href = cfg.repository;
	window.addEventListener('hashchange', route);
	route();
}
start();
