import test from 'node:test';
import assert from 'node:assert/strict';

import {
  CONNECTION_HELP_DELAY_MS,
  CONNECTION_MAX_AGE_MS,
  buildCommunityInstallUrl,
  buildServerConnectionUrl,
  connectionHelpDelay,
  isLocalNetworkHostname,
  normalizeServerUrl,
  parseStoredConnection,
  serializeStoredConnection,
  validateConnectionCallback
} from './server-url.js';

test('normalizes Tronbyt server addresses', () => {
  assert.equal(normalizeServerUrl('https://umbrel.local:19191/'), 'https://umbrel.local:19191');
  assert.equal(normalizeServerUrl('http://192.168.1.20:8000'), 'http://192.168.1.20:8000');
});

test('guesses http and the default port for a bare local address', () => {
  assert.equal(normalizeServerUrl('192.168.1.20'), 'http://192.168.1.20:8000');
  assert.equal(normalizeServerUrl('tronbyt.local'), 'http://tronbyt.local:8000');
  assert.equal(normalizeServerUrl('localhost/auth/login'), 'http://localhost:8000');
  assert.equal(normalizeServerUrl('umbrel.local:19191'), 'http://umbrel.local:19191');
  // The Umbrel app's port
  assert.equal(normalizeServerUrl('umbrel.local'), 'http://umbrel.local:19191');
  assert.equal(normalizeServerUrl('Umbrel.local/'), 'http://umbrel.local:19191');
  assert.equal(normalizeServerUrl('umbrel.local:8000'), 'http://umbrel.local:8000');
  // Typed in full: kept as it is
  assert.equal(normalizeServerUrl('http://192.168.1.20'), 'http://192.168.1.20');
  assert.equal(normalizeServerUrl('https://tronbyt.local'), 'https://tronbyt.local');
  // Not local: https, no port added
  assert.equal(normalizeServerUrl('tronbyt.example.com'), 'https://tronbyt.example.com');
});

test('keeps full addresses', () => {
  assert.equal(
    normalizeServerUrl('http://192.168.1.20:19192/auth/login'),
    'http://192.168.1.20:19192'
  );
  assert.equal(
    normalizeServerUrl('https://umbrel.local:19191/devices/example?tab=apps#community'),
    'https://umbrel.local:19191'
  );
});

test('allows HTTP only for local-network server names and addresses', () => {
  for (const hostname of [
    'localhost',
    'tronbyt',
    'tronbyt.local',
    'tronbyt.home.arpa',
    '127.0.0.1',
    '10.0.0.5',
    '172.16.0.5',
    '172.31.255.254',
    '192.168.1.20',
    '169.254.1.2',
    '[::1]',
    '[fd00::20]',
    '[fe80::20]'
  ]) {
    assert.equal(isLocalNetworkHostname(hostname), true, hostname);
    assert.doesNotThrow(() => normalizeServerUrl(`http://${hostname}:19192`));
  }

  // A public IPv6 address has no dots, but it isn't a local name
  for (const hostname of ['example.com', '8.8.8.8', '172.32.0.1', '[2001:4860:4860::8888]']) {
    assert.equal(isLocalNetworkHostname(hostname), false, hostname);
    assert.throws(
      () => normalizeServerUrl(`http://${hostname}:19192`),
      /must use https/
    );
    assert.doesNotThrow(() => normalizeServerUrl(`https://${hostname}:19192`));
  }
});

test('rejects unsafe addresses', () => {
  assert.throws(() => normalizeServerUrl('javascript:alert(1)'), /valid server address|http:\/\/ or https:\/\//);
  assert.throws(() => normalizeServerUrl('https://user:password@example.test'), /without credentials/);
});

test('asks for an address when the box is empty', () => {
  assert.throws(() => normalizeServerUrl(''), /Enter your Tronbyt Server address/);
  assert.throws(() => normalizeServerUrl('   '), /Enter your Tronbyt Server address/);
});

test('rejects malformed addresses instead of letting the browser guess', () => {
  // The browser would turn these into 192.168.0.1 and 1.0.0.2
  for (const value of ['192.168.1', '1.2', '192.168.1.256', 'a..b', '-x.com', 'x-.local', 'x.c', 'host.123', 'foo bar']) {
    assert.throws(() => normalizeServerUrl(value), /valid server address/, value);
  }
});

test('rejects ports outside 1 to 65535', () => {
  for (const value of ['192.168.1.20:0', '192.168.1.20:99999', 'https://tronbyt.example.com:70000']) {
    assert.throws(() => normalizeServerUrl(value), /port must be a number from 1 to 65535/, value);
  }
  assert.throws(() => normalizeServerUrl('tronbyt.local:abc'), /valid server address/);
});

test('accepts usual server addresses, with or without a port', () => {
  assert.equal(normalizeServerUrl('192.168.1.20'), 'http://192.168.1.20:8000');
  assert.equal(normalizeServerUrl('192.168.1.20:8080'), 'http://192.168.1.20:8080');
  assert.equal(normalizeServerUrl('tronbyt'), 'http://tronbyt:8000');
  assert.equal(normalizeServerUrl('My_Server.local'), 'http://my_server.local:8000');
  assert.equal(normalizeServerUrl('[fd00::1]:8000'), 'http://[fd00::1]:8000');
  assert.equal(normalizeServerUrl('tronbyt.example.com'), 'https://tronbyt.example.com');
  assert.equal(normalizeServerUrl('https://tronbyt.example.com:8443/'), 'https://tronbyt.example.com:8443');
});

test('builds an encoded community install URL', () => {
  assert.equal(
    buildCommunityInstallUrl('https://umbrel.local:19191', 'solar beams'),
    'https://umbrel.local:19191/apps/solar%20beams/install'
  );
});

test("adds the app's last update to the install URL as Unix seconds, if it's a real date", () => {
  assert.equal(
    buildCommunityInstallUrl('https://umbrel.local:19191', 'clock', '2026-11-20T12:00:00Z'),
    'https://umbrel.local:19191/apps/clock/install?updated=1795176000'
  );
  for (const updated of [null, '', 'soon', undefined]) {
    assert.equal(
      buildCommunityInstallUrl('https://umbrel.local:19191', 'clock', updated),
      'https://umbrel.local:19191/apps/clock/install'
    );
  }
});

test('builds a server connection URL with one-time state', () => {
  assert.equal(
    buildServerConnectionUrl('http://umbrel.local:19192', 'test-state'),
    'http://umbrel.local:19192/integrations/apps-viewer/connect?state=test-state'
  );
});

test('stores the verification time with the address', () => {
  const verifiedAt = '2026-10-02T12:00:00.000Z';
  const stored = serializeStoredConnection('http://umbrel.local:19192', verifiedAt);
  assert.deepEqual(parseStoredConnection(stored), { serverUrl: 'http://umbrel.local:19192', verifiedAt });
});

test('ignores malformed, unsafe or unchecked stored connections', () => {
  assert.equal(parseStoredConnection('{not-json'), null);
  assert.equal(parseStoredConnection('http://umbrel.local:19192'), null);
  assert.equal(parseStoredConnection(JSON.stringify({ serverUrl: 'javascript:alert(1)', verifiedAt: '2026-10-02T12:00:00Z' })), null);
  assert.equal(parseStoredConnection(JSON.stringify({ serverUrl: 'https://example.test' })), null);
  assert.equal(parseStoredConnection(JSON.stringify({ serverUrl: 'https://example.test', verifiedAt: 'not-a-date' })), null);
  // Saved by the demo before the protocol field was dropped: still fine
  assert.equal(
    parseStoredConnection(JSON.stringify({ serverUrl: 'https://example.test', protocol: 1, verifiedAt: '2026-10-02T12:00:00Z' })).serverUrl,
    'https://example.test'
  );
});

test('accepts a matching, current callback', () => {
  const now = 1_000_000;
  const pending = {
    state: 'matching-state',
    serverUrl: 'http://umbrel.local:19192',
    createdAt: now - 1000
  };
  assert.deepEqual(validateConnectionCallback(pending, 'matching-state', now), {
    valid: true,
    clearPending: true,
    reason: null
  });
});

test('rejects mismatched and expired callbacks', () => {
  const now = 1_000_000;
  const pending = {
    state: 'expected-state',
    serverUrl: 'http://umbrel.local:19192',
    createdAt: now - 1000
  };

  assert.equal(validateConnectionCallback(pending, 'other-state', now).reason, 'state');
  assert.equal(validateConnectionCallback(null, 'expected-state', now).reason, 'missing');
  assert.equal(
    validateConnectionCallback({ ...pending, createdAt: now - CONNECTION_MAX_AGE_MS - 1 }, 'expected-state', now).reason,
    'expired'
  );
  assert.equal(validateConnectionCallback({ ...pending, serverUrl: 'not a {host}' }, 'expected-state', now).reason, 'server');
});

test('shows connection troubleshooting after the waiting period', () => {
  const now = 1_000_000;
  assert.equal(connectionHelpDelay(now, now), CONNECTION_HELP_DELAY_MS);
  assert.equal(connectionHelpDelay(now - 5000, now), CONNECTION_HELP_DELAY_MS - 5000);
  assert.equal(connectionHelpDelay(now - CONNECTION_HELP_DELAY_MS, now), 0);
  assert.equal(connectionHelpDelay(now - CONNECTION_HELP_DELAY_MS - 5000, now), 0);
});
