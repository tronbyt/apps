export const TRONBYT_SERVER_STORAGE_KEY = 'tronbyt.apps.verifiedServerUrl';
export const CONNECTION_MAX_AGE_MS = 10 * 60 * 1000;
export const CONNECTION_HELP_DELAY_MS = 20 * 1000;
export const DEFAULT_SERVER_PORT = '8000';
// The Tronbyt app for Umbrel home servers (saltedlolly-tronbyt) serves on this port at umbrel.local
export const UMBREL_SERVER_PORT = '19191';

function defaultPortFor(hostname) {
  const name = hostname.toLowerCase();
  return name === 'umbrel.local' || name === 'umbrel' ? UMBREL_SERVER_PORT : DEFAULT_SERVER_PORT;
}

// A loopback, private or link-local IP address, or a local name (localhost, .local, .home.arpa, or a single word).
// IP addresses are checked first, as a public IPv6 address has no dots either.
export function isLocalNetworkHostname(hostname) {
  const normalized = hostname.toLowerCase().replace(/^\[|\]$/g, '');

  if (normalized.includes(':')) {
    return normalized === '::1' || /^f[cd]/.test(normalized) || /^fe[89ab]/.test(normalized);
  }

  const ipv4 = normalized.split('.').map(part => Number(part));
  if (ipv4.length === 4 && ipv4.every(part => Number.isInteger(part) && part >= 0 && part <= 255)) {
    return ipv4[0] === 10 ||
      ipv4[0] === 127 ||
      (ipv4[0] === 169 && ipv4[1] === 254) ||
      (ipv4[0] === 172 && ipv4[1] >= 16 && ipv4[1] <= 31) ||
      (ipv4[0] === 192 && ipv4[1] === 168);
  }

  return normalized === 'localhost' || normalized.endsWith('.localhost') ||
    normalized.endsWith('.local') || normalized.endsWith('.home.arpa') ||
    !normalized.includes('.');
}

// The port as typed ("" when none), checked before the browser rejects it with a vaguer message.
function typedPort(value) {
  const hostAndPort = value.replace(/^https?:\/\//i, '').split(/[/?#]/)[0].split('@').pop();
  const match = hostAndPort.match(/(?:\]|^[^:\[]*):(.*)$/);
  return match ? match[1] : '';
}

// The host as typed, before the browser tidies it up (it would turn "192.168.1" into "192.168.0.1").
function typedHost(value) {
  const host = value.replace(/^https?:\/\//i, '').split(/[/?#]/)[0].split('@').pop();
  if (host.startsWith('[')) return host.slice(0, host.indexOf(']') + 1);
  return host.replace(/:\d*$/, '');
}

// A full IPv4 address, an IPv6 address in brackets, or a host name made of proper labels (letters, digits and
// hyphens (and underscores, which some local names use), not starting or ending with a hyphen). Names with dots need a top-level part that isn't only digits.
function isValidHost(host) {
  if (!host) return false;
  if (/^\[[a-f\d:.]+\]$/i.test(host)) return true;
  if (/^[\d.]+$/.test(host)) {
    const parts = host.split('.');
    return parts.length === 4 && parts.every(part => /^\d{1,3}$/.test(part) && Number(part) <= 255);
  }
  const labels = host.split('.');
  if (labels.length > 1 && /^\d+$/.test(labels[labels.length - 1])) return false;
  if (labels.length > 1 && labels[labels.length - 1].length < 2) return false;
  return host.length <= 253 &&
    labels.every(label => /^[a-z\d_](?:[a-z\d_-]{0,61}[a-z\d_])?$/i.test(label));
}

export function normalizeServerUrl(value) {
  const trimmed = value.trim();
  if (!trimmed) {
    throw new Error('Enter your Tronbyt Server address.');
  }

  if (/^[a-z][a-z\d+.-]*:\/\//i.test(trimmed) && !/^https?:\/\//i.test(trimmed)) {
    throw new Error('The server address must use http:// or https://.');
  }

  // With no http:// or https:// typed, guess: a local-network address gets http and, if no port was given, Tronbyt
  // Server's default port 8000 (as a plain local install runs), or 19191 for umbrel.local (the Umbrel app);
  // anything else gets https. What was typed in full is
  // kept as it is, and the guessed address is shown in the box, so it can be corrected.
  const port = typedPort(trimmed);
  // Only a numeric port gets this message: "javascript:alert(1)" also looks like a host and port.
  if (/^\d+$/.test(port) && !(Number(port) >= 1 && Number(port) <= 65535)) {
    throw new Error('The port must be a number from 1 to 65535, for example 192.168.1.20:8000.');
  }

  const typedScheme = /^https?:\/\//i.test(trimmed);
  let url;
  try {
    url = new URL(typedScheme ? trimmed : `https://${trimmed}`);
    if (!typedScheme && isLocalNetworkHostname(url.hostname)) {
      url = new URL(`http://${trimmed}`);
      if (!url.port) url.port = defaultPortFor(url.hostname);
    }
  } catch {
    throw new Error('Enter a valid server address.');
  }

  if (url.protocol !== 'http:' && url.protocol !== 'https:') {
    throw new Error('The server address must use http:// or https://.');
  }
  if (!isValidHost(typedHost(trimmed)) || !isValidHost(url.hostname)) {
    throw new Error('Enter a valid server address, such as 192.168.1.20, tronbyt.local or tronbyt.example.com.');
  }
  if (url.username || url.password) {
    throw new Error('Enter a server address without credentials.');
  }
  if (url.protocol === 'http:' && !isLocalNetworkHostname(url.hostname)) {
    throw new Error('Public Tronbyt Server addresses must use https://.');
  }
  // Only the origin identifies a Tronbyt Server. This also lets someone paste
  // a page they already have open, such as /auth/login, without correcting it.
  return url.origin;
}

// The server's install page for an app. `updated` (the app's last update, from its manifest) lets the server say
// when its own copy of the app store is older than the App Viewer's; it's only a hint, so a bad date is left out.
export function buildCommunityInstallUrl(serverUrl, appSlug, updated = null) {
  if (!appSlug) {
    throw new Error('An app identifier is required.');
  }

  const baseUrl = normalizeServerUrl(serverUrl);
  const installUrl = new URL(`/apps/${encodeURIComponent(appSlug)}/install`, baseUrl);
  const updatedMs = updated ? Date.parse(updated) : NaN;
  if (Number.isFinite(updatedMs) && updatedMs > 0) {
    installUrl.searchParams.set('updated', String(Math.floor(updatedMs / 1000)));
  }
  return installUrl.href;
}

export function buildServerConnectionUrl(serverUrl, state) {
  const baseUrl = normalizeServerUrl(serverUrl);
  const connectionUrl = new URL('/integrations/apps-viewer/connect', baseUrl);
  connectionUrl.searchParams.set('state', state);
  return connectionUrl.href;
}

// The saved server: its address and when it was checked. Anything else (unreadable, unsafe, never checked) is
// ignored, so the App Viewer simply asks for the server again.
export function parseStoredConnection(value) {
  if (!value) return null;
  try {
    const parsed = JSON.parse(value);
    if (!parsed || typeof parsed.serverUrl !== 'string' || typeof parsed.verifiedAt !== 'string' ||
        Number.isNaN(Date.parse(parsed.verifiedAt))) {
      return null;
    }
    return { serverUrl: normalizeServerUrl(parsed.serverUrl), verifiedAt: parsed.verifiedAt };
  } catch {
    return null;
  }
}

export function serializeStoredConnection(serverUrl, verifiedAt = new Date().toISOString()) {
  return JSON.stringify({ serverUrl: normalizeServerUrl(serverUrl), verifiedAt });
}

export function validateConnectionCallback(pending, returnedState, now = Date.now()) {
  if (!pending || typeof pending !== 'object' || typeof pending.state !== 'string') {
    return { valid: false, clearPending: false, reason: 'missing' };
  }
  if (pending.state !== returnedState) {
    return { valid: false, clearPending: false, reason: 'state' };
  }
  if (typeof pending.createdAt !== 'number' || now - pending.createdAt > CONNECTION_MAX_AGE_MS) {
    return { valid: false, clearPending: true, reason: 'expired' };
  }
  if (typeof pending.serverUrl !== 'string') {
    return { valid: false, clearPending: true, reason: 'server' };
  }
  try {
    normalizeServerUrl(pending.serverUrl);
  } catch {
    return { valid: false, clearPending: true, reason: 'server' };
  }
  return { valid: true, clearPending: true, reason: null };
}

export function connectionHelpDelay(createdAt, now = Date.now()) {
  return Math.max(0, CONNECTION_HELP_DELAY_MS - (now - createdAt));
}
